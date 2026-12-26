extends RefCounted

static var _beveled_box_cache: Dictionary = {}
static var _clay_noise_tex: ImageTexture = null

static func _get_shared_clay_noise_tex() -> ImageTexture:
	if _clay_noise_tex != null:
		return _clay_noise_tex
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var n1 := sin(float(x) * 0.35 + cos(float(y) * 0.28) * 2.2) * 0.5 + 0.5
			var n2 := cos(float(y) * 0.42 - sin(float(x) * 0.31) * 1.9) * 0.5 + 0.5
			var hash_v := float(((x * 73 + y * 151) ^ (x * 19)) & 255) / 255.0
			var val := lerpf(0.965, 1.0, (n1 * 0.45 + n2 * 0.35 + hash_v * 0.20))
			img.set_pixel(x, y, Color(val, val * 0.995, val * 0.985, 1.0))
	img.generate_mipmaps()
	_clay_noise_tex = ImageTexture.create_from_image(img)
	return _clay_noise_tex

static func create_cozy_clay_material(hex_col: String, rough: float = 0.72, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var c := Color.from_string(hex_col, Color.WHITE)
	m.albedo_color = c
	m.roughness = clampf(rough, 0.22, 0.92)
	m.metallic = metal
	m.metallic_specular = 0.28 if metal < 0.1 else 0.55
	return m

static func create_beveled_box_mesh(size: Vector3, custom_bevel: float = -1.0) -> ArrayMesh:
	var min_dim := minf(minf(size.x, size.y), size.z)
	var bev := custom_bevel if custom_bevel > 0.0 else clampf(min_dim * 0.18, 0.004, 0.045)
	bev = minf(bev, min_dim * 0.44)
	var key := "%.3f_%.3f_%.3f_%.3f" % [size.x, size.y, size.z, bev]
	if _beveled_box_cache.has(key):
		return _beveled_box_cache[key]
	
	var half := size * 0.5
	var inner := Vector3(
		maxf(0.0001, half.x - bev),
		maxf(0.0001, half.y - bev),
		maxf(0.0001, half.z - bev)
	)
	
	var xs := [-half.x, -inner.x - bev * 0.68, -inner.x - bev * 0.28, -inner.x, inner.x, inner.x + bev * 0.28, inner.x + bev * 0.68, half.x]
	var ys := [-half.y, -inner.y - bev * 0.68, -inner.y - bev * 0.28, -inner.y, inner.y, inner.y + bev * 0.28, inner.y + bev * 0.68, half.y]
	var zs := [-half.z, -inner.z - bev * 0.68, -inner.z - bev * 0.28, -inner.z, inner.z, inner.z + bev * 0.28, inner.z + bev * 0.68, half.z]
	
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var faces := [
		{"axis": 2, "val": half.z, "flip": false},
		{"axis": 2, "val": -half.z, "flip": true},
		{"axis": 0, "val": half.x, "flip": true},
		{"axis": 0, "val": -half.x, "flip": false},
		{"axis": 1, "val": half.y, "flip": false},
		{"axis": 1, "val": -half.y, "flip": true}
	]
	
	var n_steps := xs.size() - 1
	for f in faces:
		var axis: int = f["axis"]
		var fval: float = f["val"]
		var flip: bool = f["flip"]
		var u_arr: Array = xs if axis != 0 else zs
		var v_arr: Array = ys if axis != 1 else zs
		
		for iu in range(n_steps):
			for iv in range(n_steps):
				var u0: float = u_arr[iu]
				var u1: float = u_arr[iu + 1]
				var v0: float = v_arr[iv]
				var v1: float = v_arr[iv + 1]
				
				var q00 := Vector3.ZERO
				var q10 := Vector3.ZERO
				var q11 := Vector3.ZERO
				var q01 := Vector3.ZERO
				if axis == 2:
					q00 = Vector3(u0, v0, fval)
					q10 = Vector3(u1, v0, fval)
					q11 = Vector3(u1, v1, fval)
					q01 = Vector3(u0, v1, fval)
				elif axis == 0:
					q00 = Vector3(fval, v0, u0)
					q10 = Vector3(fval, v0, u1)
					q11 = Vector3(fval, v1, u1)
					q01 = Vector3(fval, v1, u0)
				else:
					q00 = Vector3(u0, fval, v0)
					q10 = Vector3(u1, fval, v0)
					q11 = Vector3(u1, fval, v1)
					q01 = Vector3(u0, fval, v1)
				
				var quad_pts := [q00, q10, q11, q01]
				var p_out: Array[Vector3] = []
				var n_out: Array[Vector3] = []
				for q in quad_pts:
					var c := Vector3(
						clampf(q.x, -inner.x, inner.x),
						clampf(q.y, -inner.y, inner.y),
						clampf(q.z, -inner.z, inner.z)
					)
					var d: Vector3 = q - c
					var nrm := d.normalized() if d.length_squared() > 0.0000001 else Vector3.UP
					p_out.append(c + nrm * bev)
					n_out.append(nrm)
				
				var indices := [0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2]
				for idx in indices:
					var pt: Vector3 = p_out[idx]
					var nm: Vector3 = n_out[idx]
					st.set_normal(nm)
					st.set_uv(Vector2(pt.x + pt.z, pt.y + pt.z))
					st.add_vertex(pt)
					
	var mesh := st.commit()
	_beveled_box_cache[key] = mesh
	return mesh

static func create_wood_plank_material(base_hex: String = "#DF8026", groove_hex: String = "#6E330C", num_planks: int = 5) -> StandardMaterial3D:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base_col := Color.from_string(base_hex, Color.ORANGE)
	var groove_col := Color.from_string(groove_hex, Color.SADDLE_BROWN)
	var rivet_col := Color.from_string("#3A2210", Color.BLACK)
	var plank_h := int(h / num_planks)
	
	for y in range(h):
		var plank_idx := int(y / plank_h)
		var local_y := y % plank_h
		var is_groove := (local_y < 3) or (local_y >= plank_h - 2)
		var shade_shift := float((plank_idx * 37) % 11 - 5) * 0.012
		var p_col := base_col.lightened(shade_shift) if shade_shift >= 0.0 else base_col.darkened(-shade_shift)
		var bevel := 0.0
		if local_y >= 3 and local_y <= 6:
			bevel = 0.06
		elif local_y >= plank_h - 6 and local_y < plank_h - 2:
			bevel = -0.06
		for x in range(w):
			if is_groove:
				img.set_pixel(x, y, groove_col)
			else:
				var grain := sin(float(x) * 0.14 + float(plank_idx) * 2.1 + sin(float(y) * 0.25) * 1.5) * 0.028
				var fine := cos(float(y) * 0.9 + float(x) * 0.05) * 0.012
				var c := p_col.lightened(grain + fine + bevel)
				if (x > 10 and x < 18 or x > w - 18 and x < w - 10) and absi(local_y - int(plank_h / 2)) < 4:
					var dx := float((x - 14) if x < 50 else (x - (w - 14)))
					var dy := float(local_y - int(plank_h / 2))
					if dx * dx + dy * dy <= 12.0:
						c = rivet_col
				img.set_pixel(x, y, c)
	
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.42
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.9, 0.9, 0.9)
	return mat

static func create_brick_material(brick_hex: String = "#C25B38", mortar_hex: String = "#DFD5C8") -> StandardMaterial3D:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var b_col := Color.from_string(brick_hex, Color.FIREBRICK)
	var m_col := Color.from_string(mortar_hex, Color.ANTIQUE_WHITE)
	var rows := 8
	var cols := 4
	var row_h := int(h / rows)
	var col_w := int(w / cols)
	
	for y in range(h):
		var r_idx := int(y / row_h)
		var ly := y % row_h
		var x_shift := int(col_w / 2) if (r_idx % 2 == 1) else 0
		for x in range(w):
			var sx := (x + x_shift) % w
			var c_idx := int(sx / col_w)
			var lx := sx % col_w
			if ly < 3 or ly >= row_h - 2 or lx < 3 or lx >= col_w - 2:
				img.set_pixel(x, y, m_col)
			else:
				var v := float(((r_idx * 17 + c_idx * 31) % 9) - 4) * 0.018
				var col := b_col.lightened(v) if v >= 0.0 else b_col.darkened(-v)
				img.set_pixel(x, y, col)
	
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.72
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	return mat

static func create_soft_steam_material() -> StandardMaterial3D:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var center := Vector2(sz * 0.5, sz * 0.5)
	var max_r := sz * 0.48
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(x, y).distance_to(center) / max_r
			if d >= 1.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
			else:
				var falloff := pow(1.0 - d * d, 2.2) * 0.34
				img.set_pixel(x, y, Color(0.98, 0.99, 1.0, falloff))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.albedo_texture = tex
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return mat

static func create_rooftop_sign_material() -> StandardMaterial3D:
	var w := 512
	var h := 160
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color.from_string("#FFF6DC", Color.WHEAT)
	var border_outer := Color.from_string("#D9822B", Color.ORANGE)
	var border_inner := Color.from_string("#E8B878", Color.TAN)
	
	img.fill(bg)
	for y in range(h):
		for x in range(w):
			if x < 8 or x >= w - 8 or y < 8 or y >= h - 8:
				img.set_pixel(x, y, border_outer)
			elif x < 14 or x >= w - 14 or y < 14 or y >= h - 14:
				img.set_pixel(x, y, border_inner)
	
	var bread_crust := Color.from_string("#C86D28", Color.PERU)
	var bread_crumb := Color.from_string("#F6C97A", Color.WHEAT)
	var lettuce_col := Color.from_string("#5CB83C", Color.GREEN)
	var tomato_col := Color.from_string("#E03C28", Color.RED)
	var cheese_col := Color.from_string("#F7B825", Color.GOLD)
	
	var cx := 102.0
	var cy := 82.0
	var angle := -0.22
	var ca := cos(angle)
	var sa := sin(angle)
	for y in range(20, 145):
		for x in range(25, 185):
			var dx := float(x) - cx
			var dy := float(y) - cy
			var rx := dx * ca - dy * sa
			var ry := dx * sa + dy * ca
			if absf(rx) <= 52.0 and absf(ry) <= 30.0:
				var col := bread_crumb
				if absf(rx) > 48.0 or absf(ry) > 26.0:
					col = bread_crust
				elif ry >= -26.0 and ry < -11.0:
					col = bread_crumb
				elif ry >= -11.0 and ry < -3.0:
					col = lettuce_col if sin(rx * 0.35) > -0.6 else bread_crumb
				elif ry >= -3.0 and ry < 5.0:
					col = tomato_col
				elif ry >= 5.0 and ry < 12.0:
					col = cheese_col
				elif ry >= 12.0 and ry <= 26.0:
					col = bread_crumb
				img.set_pixel(x, y, col)
	
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.42
	return mat

static func create_menu_chalkboard_material() -> StandardMaterial3D:
	var w := 256
	var h := 320
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color.from_string("#1F2D36", Color.BLACK)
	var neon_mint := Color.from_string("#7CE8C8", Color.AQUAMARINE)
	var chalk_white := Color.from_string("#EAE6DF", Color.WHITE)
	
	img.fill(bg)
	for y in range(h):
		for x in range(w):
			var on_v := (x >= 12 and x <= 17) or (x >= w - 18 and x <= w - 13)
			var on_h := (y >= 12 and y <= 17) or (y >= h - 18 and y <= h - 13)
			if (on_v and y >= 12 and y <= h - 13) or (on_h and x >= 12 and x <= w - 13):
				img.set_pixel(x, y, neon_mint)
	
	for y in range(74, 79):
		for x in range(36, w - 36):
			img.set_pixel(x, y, neon_mint)
	
	var rows := [105, 130, 165, 190, 225, 250]
	for r_i in range(rows.size()):
		var ry: int = rows[r_i]
		var line_len := 115 if (r_i % 2 == 0) else 88
		for y in range(ry, ry + 7):
			for x in range(32, 32 + line_len):
				img.set_pixel(x, y, chalk_white)
			for dx in [176, 194]:
				for x in range(dx, dx + 7):
					img.set_pixel(x, y, chalk_white)
	
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.55
	return mat

static func create_right_poster_material() -> StandardMaterial3D:
	var w := 256
	var h := 320
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color.from_string("#2A221E", Color.BLACK)
	var gold := Color.from_string("#F2A83B", Color.ORANGE)
	var bun_col := Color.from_string("#F2A24E", Color.SANDY_BROWN)
	var saus_col := Color.from_string("#B83E26", Color.FIREBRICK)
	var must_col := Color.from_string("#F7D02C", Color.YELLOW)
	
	img.fill(bg)
	for y in [22, 92, 218, 290]:
		for dy in range(5):
			for x in range(24, w - 24):
				img.set_pixel(x, y + dy, gold)
	
	var cx := 128.0
	var cy := 155.0
	for y in range(115, 195):
		for x in range(44, 212):
			var dx := (float(x) - cx) / 72.0
			var dy := (float(y) - cy) / 28.0
			if dx * dx + dy * dy <= 1.0:
				var c := bun_col
				if absf(float(y) - cy) <= 10.0 and absf(float(x) - cx) <= 74.0:
					c = saus_col
					var wave := sin((float(x) - cx) * 0.16) * 4.5
					if absf((float(y) - cy) - wave) <= 2.8:
						c = must_col
				img.set_pixel(x, y, c)
	
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.50
	return mat

static func create_bistro_sign_material() -> StandardMaterial3D:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color.from_string("#F4DEC2", Color.WHEAT)
	var frame_col := Color.from_string("#C87A48", Color.PERU)
	var bun_col := Color.from_string("#D98236", Color.PERU)
	var saus_col := Color.from_string("#A83820", Color.FIREBRICK)
	var text_col := Color.from_string("#6E3B1E", Color.SADDLE_BROWN)
	
	img.fill(bg)
	for y in range(h):
		for x in range(w):
			if x < 14 or x >= w - 14 or y < 14 or y >= h - 14:
				img.set_pixel(x, y, frame_col)
	
	# Arch BISTRO dot-lettering header + hot dog emblem in the center
	for x in range(56, 200):
		var arch_y := int(52.0 - sin(float(x - 56) / 144.0 * PI) * 14.0)
		if (x / 10) % 2 == 0:
			for dy in range(-5, 6):
				img.set_pixel(x, clampi(arch_y + dy, 16, h - 16), text_col)
				
	var cx := 128.0
	var cy := 152.0
	for y in range(112, 192):
		for x in range(52, 204):
			var dx := (float(x) - cx) / 68.0
			var dy := (float(y) - cy) / 28.0
			if dx * dx + dy * dy <= 1.0:
				var c := bun_col
				if absf(float(y) - cy) <= 10.0 and absf(float(x) - cx) <= 70.0:
					c = saus_col
				img.set_pixel(x, y, c)
				
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.65
	return mat

static func create_coffee_cup_sign_material() -> StandardMaterial3D:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color.from_string("#F6E6CE", Color.WHEAT)
	var frame_col := Color.from_string("#E07848", Color.CORAL)
	var cup_col := Color.from_string("#7A381E", Color.SADDLE_BROWN)
	
	img.fill(bg)
	for y in range(h):
		for x in range(w):
			if x < 16 or x >= w - 16 or y < 16 or y >= h - 16:
				img.set_pixel(x, y, frame_col)
				
	# Coffee cup body & saucer & 3 steam waves
	for y in range(118, 186):
		var half_w := int(lerpf(48.0, 34.0, float(y - 118) / 68.0))
		for x in range(122 - half_w, 122 + half_w):
			img.set_pixel(x, y, cup_col)
	# Cup handle on the right
	for y in range(128, 172):
		for x in range(160, 188):
			var d := Vector2(float(x - 164), float(y - 150)).length()
			if d >= 12.0 and d <= 21.0:
				img.set_pixel(x, y, cup_col)
	# Saucer
	for y in range(188, 200):
		for x in range(68, 178):
			img.set_pixel(x, y, cup_col)
	# Steam waves
	var steam_xs: Array[int] = [100, 122, 144]
	for sx in steam_xs:
		for y in range(58, 104):
			var wx: int = sx + int(sin(float(y) * 0.16) * 5.0)
			for dx in range(-3, 4):
				img.set_pixel(wx + dx, y, cup_col)
				
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.65
	return mat

# ============================================================================
# HIGH-POLY CULINARY MESH BUILDERS (Sausages, Split Buns, Wavy Sauces, Toppings)
# ============================================================================
static func build_high_poly_sausage(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform vec4 body_color : source_color = vec4(0.88, 0.40, 0.36, 1.0);
uniform float sear_amount : hint_range(0.0, 1.0) = 0.0;
varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
	// Smooth continuous gentle Frankfurter curve along the length (local Y axis) with zero bumps
	float t = clamp(VERTEX.y / 0.175, -1.0, 1.0);
	VERTEX.z += (1.0 - t * t) * 0.009;
	// Natural casing taper at both rounded tips
	float end_taper = 1.0 - smoothstep(0.12, 0.175, abs(VERTEX.y)) * 0.22;
	VERTEX.x *= end_taper;
	VERTEX.z *= end_taper;
}

void fragment() {
	// 5 diagonal grill sear bands painted directly onto the sausage skin (zero protruding meshes!)
	float diag = v_local.y * 95.0 + v_local.z * 26.0;
	float stripe = smoothstep(0.56, 0.88, cos(diag));
	float len_mask = 1.0 - smoothstep(0.105, 0.145, abs(v_local.y));
	float top_bot_mask = smoothstep(0.006, 0.022, abs(v_local.x));
	float sear = stripe * len_mask * top_bot_mask * sear_amount;
	float tip_darken = smoothstep(0.148, 0.172, abs(v_local.y)) * 0.32;
	vec3 char_col = vec3(0.14, 0.05, 0.02);
	vec3 base_c = mix(body_color.rgb, body_color.rgb * 0.68, tip_darken);
	ALBEDO = mix(base_c, char_col, sear * 0.88);
	ROUGHNESS = mix(0.24, 0.68, sear);
	METALLIC = 0.04;
	SPECULAR = 0.65;
	CLEARCOAT = mix(0.62, 0.04, sear);
	CLEARCOAT_ROUGHNESS = 0.16;
}
"""
	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = shader
	
	# Single seamless high-poly CapsuleMesh (zero middle bumps, zero protruding spike geometry)
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.032
	cap.height = 0.35
	cap.radial_segments = 48
	cap.rings = 24
	mi.mesh = cap
	mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	mi.material_override = shader_mat
	root.add_child(mi)
	
	return {
		"root": root,
		"shader_mat": shader_mat
	}

static func build_high_poly_bun(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	
	# Golden oven-baked brioche shader: caramelized crust on top, buttery soft bread on bottom
	var bun_shader := Shader.new()
	bun_shader.code = """
shader_type spatial;
uniform vec4 top_color : source_color = vec4(0.72, 0.38, 0.12, 1.0);
uniform vec4 mid_color : source_color = vec4(0.89, 0.56, 0.22, 1.0);
uniform vec4 bot_color : source_color = vec4(0.98, 0.84, 0.58, 1.0);

void fragment() {
	float h = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(bot_color.rgb, mid_color.rgb, smoothstep(0.18, 0.62, h));
	col = mix(col, top_color.rgb, smoothstep(0.62, 0.94, h));
	ALBEDO = col;
	ROUGHNESS = mix(0.55, 0.22, h);
	SPECULAR = 0.55;
	CLEARCOAT = mix(0.15, 0.75, h);
	CLEARCOAT_ROUGHNESS = 0.20;
}
"""
	var crust_mat := ShaderMaterial.new()
	crust_mat.shader = bun_shader
	
	var crumb_mat := StandardMaterial3D.new()
	crumb_mat.albedo_color = Color(0.99, 0.91, 0.74)
	crumb_mat.roughness = 0.75
	
	var sesame_mat := StandardMaterial3D.new()
	sesame_mat.albedo_color = Color(0.98, 0.93, 0.78)
	sesame_mat.roughness = 0.45
	
	# Bottom cradle + two plump split side lobes + soft pale interior crumb
	var base_mi := MeshInstance3D.new()
	var base_cap := CapsuleMesh.new()
	base_cap.radius = 0.068
	base_cap.height = 0.41
	base_cap.radial_segments = 32
	base_cap.rings = 16
	base_mi.mesh = base_cap
	base_mi.position = Vector3(0.0, -0.022, 0.0)
	base_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	base_mi.scale = Vector3(0.65, 1.0, 1.18)
	base_mi.material_override = crust_mat
	root.add_child(base_mi)
	
	for side_z in [-0.044, 0.044]:
		var lobe := MeshInstance3D.new()
		var l_cap := CapsuleMesh.new()
		l_cap.radius = 0.056
		l_cap.height = 0.42
		l_cap.radial_segments = 32
		l_cap.rings = 16
		lobe.mesh = l_cap
		lobe.position = Vector3(0.0, 0.012, side_z)
		lobe.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		lobe.scale = Vector3(0.92, 1.0, 0.85)
		lobe.material_override = crust_mat
		root.add_child(lobe)
		
		var inner := MeshInstance3D.new()
		var i_cap := CapsuleMesh.new()
		i_cap.radius = 0.042
		i_cap.height = 0.39
		i_cap.radial_segments = 24
		i_cap.rings = 12
		inner.mesh = i_cap
		inner.position = Vector3(0.0, 0.020, side_z * 0.58)
		inner.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		inner.scale = Vector3(0.75, 1.0, 0.55)
		inner.material_override = crumb_mat
		root.add_child(inner)
	
	# 3D Sesame Seeds group (toggled visible when sesame bun is selected)
	var seeds_root := Node3D.new()
	seeds_root.visible = false
	root.add_child(seeds_root)
	for s_i in range(14):
		var sx := -0.14 + float(s_i % 7) * 0.046 + (0.015 if s_i >= 7 else 0.0)
		var sz := -0.052 if s_i < 7 else 0.052
		var seed_mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.008
		sm.height = 0.016
		sm.radial_segments = 12
		sm.rings = 6
		seed_mi.mesh = sm
		seed_mi.position = Vector3(sx, 0.062, sz)
		seed_mi.scale = Vector3(1.4, 0.45, 0.85)
		seed_mi.rotation_degrees = Vector3(0.0, float(s_i * 29), 0.0)
		seed_mi.material_override = sesame_mat
		seeds_root.add_child(seed_mi)
	
	return {
		"root": root,
		"crust_mat": crust_mat,
		"seeds_root": seeds_root
	}

static func build_wavy_sauce_ribbon(parent: Node3D, col: Color, z_bias: float, phase: float) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.14
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.85
	mat.clearcoat_roughness = 0.12
	
	var steps := 22
	var prev_pt := Vector3.ZERO
	for i in range(steps):
		var t := float(i) / float(steps - 1)
		var px := lerpf(-0.145, 0.145, t)
		var pz := z_bias + sin(t * TAU * 2.5 + phase) * 0.018
		var py := 0.060 + cos(t * PI) * 0.003
		var pt := Vector3(px, py, pz)
		var bead := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.0105
		sm.height = 0.019
		sm.radial_segments = 16
		sm.rings = 8
		bead.mesh = sm
		bead.position = pt
		bead.material_override = mat
		root.add_child(bead)
		if i > 0:
			var mid := (prev_pt + pt) * 0.5
			var mid_bead := MeshInstance3D.new()
			mid_bead.mesh = sm
			mid_bead.position = mid
			mid_bead.material_override = mat
			root.add_child(mid_bead)
		prev_pt = pt
	return root

static func build_pickle_medallions(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var rind_mat := StandardMaterial3D.new()
	rind_mat.albedo_color = Color.from_string("#2E6E1E", Color.DARK_GREEN)
	rind_mat.roughness = 0.35
	var center_mat := StandardMaterial3D.new()
	center_mat.albedo_color = Color.from_string("#72B844", Color.LIGHT_GREEN)
	center_mat.roughness = 0.28
	
	for i in range(5):
		var px := -0.11 + float(i) * 0.055
		var pz := -0.014 if (i % 2 == 0) else 0.014
		var tilt := -12.0 if (i % 2 == 0) else 12.0
		var p_node := Node3D.new()
		p_node.position = Vector3(px, 0.066, pz)
		p_node.rotation_degrees = Vector3(tilt, float(i * 18), 6.0)
		root.add_child(p_node)
		
		var outer := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.024
		cm.bottom_radius = 0.024
		cm.height = 0.008
		cm.radial_segments = 24
		outer.mesh = cm
		outer.material_override = rind_mat
		p_node.add_child(outer)
		
		var inner := MeshInstance3D.new()
		var icm := CylinderMesh.new()
		icm.top_radius = 0.019
		icm.bottom_radius = 0.019
		icm.height = 0.010
		icm.radial_segments = 24
		inner.mesh = icm
		inner.material_override = center_mat
		p_node.add_child(inner)
	return root

static func build_onion_rings(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var onion_mat := StandardMaterial3D.new()
	onion_mat.albedo_color = Color.from_string("#B86824", Color.PERU)
	onion_mat.roughness = 0.25
	onion_mat.clearcoat_enabled = true
	onion_mat.clearcoat = 0.5
	
	for i in range(5):
		var ox := -0.105 + float(i) * 0.052
		var oz := 0.012 if (i % 2 == 0) else -0.012
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.014
		tm.outer_radius = 0.024
		tm.rings = 24
		tm.ring_segments = 16
		ring.mesh = tm
		ring.position = Vector3(ox, 0.072, oz)
		ring.rotation_degrees = Vector3(10.0 if (i % 2 == 0) else -10.0, float(i * 35), 5.0)
		ring.material_override = onion_mat
		root.add_child(ring)
	return root

# ============================================================================
# HIGH-DETAIL STYLIZED 3D CHARACTER BUILDER
# ============================================================================
static func build_stylized_character(parent: Node3D, cfg: Dictionary) -> Dictionary:
	var body_pivot := Node3D.new()
	body_pivot.name = "CharacterRig"
	parent.add_child(body_pivot)
	
	var skin_mat := create_cozy_clay_material(cfg.get("skin", "#EAA87C"), 0.56)
	
	var blush_mat := StandardMaterial3D.new()
	blush_mat.albedo_color = skin_mat.albedo_color.lerp(Color(0.92, 0.35, 0.32), 0.32)
	blush_mat.roughness = 0.58
	
	var hair_mat := create_cozy_clay_material(cfg.get("hair", "#3D2618"), 0.65)
	var shirt_mat := create_cozy_clay_material(cfg.get("shirt", "#F5F2EB"), 0.70)
	var outer_mat := create_cozy_clay_material(cfg.get("outer", "#544C44"), 0.72)
	var pants_mat := create_cozy_clay_material(cfg.get("pants", "#C89B54"), 0.74)
	var shoe_mat := create_cozy_clay_material(cfg.get("shoes", "#3B281E"), 0.58)
	var sole_mat := create_cozy_clay_material("#EAE4DC", 0.75)
	
	var eye_dark_mat := StandardMaterial3D.new()
	eye_dark_mat.albedo_color = Color(0.08, 0.08, 0.10)
	eye_dark_mat.roughness = 0.12
	
	var eye_spec_mat := StandardMaterial3D.new()
	eye_spec_mat.albedo_color = Color.WHITE
	eye_spec_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	
	var smile_mat := StandardMaterial3D.new()
	smile_mat.albedo_color = Color(0.52, 0.20, 0.16)
	smile_mat.roughness = 0.45
	
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color.from_string("#E8B84B", Color.GOLD)
	brass_mat.roughness = 0.25
	brass_mat.metallic = 0.80
	
	# 1. Articulated Legs + Rounded Shoes with Soles
	var left_leg := Node3D.new()
	left_leg.position = Vector3(-0.10, 0.68, 0.0)
	body_pivot.add_child(left_leg)
	_add_capsule(left_leg, 0.080, 0.50, Vector3(0.0, -0.22, 0.0), pants_mat)
	_add_capsule(left_leg, 0.068, 0.22, Vector3(0.0, -0.47, 0.04), shoe_mat, Vector3(90.0, 0.0, 0.0))
	_add_rounded_box(left_leg, Vector3(0.135, 0.028, 0.22), Vector3(0.0, -0.525, 0.04), sole_mat)
	
	var right_leg := Node3D.new()
	right_leg.position = Vector3(0.10, 0.68, 0.0)
	body_pivot.add_child(right_leg)
	_add_capsule(right_leg, 0.080, 0.50, Vector3(0.0, -0.22, 0.0), pants_mat)
	_add_capsule(right_leg, 0.068, 0.22, Vector3(0.0, -0.47, 0.04), shoe_mat, Vector3(90.0, 0.0, 0.0))
	_add_rounded_box(right_leg, Vector3(0.135, 0.028, 0.22), Vector3(0.0, -0.525, 0.04), sole_mat)
	
	if cfg.get("has_skirt", false):
		var skirt := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.19
		sm.bottom_radius = 0.245
		sm.height = 0.40
		sm.radial_segments = 32
		skirt.mesh = sm
		skirt.position = Vector3(0.0, 0.56, 0.0)
		skirt.material_override = pants_mat
		body_pivot.add_child(skirt)
	else:
		# Belt + Brass Buckle
		_add_cyl_band(body_pivot, 0.198, 0.045, Vector3(0.0, 0.72, 0.0), shoe_mat)
		_add_rounded_box(body_pivot, Vector3(0.065, 0.052, 0.03), Vector3(0.0, 0.72, 0.195), brass_mat)
	
	# 2. Torso, Collar, Buttons & Jacket / Chef Apron
	var torso := Node3D.new()
	torso.position = Vector3(0.0, 0.98, 0.0)
	body_pivot.add_child(torso)
	
	if cfg.get("is_chef", false):
		_add_capsule(torso, 0.205, 0.62, Vector3.ZERO, shirt_mat)
		# Red Chef Neckerchief around collar
		var scarf_mat := StandardMaterial3D.new()
		scarf_mat.albedo_color = Color.from_string("#D93B2B", Color.RED)
		scarf_mat.roughness = 0.55
		_add_torus(torso, 0.095, 0.135, Vector3(0.0, 0.25, 0.02), scarf_mat, Vector3(12.0, 0.0, 0.0))
		# Brown Chef Bib Apron + Neck Straps + Front Pocket
		_add_capsule(torso, 0.165, 0.52, Vector3(0.0, -0.03, 0.065), outer_mat)
		_add_rounded_box(torso, Vector3(0.038, 0.22, 0.035), Vector3(-0.085, 0.20, 0.165), outer_mat)
		_add_rounded_box(torso, Vector3(0.038, 0.22, 0.035), Vector3(0.085, 0.20, 0.165), outer_mat)
	elif cfg.get("has_jacket", true):
		_add_capsule(torso, 0.208, 0.62, Vector3.ZERO, outer_mat)
		_add_capsule(torso, 0.122, 0.58, Vector3(0.0, 0.01, 0.105), shirt_mat)
		# Jacket Lapels & Brass Buttons
		for side in [-1.0, 1.0]:
			_add_rounded_box(torso, Vector3(0.045, 0.24, 0.025), Vector3(side * 0.085, 0.10, 0.192), outer_mat, Vector3(0.0, 0.0, side * -14.0))
		for by in [-0.02, -0.12]:
			_add_sphere(torso, 0.014, Vector3(-0.075, by, 0.20), brass_mat)
	else:
		_add_capsule(torso, 0.202, 0.62, Vector3.ZERO, shirt_mat)
		_add_torus(torso, 0.085, 0.125, Vector3(0.0, 0.25, 0.01), shirt_mat, Vector3(10.0, 0.0, 0.0))
	
	# 3. Articulated Arms, Cuffs & Hands with Thumbs
	var sleeve_mat := shirt_mat if cfg.get("is_chef", false) else outer_mat
	var left_arm := Node3D.new()
	left_arm.position = Vector3(-0.245, 1.16, 0.0)
	body_pivot.add_child(left_arm)
	_add_capsule(left_arm, 0.064, 0.42, Vector3(0.0, -0.15, 0.0), sleeve_mat)
	_add_cyl_band(left_arm, 0.068, 0.04, Vector3(0.0, -0.29, 0.0), shirt_mat)
	_add_sphere(left_arm, 0.065, Vector3(0.0, -0.36, 0.0), skin_mat)
	_add_sphere(left_arm, 0.026, Vector3(0.045, -0.35, 0.035), skin_mat)
	
	var right_arm := Node3D.new()
	right_arm.position = Vector3(0.245, 1.16, 0.0)
	body_pivot.add_child(right_arm)
	_add_capsule(right_arm, 0.064, 0.42, Vector3(0.0, -0.15, 0.0), sleeve_mat)
	_add_cyl_band(right_arm, 0.068, 0.04, Vector3(0.0, -0.29, 0.0), shirt_mat)
	_add_sphere(right_arm, 0.065, Vector3(0.0, -0.36, 0.0), skin_mat)
	_add_sphere(right_arm, 0.026, Vector3(-0.045, -0.35, 0.035), skin_mat)
	
	# 4. Head, Expressive Face, Rosy Cheeks, Eye Catchlights & Hair/Hat
	var head_root := Node3D.new()
	head_root.position = Vector3(0.0, 1.48, 0.0)
	body_pivot.add_child(head_root)
	
	_add_capsule(head_root, 0.082, 0.18, Vector3(0.0, -0.17, 0.0), skin_mat)
	_add_sphere(head_root, 0.212, Vector3.ZERO, skin_mat, Vector3(1.0, 1.05, 0.96))
	_add_sphere(head_root, 0.048, Vector3(-0.206, 0.0, 0.0), skin_mat, Vector3(0.45, 0.95, 0.75))
	_add_sphere(head_root, 0.048, Vector3(0.206, 0.0, 0.0), skin_mat, Vector3(0.45, 0.95, 0.75))
	_add_sphere(head_root, 0.038, Vector3(0.0, -0.008, 0.212), skin_mat, Vector3(0.95, 0.88, 1.05))
	
	# Rosy cheeks
	for cx in [-0.115, 0.115]:
		_add_sphere(head_root, 0.034, Vector3(cx, -0.028, 0.182), blush_mat, Vector3(1.2, 0.75, 0.45))
	
	# Glossy eyes with white corneal highlight + sculpted eyebrows
	for ex in [-0.072, 0.072]:
		_add_sphere(head_root, 0.024, Vector3(ex, 0.035, 0.196), eye_dark_mat, Vector3(1.0, 1.15, 0.55))
		_add_sphere(head_root, 0.007, Vector3(ex + 0.007, 0.044, 0.209), eye_spec_mat)
		_add_capsule(head_root, 0.011, 0.062, Vector3(ex, 0.094, 0.194), hair_mat, Vector3(0.0, 0.0, 84.0 if ex < 0 else -84.0))
	
	if cfg.get("has_beard", false):
		_add_sphere(head_root, 0.178, Vector3(0.0, -0.075, 0.055), hair_mat, Vector3(1.02, 0.72, 0.94))
		# Mustache + warm smile
		_add_capsule(head_root, 0.016, 0.085, Vector3(0.0, -0.042, 0.212), hair_mat, Vector3(0.0, 0.0, 90.0))
		_add_capsule(head_root, 0.011, 0.055, Vector3(0.0, -0.062, 0.212), skin_mat, Vector3(0.0, 0.0, 90.0))
	else:
		# Friendly curved 3D smile
		for s_i in range(5):
			var st := float(s_i) / 4.0 - 0.5
			var sx := st * 0.068
			var sy := -0.068 + st * st * 0.048
			_add_sphere(head_root, 0.010, Vector3(sx, sy, 0.199), smile_mat)
	
	if cfg.get("is_chef", false):
		var cap_mat := StandardMaterial3D.new()
		cap_mat.albedo_color = Color.from_string("#FAF6EE", Color.WHITE)
		cap_mat.roughness = 0.48
		_add_sphere(head_root, 0.214, Vector3(0.0, 0.05, -0.035), hair_mat, Vector3(1.02, 0.85, 0.92))
		_add_sphere(head_root, 0.228, Vector3(0.0, 0.175, 0.01), cap_mat, Vector3(1.08, 0.58, 1.10))
		_add_cyl_band(head_root, 0.206, 0.055, Vector3(0.0, 0.12, 0.01), cap_mat)
	elif cfg.get("has_straw_hat", false):
		var straw_mat := StandardMaterial3D.new()
		straw_mat.albedo_color = Color.from_string("#E8C882", Color.WHEAT)
		straw_mat.roughness = 0.65
		var band_mat := StandardMaterial3D.new()
		band_mat.albedo_color = Color.from_string("#422818", Color.SADDLE_BROWN)
		_add_cyl_band(head_root, 0.31, 0.022, Vector3(0.0, 0.125, 0.0), straw_mat)
		_add_cyl_band(head_root, 0.195, 0.12, Vector3(0.0, 0.18, 0.0), straw_mat)
		_add_cyl_band(head_root, 0.20, 0.032, Vector3(0.0, 0.145, 0.0), band_mat)
	elif cfg.get("long_hair", false):
		_add_sphere(head_root, 0.222, Vector3(0.0, 0.08, -0.04), hair_mat, Vector3(1.05, 0.95, 0.96))
		_add_capsule(head_root, 0.078, 0.34, Vector3(-0.158, -0.03, -0.02), hair_mat)
		_add_capsule(head_root, 0.078, 0.34, Vector3(0.158, -0.03, -0.02), hair_mat)
		_add_sphere(head_root, 0.085, Vector3(0.0, 0.06, -0.24), hair_mat)
	else:
		_add_sphere(head_root, 0.216, Vector3(0.0, 0.085, -0.035), hair_mat, Vector3(1.04, 0.88, 0.95))
		_add_sphere(head_root, 0.145, Vector3(0.0, 0.178, 0.06), hair_mat, Vector3(1.25, 0.46, 0.86))
	
	# 5. Optional Character Accessories (Backpack + Sleeping Roll, Briefcase, Camera)
	if cfg.get("has_backpack", false):
		var pack_mat := StandardMaterial3D.new()
		pack_mat.albedo_color = Color.from_string(cfg.get("pack_col", "#A67B52"), Color.PERU)
		pack_mat.roughness = 0.65
		var strap_mat := StandardMaterial3D.new()
		strap_mat.albedo_color = Color.from_string("#6E4B2A", Color.SADDLE_BROWN)
		_add_rounded_box(torso, Vector3(0.32, 0.42, 0.18), Vector3(0.0, 0.02, -0.22), pack_mat)
		_add_rounded_box(torso, Vector3(0.26, 0.20, 0.06), Vector3(0.0, -0.06, -0.32), strap_mat)
		for sx in [-0.12, 0.12]:
			_add_rounded_box(torso, Vector3(0.045, 0.38, 0.24), Vector3(sx, 0.08, 0.04), strap_mat)
		if cfg.get("has_sleeping_roll", false):
			var roll_mat := StandardMaterial3D.new()
			roll_mat.albedo_color = Color.from_string("#8FA8B8", Color.STEEL_BLUE)
			roll_mat.roughness = 0.60
			_add_capsule(torso, 0.085, 0.42, Vector3(0.0, 0.27, -0.22), roll_mat, Vector3(0.0, 0.0, 90.0))
	if cfg.get("has_briefcase", false):
		var case_mat := StandardMaterial3D.new()
		case_mat.albedo_color = Color.from_string("#4E3524", Color.SADDLE_BROWN)
		case_mat.roughness = 0.45
		_add_rounded_box(left_arm, Vector3(0.08, 0.26, 0.34), Vector3(-0.04, -0.48, 0.02), case_mat)
	
	return {
		"rig": body_pivot,
		"left_leg": left_leg,
		"right_leg": right_leg,
		"left_arm": left_arm,
		"right_arm": right_arm,
		"head": head_root
	}

static func _add_torus(parent: Node3D, inner_r: float, outer_r: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner_r
	tm.outer_radius = outer_r
	tm.rings = 24
	tm.ring_segments = 16
	mi.mesh = tm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_cyl_band(parent: Node3D, rad: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rad
	cm.bottom_radius = rad
	cm.height = h
	cm.radial_segments = 32
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_capsule(parent: Node3D, rad: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = rad
	cm.height = h
	cm.radial_segments = 28
	cm.rings = 12
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_sphere(parent: Node3D, rad: float, pos: Vector3, mat: Material, scale_vec: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = rad
	sm.height = rad * 2.0
	sm.radial_segments = 28
	sm.rings = 14
	mi.mesh = sm
	mi.position = pos
	mi.scale = scale_vec
	mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _add_rounded_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = create_beveled_box_mesh(size)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi

# ============================================================================
# REFERENCE-MATCHED SPEECH BUBBLE, WHOLE BUNS, FP CHEF HANDS & 3D ACTION PILLS
# ============================================================================
static func create_customer_speech_bubble_material(sauces: Array = ["mustard"], garnishes: Array = []) -> StandardMaterial3D:
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	
	var cream_bg := Color.from_string("#FAF3EB", Color.WHITE)
	var border_col := Color.from_string("#E3D5C5", Color.GRAY)
	var outline_col := Color.from_string("#4A2511", Color.BLACK)
	var bun_top := Color.from_string("#F09D46", Color.SANDY_BROWN)
	var bun_bot := Color.from_string("#E08432", Color.PERU)
	var saus_col := Color.from_string("#C94A29", Color.FIREBRICK)
	
	# 1. Rounded speech bubble body (x: 20..236, y: 16..206, radius 38) + bottom-left pointer tail
	for y in range(16, 238):
		for x in range(20, 236):
			var inside := false
			var is_edge := false
			if y <= 206:
				var cx := clampf(float(x), 58.0, 198.0)
				var cy := clampf(float(y), 54.0, 168.0)
				var d := Vector2(float(x) - cx, float(y) - cy).length()
				if d <= 38.0:
					inside = true
					if d >= 34.5:
						is_edge = true
			else:
				# Pointer triangle at bottom-left (x around 62..105, y: 204..234)
				var t := float(y - 204) / 30.0
				var left_x := lerpf(64.0, 58.0, t)
				var right_x := lerpf(108.0, 58.0, t)
				if float(x) >= left_x and float(x) <= right_x:
					inside = true
					if float(x) <= left_x + 3.5 or float(x) >= right_x - 3.5:
						is_edge = true
			if inside:
				img.set_pixel(x, y, border_col if is_edge else cream_bg)
	
	# 2. Diagonal Hot Dog Illustration inside the bubble (tilted -26 degrees like reference!)
	var center := Vector2(128.0, 110.0)
	var cos_a := cos(-0.46)
	var sin_a := sin(-0.46)
	for y in range(36, 186):
		for x in range(36, 220):
			var p := Vector2(float(x), float(y)) - center
			var rx := p.x * cos_a - p.y * sin_a
			var ry := p.x * sin_a + p.y * cos_a
			
			# Capsule distance helpers along rotated hot dog axis
			var bun_x := clampf(rx, -46.0, 46.0)
			var d_top_bun := Vector2(rx - bun_x, (ry + 11.0) * 1.15).length()
			var d_bot_bun := Vector2(rx - bun_x, (ry - 13.0) * 1.15).length()
			var saus_x := clampf(rx, -56.0, 56.0)
			var d_saus := Vector2(rx - saus_x, ry * 1.10).length()
			
			var col := Color(0, 0, 0, 0)
			# Outer dark brown illustration outline
			if d_top_bun <= 21.0 or d_bot_bun <= 21.0 or d_saus <= 17.5:
				col = outline_col
			# Bottom bun lobe
			if d_bot_bun <= 17.5:
				col = bun_bot
			# Top bun lobe
			if d_top_bun <= 17.5:
				col = bun_top
			# Plump center sausage
			if d_saus <= 14.0:
				col = saus_col
				# Optional pickles / onions tucked along sausage
				if garnishes.has("pickles") and absf(rx) <= 44.0 and sin(rx * 0.25) > 0.35 and ry < -2.0:
					col = Color.from_string("#58B838", Color.GREEN)
				if garnishes.has("caramelized_onion") and absf(rx) <= 44.0 and cos(rx * 0.25) > 0.45 and ry > 2.0:
					col = Color.from_string("#D48238", Color.ORANGE)
				# Wavy sauces on top of sausage
				if absf(rx) <= 48.0:
					if sauces.has("mustard"):
						var w_m := sin(rx * 0.19) * 5.0 - 1.5
						if absf(ry - w_m) <= 3.2:
							col = Color.from_string("#F7D426", Color.YELLOW)
					if sauces.has("ketchup"):
						var w_k := cos(rx * 0.19) * 5.0 + 2.0
						if absf(ry - w_k) <= 3.0:
							col = Color.from_string("#E62E25", Color.RED)
					if sauces.has("mayo"):
						var w_my := sin(rx * 0.22 + 1.5) * 4.5
						if absf(ry - w_my) <= 2.5:
							col = Color.from_string("#FFFDF2", Color.WHITE)
					if sauces.has("bbq"):
						var w_bq := cos(rx * 0.20 + 1.0) * 4.5
						if absf(ry - w_bq) <= 2.8:
							col = Color.from_string("#4A180D", Color.BROWN)
			if col.a > 0.0:
				img.set_pixel(x, y, col)
	
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

static func build_whole_closed_bun(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	
	# Rich bakery brioche glaze shader
	var bun_shader := Shader.new()
	bun_shader.code = """
shader_type spatial;
uniform vec4 top_color : source_color = vec4(0.74, 0.38, 0.12, 1.0);
uniform vec4 mid_color : source_color = vec4(0.90, 0.58, 0.22, 1.0);
uniform vec4 bot_color : source_color = vec4(0.98, 0.85, 0.60, 1.0);

void fragment() {
	float h = clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(bot_color.rgb, mid_color.rgb, smoothstep(0.20, 0.65, h));
	col = mix(col, top_color.rgb, smoothstep(0.65, 0.95, h));
	ALBEDO = col;
	ROUGHNESS = mix(0.52, 0.22, h);
	SPECULAR = 0.58;
	CLEARCOAT = mix(0.15, 0.82, h);
	CLEARCOAT_ROUGHNESS = 0.18;
}
"""
	var crust_mat := ShaderMaterial.new()
	crust_mat.shader = bun_shader
	
	var side_crumb_mat := StandardMaterial3D.new()
	side_crumb_mat.albedo_color = Color(0.98, 0.86, 0.64)
	side_crumb_mat.roughness = 0.60
	
	# Pale golden baked bottom/belt of the bun
	var base_mi := MeshInstance3D.new()
	var base_cap := CapsuleMesh.new()
	base_cap.radius = 0.048
	base_cap.height = 0.31
	base_cap.radial_segments = 32
	base_cap.rings = 16
	base_mi.mesh = base_cap
	base_mi.position = Vector3(0.0, -0.008, 0.0)
	base_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	base_mi.scale = Vector3(1.12, 1.0, 0.68)
	base_mi.material_override = side_crumb_mat
	root.add_child(base_mi)
	
	# Two plump, smooth golden-glazed brioche lobes kissing in the center (natural split crease, zero protruding bumps!)
	for sx in [-0.013, 0.013]:
		var lobe := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.044
		cap.height = 0.32
		cap.radial_segments = 32
		cap.rings = 16
		lobe.mesh = cap
		lobe.position = Vector3(sx, 0.008, 0.0)
		lobe.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		lobe.scale = Vector3(0.92, 1.0, 0.86)
		lobe.material_override = crust_mat
		root.add_child(lobe)
		
	# Subtle bakery score / crease line down the center top
	var crease_mat := StandardMaterial3D.new()
	crease_mat.albedo_color = Color(0.98, 0.88, 0.68)
	crease_mat.roughness = 0.55
	var crease := MeshInstance3D.new()
	var c_cap := CapsuleMesh.new()
	c_cap.radius = 0.008
	c_cap.height = 0.26
	c_cap.radial_segments = 16
	crease.mesh = c_cap
	crease.position = Vector3(0.0, 0.044, 0.0)
	crease.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	crease.material_override = crease_mat
	root.add_child(crease)
	
	return root

static func build_chef_fp_hands(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	
	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color.from_string("#F2AF88", Color.PEACH_PUFF)
	skin_mat.roughness = 0.48
	
	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color.from_string("#1F7E79", Color.TEAL)
	sleeve_mat.roughness = 0.58
	
	var cuff_mat := StandardMaterial3D.new()
	cuff_mat.albedo_color = Color.from_string("#FAF6EE", Color.WHITE)
	cuff_mat.roughness = 0.52
	
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color.from_string("#E2E8EC", Color.SILVER)
	metal_mat.roughness = 0.18
	metal_mat.metallic = 0.85
	
	var dark_handle_mat := StandardMaterial3D.new()
	dark_handle_mat.albedo_color = Color.from_string("#5A3018", Color.SADDLE_BROWN)
	dark_handle_mat.roughness = 0.42
	
	# 1. Left Forearm & Hand (visible at bottom-left corner of the screen matching Reference Image 2!)
	var left_hand := Node3D.new()
	left_hand.position = Vector3(0.24, 1.18, -0.32)
	left_hand.rotation_degrees = Vector3(14.0, -18.0, 8.0)
	root.add_child(left_hand)
	
	# Teal rolled sleeve + white chef cuff + smooth cartoon forearm
	_add_capsule(left_hand, 0.052, 0.34, Vector3(0.06, -0.12, -0.16), sleeve_mat, Vector3(66.0, -18.0, 0.0))
	_add_cyl_band(left_hand, 0.054, 0.038, Vector3(0.035, -0.06, -0.07), cuff_mat)
	_add_capsule(left_hand, 0.046, 0.18, Vector3(0.02, -0.03, -0.04), skin_mat, Vector3(60.0, -12.0, 0.0))
	# Plump friendly cartoon hand palm
	_add_sphere(left_hand, 0.048, Vector3.ZERO, skin_mat, Vector3(1.15, 0.75, 1.15))
	# 4 curved fingers resting gently forward
	for f_i in range(4):
		var fx := -0.027 + float(f_i) * 0.018
		_add_capsule(left_hand, 0.013, 0.056, Vector3(fx, -0.008, 0.042), skin_mat, Vector3(48.0, 0.0, 0.0))
	# Thumb
	_add_capsule(left_hand, 0.015, 0.054, Vector3(-0.044, 0.004, 0.022), skin_mat, Vector3(22.0, 32.0, 0.0))
	
	# 2. Right Forearm, Hand & Slotted Metal Spatula (visible at bottom-right corner holding spatula over grill!)
	var right_hand := Node3D.new()
	right_hand.position = Vector3(-0.22, 1.18, -0.28)
	right_hand.rotation_degrees = Vector3(12.0, 14.0, -6.0)
	root.add_child(right_hand)
	
	# Teal rolled sleeve + white chef cuff + smooth cartoon forearm
	_add_capsule(right_hand, 0.052, 0.34, Vector3(-0.06, -0.12, -0.16), sleeve_mat, Vector3(66.0, 18.0, 0.0))
	_add_cyl_band(right_hand, 0.054, 0.038, Vector3(-0.035, -0.06, -0.07), cuff_mat)
	_add_capsule(right_hand, 0.046, 0.18, Vector3(-0.02, -0.03, -0.04), skin_mat, Vector3(60.0, 12.0, 0.0))
	# Hand palm wrapped around spatula handle
	_add_sphere(right_hand, 0.048, Vector3.ZERO, skin_mat, Vector3(1.15, 0.80, 1.15))
	# Fingers gripping around handle
	for f_i in range(4):
		var fx := -0.024 + float(f_i) * 0.016
		_add_capsule(right_hand, 0.013, 0.052, Vector3(fx, -0.012, 0.036), skin_mat, Vector3(72.0, 0.0, 0.0))
	_add_capsule(right_hand, 0.015, 0.052, Vector3(0.042, 0.008, 0.020), skin_mat, Vector3(18.0, -28.0, 0.0))
	
	# Chef's Slotted Metal Spatula with Turned Wood Handle (blade resting horizontally over the grill!)
	var spat := Node3D.new()
	spat.position = Vector3(0.0, 0.0, 0.02)
	spat.rotation_degrees = Vector3(-12.0, 8.0, 0.0)
	right_hand.add_child(spat)
	# Ergonomic contoured wooden handle
	_add_capsule(spat, 0.015, 0.15, Vector3(0.0, 0.0, 0.02), dark_handle_mat, Vector3(90.0, 0.0, 0.0))
	_add_cyl_band(spat, 0.016, 0.016, Vector3(0.0, 0.0, 0.095), metal_mat)
	# Angled stainless steel neck
	_add_rounded_box(spat, Vector3(0.018, 0.006, 0.10), Vector3(0.0, -0.008, 0.145), metal_mat, Vector3(-16.0, 0.0, 0.0))
	# Flat beveled spatula blade resting over the grill
	_add_rounded_box(spat, Vector3(0.082, 0.004, 0.12), Vector3(0.0, -0.022, 0.245), metal_mat, Vector3(4.0, 0.0, 0.0))
	# 3 crisp stamped slots in the blade
	var slot_dark := StandardMaterial3D.new()
	slot_dark.albedo_color = Color(0.12, 0.14, 0.16)
	for sl_i in range(3):
		var sx := -0.024 + float(sl_i) * 0.024
		_add_rounded_box(spat, Vector3(0.009, 0.006, 0.075), Vector3(sx, -0.022, 0.245), slot_dark, Vector3(4.0, 0.0, 0.0))
	
	return {
		"root": root,
		"left_hand": left_hand,
		"right_hand": right_hand,
		"left_rest": left_hand.position,
		"right_rest": right_hand.position
	}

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
	root.add_child(bg_mi)
	
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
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
		"label": lbl,
		"base_pos": pos
	}

static func build_wicker_bread_basket(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	
	var tray_mat := StandardMaterial3D.new()
	tray_mat.albedo_color = Color.from_string("#B8B2A8", Color.SILVER)
	tray_mat.roughness = 0.34
	tray_mat.metallic = 0.45
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color.from_string("#9E988E", Color.DARK_GRAY)
	rim_mat.roughness = 0.38
	rim_mat.metallic = 0.50
	var parchment_mat := StandardMaterial3D.new()
	parchment_mat.albedo_color = Color.from_string("#FAF3E6", Color.LINEN)
	parchment_mat.roughness = 0.72
	
	# Sleek Low-Profile Bakery Bun Tray (matching Reference Image 2!)
	_add_rounded_box(root, Vector3(0.24, 0.016, 0.35), Vector3(0.0, 0.008, 0.0), tray_mat)
	for sx in [-0.115, 0.115]:
		_add_rounded_box(root, Vector3(0.012, 0.026, 0.35), Vector3(sx, 0.014, 0.0), rim_mat)
	for sz in [-0.17, 0.17]:
		_add_rounded_box(root, Vector3(0.24, 0.026, 0.012), Vector3(0.0, 0.014, sz), rim_mat)
	
	# Crisp Cream Bakery Parchment Liner under the buns
	_add_rounded_box(root, Vector3(0.21, 0.006, 0.31), Vector3(0.0, 0.018, 0.0), parchment_mat)
	
	# 2 Plump, Smooth Golden Brioche Hot Dog Buns lying side-by-side (zero clipping, super appetizing!)
	for bx in [-0.056, 0.056]:
		var b := build_whole_closed_bun(root)
		b.position = Vector3(bx, 0.052, 0.0)
		b.scale = Vector3(0.95, 0.96, 0.92)
	return root

static func build_sausage_butcher_pack(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	
	var paper_mat := StandardMaterial3D.new()
	paper_mat.albedo_color = Color.from_string("#F6ECDC", Color.LINEN)
	paper_mat.roughness = 0.62
	var inner_tray_mat := StandardMaterial3D.new()
	inner_tray_mat.albedo_color = Color.from_string("#2E343B", Color.DARK_SLATE_GRAY)
	inner_tray_mat.roughness = 0.38
	var badge_mat := StandardMaterial3D.new()
	badge_mat.albedo_color = Color.from_string("#C8382B", Color.RED)
	badge_mat.roughness = 0.42
	var twine_mat := StandardMaterial3D.new()
	twine_mat.albedo_color = Color.from_string("#C89B62", Color.TAN)
	twine_mat.roughness = 0.75
	
	# Compact Half-Open Butcher Paper Pack (0.17m x 0.22m — takes minimal space on the near-right counter!)
	_add_rounded_box(root, Vector3(0.175, 0.018, 0.22), Vector3(0.0, 0.009, 0.0), inner_tray_mat)
	
	# 3 Plump Raw Sausages peeking out of the open front of the pack
	for i in range(3):
		var s_rig := build_high_poly_sausage(root)
		s_rig["root"].position = Vector3(-0.048 + float(i) * 0.048, 0.032, 0.01)
		s_rig["root"].rotation_degrees = Vector3(0.0, 90.0, 0.0)
		s_rig["root"].scale = Vector3(0.58, 0.62, 0.58)
	
	# Folded Butcher Paper Sleeve covering the back half of the sausages + Red Butcher Seal
	_add_rounded_box(root, Vector3(0.182, 0.052, 0.105), Vector3(0.0, 0.028, -0.045), paper_mat)
	_add_rounded_box(root, Vector3(0.186, 0.055, 0.014), Vector3(0.0, 0.029, -0.045), twine_mat)
	_add_cyl_band(root, 0.026, 0.008, Vector3(0.0, 0.056, -0.045), badge_mat)
	return root

static func build_pickle_prep_container(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color.from_string("#C8CFD4", Color.SILVER)
	steel_mat.roughness = 0.28
	steel_mat.metallic = 0.62
	var inner_dark := StandardMaterial3D.new()
	inner_dark.albedo_color = Color.from_string("#1E3A18", Color.DARK_GREEN)
	inner_dark.roughness = 0.45
	var rind_mat := StandardMaterial3D.new()
	rind_mat.albedo_color = Color.from_string("#266B1A", Color.DARK_GREEN)
	rind_mat.roughness = 0.34
	var flesh_mat := StandardMaterial3D.new()
	flesh_mat.albedo_color = Color.from_string("#7CE046", Color.CHARTREUSE)
	flesh_mat.roughness = 0.24
	var seed_mat := StandardMaterial3D.new()
	seed_mat.albedo_color = Color.from_string("#DDF7B5", Color.LIGHT_YELLOW)
	seed_mat.roughness = 0.30
	
	# Stainless Steel Chef Deli Pan (0.19m x 0.21m) with raised lip
	_add_rounded_box(root, Vector3(0.19, 0.038, 0.21), Vector3(0.0, 0.019, 0.0), steel_mat)
	for sx in [-0.088, 0.088]:
		_add_rounded_box(root, Vector3(0.014, 0.056, 0.21), Vector3(sx, 0.028, 0.0), steel_mat)
	for sz in [-0.098, 0.098]:
		_add_rounded_box(root, Vector3(0.19, 0.056, 0.014), Vector3(0.0, 0.028, sz), steel_mat)
	_add_rounded_box(root, Vector3(0.16, 0.012, 0.18), Vector3(0.0, 0.036, 0.0), inner_dark)
	
	# 12 Chunky Bright-Green Pickle Medallions (Dark Green Rind + Lime Center + Seeds)
	var slice_positions := [
		Vector3(-0.048, 0.046, -0.052), Vector3(0.0, 0.048, -0.055), Vector3(0.048, 0.046, -0.050),
		Vector3(-0.052, 0.048, 0.0),    Vector3(0.0, 0.054, -0.005), Vector3(0.052, 0.048, 0.004),
		Vector3(-0.046, 0.046, 0.052),  Vector3(0.004, 0.050, 0.050), Vector3(0.048, 0.046, 0.054),
		Vector3(-0.026, 0.058, -0.025), Vector3(0.026, 0.058, -0.022), Vector3(0.0, 0.060, 0.026)
	]
	for i in range(slice_positions.size()):
		var sp: Vector3 = slice_positions[i]
		var p_node := Node3D.new()
		p_node.position = sp
		p_node.rotation_degrees = Vector3(float((i % 3) - 1) * 14.0, float(i * 37), float((i % 2) * 16 - 8))
		root.add_child(p_node)
		_add_cyl_band(p_node, 0.026, 0.010, Vector3.ZERO, rind_mat)
		_add_cyl_band(p_node, 0.021, 0.012, Vector3.ZERO, flesh_mat)
		for s_i in range(3):
			var ang := float(s_i) * TAU / 3.0
			_add_sphere(p_node, 0.0035, Vector3(cos(ang) * 0.009, 0.006, sin(ang) * 0.009), seed_mat)
			
	# 2 Whole Mini Gherkin Pickles (Kornişon Turşu) resting on top so it's 100% unmistakable!
	_add_capsule(root, 0.016, 0.095, Vector3(-0.025, 0.068, 0.015), rind_mat, Vector3(84.0, 28.0, 0.0))
	_add_capsule(root, 0.015, 0.088, Vector3(0.032, 0.066, -0.018), rind_mat, Vector3(86.0, -22.0, 0.0))
	return root

static func build_onion_prep_container(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color.from_string("#C8CFD4", Color.SILVER)
	steel_mat.roughness = 0.28
	steel_mat.metallic = 0.62
	var onion_skin_mat := StandardMaterial3D.new()
	onion_skin_mat.albedo_color = Color.from_string("#D47E38", Color.PERU)
	onion_skin_mat.roughness = 0.36
	onion_skin_mat.clearcoat_enabled = true
	onion_skin_mat.clearcoat = 0.35
	var white_onion_mat := StandardMaterial3D.new()
	white_onion_mat.albedo_color = Color.from_string("#F4EFE6", Color.OLD_LACE)
	white_onion_mat.roughness = 0.32
	var purple_ring_mat := StandardMaterial3D.new()
	purple_ring_mat.albedo_color = Color.from_string("#8E3B68", Color.MEDIUM_VIOLET_RED)
	purple_ring_mat.roughness = 0.30
	var caramelized_mat := StandardMaterial3D.new()
	caramelized_mat.albedo_color = Color.from_string("#B8621E", Color.CHOCOLATE)
	caramelized_mat.roughness = 0.22
	caramelized_mat.clearcoat_enabled = true
	caramelized_mat.clearcoat = 0.65
	var sprout_mat := StandardMaterial3D.new()
	sprout_mat.albedo_color = Color.from_string("#7A9E38", Color.OLIVE_DRAB)
	sprout_mat.roughness = 0.55
	
	# Stainless Steel Chef Onion Prep Tray (matching the left onion tray in Reference Image 2!)
	_add_rounded_box(root, Vector3(0.19, 0.036, 0.25), Vector3(0.0, 0.018, 0.0), steel_mat)
	for sx in [-0.088, 0.088]:
		_add_rounded_box(root, Vector3(0.014, 0.054, 0.25), Vector3(sx, 0.027, 0.0), steel_mat)
	for sz in [-0.118, 0.118]:
		_add_rounded_box(root, Vector3(0.19, 0.054, 0.014), Vector3(0.0, 0.027, sz), steel_mat)
	
	# Front of Tray: 2 Plump Whole 3D Bulb Onions (1 Golden-Brown + 1 Creamy-White, just like Reference Image 2!)
	var bulb1 := _add_sphere(root, 0.042, Vector3(-0.036, 0.054, -0.052), white_onion_mat, Vector3(1.05, 0.88, 1.05))
	_add_cyl_band(root, 0.008, 0.024, Vector3(-0.036, 0.092, -0.052), sprout_mat)
	var bulb2 := _add_sphere(root, 0.044, Vector3(0.038, 0.056, -0.042), onion_skin_mat, Vector3(1.05, 0.90, 1.05))
	_add_cyl_band(root, 0.009, 0.024, Vector3(0.038, 0.095, -0.042), onion_skin_mat)
	
	# Back/Top of Tray: Rich Mound of Sliced Purple-White & Glossy Caramelized Onion Rings!
	var ring_positions := [
		Vector3(-0.042, 0.046, 0.032), Vector3(0.015, 0.048, 0.028), Vector3(0.046, 0.046, 0.045),
		Vector3(-0.035, 0.052, 0.072), Vector3(0.022, 0.054, 0.075), Vector3(-0.008, 0.060, 0.052),
		Vector3(0.032, 0.060, 0.048),  Vector3(-0.028, 0.062, 0.042)
	]
	for i in range(ring_positions.size()):
		var rp: Vector3 = ring_positions[i]
		var rmat := caramelized_mat if (i % 2 == 0) else purple_ring_mat
		_add_torus(root, 0.015, 0.026, rp, rmat, Vector3(float((i % 3) - 1) * 16.0, float(i * 42), float((i % 2) * 18 - 9)))
	return root

static func build_active_bun_selector(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(1.0, 0.84, 0.22)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.76, 0.14)
	glow_mat.emission_energy_multiplier = 2.2
	
	# Glowing golden frame border around the selected bun slot
	_add_rounded_box(root, Vector3(0.145, 0.012, 0.012), Vector3(0.0, -0.025, -0.175), glow_mat)
	_add_rounded_box(root, Vector3(0.145, 0.012, 0.012), Vector3(0.0, -0.025, 0.175), glow_mat)
	_add_rounded_box(root, Vector3(0.012, 0.012, 0.36), Vector3(-0.068, -0.025, 0.0), glow_mat)
	_add_rounded_box(root, Vector3(0.012, 0.012, 0.36), Vector3(0.068, -0.025, 0.0), glow_mat)
	
	# Bobbing 3D Golden Pointer Arrow above the selected bun
	var arrow := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.055, 0.055, 0.022)
	arrow.mesh = pm
	arrow.position = Vector3(0.0, 0.17, 0.0)
	arrow.rotation_degrees = Vector3(0.0, 0.0, 180.0)
	arrow.material_override = glow_mat
	root.add_child(arrow)
	
	return {
		"root": root,
		"arrow": arrow
	}
