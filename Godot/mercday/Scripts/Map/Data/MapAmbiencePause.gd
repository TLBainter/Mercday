class_name MapAmbiencePause extends RefCounted
#Gain a paused campaign clock puts on the map ambience voices: one level for plain voices and one for Creature voices.
#Each step moves both in dB toward their targets (Pause Gain and Pause Creature Gain while paused, 1 while running),
#closing 1 - exp(-dt / Pause Fade Sec) of the gap over dt real seconds, so the fade is the same at any frame rate, and
#never more than Max Step Db in one step. Within SNAP_DB of its target a level lands on it.

const SNAP_DB: float = 0.01

var tuning: MapAmbienceTuning = null
var plain_db: float = 0.0
var creature_db: float = 0.0


func _tuning() -> MapAmbienceTuning:
	if tuning == null:
		tuning = MapAmbienceTuning.shared()
	return tuning


func step(dt: float, paused: bool) -> void:
	var t: MapAmbienceTuning = _tuning()
	var k: float = 1.0 - exp(-maxf(dt, 0.0) / t.pause_fade_sec)
	plain_db = _toward(plain_db, target_db(false, paused), k, t.max_step_db)
	creature_db = _toward(creature_db, target_db(true, paused), k, t.max_step_db)


#dB level a plain or creature voice settles at while paused or running.
func target_db(creature: bool, paused: bool) -> float:
	if not paused:
		return 0.0
	return linear_to_db(_tuning().pause_creature_gain if creature else _tuning().pause_gain)


#Linear gain on a plain or creature voice now.
func gain(creature: bool) -> float:
	return db_to_linear(creature_db if creature else plain_db)


static func _toward(v: float, goal: float, k: float, cap: float) -> float:
	var out: float = v + clampf((goal - v) * k, -cap, cap)
	return goal if absf(goal - out) < SNAP_DB else out
