class_name MapRailBendCases extends RefCounted
#Rail bend relaxation on the baked rail_aligned, rail_junctions and rail_bends.
#d is the MapRailTests data: "aligned", "junctions" and "rj" (the railroad source). Trunks are entries with no junction
#or join key; junction curves are not relaxed, so the chord window check skips them.

const RULE_PX: float = 1.0
const NODE_SKIP_PX: float = 45.0
const END_PX: float = 0.5
const SHIFT_PX: float = 6.0
const LEN_TOL: float = 0.02
const BENDS: String = MapData.BAKED_DIR + "rail_bends.json"


static func run(res: Dictionary, d: Dictionary) -> void:
	var rail_set: Array = (d["aligned"] as Array).filter(func(a: Dictionary) -> bool:
		return not a.has("junction") and not a.has("join"))
	_census(res, d, rail_set)
	_ends(res, d, rail_set)
	_guards(res)
	var chord: float = MapTrainConsist.LEN[&"engine"] * MapTrainConsist.KP * MapTrainConsist.BOGIE
	TestFixtures.check(res, "RailBend.CHORD_PX is the engine bogie chord LEN * KP * BOGIE within 1e-4",
		absf(RailBend.CHORD_PX - chord) <= 1e-4, "CHORD_PX %.4f, consist %.4f" % [RailBend.CHORD_PX, chord])


static func _census(res: Dictionary, d: Dictionary, rail_set: Array) -> void:
	var nodes: Array[Vector2] = []
	var jd: Variant = d.get("junctions")
	for cu: Dictionary in (jd as Dictionary).get("curves", []) if jd is Dictionary else []:
		nodes.append(Vector2(float(cu["node_pt"][0]), float(cu["node_pt"][1])))
	var over: PackedStringArray = PackedStringArray()
	for a: Dictionary in rail_set:
		var p: PackedVector2Array = RouteRail.flat_pts(a["pts"])
		var c: PackedFloat32Array = RailBend.cuts(p, RailBend.CHORD_PX)
		var worst: int = -1
		for i: int in c.size():
			if c[i] < 0.0 or nodes.any(func(q: Vector2) -> bool: return q.distance_to(p[i]) <= NODE_SKIP_PX):
				continue
			if worst < 0 or c[i] > c[worst]:
				worst = i
		var m: Vector2 = MapSpace.img_to_map(p[worst]) if worst >= 0 else Vector2.ZERO
		var cut: float = c[worst] if worst >= 0 else 0.0
		print("NOTE rail bends %s worst window cut %.2f px at sample %d map (%d,%d)" % [a["id"], cut, worst, int(m.x), int(m.y)])
		if cut > RULE_PX:
			over.append("%s %.2f" % [a["id"], cut])
	TestFixtures.check(res, "no trunk chord window over 1 px beyond one chord of the ends and 45 px of a curve node",
		not rail_set.is_empty() and over.is_empty(), "%d trunks, %d junction nodes, over %s" % [rail_set.size(), nodes.size(), str(over)])


static func _ends(res: Dictionary, d: Dictionary, rail_set: Array) -> void:
	var at: Dictionary = {}
	for st: Dictionary in (d["rj"] as Dictionary).get("stations", []):
		at[str(st["name"])] = Vector2(float(st["x"]), float(st["y"]))
	var bad: PackedStringArray = PackedStringArray()
	var top: float = 0.0
	for a: Dictionary in rail_set:
		var p: PackedVector2Array = RouteRail.flat_pts(a["pts"])
		var gap: Vector2 = Vector2(INF, INF)
		if at.has(str(a["from"])) and at.has(str(a["to"])) and p.size() > 1:
			gap = Vector2(p[0].distance_to(at[str(a["from"])]), p[p.size() - 1].distance_to(at[str(a["to"])]))
		top = maxf(top, maxf(gap.x, gap.y))
		if not (gap.x <= END_PX and gap.y <= END_PX):
			bad.append(str(a["id"]))
	TestFixtures.check(res, "every trunk starts and ends within 0.5 px of its from/to station point",
		not rail_set.is_empty() and bad.is_empty(), "%d trunks, max gap %.3f, bad %s" % [rail_set.size(), top, str(bad)])


static func _guards(res: Dictionary) -> void:
	var rows: Array = MapTestFixtures.baked_json("rail_bends").get("trunks", [])
	var top: Vector2 = Vector2.ZERO  #shift, length drift fraction
	var bad: PackedStringArray = PackedStringArray()
	for r: Dictionary in rows:
		var shift: float = float(r["shift_max"])
		var drift: float = absf(float(r["len_after"]) - float(r["len_before"])) / maxf(float(r["len_before"]), 1e-6)
		top = Vector2(maxf(top.x, shift), maxf(top.y, drift))
		if not (shift <= SHIFT_PX and drift <= LEN_TOL):
			bad.append(str(r["id"]))
	print("NOTE rail_bends max shift %.2f px, max length drift %.3f%%" % [top.x, top.y * 100.0])
	TestFixtures.check(res, "rail_bends.json: every shift_max <= 6.0 px and length drift <= 2%",
		not rows.is_empty() and bad.is_empty(), "%d trunks, bad %s%s" % [rows.size(), str(bad),
		"" if FileAccess.file_exists(BENDS) else ", no rail_bends.json: needs a Bake Map run"])
