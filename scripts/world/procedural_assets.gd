extends RefCounted
## Textures and UI cards composed at runtime. All 3D models come from Blender:
## see model_library.gd and art/scripts.

static var _bubble_cache: Dictionary = {}

static func create_soft_steam_material() -> StandardMaterial3D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.0)])
	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.gradient = grad
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return mat

static func _wave(amp: float, freq: float, phase: float, offset: float) -> String:
	var pts := PackedStringArray()
	for k in 25:
		var x := -46.0 + 92.0 * float(k) / 24.0
		pts.append("%.1f,%.1f" % [x, sin(x * freq + phase) * amp + offset])
	return " ".join(pts)

## Dots along the bottom of the bubble: one per hot dog the group is still waiting for.
static func _count_badge(count: int) -> String:
	var dots := ""
	if count > 1:
		for i in count:
			dots += '<circle cx="%d" cy="186" r="9" fill="#D9503F"/>' % (128 + (i - (count - 1) / 2.0) * 28)
	return dots

## Speech bubble showing the ordered hot dog. Drawn as SVG and rasterised natively, then cached
## per recipe, so a new customer no longer stalls the frame.
static func create_customer_speech_bubble_material(sauces: Array = ["mustard"], garnishes: Array = [], bun: String = "classic", count: int = 1, toasted: bool = false) -> StandardMaterial3D:
	var key := "%s|%s|%s|%d|%s" % [sauces, garnishes, bun, count, toasted]
	if _bubble_cache.has(key):
		return _bubble_cache[key]
	var top := ""
	var warmth := ""
	var crust := ["#F2A24E", "#DE8634"]
	if toasted: # a browner bun with steam rising from it
		crust = ["#C9742C", "#A9561C"]
		for x in [92, 128, 164]:
			warmth += '<path d="M%d 66 c-9 -9 9 -14 0 -24" fill="none" stroke="#E0763A" stroke-width="6" stroke-linecap="round"/>' % x
	if bun == "sesame":
		for x in [-48, -32, -16, 0, 16, 32, 48]:
			top += '<ellipse cx="%d" cy="%d" rx="4" ry="2.4" fill="#FFF3D6"/>' % [x, -21 if x % 32 else -18]
	if garnishes.has("pickles"):
		for x in [-36, -12, 12, 36]:
			top += '<circle cx="%d" cy="-7" r="8" fill="#3E8A2A"/><circle cx="%d" cy="-7" r="5.6" fill="#8FD453"/>' % [x, x]
	if garnishes.has("caramelized_onion"):
		for x in [-25, 0, 25]:
			top += '<circle cx="%d" cy="6" r="6.5" fill="none" stroke="#C9772E" stroke-width="3.6"/>' % x
	for sauce in [["mustard", "#F7D426", 0.19, 0.0, -1.5], ["ketchup", "#E62E25", 0.19, 1.6, 2.0], ["mayo", "#FFFDF2", 0.22, 1.5, 0.0], ["bbq", "#4A180D", 0.20, 2.6, 0.0]]:
		if sauces.has(sauce[0]):
			top += '<polyline points="%s" fill="none" stroke="%s" stroke-width="5.4" stroke-linecap="round" stroke-linejoin="round"/>' % [_wave(5.0, sauce[2], sauce[3], sauce[4]), sauce[1]]
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
<path d="M58 18 H198 A38 38 0 0 1 236 56 V168 A38 38 0 0 1 198 206 H108 L58 236 L64 206 H58 A38 38 0 0 1 20 168 V56 A38 38 0 0 1 58 18 Z" fill="#FFF8EE" stroke="#E0CDB8" stroke-width="5"/>
<g transform="translate(128 112) rotate(-24) scale(1.18)">
<rect x="-66" y="-30" width="132" height="60" rx="29" fill="#4A2511"/>
<rect x="-62" y="-26" width="124" height="30" rx="15" fill="%s"/>
<rect x="-62" y="-3" width="124" height="29" rx="14" fill="%s"/>
<rect x="-73" y="-15" width="146" height="29" rx="14.5" fill="#4A2511"/>
<rect x="-70" y="-12" width="140" height="23" rx="11.5" fill="#C94A29"/>
%s</g>%s%s</svg>""" % [crust[0], crust[1], top, warmth, _count_badge(count)]
	var img := Image.new()
	img.load_svg_from_string(svg, 1.0)
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bubble_cache[key] = mat
	return mat
