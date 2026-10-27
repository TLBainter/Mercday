@tool
class_name MapVehicleConst extends RefCounted

#Vehicle constants: speeds, the schedule period, night halts, sim timing, picking and liveries.

enum State {AT_HALL, WAIT_DAWN, OUT, AT_TARGET, BACK, DONE}
enum Ambient {MOVING, STOPPED, YIELDING}

const COACH_KM_PER_DAY := 45.0
const TRAIN_KM_PER_DAY := 250.0
const PERIOD_MIN := 475200
const NIGHT_HALT_FROM := 1320
const NIGHT_HALT_TO := 360
const DWELL_TRAIN_MIN := 60
const STEP_CHECK_MIN := 5
const MERC_COACH_CAP := 16
const MERC_TRAIN_CAP := 6
const POSE_DT := 0.055
const EASE_MAX_STEP := 60
#A coach holds at a CROSSING while a moving train car centre is this near, or its engine this far before it.
const CROSS_CAR_PX: float = 16.0
const CROSS_ENGINE_PX: float = 20.0
const SMOKE_POOL := 600
const FIRE_SMOKE_MIN_ZOOM := 1.01
const WIND_SEED := 7193
const WIND_DT := 0.25
const POLL_S := 0.08
const HIT_PX_COACH := 16.0
const HIT_PX_TRAIN := 24.0
const TRAIN_MARGIN_PX := 120.0
const HOVER_TINT := 0.42
const HOVER_MUL := 1.12

const IRON := Color("#2e2b30")
const GOLD := Color("#fae39a")
const WOOD := Color("#875832")
const COPPER := Color("#b8683a")
const SLATE := Color("#5c6672")
#Body and trim colour per livery; nation coaches take MapNations.prop_tint of the label colour, iron trim.
const LIVERY: Dictionary = {
	"merc": [IRON, GOLD],
	"wood": [WOOD, IRON],
	"copper": [COPPER, IRON],
	"slate": [SLATE, GOLD],
}


static func km_per_min(kind: String) -> float:
	return (TRAIN_KM_PER_DAY if kind == "train" else COACH_KM_PER_DAY) / 1440.0


static func livery_colors(livery: String) -> Array:
	if LIVERY.has(livery):
		return LIVERY[livery]
	if livery.begins_with("#"):
		return [MapNations.prop_tint(Color(livery)), IRON]
	return LIVERY["merc"]
