extends RefCounted
## What people do besides walking and eating: chat, laugh, greet strangers, take photos, dance.

const Builder = preload("res://scripts/world/person_builder.gd")

const CHAT := ["💬", "😂", "😮", "👍", "✨", "🤔", "😄", "🙌"]
const YUM := ["😋", "🤤", "👌", "😋", "🔥"]
## Extra symbols that suit a kind of party
const THEMES := {
	"couple": ["🥰", "❤️", "😊"], "football_fans": ["⚽", "🏆", "📣"], "band": ["🎵", "🎸", "🥁"], "party_people": ["🎉", "🎶", "🕺"], "hen_party": ["👰", "🥂", "💃"], "stag_party": ["🤵", "🥂", "🎉"],
	"family": ["😊", "🎈", "🤗"], "grandparents": ["😊", "🌷", "📷"], "teens": ["🤘", "🎮", "🛹", "😎"], "gym_buddies": ["💪", "🏋️", "🥇"], "running_club": ["🏃", "💧", "☀️"], "tour_group": ["📸", "🗺️", "🤩"],
	"squad": ["🫡", "💪"], "patrol": ["👮", "🚓"], "work_crew": ["🔨", "👷"], "colleagues": ["📈", "☕", "🙄"], "night_shift": ["🥱", "☕", "🌙"], "creators": ["📱", "🤳", "❤️‍🔥"]
}
const DANCERS := ["party_people", "hen_party", "stag_party"]

var crowd: Node3D
var _greeting_clock: float = 3.0

func _init(owner: Node3D) -> void:
	crowd = owner

func update(delta: float) -> void:
	for party in crowd.parties:
		if party.state == "leave":
			_quiet(party)
		elif party.size() == 1:
			_alone(party, delta)
		else:
			_together(party, delta)
	_greeting_clock -= delta
	if _greeting_clock <= 0.0:
		_greeting_clock = randf_range(1.5, 4.0)
		_greet_someone()

func _quiet(party: RefCounted) -> void:
	for p in party.members:
		p.rig.talking = false
		p.rig.look = Vector2.ZERO

# --- one person ---------------------------------------------------------------------------------
func _alone(party: RefCounted, delta: float) -> void:
	var p: Node3D = party.leader()
	if p.is_walking() or party.state in ["order", "served"]:
		return
	party.talk_timer -= delta
	if party.talk_timer > 0.0:
		return
	party.talk_timer = randf_range(3.0, 7.0)
	if p.is_eating():
		if randf() < 0.4:
			p.emote(YUM.pick_random())
		return
	p.rig.look = Vector2(randf_range(-0.6, 0.6), randf_range(-0.10, 0.12))
	var roll := randf()
	if p.has_tag("photo") and roll < 0.45:
		_take_photo(p, "selfie" if p.has_tag("influencer") and randf() < 0.6 else "photo")
	elif roll < 0.55:
		_use_phone(p, randf_range(4.0, 8.0))
	elif roll < 0.65:
		p.rig.start_gesture("think", 2.5)

func _use_phone(p: Node3D, seconds: float) -> void:
	p.rig.look = Vector2(0.0, 0.22)
	_with_phone(p, "phone", seconds)

func _take_photo(p: Node3D, how: String) -> void:
	p.rig.look = Vector2.ZERO
	_with_phone(p, how, 3.0)
	p.emote("🤳" if how == "selfie" else "📸")

func _with_phone(p: Node3D, gesture: String, seconds: float) -> void:
	p.rig.hold(Builder.food(["food_phone"]))
	p.rig.start_gesture(gesture, seconds)
	p.get_tree().create_timer(seconds, false).timeout.connect(p.put_phone_away)

# --- friends ------------------------------------------------------------------------------------
## One talks, the others look at them; now and then the whole party laughs, dances or takes a picture.
func _together(party: RefCounted, delta: float) -> void:
	var here: Array = party.members.filter(func(p: Node3D) -> bool: return not p.is_walking())
	party.talk_timer -= delta
	if party.talk_timer > 0.0:
		return
	for p in party.members:
		p.rig.talking = false
	party.speaker = null
	party.talk_timer = randf_range(1.8, 4.2)
	if here.size() < 2:
		return
	if party.state in ["queue", "order"] and party.companions().is_empty():
		here.erase(party.leader()) # busy ordering while the others chat at the table
		if here.size() < 2:
			return
	var roll := randf()
	if roll < 0.22:
		for p in here:
			p.rig.laugh(randf_range(1.2, 2.2))
		here.pick_random().emote("😂")
		return
	if party.state in ["stroll", "linger", "settle", "queue"]:
		if DANCERS.has(party.kind) and roll < 0.62:
			for p in here:
				if p.seat_height == 0.0 and not p.is_eating():
					p.rig.start_gesture("dance", party.talk_timer)
			here.pick_random().emote("🎶")
			return
		var photographer: Array = here.filter(func(p: Node3D) -> bool: return p.has_tag("photo") and not p.is_eating())
		if not photographer.is_empty() and roll < 0.42:
			_take_photo(photographer.pick_random(), "selfie")
			return
	var speaker: Node3D = here.pick_random()
	party.speaker = speaker
	speaker.rig.talking = true
	speaker.rig.look = Vector2.ZERO
	for p in here:
		if p == speaker:
			continue
		# Turn head towards the speaker, body too when standing
		if p.seat_height == 0.0 and party.state in ["stroll", "linger"] and party.spot.is_empty():
			crowd._face_point(p, speaker.position)
		var turn := wrapf(atan2(speaker.position.x - p.position.x, speaker.position.z - p.position.z) - p.facing, -PI, PI)
		p.rig.look = Vector2(clampf(turn, -0.9, 0.9), 0.0)
	if party.spot.is_empty() and party.state in ["stroll", "linger"]:
		crowd._face_point(speaker, party.center())
	if randf() < 0.45:
		var symbols: Array = CHAT
		if randf() < 0.5 and THEMES.has(party.kind):
			symbols = THEMES[party.kind]
		elif speaker.is_eating() and randf() < 0.6:
			symbols = YUM
		speaker.emote(symbols.pick_random())

func finished_eating(party: RefCounted) -> void:
	for p in party.members:
		if randf() < 0.5:
			p.emote(YUM.pick_random())
	if party.size() == 1 and randf() < 0.4:
		party.leader().rig.start_gesture("wave", 1.6) # goodbye, chef
		crowd._face_point(party.leader(), Vector3.ZERO)

## The leader thanks the chef in their own way.
func thank(party: RefCounted, quality: String) -> void:
	var p: Node3D = party.leader()
	var how: String = p.info.get("thanks", "")
	if quality == "underdone" or quality == "overdone":
		return
	match how:
		"nod": p.rig.look = Vector2(0.0, 0.35)
		"photo", "selfie": _take_photo(p, "photo")
		"": p.rig.laugh(1.2)
		_: p.rig.start_gesture(how, 2.0)

# --- strangers ----------------------------------------------------------------------------------
func _greet_someone() -> void:
	var free: Array = crowd.people.filter(func(p: Node3D) -> bool: return not p.is_eating() and not p.indoors and p.rig.gesture.is_empty() and p.party.state == "stroll")
	free.shuffle()
	for a in free.slice(0, 6):
		for b in free:
			if a.party == b.party or a.position.distance_to(b.position) > 2.0:
				continue
			for pair in [[a, b], [b, a]]:
				pair[0].rig.start_gesture("wave", 1.5)
				if not pair[0].is_walking() and pair[0].seat_height == 0.0:
					crowd._face_point(pair[0], pair[1].position)
			a.emote("👋")
			return
