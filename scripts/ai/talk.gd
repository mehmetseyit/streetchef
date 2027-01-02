extends Node
## Conversations with the people at the counter. What they talk about is in data/talks.json, the words in
## locales/*/talk.json. A conversation has a few rounds: they say something, the player picks one of three
## replies, they answer that and carry the subject on. How a reply is taken depends on what the customer
## likes to hear. Trolls come to annoy the chef, and the guest book remembers everybody.

const GameData = preload("res://scripts/core/game_data.gd")
## How a reply changes someone's mood
const CHARACTERS := {
	"warm": {"kind": 0.22, "joke": 0.12, "gruff": -0.15, "ask": 0.16},
	"joker": {"kind": 0.08, "joke": 0.26, "gruff": 0.06, "ask": 0.10},
	"tough": {"kind": 0.02, "joke": 0.10, "gruff": 0.22, "ask": 0.12},
	"shy": {"kind": 0.26, "joke": 0.05, "gruff": -0.20, "ask": 0.20},
	"touchy": {"kind": 0.18, "joke": -0.10, "gruff": -0.25, "ask": 0.14}
}
const REPLIES := ["kind", "joke", "ask", "gruff", "treat"] ## every round offers three of these
const ROUND_WEIGHT := 0.6           ## one reply counts for less than a whole conversation
const PAUSE := [9.0, 16.0]          ## seconds between two conversations
const THINKING := 16.0              ## seconds to answer
const INSULT_EVERY := [6.0, 9.0]
const CHAOS := 90.0                 ## seconds the police stay curious

var crowd: Node3D
var speaking: Node3D = null:        ## who the chef is talking with
	set(who):
		speaking = who
		GameManager.talker = who
var chaos: float = 0.0
var _pause: float = 4.0
var _insult: float = 0.0
var _recent: Array = []             ## topics
var _later: Array = []              ## [seconds, Callable]
var _told: Dictionary = {}          ## party -> chats so far
var _chat: int = 0                  ## counts conversations, so that nothing from an old one still happens

func reset() -> void:
	speaking = null
	_chat += 1
	chaos = 0.0
	_pause = 4.0
	_later.clear()
	_told.clear()

func _process(delta: float) -> void:
	if GameManager.show_running:
		return
	for entry in _later.duplicate():
		entry[0] -= delta
		if entry[0] <= 0.0:
			_later.erase(entry)
			entry[1].call()
	if not GameManager.is_day_active:
		return
	chaos = maxf(0.0, chaos - delta)
	_wear_out(delta)
	if GameManager.current_state != GameManager.GameState.GAMEPLAY_COOKING or not is_instance_valid(speaking) and not GameManager.choice.is_empty():
		return
	var pest := troll()
	if pest and speaking == null:
		_insult -= delta
		if _insult <= 0.0:
			_insult = randf_range(INSULT_EVERY[0], INSULT_EVERY[1])
			_start(pest)
		return
	_pause -= delta
	if _pause <= 0.0 and speaking == null:
		_pause = 1.0
		var ready: Array = crowd.counter.filter(func(party: RefCounted) -> bool: return party != null and _wants_to_talk(party))
		if not ready.is_empty():
			_start(ready.pick_random().leader())

func after(seconds: float, what: Callable) -> void:
	_later.append([seconds, what])

## The troll at the counter, if there is one.
func troll() -> Node3D:
	for party in crowd.counter:
		if party and party.state == "order" and party.leader().role == "troll" and not party.leader().is_walking():
			return party.leader()
	return null

func minors_at_counter() -> bool:
	return crowd.counter.any(func(party: RefCounted) -> bool: return party != null and party.members.any(func(p: Node3D) -> bool: return p.is_minor()))

func ordered(party: RefCounted) -> void:
	_told[party] = 0
	if party.leader().role == "troll":
		_insult = 1.5

func _wants_to_talk(party: RefCounted) -> bool:
	return party.state == "order" and not party.leader().is_walking() and _told.has(party) and _told[party] < (2 if party.leader().need == "company" else 1)

## Waiting costs patience, twice as fast in a hurry.
func _wear_out(delta: float) -> void:
	for party in crowd.counter:
		if party == null or party.state != "order" or party.leader().is_walking() or party.leader() == speaking: # good company makes them forget the time
			continue
		var p: Node3D = party.leader()
		var before: float = p.mood
		p.mood = maxf(0.05, p.mood - delta * (0.009 if p.need == "hurry" else 0.0045))
		party.ticket["mood"] = p.mood
		if [0.75, 0.45, 0.25].any(func(step: float) -> bool: return before > step and p.mood <= step): # the face on their card changes
			GameManager.tickets_changed.emit()
		if before >= 0.3 and p.mood < 0.3 and p != speaking:
			p.bark(Loc.line("bark.impatient"), Color("#FFE2B8"))

# --- choosing a topic ---------------------------------------------------------------------------------
## How well a topic suits someone: 0 = not at all.
func fitness(topic: Dictionary, p: Node3D) -> float:
	var best := 0.0
	for who: String in topic["who"]:
		var fits := 0.0
		if who.begins_with("role:"):
			fits = 20.0 if p.role == who.trim_prefix("role:") else 0.0
		elif who.begins_with("group:"):
			fits = 4.0 if p.party.kind == who.trim_prefix("group:") else 0.0
		elif who == p.archetype:
			fits = 4.0
		elif who == p.age:
			fits = 1.0
		best = maxf(best, fits)
	if best == 0.0 or p.role == "troll" and best < 20.0 or p.is_minor() != topic.has("young"):
		return 0.0
	if topic.has("when") and not topic["when"].has(float(GameManager.day_part)):
		return 0.0
	if topic.has("event"):
		if GameManager.current_modifier.get("id", "") != topic["event"]:
			return 0.0
		best += 1.0
	if topic.has("chaos"):
		if chaos <= 0.0:
			return 0.0
		best = 40.0
	if topic.has("last"):
		if not p.came_with.has(topic["last"]):
			return 0.0
		best = 12.0
	if topic.has("after"):
		if not p.guest.get("topics", {}).has(topic["after"]) or p.came_with.is_empty():
			return 0.0
		best = 30.0
	return best

func pick_topic(p: Node3D) -> String:
	var topics: Dictionary = GameData.table("talks")
	for fresh: bool in [true, false]:
		var weights := {}
		for id: String in topics:
			if p.guest.get("topics", {}).has(id) or fresh and _recent.has(id):
				continue
			var fits := fitness(topics[id], p)
			if fits > 0.0:
				weights[id] = fits
		if not weights.is_empty():
			return GameData.weighted(weights)
	return ""

# --- a conversation -----------------------------------------------------------------------------------
static func key(id: String, step: int, what: String) -> String:
	return "talk.%s.%d.%s" % [id, step, what]

static func rounds(id: String) -> int:
	var count := 0
	while Loc.texts(Loc.FALLBACK).has(key(id, count + 1, "say")):
		count += 1
	return count

## The replies the player can choose from in one round.
static func replies(id: String, step: int) -> Array:
	return REPLIES.filter(func(reply: String) -> bool: return Loc.texts(Loc.FALLBACK).has(key(id, step, reply)))

## Seconds needed to read a line without hurrying.
static func reading_time(text: String) -> float:
	return clampf(1.3 + 0.045 * text.length(), 2.2, 6.5)

func _start(p: Node3D) -> void:
	if not GameManager.choice.is_empty():
		return
	var id := pick_topic(p)
	if id.is_empty():
		_told[p.party] = 99
		return
	_recent.append(id)
	if _recent.size() > 14:
		_recent.pop_front()
	_told[p.party] = _told.get(p.party, 0) + 1
	_chat += 1
	speaking = p
	p.party.chatting = true
	p.rig.look = Vector2.ZERO
	p.rig.sour = 0.0
	p.spotlight(true)
	if p.role != "troll": # a small wave: it is me who is talking
		p.rig.start_gesture("wave", 1.6)
	_say(p, id, 1)

## Carries on with this conversation later, unless it has ended by then.
func _next(seconds: float, what: Callable) -> void:
	var now := _chat
	after(seconds, func() -> void: if now == _chat: what.call())

func _speak(p: Node3D, text: String, seconds: float) -> void:
	GameManager.said.emit(p, text, seconds)
	p.rig.talking = true
	_next(minf(seconds, reading_time(text)) - 0.4, func() -> void: if is_instance_valid(p): p.rig.talking = false)

func _say(p: Node3D, id: String, step: int) -> void:
	if not is_instance_valid(p) or p.party.state != "order":
		_finish(p)
		return
	var insulting: bool = p.role == "troll"
	var answers := replies(id, step)
	var title := tr("talk_title.troll" if insulting else "talk_title." + p.character).format({"name": "%d  %s" % [p.party.slot + 1, tr(p.party.ticket["title"])]})
	var seconds := 10.0 if insulting else THINKING
	if not GameManager.offer({"kind": "talk", "title": title, "color": p.SLOT_COLORS[p.party.slot], "seconds": seconds, "icons": answers,
		"options": answers.map(func(reply: String) -> String: return tr(key(id, step, reply))),
		"pick": func(i: int) -> void: _reply(p, id, step, answers[i]), "ignored": _ignored.bind(p)}):
		_finish(p)
		return
	_speak(p, tr(key(id, step, "say")), seconds)
	if insulting:
		GameManager.temper.annoy(0.22 if step == 1 else 0.10)
		if p.rig.gesture.is_empty() and randf() < 0.5:
			p.rig.start_gesture("point", 2.0)

func _ignored(p: Node3D) -> void:
	if not is_instance_valid(p) or p.party.state != "order":
		_finish(p)
	elif p.role == "troll":
		_finish(p)
		GameManager.temper.annoy(0.10)
	else:
		_part(p, "talk.quiet")

## They leave it at that, with a few words.
func _part(p: Node3D, prefix: String) -> void:
	_chat += 1
	GameManager.forget_choice("talk")
	GameManager.said.emit(null, "", 0.0)
	var text := Loc.line(prefix)
	_speak(p, text, 2.4)
	_next(2.4, _finish.bind(p))

func _finish(p: Node3D) -> void:
	_chat += 1
	_pause = randf_range(PAUSE[0], PAUSE[1])
	if speaking == p or not is_instance_valid(speaking):
		speaking = null
	if is_instance_valid(p):
		GameManager.said.emit(p, "", 0.0)
		p.rig.talking = false
		p.spotlight(false)
		if p.party.state != "show":
			p.party.chatting = false

func _reply(p: Node3D, id: String, step: int, reply: String) -> void:
	var words := tr(key(id, step, reply))
	var seconds := clampf(0.9 + 0.022 * words.length(), 1.5, 2.8) # they have just read it on the button
	GameManager.said.emit(null, words, seconds + 1.2)
	if step == 1:
		GameManager.temper.chats += 1
	if not is_instance_valid(p):
		_finish(p)
		return
	GameManager.said.emit(p, "", 0.0)
	p.rig.talking = false
	_next(seconds, _react.bind(p, id, step, reply))

func _react(p: Node3D, id: String, step: int, reply: String) -> void:
	if not is_instance_valid(p) or p.party.state != "order":
		_finish(p)
		return
	var words := tr(key(id, step, reply + "_re"))
	var seconds := reading_time(words)
	_speak(p, words, seconds)
	if p.role == "troll":
		_troll_reacts(p, reply)
	else:
		_customer_reacts(p, id, reply)
	_next(seconds, _say.bind(p, id, step + 1) if step < rounds(id) else _finish.bind(p))

func _customer_reacts(p: Node3D, id: String, reply: String) -> void:
	var temper: Node = GameManager.temper
	var liked: float = CHARACTERS[p.character].get(reply, 0.35)
	if p.role == "fan": # they adore him either way
		liked = maxf(liked, 0.20)
	elif p.archetype == "police_officer":
		liked = maxf(liked, 0.10)
	elif p.is_minor():
		liked = maxf(liked, 0.18)
	if p.need == "company":
		liked += 0.06
	p.mood = clampf(p.mood + liked * (1.0 if reply == "treat" else ROUND_WEIGHT), 0.05, 1.0)
	p.party.ticket["mood"] = p.mood
	GameManager.tickets_changed.emit()
	match reply:
		"kind", "ask": temper.feel(0.03)
		"joke": temper.feel(0.04 if liked > 0.0 else -0.02)
		"gruff": # lets off steam, whatever they think of it
			temper.annoy(-0.06)
			temper.feel(0.0 if liked > 0.0 else -0.03)
		"treat":
			p.party.ticket["treat"] = true
			GameManager.tickets_changed.emit()
			temper.annoy(-0.30)
			temper.feel(0.15)
			p.bark(Loc.line("bark.treat"), Color("#D8F5C8"))
	if reply == "joke" and liked > 0.0:
		p.rig.laugh(1.6)
	elif p.role == "fan":
		p.emote(["😍", "🥰", "❤️"].pick_random())
	else:
		p.emote("😊" if liked > 0.15 else "🙂" if liked > 0.0 else "😕")
	if liked < 0.0:
		p.rig.sour = 0.7
	var guest: Dictionary = GameManager.guests.remember(p)
	guest["topics"][id] = reply
	guest["hearts"] = clampi(guest["hearts"] + (1 if liked > 0.0 else -1), -5, 5)
	if reply in ["kind", "gruff"]:
		GameManager.guests.mark(p, reply)

func _troll_reacts(p: Node3D, reply: String) -> void:
	var temper: Node = GameManager.temper
	match reply:
		"kind", "ask": temper.annoy(0.03)
		"joke": # the street laughs with the chef
			temper.annoy(-0.12)
			temper.feel(0.05)
			crowd.social.applaud("laugh", p.position, 6.0)
			p.rig.sour = 1.0
			p.mood -= 0.18
			if p.mood < 0.2:
				after(3.8, give_up.bind(p))
		"gruff":
			temper.annoy(-0.04)
			_insult -= 2.0
			p.rig.talking = false
			p.rig.laugh(2.0)

## Nothing works on this chef: the troll becomes a customer like any other.
func give_up(p: Node3D) -> void:
	if is_instance_valid(p) and p.role == "troll":
		p.role = ""
		p.mood = 0.4
		p.rig.sour = 0.0
		p.emote("🥱")
		_told[p.party] = 99
		if speaking == p:
			_finish(p)
		GameManager.tickets_changed.emit()

# --- what happened to them ----------------------------------------------------------------------------
func served(party: RefCounted, result: Dictionary) -> void:
	var p: Node3D = party.leader()
	_told.erase(party)
	if speaking == p: # the food comes first
		if p.role == "troll":
			GameManager.forget_choice("talk")
			_finish(p)
		else:
			_part(p, "talk.served")
	if p.role == "troll":
		if result["quality"] in ["golden", "well_done"]:
			p.bark(Loc.line("bark.troll_done"))
			GameManager.temper.annoy(-0.25)
		p.role = ""
	GameManager.guests.mark(p, {"golden": "golden", "underdone": "burnt", "overdone": "burnt"}.get(result["quality"], "fine"))

## The police hear about everything.
func cause_chaos() -> void:
	chaos = CHAOS
	if randf() < 0.5 and not crowd.parties.any(func(party: RefCounted) -> bool: return party.kind == "patrol"):
		after(randf_range(4.0, 10.0), func() -> void: if crowd.queue.size() < 5: crowd.add_customer("patrol"))
