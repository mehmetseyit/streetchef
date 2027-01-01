extends RefCounted
## How food looks: put together from the pieces in food.glb for the counter and for people's hands,
## and from the pictures in assets/icons for orders. Food is {bread, main, sauces, toppings, toasted} or {drink}, see food.gd.

const Food = preload("res://scripts/core/food.gd")
const ModelLibrary = preload("res://scripts/world/model_library.gd")
const TOASTED := Color(0.80, 0.62, 0.46) ## tint of toasted bread

static var _orders: Dictionary = {}

## The pieces of a dish: [{object, lift, size, main}]
static func pieces(build: Dictionary) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if build.has("drink"):
		list.append({"object": "Drink_" + build["drink"], "lift": 0.0})
		return list
	var bread := Food.bread(build["bread"])
	var layout: String = bread.get("layout", "Top")
	if build["bread"]:
		list.append({"object": "Bread_" + build["bread"], "lift": 0.0, "bread": true})
	if build["main"]:
		var lift: float = 0.0 if bread.get("plate", false) else 0.028 if layout != "Top" else Food.main(build["main"]).get("lift", 0.025)
		list.append({"object": main_object(build["main"]), "lift": -0.008 if build["bread"] == "paper" else lift, "main": build["main"]})
	for id: String in build["sauces"] + build["toppings"]:
		list.append({"object": "%s_%s" % [layout, id], "lift": 0.0})
	if build["bread"] == "simit":
		list.append({"object": "SimitTop", "lift": 0.012 if build["sauces"] + build["toppings"] else -0.010, "bread": true})
	return list

static func main_object(id: String) -> String:
	return "Main_" + String(Food.main(id).get("model", "sausage"))

static func main_scale(id: String) -> Vector3:
	var size: Array = Food.main(id).get("size", [1.0, 1.0])
	return Vector3(size[0], size[1], size[1])

## One filling that the heat can change.
static func add_main(parent: Node3D, id: String, lift: float, heat: float) -> MeshInstance3D:
	var node := ModelLibrary.prop(parent, "food", main_object(id), Vector3(0, lift, 0))
	node.scale = main_scale(id)
	var food := Food.main(id)
	node.set_instance_shader_parameter("raw_color", Color(food.get("raw", "#FFFFFF")))
	node.set_instance_shader_parameter("done_color", Color(food.get("done", "#FFFFFF")))
	node.set_instance_shader_parameter("marks", 1.0 if food.get("family", "") == "sausage" and not food.has("model") or food.get("marks", false) else 0.0)
	node.set_instance_shader_parameter("heat", heat)
	return node

## Shows a dish under a node, in place of what was there.
static func lay_out(parent: Node3D, build: Dictionary) -> void:
	for old in parent.get_children():
		parent.remove_child(old)
		old.queue_free()
	if not build.has("drink") and build["bread"].is_empty():
		return
	for piece in pieces(build):
		if piece.has("main"):
			add_main(parent, piece["main"], piece["lift"], maxf(0.0, build["doneness"]))
			continue
		var node := ModelLibrary.prop(parent, "food", piece["object"], Vector3(0, piece["lift"], 0), Vector3.ZERO, piece.has("bread"))
		if piece.has("bread") and build["toasted"]:
			node.material_override = ModelLibrary.tinted("Gloss", TOASTED)

## Everything in one mesh for a hand: {points, normals, colors, index}. Dishes from a pan go along in a box.
static func to_go(build: Dictionary) -> Dictionary:
	var packed := build if build.has("drink") or build["bread"] != "pan" else build.merged({"bread": "box"}, true)
	return gather(pieces(packed), build)

static func gather(parts: Array[Dictionary], build: Dictionary = {}) -> Dictionary:
	var out := {"points": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(), "index": PackedInt32Array()}
	for piece in parts:
		var mesh := ModelLibrary.mesh("food", piece["object"])
		var size := main_scale(piece["main"]) if piece.has("main") else Vector3.ONE
		var tint := Color.WHITE
		if piece.has("main"):
			tint = Color(Food.main(piece["main"]).get("done", "#FFFFFF")).srgb_to_linear()
			if float(build.get("doneness", 1.0)) > 1.8:
				tint *= Color(0.3, 0.25, 0.22)
		elif piece.has("bread") and build.get("toasted", false):
			tint = TOASTED
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var first: int = out["points"].size()
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				out["points"].append(p * size + Vector3(0, piece["lift"], 0))
			out["normals"].append_array(arrays[Mesh.ARRAY_NORMAL])
			for c: Color in arrays[Mesh.ARRAY_COLOR]:
				out["colors"].append(c * tint)
			for i: int in arrays[Mesh.ARRAY_INDEX]:
				out["index"].append(first + i)
	return out

# --- pictures ---------------------------------------------------------------------------------------
## Picture of an order item. Hot dogs are laid together from what is in them.
static func picture(item: Dictionary) -> Texture2D:
	if item.has("drink"):
		return Food.icon("drinks", item["drink"])
	if item.get("dish", "hot_dog") != "hot_dog":
		return Food.icon("dishes", item["dish"])
	var key := "%s|%s|%s|%s" % [item["bread"], item["main"], item["sauces"], item["toppings"]]
	if not _orders.has(key):
		var whole := _image("bread_" + item["bread"])
		if whole == null: # no pictures without a screen
			return Food.icon("dishes", "hot_dog")
		for id: String in [item["main"]] + item["sauces"] + item["toppings"]:
			if id:
				var layer := _image("on_" + id)
				whole.blend_rect(layer, Rect2i(Vector2i.ZERO, layer.get_size()), Vector2i.ZERO)
		whole.generate_mipmaps()
		_orders[key] = ImageTexture.create_from_image(whole)
	return _orders[key]

static func _image(name: String) -> Image:
	var image := (load("res://assets/icons/%s.png" % name) as Texture2D).get_image()
	if image == null or image.is_empty():
		return null
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	return image

## Speech bubble with the next thing of an order, a smaller second one, and a dot for each that is still to come.
static func order_bubble(waiting: Array) -> StandardMaterial3D:
	var steam: bool = waiting[0].get("toasted", false) and waiting[0].get("dish", "hot_dog") == "hot_dog"
	var key := "bubble %s %d %s" % [waiting.slice(0, 2).map(func(i: Dictionary) -> RID: return picture(i).get_rid()), waiting.size(), steam]
	if _orders.has(key):
		return _orders[key]
	var extra := ""
	for i in waiting.size() if waiting.size() > 1 else 0:
		extra += '<circle cx="%d" cy="189" r="8" fill="#D9503F"/>' % (128 + (i - (waiting.size() - 1) / 2.0) * 24)
	if steam:
		for x in [92, 128, 164]:
			extra += '<path d="M%d 62 c-9 -9 9 -14 0 -24" fill="none" stroke="#E0763A" stroke-width="6" stroke-linecap="round"/>' % x
	var bubble := Image.new()
	bubble.load_svg_from_string("""<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
<path d="M58 18 H198 A38 38 0 0 1 236 56 V168 A38 38 0 0 1 198 206 H108 L58 236 L64 206 H58 A38 38 0 0 1 20 168 V56 A38 38 0 0 1 58 18 Z" fill="#FFF8EE" stroke="#E0CDB8" stroke-width="5"/>%s</svg>""" % extra, 1.0)
	bubble.convert(Image.FORMAT_RGBA8)
	var second: bool = waiting.size() > 1 and picture(waiting[1]) != picture(waiting[0])
	for i in 2 if second else 1:
		var image := picture(waiting[i]).get_image()
		if image == null or image.is_empty():
			continue
		image.decompress()
		image.clear_mipmaps()
		image.convert(Image.FORMAT_RGBA8)
		var size := 188 if not second else 148 if i == 0 else 104
		image.resize(size, size, Image.INTERPOLATE_LANCZOS)
		bubble.blend_rect(image, Rect2i(0, 0, size, size), Vector2i(34, 20) if not second else Vector2i(24, 22) if i == 0 else Vector2i(130, 82))
	bubble.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(bubble)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_orders[key] = mat
	return mat
