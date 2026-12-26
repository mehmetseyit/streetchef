extends Node3D

const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")

var lantern_root: Node3D = null
var awning_stripes: Array[MeshInstance3D] = []
var counter_meshes: Array[MeshInstance3D] = []
var tree_clusters: Array[Node3D] = []
var cloud_nodes: Array[Node3D] = []
var strolling_pedestrians: Array[Dictionary] = []
var diorama_cam: Camera3D = null
var sway_time: float = 0.0

func _ready() -> void:
	setup_lighting()
	setup_diorama_camera()
	build_sky_clouds()
	build_cobblestone_street()
	build_street_buildings()
	build_cafe_tables_and_props()
	build_lush_trees()
	build_overhead_bunting()
	build_cozy_cart()
	build_ambient_pedestrians()
	GameManager.upgrades_changed.connect(_on_upgrades_changed)
	GameManager.state_changed.connect(_on_game_state_changed)
	_on_upgrades_changed()
	_on_game_state_changed(GameManager.current_state)
	spawn_customer()

func _process(delta: float) -> void:
	sway_time += delta
	for i in range(tree_clusters.size()):
		var tc := tree_clusters[i]
		if tc:
			tc.rotation.z = sin(sway_time * 1.3 + float(i) * 1.4) * 0.028
			tc.rotation.x = cos(sway_time * 1.0 + float(i)) * 0.020
	for i in range(cloud_nodes.size()):
		var cl := cloud_nodes[i]
		if cl:
			cl.position.x += delta * (0.18 + float(i % 3) * 0.06)
			if cl.position.x > 38.0:
				cl.position.x = -38.0
	for ped in strolling_pedestrians:
		var node: Node3D = ped["node"]
		var rig: Dictionary = ped["rig"]
		var dir: float = ped["dir"]
		var spd: float = ped["speed"]
		var axis: String = ped.get("axis", "z")
		var min_b: float = ped.get("min_b", -11.5)
		var max_b: float = ped.get("max_b", 6.5)
		if axis == "z":
			node.position.z += dir * spd * delta
			if node.position.z > max_b:
				ped["dir"] = -1.0
				node.rotation_degrees.y = 180.0
			elif node.position.z < min_b:
				ped["dir"] = 1.0
				node.rotation_degrees.y = 0.0
		else:
			node.position.x += dir * spd * delta
			if node.position.x > max_b:
				ped["dir"] = -1.0
				node.rotation_degrees.y = -90.0
			elif node.position.x < min_b:
				ped["dir"] = 1.0
				node.rotation_degrees.y = 90.0
		var wt: float = sway_time * 6.5 + float(ped["phase"])
		rig["left_leg"].rotation.x = sin(wt) * 0.42
		rig["right_leg"].rotation.x = -sin(wt) * 0.42
		rig["left_arm"].rotation.x = -sin(wt) * 0.30
		rig["right_arm"].rotation.x = sin(wt) * 0.30
		rig["rig"].position.y = absf(sin(wt)) * 0.025
		
	if diorama_cam and GameManager.current_state == GameManager.GameState.MAIN_MENU:
		diorama_cam.position = Vector3(3.15 + sin(sway_time * 0.35) * 0.06, 3.18 + cos(sway_time * 0.25) * 0.03, 4.95)
		diorama_cam.look_at(Vector3(-0.45, 1.32, -0.15), Vector3.UP)

func setup_diorama_camera() -> void:
	diorama_cam = Camera3D.new()
	diorama_cam.name = "DioramaCamera"
	diorama_cam.fov = 37.0
	diorama_cam.position = Vector3(3.15, 3.18, 4.95)
	add_child(diorama_cam)
	diorama_cam.look_at(Vector3(-0.45, 1.32, -0.15), Vector3.UP)

func _on_game_state_changed(new_state: GameManager.GameState) -> void:
	if not diorama_cam:
		return
	var player_node := get_node_or_null("Player") as Node3D
	if new_state == GameManager.GameState.MAIN_MENU:
		diorama_cam.make_current()
		if player_node:
			player_node.global_position = Vector3(-0.15, 0.06, -0.95)
			player_node.rotation_degrees = Vector3(0.0, 12.0, 0.0)
	elif new_state == GameManager.GameState.GAMEPLAY_ROAM and not GameManager.is_cooking_station_active:
		if player_node:
			if player_node.global_position.distance_to(Vector3(-0.15, 0.06, -0.95)) < 0.5:
				player_node.global_position = Vector3(0.0, 0.05, -1.55)
				player_node.rotation_degrees = Vector3(0.0, 180.0, 0.0)
			if player_node.has_node("SpringArm3D/Camera3D"):
				var p_cam: Camera3D = player_node.get_node("SpringArm3D/Camera3D")
				p_cam.make_current()

func setup_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 36.0, 0.0)
	sun.light_color = Color.from_string("#FFE9C2", Color(1.0, 0.92, 0.78))
	sun.light_energy = 1.22
	sun.shadow_enabled = true
	sun.shadow_blur = 2.1
	add_child(sun)
	
	var warm_fill := OmniLight3D.new()
	warm_fill.position = Vector3(-2.2, 2.6, 2.0)
	warm_fill.light_color = Color.from_string("#FFB266", Color.ORANGE)
	warm_fill.light_energy = 0.52
	warm_fill.omni_range = 9.0
	add_child(warm_fill)

func _make_mat(hex: String, rough: float = 0.70, metal: float = 0.0) -> StandardMaterial3D:
	return ProceduralAssets.create_cozy_clay_material(hex, rough, metal)

func _add_box_collider(parent: Node3D, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var col := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	col.shape = sh
	col.position = Vector3.ZERO
	sb.add_child(col)
	parent.add_child(sb)
	return sb

func _add_cyl_collider(parent: Node3D, radius: float, h: float, pos: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = h
	col.shape = sh
	sb.add_child(col)
	parent.add_child(sb)
	return sb

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ProceduralAssets.create_beveled_box_mesh(size)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	if with_collision:
		_add_box_collider(parent, size, pos, rot_deg)
	return mi

func _add_quad(parent: Node3D, size: Vector2, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, with_collision: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = 32
	cm.rings = 4
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	if with_collision:
		_add_cyl_collider(parent, maxf(top_r, bot_r), h, pos)
	return mi

func build_sky_clouds() -> void:
	var cloud_mat := _make_mat("#FFF9F0", 0.90)
	var cloud_positions := [
		Vector3(-6.5, 9.5, -19.0),
		Vector3(1.2, 10.8, -21.0),
		Vector3(9.5, 9.8, -18.0),
		Vector3(-2.5, 8.2, -16.0),
		Vector3(-5.0, 10.2, 22.0),
		Vector3(4.5, 9.6, 21.0)
	]
	for cpos in cloud_positions:
		var c_root := Node3D.new()
		c_root.position = cpos
		var puffs := [
			{"off": Vector3(0.0, 0.0, 0.0), "r": 1.6},
			{"off": Vector3(-1.3, -0.25, 0.2), "r": 1.2},
			{"off": Vector3(1.3, -0.2, -0.1), "r": 1.25},
			{"off": Vector3(0.5, 0.55, 0.2), "r": 1.1}
		]
		for p in puffs:
			var sp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = p["r"]
			sm.height = p["r"] * 1.55
			sp.mesh = sm
			sp.position = p["off"]
			sp.material_override = cloud_mat
			c_root.add_child(sp)
		add_child(c_root)
		cloud_nodes.append(c_root)

func build_cobblestone_street() -> void:
	var ground_body := StaticBody3D.new()
	ground_body.name = "SidewalkBody"
	ground_body.position = Vector3(0.0, -0.2, 0.0)
	
	var ground_col := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(56.0, 0.4, 52.0)
	ground_col.shape = ground_box
	ground_body.add_child(ground_col)
	
	# Dark mortar bed underneath the beveled 3D cobblestones so each stone pops with deep 3D relief!
	var mortar_base_mat := _make_mat("#6E655D", 0.90)
	_add_box(ground_body, Vector3(56.0, 0.4, 52.0), Vector3.ZERO, mortar_base_mat)
	add_child(ground_body)
	
	# Warm Sunlit Cream-Beige Sidewalk Slabs & Curbs (matching Reference Image!)
	var sw_mat1 := _make_mat("#E5D8C6", 0.74)
	var sw_mat2 := _make_mat("#DBCBB7", 0.76)
	var curb_mat := _make_mat("#D1C2AE", 0.72)
	var sub_sw_mat := _make_mat("#BFAEA0", 0.84)
	
	# 1. North Townhouse Sidewalk Promenade right under & behind the Cart (z = -2.4 to +1.38)
	_add_box(self, Vector3(16.0, 0.08, 3.85), Vector3(-0.4, 0.04, -0.52), sub_sw_mat)
	for x_i in range(-8, 8):
		var cx := float(x_i) * 0.92
		_add_box(self, Vector3(0.89, 0.12, 0.26), Vector3(cx, 0.06, 1.38), curb_mat)
		for row_i in range(4):
			var sz := 0.85 - float(row_i) * 0.88
			var t_mat := sw_mat1 if ((x_i + row_i) % 2 == 0) else sw_mat2
			_add_box(self, Vector3(0.89, 0.11, 0.85), Vector3(cx, 0.055, sz), t_mat)
			
	# 2. Left Sidewalk Promenade
	_add_box(self, Vector3(6.2, 0.08, 22.0), Vector3(-5.0, 0.04, 2.0), sub_sw_mat)
	for z_i in range(2, 12):
		var cz := float(z_i) * 0.85
		_add_box(self, Vector3(0.28, 0.12, 0.82), Vector3(-2.15, 0.06, cz), curb_mat)
		for col_i in range(3):
			var sx := -2.82 - float(col_i) * 0.92
			var t_mat := sw_mat1 if ((z_i + col_i) % 2 == 0) else sw_mat2
			_add_box(self, Vector3(0.88, 0.11, 0.81), Vector3(sx, 0.055, cz), t_mat)
	
	# 3. South Promenade Sidewalk across from the Cart (z = 7.2 to 9.2)
	_add_box(self, Vector3(24.0, 0.08, 5.2), Vector3(0.5, 0.04, 9.8), sub_sw_mat)
	for x_i in range(-10, 12):
		var cx := float(x_i) * 0.85
		_add_box(self, Vector3(0.82, 0.12, 0.28), Vector3(cx, 0.06, 7.25), curb_mat)
		for row_i in range(2):
			var sz := 7.85 + float(row_i) * 0.90
			var t_mat := sw_mat1 if ((x_i + row_i) % 2 == 0) else sw_mat2
			_add_box(self, Vector3(0.81, 0.11, 0.85), Vector3(cx, 0.055, sz), t_mat)
	
	# 4. Plump Beveled 3D Cobblestone Street Grid (z = 1.62 to 7.02)
	var cobble_mats := [
		_make_mat("#ABA095", 0.76),
		_make_mat("#9C9186", 0.80),
		_make_mat("#B8ADA2", 0.74),
		_make_mat("#8F847A", 0.82)
	]
	for gz in range(5, 21):
		for gx in range(-4, 15):
			var stagger := 0.22 if (gz % 2 == 0) else 0.0
			var cx := float(gx) * 0.44 + stagger
			var cz := float(gz) * 0.33
			if cx > -1.92 and cx < 6.8 and cz > 1.56 and cz < 7.05:
				var cmat: StandardMaterial3D = cobble_mats[absi(gx * 5 + gz * 3) % 4]
				_add_box(self, Vector3(0.39, 0.058, 0.27), Vector3(cx, 0.029, cz), cmat)
	
	# Map Perimeter Colliders
	var bounds := [
		{"pos": Vector3(0.0, 2.0, -2.32), "size": Vector3(24.0, 4.0, 0.3)},
		{"pos": Vector3(0.0, 2.0, 9.6), "size": Vector3(32.0, 4.0, 0.6)},
		{"pos": Vector3(-7.6, 2.0, 0.0), "size": Vector3(0.6, 4.0, 32.0)},
		{"pos": Vector3(7.6, 2.0, 0.0), "size": Vector3(0.6, 4.0, 32.0)}
	]
	for b in bounds:
		_add_box_collider(self, b["size"], b["pos"])

func _add_window_with_flowerbox(pos: Vector3, rot_y: float, frame_mat: Material, glass_mat: Material, _shutter_mat: Material = null, has_flowers: bool = true) -> void:
	var w_root := Node3D.new()
	w_root.position = pos
	w_root.rotation_degrees.y = rot_y
	var dark_casement := _make_mat("#453832", 0.62)
	var sill_mat := _make_mat("#D68C58", 0.65)
	_add_box(w_root, Vector3(0.88, 1.32, 0.16), Vector3.ZERO, dark_casement)
	_add_box(w_root, Vector3(0.72, 1.14, 0.19), Vector3.ZERO, glass_mat)
	# Multi-pane casement crossbars matching the reference townhouses!
	_add_box(w_root, Vector3(0.74, 0.045, 0.22), Vector3(0.0, 0.12, 0.0), dark_casement)
	_add_box(w_root, Vector3(0.045, 1.16, 0.22), Vector3.ZERO, dark_casement)
	_add_box(w_root, Vector3(0.98, 0.08, 0.26), Vector3(0.0, -0.66, 0.05), sill_mat)
	if has_flowers:
		var box_mat := _make_mat("#C86D38", 0.64)
		var leaf_m := _make_mat("#529E36", 0.65)
		var fl_cols := [_make_mat("#F7C838", 0.52), _make_mat("#C88CE8", 0.52), _make_mat("#F288AF", 0.52)]
		_add_box(w_root, Vector3(0.86, 0.18, 0.22), Vector3(0.0, -0.58, 0.15), box_mat)
		for f_i in range(5):
			var fx := -0.32 + float(f_i) * 0.16
			_add_cyl(w_root, 0.09, 0.08, 0.11, Vector3(fx, -0.45, 0.15), leaf_m)
			_add_cyl(w_root, 0.055, 0.055, 0.08, Vector3(fx, -0.38, 0.16), fl_cols[f_i % 3])
	add_child(w_root)

func build_street_buildings() -> void:
	var orange_mat := _make_mat("#F08C22", 0.55)
	var orange_dark := _make_mat("#D16E10", 0.58)
	var teal_shop_mat := _make_mat("#2C758A", 0.55)
	var teal_dark := _make_mat("#1E5768", 0.58)
	var ochre_shop_mat := _make_mat("#D99B26", 0.56)
	var ochre_dark := _make_mat("#9E6B14", 0.60)
	var coral_shop_mat := _make_mat("#E06D58", 0.55)
	var coral_dark := _make_mat("#B54B38", 0.58)
	var sage_shop_mat := _make_mat("#4A7856", 0.56)
	var sage_dark := _make_mat("#2E5238", 0.60)
	var lavender_shop := _make_mat("#6E5A8A", 0.56)
	var lavender_dark := _make_mat("#4D3C66", 0.60)
	var burgundy_shop := _make_mat("#8C2D38", 0.56)
	var burgundy_dark := _make_mat("#5E1922", 0.60)
	var cream_wall := _make_mat("#EBDAC6", 0.72)
	var warm_stucco := _make_mat("#F2E3CE", 0.70)
	var brick_mat := ProceduralAssets.create_brick_material("#C25B38", "#DED5C9")
	var dark_brick_mat := ProceduralAssets.create_brick_material("#A84B2C", "#D6CBBF")
	var roof_slate := _make_mat("#5E524C", 0.78)
	var roof_terra := _make_mat("#B55534", 0.72)
	var green_cafe := _make_mat("#35592C", 0.62)
	var win_frame := _make_mat("#F5F0E6", 0.48)
	var shutter_teal := _make_mat("#3B7A8C", 0.58)
	var shutter_green := _make_mat("#3E6B48", 0.58)
	
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color.from_string("#52748C", Color.BLUE)
	glass_mat.roughness = 0.18
	glass_mat.metallic = 0.35
	
	# =========================================================================
	# 1. LEFT STREET BLOCK (West Side: BOULANGERIE, CONFISERIE, FROMAGERIE, GALERIE)
	# =========================================================================
	# 1A. Golden-Orange Shopfront ("BOULANGERIE", z = 2.0)
	_add_box(self, Vector3(3.2, 4.0, 4.2), Vector3(-5.1, 2.0, 2.0), orange_mat, Vector3.ZERO, true)
	_add_box(self, Vector3(3.5, 0.48, 4.4), Vector3(-4.95, 3.85, 2.0), orange_dark)
	_add_box(self, Vector3(3.7, 0.20, 4.6), Vector3(-4.85, 4.18, 2.0), orange_mat)
	for pz in [0.1, 1.9, 3.7]:
		_add_box(self, Vector3(0.35, 3.5, 0.36), Vector3(-3.45, 1.75, pz), orange_dark, Vector3.ZERO, true)
	_add_box(self, Vector3(0.15, 2.6, 3.2), Vector3(-3.52, 1.55, 1.9), glass_mat)
	var shop_lbl1 := Label3D.new()
	shop_lbl1.text = "BOULANGERIE"
	shop_lbl1.font_size = 28
	shop_lbl1.modulate = Color.from_string("#FFF6E5", Color.WHITE)
	shop_lbl1.position = Vector3(-3.18, 3.85, 1.5)
	shop_lbl1.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(shop_lbl1)
	
	# 1B. Teal-Blue Shopfront ("PATISSERIE", z = -2.3)
	_add_box(self, Vector3(3.2, 3.7, 4.6), Vector3(-5.2, 1.85, -2.3), teal_shop_mat, Vector3.ZERO, true)
	_add_box(self, Vector3(3.5, 0.44, 4.8), Vector3(-5.05, 3.55, -2.3), teal_dark)
	for pz in [-4.2, -2.2, -0.3]:
		_add_box(self, Vector3(0.32, 3.3, 0.34), Vector3(-3.55, 1.65, pz), teal_dark, Vector3.ZERO, true)
	_add_box(self, Vector3(0.15, 2.4, 3.4), Vector3(-3.62, 1.45, -2.3), glass_mat)
	var shop_lbl2 := Label3D.new()
	shop_lbl2.text = "CONFISERIE"
	shop_lbl2.font_size = 24
	shop_lbl2.modulate = Color.from_string("#E8F8FF", Color.WHITE)
	shop_lbl2.position = Vector3(-3.28, 3.55, -2.3)
	shop_lbl2.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(shop_lbl2)
	
	# 1C. Warm Ochre & Timber Shopfront ("FROMAGERIE", z = -7.2)
	_add_box(self, Vector3(3.2, 3.8, 5.0), Vector3(-5.2, 1.9, -7.2), ochre_shop_mat, Vector3.ZERO, true)
	_add_box(self, Vector3(3.5, 0.44, 5.2), Vector3(-5.05, 3.65, -7.2), ochre_dark)
	for pz in [-9.4, -7.2, -5.0]:
		_add_box(self, Vector3(0.32, 3.4, 0.34), Vector3(-3.55, 1.70, pz), ochre_dark, Vector3.ZERO, true)
	_add_box(self, Vector3(0.15, 2.4, 3.8), Vector3(-3.62, 1.48, -7.2), glass_mat)
	var shop_lbl3 := Label3D.new()
	shop_lbl3.text = "FROMAGERIE"
	shop_lbl3.font_size = 24
	shop_lbl3.modulate = Color.from_string("#FFF8DC", Color.WHITE)
	shop_lbl3.position = Vector3(-3.28, 3.65, -7.2)
	shop_lbl3.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	add_child(shop_lbl3)
	
	# Upper floors above Left Street Block (set back so sky above cart stays open)
	_add_box(self, Vector3(3.6, 3.8, 16.0), Vector3(-6.6, 5.7, -2.5), brick_mat)
	for wz in [-8.0, -5.2, -2.4, 0.4, 3.0]:
		_add_window_with_flowerbox(Vector3(-4.75, 5.6, wz), 90.0, win_frame, glass_mat, shutter_teal, true)
	
	# =========================================================================
	# 2. RIGHT STREET BLOCK (East Side: CAFE DE LA PLACE & BISTRO LE JARDIN)
	# =========================================================================
	_add_box(self, Vector3(4.5, 3.2, 13.0), Vector3(6.8, 1.6, -1.5), green_cafe, Vector3.ZERO, true)
	_add_box(self, Vector3(4.7, 0.25, 13.2), Vector3(6.7, 3.25, -1.5), _make_mat("#26421F", 0.65))
	_add_box(self, Vector3(4.4, 3.0, 13.0), Vector3(6.9, 4.7, -1.5), brick_mat)
	
	for rz in [-5.2, 1.2]:
		var roof := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(4.7, 2.1, 5.6)
		roof.mesh = pm
		roof.position = Vector3(6.9, 7.25, rz)
		roof.material_override = roof_terra
		add_child(roof)
		_add_box(self, Vector3(0.55, 1.5, 0.55), Vector3(5.8, 7.6, rz - 1.4), dark_brick_mat)
		for wz in [-1.5, 0.0, 1.5]:
			_add_window_with_flowerbox(Vector3(4.68, 4.7, rz + wz), -90.0, win_frame, glass_mat, null, false)
	
	# Red-and-white striped cafe awning on the right green shop
	var red_mat := _make_mat("#E0533C", 0.48)
	var white_mat := _make_mat("#FFF8EB", 0.48)
	for s_i in range(7):
		var smat := red_mat if (s_i % 2 == 0) else white_mat
		_add_box(self, Vector3(1.10, 0.09, 0.45), Vector3(4.25, 2.88, -1.2 + float(s_i) * 0.45), smat, Vector3(0.0, 0.0, 24.0))
	
	# 2B. Right Foreground Corner Building ("BISTRO LE JARDIN", z = 6.2)
	_add_box(self, Vector3(4.4, 3.5, 4.2), Vector3(6.9, 1.75, 6.2), burgundy_shop, Vector3.ZERO, true)
	_add_box(self, Vector3(4.6, 0.35, 4.4), Vector3(6.8, 3.55, 6.2), burgundy_dark)
	_add_box(self, Vector3(4.2, 3.2, 4.0), Vector3(7.0, 5.1, 6.2), warm_stucco)
	_add_box(self, Vector3(0.16, 2.4, 3.0), Vector3(4.68, 1.5, 6.2), glass_mat)
	var bistro_lbl := Label3D.new()
	bistro_lbl.text = "BISTRO LE JARDIN"
	bistro_lbl.font_size = 22
	bistro_lbl.modulate = Color.from_string("#FFE8B8", Color.WHITE)
	bistro_lbl.position = Vector3(4.45, 3.55, 6.2)
	bistro_lbl.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	add_child(bistro_lbl)
	
	# =========================================================================
	# 3. SOUTH PROMENADE AVENUE (Across from the Cart at z = +10.8..+12.5!)
	#    Visible directly in front of the Chef when working at the cart or roaming!
	# =========================================================================
	var south_shops := [
		{
			"name": "PATISSERIE & GELATO",
			"pos": Vector3(-5.2, 1.9, 11.2),
			"size": Vector3(5.2, 3.8, 3.6),
			"mat": coral_shop_mat,
			"trim": coral_dark,
			"upper_mat": warm_stucco,
			"roof_mat": roof_slate,
			"awning_col": _make_mat("#F28C78", 0.45)
		},
		{
			"name": "LIBRAIRIE DU COIN",
			"pos": Vector3(0.2, 2.0, 11.4),
			"size": Vector3(5.4, 4.0, 3.6),
			"mat": sage_shop_mat,
			"trim": sage_dark,
			"upper_mat": brick_mat,
			"roof_mat": roof_terra,
			"awning_col": _make_mat("#3B6E4C", 0.45)
		},
		{
			"name": "FLEURISTE DE PARIS",
			"pos": Vector3(5.6, 1.9, 11.2),
			"size": Vector3(5.2, 3.8, 3.6),
			"mat": lavender_shop,
			"trim": lavender_dark,
			"upper_mat": cream_wall,
			"roof_mat": roof_slate,
			"awning_col": _make_mat("#7E649E", 0.45)
		}
	]
	for sh in south_shops:
		var spos: Vector3 = sh["pos"]
		var ssize: Vector3 = sh["size"]
		var front_z: float = spos.z - ssize.z * 0.5
		# Ground shopfront + collider
		_add_box(self, ssize, spos, sh["mat"], Vector3.ZERO, true)
		_add_box(self, Vector3(ssize.x + 0.3, 0.42, ssize.z + 0.3), Vector3(spos.x, ssize.y - 0.1, spos.z), sh["trim"])
		# Pilasters & shop window facing the cart (-Z direction)
		for px in [-ssize.x * 0.42, 0.0, ssize.x * 0.42]:
			_add_box(self, Vector3(0.34, ssize.y - 0.3, 0.32), Vector3(spos.x + px, (ssize.y - 0.3) * 0.5, front_z - 0.08), sh["trim"])
		_add_box(self, Vector3(ssize.x - 0.9, 2.3, 0.14), Vector3(spos.x, 1.45, front_z - 0.04), glass_mat)
		# Striped shopfront awning
		for a_i in range(6):
			var ax := spos.x - 1.8 + float(a_i) * 0.72
			var amat: Material = sh["awning_col"] if (a_i % 2 == 0) else white_mat
			_add_box(self, Vector3(0.70, 0.08, 0.95), Vector3(ax, 2.95, front_z - 0.45), amat, Vector3(-18.0, 0.0, 0.0))
		# Shop signboard
		var slbl := Label3D.new()
		slbl.text = sh["name"]
		slbl.font_size = 24
		slbl.modulate = Color.from_string("#FFF8EB", Color.WHITE)
		slbl.outline_size = 3
		slbl.outline_modulate = Color.from_string("#26201B", Color.BLACK)
		slbl.position = Vector3(spos.x, ssize.y - 0.08, front_z - 0.22)
		slbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		add_child(slbl)
		# Upper stories + pitched roof + windows with flowerboxes
		var up_pos := Vector3(spos.x, ssize.y + 1.85, spos.z + 0.2)
		_add_box(self, Vector3(ssize.x, 3.7, ssize.z), up_pos, sh["upper_mat"])
		var s_roof := MeshInstance3D.new()
		var s_pm := PrismMesh.new()
		s_pm.size = Vector3(ssize.x + 0.4, 2.1, ssize.z + 0.4)
		s_roof.mesh = s_pm
		s_roof.position = up_pos + Vector3(0.0, 2.9, 0.0)
		s_roof.material_override = sh["roof_mat"]
		add_child(s_roof)
		for wx in [-1.55, 0.0, 1.55]:
			_add_window_with_flowerbox(Vector3(spos.x + wx, ssize.y + 1.85, front_z + 0.12), 180.0, win_frame, glass_mat, shutter_green, true)
	
	# =========================================================================
	# 4. ICONIC 4-TOWNHOUSE BACKGROUND ROW RIGHT BEHIND THE CART (z = -2.35 facade)
	#    (Matching Reference Image: Coral Bistro -> Peach Bakery -> Mint-Sage Cafe -> Butter-Yellow Hotel!)
	# =========================================================================
	var bistro_coral := _make_mat("#E57E5B", 0.68)
	var bistro_trim := _make_mat("#C96342", 0.68)
	var peach_wall := _make_mat("#EB8E68", 0.68)
	var mint_cafe_wall := _make_mat("#6EB099", 0.68)
	var mint_cafe_trim := _make_mat("#54947E", 0.68)
	var hotel_yellow := _make_mat("#F2C264", 0.68)
	var hotel_trim := _make_mat("#D6A042", 0.68)
	var dark_casement := _make_mat("#423630", 0.62)
	var warm_door_mat := _make_mat("#8C4824", 0.58)
	var drainpipe_mat := _make_mat("#767C82", 0.42, 0.45)
	var iron_bracket_mat := _make_mat("#34383C", 0.45, 0.65)
	
	# 4A. Far-Left Sunlit Cream Background Building (x = -7.1, facade at z = -2.55)
	_add_box(self, Vector3(2.8, 6.2, 2.8), Vector3(-7.1, 3.1, -3.95), _make_mat("#F6E0BA", 0.70))
	
	# 4B. Building 1 (Left, x = -4.25): Warm Coral-Terracotta "BISTRO"
	_add_box(self, Vector3(2.9, 6.4, 2.8), Vector3(-4.25, 3.2, -3.75), bistro_coral)
	_add_box(self, Vector3(2.96, 0.16, 0.22), Vector3(-4.25, 2.62, -2.32), bistro_trim)
	# Ground-floor left wooden door + right wide bistro picture window
	_add_box(self, Vector3(0.84, 1.95, 0.14), Vector3(-5.05, 1.05, -2.33), _make_mat("#F0C8A0", 0.68))
	_add_box(self, Vector3(0.68, 1.82, 0.16), Vector3(-5.05, 1.02, -2.31), warm_door_mat)
	_add_box(self, Vector3(1.42, 1.32, 0.14), Vector3(-3.62, 1.38, -2.33), _make_mat("#F0C8A0", 0.68))
	_add_box(self, Vector3(1.24, 1.14, 0.17), Vector3(-3.62, 1.38, -2.31), glass_mat)
	_add_box(self, Vector3(1.26, 0.05, 0.20), Vector3(-3.62, 1.48, -2.29), dark_casement)
	# Cream "Bistro" banner frieze above storefront window
	_add_box(self, Vector3(1.12, 0.34, 0.12), Vector3(-3.62, 2.26, -2.30), _make_mat("#F5E4CA", 0.68))
	# Hanging "BISTRO" Hot Dog Sign on Iron Bracket (x = -2.92, y = 2.52, z = -1.88)
	_add_box(self, Vector3(0.06, 0.06, 0.62), Vector3(-2.92, 2.86, -2.04), iron_bracket_mat)
	_add_box(self, Vector3(0.46, 0.48, 0.06), Vector3(-2.92, 2.54, -1.88), _make_mat("#C87A48", 0.60), Vector3(0.0, 12.0, 0.0))
	var bistro_sign_mat := ProceduralAssets.create_bistro_sign_material()
	_add_quad(self, Vector2(0.40, 0.42), Vector3(-2.91, 2.54, -1.84), bistro_sign_mat, Vector3(0.0, 12.0, 0.0))
	# Upstairs windows with flower boxes
	_add_window_with_flowerbox(Vector3(-4.95, 3.65, -2.32), 0.0, win_frame, glass_mat, null, true)
	_add_window_with_flowerbox(Vector3(-3.55, 3.65, -2.32), 0.0, win_frame, glass_mat, null, true)
	
	# 4C. Building 2 (Center-Left, x = -1.65): Warm Peach-Coral Townhouse with Mint-Striped Window Awning
	_add_box(self, Vector3(2.3, 6.4, 2.8), Vector3(-1.65, 3.2, -3.75), peach_wall)
	# Ground-floor window + Mint & Cream Striped Awning right behind the Cart's Cab!
	_add_window_with_flowerbox(Vector3(-1.65, 1.55, -2.32), 0.0, win_frame, glass_mat, null, false)
	for aw_i in range(5):
		var aw_x := -2.05 + float(aw_i) * 0.20
		var aw_mat := _make_mat("#68B098" if (aw_i % 2 == 0) else "#FAF0E2", 0.58)
		_add_box(self, Vector3(0.205, 0.05, 0.44), Vector3(aw_x, 2.22, -2.14), aw_mat, Vector3(24.0, 0.0, 0.0))
		_add_cyl(self, 0.098, 0.098, 0.04, Vector3(aw_x, 2.11, -1.94), aw_mat, Vector3(90.0, 0.0, 0.0))
	# Upstairs windows with flower boxes
	_add_window_with_flowerbox(Vector3(-2.12, 3.52, -2.32), 0.0, win_frame, glass_mat, null, true)
	_add_window_with_flowerbox(Vector3(-1.12, 3.52, -2.32), 0.0, win_frame, glass_mat, null, true)
	
	# Vertical Grey Drainpipe #1 between Peach Townhouse & Mint-Sage Cafe (x = -0.48, z = -2.28)
	_add_cyl(self, 0.048, 0.048, 6.2, Vector3(-0.48, 3.1, -2.28), drainpipe_mat)
	for dp_y in [1.2, 2.6, 4.0, 5.2]:
		_add_cyl(self, 0.065, 0.065, 0.05, Vector3(-0.48, dp_y, -2.28), drainpipe_mat)
		
	# 4D. Building 3 (Center-Right, x = +0.78): Mint-Sage Green Cafe directly behind the Cart!
	_add_box(self, Vector3(2.5, 6.4, 2.8), Vector3(0.78, 3.2, -3.75), mint_cafe_wall)
	_add_box(self, Vector3(2.54, 0.14, 0.20), Vector3(0.78, 2.48, -2.32), mint_cafe_trim)
	# Ground-floor warm wooden cafe door & window visible behind the cart's fairy string lights
	_add_box(self, Vector3(0.92, 1.92, 0.16), Vector3(1.18, 1.02, -2.32), warm_door_mat)
	_add_box(self, Vector3(0.68, 0.72, 0.18), Vector3(1.18, 1.38, -2.30), glass_mat)
	# Upstairs windows with wooden flower boxes & yellow flowers
	_add_window_with_flowerbox(Vector3(0.22, 3.45, -2.32), 0.0, win_frame, glass_mat, null, true)
	_add_window_with_flowerbox(Vector3(1.36, 3.45, -2.32), 0.0, win_frame, glass_mat, null, true)
	
	# Vertical Grey Drainpipe #2 + Hanging Coffee Cup Sign (x = +2.04, z = -2.28)
	_add_cyl(self, 0.048, 0.048, 6.2, Vector3(2.04, 3.1, -2.28), drainpipe_mat)
	for dp_y in [1.2, 2.6, 4.0, 5.2]:
		_add_cyl(self, 0.065, 0.065, 0.05, Vector3(2.04, dp_y, -2.28), drainpipe_mat)
	# Hanging Coffee Cup Sign on Iron Bracket (x = +1.96, y = 2.38, z = -1.78)
	_add_box(self, Vector3(0.05, 0.05, 0.62), Vector3(1.96, 2.72, -2.02), iron_bracket_mat)
	_add_box(self, Vector3(0.44, 0.46, 0.06), Vector3(1.96, 2.38, -1.78), _make_mat("#E07848", 0.58), Vector3(0.0, -14.0, 0.0))
	var coffee_sign_mat := ProceduralAssets.create_coffee_cup_sign_material()
	_add_quad(self, Vector2(0.38, 0.40), Vector3(1.95, 2.38, -1.74), coffee_sign_mat, Vector3(0.0, -14.0, 0.0))
	
	# 4E. Building 4 (Right, x = +3.85): Golden Butter-Yellow "Hotel"
	_add_box(self, Vector3(3.6, 6.4, 2.8), Vector3(3.85, 3.2, -3.75), hotel_yellow)
	_add_box(self, Vector3(3.64, 0.16, 0.22), Vector3(3.85, 2.52, -2.32), hotel_trim)
	# Ground-floor left dark-framed window + right recessed mahogany "Hotel" entrance door
	_add_window_with_flowerbox(Vector3(2.82, 1.45, -2.32), 0.0, win_frame, glass_mat, null, false)
	_add_box(self, Vector3(1.06, 2.08, 0.16), Vector3(4.08, 1.08, -2.32), warm_door_mat)
	_add_box(self, Vector3(0.84, 1.88, 0.18), Vector3(4.08, 1.04, -2.30), _make_mat("#753818", 0.60))
	# Cream & Terracotta "Hotel" Plaque Sign above the entrance door
	_add_box(self, Vector3(0.96, 0.42, 0.12), Vector3(4.08, 2.32, -2.26), _make_mat("#E07848", 0.58))
	_add_box(self, Vector3(0.86, 0.32, 0.14), Vector3(4.08, 2.32, -2.25), _make_mat("#FAF0DE", 0.62))
	var hotel_lbl := Label3D.new()
	hotel_lbl.text = "Hotel"
	hotel_lbl.font_size = 34
	hotel_lbl.pixel_size = 0.0045
	hotel_lbl.modulate = Color.from_string("#C85A32", Color.CORAL)
	hotel_lbl.outline_size = 2
	hotel_lbl.outline_modulate = Color.from_string("#8C3818", Color.SADDLE_BROWN)
	hotel_lbl.position = Vector3(4.08, 2.32, -2.17)
	add_child(hotel_lbl)
	# Upstairs windows with flower boxes
	_add_window_with_flowerbox(Vector3(2.82, 3.45, -2.32), 0.0, win_frame, glass_mat, null, true)
	_add_window_with_flowerbox(Vector3(4.08, 3.45, -2.32), 0.0, win_frame, glass_mat, null, true)

func _add_slatted_bistro_set(pos: Vector3, rot_y: float = 0.0) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = rot_y
	add_child(root)
	
	var wood_light := _make_mat("#D98E46", 0.58)
	var wood_dark := _make_mat("#A86428", 0.64)
	var pot_mat := _make_mat("#C86432", 0.62)
	var leaf_mat := _make_mat("#56A334", 0.65)
	var flower_mat := _make_mat("#F7C838", 0.52)
	
	# Slatted Folding Wooden Table (4 tabletop slats + X-crossed folding legs)
	for s_i in range(4):
		var sz := -0.27 + float(s_i) * 0.18
		_add_box(root, Vector3(0.76, 0.04, 0.15), Vector3(0.0, 0.72, sz), wood_light)
	for lx in [-0.28, 0.28]:
		_add_box(root, Vector3(0.045, 0.78, 0.045), Vector3(lx, 0.36, 0.0), wood_dark, Vector3(22.0, 0.0, 0.0))
		_add_box(root, Vector3(0.045, 0.78, 0.045), Vector3(lx, 0.36, 0.0), wood_dark, Vector3(-22.0, 0.0, 0.0))
	# Cute Tiny Terracotta Flower Pot centerpiece on the table
	_add_cyl(root, 0.065, 0.045, 0.10, Vector3(0.0, 0.79, 0.0), pot_mat)
	_add_cyl(root, 0.055, 0.040, 0.08, Vector3(0.0, 0.86, 0.0), leaf_mat)
	_add_cyl(root, 0.038, 0.038, 0.05, Vector3(0.0, 0.91, 0.0), flower_mat)
	
	# 2 Slatted Wooden Folding Chairs on Left & Right
	for side in [-1.0, 1.0]:
		var ch := Node3D.new()
		ch.position = Vector3(side * 0.62, 0.0, 0.0)
		ch.rotation_degrees.y = -90.0 if side > 0.0 else 90.0
		root.add_child(ch)
		# Slatted seat
		for cs_i in range(3):
			_add_box(ch, Vector3(0.42, 0.035, 0.11), Vector3(0.0, 0.44, -0.11 + float(cs_i) * 0.11), wood_light)
		# X-crossed chair legs + backrest posts + 2 backrest slats
		for cx in [-0.18, 0.18]:
			_add_box(ch, Vector3(0.04, 0.50, 0.04), Vector3(cx, 0.22, 0.0), wood_dark, Vector3(20.0, 0.0, 0.0))
			_add_box(ch, Vector3(0.04, 0.86, 0.04), Vector3(cx, 0.42, -0.06), wood_dark, Vector3(-14.0, 0.0, 0.0))
		_add_box(ch, Vector3(0.42, 0.09, 0.035), Vector3(0.0, 0.76, -0.16), wood_light, Vector3(-14.0, 0.0, 0.0))
		_add_box(ch, Vector3(0.42, 0.07, 0.035), Vector3(0.0, 0.62, -0.13), wood_light, Vector3(-14.0, 0.0, 0.0))
		
	_add_box_collider(self, Vector3(1.55, 1.0, 0.95), pos + Vector3(0.0, 0.5, 0.0))

func _add_classic_lantern_streetlamp(lpos: Vector3) -> void:
	var iron_mat := _make_mat("#32363A", 0.48, 0.55)
	var lamp_glow_mat := StandardMaterial3D.new()
	lamp_glow_mat.albedo_color = Color(1.0, 0.94, 0.74)
	lamp_glow_mat.emission_enabled = true
	lamp_glow_mat.emission = Color(1.0, 0.86, 0.52)
	lamp_glow_mat.emission_energy_multiplier = 1.85
	
	# Tapered base & post
	_add_cyl(self, 0.12, 0.18, 0.36, lpos + Vector3(0.0, 0.18, 0.0), iron_mat)
	_add_cyl(self, 0.045, 0.072, 2.65, lpos + Vector3(0.0, 1.62, 0.0), iron_mat)
	_add_cyl(self, 0.10, 0.06, 0.06, lpos + Vector3(0.0, 2.95, 0.0), iron_mat)
	
	# 4-Sided Tapered Lantern Cage & Warm Glowing Core (matching Reference Image!)
	_add_cyl(self, 0.16, 0.11, 0.38, lpos + Vector3(0.0, 3.16, 0.0), lamp_glow_mat)
	for c_i in range(4):
		var ang := float(c_i) * PI * 0.5 + PI * 0.25
		var p_bot := lpos + Vector3(cos(ang) * 0.12, 2.96, sin(ang) * 0.12)
		var p_top := lpos + Vector3(cos(ang) * 0.18, 3.36, sin(ang) * 0.18)
		_add_rope(self, p_bot, p_top, iron_mat, 0.014)
	# Pyramid Lantern Cap & Top Finial
	var cap_mi := MeshInstance3D.new()
	var cap_pm := PrismMesh.new()
	cap_pm.size = Vector3(0.42, 0.16, 0.42)
	cap_mi.mesh = cap_pm
	cap_mi.position = lpos + Vector3(0.0, 3.44, 0.0)
	cap_mi.material_override = iron_mat
	add_child(cap_mi)
	_add_cyl(self, 0.015, 0.035, 0.09, lpos + Vector3(0.0, 3.55, 0.0), iron_mat)
	_add_cyl_collider(self, 0.20, 3.6, lpos + Vector3(0.0, 1.8, 0.0))

func build_cafe_tables_and_props() -> void:
	var pot_mat := _make_mat("#C86432", 0.62)
	var leaf_mat1 := _make_mat("#56A334", 0.65)
	var leaf_mat2 := _make_mat("#74C244", 0.62)
	var leaf_mat3 := _make_mat("#3D7D24", 0.68)
	
	# 1. Terracotta Flower Pots with Lush Leafy Plants (matching Reference Image positions!)
	var pot_locations := [
		Vector3(-3.75, 0.11, 0.18),
		Vector3(-4.18, 0.11, -1.75),
		Vector3(-2.35, 0.11, -1.75),
		Vector3(2.12, 0.11, -1.75),
		Vector3(-2.60, 0.11, 7.65),
		Vector3(2.85, 0.11, 7.65)
	]
	for pot_pos in pot_locations:
		_add_cyl(self, 0.24, 0.17, 0.42, pot_pos + Vector3(0.0, 0.21, 0.0), pot_mat)
		_add_cyl(self, 0.27, 0.25, 0.07, pot_pos + Vector3(0.0, 0.40, 0.0), pot_mat)
		_add_cyl_collider(self, 0.28, 1.05, pot_pos + Vector3(0.0, 0.52, 0.0))
		var bush_offs := [
			{"p": Vector3(0.0, 0.64, 0.0), "r": 0.22},
			{"p": Vector3(-0.12, 0.56, 0.10), "r": 0.17},
			{"p": Vector3(0.12, 0.58, -0.09), "r": 0.18},
			{"p": Vector3(-0.07, 0.78, -0.05), "r": 0.15},
			{"p": Vector3(0.08, 0.76, 0.07), "r": 0.15},
			{"p": Vector3(0.0, 0.88, 0.02), "r": 0.13}
		]
		for b_i in range(bush_offs.size()):
			var sp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			var rad: float = bush_offs[b_i]["r"]
			sm.radius = rad
			sm.height = rad * 2.1
			sp.mesh = sm
			sp.position = pot_pos + bush_offs[b_i]["p"]
			var lmat := leaf_mat1 if (b_i % 3 == 0) else (leaf_mat2 if (b_i % 3 == 1) else leaf_mat3)
			sp.material_override = lmat
			add_child(sp)
	
	# 2. Sidewalk A-Frame Chalkboard Signs (Left Sidewalk & Beside Cart Cab!)
	var wood_mat := _make_mat("#C9833E", 0.58)
	var dark_board := _make_mat("#262B30", 0.68)
	for af_pos in [Vector3(-4.85, 0.11, -0.25), Vector3(-1.82, 0.11, 0.42)]:
		var aframe := Node3D.new()
		aframe.position = af_pos
		aframe.rotation_degrees.y = 16.0
		_add_box(aframe, Vector3(0.50, 0.76, 0.045), Vector3(0.0, 0.38, 0.11), wood_mat, Vector3(-10.0, 0.0, 0.0))
		_add_box(aframe, Vector3(0.50, 0.76, 0.045), Vector3(0.0, 0.38, -0.11), wood_mat, Vector3(10.0, 0.0, 0.0))
		_add_box(aframe, Vector3(0.40, 0.58, 0.055), Vector3(0.0, 0.40, 0.12), dark_board, Vector3(-10.0, 0.0, 0.0))
		add_child(aframe)
		_add_box_collider(self, Vector3(0.55, 0.85, 0.40), af_pos + Vector3(0.0, 0.45, 0.0))
	
	# 3. Slatted Wooden Folding Bistro Tables & Chairs (exact Left Sidewalk & Right Foreground spots!)
	_add_slatted_bistro_set(Vector3(-2.95, 0.11, -0.82), 14.0)
	_add_slatted_bistro_set(Vector3(2.05, 0.02, 2.15), -18.0)
	_add_slatted_bistro_set(Vector3(-1.85, 0.11, 8.15), 0.0)
	_add_slatted_bistro_set(Vector3(1.85, 0.11, 8.15), 0.0)
	
	# 4. Classic 4-Sided Lantern Streetlamps (exact Left Sidewalk & Right Foreground spots!)
	var lamp_positions := [
		Vector3(-4.20, 0.11, 0.28),
		Vector3(2.42, 0.02, 1.52),
		Vector3(-3.8, 0.11, 7.35),
		Vector3(3.8, 0.11, 7.35)
	]
	for lpos in lamp_positions:
		_add_classic_lantern_streetlamp(lpos)

func build_ambient_pedestrians() -> void:
	# South Promenade Pedestrians visible across the street when cooking!
	var ped_configs := [
		{
			"pos": Vector3(-2.2, 0.13, 8.35),
			"rot_y": 90.0,
			"dir": 1.0,
			"speed": 0.52,
			"phase": 1.2,
			"axis": "x",
			"min_b": -6.0,
			"max_b": 6.0,
			"cfg": {
				"skin": "#E5A073",
				"hair": "#4A2C18",
				"shirt": "#F5EFE6",
				"outer": "#3B6E8C",
				"pants": "#364552",
				"shoes": "#261F1B",
				"has_jacket": true
			}
		},
		{
			"pos": Vector3(2.8, 0.13, 8.75),
			"rot_y": -90.0,
			"dir": -1.0,
			"speed": 0.48,
			"phase": 3.4,
			"axis": "x",
			"min_b": -6.0,
			"max_b": 6.0,
			"cfg": {
				"skin": "#D99164",
				"hair": "#1F1815",
				"shirt": "#F2C430",
				"outer": "#6E4778",
				"pants": "#4A6984",
				"shoes": "#2E221D",
				"long_hair": true,
				"has_jacket": true
			}
		}
	]
	for pc in ped_configs:
		var p_node := Node3D.new()
		p_node.position = pc["pos"]
		p_node.rotation_degrees.y = pc["rot_y"]
		add_child(p_node)
		var rig := ProceduralAssets.build_stylized_character(p_node, pc["cfg"])
		strolling_pedestrians.append({
			"node": p_node,
			"rig": rig,
			"dir": pc["dir"],
			"speed": pc["speed"],
			"phase": pc["phase"],
			"axis": pc["axis"],
			"min_b": pc["min_b"],
			"max_b": pc["max_b"]
		})

func build_lush_trees() -> void:
	var trunk_mat := _make_mat("#6B4226", 0.78)
	var leaf_mats := [
		_make_mat("#3E8A2A", 0.70),
		_make_mat("#5DAE3A", 0.66),
		_make_mat("#7CC64A", 0.62),
		_make_mat("#2F6E20", 0.74)
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	# Trees placed along the South Promenade so they never block the 4 iconic North Townhouses!
	var tree_cfgs := [
		{"pos": Vector3(-4.2, 0.0, 7.8), "h": 3.3, "rad": Vector3(1.5, 1.2, 1.4), "n": 65},
		{"pos": Vector3(4.2, 0.0, 7.8), "h": 3.3, "rad": Vector3(1.5, 1.2, 1.4), "n": 65}
	]
	for cfg in tree_cfgs:
		var t_root := Node3D.new()
		t_root.position = cfg["pos"]
		var h: float = cfg["h"]
		var lean: Vector3 = cfg.get("lean", Vector3.ZERO)
		_add_cyl(t_root, 0.12, 0.22, h, Vector3(0.0, h * 0.5, 0.0), trunk_mat, lean)
		_add_cyl(t_root, 0.26, 0.30, 0.18, Vector3(0.0, 0.09, 0.0), trunk_mat)
		_add_cyl_collider(self, 0.28, h, cfg["pos"] + Vector3(0.0, h * 0.5, 0.0))
		var canopy := Node3D.new()
		canopy.position = Vector3(0.0, h, 0.0) + cfg.get("canopy_off", Vector3.ZERO)
		var rad: Vector3 = cfg["rad"]
		var n: int = cfg["n"]
		for i in range(n):
			var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.8, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			var dist := pow(rng.randf(), 0.35)
			var p := Vector3(dir.x * rad.x, dir.y * rad.y, dir.z * rad.z) * dist
			var sp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			var r := rng.randf_range(0.22, 0.42)
			sm.radius = r
			sm.height = r * 1.75
			sm.radial_segments = 20
			sm.rings = 12
			sp.mesh = sm
			sp.position = p
			sp.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
			var shade := clampf((dir.y + 1.0) * 0.5 + rng.randf_range(-0.25, 0.25), 0.0, 0.999)
			var idx := 3 if shade < 0.25 else (0 if shade < 0.5 else (1 if shade < 0.78 else 2))
			sp.material_override = leaf_mats[idx]
			canopy.add_child(sp)
		t_root.add_child(canopy)
		add_child(t_root)
		tree_clusters.append(canopy)

func _add_rope(parent: Node3D, a: Vector3, b: Vector3, mat: Material, radius: float = 0.008) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.001:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	var y_axis := diff / length
	var x_axis := y_axis.cross(Vector3.FORWARD)
	if x_axis.length() < 0.01:
		x_axis = y_axis.cross(Vector3.RIGHT)
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	mi.transform = Transform3D(Basis(x_axis, y_axis, z_axis), (a + b) * 0.5)
	mi.material_override = mat
	parent.add_child(mi)

func _sag_point(a: Vector3, b: Vector3, t: float, sag: float) -> Vector3:
	var p := a.lerp(b, t)
	p.y -= sin(t * PI) * sag
	return p

func build_overhead_bunting() -> void:
	# Clean sky view matching Reference Image (no diagonal rope cutting across the townhouse facades)
	pass

func _add_decorative_bottle(parent: Node3D, pos: Vector3, hex_col: String) -> void:
	var b_mat := _make_mat(hex_col, 0.35)
	_add_cyl(parent, 0.042, 0.046, 0.18, pos + Vector3(0.0, 0.09, 0.0), b_mat)
	_add_cyl(parent, 0.024, 0.042, 0.03, pos + Vector3(0.0, 0.195, 0.0), b_mat)
	_add_cyl(parent, 0.005, 0.015, 0.045, pos + Vector3(0.0, 0.23, 0.0), b_mat)

func build_cozy_cart() -> void:
	var cart_root := Node3D.new()
	cart_root.name = "CozyCartVisuals"
	cart_root.position = Vector3(0.0, 0.0, -0.2)
	
	var teal_body_mat := _make_mat("#1F7E79", 0.52, 0.05)
	var cream_cab_mat := _make_mat("#F5EBDD", 0.56)
	var counter_wood_mat := _make_mat("#E29346", 0.52)
	var steel_top_mat := _make_mat("#C2C7CC", 0.36, 0.45)
	var vent_metal_mat := _make_mat("#AEB6BC", 0.34, 0.62)
	var dark_tire_mat := _make_mat("#26282A", 0.82)
	var hubcap_mat := _make_mat("#F4F0E8", 0.42, 0.10)
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.58, 0.74, 0.80, 0.48)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.16
	
	# 1. Spacious Beveled Teal Truck-Cart Body & Chef-Side Drawers
	_add_box(cart_root, Vector3(2.56, 0.84, 0.10), Vector3(0.0, 0.58, 0.62), teal_body_mat)
	_add_box(cart_root, Vector3(0.10, 0.84, 1.32), Vector3(1.26, 0.58, 0.0), teal_body_mat)
	_add_box(cart_root, Vector3(2.56, 0.84, 0.08), Vector3(0.0, 0.58, -0.60), teal_body_mat)
	_add_box(cart_root, Vector3(2.60, 0.08, 1.32), Vector3(0.0, 0.16, 0.0), teal_body_mat)
	
	# Chef-side (-Z) Left Grey Drawer & Right Brown Cabinet Door
	var grey_drawer_mat := _make_mat("#8C9296", 0.48, 0.20)
	var brown_door_mat := _make_mat("#7A3E18", 0.55)
	_add_box(cart_root, Vector3(0.72, 0.36, 0.04), Vector3(0.52, 0.74, -0.63), grey_drawer_mat)
	_add_box(cart_root, Vector3(0.18, 0.03, 0.04), Vector3(0.52, 0.78, -0.66), hubcap_mat)
	_add_box(cart_root, Vector3(0.84, 0.58, 0.04), Vector3(-0.42, 0.62, -0.63), brown_door_mat)
	
	# 2. Split Worktop: Brushed Stainless Inner Prep Surface (-Z) + Warm Honey Wood Outer Counter (+Z)
	var wood_top := _add_box(cart_root, Vector3(2.62, 0.07, 0.68), Vector3(0.0, 1.04, 0.32), counter_wood_mat)
	var right_ledge := _add_box(cart_root, Vector3(0.24, 0.07, 1.32), Vector3(1.20, 1.04, 0.0), counter_wood_mat)
	var front_customer_shelf := _add_box(cart_root, Vector3(0.78, 0.055, 0.22), Vector3(0.42, 0.92, 0.74), counter_wood_mat)
	counter_meshes.append_array([wood_top, right_ledge, front_customer_shelf])
	_add_box(cart_root, Vector3(2.60, 0.065, 0.68), Vector3(0.0, 1.04, -0.32), steel_top_mat)
	
	# Exterior Counter Details matching Reference Image:
	# - Yellow Mustard & Red Ketchup Bottles on the front wooden shelf
	_add_decorative_bottle(cart_root, Vector3(0.32, 0.945, 0.74), "#F2C422")
	_add_decorative_bottle(cart_root, Vector3(0.50, 0.945, 0.74), "#D93628")
	# - White Mayo Squeeze Bottle on the left front corner of the counter
	_add_decorative_bottle(cart_root, Vector3(-1.05, 1.075, 0.44), "#F5EFE2")
	# - Stack of 5 White Porcelain Plates + Brushed Steel Bread Warmer Box on the right counter edge
	for pl_i in range(5):
		_add_cyl(cart_root, 0.11, 0.085, 0.016, Vector3(0.66, 1.085 + float(pl_i) * 0.018, 0.36), hubcap_mat)
	_add_box(cart_root, Vector3(0.32, 0.18, 0.38), Vector3(0.98, 1.16, 0.26), steel_top_mat)
	_add_box(cart_root, Vector3(0.33, 0.08, 0.36), Vector3(0.98, 1.27, 0.25), vent_metal_mat, Vector3(14.0, 0.0, 0.0))
	
	# 3. Vintage Cream & Teal Mini-Truck Cab on the Left (x = -1.68)
	_add_box(cart_root, Vector3(0.82, 0.84, 1.32), Vector3(-1.68, 0.58, 0.0), teal_body_mat)
	_add_box(cart_root, Vector3(0.32, 0.66, 1.24), Vector3(-2.18, 0.49, 0.0), teal_body_mat)
	_add_box(cart_root, Vector3(0.80, 0.92, 1.28), Vector3(-1.66, 1.46, 0.0), cream_cab_mat)
	_add_box(cart_root, Vector3(0.84, 0.12, 1.30), Vector3(-1.66, 1.96, 0.0), cream_cab_mat)
	_add_box(cart_root, Vector3(0.04, 0.56, 1.08), Vector3(-2.07, 1.46, 0.0), glass_mat, Vector3(0.0, 0.0, -10.0))
	_add_box(cart_root, Vector3(0.56, 0.50, 1.31), Vector3(-1.68, 1.48, 0.0), glass_mat)
	var light_mat := _make_mat("#FFF6C8", 0.25)
	for hz in [-0.44, 0.44]:
		_add_cyl(cart_root, 0.085, 0.085, 0.06, Vector3(-2.34, 0.52, hz), light_mat, Vector3(0.0, 0.0, 90.0))
	_add_box(cart_root, Vector3(0.10, 0.11, 1.36), Vector3(-2.34, 0.24, 0.0), hubcap_mat)
	_add_box_collider(cart_root, Vector3(1.10, 2.0, 1.35), Vector3(-1.76, 1.0, 0.0))
	
	# 4. Rear White Bumper, License Plate & Red/Amber Taillights on Right End (+X = 1.32)
	_add_box(cart_root, Vector3(0.12, 0.12, 1.38), Vector3(1.32, 0.24, 0.0), hubcap_mat)
	_add_box(cart_root, Vector3(0.04, 0.14, 0.32), Vector3(1.34, 0.42, 0.0), hubcap_mat)
	var red_tl_mat := _make_mat("#D93426", 0.35)
	var amb_tl_mat := _make_mat("#F29B26", 0.35)
	for tz in [-0.48, 0.48]:
		_add_box(cart_root, Vector3(0.05, 0.16, 0.09), Vector3(1.33, 0.46, tz), red_tl_mat)
		_add_box(cart_root, Vector3(0.05, 0.08, 0.09), Vector3(1.33, 0.54, tz), amb_tl_mat)
	
	# 5. 4 Vintage Truck-Cart Wheels at the 4 Corners (with Curved Arches, Dark Tires & White Dish Rims!)
	for wx in [-1.62, 0.78]:
		_add_cyl(cart_root, 0.035, 0.035, 1.42, Vector3(wx, 0.28, 0.0), vent_metal_mat, Vector3(90.0, 0.0, 0.0))
		for wz in [-0.68, 0.68]:
			var sgn := 1.0 if wz > 0.0 else -1.0
			_add_cyl(cart_root, 0.35, 0.35, 0.16, Vector3(wx, 0.31, wz - sgn * 0.03), hubcap_mat, Vector3(90.0, 0.0, 0.0))
			_add_cyl(cart_root, 0.29, 0.29, 0.16, Vector3(wx, 0.28, wz), dark_tire_mat, Vector3(90.0, 0.0, 0.0))
			_add_cyl(cart_root, 0.18, 0.18, 0.18, Vector3(wx, 0.28, wz + sgn * 0.01), hubcap_mat, Vector3(90.0, 0.0, 0.0))
	
	# 6. 4 Cream Corner Awning Poles + Wide Pitched Coral & Cream Striped Scalloped Awning
	for px in [-1.24, 1.24]:
		for pz in [-0.58, 0.58]:
			_add_cyl(cart_root, 0.026, 0.026, 1.16, Vector3(px, 1.60, pz), cream_cab_mat)
	
	var num_stripes := 9
	var total_w := 2.58
	var stripe_w := total_w / float(num_stripes)
	for s_i in range(num_stripes):
		var sx := -1.29 + stripe_w * (float(s_i) + 0.5)
		var is_colored := (s_i % 2 == 0)
		var s_mat := _make_mat("#E4623E" if is_colored else "#FAF2E6", 0.58)
		var f_slope := _add_box(cart_root, Vector3(stripe_w + 0.005, 0.05, 0.74), Vector3(sx, 2.26, 0.32), s_mat, Vector3(16.0, 0.0, 0.0))
		var b_slope := _add_box(cart_root, Vector3(stripe_w + 0.005, 0.05, 0.74), Vector3(sx, 2.26, -0.32), s_mat, Vector3(-16.0, 0.0, 0.0))
		var f_val := _add_box(cart_root, Vector3(stripe_w + 0.004, 0.07, 0.04), Vector3(sx, 2.11, 0.66), s_mat)
		var f_flap := _add_cyl(cart_root, stripe_w * 0.49, stripe_w * 0.49, 0.04, Vector3(sx, 2.06, 0.66), s_mat, Vector3(90.0, 0.0, 0.0))
		var b_val := _add_box(cart_root, Vector3(stripe_w + 0.004, 0.07, 0.04), Vector3(sx, 2.11, -0.66), s_mat)
		var b_flap := _add_cyl(cart_root, stripe_w * 0.49, stripe_w * 0.49, 0.04, Vector3(sx, 2.06, -0.66), s_mat, Vector3(90.0, 0.0, 0.0))
		if is_colored:
			awning_stripes.append_array([f_slope, b_slope, f_val, f_flap, b_val, b_flap])
	
	# 7. Warm Glowing Fairy String Bulbs on the Right Side of the Awning
	var cord_mat := _make_mat("#2B2623", 0.7)
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.94, 0.68)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.84, 0.42)
	bulb_mat.emission_energy_multiplier = 3.2
	
	var side_a := Vector3(1.24, 2.06, -0.58)
	var side_b := Vector3(1.24, 2.06, 0.58)
	for s in range(10):
		_add_rope(cart_root, _sag_point(side_a, side_b, float(s) / 10.0, 0.09), _sag_point(side_a, side_b, float(s + 1) / 10.0, 0.09), cord_mat, 0.006)
	for b_i in range(4):
		var bt := (float(b_i) + 0.5) / 4.0
		var bpos := _sag_point(side_a, side_b, bt, 0.09) + Vector3(0.0, -0.035, 0.0)
		var bulb := MeshInstance3D.new()
		var b_sph := SphereMesh.new()
		b_sph.radius = 0.032
		b_sph.height = 0.068
		bulb.mesh = b_sph
		bulb.position = bpos
		bulb.material_override = bulb_mat
		cart_root.add_child(bulb)
	
	lantern_root = Node3D.new()
	lantern_root.position = Vector3(0.08, 1.98, 0.65)
	for i in range(6):
		var bulb := MeshInstance3D.new()
		var b_sph := SphereMesh.new()
		b_sph.radius = 0.038
		b_sph.height = 0.076
		bulb.mesh = b_sph
		bulb.position = Vector3(-0.75 + float(i) * 0.30, 0.0, 0.0)
		bulb.material_override = bulb_mat
		lantern_root.add_child(bulb)
	cart_root.add_child(lantern_root)
	
	var cart_light := OmniLight3D.new()
	cart_light.position = Vector3(0.08, 1.88, 0.12)
	cart_light.light_color = Color.from_string("#FFE4B5", Color.WHEAT)
	cart_light.light_energy = 0.72
	cart_light.light_specular = 0.0
	cart_light.omni_range = 3.0
	cart_root.add_child(cart_light)
	
	add_child(cart_root)

func _on_upgrades_changed() -> void:
	if lantern_root:
		lantern_root.visible = GameManager.has_lanterns
	var stripe_col := Color.from_string("#5B9E7D", Color.GREEN) if GameManager.active_awning_skin == "mint_pastel" else Color.from_string("#E0533C", Color.RED)
	for st in awning_stripes:
		if st and st.material_override is StandardMaterial3D:
			(st.material_override as StandardMaterial3D).albedo_color = stripe_col
	var wood_mat := ProceduralAssets.create_wood_plank_material("#5C3A21", "#2E1A0C", 5) if GameManager.active_wood_finish == "dark_walnut" else ProceduralAssets.create_wood_plank_material("#DF8026", "#6E330C", 5)
	for cm in counter_meshes:
		if cm:
			cm.material_override = wood_mat

func spawn_customer() -> void:
	var customer_scene := load("res://scenes/customer.tscn") as PackedScene
	if customer_scene:
		var customer := customer_scene.instantiate()
		add_child(customer)
