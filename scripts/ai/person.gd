extends Node3D
## One inhabitant of the street: body, speech bubble, walking path and what they are eating.
## crowd.gd decides where everybody goes and what they do.

const Food = preload("res://scripts/core/food.gd")
const FoodArt = preload("res://scripts/world/food_art.gd")
const CharacterRig = preload("res://scripts/world/character_rig.gd")
const Wardrobe = preload("res://scripts/world/wardrobe.gd")
const Builder = preload("res://scripts/world/person_builder.gd")
const GameData = preload("res://scripts/core/game_data.gd")
const SLOT_COLORS := [Color("#6FC3E8"), Color("#F5B942"), Color("#8FD46A")]
const BITES := 7
const SIPS := 3

var archetype: String = ""
var info: Dictionary = {}
var look: Dictionary = {}
var sex: String = ""
var age: String = "adult"
var rig: Node3D = null
var party: RefCounted = null

var path: PackedVector3Array = []
var path_index: int = 0
var speed: float = 1.3
var on_arrive: Callable
var facing: float = 0.0       ## heading to turn to while standing
var velocity: Vector3 = Vector3.ZERO
var radius: float = 0.24      ## room the body takes up
var waiting: float = 0.0      ## seconds until they step out of the door
var leader: Node3D = null     ## friend they are walking with
var formation: Vector2 = Vector2.ZERO
var rank: int = 0             ## place in line when the way is narrow
var flexible: bool = false    ## may stop short when the spot is taken
# Used by steering.gd
var think: float = 0.0
var choice: Vector3 = Vector3.ZERO
var patience: float = 1.0
var no_progress: float = 0.0
var best_left: float = INF
var squeezed: float = 0.0     ## seconds they keep to single file
var indoors: bool = true      ## passing through a doorway, where walls are ignored
var going_home: bool = false  ## on the way in through a door
var seat_height: float = 0.0  ## sits down on arrival when above zero
var playing: bool = false     ## children running about while the family sits

# Who they are to the chef, see talk.gd
var character: String = "warm" ## warm, joker, tough, shy or touchy: what they like to hear
var need: String = ""         ## hurry, company, or nothing special
var mood: float = 0.6         ## 0 = fed up, 1 = delighted
var role: String = ""         ## "troll", "fan" or nobody special
var guest: Dictionary = {}    ## their page in the guest book
var came_with: Array = []     ## what happened on their last visit
var faded: bool = false       ## hidden while they stand in the way of a shot

var bites_left: int = 0
var _bite_clock: float = 0.0
var _portions: int = BITES    ## bites in what they hold
var _drink: Dictionary = {}   ## for after the food
var _bubble: MeshInstance3D = null
var _label: Label3D = null

static func create(parent: Node3D, archetype_id: String, data: Dictionary, sex_wish: String = "", uniform: Dictionary = {}, known: Dictionary = {}) -> Node3D:
	var p: Node3D = (load("res://scripts/ai/person.gd") as GDScript).new()
	var dressed := Wardrobe.dress(data, sex_wish, uniform) if known.is_empty() else known # a guest keeps their looks
	p.guest = known
	p.archetype = archetype_id
	p.info = data
	p.look = dressed["look"]
	p.sex = dressed["sex"]
	p.age = dressed["age"]
	p.character = known.get("character", GameData.weighted({"warm": 3, "joker": 2.5, "tough": 1.5, "shy": 1.5, "touchy": 1}))
	p.need = GameData.weighted({"": 5, "hurry": 2, "company": 2})
	p.mood = randf_range(0.5, 0.7)
	# Everyone walks at the pace that suits their way of walking
	p.speed = clampf(CharacterRig.natural_speed(p.look["moves"]["walk"]) * randf_range(1.05, 1.35), 0.62, 1.75)
	p.radius = p.look["radius"]
	parent.add_child(p)
	p.rig = CharacterRig.create(p, p.look, false)
	# Solid for the chef only (layer 2), so nobody blocks clicks or the crowd's own steering
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.collision_layer = 2
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = p.radius
	capsule.height = 1.6 * float(p.look["height"])
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	body.add_child(shape)
	p.add_child(body)
	return p

func is_walking() -> bool:
	return waiting > 0.0 or leader != null or path_index < path.size()

func heading() -> Vector3:
	return Vector3(sin(rotation.y), 0, cos(rotation.y))

func turn_to(yaw: float, delta: float, rate: float) -> void:
	var turn := wrapf(yaw - rotation.y, -PI, PI)
	rotation.y += clampf(turn * minf(1.0, delta * 6.0), -rate * delta, rate * delta)

func arrive() -> void:
	velocity = Vector3.ZERO
	leader = null
	patience = 1.0
	if on_arrive.is_valid():
		var what_next := on_arrive
		on_arrive = Callable()
		what_next.call()

func retry(what: Callable) -> void:
	what.call()

func is_minor() -> bool:
	return age in ["teen", "child"]

func has_tag(tag: String) -> bool:
	return info.get("tags", []).has(tag)

# --- eating ---------------------------------------------------------------------------------
## meal: {dish, drink}, as the chef made them. The drink waits in the other hand.
func start_eating(meal: Dictionary) -> void:
	_drink = meal.get("drink", {})
	rig.start_gesture("", 0.0) # hands free
	rig.eating = true
	if meal.has("dish"):
		_take(meal["dish"], BITES)
	else:
		var drink := _drink
		_drink = {}
		_take(drink, SIPS)

func _take(build: Dictionary, bites: int) -> void:
	bites_left = bites
	_portions = bites
	_bite_clock = randf_range(0.5, 2.5)
	var drinking := build.has("drink")
	rig.hold_beside(null, false)
	if not drinking and Food.bread(build["bread"]).get("plate", false) and build["bread"] != "paper" and rig.hold_beside(Builder.dish(build), true):
		rig.hold(Builder.fork()) # the dish is in the other hand
		rig.fork = true
	else:
		rig.hold(Builder.dish(build))
		rig.fork = false
		if not _drink.is_empty():
			rig.hold_beside(Builder.dish(_drink), false)
	rig.cup = drinking
	rig.broad = not drinking and Food.bread(build["bread"]).has("layout")
	rig.shrink_held(1.0)

func is_eating() -> bool:
	return bites_left > 0

func eat(delta: float) -> void:
	_bite_clock -= delta
	# One bite takes 1.2 seconds: up to the mouth, a moment there, and back down
	rig.bite = clampf(1.6 - absf(_bite_clock + 0.6) / 0.6 * 1.6, 0.0, 1.0) if _bite_clock < 0.0 else 0.0
	if _bite_clock <= -1.2:
		_bite_clock = randf_range(1.8, 4.2)
		bites_left -= 1
		rig.shrink_held(0.25 + 0.75 * bites_left / _portions)
		if bites_left == 0 and not _drink.is_empty():
			start_eating({"drink": _drink})
		elif bites_left == 0:
			stop_eating()

func stop_eating() -> void:
	bites_left = 0
	rig.eating = false
	rig.bite = 0.0
	_drink = {}
	rig.hold(null)
	rig.hold_beside(null, false)
	rig.fork = false
	rig.cup = false

# --- speech ---------------------------------------------------------------------------------
func show_order(items: Array) -> void:
	if _bubble == null:
		_bubble = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.40, 0.40)
		_bubble.mesh = quad
		_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bubble.position = Vector3(0.44, 1.66, 0.24) # beside the head, on the cart side
		add_child(_bubble)
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.render_priority = 3
		_label.outline_render_priority = 2
		_label.font_size = 40
		_label.outline_size = 14
		_label.pixel_size = 0.0026
		add_child(_label)
	var waiting := items.filter(func(i: Dictionary) -> bool: return not i["done"])
	_bubble.material_override = FoodArt.order_bubble(waiting)
	_bubble.visible = true
	_label.position = Vector3(0.31, 1.81, 0.27)
	_label.modulate = SLOT_COLORS[party.slot]
	_label.text = str(party.slot + 1)
	_label.visible = GameManager.current_state != GameManager.GameState.MAIN_MENU

func show_reaction(text: String) -> void:
	_bubble.visible = false
	_label.font_size = 24
	_label.outline_size = 8
	_label.position = Vector3(0.0, rig.top() + 0.16, 0.2)
	_label.modulate = Color.WHITE
	_label.text = text

## Keeps the order out of the way while they speak.
func quiet_bubble(quiet: bool) -> void:
	if _bubble and party.state == "order" and _bubble.visible == quiet:
		_bubble.visible = not quiet
		_label.visible = not quiet

## An outline around the body in the colour of their order card: this is who is talking.
func spotlight(on: bool) -> void:
	rig.outline(on, SLOT_COLORS[party.slot] if party and party.slot >= 0 else Color.WHITE)

## The middle of the face, for speech bubbles.
func face() -> Vector3:
	return rig.face()

## A few words that float up, like emote() but longer to read.
func bark(text: String, color: Color = Color.WHITE) -> void:
	emote(text, 26, color)

func hide_bubble() -> void:
	if _bubble:
		_bubble.queue_free()
		_label.queue_free()
		_bubble = null
		_label = null

## A small symbol that floats up from the head and fades.
func emote(symbol: String, font_size: int = 40, color: Color = Color.WHITE) -> void:
	var label := Label3D.new()
	label.text = symbol
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = font_size
	label.outline_size = 0 if font_size == 40 else 9
	label.modulate = color
	label.pixel_size = 0.0038
	label.position = Vector3(0.0, rig.top() + 0.10 - (0.30 if seat_height > 0.0 and not is_walking() else 0.0), 0.0)
	add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y + 0.28, 1.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5).set_delay(1.2)
	tween.tween_callback(label.queue_free)

func face_bubble_to(camera_position: Vector3) -> void:
	if _bubble:
		_bubble.look_at(Vector3(camera_position.x, _bubble.global_position.y, camera_position.z), Vector3.UP, true)
