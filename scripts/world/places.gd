extends RefCounted
## Where people stop on the street (positions match art/scripts/town.py).

## Doorways: a point hidden behind the facade, the step in front of it, and how busy it is per part of the day.
const DOORS := [
	{"inside": Vector3(-11.95, 0, -10.25), "outside": Vector3(-11.0, 0, -10.25), "busy": [3.0, 2.0, 1.5, 2.0]}, # metro
	{"inside": Vector3(13.45, 0, 15.50), "outside": Vector3(12.5, 0, 15.50), "busy": [2.5, 2.0, 1.5, 1.5]},     # tram
	{"inside": Vector3(-7.95, 0, 1.95), "outside": Vector3(-7.0, 0, 1.95), "busy": [1.5, 0.6, 0.6, 0.1]},       # bakery
	{"inside": Vector3(8.95, 0, 1.325), "outside": Vector3(8.0, 0, 1.325), "busy": [0.6, 1.0, 1.0, 1.2]},       # cafe
	{"inside": Vector3(8.95, 0, 10.65), "outside": Vector3(8.0, 0, 10.65), "busy": [0.8, 0.6, 0.8, 0.4]},       # gym
	{"inside": Vector3(-7.95, 0, 14.60), "outside": Vector3(-7.0, 0, 14.60), "busy": [0.1, 0.4, 0.6, 0.8]},     # music shop
	{"inside": Vector3(-5.18, 0, -12.45), "outside": Vector3(-5.18, 0, -11.5), "busy": [0.1, 0.6, 0.5, 1.4]},   # bistro
	{"inside": Vector3(6.55, 0, -2.80), "outside": Vector3(6.55, 0, -1.85), "busy": [0.0, 0.2, 1.0, 1.8]}       # cinema
]

## Shop windows and other things worth a look, with the direction to face.
const SIGHTS := [
	[Vector3(-6.9, 0, -2.6), -PI / 2], [Vector3(-6.6, 0, 9.0), -PI / 2],
	[Vector3(-4.6, 0, 16.3), 0.0], [Vector3(-0.4, 0, 16.6), 0.0], [Vector3(5.6, 0, 16.6), 0.0], [Vector3(11.0, 0, 16.7), 0.0],
	[Vector3(7.7, 0, 4.6), PI / 2], [Vector3(7.7, 0, 11.4), PI / 2], [Vector3(5.0, 0, -1.7), PI], [Vector3(-9.2, 0, -11.4), PI],
	[Vector3(1.6, 0, 16.7), 0.0]
]

const TABLES := [Vector3(2.95, 0, 1.90), Vector3(-2.95, 0, 1.95), Vector3(3.50, 0, 5.20), Vector3(-3.50, 0, 5.20), Vector3(-4.10, 0, 8.20), Vector3(5.00, 0, 9.20), Vector3(-3.70, 0, 11.20)]
## Rooms and yards inside the blocks, and the chef's side of the cart: nobody walks there.
const CLOSED := [Rect2(-13.0, -8.4, 5.5, 12.7), Rect2(-3.2, -13.4, 12.8, 10.9), Rect2(-2.2, -3.0, 4.4, 4.35)]
const CIRCLES := [Vector3(-3.7, 0, 14.3), Vector3(3.4, 0, 12.1), Vector3(5.2, 0, 0.6), Vector3(10.2, 0, 15.6)]
const BENCHES := [[Vector3(-6.75, 0, 11.0), 90.0], [Vector3(-6.75, 0, 12.75), 90.0], [Vector3(7.85, 0, 12.6), -90.0], [Vector3(0.60, 0, 14.3), 180.0], [Vector3(-6.95, 0, -7.2), 90.0]]
const BISTROS := [[Vector3(7.55, 0, -0.60), 90.0], [Vector3(7.55, 0, 6.25), 90.0], [Vector3(7.55, 0, 8.35), 90.0], [Vector3(-6.55, 0, 7.1), 90.0], [Vector3(-2.9, 0, 16.4), 0.0], [Vector3(2.2, 0, 16.4), 0.0], [Vector3(-6.60, 0, -11.35), 0.0]]
## Where people stop to watch the chef, and how many side by side: out of the way of those who come and go.
const WATCH := [[Vector3(1.72, 0, 4.7), 1], [Vector3(-1.72, 0, 4.7), 1], [Vector3(-2.2, 0, 6.8), 3], [Vector3(4.9, 0, 2.5), 2], [Vector3(-4.9, 0, 4.6), 2]]
const FOUNTAIN := Vector3(0.60, 0, 8.7)

## Every place a party can settle: {kind, center, seats, busy}. Seats: [position, heading, seat height].
## Tables and circles have no fixed seats; people spread evenly around them.
static func spots() -> Array:
	var all := []
	for at: Vector3 in TABLES:
		all.append({"kind": "table", "center": at, "radius": 0.68, "seats": [], "room": 5, "busy": false})
	for at: Vector3 in CIRCLES:
		all.append({"kind": "circle", "center": at, "radius": 0.55, "seats": [], "room": 5, "busy": false})
	for bench: Array in BENCHES:
		var turn := Basis(Vector3.UP, deg_to_rad(bench[1]))
		var seats := []
		for x: float in [-0.45, 0.45, 0.0]:
			seats.append([bench[0] + turn * Vector3(x, 0, 0.06), deg_to_rad(bench[1]), 0.463])
		all.append({"kind": "bench", "center": bench[0] + turn * Vector3(0, 0, 0.8), "seats": seats, "room": 2, "busy": false})
	for set_: Array in BISTROS:
		var turn := Basis(Vector3.UP, deg_to_rad(set_[1]))
		var seats := []
		for x: float in [-0.66, 0.66]:
			seats.append([set_[0] + turn * Vector3(x, 0, 0), deg_to_rad(set_[1]) - signf(x) * PI / 2.0, 0.466])
		all.append({"kind": "bistro", "center": set_[0], "seats": seats, "room": 2, "busy": false})
	for sight: Array in SIGHTS:
		all.append({"kind": "sight", "center": sight[0], "yaw": sight[1], "seats": [], "room": 3, "busy": false})
	for place: Array in WATCH:
		var at: Vector3 = place[0]
		all.append({"kind": "watch", "center": at, "yaw": atan2(-at.x, -1.2 - at.z), "seats": [], "room": place[1], "busy": false})
	for k in 4: # on the rim of the fountain
		var middle := TAU * k / 4.0 + 0.3
		var seats := []
		for i in 3:
			var a := middle + [0.0, 0.52, -0.52][i] as float
			seats.append([FOUNTAIN + Vector3(sin(a), 0, cos(a)) * 1.24, a, 0.41])
		all.append({"kind": "rim", "center": FOUNTAIN + Vector3(sin(middle), 0, cos(middle)) * 2.1, "seats": seats, "room": 3, "busy": false})
	return all
