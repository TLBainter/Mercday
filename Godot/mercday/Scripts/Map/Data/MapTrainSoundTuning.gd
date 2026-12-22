class_name MapTrainSoundTuning extends RefCounted
#Hearing, fade, filter and horn tunables of MapTrainSound, read from MapTrainSoundTuning.tsv (Key, Value).
#Fade In Sec and Fade Out Sec: seconds the loop takes from silence to full and back. Core: the centred share of the
#half frame heard at full; Low Gain the share of full volume for a centred train without the cursor. Zoom Gate: the zoom
#under which trains are silent, ramping to full over Zoom Ramp. Hover Frac: the share of the frame width around the
#cursor heard at full, falling to nothing at Hover Spread times that. Near: the centring distance that maps to the
#furthest cutoff; Far Hz that cutoff, reached at Cutoff Octaves Per Sec at most; Far Depth the share of the octaves
#from open to Far Hz the cutoff closes at Near. Gain Db: the loop volume at full.
#Horn Db: the horn volume for a full departure, needing Horn Min Depart of departure gain, held under the loop level
#with Horn Floor under it, rising over Horn Rise Sec and at most one per Horn Gap Sec. Wrap Fade Sec: the equal power
#crossfade at a loop wrap. Step Hz: the steps a second of the train timer. A missing key keeps its default, a value
#outside its range is clamped, and an unknown key or non-number is reported in errors.

const TSV_PATH: String = "res://TSVs/MapTrainSoundTuning.tsv"
const DEFAULTS: Dictionary = {
	"Fade In Sec": 4.0,
	"Fade Out Sec": 2.5,
	"Core": 0.15,
	"Low Gain": 0.12,
	"Zoom Gate": 0.97,
	"Zoom Ramp": 0.03,
	"Hover Frac": 0.04,
	"Hover Spread": 4.0,
	"Near": 1.3,
	"Far Hz": 900.0,
	"Far Depth": 1.0,
	"Cutoff Octaves Per Sec": 2.0,
	"Gain Db": -4.0,
	"Horn Db": -14.0,
	"Horn Min Depart": 0.3,
	"Horn Floor": 0.3,
	"Horn Rise Sec": 0.15,
	"Horn Gap Sec": 20.0,
	"Wrap Fade Sec": 3.0,
	"Step Hz": 4.0,
}
const CLAMPS: Dictionary = {
	"Fade In Sec": Vector2(0.1, 60.0),
	"Fade Out Sec": Vector2(0.1, 60.0),
	"Core": Vector2(0.0, 0.95),
	"Low Gain": Vector2(0.0, 1.0),
	"Zoom Gate": Vector2(0.0, 1.0),
	"Zoom Ramp": Vector2(0.001, 1.0),
	"Hover Frac": Vector2(0.001, 1.0),
	"Hover Spread": Vector2(1.01, 50.0),
	"Near": Vector2(0.01, 10.0),
	"Far Hz": Vector2(20.0, 20000.0),
	"Far Depth": Vector2(0.0, 1.0),
	"Cutoff Octaves Per Sec": Vector2(0.01, 40.0),
	"Gain Db": Vector2(-80.0, 12.0),
	"Horn Db": Vector2(-80.0, 12.0),
	"Horn Min Depart": Vector2(0.0, 1.0),
	"Horn Floor": Vector2(0.0, 1.0),
	"Horn Rise Sec": Vector2(0.01, 10.0),
	"Horn Gap Sec": Vector2(0.0, 600.0),
	"Wrap Fade Sec": Vector2(0.1, 30.0),
	"Step Hz": Vector2(2.0, 4.0),
}

static var _shared: MapTrainSoundTuning = null

var params: Dictionary = DEFAULTS.duplicate()
var errors: PackedStringArray = PackedStringArray()
var fade_in_sec: float = 4.0
var fade_out_sec: float = 2.5
var core: float = 0.15
var low_gain: float = 0.12
var zoom_gate: float = 0.97
var zoom_ramp: float = 0.03
var hover_frac: float = 0.04
var hover_spread: float = 4.0
var near: float = 1.3
var far_hz: float = 900.0
var far_depth: float = 1.0
var cutoff_octaves_per_sec: float = 2.0
var gain_db: float = -4.0
var horn_db: float = -14.0
var horn_min_depart: float = 0.3
var horn_floor: float = 0.3
var horn_rise_sec: float = 0.15
var horn_gap_sec: float = 20.0
var wrap_fade_sec: float = 3.0
var step_hz: float = 4.0


static func shared() -> MapTrainSoundTuning:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(TSV_PATH))
	return _shared


static func from_rows(rows: Array[Dictionary]) -> MapTrainSoundTuning:
	var t: MapTrainSoundTuning = MapTrainSoundTuning.new()
	for d: Dictionary in rows:
		var key: String = str(d.get("Key", "")).strip_edges()
		if key.is_empty():
			continue
		if not DEFAULTS.has(key):
			t.errors.append("MapTrainSoundTuning: unknown key " + key)
			continue
		var raw: String = str(d.get("Value", "")).strip_edges()
		if not raw.is_valid_float():
			t.errors.append("MapTrainSoundTuning: %s needs a number" % key)
			continue
		var lim: Vector2 = CLAMPS[key]
		t.params[key] = clampf(raw.to_float(), lim.x, lim.y)
	t._apply()
	return t


#Seconds before a wrap point the self-crossfade starts: the crossfade plus one step at hz steps a second.
func wrap_lead(hz: float) -> float:
	return wrap_fade_sec + 1.0 / hz


func _apply() -> void:
	fade_in_sec = params["Fade In Sec"]
	fade_out_sec = params["Fade Out Sec"]
	core = params["Core"]
	low_gain = params["Low Gain"]
	zoom_gate = params["Zoom Gate"]
	zoom_ramp = params["Zoom Ramp"]
	hover_frac = params["Hover Frac"]
	hover_spread = params["Hover Spread"]
	near = params["Near"]
	far_hz = params["Far Hz"]
	far_depth = params["Far Depth"]
	cutoff_octaves_per_sec = params["Cutoff Octaves Per Sec"]
	gain_db = params["Gain Db"]
	horn_db = params["Horn Db"]
	horn_min_depart = params["Horn Min Depart"]
	horn_floor = params["Horn Floor"]
	horn_rise_sec = params["Horn Rise Sec"]
	horn_gap_sec = params["Horn Gap Sec"]
	wrap_fade_sec = params["Wrap Fade Sec"]
	step_hz = params["Step Hz"]
