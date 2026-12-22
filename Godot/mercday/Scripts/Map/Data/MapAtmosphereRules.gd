class_name MapAtmosphereRules extends RefCounted
#Atmosphere rules from TSVs/MapAtmospheres.tsv, one row per local phenomenon MapAtmoSim grows as patches. Kind names a
#MapWeatherKinds row. Draw is Field (the kind look), Mist (also a MapGroundMist source) or Emitter (also blown dust at
#the patch). Where is a comma list, any entry matching: a region category, any, land, sea, shore (sea within 3 cells
#of land), coast (land within 2 cells of sea), lake, river, water, valley (land under its neighbours), high, town,
#rainforest, desert_margin (land within 3 cells of desert, sands, wasteland or canyon), volcano or nation:Name.
#Season is Any or a season list; Hours is the birth window "a-b" in game hours, wrapping past midnight, blank for all
#day. Needs is a comma list, all of which must hold at the birth cell: calm, clear, cold, hot, dry, wet, coastal, after_rain,
#air_below_water, water_below_air, windward, above:C, below:C, moist:M and wind:a-b. Chance is the birth chance per hour
#per zone the rule covers. Motion is Still, Downwind, Onshore, Downslope or Slope at Speed px per game hour, stopping
#after Reach cells. Radius Min and Radius Max (px), Peak (0..1), Grow H, Hold Min, Hold Max and Fade H (hours) shape a
#patch. Clears is a comma list of wind, sun, rain, storm and hour:N; one met while a patch grows or holds starts its
#fade. The Mist columns set how a Mist draw patch looks in MapGroundMist: Mist Tint and Mist Glow (hex; a blank glow
#takes the tint), Mist Shine (glow strength 0..2), Mist Density (thickness scale 0..3), Mist Height (layer px), Mist
#Flow (drift speed scale), Mist Edge (soft rim share 0..1), Mist Scale (billow size scale), Mist Streak (0..1 stretch
#and drift along the wind), Mist Rise (0..1 rising curls), Mist Sparkle (0..1 glints), Mist Crisp (0..1 flat sharp
#top), Mist Hug (-1 sits on high ground, 0 even, 1 pools in low ground), Mist Opacity (0..1 most of the ground the
#layer hides) and Mist Fill (0..1 share of a solid bank closing the billow gaps). Blank Mist cells take the defaults in
#LOOK_BLANK. Bad cells are reported in errors and the row dropped.

const PATH: String = "res://TSVs/MapAtmospheres.tsv"
const COLUMNS: PackedStringArray = ["Name", "Kind", "Draw", "Where", "Season", "Hours", "Needs", "Chance", "Motion",
	"Speed", "Reach", "Radius Min", "Radius Max", "Peak", "Grow H", "Hold Min", "Hold Max", "Fade H", "Clears",
	"Mist Tint", "Mist Glow", "Mist Shine", "Mist Density", "Mist Height", "Mist Flow", "Mist Edge", "Mist Scale",
	"Mist Streak", "Mist Rise", "Mist Sparkle", "Mist Crisp", "Mist Hug", "Mist Opacity", "Mist Fill"]
#Numeric Mist columns: [look key, column, blank, min, max].
const LOOK_NUMS: Array = [["shine", "Mist Shine", 0.0, 0.0, 2.0], ["density", "Mist Density", 1.0, 0.0, 3.0],
	["height", "Mist Height", 18.0, 1.0, 96.0], ["flow", "Mist Flow", 0.4, 0.0, 4.0], ["edge", "Mist Edge", 0.7, 0.0, 1.0],
	["scale", "Mist Scale", 1.0, 0.2, 4.0], ["streak", "Mist Streak", 0.0, 0.0, 1.0], ["rise", "Mist Rise", 0.0, 0.0, 1.0],
	["sparkle", "Mist Sparkle", 0.0, 0.0, 1.0], ["crisp", "Mist Crisp", 0.0, 0.0, 1.0], ["hug", "Mist Hug", 0.0, -1.0, 1.0],
	["opacity", "Mist Opacity", 0.88, 0.0, 1.0], ["fill", "Mist Fill", 0.0, 0.0, 1.0]]
const LOOK_TINT: Color = Color(0.88, 0.9, 0.93)
const DRAWS: PackedStringArray = ["field", "mist", "emitter"]
const MOTIONS: PackedStringArray = ["still", "downwind", "onshore", "downslope", "slope"]
const NEEDS: PackedStringArray = ["calm", "clear", "cold", "hot", "dry", "wet", "coastal", "after_rain", "air_below_water",
	"water_below_air", "windward"]
const NEED_ARGS: PackedStringArray = ["above", "below", "moist", "wind"]
const CLEARS: PackedStringArray = ["wind", "sun", "rain", "storm"]
const PLACES: PackedStringArray = ["any", "land", "sea", "shore", "coast", "lake", "river", "water", "valley", "high",
	"town", "rainforest", "desert_margin", "volcano"]
const SEASONS: PackedStringArray = ["spring", "summer", "autumn", "winter"]

static var _shared: MapAtmosphereRules = null

#Each: {name, kind StringName, draw, where PackedStringArray, nations PackedInt32Array, seasons PackedStringArray
#(empty for any), hours Vector2i (start, end; end 24 for all day), needs Array of [token, a, b], chance, motion,
#speed, reach, radius Vector2, peak, grow_h, hold Vector2i, fade_h, clears PackedStringArray, clear_hour (-1 none),
#look (see _look), line}.
var rules: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()


static func shared() -> MapAtmosphereRules:
	if _shared == null:
		_shared = from_rows(TsvReader.load_header_rows(PATH), MapWeatherKinds.shared())
	return _shared


static func from_rows(rows: Array[Dictionary], kinds: MapWeatherKinds) -> MapAtmosphereRules:
	var out: MapAtmosphereRules = MapAtmosphereRules.new()
	var line: int = 1
	for d: Dictionary in rows:
		line += 1
		var rule_name: String = str(d.get("Name", "")).strip_edges()
		if rule_name.is_empty():
			continue
		var bad: PackedStringArray = PackedStringArray()
		var r: Dictionary = {"name": rule_name, "line": line}
		r["kind"] = MapWeatherKinds.id_of(str(d.get("Kind", "")))
		if not kinds.has(r["kind"]):
			bad.append("unknown Kind %s" % d.get("Kind", ""))
		r["draw"] = _word(d, "Draw", "field")
		if not DRAWS.has(r["draw"]):
			bad.append("Draw must be Field, Mist or Emitter")
		_read_where(r, _list(d, "Where"), bad)
		r["seasons"] = _seasons(_list(d, "Season"), bad)
		r["hours"] = _hours(str(d.get("Hours", "")).strip_edges(), bad)
		r["needs"] = _needs(_list(d, "Needs"), bad)
		r["chance"] = clampf(_num(d, "Chance", 0.0, bad), 0.0, 1.0)
		r["motion"] = _word(d, "Motion", "still")
		if not MOTIONS.has(r["motion"]):
			bad.append("Motion must be Still, Downwind, Onshore, Downslope or Slope")
		r["speed"] = maxf(_num(d, "Speed", 0.0, bad), 0.0)
		r["reach"] = maxf(_num(d, "Reach", 0.0, bad), 0.0)
		var r0: float = maxf(_num(d, "Radius Min", 200.0, bad), 16.0)
		r["radius"] = Vector2(r0, maxf(_num(d, "Radius Max", r0, bad), r0))
		r["peak"] = clampf(_num(d, "Peak", 0.5, bad), 0.0, 1.0)
		r["grow_h"] = maxf(_num(d, "Grow H", 1.0, bad), 1.0)
		var h0: int = maxi(int(_num(d, "Hold Min", 1.0, bad)), 0)
		r["hold"] = Vector2i(h0, maxi(int(_num(d, "Hold Max", h0, bad)), h0))
		r["fade_h"] = maxf(_num(d, "Fade H", 1.0, bad), 1.0)
		_read_clears(r, _list(d, "Clears"), bad)
		r["look"] = _look(d, bad)
		if not bad.is_empty():
			out.errors.append("line %d (%s): %s" % [line, rule_name, ", ".join(bad)])
			continue
		out.rules.append(r)
	return out


func count() -> int:
	return rules.size()


#Index of the rule named rule_name, -1 for none.
func find(rule_name: String) -> int:
	for i: int in rules.size():
		if String(rules[i]["name"]) == rule_name:
			return i
	return -1


#True when rule r may be born in season (lower case) at hour.
static func in_window(r: Dictionary, season: String, hour: float) -> bool:
	var seasons: PackedStringArray = r["seasons"]
	if not seasons.is_empty() and not seasons.has(season):
		return false
	return in_hours(r["hours"], hour)


#True when hour lies in [span.x, span.y), wrapping past midnight when span.y is under span.x.
static func in_hours(span: Vector2i, hour: float) -> bool:
	var h: float = fposmod(hour, 24.0)
	if span.x == span.y:
		return false
	if span.x < span.y:
		return h >= span.x and h < span.y
	return h >= span.x or h < span.y


static func _read_where(r: Dictionary, parts: PackedStringArray, bad: PackedStringArray) -> void:
	var where: PackedStringArray = PackedStringArray()
	var nations: PackedInt32Array = PackedInt32Array()
	for p: String in parts:
		if p.begins_with("nation:"):
			var id: int = MapAmbienceTable.nation_id(p.substr(7).strip_edges())
			if id <= 0:
				bad.append("unknown nation %s" % p.substr(7))
			else:
				nations.append(id)
			continue
		where.append(p)
	if where.is_empty() and nations.is_empty():
		bad.append("Where is blank")
	r["where"] = where
	r["nations"] = nations


static func _seasons(parts: PackedStringArray, bad: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p: String in parts:
		if p == "any":
			return PackedStringArray()
		if not SEASONS.has(p):
			bad.append("unknown Season %s" % p)
		out.append(p)
	return out


static func _hours(raw: String, bad: PackedStringArray) -> Vector2i:
	if raw.is_empty() or raw.to_lower() == "any":
		return Vector2i(0, 24)
	var ab: PackedStringArray = raw.split("-")
	if ab.size() != 2 or not ab[0].strip_edges().is_valid_int() or not ab[1].strip_edges().is_valid_int():
		bad.append("Hours must be a-b")
		return Vector2i(0, 24)
	return Vector2i(clampi(ab[0].to_int(), 0, 24), clampi(ab[1].to_int(), 0, 24))


static func _needs(parts: PackedStringArray, bad: PackedStringArray) -> Array:
	var out: Array = []
	for p: String in parts:
		var at: int = p.find(":")
		if at < 0:
			if not NEEDS.has(p):
				bad.append("unknown Needs %s" % p)
			out.append([p, 0.0, 0.0])
			continue
		var token: String = p.substr(0, at)
		var arg: String = p.substr(at + 1)
		if not NEED_ARGS.has(token):
			bad.append("unknown Needs %s" % p)
			continue
		if token == "wind":
			var ab: PackedStringArray = arg.split("-")
			if ab.size() != 2 or not ab[0].is_valid_float() or not ab[1].is_valid_float():
				bad.append("Needs wind:a-b")
				continue
			out.append([token, ab[0].to_float(), ab[1].to_float()])
		elif arg.is_valid_float():
			out.append([token, arg.to_float(), 0.0])
		else:
			bad.append("Needs %s takes a number" % p)
	return out


static func _read_clears(r: Dictionary, parts: PackedStringArray, bad: PackedStringArray) -> void:
	var clears: PackedStringArray = PackedStringArray()
	r["clear_hour"] = -1
	for p: String in parts:
		if p.begins_with("hour:"):
			var n: String = p.substr(5)
			if n.is_valid_int():
				r["clear_hour"] = clampi(n.to_int(), 0, 23)
			else:
				bad.append("Clears hour:N")
			continue
		if not CLEARS.has(p):
			bad.append("unknown Clears %s" % p)
		clears.append(p)
	r["clears"] = clears


#Mist look of a row: {tint Vector3, glow Vector3} plus each LOOK_NUMS key, clamped to its range.
static func _look(d: Dictionary, bad: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for col: String in ["Mist Tint", "Mist Glow"]:
		var raw: String = str(d.get(col, "")).strip_edges()
		if not raw.is_empty() and not (raw.begins_with("#") and Color.html_is_valid(raw)):
			bad.append("%s must be a hex colour" % col)
	var tint: Color = MapWeatherKinds._color(d, "Mist Tint", LOOK_TINT)
	out["tint"] = MapWeatherKinds._vec3(tint)
	out["glow"] = MapWeatherKinds._vec3(MapWeatherKinds._color(d, "Mist Glow", tint))
	for n: Array in LOOK_NUMS:
		out[n[0]] = clampf(_num(d, n[1], n[2], bad), n[3], n[4])
	return out


static func blank_look() -> Dictionary:
	return _look({}, PackedStringArray())


static func _list(d: Dictionary, col: String) -> PackedStringArray:
	return PackedStringArray(TsvReader.split_field(str(d.get(col, "")).strip_edges().to_lower()))


static func _word(d: Dictionary, col: String, blank: String) -> String:
	var raw: String = str(d.get(col, "")).strip_edges().to_lower()
	return blank if raw.is_empty() else raw


static func _num(d: Dictionary, col: String, blank: float, bad: PackedStringArray) -> float:
	var raw: String = str(d.get(col, "")).strip_edges()
	if raw.is_empty():
		return blank
	if not raw.is_valid_float():
		bad.append("%s is not a number" % col)
		return blank
	return raw.to_float()
