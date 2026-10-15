@tool
class_name BakeSettlementFlatten extends MapBakeStep

#Plot flatten (MC:1040-1042, D24, D25): settle_level = level + 1 on mound cells, then on every plot over them.
#Plots run forts first, then town buildings in site order, then standalone stations.

const STAGE := 4
const RW: int = SettlementGrid.RW
const RH: int = SettlementGrid.RH
const FORT_PLOTS: PackedStringArray = ["temple", "landmark", "castle"]

func _init() -> void:
	step_name = &"BakeSettlementFlatten"
	stage = STAGE
	inputs = PackedStringArray(["settle_layout", "block_level", "mound_level", "fort_layout"])
	outputs = PackedStringArray(["settle_level"])

func run(ctx: MapBakeContext) -> bool:
	var lay: Variant = ctx.get_value("settle_layout")
	var fl: Variant = ctx.get_value("fort_layout")
	var level: Image = ctx.get_image("block_level")
	if not (lay is Dictionary) or not (fl is Dictionary) or level == null:
		return ctx.fail("BakeSettlementFlatten: settle_layout, fort_layout or block_level missing")
	var out: PackedByteArray = SettlementGrid.bytes_of(ctx.get_image("mound_level"))
	var base: PackedByteArray = MapData.merge_levels(SettlementGrid.bytes_of(level), out)
	var written: PackedByteArray = SettlementGrid.bytes_of(null)
	var plots: Array[Dictionary] = []
	for e: Variant in (fl as Dictionary).get("elements", []):
		var f: Dictionary = e
		if FORT_PLOTS.has(String(f.get("kind", ""))):
			plots.append({"x": f["x"], "z": f["z"], "w": f["w"], "d": f["d"], "px": int(f["w"]) >> 1, "pb": f["d"],
				"low": false, "nf": f.get("nf", false)})
	for s: Variant in (lay as Dictionary).get("sites", []):
		for b: Variant in (s as Dictionary).get("buildings", []):
			plots.append(b)
	for b: Variant in (lay as Dictionary).get("stations", []):
		plots.append(b)
	var n: int = 0
	for p: Dictionary in plots:
		if not bool(p.get("nf", false)):
			_flatten(p, base, out, written)
			n += 1
	ctx.put_image("settle_level", Image.create_from_data(RW, RH, false, Image.FORMAT_R8, out), true)
	ctx.log("BakeSettlementFlatten: plots %d" % n)
	return not ctx.failed

#Upper median of the codes, or the minimum when low; -1 when empty.
static func plot_level(levels: PackedInt32Array, low: bool) -> int:
	if levels.is_empty():
		return -1
	var s: PackedInt32Array = levels.duplicate()
	s.sort()
	return s[0] if low else s[s.size() >> 1]

#Plot rect x - px .. x + px, z - pb .. z; a cell an earlier plot wrote changes only inside this plot's footprint.
#Water and sea bed cells are never written (MC:510); a plot with no land writes nothing (MC:1041).
static func _flatten(p: Dictionary, base: PackedByteArray, out: PackedByteArray, written: PackedByteArray) -> void:
	var x: float = float(p["x"])
	var z: float = float(p["z"])
	var px: float = float(p["px"])
	var pb: float = float(p["pb"])
	var r: Rect2i = _cells(x - px, z - pb, x + px, z)
	var foot: Rect2i = _cells(x - float(p["w"]) / 2.0, z - float(p["d"]), x + float(p["w"]) / 2.0, z)
	var levels: PackedInt32Array = PackedInt32Array()
	for cz: int in range(r.position.y, r.end.y):
		for cx: int in range(r.position.x, r.end.x):
			var v: int = base[cz * RW + cx]
			if v >= MapConst.LEVEL_SHORE:
				levels.append(v)
	if levels.is_empty():
		return
	var lv: int = maxi(SettlementGrid.LVL_MIN, plot_level(levels, bool(p.get("low", false))))
	for cz: int in range(r.position.y, r.end.y):
		for cx: int in range(r.position.x, r.end.x):
			var j: int = cz * RW + cx
			if base[j] <= MapConst.LEVEL_WATER:
				continue
			if written[j] == 0 or foot.has_point(Vector2i(cx, cz)):
				out[j] = lv + 1
				written[j] = 1

#Cells floor(x0 / 2) .. ceil(x1 / 2) - 1 by floor(z0 / 2) .. ceil(z1 / 2) - 1, clipped to the grid.
static func _cells(x0: float, z0: float, x1: float, z1: float) -> Rect2i:
	var a: Vector2i = Vector2i(clampi(floori(x0 / 2.0), 0, RW), clampi(floori(z0 / 2.0), 0, RH))
	var b: Vector2i = Vector2i(clampi(ceili(x1 / 2.0), 0, RW), clampi(ceili(z1 / 2.0), 0, RH))
	return Rect2i(a, Vector2i(maxi(0, b.x - a.x), maxi(0, b.y - a.y)))
