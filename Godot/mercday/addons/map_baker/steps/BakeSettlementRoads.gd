@tool
class_name BakeSettlementRoads extends MapBakeStep

#Street and plaza paint from settle_layout (the authority) to the R8 paint map and its colour table settle_paint.json.

const STAGE := 4
const SS_KEY := "src/settlement-sites.json"
const K: float = MapConst.TEXEL_K

func _init() -> void:
	step_name = &"BakeSettlementRoads"
	stage = STAGE
	inputs = PackedStringArray(["settle_layout", SS_KEY])
	outputs = PackedStringArray(["paint", "settle_paint"])

func run(ctx: MapBakeContext) -> bool:
	var lay: Variant = ctx.get_value("settle_layout")
	var ss: Variant = ctx.get_value(SS_KEY)
	if not (lay is Dictionary) or not (ss is Dictionary):
		return ctx.fail("BakeSettlementRoads: settle_layout or settlement-sites.json missing")
	var g: SettlementGrid = SettlementGrid.new()
	g.paint = SettlementGrid.bytes_of(null)
	if (ss as Dictionary).get("pals") is Dictionary:
		g.pals = (ss as Dictionary)["pals"]
	var n_st: int = 0
	for s: Variant in (lay as Dictionary).get("sites", []):
		var site: Dictionary = s
		var streets: Array = site.get("streets", [])
		var plazas: Array = site.get("plazas", [])
		var core: Array = site.get("core", [])
		if streets.is_empty() and plazas.is_empty() and core.is_empty():
			continue
		var style: StringName = StringName(String(site.get("style", "buern")))
		var street_code: int = g.paint_code(style, &"street")
		var plaza_code: int = g.paint_code(style, &"plaza")
		if core.size() == 4:
			var cx: float = float(core[0])
			var cz: float = float(core[1])
			g.set_paint(floori(cx + 2.0 * K), floori(cz + 2.0 * K), ceili(cx + float(core[2]) - 2.0 * K),
				ceili(cz + float(core[3]) - 2.0 * K), plaza_code)
		for pz: Variant in plazas:
			var a: Array = pz
			g.set_paint(int(a[0]), int(a[1]), int(a[0]) + int(a[2]), int(a[1]) + int(a[3]), plaza_code)
		for rd: Variant in streets:
			paint_street(g, (rd as Dictionary).get("pts", []), int((rd as Dictionary).get("w", 2)), street_code)
			n_st += 1
	ctx.put_image("paint", Image.create_from_data(SettlementGrid.RW, SettlementGrid.RH, false, Image.FORMAT_R8,
		g.paint), true)
	ctx.put_json("settle_paint", {"version": 1, "codes": g.paint_codes})
	ctx.log("BakeSettlementRoads: streets %d codes %d" % [n_st, g.paint_codes.size()])
	return not ctx.failed

#Every cell the polyline touches; a width 4 street also takes the cell 2 px across its heading (MS:188 main road).
static func paint_street(g: SettlementGrid, pts: Array, w: int, code: int) -> void:
	var n: int = pts.size() >> 1
	var across: Vector2i = Vector2i(0, 2)
	for i: int in n:
		var a: Vector2i = Vector2i(int(pts[i * 2]), int(pts[i * 2 + 1]))
		var b: Vector2i = Vector2i(int(pts[i * 2 + 2]), int(pts[i * 2 + 3])) if i + 1 < n else a
		var dv: Vector2i = b - a
		if dv != Vector2i.ZERO:
			across = Vector2i(0, 2) if absi(dv.x) >= absi(dv.y) else Vector2i(2, 0)
		var steps: int = maxi(1, maxi(absi(dv.x), absi(dv.y)) >> 1)
		for k: int in steps:
			var p: Vector2i = a + Vector2i(roundi(float(dv.x * k) / steps), roundi(float(dv.y * k) / steps))
			g.set_paint(p.x, p.y, p.x + 1, p.y + 1, code)
			if w >= 4:
				g.set_paint(p.x + across.x, p.y + across.y, p.x + across.x + 1, p.y + across.y + 1, code)
