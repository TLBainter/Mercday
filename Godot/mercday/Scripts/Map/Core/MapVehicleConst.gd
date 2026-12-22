@tool
class_name MapVehicleConst extends RefCounted

#Vehicle constants: speeds, the schedule period, night halts, sim timing, picking and liveries.

enum State {AT_HALL, WAIT_DAWN, OUT, AT_TARGET, BACK, DONE}
enum Ambient {MOVING, STOPPED, YIELDING}

const COACH_KM_PER_DAY := 45.0
const TRAIN_KM_PER_DAY := 250.0
const AIRSHIP_KM_PER_DAY := 300.0
const PERIOD_MIN := 475200
const NIGHT_HALT_FROM := 1320
const NIGHT_HALT_TO := 360
#A clock within this many minutes before 22:00 reads as night, and within this many before 06:00 reads as day.
const NIGHT_TOL_MIN: float = 0.5
#Clearance in image or map px between a resting vehicle and a bridge or crossing disc.
const CAMP_CLEAR_PX: float = 13.0
#Speed factors inside a no-rest span (a bridge, crossing, junction or rail run) for a foot party and a coach.
const FOOT_CROSSING_SPEED_MULT: float = 4.0
const COACH_CROSSING_SPEED_MULT: float = 6.0
#Minutes before 06:00 in which a foot party or coach resting in a city zone moves, hidden, to the zone end.
const DAWN_MOVE_MIN: float = 1.0
const DWELL_TRAIN_MIN := 60
const AIRSHIP_DWELL_MIN := 60
#Height of an airship pose that has no profile.
const AIRSHIP_ALT_Y: float = 240.0
#Highest profile value.
const AIRSHIP_ALT_MAX: float = 400.0
#Airship flight profile rules in image px: clearance over the disc mean, share of the disc top above the mean, least
#height over the disc top (also the stop height), disc radius, sample spacing, slope, look-ahead, easing, stop easing.
const AIRSHIP_CLEAR_Y: float = 120.0
const AIRSHIP_SKEW: float = 0.5
const AIRSHIP_FLOOR_Y: float = 40.0
const AIRSHIP_DISC_PX: float = 16.0
const AIRSHIP_SAMPLE_PX: float = 8.0
const AIRSHIP_SLOPE: float = 0.5
const AIRSHIP_LOOK_PX: float = 120.0
const AIRSHIP_EASE_PX: float = 120.0
const AIRSHIP_STOP_EASE_PX: float = 60.0
#Full bank on a baked turn arc, reached AIRSHIP_BANK_RAMP_PX of flight past the arc start and left as far before its end.
const AIRSHIP_BANK: float = 4.0 * PI / 180.0
#Map px of flight over which the bank eases in after the departure stop and out before the tangent point.
const AIRSHIP_BANK_RAMP_PX: float = 6.0
const AIRSHIP_TURN_RADIUS_PX: float = 24.0
#Radians of heading per minute of a full-speed turn on the baked arc.
const AIRSHIP_ARC_RATE: float = AIRSHIP_KM_PER_DAY / 1440.0 / MapConst.KM_PER_PX / AIRSHIP_TURN_RADIUS_PX
#A hovering airship moves with the MapAnimClock loop (MapConst.WATER_LOW_FRAMES frames at MapConst.FIRE_FPS): loop frames
#per prop frame flip, bob height and drift circle radius in px, and the bobs and drift circles that fit one loop. The
#flip rate stays below the flight prop rate at the play clock speed. The vehicle shader mirrors these.
const AIRSHIP_HOVER_FLIP_FRAMES: int = 4
const AIRSHIP_HOVER_PROP_HZ: float = 1.0 * MapConst.FIRE_FPS / AIRSHIP_HOVER_FLIP_FRAMES
const AIRSHIP_HOVER_BOB_PX: float = 1.0
const AIRSHIP_HOVER_DRIFT_PX: float = 2.0
const AIRSHIP_HOVER_BOB_CYCLES: int = 2
const AIRSHIP_HOVER_DRIFT_CYCLES: int = 1
const STEP_CHECK_MIN := 5
#Wall ms of yield accounting per frame; a longer pass resumes next frame and the display eases once it completes.
const ACCOUNT_BUDGET_MS: float = 4.0
#Most frames a pass longer than EASE_MAX_STEP minutes (a drive, not a clock tick) may span, one slice per frame.
const LONG_PASS_FRAMES: int = 6
#Hard cap on one slice of a long pass; the pass takes fewer frames when its estimate fits them at this cap.
const LONG_SLICE_MS: float = 8.0
#Share of the day ms per minute that seeds the first long pass estimate before any long pass completes.
const LONG_RATE_SEED: float = 0.6
#Minute that never comes: no merc vehicle moves again, or a zone list stays empty for the rest of the pass.
const NEVER_MIN: int = 1 << 62
const MERC_COACH_CAP := 16
const MERC_TRAIN_CAP := 6
const MERC_AIRSHIP_CAP := 4
const MERC_FOOT_CAP := 32
#Min seconds between eased pose pushes: just under one 60 Hz frame, so a 60 Hz display pushes every frame.
const POSE_DT: float = 0.9 / 60.0
const EASE_MAX_STEP := 120
#A coach holds at a CROSSING while a moving train car centre is this near, or its engine this far before it.
const CROSS_CAR_PX: float = 16.0
const CROSS_ENGINE_PX: float = 20.0
#Ambient train yield: run speed range as a share of line speed, largest shift and look-ahead in minutes, minutes kept
#clear before and after a party window, and the shortest stand a recovery or a speed-up leaves.
const TRAIN_YIELD_SLOW: float = 0.5
const TRAIN_YIELD_FAST: float = 1.2
const TRAIN_YIELD_SHIFT_MAX := 1440
const TRAIN_YIELD_AHEAD_MIN := 1440
const TRAIN_YIELD_MARGIN_MIN := 10
const TRAIN_DWELL_FLOOR_MIN := 15
#Minutes before a merc coach enters a zone from which an ambient coach holds short of it.
const YIELD_AHEAD_MIN := 30
const SMOKE_POOL := 600
const FIRE_SMOKE_MIN_ZOOM := 1.01
const WIND_SEED := 7193
const WIND_DT := 0.25
#Wind heading (20 deg) while no field wind is given.
const WIND_HEADING_BASE: float = PI / 9.0
const POLL_S := 0.08
const HIT_PX_COACH := 16.0
const HIT_PX_TRAIN := 24.0
const HIT_PX_AIRSHIP := 28.0
const TRAIN_MARGIN_PX := 120.0
const HOVER_TINT := 0.42
const HOVER_MUL := 1.12

const IRON := Color("#2e2b30")
const GOLD := Color("#fae39a")
const WOOD := Color("#875832")
const COPPER := Color("#b8683a")
const SLATE := Color("#5c6672")
const MERC_TRAIN_BODY := Color("#7a1e2c")
const MERC_TRAIN_TRIM := GOLD
#Body and trim colour per livery; nation coaches take MapNations.prop_tint of the label colour, iron trim.
const LIVERY: Dictionary = {
	"merc": [IRON, GOLD],
	"merc_train": [MERC_TRAIN_BODY, MERC_TRAIN_TRIM],
	"wood": [WOOD, IRON],
	"copper": [COPPER, IRON],
	"slate": [SLATE, GOLD],
}


static func km_per_min(kind: String) -> float:
	match kind:
		"train": return TRAIN_KM_PER_DAY / 1440.0
		"airship": return AIRSHIP_KM_PER_DAY / 1440.0
	return COACH_KM_PER_DAY / 1440.0


static func air_rules() -> FlightProfile.Rules:
	var r := FlightProfile.Rules.new()
	r.clear = AIRSHIP_CLEAR_Y
	r.skew = AIRSHIP_SKEW
	r.floor_clear = AIRSHIP_FLOOR_Y
	r.radius = AIRSHIP_DISC_PX
	r.step = AIRSHIP_SAMPLE_PX
	r.slope = AIRSHIP_SLOPE
	r.look = AIRSHIP_LOOK_PX
	r.ease = AIRSHIP_EASE_PX
	r.stop_ease = AIRSHIP_STOP_EASE_PX
	r.cap = AIRSHIP_ALT_MAX
	return r


static func livery_colors(livery: String) -> Array:
	if LIVERY.has(livery):
		return LIVERY[livery]
	if livery.begins_with("#"):
		return [MapNations.prop_tint(Color(livery)), IRON]
	return LIVERY["merc"]


#Livery key of a merc vehicle of kind: trains wear their own palette, every other kind the merc one.
static func merc_livery(kind: StringName) -> String:
	return "merc_train" if kind == &"train" else "merc"
