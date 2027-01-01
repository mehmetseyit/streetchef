extends Node
## How the chef feels. Good hot dogs in a row lift his mood and earn a show; bad ones and trolls fill the
## anger meter. When it is full the player decides what he does (see scripts/world/show.gd), and if they
## wait too long he snaps on his own. Nothing here can end the game.

signal changed()
signal boiled_over()          ## the meter is full
signal earned_show()
signal grumbled(bad_ones: int) ## another bad hot dog; how many in a row

const MOODS := [[0.70, "radiant"], [0.25, "cheerful"], [-0.25, "calm"], [-0.65, "grumpy"], [-9.0, "furious"]]
const SHOWS := [3, 6, 10, 15, 20] ## good ones in a row that earn a show, then every 10
const USUAL_MOOD := 0.10
const CHEF_SAVED := ["mood", "streak", "best_streak", "chats", "thrown", "kicked"]

var mood: float = USUAL_MOOD  ## -1 furious .. 1 on fire
var anger: float = 0.0        ## 0 .. 1
var streak: int = 0           ## good hot dogs in a row; below zero: bad ones
var boiling: bool = false
# Today
var best_streak: int = 0
var chats: int = 0
var thrown: int = 0
var kicked: int = 0

func _process(delta: float) -> void:
	if not GameManager.is_day_active or GameManager.show_running or GameManager.current_state == GameManager.GameState.PAUSED:
		return
	mood = move_toward(mood, USUAL_MOOD, delta * 0.004)
	if not boiling:
		anger = maxf(0.0, anger - delta * 0.0025)

func mood_name() -> String:
	if anger > 0.8:
		return "furious"
	for step: Array in MOODS:
		if mood >= step[0]:
			return step[1]
	return "calm"

func feel(amount: float) -> void:
	mood = clampf(mood + amount, -1.0, 1.0)
	changed.emit()

func annoy(amount: float) -> void:
	if boiling:
		return
	if amount > 0.0: # in a bad mood everything is worse
		amount *= 1.0 + 0.6 * maxf(0.0, -mood)
	anger = clampf(anger + amount, 0.0, 1.0)
	if anger >= 1.0:
		boiling = true
		boiled_over.emit()
	changed.emit()

func served(result: Dictionary) -> void:
	var fits: float = result["match"]
	var quality: String = result["quality"]
	if quality in ["underdone", "overdone"] or fits < 0.75:
		streak = mini(streak, 0) - 1
		mood = maxf(-1.0, mood - 0.20)
		annoy(0.25)
		grumbled.emit(-streak)
	elif fits < 0.85:
		streak = 0
	else:
		streak = maxi(streak, 0) + 1
		best_streak = maxi(best_streak, streak)
		mood = minf(1.0, mood + (0.10 if quality == "golden" else 0.05))
		if not boiling:
			anger = maxf(0.0, anger - 0.06)
		if streak in SHOWS or streak > SHOWS[-1] and streak % 10 == 0:
			earned_show.emit()
	changed.emit()

## What customers pay extra: happy people and a chef on a roll.
func tip_factor(customer_mood: float) -> float:
	return (0.85 + 0.30 * clampf(customer_mood, 0.0, 1.0)) * (1.0 + 0.04 * clampi(streak - 2, 0, 6))

## The steam is out, one way or another.
func cool_down(left: float, mood_change: float = 0.0) -> void:
	boiling = false
	anger = left
	feel(mood_change)

func new_day() -> void:
	best_streak = 0
	chats = 0
	thrown = 0
	kicked = 0
	anger = 0.0
	boiling = false
	streak = 0
	mood = maxf(mood, USUAL_MOOD) # he slept on it
	changed.emit()

func to_save() -> Dictionary:
	var data := {}
	for key: String in CHEF_SAVED:
		data[key] = snappedf(get(key), 0.01) if get(key) is float else get(key)
	return data

func from_save(data: Dictionary) -> void:
	anger = 0.0
	boiling = false
	for key: String in CHEF_SAVED:
		if key == "mood":
			mood = float(data.get(key, USUAL_MOOD))
		else:
			set(key, int(data.get(key, 0)))
	changed.emit()
