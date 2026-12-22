class_name MapWeatherSystems extends RefCounted
#Moving weather system kinds from TSVs/MapWeatherSystems.tsv. Where (Any, Sea, Land) and the Min/Max Temp, Moisture
#and Wind windows gate where a kind can form; Lift raises it by the orographic factor, Sea Gain over water, Land Loss
#drains it over dry land, Peak Hour and Hour Swing shape the day. Growth and Decay are intensity per hour, Life,
#Radius (img px) and Speed (times the wind) bound each system; Merge Group names the kinds that coalesce; what a
#system shows at a place comes from MapStormKindMix. Wind Gain scales the surface wind the core of the kind drives,
#0.5 when blank.
#Spin scales the pattern rotation of a core of the kind, 1 when blank; Charge is the convective energy its core tends
#to, 0 when blank.

const PATH: String = "res://TSVs/MapWeatherSystems.tsv"
const COLUMNS: PackedStringArray = ["Kind", "Where", "Spawn Weight", "Min Temp", "Max Temp", "Min Moisture",
	"Max Moisture", "Min Wind", "Max Wind", "Lift", "Sea Gain", "Land Loss", "Peak Hour", "Hour Swing", "Growth", "Decay",
	"Life Min", "Life Max", "Radius Min", "Radius Max", "Speed", "Merge Group",
	"Wind Gain", "Spin", "Charge"]
const WHERE: PackedStringArray = ["any", "sea", "land"]
const HOT_C: float = 22.0
const SUIT_SCALE: float = 0.75
const WIND_GAIN_DEFAULT: float = 0.5
const SPIN_DEFAULT: float = 1.0

#id -> {name, where, spawn_weight, temp Vector2, moisture Vector2, wind Vector2, lift, sea_gain, land_loss, peak_hour,
#hour_swing, growth, decay, life Vector2i, radius Vector2, speed, group StringName, wind_gain, spin, charge}.
var _by_id: Dictionary = {}
var errors: PackedStringArray = PackedStringArray()


static func load_default() -> MapWeatherSystems:
	return from_rows(TsvReader.load_header_rows(PATH))


static func from_rows(rows: Array[Dictionary]) -> MapWeatherSystems:
	var out: MapWeatherSystems = MapWeatherSystems.new()
	for d: Dictionary in rows:
		var kind_name: String = String(d.get("Kind", "")).strip_edges()
		var line: int = int(d.get("_row", 0))
		var where: String = String(d.get("Where", "")).strip_edges().to_lower()
		if where.is_empty():
			where = "any"
		if not WHERE.has(where):
			out.errors.append("line %d: Where must be Any, Sea or Land" % line)
			continue
		out._by_id[MapWeatherKinds.id_of(kind_name)] = {
			"name": kind_name, "where": where, "spawn_weight": maxf(0.0, _num(d, "Spawn Weight")),
			"temp": Vector2(_num(d, "Min Temp"), _num(d, "Max Temp")),
			"moisture": Vector2(_num(d, "Min Moisture"), _num(d, "Max Moisture")),
			"wind": Vector2(_num(d, "Min Wind"), _num(d, "Max Wind")),
			"lift": _num(d, "Lift"), "sea_gain": _num(d, "Sea Gain"), "land_loss": maxf(0.0, _num(d, "Land Loss")),
			"peak_hour": _num(d, "Peak Hour"), "hour_swing": _num(d, "Hour Swing"),
			"growth": maxf(0.0, _num(d, "Growth")), "decay": maxf(0.0, _num(d, "Decay")),
			"life": Vector2i(int(_num(d, "Life Min")), maxi(int(_num(d, "Life Min")), int(_num(d, "Life Max")))),
			"radius": Vector2(_num(d, "Radius Min"), maxf(_num(d, "Radius Min"), _num(d, "Radius Max"))),
			"speed": maxf(0.0, _num(d, "Speed")), "group": StringName(String(d.get("Merge Group", "")).strip_edges()),
			"wind_gain": _num_or(d, "Wind Gain", WIND_GAIN_DEFAULT),
			"spin": maxf(0.0, _num_or(d, "Spin", SPIN_DEFAULT)), "charge": clampf(_num(d, "Charge"), 0.0, 1.0),
		}
	return out


static func _num(d: Dictionary, col: String) -> float:
	var s: String = String(d.get(col, "")).strip_edges()
	return s.to_float() if s.is_valid_float() else 0.0


static func _num_or(d: Dictionary, col: String, fallback: float) -> float:
	var s: String = String(d.get(col, "")).strip_edges()
	return s.to_float() if s.is_valid_float() else fallback


func has(id: StringName) -> bool:
	return _by_id.has(id)


func ids() -> Array:
	return _by_id.keys()


#Empty for an unknown id.
func record(id: StringName) -> Dictionary:
	return _by_id.get(id, {})


#WIND_GAIN_DEFAULT for an unknown id.
func wind_gain(id: StringName) -> float:
	return float(record(id).get("wind_gain", WIND_GAIN_DEFAULT))


func group_of(id: StringName) -> StringName:
	return StringName(record(id).get("group", &""))


#0..1 chance weight of the kind forming or holding at a place; 0 outside its windows or place.
func suitability(id: StringName, temp: float, moist: float, wind: float, water: float, oro: float, hour: float) -> float:
	var r: Dictionary = record(id)
	if r.is_empty() or not _inside(temp, r["temp"]) or not _inside(moist, r["moisture"]) or not _inside(wind, r["wind"]):
		return 0.0
	var place: float = 1.0
	if r["where"] == "sea":
		place = water if water >= 0.5 else 0.0
	elif r["where"] == "land":
		place = 1.0 - water if water < 0.5 else 0.0
	var day: float = maxf(0.0, 1.0 + float(r["hour_swing"]) * cos(TAU * (hour - float(r["peak_hour"])) / 24.0))
	var s: float = place * pow(maxf(oro, 0.01), float(r["lift"])) * day * (1.0 + float(r["sea_gain"]) * water)
	return clampf(s * SUIT_SCALE, 0.0, 1.0)


static func _inside(v: float, window: Vector2) -> bool:
	return v >= window.x and v <= window.y
