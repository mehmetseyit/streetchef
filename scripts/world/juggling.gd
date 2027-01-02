extends RefCounted
## Juggling by the book. A pattern is a row of throws, one per beat, left and right hand in turn, written as
## jugglers do: 3 crosses to the other hand, 4 goes up and comes back to the same one, 2 is kept for a
## moment, 1 is passed across, 0 is an empty hand. From that follows where every prop and both palms are
## at any time, so what flies is thrown and caught where the hands really are.

const GRAVITY := 9.0
const PASS_SECONDS := 0.20                  ## a throw of 1

var beat: float
var dwell: float                            ## seconds a hand keeps what it caught
var handles: bool                           ## knives and spatulas: caught by the handle, turning in the air
var inside: Vector3                         ## where the left hand throws
var outside: Vector3                        ## where it catches
var size: float                             ## height of the prop's middle above the palm
var balance: float                          ## distance from the handle to the point it turns around
var props: Array = []                       ## per prop: [from, to, hand, caught where, in the air?, turns], in order of time
var hands: Array = [[], []]                 ## per hand: [seconds, place, velocity, holding afterwards?]

## count: props. start: seconds they are held before the first throw.
func _init(throws: Array, count: int, with_handles: bool, prop_size: float, prop_balance: float = 0.0, seconds_per_beat: float = 0.33, start: float = 0.9) -> void:
	beat = seconds_per_beat
	dwell = beat * 1.2
	handles = with_handles
	size = prop_size
	balance = prop_balance
	inside = Vector3(0.15, 1.17, 0.37) if handles else Vector3(0.10, 1.17, 0.36)
	outside = Vector3(0.31, 1.20, 0.36) if handles else Vector3(0.27, 1.20, 0.34)
	var landing := {}                       # beat -> prop that is thrown then
	var held := {}                          # prop -> [since, hand, second in the same hand?]
	for i in count:
		landing[i] = i
		props.append([])
		held[i] = [-1.0, i % 2, i >= 2]
	for hand in 2:
		hands[hand].append([start - 0.5, _side(outside, hand), Vector3.ZERO, hand < count])
	for i in throws.size():
		var throw: int = throws[i]
		if not landing.has(i) or throw == 0:
			continue
		var prop: int = landing[i]
		landing.erase(i)
		landing[i + throw] = prop
		if throw == 2:
			continue
		var from := i % 2
		var to := (i + throw) % 2
		var leaves := start + i * beat
		var flight := PASS_SECONDS if throw == 1 else throw * beat - dwell
		var a := _side(inside, from)
		var b := _side(outside if throw != 1 else inside + Vector3(0.05, 0, 0), to)
		var speed := (b - a) / flight + Vector3.UP * GRAVITY * flight * 0.5
		props[prop].append([held[prop][0], leaves, from, held[prop][2], false, 0])
		props[prop].append([leaves, leaves + flight, a, speed, true, 0 if throw == 1 else throw - 2 if count == 1 else 1])
		held[prop] = [leaves + flight, to, false]
		hands[from].append([leaves, a, (speed * 0.45).limit_length(1.5), false])
		hands[to].append([leaves + flight, b, Vector3(0, -0.9 if throw > 1 else -0.2, 0), true])
	for prop in count:
		props[prop].append([held[prop][0], INF, held[prop][1], held[prop][2], false, 0])
	for hand in 2:
		hands[hand].sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])

static func _side(at: Vector3, hand: int) -> Vector3:
	return at if hand == 0 else Vector3(-at.x, at.y, at.z)

## Place of a palm, in the chef's own space.
func palm(hand: int, t: float) -> Vector3:
	var events: Array = hands[hand]
	var next := 0
	while next < events.size() and events[next][0] <= t:
		next += 1
	if next == 0:
		return events[0][1]
	var a: Array = events[next - 1]
	if next == events.size(): # the last one comes to rest
		return a[1] + a[2] * (1.0 - exp(-(t - a[0]) * 9.0)) / 9.0
	var b: Array = events[next]
	var span: float = b[0] - a[0]
	var way := (t - float(a[0])) / span
	# A long wait is spent at ease, not in slow motion
	var bend := minf(span, 0.55)
	return (a[1] as Vector3).cubic_interpolate(b[1], b[1] - a[2] * 2.0 * bend, a[1] + b[2] * 2.0 * bend, way)

func holding(hand: int, t: float) -> bool:
	var now := false
	for event: Array in hands[hand]:
		if event[0] > t + 0.05: # the fingers open a moment before
			break
		now = event[3]
	return now

## Place and turn of a prop, in the chef's own space.
func prop(index: int, t: float) -> Transform3D:
	var phase: Array = props[index][-1]
	for p: Array in props[index]:
		if t < p[1]:
			phase = p
			break
	var still := Basis(Vector3.RIGHT, 1.15) if handles else Basis.IDENTITY # the blade points forward and a little up
	var up := Vector3(0, size, 0.0)
	if not phase[4]:
		var beside := Vector3(0.0, 0.035, 0.055) if phase[3] else Vector3.ZERO
		return Transform3D(still, palm(phase[2], t) + up + beside)
	var since: float = t - phase[0]
	var way := since / (float(phase[1]) - float(phase[0]))
	var at: Vector3 = phase[2] + phase[3] * since + Vector3.DOWN * GRAVITY * 0.5 * since * since + up
	if not handles:
		return Transform3D(Basis(Vector3(0.9, 0.2, 0.3).normalized(), -TAU * way), at)
	var turned := Basis(Vector3.RIGHT, -TAU * float(phase[5]) * way) * still
	return Transform3D(turned, at + still.y * balance - turned.y * balance)

## The highest prop in the air, for the eyes to follow.
func highest(t: float) -> Vector3:
	var best := Vector3(0, 1.3, 0.4)
	for i in props.size():
		var at := prop(i, t).origin
		if at.y > best.y:
			best = at
	return best
