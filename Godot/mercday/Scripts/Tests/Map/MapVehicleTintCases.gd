class_name MapVehicleTintCases extends RefCounted
#Cases for MapColorTests: nation coach liveries take a muted tint in the prop palette band.

const S_RANGE := Vector2(0.42, 0.59)
const V_RANGE := Vector2(0.43, 0.60)
const EPS := 0.003
const MAX_HUE_DEG := 10.0
const COACH_COUNT := 20
const MERC_TRAIN_HUE_GAP := 25.0
const MERC_TRAIN_VALUE_GAP := 0.1
const PINS: Array = [
	["#4fd35a", "#347f3a"], ["#2fe0cf", "#37867f"], ["#f2b51d", "#91793c"], ["#9b4dff", "#663f99"],
	["#ff2fd6", "#993f87"], ["#ff3b30", "#99443f"], ["#ff8a1f", "#996a3f"], ["#6e7480", "#404f6e"],
]

static func run_all(res: Dictionary) -> void:
	_tint_band_and_hue(res, _nation_ids())
	_pinned_tints(res)
	_livery_colors(res)
	_baked_nation_coaches(res)

static func _nation_ids() -> Array:
	var out: Array = []
	for id: int in range(1, MapNations.COUNT + 1):
		if MapNations.COLOR_BY_SHORT.has(MapNations.short_name_of(id)):
			out.append(id)
	return out

static func _in_band(c: Color) -> bool:
	return c.s >= S_RANGE.x - EPS and c.s <= S_RANGE.y + EPS and c.v >= V_RANGE.x - EPS and c.v <= V_RANGE.y + EPS

static func _hue_gap(a: Color, b: Color) -> float:
	var d: float = absf(a.h - b.h) * 360.0
	return minf(d, 360.0 - d)

static func _tint_band_and_hue(res: Dictionary, ids: Array) -> void:
	var off_band: PackedStringArray = []
	var off_hue: PackedStringArray = []
	for id: int in ids:
		var label: Color = MapNations.label_color(id)
		var tint: Color = MapNations.prop_tint(label)
		if not _in_band(tint):
			off_band.append(MapNations.short_name_of(id))
		if _hue_gap(tint, label) > MAX_HUE_DEG:
			off_hue.append(MapNations.short_name_of(id))
	TestFixtures.check(res, "tint S and V inside the band", not ids.is_empty() and off_band.is_empty(),
		"%d nations, outside: %s" % [ids.size(), ", ".join(off_band)])
	TestFixtures.check(res, "tint hue within 10 degrees", not ids.is_empty() and off_hue.is_empty(),
		"%d nations, off: %s" % [ids.size(), ", ".join(off_hue)])

static func _pinned_tints(res: Dictionary) -> void:
	var worst: float = 0.0
	for pin: Array in PINS:
		var got: Color = MapNations.prop_tint(Color(String(pin[0])))
		var want: Color = Color(String(pin[1]))
		worst = maxf(worst, maxf(absf(got.r - want.r), maxf(absf(got.g - want.g), absf(got.b - want.b))))
	TestFixtures.check(res, "eight pinned tints", worst <= 1.0 / 255.0, "worst channel gap %.4f" % worst)

static func _livery_colors(res: Dictionary) -> void:
	var iron: Color = MapVehicleConst.IRON
	var rows: Array = [
		["#ff3b30", [MapNations.prop_tint(Color("#ff3b30")), iron]],
		["wood", [MapVehicleConst.WOOD, iron]],
		["merc", [iron, MapVehicleConst.GOLD]],
		["copper", [MapVehicleConst.COPPER, iron]],
		["slate", [MapVehicleConst.SLATE, MapVehicleConst.GOLD]],
		["", [iron, MapVehicleConst.GOLD]],
		["merc_train", [MapVehicleConst.MERC_TRAIN_BODY, MapVehicleConst.MERC_TRAIN_TRIM]],
	]
	var bad: PackedStringArray = []
	for row: Array in rows:
		if MapVehicleConst.livery_colors(String(row[0])) != row[1]:
			bad.append("'%s'" % String(row[0]))
	TestFixtures.check(res, "livery_colors body and trim", bad.is_empty(), "mismatch: %s" % ", ".join(bad))
	var copper: Color = Color("#b8683a")
	var slate: Color = Color("#5c6672")
	TestFixtures.check(res, "copper and slate keep their colours",
		MapVehicleConst.COPPER == copper and MapVehicleConst.SLATE == slate, "copper %s slate %s" % [
		MapVehicleConst.COPPER.to_html(false), MapVehicleConst.SLATE.to_html(false)])
	var picks: Dictionary = {}
	for kind: StringName in [&"train", &"coach", &"foot", &"airship"]:
		picks[kind] = MapVehicleConst.merc_livery(kind)
	TestFixtures.check(res, "merc_livery gives merc_train for a train and merc for coach, foot and airship",
		picks == {&"train": "merc_train", &"coach": "merc", &"foot": "merc", &"airship": "merc"}, str(picks))
	var body: Color = MapVehicleConst.MERC_TRAIN_BODY
	var gaps: Vector2 = Vector2(_hue_gap(body, MapVehicleConst.COPPER), _hue_gap(body, MapVehicleConst.SLATE))
	var dv: float = absf(body.v - iron.v)
	print("NOTE merc train body #%s trim #%s hue gap copper %.1f deg slate %.1f deg value gap to iron %.3f" % [
		body.to_html(false), MapVehicleConst.MERC_TRAIN_TRIM.to_html(false), gaps.x, gaps.y, dv])
	TestFixtures.check(res, "merc train body sits 25 deg from copper and slate and apart from iron",
		gaps.x >= MERC_TRAIN_HUE_GAP and gaps.y >= MERC_TRAIN_HUE_GAP and dv >= MERC_TRAIN_VALUE_GAP,
		"hue gaps %.1f %.1f value gap %.3f" % [gaps.x, gaps.y, dv])

static func _baked_nation_coaches(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, "vehicle_routes"):
		return
	var path: String = MapData.BAKED_DIR + "vehicle_routes.json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var rows: Array = (parsed as Dictionary).get("vehicles", []) if parsed is Dictionary else []
	var coaches: int = 0
	var bad: int = 0
	for row: Variant in rows:
		var liv: String = String((row as Dictionary).get("livery", "")) if row is Dictionary else ""
		if not liv.begins_with("#"):
			continue
		coaches += 1
		var body: Color = MapVehicleConst.livery_colors(liv)[0]
		if not _in_band(body) or _hue_gap(body, Color(liv)) > MAX_HUE_DEG:
			bad += 1
	TestFixtures.check(res, "baked nation coaches", coaches == COACH_COUNT and bad == 0,
		"coaches %d want %d, outside: %d" % [coaches, COACH_COUNT, bad])
