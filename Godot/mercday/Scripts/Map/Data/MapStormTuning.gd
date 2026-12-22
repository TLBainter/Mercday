class_name MapStormTuning extends RefCounted
#Storm entry and steering constants of MapWeatherSim, read from MapStormTuning.tsv (Key, Value).
#Entry hazard per hour with n living storms: p = 1 - exp(-1 / G), G = G Base / F * C * D. F = Season Base - Season
#Swing * season_cos; C = (Storm Cap / (Storm Cap - n))^C Power; D = clamp(E Ref / mean distance of the storms from the
#edge they entered by, D Min, D Max), D Min when n is 0. No entry at Storm Cap storms, or into a quadrant holding
#Quadrant Cap. Edge West, Edge North and Edge South weight the entry edge (north only for a storm steered south, south
#only for one steered north); Entry Tries edge cells are tried per entry. Start Share: the share entering in START, the
#rest in MIDDLE. Steering: east rotated by a map wide wave of Steer Wave rad over Steer Wave Min Days to Steer Wave Max
#Days, plus each storm's steer; steer starts 0 with chance Spawn Straight, else uniform within Spawn Steer, walks Steer
#Walk rad per hour and is held within Steer Clamp. Vx Floor: least eastward share of the speed. Ground Ridge Level or
#more above the storm cell at Ridge Ahead Px ahead, left or right, turns steer Ridge Push rad per hour away from it.
#Spin Rate: rad per hour of a spinning core at full intensity. Aspect Min and Aspect Max bound the storm shape. A zone a
#storm leaves holds Overcast or Light Rain for Wake Min Hours to Wake Max Hours. Pairs within Interact Reach times their
#summed radii pull Pull Px and orbit Orbit Px per hour; within Merge Reach they merge. Split Mass, Mass Split, Ridge
#Split, Split Level and Split Steer set the two split rules; a crowded storm ends at Overflow End times the End weight.
#A new campaign seeds Seed Min to Seed Max storms, Seed Per Quadrant at most per quadrant, Seed Gap core Radius Max
#apart. A missing key keeps its default, a value outside its range is clamped, and an unknown key or non-number is
#reported in errors.

const TSV_PATH: String = "res://TSVs/MapStormTuning.tsv"
const DEFAULTS: Dictionary = {
	"G Base": 8.0,
	"Season Base": 1.075,
	"Season Swing": 0.225,
	"Storm Cap": 24.0,
	"Quadrant Cap": 6.0,
	"C Power": 1.5,
	"E Ref": 2848.0,
	"D Min": 0.7,
	"D Max": 1.5,
	"Edge West": 0.8,
	"Edge North": 0.2,
	"Edge South": 0.2,
	"Entry Tries": 8.0,
	"Start Share": 0.7,
	"Steer Wave": 0.2,
	"Steer Wave Min Days": 3.0,
	"Steer Wave Max Days": 5.0,
	"Steer Walk": 0.05,
	"Steer Clamp": 0.8,
	"Spawn Steer": 0.6,
	"Spawn Straight": 0.5,
	"Vx Floor": 0.4,
	"Ridge Level": 2.0,
	"Ridge Push": 0.1,
	"Ridge Ahead Px": 128.0,
	"Spin Rate": 0.3,
	"Aspect Min": 1.0,
	"Aspect Max": 2.2,
	"Wake Min Hours": 2.0,
	"Wake Max Hours": 4.0,
	"Interact Reach": 1.5,
	"Pull Px": 4.0,
	"Orbit Px": 4.0,
	"Merge Reach": 0.6,
	"Split Mass": 1.2,
	"Mass Split": 0.03,
	"Ridge Split": 0.1,
	"Split Level": 3.0,
	"Split Steer": 0.3,
	"Overflow End": 3.0,
	"Seed Min": 3.0,
	"Seed Max": 5.0,
	"Seed Per Quadrant": 2.0,
	"Seed Gap": 2.0,
}
const CLAMPS: Dictionary = {
	"G Base": Vector2(0.5, 1000.0),
	"Season Base": Vector2(0.1, 10.0),
	"Season Swing": Vector2(0.0, 5.0),
	"Storm Cap": Vector2(1.0, 24.0),
	"Quadrant Cap": Vector2(1.0, 24.0),
	"C Power": Vector2(0.0, 5.0),
	"E Ref": Vector2(1.0, 100000.0),
	"D Min": Vector2(0.01, 10.0),
	"D Max": Vector2(0.01, 10.0),
	"Edge West": Vector2(0.0, 10.0),
	"Edge North": Vector2(0.0, 10.0),
	"Edge South": Vector2(0.0, 10.0),
	"Entry Tries": Vector2(1.0, 64.0),
	"Start Share": Vector2(0.0, 1.0),
	"Steer Wave": Vector2(0.0, 1.5),
	"Steer Wave Min Days": Vector2(0.5, 100.0),
	"Steer Wave Max Days": Vector2(0.5, 100.0),
	"Steer Walk": Vector2(0.0, 1.0),
	"Steer Clamp": Vector2(0.0, 1.5),
	"Spawn Steer": Vector2(0.0, 1.5),
	"Spawn Straight": Vector2(0.0, 1.0),
	"Vx Floor": Vector2(0.01, 1.0),
	"Ridge Level": Vector2(0.0, 63.0),
	"Ridge Push": Vector2(0.0, 1.0),
	"Ridge Ahead Px": Vector2(1.0, 2048.0),
	"Spin Rate": Vector2(0.0, 5.0),
	"Aspect Min": Vector2(1.0, 5.0),
	"Aspect Max": Vector2(1.0, 5.0),
	"Wake Min Hours": Vector2(0.0, 48.0),
	"Wake Max Hours": Vector2(0.0, 48.0),
	"Interact Reach": Vector2(0.0, 5.0),
	"Pull Px": Vector2(0.0, 200.0),
	"Orbit Px": Vector2(0.0, 200.0),
	"Merge Reach": Vector2(0.0, 2.0),
	"Split Mass": Vector2(0.0, 10.0),
	"Mass Split": Vector2(0.0, 1.0),
	"Ridge Split": Vector2(0.0, 1.0),
	"Split Level": Vector2(0.0, 63.0),
	"Split Steer": Vector2(0.0, 1.5),
	"Overflow End": Vector2(1.0, 100.0),
	"Seed Min": Vector2(0.0, 24.0),
	"Seed Max": Vector2(0.0, 24.0),
	"Seed Per Quadrant": Vector2(1.0, 24.0),
	"Seed Gap": Vector2(0.0, 10.0),
}

static var _shared: MapStormTuning = null

var params: Dictionary = DEFAULTS.duplicate()
var errors: PackedStringArray = PackedStringArray()


static func shared() -> MapStormTuning:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(TSV_PATH))
	return _shared


static func from_rows(rows: Array[Dictionary]) -> MapStormTuning:
	var t: MapStormTuning = MapStormTuning.new()
	for d: Dictionary in rows:
		var key: String = str(d.get("Key", "")).strip_edges()
		if key.is_empty():
			continue
		if not DEFAULTS.has(key):
			t.errors.append("MapStormTuning: unknown key " + key)
			continue
		var raw: String = str(d.get("Value", "")).strip_edges()
		if not raw.is_valid_float():
			t.errors.append("MapStormTuning: %s needs a number" % key)
			continue
		var lim: Vector2 = CLAMPS[key]
		t.params[key] = clampf(raw.to_float(), lim.x, lim.y)
	return t


func num(key: String) -> float:
	return float(params[key])
