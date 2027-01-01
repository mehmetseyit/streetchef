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
## What the free hand does while the other one takes a selfie
const SIGNS := {"m": ["peace", "thumb", "wave", "horns", ""], "f": ["peace", "heart", "wave", "peace", ""]}
const ROCKERS := ["metal", "punk", "goth", "biker", "grunge", "musician"]
const DANCERS := ["party_people", "hen_party", "stag_party"]

var crowd: Node3D
var _greeting_clock: float = 3.0

func _init(owner: Node3D) -> void:
	crowd = owner

func update(delta: float) -> void:
	for party in crowd.parties:
		if party.chatting:
			continue
		if party.state == "watch":
			_watch(party, delta)
		elif party.state == "leave":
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
	if party.state in ["order", "served"]:
		return
	party.talk_timer -= delta
	if party.talk_timer > 0.0:
		return
	if p.is_walking(): # streamers show the street around as they go, others text
		party.talk_timer = randf_range(5.0, 12.0)
		if party.state == "stroll" and p.rig.gesture.is_empty() and p.waiting == 0.0 and not p.is_eating() and not p.going_home:
			if p.has_tag("influencer") and randf() < 0.45:
				_stream(p)
			elif p.age != "senior" and randf() < 0.06:
				_with_phone(p, "phone", randf_range(3.0, 6.0))
		return
	party.talk_timer = randf_range(3.0, 7.0)
	if p.is_eating():
		if randf() < 0.4:
			p.emote(YUM.pick_random())
		return
	p.rig.look = Vector2(randf_range(-0.6, 0.6), randf_range(-0.10, 0.12))
	var roll := randf()
	var habits: Array = p.info.get("gestures", [])
	if not habits.is_empty() and roll < 0.30 and p.seat_height == 0.0:
		p.rig.look = Vector2.ZERO
		p.rig.start_gesture(habits.pick_random(), 3.2)
	elif p.has_tag("influencer") and roll < 0.30:
		_stream(p)
	elif p.has_tag("photo") and roll < 0.45:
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
	_with_phone(p, how, 3.5)
	if how == "selfie":
		p.rig.free_hand = _sign(p)
	p.emote("🤳" if how == "selfie" else "📸")

## Talks to the followers and shows them around.
func _stream(p: Node3D) -> void:
	p.rig.look = Vector2.ZERO
	_with_phone(p, "stream", randf_range(9.0, 16.0))
	p.rig.free_hand = ["wave", "", ""].pick_random()
	p.emote("🔴")

func _sign(p: Node3D) -> String:
	if String(p.info["style"]).split("|")[0] in ROCKERS:
		return "horns"
	return SIGNS[p.sex].pick_random()

## Everyone squeezes into one selfie: the closest friend gets an arm round the shoulders, the others make signs.
func _group_selfie(p: Node3D, here: Array, may_turn: bool) -> void:
	var friends: Array = here.filter(func(q: Node3D) -> bool: return q != p)
	friends.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.distance_squared_to(p.position) < b.position.distance_squared_to(p.position))
	var nearest: Node3D = friends[0]
	var to: Vector3 = nearest.position - p.position
	var together: bool = may_turn and p.seat_height == 0.0 and nearest.seat_height == 0.0 and to.length() < 1.05
	_take_photo(p, "selfie")
	if together: # stand so that the friend is on the left, and both look into the phone
		p.facing = atan2(-to.z, to.x)
		nearest.facing = p.facing
		p.rig.free_hand = ""
		p.rig.hug = nearest
		p.rig.lean = -0.05
	for q in friends:
		q.rig.look = Vector2.ZERO
		if q.is_eating() or q.seat_height > 0.0:
			continue
		if q != nearest and may_turn:
			crowd._face_point(q, p.position + Vector3(sin(p.facing), 0, cos(p.facing)) * 0.6)
		if q == nearest and together: # the hand on the outside makes the sign
			q.rig.start_gesture("cuddle", 3.3)
			q.rig.free_hand = _sign(q)
			q.rig.lean = 0.06
		else:
			q.rig.start_gesture(["peace", "peace", "thumb", "wave"].pick_random() if _sign(q) != "horns" else "horns", 3.3)

func _with_phone(p: Node3D, gesture: String, seconds: float) -> void:
	p.rig.hold(Builder.food(["food_phone"]))
	p.rig.start_gesture(gesture, seconds)

# --- the chef's audience ----------------------------------------------------------------------------
func _watch(party: RefCounted, delta: float) -> void:
	party.talk_timer -= delta
	if party.talk_timer > 0.0:
		return
	party.talk_timer = randf_range(2.5, 5.0)
	var here: Array = party.members.filter(func(p: Node3D) -> bool: return not p.is_walking() and p.rig.gesture.is_empty())
	for p in party.members:
		p.rig.talking = false
	if here.is_empty():
		return
	for p in here: # back to the cart, whatever happened on the square
		p.facing = party.spot["yaw"]
	var p: Node3D = here.pick_random()
	p.rig.look = Vector2.ZERO
	var roll := randf()
	if roll < 0.30:
		_take_photo(p, "selfie" if randf() < 0.3 else "photo")
	elif p.role == "fan" and roll < 0.50:
		p.rig.start_gesture("wave", 2.0)
		p.emote(["😍", "❤️", "🥰", "💐"].pick_random())
	elif p.role == "fan" and roll < 0.62:
		p.bark(Loc.line("bark.fan"), Color("#FFD0DC"))
	elif roll < 0.80 and here.size() > 1: # whisper to the friend next to them
		var friend: Node3D = here[(here.find(p) + 1) % here.size()]
		p.rig.talking = true
		p.rig.look = Vector2(clampf(wrapf(atan2(friend.position.x - p.position.x, friend.position.z - p.position.z) - p.facing, -PI, PI), -0.9, 0.9), 0.0)
		friend.rig.laugh(1.4)
	else:
		p.emote(["👀", "👏", "😋", "🤩"].pick_random())

## The street enjoys what the chef just did. how: "cheer" or "laugh".
func applaud(how: String, near: Vector3, reach: float = 9.0) -> int:
	var crowd_here: Array = crowd.people.filter(func(p: Node3D) -> bool: return not p.indoors and p.position.distance_to(near) < reach and p.party.state != "show")
	crowd_here.shuffle()
	var barks := 0
	for p in crowd_here:
		if p.is_walking() or p.is_eating():
			continue
		if p.seat_height == 0.0 and not p.party.state in ["order", "served", "queue"]:
			crowd._face_point(p, near)
		p.rig.look = Vector2.ZERO
		if how == "laugh":
			p.rig.start_gesture("", 0.0)
			p.rig.laugh(randf_range(1.8, 3.0))
		else:
			p.rig.start_gesture(["clap", "clap", "wave", "thumb", "clap"].pick_random(), randf_range(2.0, 3.5))
		if barks < 3 and randf() < 0.5:
			barks += 1
			p.bark(Loc.line("bark." + how))
	return crowd_here.size()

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
			party.talk_timer = 3.8
			_group_selfie(photographer.pick_random(), here, party.spot.is_empty() and party.state in ["stroll", "linger"])
			return
		if party.kind == "couple" and roll < 0.60 and party.spot.is_empty() and party.state in ["stroll", "linger"]:
			var a: Node3D = here[0]
			var to: Vector3 = here[1].position - a.position
			if to.length() < 0.95 and not a.is_eating() and a.rig.gesture.is_empty():
				a.facing = atan2(-to.z, to.x)
				here[1].facing = a.facing
				a.rig.start_gesture("cuddle", party.talk_timer + 1.0)
				a.rig.hug = here[1]
				a.rig.lean = -0.04
				here[1].emote("🥰")
				return
		var proud: Array = here.filter(func(p: Node3D) -> bool: return p.info.has("gestures") and p.seat_height == 0.0 and not p.is_eating() and p.rig.gesture.is_empty())
		if not proud.is_empty() and roll > 0.88:
			var who: Node3D = proud.pick_random()
			who.rig.look = Vector2.ZERO
			who.rig.start_gesture(who.info["gestures"].pick_random(), 3.2)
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
		"photo", "selfie": _take_photo(p, how)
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
