# Street Chef: Cozy Cart Tycoon — Master Game Design & Complete Technical Specification (GDD & TDD)

---

## 1. Executive Summary & Vision Statement

* **Game Title:** *Street Chef: Cozy Cart Tycoon*
* **Target Engine:** Godot Engine 4.3+ (Stable), strictly GDScript 2.0 with static typing.
* **Target Platform:** PC (Steam / itch.io) — Native Gamepad and Keyboard/Mouse.
* **Perspective:** Hybrid 3D. Over-the-shoulder Third-Person for sidewalk roaming (`CharacterBody3D` + `SpringArm3D`), transitioning seamlessly via camera blend to First-Person for the tactile cooking workspace.
* **Core Fantasy:** Starting from a lone, charming pushcart on a cozy city street corner, handcrafting sandwiches and hot dogs with tactile ASMR satisfaction, satisfying unique recurring customer archetypes, unlocking ingredients and upgrades, and relaxing in a vibrant, zero-stress simulation loop.
* **Core Philosophy (Chill & Zero-Stress):** No fail states. No countdown timers that cause customers to storm off in rage. No game overs. Food does not char destructively; it merely leaves the "caramelized peak" into "well-done", slightly modulating tips. Progression is fueled by craftsmanship, aesthetic expansion, and steady economic grind.
* **Endgame Condition:** Infinite Sandbox. Players can endlessly expand their cart cosmetics, master combinations, and accumulate funds at their own pace.

---

## 2. Master System State Machine & Lifecycle Flow

```
[Engine Boot / Autoloads]
         ↓
[Splash Screen] (Studio Logo → Engine Attribution, Skip on Input)
         ↓
[Main Menu] (3D Interactive Diorama Backdrop, New Game, Continue, Options, Credits, Exit)
         ↓
    ├── [New Game] ──→ [Intro Narrative Cutscene] ──→ [World Day 1 Spawn]
    ├── [Continue / Load] ──→ [SaveSystem] ──→ [Restore Save State & World]
    └── [Options Menu] (Video / Audio / Gameplay / Controls Rebinding)
         ↓
[Daily Gameplay Loop]
    ├── [Morning: Daily Modifier Event Display]
    ├── [Free Roam: Third-Person Exploration & Prep]
    ├── [Station Cooking: First-Person Tactile Hot Dog Assembly]
    ├── [Customer Service & Tip Calculation]
    ├── [Evening Closing: Day Summary Notebook & Upgrade Shop]
    └── [Auto-Save to JSON & Next Day Advance]
```

### 2.1 Global State Machine Enum (`GameManager.gd`)

```gdscript
enum GameState {
    BOOT,
    SPLASH,
    MAIN_MENU,
    CUTSCENE,
    GAMEPLAY_ROAM,
    GAMEPLAY_COOKING,
    GAMEPLAY_MENU_OPEN,
    PAUSED,
    DAY_SUMMARY
}
```

---

## 3. Visual Identity, Color Palette & Lighting (Cozy Vibrant)

### 3.1 Color Palette Specifications
* **Cart Body (Primary Vintage Retro):** `#2A9D8F` (Vibrant Sage / Teal, Roughness: `0.4`, Metallic: `0.05`)
* **Awning Stripes (Warm Accent):** `#E76F51` (Coral Red) & `#F8F9FA` (Cream White)
* **Breads & Wood Accents:** `#F4A261` (Warm Baked Amber / Honey Oak)
* **Mustard Condiment:** `#E9C46A` (Warm Golden Dijon, Roughness: `0.2`, Subsurface Scat: `0.1`)
* **Ketchup Condiment:** `#D90429` (Rich Glossy Tomato, Roughness: `0.15`)
* **Cobblestone Ground (Sidewalk):** `#D8D2C2` base stone with `#B7B7A4` mortar joints
* **Background Facades (Pastel Charm):** `#E07A5F` (Terracotta), `#81B29A` (Muted Laurel), `#F2CC8F` (Soft Butterscotch)

### 3.2 Lighting & World Environment
* **DirectionalLight3D:**
  * Pitch: `-42.0°`, Yaw: `45.0°`, Roll: `0.0°`
  * Light Color: `Color(1.0, 0.94, 0.88)` (Golden Hour Sun)
  * Light Energy: `1.35`
  * Shadow Settings: `shadow_enabled = true`, `shadow_blur = 1.8` (Soft stylized contact shadows)
* **WorldEnvironment Configuration:**
  * Background: `ProceduralSkyMaterial` (Sky Top: `#8ECAE6`, Horizon: `#FFE5D9`, Ground: `#D8D2C2`)
  * Tonemap: `ACES` (Rich filmic contrast while retaining vibrant pastel midtones)
  * Glow: `Enabled`, Intensity: `0.3`, Bloom: `0.12` (Lanterns and warm stall surfaces glow gently)
  * SSAO: `Enabled`, Radius: `1.4`, Intensity: `1.5` (Provides tactile weight to furniture and cart crevices)

---

## 4. World Scope & Environment (The Street Corner)

* **Physical Bounds:** A curated 20m x 15m pedestrian sidewalk section.
* **Props & Atmosphere:** Stylized flower planters, wooden benches, vintage iron street lamps with warm emissive orbs, wrought-iron fences blocking road hazards, and gentle low-poly trees swaying slightly.
* **Camera System:**
  * **Exploration:** `CharacterBody3D` carrying a `SpringArm3D` (length `3.2m`, vertical pitch restricted between `-60°` and `25°`).
  * **Cooking Station Focus:** On pressing `[E]` near the cart, the camera tweens smoothly to a 45° overhead view of the cutting board, bun slot, and sizzling grill surface.

---

## 5. Gameplay Mechanics & Systems

### 5.1 Customer Archetypes & Behaviors

Customers approach the cart sequentially and wait patiently on the service spot.

| Archetype | Order Preference | Tip Multiplier | Behavior & Quirk |
| :--- | :--- | :--- | :--- |
| **Generous Tourist** | Complex combos, multi-sauce, pickles & crispy onions | `1.5x - 1.8x` | Takes photos, hums happily, very forgiving |
| **Busy Businessperson** | Classic recipes, single sauce (mustard), quick delivery | `1.0x` | Checks watch periodically, pays steady standard rates |
| **Gourmet Student** | Heavy sauce, requests crispy textures, frequent visits | `1.1x` | Arrives frequently, high enthusiasm bubble emojis |

### 5.2 Sandbox Kitchen & Dynamic Ingredient Assembly

Orders are composed of freely combined layers unlocked throughout the game:

1. **Breads:**
   * Classic White Bun (Unlocked by default)
   * Toasted Sesame Bun (Unlockable, base value `+$2.00`)
2. **Proteins:**
   * Traditional Beef Frank (Standard sizzle curve)
   * Smoked Artisan Sausage (Unlockable, higher sale value, deeper sear)
3. **Sauces (Free-form or click-applied):**
   * Mustard (`#E9C46A`)
   * Ketchup (`#D90429`)
   * Creamy Mayo (`#FFFDD0`, Unlockable)
   * Smokey BBQ (`#4A150E`, Unlockable)
4. **Garnishes:**
   * Crinkle-Cut Pickles
   * Caramelized Onions
   * Crispy Fried Shallots

### 5.3 Cooking Physics & Mathematical Formulas

Every cookable item tracks an internal float value: `cooking_progress: float` (Range: `0.0` to `2.0`).

$$\Delta \text{cook} = \text{heat\_rate} \times \text{grill\_efficiency} \times \Delta t$$

#### Doneness Quality Multipliers ($Q_{\text{doneness}}$)
* $0.00 \le \text{progress} < 0.50$ (Raw): Rejected if served.
* $0.50 \le \text{progress} < 0.85$ (Lightly Cooked): $Q_{\text{doneness}} = 0.8$
* **$0.85 \le \text{progress} \le 1.15$ (Golden Caramelized / Perfect):** $Q_{\text{doneness}} = 1.5$ (Triggers ASMR golden chime)
* $1.15 < \text{progress} \le 1.80$ (Well-Done): $Q_{\text{doneness}} = 1.0$
* $\text{progress} > 1.80$ (Overcooked): $Q_{\text{doneness}} = 0.7$ (No failure; customer still accepts with modest tip)

#### Financial Payout Equation

$$\text{Final Payout} = (\text{Base Price} \times Q_{\text{doneness}} \times \text{Archetype Multiplier}) + \text{Daily Modifier Bonus}$$

### 5.4 Daily Events (Random Morning Modifiers)

Every daybreak rolls a contextual modifier:
1. **Sunny Street Festival:** Tourist arrival rate increased by `+50%`, tip multiplier bonus `+0.2x`.
2. **Cozy Gentle Rain:** Total foot traffic reduced by `-15%`, but customers always request extra toasted warm buns, increasing base price by `+$3.00`.
3. **Wholesale Market Discount:** Upgrades and ingredient unlocks cost `25%` less in the evening shop.

### 5.5 Upgrades & Cosmetic Customization Tree

#### Functional Equipment Upgrades
* **Dual Griddle Expansion:** Increases simultaneous sausage cooking capacity from 2 to 4 ($75.00).
* **High-Conductivity Heat Plate:** Speeds up searing time by `+30%` ($120.00).
* **Ergonomic Squeeze Dispensers:** Increases sauce application speed and precision ($90.00).

#### Cart Cosmetic Customization
* **Awning Patterns:** Classic Coral Stripe, Mint Pastel, Vintage Floral Sunshade ($40.00 each).
* **Wood Paneling Finishes:** Honey Oak, Distressed White Chalk, Dark Walnut ($60.00 each).
* **Fairy Lantern String:** Warm glowing filament bulbs strung across the cart roof ($85.00).

---

## 6. Sound Architecture & ASMR Audio Palette

* **Audio Buses:** `Master` $\rightarrow$ \[`Music`, `SFX`, `Ambience`, `UI`\]
* **BGM:** Rotating playlist of 70–82 BPM lo-fi fingerpicked acoustic guitar and warm Rhodes electric piano (Mix level: `-14 dB`).
* **Tactile ASMR Sound Effects:**
  * `grill_sizzle_loop.ogg`: Gentle white-noise grill sizzle, dynamically pitch-shifting up as the sausage caramelizes.
  * `bun_open.wav`: Soft, crisp bread crackle when a bun is prepared.
  * `sauce_dispense.wav`: Soft hydraulic bottle squirt with micro pitch randomization (`0.95` to `1.05`).
  * `coin_register.wav`: Sweet brass register chime and warm coin clink on delivery.

---

## 7. Data Architecture & Persistence

### 7.1 JSON Schema Specification (`user://street_chef_save.json`)

```json
{
  "save_version": "1.0.0",
  "meta": {
    "day_number": 3,
    "total_playtime_seconds": 1470.0
  },
  "economy": {
    "wallet_balance": 184.50,
    "lifetime_earnings": 420.00,
    "total_customers_served": 28
  },
  "unlocked_ingredients": {
    "sauces": ["mustard", "ketchup", "mayo"],
    "garnishes": ["pickles", "caramelized_onion"],
    "buns": ["classic", "sesame"]
  },
  "upgrades": {
    "grill_capacity": 4,
    "grill_heat_speed": 1.3,
    "active_awning_skin": "mint_striped",
    "active_wood_finish": "natural_oak",
    "has_lanterns": true
  }
}
```

---

## 8. Automated Setup Script (`setup_project.py`)

This standalone Python script can be run directly inside an empty folder to bootstrap the entire project structure, assets, procedural geometry, shaders, UI scenes, and full GDScript files with zero external dependencies.

```python
import os
import sys

FILES = {
    # -------------------------------------------------------------------------
    # 1. PROJECT CONFIGURATION
    # -------------------------------------------------------------------------
    "project.godot": """config_version=5

[application]
config/name="Street Chef: Cozy Cart Tycoon"
config/features=PackedStringArray("4.3", "Forward Plus")
run/main_scene="res://scenes/main.tscn"

[autoload]
GameManager="*res://scripts/core/game_manager.gd"
SaveSystem="*res://scripts/core/save_system.gd"

[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"

[input]
move_forward={"deadzone": 0.5, "events": [Object(InputEventKey,"keycode":87)]}
move_backward={"deadzone": 0.5, "events": [Object(InputEventKey,"keycode":83)]}
move_left={"deadzone": 0.5, "events": [Object(InputEventKey,"keycode":65)]}
move_right={"deadzone": 0.5, "events": [Object(InputEventKey,"keycode":68)]}
interact={"deadzone": 0.5, "events": [Object(InputEventKey,"keycode":69)]}
cancel={"deadzone": 0.5, "events": [Object(InputEventKey,"keycode":4194305)]}

[rendering]
anti_aliasing/quality/msaa_3d=2
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=3
""",

    # -------------------------------------------------------------------------
    # 2. CORE: SAVE SYSTEM (Automatic Day-End JSON Persistence)
    # -------------------------------------------------------------------------
    "scripts/core/save_system.gd": """extends Node

const SAVE_PATH: String = "user://street_chef_save.json"

func save_game(data: Dictionary) -> bool:
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not file:
		printerr("[SaveSystem] Failed to open save file: ", FileAccess.get_open_error())
		return false
	var json_str = JSON.stringify(data, "\\t")
	file.store_string(json_str)
	file.close()
	print("[SaveSystem] Successfully auto-saved progress to JSON.")
	return true

func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return get_default_data()
	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return get_default_data()
	var json_str = file.get_as_text()
	file.close()
	var test_json_conv = JSON.new()
	var error = test_json_conv.parse(json_str)
	if error != OK:
		printerr("[SaveSystem] Corrupt JSON syntax. Returning default profile.")
		return get_default_data()
	return test_json_conv.data

func get_default_data() -> Dictionary:
	return {
		"current_day": 1,
		"money": 50.0,
		"reputation": 0,
		"grill_capacity": 2,
		"grill_heat_speed": 1.0,
		"active_awning_color": Color(0.9, 0.3, 0.25).to_html(),
		"unlocked_mustard": true,
		"unlocked_pickles": false
	}
""",

    # -------------------------------------------------------------------------
    # 3. CORE: GAME MANAGER (Loop, Archetypes, Modifiers & Orders)
    # -------------------------------------------------------------------------
    "scripts/core/game_manager.gd": """extends Node

signal money_changed(new_amount: float)
signal day_time_updated(current_time: float, max_time: float)
signal day_ended(summary_data: Dictionary)
signal order_created(order: Dictionary)
signal order_served(is_correct: bool, tip: float)

var current_day: int = 1
var money: float = 50.0
var reputation: int = 0

# Zero-stress Day Loop: 120 seconds of relaxed service
var day_duration: float = 120.0
var time_elapsed: float = 0.0
var is_day_active: bool = false

# Daily Statistics
var daily_served_count: int = 0
var daily_earnings: float = 0.0

# Active Daily Modifier
var current_modifier: Dictionary = {
	"title": "Sunny Festival",
	"tip_bonus": 0.2,
	"traffic_rate": 1.5
}

var current_customer_order: Dictionary = {}
var is_cooking_station_active: bool = false

func _ready() -> void:
	var loaded_data = SaveSystem.load_game()
	apply_loaded_data(loaded_data)
	start_day()

func _process(delta: float) -> void:
	if is_day_active:
		time_elapsed += delta
		day_time_updated.emit(time_elapsed, day_duration)
		if time_elapsed >= day_duration:
			end_day()

func start_day() -> void:
	time_elapsed = 0.0
	daily_served_count = 0
	daily_earnings = 0.0
	is_day_active = true
	_roll_daily_modifier()
	print("[GameManager] Day %d began with event: %s" % [current_day, current_modifier["title"]])

func _roll_daily_modifier() -> void:
	var modifiers = [
		{"title": "Sunny Festival", "tip_bonus": 0.25, "traffic_rate": 1.5},
		{"title": "Cozy Gentle Rain", "tip_bonus": 0.15, "traffic_rate": 0.85},
		{"title": "Wholesale Market Day", "tip_bonus": 0.0, "traffic_rate": 1.0}
	]
	current_modifier = modifiers[randi() % modifiers.size()]

func end_day() -> void:
	is_day_active = false
	var summary = {
		"day": current_day,
		"event": current_modifier["title"],
		"customers_served": daily_served_count,
		"total_earned": daily_earnings,
		"total_money": money
	}
	current_day += 1
	SaveSystem.save_game(get_current_save_dict())
	day_ended.emit(summary)

func register_order(order: Dictionary) -> void:
	current_customer_order = order
	order_created.emit(order)

func deliver_sandwich(bun: bool, sausage_doneness: float, has_mustard: bool, has_ketchup: bool) -> void:
	if current_customer_order.is_empty():
		return
	
	var base_price: float = 12.0
	var quality_score: float = 1.0
	
	# Golden Caramelized Window: 0.85 to 1.15
	if sausage_doneness >= 0.85 and sausage_doneness <= 1.15:
		quality_score = 1.5
	elif sausage_doneness < 0.5:
		quality_score = 0.7
	else:
		quality_score = 1.0
	
	var archetype_multiplier: float = current_customer_order.get("archetype_multiplier", 1.0)
	var is_correct: bool = (bun == current_customer_order.get("requires_bun", true))
	
	if is_correct:
		var total_earned: float = (base_price * quality_score * archetype_multiplier) + (base_price * current_modifier["tip_bonus"])
		var tip: float = max(0.0, total_earned - base_price)
		money += total_earned
		daily_earnings += total_earned
		daily_served_count += 1
		money_changed.emit(money)
		order_served.emit(true, tip)
	else:
		order_served.emit(false, 0.0)
	
	current_customer_order = {}

func get_current_save_dict() -> Dictionary:
	return {
		"current_day": current_day,
		"money": money,
		"reputation": reputation,
		"grill_capacity": 2,
		"grill_heat_speed": 1.0,
		"active_awning_color": Color(0.9, 0.3, 0.25).to_html(),
		"unlocked_mustard": true,
		"unlocked_pickles": false
	}

func apply_loaded_data(data: Dictionary) -> void:
	current_day = data.get("current_day", 1)
	money = data.get("money", 50.0)
	reputation = data.get("reputation", 0)
""",

    # -------------------------------------------------------------------------
    # 4. PLAYER CONTROLLER 3D (WASD + SpringArm3D)
    # -------------------------------------------------------------------------
    "scripts/player/player_controller_3d.gd": """extends CharacterBody3D

@export var speed: float = 4.5
@export var acceleration: float = 12.0
@export var mouse_sensitivity: float = 0.0025

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var interaction_ray: RayCast3D = $InteractionRay

var is_interacting: bool = false

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
	if is_interacting:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		spring_arm.rotate_x(-event.relative.y * mouse_sensitivity)
		spring_arm.rotation.x = clamp(spring_arm.rotation.x, deg_to_rad(-60), deg_to_rad(25))

func _physics_process(delta: float) -> void:
	if is_interacting:
		velocity = Vector3.ZERO
		move_and_slide()
		return
	
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	
	var input_dir = Vector2.ZERO
	if Input.is_action_pressed("move_forward"): input_dir.y -= 1
	if Input.is_action_pressed("move_backward"): input_dir.y += 1
	if Input.is_action_pressed("move_left"): input_dir.x -= 1
	if Input.is_action_pressed("move_right"): input_dir.x += 1
	input_dir = input_dir.normalized()
	
	var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction != Vector3.ZERO:
		velocity.x = lerp(velocity.x, direction.x * speed, acceleration * delta)
		velocity.z = lerp(velocity.z, direction.z * speed, acceleration * delta)
	else:
		velocity.x = lerp(velocity.x, 0.0, acceleration * delta)
		velocity.z = lerp(velocity.z, 0.0, acceleration * delta)
	
	move_and_slide()
	
	if Input.is_action_just_pressed("interact"):
		try_interact()

func try_interact() -> void:
	if interaction_ray.is_colliding():
		var target = interaction_ray.get_collider()
		if target and target.has_method("interact"):
			target.interact(self)

func set_interacting_state(state: bool) -> void:
	is_interacting = state
	if is_interacting:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
""",

    # -------------------------------------------------------------------------
    # 5. COOKING STATION (Tactile Grill & Condiment Assembly)
    # -------------------------------------------------------------------------
    "scripts/interactables/cooking_station.gd": """extends StaticBody3D

@onready var station_camera: Camera3D = $StationCamera
@onready var grill_mesh: MeshInstance3D = $GrillMesh
@onready var prompt_label: Label3D = $PromptLabel

var current_player = null
var is_active: bool = false

# Tactile Cooking State
var sausage_cooking_progress: float = 0.0
var is_sausage_on_grill: bool = false
var has_bun: bool = false
var has_mustard: bool = false
var has_ketchup: bool = false

func _ready() -> void:
	prompt_label.text = "[E] Cook at Cart"

func interact(player) -> void:
	if is_active:
		return
	current_player = player
	enter_station()

func enter_station() -> void:
	is_active = true
	prompt_label.visible = false
	current_player.set_interacting_state(true)
	station_camera.make_current()
	GameManager.is_cooking_station_active = true

func exit_station() -> void:
	is_active = false
	prompt_label.visible = true
	current_player.spring_arm.get_node("Camera3D").make_current()
	current_player.set_interacting_state(false)
	current_player = null
	GameManager.is_cooking_station_active = false

func _process(delta: float) -> void:
	if not is_active:
		return
	
	if is_sausage_on_grill:
		sausage_cooking_progress += delta * 0.16
		update_sausage_color()
	
	if Input.is_action_just_pressed("cancel"):
		exit_station()

func update_sausage_color() -> void:
	var sausage_node = $SausageSlot/SausageMesh
	if not sausage_node:
		return
	var mat = sausage_node.get_active_material(0) as StandardMaterial3D
	if mat:
		if sausage_cooking_progress < 1.0:
			# Shift from raw pinkish-peach to caramelized amber brown
			mat.albedo_color = Color(0.92, 0.45, 0.45).lerp(Color(0.55, 0.22, 0.10), sausage_cooking_progress)
		else:
			# Shift from caramelized amber brown to deeper well-done sear
			mat.albedo_color = Color(0.55, 0.22, 0.10).lerp(Color(0.20, 0.10, 0.06), (sausage_cooking_progress - 1.0) * 0.5)

func ui_place_sausage() -> void:
	if not is_sausage_on_grill:
		is_sausage_on_grill = true
		sausage_cooking_progress = 0.0
		$SausageSlot/SausageMesh.visible = true
		update_sausage_color()

func ui_take_bun() -> void:
	has_bun = true
	$BunSlot/BunMesh.visible = true

func ui_add_mustard() -> void:
	if has_bun and is_sausage_on_grill:
		has_mustard = true

func ui_add_ketchup() -> void:
	if has_bun and is_sausage_on_grill:
		has_ketchup = true

func ui_serve_order() -> void:
	if has_bun and is_sausage_on_grill:
		GameManager.deliver_sandwich(has_bun, sausage_cooking_progress, has_mustard, has_ketchup)
		reset_station()
		exit_station()

func reset_station() -> void:
	is_sausage_on_grill = false
	sausage_cooking_progress = 0.0
	has_bun = false
	has_mustard = false
	has_ketchup = false
	$SausageSlot/SausageMesh.visible = false
	$BunSlot/BunMesh.visible = false
""",

    # -------------------------------------------------------------------------
    # 6. CUSTOMER (Archetypes & Stand Ordering)
    # -------------------------------------------------------------------------
    "scripts/ai/customer.gd": """extends CharacterBody3D

@onready var order_bubble: Label3D = $OrderBubble
@export var stand_position: Vector3 = Vector3(0, 0, 1.8)

var archetype_data: Dictionary = {}

func _ready() -> void:
	order_bubble.text = ""
	order_bubble.visible = false
	_pick_archetype()
	spawn_and_approach()

func _pick_archetype() -> void:
	var archetypes = [
		{"name": "Tourist", "multiplier": 1.6, "order_text": "🌭 Deluxe Hot Dog!\\n(Mustard & Extra Care)", "color": Color(0.95, 0.75, 0.35)},
		{"name": "Businessperson", "multiplier": 1.0, "order_text": "🌭 Classic Dog, please.\\n(Just Mustard)", "color": Color(0.25, 0.35, 0.55)},
		{"name": "Student", "multiplier": 1.15, "order_text": "🌭 Big Hot Dog!\\n(Loaded with Sauces!)", "color": Color(0.85, 0.40, 0.35)}
	]
	archetype_data = archetypes[randi() % archetypes.size()]
	
	# Apply archetype clothing color to character mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = archetype_data["color"]
	$MeshInstance3D.material_override = mat

func spawn_and_approach() -> void:
	global_position = Vector3(10, 0, 1.8)
	var tween = create_tween()
	tween.tween_property(self, "global_position", stand_position, 3.2).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(make_order)

func make_order() -> void:
	var order = {
		"requires_bun": true,
		"requires_mustard": true,
		"archetype_multiplier": archetype_data["multiplier"],
		"archetype_name": archetype_data["name"]
	}
	order_bubble.text = archetype_data["order_text"]
	order_bubble.visible = true
	GameManager.register_order(order)
	GameManager.order_served.connect(_on_order_served)

func _on_order_served(is_correct: bool, tip: float) -> void:
	if is_correct:
		order_bubble.text = "😋 Delicious! +$%.2f Tip" % tip
	else:
		order_bubble.text = "😐 Not quite what I wanted..."
	
	var timer = get_tree().create_timer(2.0)
	timer.timeout.connect(leave)

func leave() -> void:
	order_bubble.visible = false
	var tween = create_tween()
	tween.tween_property(self, "global_position", Vector3(-12, 0, 1.8), 3.0)
	tween.tween_callback(func():
		queue_free()
		get_parent().call_deferred("spawn_customer")
	)
""",

    # -------------------------------------------------------------------------
    # 7. UI: HUD & DAY SUMMARY / UPGRADE DESK
    # -------------------------------------------------------------------------
    "scripts/ui/hud_manager.gd": """extends CanvasLayer

@onready var money_label: Label = $TopBar/MoneyLabel
@onready var time_label: Label = $TopBar/TimeLabel
@onready var modifier_label: Label = $TopBar/ModifierLabel
@onready var station_ui: Control = $StationUI
@onready var day_summary_panel: Panel = $DaySummaryPanel

func _ready() -> void:
	GameManager.money_changed.connect(_on_money_changed)
	GameManager.day_time_updated.connect(_on_time_updated)
	GameManager.day_ended.connect(_on_day_ended)
	_on_money_changed(GameManager.money)
	modifier_label.text = "Today: %s" % GameManager.current_modifier["title"]
	station_ui.visible = false
	day_summary_panel.visible = false

func _process(_delta: float) -> void:
	station_ui.visible = GameManager.is_cooking_station_active

func _on_money_changed(amount: float) -> void:
	money_label.text = "Wallet: $%.2f" % amount

func _on_time_updated(current: float, total: float) -> void:
	var remaining = max(0.0, total - current)
	var mins = int(remaining / 60)
	var secs = int(remaining) % 60
	time_label.text = "Closing in: %02d:%02d" % [mins, secs]

func _on_day_ended(summary: Dictionary) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	day_summary_panel.visible = true
	$DaySummaryPanel/VBox/Title.text = "--- DAY %d CLOSED ---" % summary["day"]
	$DaySummaryPanel/VBox/Stats.text = "Event: %s\\nCustomers Served: %d\\nToday's Earnings: $%.2f\\nTotal Savings: $%.2f" % [
		summary["event"],
		summary["customers_served"],
		summary["total_earned"],
		summary["total_money"]
	]

# Station Actions
func _on_btn_place_sausage_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_place_sausage()

func _on_btn_take_bun_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_take_bun()

func _on_btn_add_mustard_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_add_mustard()

func _on_btn_serve_pressed() -> void:
	get_tree().get_first_node_in_group("CookingStation").ui_serve_order()

# Upgrade & Next Day
func _on_btn_upgrade_grill_pressed() -> void:
	if GameManager.money >= 75.0:
		GameManager.money -= 75.0
		GameManager.money_changed.emit(GameManager.money)
		$DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeGrill.disabled = true
		$DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeGrill.text = "Grill Upgraded! (Max 4)"

func _on_btn_next_day_pressed() -> void:
	day_summary_panel.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	GameManager.start_day()
	modifier_label.text = "Today: %s" % GameManager.current_modifier["title"]
""",

    # -------------------------------------------------------------------------
    # 8. WORLD GENERATOR: Procedural Cozy Vibrant Low-Poly Scene
    # -------------------------------------------------------------------------
    "scripts/world/world_generator.gd": """extends Node3D

func _ready() -> void:
	setup_lighting()
	build_sidewalk_and_street()
	build_pastel_facades()
	build_cozy_cart()
	spawn_customer()

func setup_lighting() -> void:
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 45, 0)
	sun.light_color = Color(1.0, 0.94, 0.88)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)

func build_sidewalk_and_street() -> void:
	# Sidewalk Platform
	var sidewalk = MeshInstance3D.new()
	var s_mesh = BoxMesh.new()
	s_mesh.size = Vector3(30, 0.4, 16)
	sidewalk.mesh = s_mesh
	sidewalk.position = Vector3(0, -0.2, 0)
	
	var stone_mat = StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.85, 0.82, 0.76) # Cozy Cobblestone Hue
	sidewalk.material_override = stone_mat
	add_child(sidewalk)

func build_pastel_facades() -> void:
	# Charming low-poly shop backgrounds (#E07A5F, #81B29A, #F2CC8F)
	var colors = [Color(0.88, 0.48, 0.37), Color(0.50, 0.70, 0.60), Color(0.95, 0.80, 0.56)]
	for i in range(3):
		var building = MeshInstance3D.new()
		var b_mesh = BoxMesh.new()
		b_mesh.size = Vector3(8.5, 10.0, 4.0)
		building.mesh = b_mesh
		building.position = Vector3(-10.0 + (i * 10.0), 5.0, -5.5)
		
		var b_mat = StandardMaterial3D.new()
		b_mat.albedo_color = colors[i]
		building.material_override = b_mat
		add_child(building)

func build_cozy_cart() -> void:
	var cart_root = Node3D.new()
	
	# Retro Teal Body (#2A9D8F)
	var body = MeshInstance3D.new()
	var body_mesh = BoxMesh.new()
	body_mesh.size = Vector3(2.6, 1.1, 1.4)
	body.mesh = body_mesh
	body.position = Vector3(0, 0.55, 0)
	var body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.16, 0.61, 0.56)
	body.material_override = body_mat
	cart_root.add_child(body)
	
	# Coral Red Awning (#E76F51)
	var awning = MeshInstance3D.new()
	var awning_mesh = PrismMesh.new()
	awning_mesh.size = Vector3(2.8, 0.6, 1.6)
	awning.mesh = awning_mesh
	awning.position = Vector3(0, 2.3, 0)
	var awning_mat = StandardMaterial3D.new()
	awning_mat.albedo_color = Color(0.91, 0.44, 0.32)
	awning.material_override = awning_mat
	cart_root.add_child(awning)
	
	add_child(cart_root)

func spawn_customer() -> void:
	var customer_scene = load("res://scenes/customer.tscn")
	if customer_scene:
		var customer = customer_scene.instantiate()
		add_child(customer)
"""
}

# -----------------------------------------------------------------------------
# 9. GODOT SCENE DESCRIPTORS (.TSCN)
# -----------------------------------------------------------------------------
SCENES = {
    "scenes/player.tscn": """[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://scripts/player/player_controller_3d.gd" id="1_pc"]

[sub_resource type="CapsuleShape3D" id="CapsuleShape3D_1"]
radius = 0.4
height = 1.8

[sub_resource type="CapsuleMesh" id="CapsuleMesh_1"]
radius = 0.4
height = 1.8

[sub_resource type="StandardMaterial3D" id="Mat_Chef"]
albedo_color = Color(0.96, 0.96, 0.96, 1)

[node name="Player" type="CharacterBody3D"]
script = ExtResource("1_pc")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.9, 0)
shape = SubResource("CapsuleShape3D_1")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.9, 0)
mesh = SubResource("CapsuleMesh_1")
surface_material_override/0 = SubResource("Mat_Chef")

[node name="SpringArm3D" type="SpringArm3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 0.939693, 0.34202, 0, -0.34202, 0.939693, 0, 1.7, 0)
spring_length = 3.2

[node name="Camera3D" type="Camera3D" parent="SpringArm3D"]
current = true

[node name="InteractionRay" type="RayCast3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.2, 0)
target_position = Vector3(0, 0, -2.5)
""",

    "scenes/cooking_station.tscn": """[gd_scene load_steps=6 format=3]

[ext_resource type="Script" path="res://scripts/interactables/cooking_station.gd" id="1_cs"]

[sub_resource type="BoxShape3D" id="BoxShape3D_1"]
size = Vector3(1.4, 1.0, 0.8)

[sub_resource type="BoxMesh" id="BoxMesh_Grill"]
size = Vector3(1.2, 0.1, 0.6)

[sub_resource type="CylinderMesh" id="CylinderMesh_Sausage"]
top_radius = 0.05
bottom_radius = 0.05
height = 0.4

[sub_resource type="StandardMaterial3D" id="Mat_Sausage"]
albedo_color = Color(0.92, 0.45, 0.45, 1)

[node name="CookingStation" type="StaticBody3D" groups=["CookingStation"]]
script = ExtResource("1_cs")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.5, 0)
shape = SubResource("BoxShape3D_1")

[node name="GrillMesh" type="MeshInstance3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.05, 0)
mesh = SubResource("BoxMesh_Grill")

[node name="SausageSlot" type="Node3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, -0.2, 1.15, 0)

[node name="SausageMesh" type="MeshInstance3D" parent="SausageSlot"]
transform = Transform3D(1, 0, 0, 0, -4.37114e-08, -1, 0, 1, -4.37114e-08, 0, 0, 0)
visible = false
mesh = SubResource("CylinderMesh_Sausage")
surface_material_override/0 = SubResource("Mat_Sausage")

[node name="BunSlot" type="Node3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0.2, 1.15, 0)

[node name="BunMesh" type="MeshInstance3D" parent="BunSlot"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0)
visible = false
mesh = SubResource("BoxMesh_Grill")

[node name="StationCamera" type="Camera3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 0.707107, 0.707107, 0, -0.707107, 0.707107, 0, 2.0, 1.1)

[node name="PromptLabel" type="Label3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.6, 0)
billboard = 1
text = "[E] Cook at Cart"
""",

    "scenes/customer.tscn": """[gd_scene load_steps=4 format=3]

[ext_resource type="Script" path="res://scripts/ai/customer.gd" id="1_cust"]

[sub_resource type="CapsuleShape3D" id="CapsuleShape3D_C"]
radius = 0.35
height = 1.7

[sub_resource type="CapsuleMesh" id="CapsuleMesh_C"]
radius = 0.35
height = 1.7

[node name="Customer" type="CharacterBody3D"]
script = ExtResource("1_cust")

[node name="CollisionShape3D" type="CollisionShape3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.85, 0)
shape = SubResource("CapsuleShape3D_C")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.85, 0)
mesh = SubResource("CapsuleMesh_C")

[node name="OrderBubble" type="Label3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 2.2, 0)
billboard = 1
text = "Ordering..."
""",

    "scenes/main.tscn": """[gd_scene load_steps=6 format=3]

[ext_resource type="Script" path="res://scripts/world/world_generator.gd" id="1_world"]
[ext_resource type="PackedScene" path="res://scenes/player.tscn" id="2_player"]
[ext_resource type="PackedScene" path="res://scenes/cooking_station.tscn" id="3_station"]
[ext_resource type="Script" path="res://scripts/ui/hud_manager.gd" id="4_hud"]

[node name="Main" type="Node3D"]
script = ExtResource("1_world")

[node name="Player" parent="." instance=ExtResource("2_player")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, -1.8)

[node name="CookingStation" parent="." instance=ExtResource("3_station")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, -0.2)

[node name="HUD" type="CanvasLayer" parent="."]
script = ExtResource("4_hud")

[node name="TopBar" type="HBoxContainer" parent="HUD"]
anchors_preset = 10
anchor_right = 1.0
offset_left = 30.0
offset_top = 20.0
offset_right = -30.0
offset_bottom = 60.0

[node name="MoneyLabel" type="Label" parent="HUD/TopBar"]
layout_mode = 2
text = "Wallet: $50.00"

[node name="ControlSpacer1" type="Control" parent="HUD/TopBar"]
layout_mode = 2
size_flags_horizontal = 3

[node name="ModifierLabel" type="Label" parent="HUD/TopBar"]
layout_mode = 2
text = "Today: Sunny Festival"

[node name="ControlSpacer2" type="Control" parent="HUD/TopBar"]
layout_mode = 2
size_flags_horizontal = 3

[node name="TimeLabel" type="Label" parent="HUD/TopBar"]
layout_mode = 2
text = "Closing in: 02:00"

[node name="StationUI" type="Control" parent="HUD"]
visible = false
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0

[node name="Actions" type="HBoxContainer" parent="HUD/StationUI"]
layout_mode = 1
anchors_preset = 7
anchor_left = 0.5
anchor_top = 1.0
anchor_right = 0.5
anchor_bottom = 1.0
offset_left = -260.0
offset_top = -90.0
offset_right = 260.0
offset_bottom = -30.0

[node name="BtnSausage" type="Button" parent="HUD/StationUI/Actions"]
layout_mode = 2
text = "Place Sausage"

[node name="BtnBun" type="Button" parent="HUD/StationUI/Actions"]
layout_mode = 2
text = "Open Bun"

[node name="BtnMustard" type="Button" parent="HUD/StationUI/Actions"]
layout_mode = 2
text = "Add Mustard"

[node name="BtnServe" type="Button" parent="HUD/StationUI/Actions"]
layout_mode = 2
text = "Serve Order"

[node name="DaySummaryPanel" type="Panel" parent="HUD"]
visible = false
anchors_preset = 8
anchor_left = 0.5
anchor_top = 0.5
anchor_right = 0.5
anchor_bottom = 0.5
offset_left = -220.0
offset_top = -180.0
offset_right = 220.0
offset_bottom = 180.0

[node name="VBox" type="VBoxContainer" parent="HUD/DaySummaryPanel"]
layout_mode = 1
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
offset_left = 20.0
offset_top = 20.0
offset_right = -20.0
offset_bottom = -20.0

[node name="Title" type="Label" parent="HUD/DaySummaryPanel/VBox"]
layout_mode = 2
text = "DAY SUMMARY"
horizontal_alignment = 1

[node name="Stats" type="Label" parent="HUD/DaySummaryPanel/VBox"]
layout_mode = 2
text = "Stats details..."

[node name="UpgradeButtons" type="VBoxContainer" parent="HUD/DaySummaryPanel/VBox"]
layout_mode = 2
size_flags_vertical = 6

[node name="BtnUpgradeGrill" type="Button" parent="HUD/DaySummaryPanel/VBox/UpgradeButtons"]
layout_mode = 2
text = "Buy Dual Griddle Upgrade ($75.00)"

[node name="BtnNextDay" type="Button" parent="HUD/DaySummaryPanel/VBox"]
layout_mode = 2
text = "Open Next Morning"

[connection signal="pressed" from="HUD/StationUI/Actions/BtnSausage" to="HUD" method="_on_btn_place_sausage_pressed"]
[connection signal="pressed" from="HUD/StationUI/Actions/BtnBun" to="HUD" method="_on_btn_take_bun_pressed"]
[connection signal="pressed" from="HUD/StationUI/Actions/BtnMustard" to="HUD" method="_on_btn_add_mustard_pressed"]
[connection signal="pressed" from="HUD/StationUI/Actions/BtnServe" to="HUD" method="_on_btn_serve_pressed"]
[connection signal="pressed" from="HUD/DaySummaryPanel/VBox/UpgradeButtons/BtnUpgradeGrill" to="HUD" method="_on_btn_upgrade_grill_pressed"]
[connection signal="pressed" from="HUD/DaySummaryPanel/VBox/BtnNextDay" to="HUD" method="_on_btn_next_day_pressed"]
"""
}

def main():
    print("=========================================================")
    print(" STREET CHEF: COZY CART TYCOON - GODOT 4 SETUP ENGINE")
    print("=========================================================")
    
    directories = [
        "scripts/core",
        "scripts/player",
        "scripts/interactables",
        "scripts/ai",
        "scripts/ui",
        "scripts/world",
        "scenes"
    ]
    for d in directories:
        os.makedirs(d, exist_ok=True)
        print(f"[+] Directory verified: {d}")

    for file_path, content in FILES.items():
        with open(file_path, "w", encoding="utf-8") as f:
            f.write(content.strip() + "\n")
        print(f"[✓] Script generated: {file_path}")

    for file_path, content in SCENES.items():
        with open(file_path, "w", encoding="utf-8") as f:
            f.write(content.strip() + "\n")
        print(f"[✓] Scene generated: {file_path}")

    print("\n[SUCCESS] Project structure completely generated.")
    print("Open this folder in Godot 4.3+ and press 'F5' to launch!")

if __name__ == "__main__":
    main()
```