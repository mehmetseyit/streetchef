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

## Speech bubble showing the ordered hot dog. Drawn as SVG and rasterised natively, then cached
## per recipe, so a new customer no longer stalls the frame.
static func create_customer_speech_bubble_material(sauces: Array = ["mustard"], garnishes: Array = []) -> StandardMaterial3D:
	var key := "%s|%s" % [sauces, garnishes]
	if _bubble_cache.has(key):
		return _bubble_cache[key]
	var top := ""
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
<rect x="-62" y="-26" width="124" height="30" rx="15" fill="#F2A24E"/>
<rect x="-62" y="-3" width="124" height="29" rx="14" fill="#DE8634"/>
<rect x="-73" y="-15" width="146" height="29" rx="14.5" fill="#4A2511"/>
<rect x="-70" y="-12" width="140" height="23" rx="11.5" fill="#C94A29"/>
%s</g></svg>""" % top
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

static func build_floating_action_pill(parent: Node3D, label_text: String, key_badge: String, pos: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.12, 0.14, 0.16, 0.82)
	bg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bg_mat.no_depth_test = true
	
	var bg_mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var width := clampf(float(label_text.length() + key_badge.length()) * 0.019 + 0.08, 0.22, 0.46)
	qm.size = Vector2(width, 0.068)
	bg_mi.mesh = qm
	bg_mi.material_override = bg_mat
	bg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bg_mi)
	
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.render_priority = 2
	lbl.outline_render_priority = 1
	lbl.pixel_size = 0.0017
	lbl.font_size = 20
	lbl.outline_size = 5
	lbl.outline_modulate = Color(0.08, 0.08, 0.08, 0.95)
	lbl.modulate = Color(0.98, 0.96, 0.90)
	lbl.text = ("[%s] %s" % [key_badge, label_text]) if not key_badge.is_empty() else label_text
	lbl.position = Vector3(0.0, 0.002, 0.005)
	root.add_child(lbl)
	
	return {
		"root": root,
		"bg_mat": bg_mat,
		"quad": qm,
		"label": lbl,
		"base_pos": pos
	}
