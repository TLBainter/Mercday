class_name MapWeatherSoundTuning extends RefCounted
#Fade, onset, far flash and thunder tunables of MapWeatherSound, read from MapWeatherSoundTuning.tsv (Key, Value).
#Fade Sec: seconds a layer takes from silence to its weight; Precip Fade Sec the same for layers driven by
#precipitation, dust or sea. Switch Fade Sec: the equal power crossfade of a file switch or a loop wrap. Hide Fade Sec:
#the fade to silence on a hidden map and the duck and muffle on a locked one. Onset Steps: steps a silent layer's
#weight must hold above 0 before it starts. Far Reach: radii from a storm's centre where its far flash fades to
#nothing; Unframed Far the share heard from a storm outside the framed ground. Frame Share: how far the water share
#blends from the camera target to the frame mean, refreshed every Frame Every steps. Thunder travels Thunder Px Per Sec
#image px per second, capped at Thunder Delay Max Sec, and swells the thunder layer by up to Thunder Swell of its
#volume, less with distance to nothing at Thunder Reach light radii; the swell fades over Thunder Fade Sec. Step Hz:
#steps a second of the layer timer, each easing the heard volumes over one step.
#A missing key keeps its default, a value outside its range is clamped, and an unknown key or non-number is reported
#in errors.

const TSV_PATH: String = "res://TSVs/MapWeatherSoundTuning.tsv"
const DEFAULTS: Dictionary = {
	"Fade Sec": 6.0,
	"Precip Fade Sec": 2.5,
	"Switch Fade Sec": 3.0,
	"Hide Fade Sec": 2.5,
	"Onset Steps": 2.0,
	"Far Reach": 4.0,
	"Unframed Far": 0.5,
	"Frame Share": 0.5,
	"Thunder Px Per Sec": 600.0,
	"Thunder Delay Max Sec": 4.0,
	"Thunder Swell": 0.6,
	"Thunder Reach": 6.0,
	"Thunder Fade Sec": 2.5,
	"Frame Every": 2.0,
	"Step Hz": 4.0,
}
const CLAMPS: Dictionary = {
	"Fade Sec": Vector2(0.1, 60.0),
	"Precip Fade Sec": Vector2(0.1, 60.0),
	"Switch Fade Sec": Vector2(0.1, 30.0),
	"Hide Fade Sec": Vector2(0.05, 30.0),
	"Onset Steps": Vector2(1.0, 40.0),
	"Far Reach": Vector2(1.0, 20.0),
	"Unframed Far": Vector2(0.0, 1.0),
	"Frame Share": Vector2(0.0, 1.0),
	"Thunder Px Per Sec": Vector2(1.0, 100000.0),
	"Thunder Delay Max Sec": Vector2(0.0, 30.0),
	"Thunder Swell": Vector2(0.0, 4.0),
	"Thunder Reach": Vector2(0.1, 50.0),
	"Thunder Fade Sec": Vector2(0.05, 30.0),
	"Frame Every": Vector2(1.0, 40.0),
	"Step Hz": Vector2(2.0, 4.0),
}

static var _shared: MapWeatherSoundTuning = null

var params: Dictionary = DEFAULTS.duplicate()
var errors: PackedStringArray = PackedStringArray()
var fade_sec: float = 6.0
var precip_fade_sec: float = 2.5
var switch_fade_sec: float = 3.0
var hide_fade_sec: float = 2.5
var onset_steps: int = 2
var far_reach: float = 4.0
var unframed_far: float = 0.5
var frame_share: float = 0.5
var thunder_px_per_sec: float = 600.0
var thunder_delay_max_sec: float = 4.0
var thunder_swell: float = 0.6
var thunder_reach: float = 6.0
var thunder_fade_sec: float = 2.5
var frame_every: int = 2
var step_hz: float = 4.0


static func shared() -> MapWeatherSoundTuning:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(TSV_PATH))
	return _shared


static func from_rows(rows: Array[Dictionary]) -> MapWeatherSoundTuning:
	var t: MapWeatherSoundTuning = MapWeatherSoundTuning.new()
	for d: Dictionary in rows:
		var key: String = str(d.get("Key", "")).strip_edges()
		if key.is_empty():
			continue
		if not DEFAULTS.has(key):
			t.errors.append("MapWeatherSoundTuning: unknown key " + key)
			continue
		var raw: String = str(d.get("Value", "")).strip_edges()
		if not raw.is_valid_float():
			t.errors.append("MapWeatherSoundTuning: %s needs a number" % key)
			continue
		var lim: Vector2 = CLAMPS[key]
		t.params[key] = clampf(raw.to_float(), lim.x, lim.y)
	t._apply()
	return t


#Seconds before a wrap point the self-crossfade starts: the crossfade plus one step at step_hz.
func wrap_lead(step_hz: float) -> float:
	return switch_fade_sec + 1.0 / step_hz


func _apply() -> void:
	fade_sec = params["Fade Sec"]
	precip_fade_sec = params["Precip Fade Sec"]
	switch_fade_sec = params["Switch Fade Sec"]
	hide_fade_sec = params["Hide Fade Sec"]
	onset_steps = roundi(float(params["Onset Steps"]))
	far_reach = params["Far Reach"]
	unframed_far = params["Unframed Far"]
	frame_share = params["Frame Share"]
	thunder_px_per_sec = params["Thunder Px Per Sec"]
	thunder_delay_max_sec = params["Thunder Delay Max Sec"]
	thunder_swell = params["Thunder Swell"]
	thunder_reach = params["Thunder Reach"]
	thunder_fade_sec = params["Thunder Fade Sec"]
	frame_every = roundi(float(params["Frame Every"]))
	step_hz = params["Step Hz"]
