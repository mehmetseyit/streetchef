extends StaticBody3D

const ProceduralAssets = preload("res://scripts/world/procedural_assets.gd")

signal cooking_state_updated(state: Dictionary)

const MAX_BUN_SLOTS: int = 3

@onready var station_camera: Camera3D = $StationCamera
@onready var grill_mesh: MeshInstance3D = $GrillMesh
@onready var prompt_label: Label3D = $PromptLabel
@onready var grill_slots_root: Node3D = $GrillSlots
@onready var steam_particles: CPUParticles3D = $SteamParticles
@onready var bun_slot: Node3D = $BunSlot
@onready var bun_mesh: MeshInstance3D = $BunSlot/BunMesh
@onready var bun_sausage_mesh: MeshInstance3D = $BunSlot/BunSausageMesh
@onready var mustard_strip: MeshInstance3D = $BunSlot/MustardStrip
@onready var ketchup_strip: MeshInstance3D = $BunSlot/KetchupStrip
@onready var mayo_strip: MeshInstance3D = $BunSlot/MayoStrip
@onready var bbq_strip: MeshInstance3D = $BunSlot/BBQStrip
@onready var pickles_mesh: MeshInstance3D = $BunSlot/PicklesMesh
@onready var onions_mesh: MeshInstance3D = $BunSlot/OnionsMesh

var current_player: Node3D = null
var is_active: bool = false
var default_cam_transform: Transform3D

# 4 Griddle Slots
var grill_slots: Array[Dictionary] = []
var grill_sausages: Array[Dictionary] = []

# 3 Open Bun Assembly Slots on the Spacious Wooden Board + Active Selection Index
var bun_slots: Array[Dictionary] = []
var selected_bun_index: int = -1
var active_bun_selector: Dictionary = {}

# Customer Serving Plate right in front of the customer (+Z edge of counter)
var served_plate_slot: Dictionary = {}
var serving_plate_root: Node3D = null

# Tactile 3D Source Props on the Countertop
var bread_basket_node: Node3D = null
var sausage_pack_node: Node3D = null
var pickle_bowl_node: Node3D = null
var onion_bowl_node: Node3D = null
var bottle_nodes: Dictionary = {}

# First-Person Chef Forearms, Hands & Slotted Spatula
var fp_hands: Dictionary = {}

# Single subtle dynamic hover tooltip (only shown over the hovered 3D object, zero clutter!)
var hover_tooltip: Dictionary = {}
var hovered_action: Dictionary = {}

var status_feedback_msg: String = ""
var puff_clouds: Array[Node3D] = []
var puff_time: float = 0.0

func _ready() -> void:
	prompt_label.text = "[E] Tezgaha Geç"
	prompt_label.pixel_size = 0.0032
	prompt_label.font_size = 22
	prompt_label.outline_size = 5
	prompt_label.position = Vector3(0.0, 1.38, -0.45)
	
	# Spacious, wide-angle First-Person Chef Camera looking across the open 2.56m counter
	station_camera.position = Vector3(0.0, 1.62, -0.82)
	station_camera.fov = 62.0
	station_camera.look_at(Vector3(0.0, 1.18, 0.30), Vector3.UP)
	default_cam_transform = station_camera.transform
	
	_setup_soft_steam()
	_build_spacious_countertop_layout()
	_build_grill_slot_meshes()
	_build_high_poly_assembly_meshes()
	_build_serving_plate_and_hover_tooltip()
	fp_hands = ProceduralAssets.build_chef_fp_hands(self)
	fp_hands["left_hand"].position = Vector3(0.24, 1.18, -0.32)
	fp_hands["right_hand"].position = Vector3(-0.22, 1.18, -0.28)
	fp_hands["left_rest"] = fp_hands["left_hand"].position
	fp_hands["right_rest"] = fp_hands["right_hand"].position
	fp_hands["root"].visible = false
	
	reset_station()
	
	GameManager.day_ended.connect(func(_s): exit_station())
	GameManager.state_changed.connect(_on_game_state_changed)
	GameManager.order_created.connect(_on_order_created)
	GameManager.order_served.connect(_on_order_served)
	_on_game_state_changed(GameManager.current_state)

func _setup_soft_steam() -> void:
	if steam_particles:
		steam_particles.position = Vector3(-0.34, 1.26, 0.02)
		var qm := QuadMesh.new()
		qm.size = Vector2(0.28, 0.28)
		qm.material = ProceduralAssets.create_soft_steam_material()
		steam_particles.mesh = qm
	
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(0.99, 0.98, 0.96)
	puff_mat.roughness = 0.85
	puff_clouds.clear()
	for i in range(5):
		var cl := Node3D.new()
		cl.position = Vector3(-0.34 + float(i % 2) * 0.10, 1.28 + float(i) * 0.09, 0.02)
		add_child(cl)
		for sub in [
			{"p": Vector3(0.0, 0.0, 0.0), "r": 0.024},
			{"p": Vector3(0.016, 0.007, 0.005), "r": 0.018},
			{"p": Vector3(-0.015, 0.005, -0.005), "r": 0.017}
		]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = sub["r"]
			sm.height = sub["r"] * 2.0
			sm.radial_segments = 16
			sm.rings = 8
			mi.mesh = sm
			mi.position = sub["p"]
			mi.material_override = puff_mat
			cl.add_child(mi)
		puff_clouds.append(cl)

func _build_spacious_countertop_layout() -> void:
	# 1. Center-Right Cast-Iron Griddle (x = -0.34, z = 0.02)
	if grill_mesh:
		grill_mesh.position = Vector3(-0.34, 1.105, 0.02)
		grill_mesh.mesh = ProceduralAssets.create_beveled_box_mesh(Vector3(0.68, 0.085, 0.44))
		var casing_mat := ProceduralAssets.create_cozy_clay_material("#26282B", 0.45, 0.45)
		grill_mesh.material_override = casing_mat
		
		var iron_mat := ProceduralAssets.create_cozy_clay_material("#1E2023", 0.42, 0.70)
		var stainless_rim := ProceduralAssets.create_cozy_clay_material("#B0B8C0", 0.28, 0.65)
		
		# Stainless steel outer well perimeter
		var well_rim := MeshInstance3D.new()
		well_rim.mesh = ProceduralAssets.create_beveled_box_mesh(Vector3(0.64, 0.015, 0.40))
		well_rim.position = Vector3(0.0, 0.042, 0.0)
		well_rim.material_override = stainless_rim
		grill_mesh.add_child(well_rim)
		
		# Deep charcoal / embers heating plate under the grates (soft radiant heat glow, zero neon strips!)
		var glow_mat := StandardMaterial3D.new()
		glow_mat.albedo_color = Color.from_string("#1E100A", Color.BLACK)
		glow_mat.emission_enabled = true
		glow_mat.emission = Color.from_string("#B83610", Color.ORANGE_RED)
		glow_mat.emission_energy_multiplier = 0.55
		
		var plate := MeshInstance3D.new()
		plate.mesh = ProceduralAssets.create_beveled_box_mesh(Vector3(0.60, 0.012, 0.36))
		plate.position = Vector3(0.0, 0.044, 0.0)
		plate.material_override = glow_mat
		grill_mesh.add_child(plate)
		
		# 13 Seasoned Cast-Iron Grate Ribs with beveled tops
		for r_i in range(13):
			var rx := -0.270 + float(r_i) * 0.045
			var ridge := MeshInstance3D.new()
			ridge.mesh = ProceduralAssets.create_beveled_box_mesh(Vector3(0.016, 0.016, 0.35))
			ridge.position = Vector3(rx, 0.052, 0.0)
			ridge.material_override = iron_mat
			grill_mesh.add_child(ridge)
		
		var knob_mat := ProceduralAssets.create_cozy_clay_material("#B8B2A8", 0.38, 0.35)
		var knob := MeshInstance3D.new()
		var km := CylinderMesh.new()
		km.top_radius = 0.020
		km.bottom_radius = 0.022
		km.height = 0.022
		knob.mesh = km
		knob.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		knob.position = Vector3(0.26, -0.005, -0.225)
		knob.material_override = knob_mat
		grill_mesh.add_child(knob)
		
		var sw_mat := StandardMaterial3D.new()
		sw_mat.albedo_color = Color(0.95, 0.22, 0.16)
		sw_mat.emission_enabled = true
		sw_mat.emission = Color(0.95, 0.20, 0.12)
		sw_mat.emission_energy_multiplier = 1.4
		var sw := MeshInstance3D.new()
		var swm := BoxMesh.new()
		swm.size = Vector3(0.018, 0.012, 0.010)
		sw.mesh = swm
		sw.position = Vector3(0.20, -0.005, -0.222)
		sw.material_override = sw_mat
		grill_mesh.add_child(sw)
	
	if grill_slots_root:
		grill_slots_root.position = Vector3(-0.34, 1.185, 0.04)
	
	# 2. Compact Butcher Sausage Pack placed on the empty near-right counter space close to the chef!
	sausage_pack_node = ProceduralAssets.build_sausage_butcher_pack(self)
	sausage_pack_node.position = Vector3(-0.64, 1.082, -0.20)
	sausage_pack_node.rotation_degrees = Vector3(0.0, 16.0, 0.0)
	
	# 3. Center Chef's Warm Butcher Prep Board with Perimeter Juice Groove (x = +0.12, z = 0.02)
	var cb := get_node_or_null("CuttingBoardMesh") as MeshInstance3D
	if cb:
		cb.position = Vector3(0.12, 1.092, 0.02)
		cb.mesh = ProceduralAssets.create_beveled_box_mesh(Vector3(0.52, 0.032, 0.42))
		cb.material_override = ProceduralAssets.create_wood_plank_material("#DE8534", "#7E3B12", 4)
		
		# Carved perimeter groove in dark wood
		var groove_mat := ProceduralAssets.create_cozy_clay_material("#5E2D0E", 0.68)
		for gz_off in [-0.185, 0.185]:
			var gb := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.46, 0.003, 0.012)
			gb.mesh = bm
			gb.position = Vector3(0.0, 0.017, gz_off)
			gb.material_override = groove_mat
			cb.add_child(gb)
		for gx_off in [-0.235, 0.235]:
			var gb := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.012, 0.003, 0.38)
			gb.mesh = bm
			gb.position = Vector3(gx_off, 0.017, 0.0)
			gb.material_override = groove_mat
			cb.add_child(gb)
			
	if bun_slot:
		bun_slot.position = Vector3(0.12, 1.132, 0.02)
	
	# 4. Sleek Bakery Bun Tray (x = +0.52, z = 0.02) with 2 plump golden brioche buns (matching Reference Image 2!)
	bread_basket_node = ProceduralAssets.build_wicker_bread_basket(self)
	bread_basket_node.position = Vector3(0.52, 1.08, 0.02)
	
	# 5. Close, Tilted & Unmistakable Garnish Prep Pans on the Left Side:
	# Near-Left Onion Prep Tray with Whole 3D Onions + Caramelized Rings (x = +0.80, z = -0.20)
	onion_bowl_node = ProceduralAssets.build_onion_prep_container(self)
	onion_bowl_node.position = Vector3(0.80, 1.085, -0.20)
	onion_bowl_node.rotation_degrees = Vector3(-11.0, -14.0, 0.0)
	
	# Mid-Left Pickle Prep Pan with Chunky Green Pickle Slices + Whole Gherkins (x = +0.80, z = +0.10)
	pickle_bowl_node = ProceduralAssets.build_pickle_prep_container(self)
	pickle_bowl_node.position = Vector3(0.80, 1.085, 0.10)
	pickle_bowl_node.rotation_degrees = Vector3(-11.0, -10.0, 0.0)
	
	# 6. Squeeze Bottles Grouped Cleanly (Left: Ketchup & Mustard | Right: Mayo & BBQ)
	# Leaving the center customer view and serving plate completely open and unobstructed!
	bottle_nodes["ketchup"] = _build_squeeze_bottle(Vector3(0.54, 1.08, 0.32), Color.from_string("#D93426", Color.RED))
	bottle_nodes["mustard"] = _build_squeeze_bottle(Vector3(0.40, 1.08, 0.34), Color.from_string("#F2C418", Color.YELLOW))
	bottle_nodes["mayo"] = _build_squeeze_bottle(Vector3(-0.66, 1.08, 0.24), Color.from_string("#FAF6E6", Color.ANTIQUE_WHITE))
	bottle_nodes["bbq"] = _build_squeeze_bottle(Vector3(-0.78, 1.08, 0.20), Color.from_string("#661E14", Color.DARK_RED))

func _build_garnish_bowl(pos: Vector3, is_pickles: bool) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var bowl_mat := StandardMaterial3D.new()
	bowl_mat.albedo_color = Color(0.96, 0.94, 0.90)
	bowl_mat.roughness = 0.25
	
	var bowl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.078
	cm.bottom_radius = 0.056
	cm.height = 0.055
	cm.radial_segments = 28
	bowl.mesh = cm
	bowl.position = Vector3(0.0, 0.028, 0.0)
	bowl.material_override = bowl_mat
	root.add_child(bowl)
	
	if is_pickles:
		var p_fill := ProceduralAssets.build_pickle_medallions(root)
		p_fill.position = Vector3(0.0, -0.012, 0.0)
		p_fill.scale = Vector3(0.45, 1.0, 0.85)
	else:
		var o_fill := ProceduralAssets.build_onion_rings(root)
		o_fill.position = Vector3(0.0, -0.015, 0.0)
		o_fill.scale = Vector3(0.45, 1.0, 0.85)
	return root

func _build_squeeze_bottle(pos: Vector3, col: Color) -> Node3D:
	var b_root := Node3D.new()
	b_root.position = pos
	add_child(b_root)
	
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.28
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.65
	mat.clearcoat_roughness = 0.18
	
	var collar_mat := StandardMaterial3D.new()
	collar_mat.albedo_color = Color.from_string("#F8F3EA", Color.WHITE)
	collar_mat.roughness = 0.40
	
	# Contoured, slightly chubby cartoon squeeze bottle body (matching Reference Image 2!)
	var body_mid := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.038
	cm.bottom_radius = 0.042
	cm.height = 0.12
	cm.radial_segments = 28
	body_mid.mesh = cm
	body_mid.position = Vector3(0.0, 0.068, 0.0)
	body_mid.material_override = mat
	b_root.add_child(body_mid)
	
	# Rounded bottom base
	var bot_round := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.042
	sm.height = 0.035
	sm.radial_segments = 28
	bot_round.mesh = sm
	bot_round.position = Vector3(0.0, 0.016, 0.0)
	bot_round.material_override = mat
	b_root.add_child(bot_round)
	
	# Rounded top shoulder
	var top_shoulder := MeshInstance3D.new()
	var sm_top := SphereMesh.new()
	sm_top.radius = 0.038
	sm_top.height = 0.032
	sm_top.radial_segments = 28
	top_shoulder.mesh = sm_top
	top_shoulder.position = Vector3(0.0, 0.126, 0.0)
	top_shoulder.material_override = mat
	b_root.add_child(top_shoulder)
	
	# Ribbed Screw Collar / Ring
	var collar := MeshInstance3D.new()
	var col_m := CylinderMesh.new()
	col_m.top_radius = 0.024
	col_m.bottom_radius = 0.026
	col_m.height = 0.018
	col_m.radial_segments = 24
	collar.mesh = col_m
	collar.position = Vector3(0.0, 0.148, 0.0)
	collar.material_override = collar_mat
	b_root.add_child(collar)
	
	# Conical Squirt Nozzle
	var tip := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.005
	tm.bottom_radius = 0.018
	tm.height = 0.046
	tip.mesh = tm
	tip.position = Vector3(0.0, 0.176, 0.0)
	tip.material_override = mat
	b_root.add_child(tip)
	
	return b_root

func _create_hotdog_slot_rig(parent: Node3D, pos: Vector3, slot_scale: Vector3, rot_y: float = 90.0) -> Dictionary:
	var slot_root := Node3D.new()
	slot_root.position = pos
	slot_root.rotation_degrees = Vector3(0.0, rot_y, 0.0)
	slot_root.scale = slot_scale
	parent.add_child(slot_root)
	
	var b_rig := ProceduralAssets.build_high_poly_bun(slot_root)
	b_rig["root"].position = Vector3(0.0, -0.02, 0.0)
	b_rig["root"].visible = false
	
	var s_rig := ProceduralAssets.build_high_poly_sausage(slot_root)
	s_rig["root"].position = Vector3(0.0, 0.025, 0.0)
	s_rig["root"].visible = false
	
	var m_wave := ProceduralAssets.build_wavy_sauce_ribbon(slot_root, Color(0.96, 0.78, 0.14), -0.007, 0.0)
	m_wave.visible = false
	var k_wave := ProceduralAssets.build_wavy_sauce_ribbon(slot_root, Color(0.84, 0.12, 0.10), 0.007, 1.6)
	k_wave.visible = false
	var my_wave := ProceduralAssets.build_wavy_sauce_ribbon(slot_root, Color(0.99, 0.97, 0.85), -0.014, 3.1)
	my_wave.visible = false
	var bq_wave := ProceduralAssets.build_wavy_sauce_ribbon(slot_root, Color(0.30, 0.09, 0.05), 0.014, 4.5)
	bq_wave.visible = false
	var p_rig := ProceduralAssets.build_pickle_medallions(slot_root)
	p_rig.visible = false
	var o_rig := ProceduralAssets.build_onion_rings(slot_root)
	o_rig.visible = false
	
	return {
		"root": slot_root,
		"base_pos": pos,
		"bun_rig": b_rig,
		"sausage_rig": s_rig,
		"mustard_wave": m_wave,
		"ketchup_wave": k_wave,
		"mayo_wave": my_wave,
		"bbq_wave": bq_wave,
		"pickles_rig": p_rig,
		"onions_rig": o_rig,
		"has_bun": false,
		"bun_type": "classic",
		"sausage_doneness": -1.0,
		"protein_type": "beef_frank",
		"sauces": [],
		"garnishes": []
	}

func _build_high_poly_assembly_meshes() -> void:
	for legacy in [bun_mesh, bun_sausage_mesh, mustard_strip, ketchup_strip, mayo_strip, bbq_strip, pickles_mesh, onions_mesh]:
		if legacy:
			legacy.visible = false
	
	bun_slots.clear()
	# Clean 0.16m spacing between the 3 buns on the 0.50m wide wooden board!
	var x_offsets := [0.16, 0.0, -0.16]
	for i in range(MAX_BUN_SLOTS):
		var slot_dict := _create_hotdog_slot_rig(bun_slot, Vector3(x_offsets[i], 0.0, 0.0), Vector3(0.80, 0.84, 0.72), 90.0)
		bun_slots.append(slot_dict)
	
	# 3D Active Bun Selector (Glowing Golden Frame + Bobbing 3D Pointer Arrow above the selected hot dog!)
	active_bun_selector = ProceduralAssets.build_active_bun_selector(bun_slot)
	active_bun_selector["root"].visible = false

func _build_grill_slot_meshes() -> void:
	grill_slots.clear()
	grill_sausages.clear()
	# 4 well-spaced parallel grill slots across the griddle so each sausage is easy to click individually!
	var x_offsets := [0.21, 0.07, -0.07, -0.21]
	for i in range(4):
		var s_rig := ProceduralAssets.build_high_poly_sausage(grill_slots_root)
		s_rig["root"].position = Vector3(x_offsets[i], 0.0, 0.0)
		s_rig["root"].rotation_degrees = Vector3(0.0, 90.0, 0.0)
		s_rig["root"].scale = Vector3(0.90, 0.90, 0.90)
		s_rig["root"].visible = false
		grill_sausages.append(s_rig)
		grill_slots.append({
			"active": false,
			"progress": 0.0,
			"protein_type": "beef_frank",
			"chime_played": false
		})

func _build_serving_plate_and_hover_tooltip() -> void:
	# Porcelain Customer Serving Plate on the front-center counter (Click to serve the selected hot dog!)
	serving_plate_root = Node3D.new()
	serving_plate_root.position = Vector3(0.0, 1.082, 0.42)
	add_child(serving_plate_root)
	
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = Color(0.98, 0.97, 0.94)
	plate_mat.roughness = 0.15
	plate_mat.clearcoat_enabled = true
	plate_mat.clearcoat = 0.85
	plate_mat.clearcoat_roughness = 0.15
	
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color.from_string("#C86B30", Color.ORANGE)
	rim_mat.roughness = 0.28
	
	var plate_mi := MeshInstance3D.new()
	var pcm := CylinderMesh.new()
	pcm.top_radius = 0.170
	pcm.bottom_radius = 0.135
	pcm.height = 0.016
	pcm.radial_segments = 36
	plate_mi.mesh = pcm
	plate_mi.scale = Vector3(1.24, 1.0, 0.80)
	plate_mi.material_override = plate_mat
	serving_plate_root.add_child(plate_mi)
	
	var rim_mi := MeshInstance3D.new()
	var rcm := TorusMesh.new()
	rcm.inner_radius = 0.155
	rcm.outer_radius = 0.170
	rcm.rings = 32
	rcm.ring_segments = 14
	rim_mi.mesh = rcm
	rim_mi.position = Vector3(0.0, 0.008, 0.0)
	rim_mi.scale = Vector3(1.24, 0.45, 0.80)
	rim_mi.material_override = rim_mat
	serving_plate_root.add_child(rim_mi)
	
	served_plate_slot = _create_hotdog_slot_rig(serving_plate_root, Vector3(0.0, 0.036, 0.0), Vector3(0.86, 0.86, 0.82), 0.0)
	
	# Single subtle context tooltip pill (ONLY visible when hovering an object, zero screen clutter!)
	hover_tooltip = ProceduralAssets.build_floating_action_pill(self, "", "", Vector3.ZERO)
	hover_tooltip["root"].visible = false

func _on_order_created(_order: Dictionary) -> void:
	status_feedback_msg = ""
	_emit_state()

func _on_order_served(_is_correct: bool, _tip: float, _quality_label: String) -> void:
	_emit_state()

func clear_served_plate() -> void:
	_clear_single_slot(served_plate_slot)

func _on_game_state_changed(new_state: GameManager.GameState) -> void:
	if new_state == GameManager.GameState.MAIN_MENU:
		prompt_label.visible = false
		if not hover_tooltip.is_empty():
			hover_tooltip["root"].visible = false
		if not active_bun_selector.is_empty():
			active_bun_selector["root"].visible = false
		if not fp_hands.is_empty():
			fp_hands["root"].visible = false
		for i in range(grill_sausages.size()):
			grill_sausages[i]["root"].visible = (i < 3)
			_update_sausage_visual(grill_sausages[i], 0.92, "beef_frank")
		for i in range(bun_slots.size()):
			bun_slots[i]["bun_rig"]["root"].visible = (i < 2)
			bun_slots[i]["sausage_rig"]["root"].visible = (i == 0)
			if i == 0:
				_update_sausage_visual(bun_slots[i]["sausage_rig"], 0.95, "beef_frank")
				bun_slots[i]["mustard_wave"].visible = true
		if steam_particles:
			steam_particles.emitting = true
		for cl in puff_clouds:
			cl.visible = true
	elif new_state == GameManager.GameState.GAMEPLAY_ROAM and not is_active:
		prompt_label.visible = true
		if not hover_tooltip.is_empty():
			hover_tooltip["root"].visible = false
		if not active_bun_selector.is_empty():
			active_bun_selector["root"].visible = false
		if not fp_hands.is_empty():
			fp_hands["root"].visible = false
		var any_active := false
		for i in range(grill_slots.size()):
			grill_sausages[i]["root"].visible = grill_slots[i]["active"]
			if grill_slots[i]["active"]:
				any_active = true
		for slot in bun_slots:
			_refresh_slot_visuals(slot)
		_refresh_slot_visuals(served_plate_slot)
		if steam_particles:
			steam_particles.emitting = any_active
		for cl in puff_clouds:
			cl.visible = any_active

func interact(player: Node3D) -> void:
	if is_active or GameManager.current_state != GameManager.GameState.GAMEPLAY_ROAM:
		return
	current_player = player
	enter_station()

func enter_station() -> void:
	is_active = true
	prompt_label.visible = false
	current_player.set_interacting_state(true)
	
	station_camera.transform = default_cam_transform
	var target_global := station_camera.global_transform
	var player_cam: Camera3D = current_player.spring_arm.get_node("Camera3D")
	station_camera.global_transform = player_cam.global_transform
	station_camera.make_current()
	var tween := create_tween()
	tween.tween_property(station_camera, "global_transform", target_global, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	
	if not fp_hands.is_empty():
		fp_hands["root"].visible = true
	_update_selected_bun_visual()
	
	GameManager.is_cooking_station_active = true
	GameManager.change_state(GameManager.GameState.GAMEPLAY_COOKING)
	_emit_state()

func exit_station() -> void:
	if not is_active:
		return
	is_active = false
	prompt_label.visible = true
	if not hover_tooltip.is_empty():
		hover_tooltip["root"].visible = false
	if not active_bun_selector.is_empty():
		active_bun_selector["root"].visible = false
	if not fp_hands.is_empty():
		fp_hands["root"].visible = false
	station_camera.transform = default_cam_transform
	if current_player:
		current_player.spring_arm.get_node("Camera3D").make_current()
		current_player.set_interacting_state(false)
		current_player = null
	GameManager.is_cooking_station_active = false
	if GameManager.current_state == GameManager.GameState.GAMEPLAY_COOKING:
		GameManager.change_state(GameManager.GameState.GAMEPLAY_ROAM)

func _unhandled_input(event: InputEvent) -> void:
	if not is_active or GameManager.current_state != GameManager.GameState.GAMEPLAY_COOKING:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_update_hovered_object()
		if not hovered_action.is_empty():
			_execute_hovered_action(hovered_action)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F:
			_animate_hand_to(false, Vector3(0.0, 1.15, 0.48))
			ui_serve_order()
		elif event.keycode == KEY_TAB:
			_cycle_selected_bun()

func _cycle_selected_bun() -> void:
	var active_indices: Array[int] = []
	for i in range(bun_slots.size()):
		if bun_slots[i]["has_bun"]:
			active_indices.append(i)
	if active_indices.is_empty():
		selected_bun_index = -1
	else:
		var pos_in_list := active_indices.find(selected_bun_index)
		selected_bun_index = active_indices[(pos_in_list + 1) % active_indices.size()]
		AudioManager.play_ui_click()
	_update_selected_bun_visual()
	_emit_state()

func _ensure_valid_selected_bun() -> void:
	if selected_bun_index >= 0 and selected_bun_index < bun_slots.size() and bun_slots[selected_bun_index]["has_bun"]:
		return
	selected_bun_index = -1
	for i in range(bun_slots.size()):
		if bun_slots[i]["has_bun"]:
			selected_bun_index = i
			return

func _update_selected_bun_visual() -> void:
	_ensure_valid_selected_bun()
	for i in range(bun_slots.size()):
		var slot: Dictionary = bun_slots[i]
		var base_p: Vector3 = slot["base_pos"]
		if i == selected_bun_index and slot["has_bun"]:
			slot["root"].position = base_p + Vector3(0.0, 0.016, 0.0)
			slot["root"].scale = Vector3(0.88, 0.90, 0.80)
		else:
			slot["root"].position = base_p
			slot["root"].scale = Vector3(0.80, 0.82, 0.72)
			
	if not active_bun_selector.is_empty():
		if is_active and selected_bun_index >= 0 and selected_bun_index < bun_slots.size() and bun_slots[selected_bun_index]["has_bun"]:
			active_bun_selector["root"].visible = true
			var b_pos: Vector3 = bun_slots[selected_bun_index]["base_pos"]
			active_bun_selector["root"].position = b_pos + Vector3(0.0, 0.016, 0.0)
		else:
			active_bun_selector["root"].visible = false

func _get_dynamic_candidates() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	# 1. Sleek Bakery Bun Tray (Left of Cutting Board)
	list.append({
		"type": "basket",
		"pos": Vector3(0.52, 1.14, 0.02),
		"node": bread_basket_node,
		"label": "🥖 Ekmek Tepsisi (Tahtaya Ekmek Koy)"
	})
	# 2. Compact Butcher Sausage Pack (Near-Right empty counter corner close to Chef!)
	list.append({
		"type": "sausage_pack",
		"pos": Vector3(-0.64, 1.13, -0.20),
		"node": sausage_pack_node,
		"label": "🥩 Sosis Paketi (Izgaraya Sosis Koy)"
	})
	# 3. Individual Sausages on the Grill (or Empty Grill if none active)
	var any_grill_sausage := false
	for i in range(grill_slots.size()):
		if grill_slots[i]["active"]:
			any_grill_sausage = true
			var p: float = float(grill_slots[i]["progress"])
			var s_node: Node3D = grill_sausages[i]["root"]
			var s_world_local: Vector3 = grill_slots_root.position + s_node.position
			var status_txt := ("✨ Pişmiş Sosis %.0f%% (Seçili Ekmeğe Al)" % (p * 100.0)) if p >= 0.50 else ("🔥 Pişiyor... %.0f%%" % (p * 100.0))
			list.append({
				"type": "grill_sausage",
				"index": i,
				"pos": s_world_local,
				"node": s_node,
				"label": status_txt
			})
	if not any_grill_sausage:
		list.append({
			"type": "sausage_pack",
			"pos": Vector3(-0.34, 1.16, 0.04),
			"node": null,
			"label": "🔥 Izgara (Sosis Koy)"
		})
	# 4. Individual Buns on the Center Wooden Prep Board (Click to select which hot dog you're working on!)
	for i in range(bun_slots.size()):
		if bun_slots[i]["has_bun"]:
			var b_node: Node3D = bun_slots[i]["root"]
			var b_local: Vector3 = bun_slot.position + (bun_slots[i]["base_pos"] as Vector3)
			var is_sel := (i == selected_bun_index)
			var lbl := ("⭐ Seçili Hot Dog #%d" % (i + 1)) if is_sel else ("👉 Hot Dog #%d Seç" % (i + 1))
			list.append({
				"type": "select_bun",
				"index": i,
				"pos": b_local + Vector3(0.0, 0.04, 0.0),
				"node": b_node,
				"label": lbl
			})
	# 5. Squeeze Bottles on the Counter (Left: Ketchup & Mustard | Right: Mayo & BBQ)
	list.append({
		"type": "sauce", "sauce_id": "ketchup",
		"pos": Vector3(0.54, 1.20, 0.32), "node": bottle_nodes.get("ketchup"),
		"label": "🔴 Ketçap Şişesi (Seçili Ekmeğe Sık)"
	})
	list.append({
		"type": "sauce", "sauce_id": "mustard",
		"pos": Vector3(0.40, 1.20, 0.34), "node": bottle_nodes.get("mustard"),
		"label": "🟡 Hardal Şişesi (Seçili Ekmeğe Sık)"
	})
	list.append({
		"type": "sauce", "sauce_id": "mayo",
		"pos": Vector3(-0.66, 1.20, 0.24), "node": bottle_nodes.get("mayo"),
		"label": "⚪ Mayonez Şişesi (Seçili Ekmeğe Sık)"
	})
	list.append({
		"type": "sauce", "sauce_id": "bbq",
		"pos": Vector3(-0.78, 1.20, 0.20), "node": bottle_nodes.get("bbq"),
		"label": "🟤 BBQ Sos Şişesi (Seçili Ekmeğe Sık)"
	})
	# 6. Close, Tilted Pickle & Onion Prep Containers on the Left Side
	list.append({
		"type": "garnish", "garnish_id": "pickles",
		"pos": Vector3(0.80, 1.15, 0.10), "node": pickle_bowl_node,
		"label": "🥒 Dilim & Kornişon Turşu Kabı (Seçili Ekmeğe Ekle)"
	})
	list.append({
		"type": "garnish", "garnish_id": "caramelized_onion",
		"pos": Vector3(0.80, 1.15, -0.20), "node": onion_bowl_node,
		"label": "🧅 Karamelize & Halka Soğan Kabı (Seçili Ekmeğe Ekle)"
	})
	# 7. Customer Serving Plate at Front-Center (Clear View of Customer!)
	list.append({
		"type": "serve_plate",
		"pos": Vector3(0.0, 1.12, 0.42), "node": serving_plate_root,
		"label": "🍽️ Servis Tabağı [Sol Tık / F]: Seçili Hot Dog'u Servis Et"
	})
	return list

func _update_hovered_object() -> void:
	if not is_active or not station_camera:
		hovered_action = {}
		if not hover_tooltip.is_empty():
			hover_tooltip["root"].visible = false
		return
		
	var mouse_pos := get_viewport().get_mouse_position()
	var candidates := _get_dynamic_candidates()
	var best_cand: Dictionary = {}
	var best_dist := 95.0
	
	for c in candidates:
		var w_pos: Vector3 = to_global(c["pos"])
		if not station_camera.is_position_behind(w_pos):
			var screen_pt := station_camera.unproject_position(w_pos)
			var d := mouse_pos.distance_to(screen_pt)
			if d < best_dist:
				best_dist = d
				best_cand = c
				
	hovered_action = best_cand
	if not hover_tooltip.is_empty():
		if hovered_action.is_empty():
			hover_tooltip["root"].visible = false
		else:
			hover_tooltip["root"].visible = true
			hover_tooltip["root"].position = (hovered_action["pos"] as Vector3) + Vector3(0.0, 0.14, 0.0)
			var lbl: Label3D = hover_tooltip["label"]
			lbl.text = String(hovered_action["label"])
			var bg_mat: StandardMaterial3D = hover_tooltip["bg_mat"]
			bg_mat.albedo_color = Color(0.14, 0.16, 0.18, 0.88)

func _execute_hovered_action(act: Dictionary) -> void:
	var t := String(act.get("type", ""))
	var p: Vector3 = act.get("pos", Vector3.ZERO)
	match t:
		"basket":
			_animate_hand_to(false, p)
			var b_type := "sesame" if (GameManager.unlocked_buns.has("sesame") and Input.is_key_pressed(KEY_SHIFT)) else "classic"
			ui_take_bun(b_type)
		"sausage_pack":
			_animate_hand_to(true, p)
			var p_type := "smoked_artisan" if GameManager.unlocked_proteins.has("smoked_artisan") else "beef_frank"
			ui_place_sausage(p_type)
		"grill_sausage":
			_animate_hand_to(true, p)
			var g_idx: int = int(act.get("index", 0))
			_transfer_specific_grill_sausage(g_idx)
		"select_bun":
			_animate_hand_to(false, p)
			var b_idx: int = int(act.get("index", 0))
			if selected_bun_index == b_idx and float(bun_slots[b_idx]["sausage_doneness"]) < 0.0:
				# If clicking the already-selected empty bun, transfer best cooked sausage from grill if ready!
				_try_transfer_cooked_sausage_to_selected(0.50)
			else:
				selected_bun_index = b_idx
				AudioManager.play_ui_click()
				_update_selected_bun_visual()
				_emit_state()
		"sauce":
			var s_id := String(act.get("sauce_id", "mustard"))
			_animate_hand_to(s_id == "mayo" or s_id == "bbq", p)
			_animate_bottle_squirt(s_id)
			ui_add_sauce(s_id)
		"garnish":
			var g_id := String(act.get("garnish_id", "pickles"))
			_animate_hand_to(false, p)
			ui_add_garnish(g_id)
		"serve_plate":
			_animate_hand_to(false, p)
			ui_serve_order()

func _animate_hand_to(is_right_hand: bool, target_local_pos: Vector3) -> void:
	if fp_hands.is_empty():
		return
	var hand: Node3D = fp_hands["right_hand"] if is_right_hand else fp_hands["left_hand"]
	var rest_pos: Vector3 = fp_hands["right_rest"] if is_right_hand else fp_hands["left_rest"]
	var reach_pos := rest_pos.lerp(target_local_pos + Vector3(0.0, -0.02, -0.14), 0.55)
	var tw := create_tween()
	tw.tween_property(hand, "position", reach_pos, 0.11).set_trans(Tween.TRANS_SINE)
	tw.tween_property(hand, "position", rest_pos, 0.16).set_trans(Tween.TRANS_SINE)

func _animate_bottle_squirt(sauce_id: String) -> void:
	if not bottle_nodes.has(sauce_id):
		return
	var b_node: Node3D = bottle_nodes[sauce_id]
	var orig_pos := b_node.position
	var tw := create_tween()
	tw.tween_property(b_node, "position", orig_pos + Vector3(0.0, 0.12, -0.14), 0.12)
	tw.parallel().tween_property(b_node, "rotation_degrees:x", -55.0, 0.12)
	tw.tween_property(b_node, "position", orig_pos, 0.16)
	tw.parallel().tween_property(b_node, "rotation_degrees:x", 0.0, 0.16)

func _process(delta: float) -> void:
	if is_active:
		_update_hovered_object()
		if not active_bun_selector.is_empty() and active_bun_selector["root"].visible:
			var arrow: MeshInstance3D = active_bun_selector["arrow"]
			arrow.position.y = 0.165 + sin(puff_time * 4.5) * 0.018
			arrow.rotation_degrees.y += delta * 90.0
		
	var any_sizzling := false
	var highest_prog := 0.0
	var heat_rate: float = 0.16 * GameManager.grill_heat_speed
	
	for i in range(grill_slots.size()):
		var slot: Dictionary = grill_slots[i]
		if slot["active"]:
			any_sizzling = true
			var prog: float = minf(2.0, float(slot["progress"]) + delta * heat_rate)
			slot["progress"] = prog
			highest_prog = maxf(highest_prog, prog)
			_update_sausage_visual(grill_sausages[i], prog, String(slot["protein_type"]))
			if prog >= 0.85 and not slot["chime_played"]:
				slot["chime_played"] = true
				AudioManager.play_golden_chime()
				
	var show_puffs := any_sizzling or (GameManager.current_state == GameManager.GameState.MAIN_MENU)
	puff_time += delta * 1.4
	for i in range(puff_clouds.size()):
		var cl := puff_clouds[i]
		cl.visible = show_puffs
		if show_puffs:
			var cycle := fmod(puff_time + float(i) * 0.22, 1.0)
			cl.position.y = 1.24 + cycle * 0.36
			cl.position.x = -0.34 + sin(cycle * TAU + float(i)) * 0.06
			var sc := sin(cycle * PI) * 1.05
			cl.scale = Vector3(sc, sc, sc)
			
	if GameManager.current_state != GameManager.GameState.MAIN_MENU:
		if steam_particles:
			steam_particles.emitting = any_sizzling
			
	if any_sizzling and GameManager.is_day_active:
		AudioManager.set_sizzle_active(true, 0.9 + highest_prog * 0.25)
		if is_active:
			_emit_state()
	else:
		AudioManager.set_sizzle_active(false)
	
	if is_active and Input.is_action_just_pressed("cancel"):
		exit_station()

func _update_sausage_visual(s_rig: Dictionary, progress: float, p_type: String) -> void:
	if s_rig.is_empty():
		return
	var raw_col := Color(0.88, 0.42, 0.38) if p_type == "beef_frank" else Color(0.76, 0.32, 0.26)
	var peak_col := Color(0.68, 0.24, 0.12) if p_type == "beef_frank" else Color(0.52, 0.16, 0.08)
	var over_col := Color(0.22, 0.09, 0.05)
	var cur_col: Color
	if progress < 1.0:
		cur_col = raw_col.lerp(peak_col, progress)
	else:
		cur_col = peak_col.lerp(over_col, clampf((progress - 1.0) * 0.65, 0.0, 1.0))
	var sear_alpha := clampf((progress - 0.25) / 0.70, 0.0, 0.95)
	
	var shader_mat := s_rig.get("shader_mat") as ShaderMaterial
	if shader_mat:
		shader_mat.set_shader_parameter("body_color", cur_col)
		shader_mat.set_shader_parameter("sear_amount", sear_alpha)

func _refresh_slot_visuals(slot: Dictionary) -> void:
	if slot.is_empty():
		return
	var has_b: bool = bool(slot["has_bun"])
	var b_type: String = String(slot["bun_type"])
	slot["bun_rig"]["root"].visible = has_b
	if has_b:
		var c_mat := slot["bun_rig"]["crust_mat"] as StandardMaterial3D
		if c_mat:
			c_mat.albedo_color = Color(0.93, 0.60, 0.28) if b_type == "classic" else Color(0.84, 0.50, 0.22)
		slot["bun_rig"]["seeds_root"].visible = (b_type == "sesame")
	
	var has_s: bool = has_b and float(slot["sausage_doneness"]) >= 0.0
	slot["sausage_rig"]["root"].visible = has_s
	if has_s:
		_update_sausage_visual(slot["sausage_rig"], float(slot["sausage_doneness"]), String(slot["protein_type"]))
	
	var sauces: Array = slot["sauces"]
	var garnishes: Array = slot["garnishes"]
	slot["mustard_wave"].visible = has_b and sauces.has("mustard")
	slot["ketchup_wave"].visible = has_b and sauces.has("ketchup")
	slot["mayo_wave"].visible = has_b and sauces.has("mayo")
	slot["bbq_wave"].visible = has_b and sauces.has("bbq")
	slot["pickles_rig"].visible = has_b and garnishes.has("pickles")
	slot["onions_rig"].visible = has_b and (garnishes.has("caramelized_onion") or garnishes.has("crispy_shallots"))

func _copy_slot_state(src: Dictionary, dst: Dictionary) -> void:
	dst["has_bun"] = src["has_bun"]
	dst["bun_type"] = src["bun_type"]
	dst["sausage_doneness"] = src["sausage_doneness"]
	dst["protein_type"] = src["protein_type"]
	dst["sauces"] = (src["sauces"] as Array).duplicate()
	dst["garnishes"] = (src["garnishes"] as Array).duplicate()
	_refresh_slot_visuals(dst)

func _clear_single_slot(slot: Dictionary) -> void:
	if slot.is_empty():
		return
	slot["has_bun"] = false
	slot["bun_type"] = "classic"
	slot["sausage_doneness"] = -1.0
	slot["protein_type"] = "beef_frank"
	(slot["sauces"] as Array).clear()
	(slot["garnishes"] as Array).clear()
	_refresh_slot_visuals(slot)

func ui_place_sausage(protein_type: String = "beef_frank") -> void:
	status_feedback_msg = ""
	var cap: int = GameManager.grill_capacity
	for i in range(cap):
		if not grill_slots[i]["active"]:
			grill_slots[i]["active"] = true
			grill_slots[i]["progress"] = 0.0
			grill_slots[i]["protein_type"] = protein_type
			grill_slots[i]["chime_played"] = false
			grill_sausages[i]["root"].visible = true
			_update_sausage_visual(grill_sausages[i], 0.0, protein_type)
			AudioManager.play_ui_click()
			_emit_state()
			return
	status_feedback_msg = "🔥 Izgara dolu! (%d/%d Sosis)" % [cap, cap]
	_emit_state()

func ui_take_bun(type: String = "classic") -> void:
	status_feedback_msg = ""
	for i in range(bun_slots.size()):
		if not bun_slots[i]["has_bun"]:
			bun_slots[i]["has_bun"] = true
			bun_slots[i]["bun_type"] = type
			bun_slots[i]["sausage_doneness"] = -1.0
			bun_slots[i]["protein_type"] = "beef_frank"
			(bun_slots[i]["sauces"] as Array).clear()
			(bun_slots[i]["garnishes"] as Array).clear()
			_refresh_slot_visuals(bun_slots[i])
			selected_bun_index = i
			_update_selected_bun_visual()
			AudioManager.play_bun_open()
			_emit_state()
			return
	_cycle_selected_bun()
	status_feedback_msg = "🥖 Tahtada 3 ekmek var (Seçili: #%d)" % (selected_bun_index + 1)
	_emit_state()

func _transfer_specific_grill_sausage(g_idx: int) -> void:
	if g_idx < 0 or g_idx >= grill_slots.size() or not grill_slots[g_idx]["active"]:
		return
	var prog: float = float(grill_slots[g_idx]["progress"])
	if prog < 0.50:
		status_feedback_msg = "🔥 Bu sosis henüz çiğ (%.0f%%)! En az %%50 pişmesini bekle." % (prog * 100.0)
		_emit_state()
		return
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		status_feedback_msg = "🥖 Önce soldaki Ekmek Sepetine tıklayıp tahtaya ekmek koymalısın!"
		_emit_state()
		return
	# If the currently selected bun already has a sausage, find another empty bun on the board if available
	var target_bun := selected_bun_index
	if float(bun_slots[target_bun]["sausage_doneness"]) >= 0.0:
		for i in range(bun_slots.size()):
			if bun_slots[i]["has_bun"] and float(bun_slots[i]["sausage_doneness"]) < 0.0:
				target_bun = i
				selected_bun_index = i
				break
	if float(bun_slots[target_bun]["sausage_doneness"]) >= 0.0:
		status_feedback_msg = "🌭 Seçili ekmekte zaten sosis var! Başka bir ekmek seç veya yeni ekmek koy."
		_emit_state()
		return
	bun_slots[target_bun]["sausage_doneness"] = prog
	bun_slots[target_bun]["protein_type"] = String(grill_slots[g_idx]["protein_type"])
	grill_slots[g_idx]["active"] = false
	grill_slots[g_idx]["progress"] = 0.0
	grill_sausages[g_idx]["root"].visible = false
	_refresh_slot_visuals(bun_slots[target_bun])
	_update_selected_bun_visual()
	AudioManager.play_bun_open()
	status_feedback_msg = ""
	_emit_state()

func _try_transfer_cooked_sausage_to_selected(min_progress: float = 0.50) -> void:
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		return
	if float(bun_slots[selected_bun_index]["sausage_doneness"]) >= 0.0:
		return
	var best_grill := _find_best_grill_slot(min_progress)
	if best_grill != -1:
		_transfer_specific_grill_sausage(best_grill)

func _find_best_grill_slot(min_progress: float = 0.50) -> int:
	var best_idx := -1
	var best_score := -1.0
	for i in range(grill_slots.size()):
		if grill_slots[i]["active"]:
			var p: float = float(grill_slots[i]["progress"])
			if p < min_progress:
				continue
			var score := p
			if p >= 0.85 and p <= 1.15:
				score += 10.0
			elif p >= 0.50:
				score += 5.0
			if score > best_score:
				best_score = score
				best_idx = i
	return best_idx

func ui_add_sauce(sauce_id: String) -> void:
	status_feedback_msg = ""
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		status_feedback_msg = "🥖 Önce soldaki Ekmek Sepetine tıklayıp ekmek koymalısın!"
		_emit_state()
		return
	# If the selected bun doesn't have a sausage yet and a cooked sausage is ready on the grill, auto-transfer it!
	if float(bun_slots[selected_bun_index]["sausage_doneness"]) < 0.0:
		_try_transfer_cooked_sausage_to_selected(0.50)
	var sauces: Array = bun_slots[selected_bun_index]["sauces"]
	if not sauces.has(sauce_id):
		sauces.append(sauce_id)
	_refresh_slot_visuals(bun_slots[selected_bun_index])
	AudioManager.play_sauce_squirt()
	_emit_state()

func ui_add_garnish(garnish_id: String) -> void:
	status_feedback_msg = ""
	_ensure_valid_selected_bun()
	if selected_bun_index == -1:
		status_feedback_msg = "🥖 Önce soldaki Ekmek Sepetine tıklayıp ekmek koymalısın!"
		_emit_state()
		return
	if float(bun_slots[selected_bun_index]["sausage_doneness"]) < 0.0:
		_try_transfer_cooked_sausage_to_selected(0.50)
	var garnishes: Array = bun_slots[selected_bun_index]["garnishes"]
	if not garnishes.has(garnish_id):
		garnishes.append(garnish_id)
	_refresh_slot_visuals(bun_slots[selected_bun_index])
	AudioManager.play_bun_open()
	_emit_state()

func ui_serve_order() -> void:
	status_feedback_msg = ""
	if GameManager.current_customer_order.is_empty():
		status_feedback_msg = "⏳ Henüz sipariş veren müşteri yok! Hazırladığın ürünler tezgahta güvende."
		_emit_state()
		return
	
	_ensure_valid_selected_bun()
	if selected_bun_index != -1 and float(bun_slots[selected_bun_index]["sausage_doneness"]) < 0.0:
		_try_transfer_cooked_sausage_to_selected(0.50)
	
	# Prefer serving the currently selected bun if it has a cooked sausage; otherwise serve any ready bun
	var serve_idx := -1
	if selected_bun_index != -1 and bun_slots[selected_bun_index]["has_bun"] and float(bun_slots[selected_bun_index]["sausage_doneness"]) >= 0.50:
		serve_idx = selected_bun_index
	else:
		for i in range(bun_slots.size()):
			if bun_slots[i]["has_bun"] and float(bun_slots[i]["sausage_doneness"]) >= 0.50:
				serve_idx = i
				break
			
	if serve_idx == -1:
		if selected_bun_index == -1:
			status_feedback_msg = "🥖 Önce soldaki Ekmek Sepetine tıklayıp ekmek koymalısın!"
		elif _find_best_grill_slot(0.0) != -1:
			status_feedback_msg = "🔥 Sosis henüz pişmedi veya ekmeğe alınmadı! Pişmiş sosise tıkla."
		else:
			status_feedback_msg = "🥩 Sağdaki Sosis Paketine tıklayıp ızgarada sosis pişirmelisin!"
		_emit_state()
		return
	
	var served_slot: Dictionary = bun_slots[serve_idx]
	_copy_slot_state(served_slot, served_plate_slot)
	
	GameManager.deliver_sandwich({
		"has_bun": true,
		"bun_type": served_slot["bun_type"],
		"protein_type": served_slot["protein_type"],
		"sausage_doneness": served_slot["sausage_doneness"],
		"sauces": (served_slot["sauces"] as Array).duplicate(),
		"garnishes": (served_slot["garnishes"] as Array).duplicate()
	})
	
	_clear_single_slot(bun_slots[serve_idx])
	_compact_bun_slots()
	_update_selected_bun_visual()
	_emit_state()

func _compact_bun_slots() -> void:
	for i in range(bun_slots.size() - 1):
		if not bun_slots[i]["has_bun"] and bun_slots[i + 1]["has_bun"]:
			_copy_slot_state(bun_slots[i + 1], bun_slots[i])
			_clear_single_slot(bun_slots[i + 1])

func reset_station() -> void:
	for i in range(grill_slots.size()):
		grill_slots[i]["active"] = false
		grill_slots[i]["progress"] = 0.0
		grill_slots[i]["chime_played"] = false
		if i < grill_sausages.size() and not grill_sausages[i].is_empty():
			grill_sausages[i]["root"].visible = false
	AudioManager.set_sizzle_active(false)
	for slot in bun_slots:
		_clear_single_slot(slot)
	_clear_single_slot(served_plate_slot)
	selected_bun_index = -1
	_update_selected_bun_visual()
	status_feedback_msg = ""
	_emit_state()

func _emit_state() -> void:
	var active_grill_count := 0
	var primary_prog := 0.0
	for s in grill_slots:
		if s["active"]:
			active_grill_count += 1
			primary_prog = maxf(primary_prog, float(s["progress"]))
			
	var bun_count := 0
	var bun_summaries: Array[String] = []
	for i in range(bun_slots.size()):
		var b: Dictionary = bun_slots[i]
		if b["has_bun"]:
			bun_count += 1
			if primary_prog <= 0.0 and float(b["sausage_doneness"]) >= 0.0:
				primary_prog = float(b["sausage_doneness"])
			var sel_mark := "⭐" if i == selected_bun_index else ""
			var b_name := "Susamlı" if b["bun_type"] == "sesame" else "Klasik"
			var s_state := "Sosisli" if float(b["sausage_doneness"]) >= 0.0 else "Boş"
			var extras: Array = []
			for sc in b["sauces"]: extras.append(String(sc))
			for gr in b["garnishes"]: extras.append(String(gr))
			var extra_str := (" [" + ", ".join(extras) + "]") if not extras.is_empty() else ""
			bun_summaries.append("%s#%d %s (%s)%s" % [sel_mark, i + 1, b_name, s_state, extra_str])
			
	cooking_state_updated.emit({
		"is_sausage_on_grill": active_grill_count > 0,
		"active_grill_count": active_grill_count,
		"grill_capacity": GameManager.grill_capacity,
		"cooking_progress": primary_prog,
		"bun_count": bun_count,
		"max_buns": MAX_BUN_SLOTS,
		"selected_bun_index": selected_bun_index,
		"bun_summaries": bun_summaries,
		"feedback_msg": status_feedback_msg,
		"order_text": String(GameManager.current_customer_order.get("order_text", ""))
	})
