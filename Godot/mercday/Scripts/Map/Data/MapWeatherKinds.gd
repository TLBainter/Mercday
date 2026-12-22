class_name MapWeatherKinds extends RefCounted
#Weather kind profiles from TSVs/MapWeatherKinds.tsv, keyed by the snake case Kind name (Heavy Rain -> heavy_rain).
#Rain, Snow, Fog Density, Cloud Cover, Desaturate, Wind Push, Dust, Sea State, Shimmer (the heat ripple) and Pollen (the
#floating pollen motes) are 0..1; Flash Rate is mean flashes per real minute; tints are #rrggbb. A blank or bad cell
#reads as the clear value; a blank Dust Tint reads as the Fog Tint.

const PATH: String = "res://TSVs/MapWeatherKinds.tsv"
const COLUMNS: PackedStringArray = ["Kind", "Rain", "Snow", "Fog Density", "Fog Tint", "Cloud Cover", "Cloud Tint",
	"Grade Tint", "Desaturate", "Flash Rate", "Wind Push", "Rain Tint", "Dust", "Sea State",
	"Dust Tint", "Shimmer", "Pollen"]
const WHITE: Color = Color(1.0, 1.0, 1.0)
const FOG_TINT: Color = Color(0.8, 0.82, 0.86)
const RAIN_TINT: Color = Color(0.7, 0.76, 0.85)

static var _shared: MapWeatherKinds = null

#id -> {"name", "rain", "snow", "fog" Vector4, "cloud", "cloud_tint" Vector3, "grade" Vector4, "flash_rate",
#"wind_push", "rain_tint" Vector3, "dust", "sea", "dust_tint" Vector3, "shimmer", "pollen"}, in sheet order.
var _by_id: Dictionary = {}


static func shared() -> MapWeatherKinds:
	if _shared == null:
		_shared = load_default()
	return _shared


static func load_default() -> MapWeatherKinds:
	return from_rows(TsvReader.load_header_rows(PATH))


static func id_of(kind_name: String) -> StringName:
	return StringName(kind_name.strip_edges().to_lower().replace(" ", "_"))


static func from_rows(rows: Array[Dictionary]) -> MapWeatherKinds:
	var t: MapWeatherKinds = MapWeatherKinds.new()
	for d: Dictionary in rows:
		var kind_name: String = str(d.get("Kind", "")).strip_edges()
		if kind_name.is_empty():
			continue
		var fog: Color = _color(d, "Fog Tint", FOG_TINT)
		var grade: Color = _color(d, "Grade Tint", WHITE)
		t._by_id[id_of(kind_name)] = {
			"name": kind_name,
			"rain": _unit(d, "Rain"),
			"snow": _unit(d, "Snow"),
			"fog": Vector4(fog.r, fog.g, fog.b, _unit(d, "Fog Density")),
			"cloud": _unit(d, "Cloud Cover"),
			"cloud_tint": _vec3(_color(d, "Cloud Tint", WHITE)),
			"grade": Vector4(grade.r, grade.g, grade.b, _unit(d, "Desaturate")),
			"flash_rate": maxf(0.0, _num(d, "Flash Rate")),
			"wind_push": _unit(d, "Wind Push"),
			"rain_tint": _vec3(_color(d, "Rain Tint", RAIN_TINT)),
			"dust": _unit(d, "Dust"),
			"sea": _unit(d, "Sea State"),
			"dust_tint": _vec3(_color(d, "Dust Tint", fog)),
			"shimmer": _unit(d, "Shimmer"),
			"pollen": _unit(d, "Pollen"),
		}
	return t


func has(id: StringName) -> bool:
	return _by_id.has(id)


func ids() -> Array:
	return _by_id.keys()


#Empty for an unknown id.
func profile(id: StringName) -> Dictionary:
	return _by_id.get(id, {})


#The kind's look eased from clear by strength s in 0..1; the flash rate scales with s squared so a storm edge stays quiet.
func scaled(id: StringName, s: float) -> Dictionary:
	var to: Dictionary = profile(id)
	if to.is_empty():
		return profile(&"clear")
	var out: Dictionary = lerp_look(profile(&"clear"), to, s)
	out["flash_rate"] = float(to["flash_rate"]) * s * s
	return out


#The flash rate of scaled(id, s).
func flash_rate(id: StringName, s: float) -> float:
	var to: Dictionary = profile(id)
	if to.is_empty():
		return float(profile(&"clear").get("flash_rate", 0.0))
	return float(to["flash_rate"]) * s * s


#The kind's look at storm strength s with shaped channels: cloud and its tint eased by s_c^CLOUD_POW, fog by
#s^FOG_POW, grade by s^GRADE_POW (MapStormKindMix), the rest by s; the flash rate is the full rate times flash.
func shaped(id: StringName, s: float, s_c: float, flash: float) -> Dictionary:
	var to: Dictionary = profile(id)
	if to.is_empty():
		return profile(&"clear")
	var clear: Dictionary = profile(&"clear")
	var out: Dictionary = lerp_look(clear, to, s)
	var kc: float = pow(clampf(s_c, 0.0, 1.0), MapStormKindMix.CLOUD_POW)
	out["cloud"] = lerpf(float(clear.get("cloud", 0.0)), float(to["cloud"]), kc)
	out["cloud_tint"] = (clear.get("cloud_tint", to["cloud_tint"]) as Vector3).lerp(to["cloud_tint"], kc)
	var kf: float = pow(clampf(s, 0.0, 1.0), MapStormKindMix.FOG_POW)
	out["fog"] = (clear.get("fog", to["fog"]) as Vector4).lerp(to["fog"], kf)
	var kg: float = pow(clampf(s, 0.0, 1.0), MapStormKindMix.GRADE_POW)
	out["grade"] = (clear.get("grade", to["grade"]) as Vector4).lerp(to["grade"], kg)
	out["flash_rate"] = float(to["flash_rate"]) * flash
	return out


#Dust Tint of the kinds that carry dust, weighted by their Dust; the clear fog tint when none does. A look carries its
#own dust_tint, which this stands in for where a look has none.
func dust_tint() -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var w: float = 0.0
	for id: StringName in _by_id:
		var p: Dictionary = _by_id[id]
		var d: float = float(p["dust"])
		if d > 0.0:
			sum += (p["dust_tint"] as Vector3) * d
			w += d
	return sum / w if w > 0.0 else _vec3(FOG_TINT)


#Blend of two looks at t; colours ride the same t as their amounts, except dust_tint, which blends by the dust each
#side brings so a dustless side never greys the dust.
static func lerp_look(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if a.is_empty():
		return b.duplicate()
	if b.is_empty():
		return a.duplicate()
	var k: float = clampf(t, 0.0, 1.0)
	var out: Dictionary = {"name": b.get("name", "")}
	for key: String in b:
		if key == "name":
			continue
		var va: Variant = a.get(key, b[key])
		out[key] = lerpf(float(va), float(b[key]), k) if b[key] is float else va.lerp(b[key], k)
	if b.has("dust_tint"):
		out["dust_tint"] = blend_dust_tint(a, b, k)
	return out


#dust_tint of looks a and b mixed at k, weighted by Dust (1 - k) on a and Dust k on b.
static func blend_dust_tint(a: Dictionary, b: Dictionary, k: float) -> Vector3:
	var tb: Vector3 = b["dust_tint"]
	var ta: Vector3 = a.get("dust_tint", tb)
	var wa: float = float(a.get("dust", 0.0)) * (1.0 - k)
	var wb: float = float(b.get("dust", 0.0)) * k
	if wa + wb <= 0.0:
		return tb if float(b.get("dust", 0.0)) > 0.0 else ta
	return (ta * wa + tb * wb) / (wa + wb)


static func _num(d: Dictionary, col: String) -> float:
	var raw: String = str(d.get(col, "")).strip_edges()
	return raw.to_float() if raw.is_valid_float() else 0.0


static func _unit(d: Dictionary, col: String) -> float:
	return clampf(_num(d, col), 0.0, 1.0)


static func _color(d: Dictionary, col: String, fallback: Color) -> Color:
	var raw: String = str(d.get(col, "")).strip_edges()
	return Color.html(raw) if raw.begins_with("#") and Color.html_is_valid(raw) else fallback


static func _vec3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
