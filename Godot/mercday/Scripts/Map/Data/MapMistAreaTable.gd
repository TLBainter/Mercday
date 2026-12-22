class_name MapMistAreaTable extends RefCounted
#Mist ellipses from TSVs/MapMistAreas.tsv for MapGroundMist. At names a baked label (key or text); Offset X/Z move the
#centre from it and Radius X/Z size the ellipse, all in image px. Edge is the share of the radius the mist fades over at
#the rim (0..1, blank 0.25). Mist Density (0..1), Mist Tint (the body), Mist Glow (veins and pulses, blank the tint), Mist
#Shine (glow strength, 0..2, blank 1), Mist Height (layer height in world units, blank 18), Mist Flow (drift speed scale,
#blank 1) and Mist Tier (lowest weather tier showing it, blank 1) shape the mist. Rows past MAX are dropped with an error.

const PATH: String = "res://TSVs/MapMistAreas.tsv"
const LABELS: String = MapData.BAKED_DIR + "labels.tres"
const COLUMNS: PackedStringArray = ["Area", "At", "Offset X", "Offset Z", "Radius X", "Radius Z", "Mist Density",
	"Mist Tint", "Mist Glow", "Mist Shine", "Mist Height", "Mist Flow", "Mist Tier", "Edge"]
const MAX: int = 4
const EDGE: float = 0.25
const MIST_SHINE: float = 1.0
const MIST_HEIGHT: float = 18.0
const MIST_FLOW: float = 1.0
const MIST_TIER: int = 1

static var _shared: MapMistAreaTable = null

#Each: "name" String, "key" (the At label key, lower case), "centre" Vector2 and "radii" Vector2 (image px), "edge"
#float and the mist_of keys.
var areas: Array[Dictionary] = []
var errors: PackedStringArray = PackedStringArray()


static func shared() -> MapMistAreaTable:
	if _shared == null:
		var labels: MapLabelSet = load(LABELS) as MapLabelSet if ResourceLoader.exists(LABELS) else null
		_shared = from_rows(TsvReader.load_header_rows(PATH), labels)
	return _shared


static func from_rows(rows: Array[Dictionary], labels: MapLabelSet) -> MapMistAreaTable:
	var t: MapMistAreaTable = MapMistAreaTable.new()
	for d: Dictionary in rows:
		var area: String = str(d.get("Area", "")).strip_edges()
		if area.is_empty():
			continue
		var at: Variant = label_pos(labels, str(d.get("At", "")).strip_edges())
		if at == null:
			t.errors.append("MapMistAreas: %s names no label %s" % [area, str(d.get("At", ""))])
			continue
		if t.areas.size() >= MAX:
			t.errors.append("MapMistAreas: %s is past the %d area limit" % [area, MAX])
			continue
		var offset: Vector2 = Vector2(MapWeatherKinds._num(d, "Offset X"), MapWeatherKinds._num(d, "Offset Z"))
		var radii: Vector2 = Vector2(MapWeatherKinds._num(d, "Radius X"), MapWeatherKinds._num(d, "Radius Z"))
		if radii.x <= 0.0 or radii.y <= 0.0:
			t.errors.append("MapMistAreas: %s needs both radii above 0" % area)
			continue
		var edge: float = _or(d, "Edge", EDGE)
		var row: Dictionary = {"name": area, "key": str(d.get("At", "")).strip_edges().to_lower(),
			"centre": (at as Vector2) + offset, "radii": radii,
			"edge": clampf(edge, 0.01, 1.0)}
		row.merge(mist_of(d))
		t.areas.append(row)
	return t


#The mist columns of row d: "mist" (Mist Density), "mist_tint", "mist_glow" Vector3, "mist_shine", "mist_height",
#"mist_flow" float and "mist_tier" int; blank cells take the MIST_ defaults, a blank Mist Glow the tint.
static func mist_of(d: Dictionary) -> Dictionary:
	var tint: Color = MapWeatherKinds._color(d, "Mist Tint", Color.BLACK)
	return {
		"mist": MapWeatherKinds._unit(d, "Mist Density"),
		"mist_tint": MapWeatherKinds._vec3(tint),
		"mist_glow": MapWeatherKinds._vec3(MapWeatherKinds._color(d, "Mist Glow", tint)),
		"mist_shine": clampf(_or(d, "Mist Shine", MIST_SHINE), 0.0, 2.0),
		"mist_height": clampf(_or(d, "Mist Height", MIST_HEIGHT), 1.0, 64.0),
		"mist_flow": clampf(_or(d, "Mist Flow", MIST_FLOW), 0.0, 4.0),
		"mist_tier": clampi(int(_or(d, "Mist Tier", MIST_TIER)), 0, 4),
	}


static func _or(d: Dictionary, col: String, fallback: float) -> float:
	var raw: String = str(d.get(col, "")).strip_edges()
	return raw.to_float() if raw.is_valid_float() else fallback


#Image px of the label whose key or text is name, null when none matches.
static func label_pos(labels: MapLabelSet, name: String) -> Variant:
	if labels == null or name.is_empty():
		return null
	var i: int = labels.index_of_key(name)
	if i < 0:
		i = labels.texts.find(name)
	if i < 0 or i >= labels.pos.size():
		return null
	return Vector2(labels.pos[i].x, labels.pos[i].z)


#Mist weight of area a at img: density inside, easing to 0 over the edge share of the radius.
static func weight_at(a: Dictionary, img: Vector2) -> float:
	var e: float = ((img - (a["centre"] as Vector2)) / (a["radii"] as Vector2)).length()
	return float(a["mist"]) * (1.0 - smoothstep(1.0 - float(a["edge"]), 1.0, e))


#True when an area showing at tier q touches rect (image px).
func overlaps(rect: Rect2, q: int) -> bool:
	for a: Dictionary in areas:
		if float(a["mist"]) <= 0.0 or q < int(a["mist_tier"]):
			continue
		var c: Vector2 = a["centre"]
		var near: Vector2 = c.clamp(rect.position, rect.end)
		if ((near - c) / (a["radii"] as Vector2)).length() < 1.0:
			return true
	return false
