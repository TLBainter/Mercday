class_name GuildHallMeshCases

#Guild hall meshes: every part at every level, each bedroom at each quality, the corridors and the grounds build
#inside their rects at every renovation stage, roofs land in their own mesh, lamps and windows glow, kit features
#follow the style, airships clear the roof, scaffolds wrap busy parts, and a drawn hall hides the marker box. The
#vertex budget per piece rides on the check details and stays under BUDGET.

const TOL: float = 0.05
#Most body plus roof vertices one piece may draw.
const BUDGET: int = 16384
const NO_ROOF: Array[String] = ["sparring", "obstacle", "statue"]
const FEATURES: Array[String] = ["roof", "battlements", "turrets", "buttresses"]


static func run(res: Dictionary) -> void:
	GuildBuild.reset()
	_case_parts(res)
	_case_scaffold(res)
	_case_bedrooms(res)
	_case_halls(res)
	_case_grounds(res)
	_case_furnish(res)
	_case_kits(res)
	_case_special(res)
	for st: int in GuildHall.KITS.size():
		_case_stage(res, st)
	_case_features(res)
	_case_moorings(res)
	_case_busy(res)
	_case_node(res)
	GuildBuild.reset()


#Vertices outside every rect, in authored units; [count, first offender].
static func _outside(buf: GuildKitCommon.Buf, rects: Array[Rect2]) -> Array:
	var n: int = 0
	var first: Vector3 = Vector3.ZERO
	for p: Vector3 in buf.pos:
		var inside: bool = false
		for r: Rect2 in rects:
			if p.x >= r.position.x - TOL and p.x <= r.end.x + TOL and p.z >= r.position.y - TOL and p.z <= r.end.y + TOL:
				inside = true
				break
		if not inside:
			if n == 0:
				first = p
			n += 1
	return [n, first]


static func _glow(buf: GuildKitCommon.Buf) -> int:
	var n: int = 0
	for v: Vector2 in buf.uv2:
		if v.y > 0.5:
			n += 1
	return n


static func _contained(kit: GuildKitCommon, rects: Array[Rect2]) -> String:
	var a: Array = _outside(kit.body, rects)
	var b: Array = _outside(kit.roof, rects)
	if int(a[0]) + int(b[0]) == 0:
		return ""
	return "body %d out %s, roof %d out %s" % [a[0], a[1], b[0], b[1]]


static func _case_parts(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	var no_roof: PackedStringArray = PackedStringArray()
	var budget: PackedStringArray = PackedStringArray()
	var over: PackedStringArray = PackedStringArray()
	var count: int = 0
	for key: Variant in GuildBuild.parts():
		var id: StringName = key as StringName
		if id in GuildBuild.UNCOUNTED:
			continue
		count += 1
		var top: int = 0
		for lv: int in range(0 if id in GuildBuild.BASE_PARTS else 1, GuildBuild.max_level(id) + 1):
			GuildBuild.reset()
			GuildBuild.raise_level(id, lv)
			var spec: Dictionary = GuildHall.specs().get(String(id), {}) as Dictionary
			if spec.is_empty():
				bad.append("%s %d missing" % [id, lv])
				continue
			var kit: GuildKitCommon = GuildHall.build(String(id), spec)
			var why: String = _contained(kit, GuildHall.units(spec["rects"] as Array[Rect2i]))
			if why != "" or kit.body.vertex_count() == 0:
				bad.append("%s %d %s" % [id, lv, why if why != "" else "empty"])
			if not String(id) in NO_ROOF and kit.roof.vertex_count() == 0:
				no_roof.append("%s %d" % [id, lv])
			top = maxi(top, kit.body.vertex_count() + kit.roof.vertex_count())
		budget.append("%s %d" % [id, top])
		if top <= 0 or top > BUDGET:
			over.append(String(id))
	GuildBuild.reset()
	TestFixtures.check(res, "every part builds inside its rects at every level", count == 15 and bad.is_empty(),
		"parts %d bad %s" % [count, "; ".join(bad)])
	TestFixtures.check(res, "every building part has a separate roof mesh", no_roof.is_empty(), ", ".join(no_roof))
	TestFixtures.check(res, "vertex budget per part (top level, body + roof) under %d" % BUDGET,
		budget.size() == 15 and over.is_empty(), ", ".join(budget) + ("" if over.is_empty() else "; over " + ", ".join(over)))


static func _case_scaffold(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	for key: Variant in GuildBuild.parts():
		var id: StringName = key as StringName
		if id in GuildBuild.UNCOUNTED:
			continue
		GuildBuild.reset()
		GuildBuild.raise_level(id, GuildBuild.max_level(id))
		var spec: Dictionary = (GuildHall.specs()[String(id)] as Dictionary).duplicate()
		var plain: int = GuildHall.build(String(id), spec).roof.vertex_count()
		spec["scaffold"] = true
		var kit: GuildKitCommon = GuildHall.build(String(id), spec)
		var why: String = _contained(kit, GuildHall.units(spec["rects"] as Array[Rect2i]))
		if why != "" or kit.roof.vertex_count() <= plain:
			bad.append("%s %s" % [id, why if why != "" else "no scaffold"])
	GuildBuild.reset()
	TestFixtures.check(res, "a scaffold wraps every part inside its rects", bad.is_empty(), "; ".join(bad))


static func _case_bedrooms(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	var top: int = 0
	var seen: int = 0
	for q: int in range(1, 5):
		GuildBuild.reset()
		GuildBuild.raise_level(&"tavern", 1)
		GuildBuild.raise_level(GuildBuild.KEY_BEDS, GuildBuild.MAX_BEDS)
		GuildBuild.raise_level(GuildBuild.KEY_BED_QUALITY, q)
		var all: Dictionary = GuildHall.specs()
		for i: int in range(1, GuildBuild.MAX_BEDS + 1):
			var key: String = GuildHall.BED_PREFIX + str(i)
			if not all.has(key):
				bad.append("%s q%d missing" % [key, q])
				continue
			seen += 1
			var kit: GuildKitCommon = GuildHall.build(key, all[key])
			var why: String = _contained(kit, GuildHall.units(all[key]["rects"] as Array[Rect2i]))
			if why != "" or kit.roof.vertex_count() == 0:
				bad.append("%s q%d %s" % [key, q, why])
			top = maxi(top, kit.body.vertex_count() + kit.roof.vertex_count())
	GuildBuild.reset()
	TestFixtures.check(res, "bedrooms 1-12 build inside their rects at every quality", seen == 48 and bad.is_empty(),
		"seen %d bad %s; vertices per bedroom %d" % [seen, "; ".join(bad), top])


static func _case_halls(res: Dictionary) -> void:
	GuildBuild.reset()
	TestFixtures.check(res, "no corridor stands before the parts it joins", not GuildHall.specs().has(GuildHall.KEY_HALLS))
	for id: StringName in [&"tavern", &"library", GuildBuild.PART_TELEPORT, GuildBuild.PART_STATION, GuildBuild.PART_BARRACKS]:
		GuildBuild.raise_level(id, 2)
	GuildBuild.raise_level(GuildBuild.KEY_BEDS, GuildBuild.MAX_BEDS)
	var spec: Dictionary = GuildHall.specs().get(GuildHall.KEY_HALLS, {}) as Dictionary
	var rects: Array[Rect2i] = GuildHall._none()
	var why: String = "missing"
	var verts: int = 0
	if not spec.is_empty():
		rects = spec["rects"] as Array[Rect2i]
		var kit: GuildKitCommon = GuildHall.build(GuildHall.KEY_HALLS, spec)
		why = _contained(kit, GuildHall.units(rects))
		verts = kit.body.vertex_count() + kit.roof.vertex_count()
	TestFixtures.check(res, "corridors join the travel row, barracks, tower and bedrooms inside their rects",
		rects.size() == 5 and why == "" and rects.has(Rect2i(13, 20, 1, 5)) and rects.has(Rect2i(7, 25, 19, 1)),
		"rects %s %s; vertices %d" % [rects, why, verts])
	GuildBuild.reset()


static func _case_grounds(res: Dictionary) -> void:
	GuildBuild.reset()
	var all: Dictionary = GuildHall.specs()
	var kit: GuildKitCommon = GuildHall.build(GuildHall.KEY_GROUNDS, all[GuildHall.KEY_GROUNDS])
	var reserve: Array[Rect2i] = [GuildHall.RESERVE]
	var why: String = _contained(kit, GuildHall.units(reserve))
	var plain: int = kit.body.vertex_count()
	var total: int = plain + kit.roof.vertex_count()
	var gaps: Dictionary = all[GuildHall.KEY_GROUNDS].get("gaps", {}) as Dictionary
	var closed: bool = true
	for s: String in GuildKitCommon.FENCE_SIDES:
		closed = closed and (gaps.get(s, []) as Array).is_empty()
	var gated: Dictionary = (all[GuildHall.KEY_GROUNDS] as Dictionary).duplicate(true)
	gated["gaps"] = GuildKitCommon.fence_gaps([{"side": "n", "at": 40.0}, {"side": "w", "at": 20.0}])
	var open: int = GuildHall.build(GuildHall.KEY_GROUNDS, gated).body.vertex_count()
	TestFixtures.check(res, "the plaza and fence stay inside the reserve; with no paths or rail branch the fence is closed "
		+ "and gates in the spec open it", why == "" and closed and open < plain,
		"%s gaps %s plain %d gated %d" % [why, str(gaps), plain, open])
	TestFixtures.check(res, "vertex budget for the grounds (body + roof) under %d" % BUDGET, total > 0 and total <= BUDGET,
		"grounds %d" % total)
	TestFixtures.check(res, "plaza lamps glow at night", _glow(kit.body) > 0, "glow vertices %d" % _glow(kit.body))
	GuildBuild.reset()
	var main: GuildKitCommon = GuildHall.build("main", GuildHall.specs()["main"])
	TestFixtures.check(res, "Main Hall windows glow at night", _glow(main.body) > 0, "glow vertices %d" % _glow(main.body))
	GuildBuild.reset()


#Bed quality adds the larger bed, the bathroom and the second bed; barracks and library levels add furniture.
static func _case_furnish(res: Dictionary) -> void:
	var beds: Array[int] = []
	var shapes: Array[PackedVector3Array] = []
	for q: int in range(1, 5):
		GuildBuild.reset()
		GuildBuild.raise_level(&"tavern", 1)
		GuildBuild.raise_level(GuildBuild.KEY_BEDS, 1)
		GuildBuild.raise_level(GuildBuild.KEY_BED_QUALITY, q)
		var key: String = GuildHall.BED_PREFIX + "1"
		var body: GuildKitCommon.Buf = GuildHall.build(key, GuildHall.specs()[key]).body
		beds.append(body.vertex_count())
		shapes.append(body.pos)
	var rising: bool = beds[0] < beds[2] and beds[2] < beds[3] and shapes[0] != shapes[1]
	TestFixtures.check(res, "bed quality changes the bedroom furniture", rising, "body vertices by quality %s" % [beds])
	var flat: PackedStringArray = PackedStringArray()
	for id: StringName in [&"barracks", &"library"]:
		var counts: Array[int] = []
		for lv: int in [1, 2]:
			GuildBuild.reset()
			GuildBuild.raise_level(id, lv)
			var spec: Dictionary = (GuildHall.specs()[String(id)] as Dictionary).duplicate()
			spec["rects"] = GuildBuild.part(id).rects_at(1)
			counts.append(GuildHall.build(String(id), spec).body.vertex_count())
		if counts[1] <= counts[0]:
			flat.append("%s %s" % [id, counts])
	GuildBuild.reset()
	TestFixtures.check(res, "barracks and library furniture grows with level in the same rect", flat.is_empty(),
		"; ".join(flat))


#Every renovation stage draws with a kit style; stages without their own style take the nearest one.
static func _case_kits(res: Dictionary) -> void:
	var missing: PackedStringArray = PackedStringArray()
	for stage: int in GuildBuild.STAGES.size():
		var style: GuildKitStyle = GuildHall.style_for(stage)
		if style == null or style.pal.is_empty() or style.arch.is_empty():
			missing.append(GuildBuild.STAGES[stage])
	TestFixtures.check(res, "every renovation stage resolves to a kit style", missing.is_empty(), ", ".join(missing))


#Every part at every level, each bedroom quality, the corridors and the grounds at renovation stage st: inside their
#rects, with a roof, under BUDGET; reports the largest piece.
static func _case_stage(res: Dictionary, st: int) -> void:
	var name: String = GuildBuild.STAGES[st]
	var bad: PackedStringArray = PackedStringArray()
	var top: int = 0
	var worst: String = ""
	var count: int = 0
	var all_ids: Array[String] = []
	for key: Variant in GuildBuild.parts():
		if not (key as StringName) in GuildBuild.UNCOUNTED:
			all_ids.append(String(key))
	for id: String in all_ids:
		var first: int = 0 if StringName(id) in GuildBuild.BASE_PARTS else 1
		for lv: int in range(first, GuildBuild.max_level(StringName(id)) + 1):
			GuildBuild.reset()
			GuildBuild.raise_level(GuildBuild.KEY_RENOVATE, st)
			GuildBuild.raise_level(StringName(id), lv)
			var spec: Dictionary = GuildHall.specs().get(id, {}) as Dictionary
			if spec.is_empty():
				bad.append("%s %d missing" % [id, lv])
				continue
			var kit: GuildKitCommon = GuildHall.build(id, spec)
			var why: String = _contained(kit, GuildHall.units(spec["rects"] as Array[Rect2i]))
			var n: int = kit.body.vertex_count() + kit.roof.vertex_count()
			if why != "" or n == 0 or n > BUDGET or (not id in NO_ROOF and kit.roof.vertex_count() == 0):
				bad.append("%s %d %s n %d" % [id, lv, why, n])
			if n > top:
				top = n
				worst = "%s %d" % [id, lv]
			count += 1
	for q: int in range(1, 5):
		GuildBuild.reset()
		GuildBuild.raise_level(GuildBuild.KEY_RENOVATE, st)
		GuildBuild.raise_level(&"tavern", 1)
		GuildBuild.raise_level(GuildBuild.KEY_BEDS, GuildBuild.MAX_BEDS)
		GuildBuild.raise_level(GuildBuild.KEY_BED_QUALITY, q)
		var specs: Dictionary = GuildHall.specs()
		for i: int in range(1, GuildBuild.MAX_BEDS + 1):
			var key: String = GuildHall.BED_PREFIX + str(i)
			var kit: GuildKitCommon = GuildHall.build(key, specs[key])
			var why: String = _contained(kit, GuildHall.units(specs[key]["rects"] as Array[Rect2i]))
			var n: int = kit.body.vertex_count() + kit.roof.vertex_count()
			if why != "" or kit.roof.vertex_count() == 0 or n > BUDGET:
				bad.append("%s q%d %s n %d" % [key, q, why, n])
			count += 1
	GuildBuild.reset()
	GuildBuild.raise_level(GuildBuild.KEY_RENOVATE, st)
	for id: StringName in [&"tavern", &"library", GuildBuild.PART_TELEPORT, GuildBuild.PART_STATION, GuildBuild.PART_BARRACKS]:
		GuildBuild.raise_level(id, 2)
	GuildBuild.raise_level(GuildBuild.KEY_BEDS, GuildBuild.MAX_BEDS)
	var halls: Dictionary = GuildHall.specs().get(GuildHall.KEY_HALLS, {}) as Dictionary
	if halls.is_empty():
		bad.append("halls missing")
	else:
		var hk: GuildKitCommon = GuildHall.build(GuildHall.KEY_HALLS, halls)
		var hwhy: String = _contained(hk, GuildHall.units(halls["rects"] as Array[Rect2i]))
		var hn: int = hk.body.vertex_count() + hk.roof.vertex_count()
		if hwhy != "" or hn == 0 or hn > BUDGET:
			bad.append("halls %s n %d" % [hwhy, hn])
		count += 1
	GuildBuild.reset()
	GuildBuild.raise_level(GuildBuild.KEY_RENOVATE, st)
	var grounds: GuildKitCommon = GuildHall.build(GuildHall.KEY_GROUNDS, GuildHall.specs()[GuildHall.KEY_GROUNDS])
	var reserve: Array[Rect2i] = [GuildHall.RESERVE]
	var gwhy: String = _contained(grounds, GuildHall.units(reserve))
	var gn: int = grounds.body.vertex_count() + grounds.roof.vertex_count()
	if gwhy != "" or gn == 0 or gn > BUDGET:
		bad.append("grounds %s n %d" % [gwhy, gn])
	count += 1
	GuildBuild.reset()
	TestFixtures.check(res, "%s stage builds every part, level, bedroom, corridor and the grounds inside their rects under %d"
		% [name, BUDGET], count > 15 + 48 and bad.is_empty(), "pieces %d largest part %s %d; %s"
		% [count, worst, top, "; ".join(bad)])


#Kit features follow the style flags: the Main Hall of a stage that names a hip roof, battlements, turrets or
#buttresses differs from the same room with every feature flag cleared, and Poor names none.
static func _case_features(res: Dictionary) -> void:
	var r: Rect2 = Rect2(0, 0, 48, 30)
	var bad: PackedStringArray = PackedStringArray()
	var counts: Array[int] = []
	for st: int in GuildHall.KITS.size():
		var style: GuildKitStyle = GuildHall.style_for(st)
		var kit: GuildKitCommon = GuildKitCommon.new(style)
		kit.room(r, "main", 1)
		var bare_style: GuildKitStyle = style.duplicate(true) as GuildKitStyle
		bare_style.features = {}
		for kind: Variant in bare_style.arch:
			var a: Dictionary = bare_style.arch[kind] as Dictionary
			for key: String in FEATURES:
				a.erase(key)
		var bare: GuildKitCommon = GuildKitCommon.new(bare_style)
		bare.room(r, "main", 1)
		var shape: Dictionary = kit.shape("main")
		var flagged: bool = str(shape.get("roof", "gable")) == "hip"
		for key: String in ["battlements", "turrets", "buttresses"]:
			flagged = flagged or bool(shape.get(key, false))
		var same: bool = kit.roof.pos == bare.roof.pos and kit.body.pos == bare.body.pos
		counts.append(kit.body.vertex_count() + kit.roof.vertex_count())
		if flagged == same or flagged != (st > 0):
			bad.append("%s flagged %s same %s" % [GuildBuild.STAGES[st], flagged, same])
	TestFixtures.check(res, "Average, Modern and Gilded halls draw their style features; Poor keeps the plain gable",
		bad.is_empty(), "main vertices by stage %s; %s" % [counts, "; ".join(bad)])


#At every stage and sky-docks level the moored gondolas hang clear above the terminal roof.
static func _case_moorings(res: Dictionary) -> void:
	var r: Rect2 = Rect2(0, 0, 36, 36)
	var bad: PackedStringArray = PackedStringArray()
	var least: float = INF
	for st: int in GuildHall.KITS.size():
		for lv: int in range(1, 6):
			var kit: GuildKitCommon = GuildKitCommon.new(GuildHall.style_for(st))
			var peak: float = kit.room(Rect2(0, 19.0 - GuildKitCommon.INSET, 36, 17.0 + GuildKitCommon.INSET), "skydocks", lv)
			var roof_top: float = kit.roof.bounds().end.y
			var bottom: float = GuildKitSpecial.airships(kit, r, Vector3(11, 23, 10), lv, kit.pal, peak)
			least = minf(least, bottom - roof_top)
			if absf(peak - roof_top) > TOL or bottom <= roof_top:
				bad.append("%s %d roof %.2f peak %.2f gondola %.2f" % [GuildBuild.STAGES[st], lv, roof_top, peak, bottom])
	TestFixtures.check(res, "moored airships hang clear of the sky-docks roof at every stage and level", bad.is_empty(),
		"least gap %.2f; %s" % [least, "; ".join(bad)])


#Special pieces at every stage: moored airships, tower runes in the style's day and night colours, the statue fountain
#and the platform board follow the part level.
static func _case_special(res: Dictionary) -> void:
	for st: int in GuildHall.KITS.size():
		_special_at(res, st)


static func _special_at(res: Dictionary, st: int) -> void:
	var style: GuildKitStyle = GuildHall.style_for(st)
	var tag: String = String(GuildBuild.STAGES[st])
	var dock_rect: Rect2 = Rect2(0, 0, 36, 36)
	var ships: Array[int] = []
	var runes: Array[int] = []
	var water: Array[int] = []
	var board: Array[int] = []
	for lv: int in range(1, 6):
		var dock: GuildKitCommon = GuildKitCommon.new(style)
		dock.skydocks(dock_rect, lv)
		ships.append(dock.body.vertex_count() + dock.roof.vertex_count())
		var lit: GuildKitCommon = GuildKitCommon.new(style)
		GuildKitSpecial.runes(lit, 12.0, 18.0, 8.0, 20.0, lv, style.rune_night, style.rune)
		runes.append(_glow(lit.body))
		var fount: GuildKitCommon = GuildKitCommon.new(style)
		fount.statue(Rect2(0, 0, 12, 12), lv, style.statue_metal)
		water.append(_glow(fount.body))
		var plat: GuildKitCommon = GuildKitCommon.new(style)
		GuildKitSpecial.platform(plat, Rect2(0, 0, 60, 36), 4.5, lv, style.pal["roof2"])
		board.append(_glow(plat.body))
	var growing: bool = true
	for i: int in range(1, runes.size()):
		growing = growing and runes[i] > runes[i - 1]
	TestFixtures.check(res, "%s: airship count follows the sky-docks level" % tag, GuildKitSpecial.airship_count(4) == 1
		and GuildKitSpecial.airship_count(5) == 2 and ships[4] > ships[3], "docks vertices %s" % [ships])
	TestFixtures.check(res, "%s: tower runes add glowing glyphs with every level" % tag, growing, "glow vertices %s" % [runes])
	TestFixtures.check(res, "%s: the fountain basin joins the statue at level 3" % tag,
		water[2] > 0 and water[1] == 0 and water[0] == 0, "statue glow vertices %s" % [water])
	TestFixtures.check(res, "%s: the platform departures board glows from level 2" % tag, board[1] > board[0],
		"glow vertices %s" % [board])
	var tower: GuildKitCommon = GuildKitCommon.new(style)
	tower.teleport(Rect2(0, 0, 24, 24), 3)
	var night: Vector3 = Vector3(style.rune_night.r, style.rune_night.g, style.rune_night.b)
	var day: Color = Color(style.rune.r, style.rune.g, style.rune.b, 1.0)
	var lit_days: int = 0
	var off_night: int = 0
	for v: int in tower.body.vertex_count():
		if tower.body.uv2[v].y <= 0.5 or not tower.body.col[v].is_equal_approx(day):
			continue
		lit_days += 1
		if not Vector3(tower.body.uv[v].x, tower.body.uv[v].y, tower.body.uv2[v].x).is_equal_approx(night):
			off_night += 1
	TestFixtures.check(res, "%s: the tower runes glow in the style's night rune colour" % tag, lit_days > 0 and off_night == 0,
		"rune vertices %d, off the night colour %d" % [lit_days, off_night])
	var fit: GuildKitCommon = GuildKitCommon.new(style)
	GuildKitSpecial.airships(fit, dock_rect, Vector3(11, 20, 10), 5, style.pal, 0.0)
	var why: String = _contained(fit, [dock_rect] as Array[Rect2])
	TestFixtures.check(res, "%s: moored airships stay inside the sky-docks rect" % tag, why == "", why)


static func _case_busy(res: Dictionary) -> void:
	GuildBuild.reset()
	var started: bool = GuildBuild.start_upgrade(&"gym", 0)
	var spec: Dictionary = GuildHall.specs().get("gym", {}) as Dictionary
	TestFixtures.check(res, "a part under construction shows its target level in a scaffold",
		started and int(spec.get("level", 0)) == 1 and bool(spec.get("scaffold", false)), "started %s spec %s" % [started, spec])
	GuildBuild.reset()
	GuildBuild.raise_level(&"tavern", 1)
	GuildBuild.raise_level(GuildBuild.KEY_BEDS, 2)
	started = GuildBuild.start_upgrade(GuildBuild.KEY_BEDS, 0)
	var all: Dictionary = GuildHall.specs()
	var newest: bool = all.has("bed:3") and bool(all["bed:3"]["scaffold"])
	var older: bool = all.has("bed:1") and not bool(all["bed:1"]["scaffold"])
	TestFixtures.check(res, "only the newest bedroom stands in a scaffold while it is built", started and newest and older,
		"started %s keys %s" % [started, all.keys()])
	GuildBuild.reset()


#The suite runs outside the scene tree, so the nodes get their _ready and _exit_tree calls by hand.
static func _case_node(res: Dictionary) -> void:
	GuildHallState.clear()
	GuildBuild.reset()
	GuildHallState.place({"origin": Vector2i(600, 600), "lo": 2, "hi": 2, "nation": 1, "group": 0, "place_name": "Test"})
	var parent: Node3D = Node3D.new()
	var marker: GuildHallMarker = GuildHallMarker.new()
	marker.name = GuildHallMarker.NODE_NAME
	parent.add_child(marker)
	marker._ready()
	var boxed: bool = marker.box() != null
	var hall: GuildHall = GuildHall.new()
	hall.name = GuildHall.NODE_NAME
	parent.add_child(hall)
	hall._ready()
	var counts: Dictionary = hall.vertex_counts()
	TestFixtures.check(res, "a drawn hall hides the marker box and draws the Main Hall and grounds",
		boxed and marker.box() == null and counts.has("main") and counts.has(GuildHall.KEY_GROUNDS), "counts %s" % counts)
	hall.highlight(GuildBuild.PART_MAIN)
	var lit: int = 0
	for child: Node in hall.get_children():
		var mi: MeshInstance3D = child as MeshInstance3D
		if mi != null and hall._matches(str(mi.get_meta(&"piece", ""))):
			lit += 1
	TestFixtures.check(res, "highlighting the Main Hall tints its body and roof only", lit == 2, "lit %d" % lit)
	var main_body: Node = hall.get_node_or_null("main_body")
	GuildBuild.raise_level(&"gym", 1)
	TestFixtures.check(res, "a new part adds its piece and keeps the others", hall.vertex_counts().has("gym")
		and main_body != null and hall.get_node_or_null("main_body") == main_body, "counts %s" % hall.vertex_counts())
	hall._exit_tree()
	marker._exit_tree()
	parent.free()
	GuildHallState.clear()
	GuildBuild.reset()
