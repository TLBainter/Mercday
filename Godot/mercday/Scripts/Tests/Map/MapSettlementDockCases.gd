class_name MapSettlementDockCases extends RefCounted
#Docks on the baked layout: count against the rule cap or the SITE override, spacing and street reach.

const TOL: float = 2.0
const REACH: float = 60.0
const LAYOUT: String = "settle_layout"

static func run(res: Dictionary) -> void:
	if not MapTestFixtures.require_baked(res, LAYOUT):
		return
	var layout: Variant = MapTestFixtures.json(MapData.BAKED_DIR + LAYOUT + ".json")
	var ctx: MapTestFixtures.MemoryCtx = MapTestFixtures.MemoryCtx.new()
	var rules: Variant = ctx.get_value(MapSettlementTests.SR_KEY)
	var sites_src: Variant = ctx.get_value(MapSettlementTests.SS_KEY)
	if not (layout is Dictionary and rules is Dictionary and sites_src is Dictionary):
		TestFixtures.check(res, "dock inputs load", false, "layout, rules or sites json is not an object")
		return
	var dk: Dictionary = (rules as Dictionary).get("DOCKS", {})
	var caps: Dictionary = dk.get("max", {})
	var gap: float = float(dk.get("spacing", 34)) - TOL
	var over: Array[String] = []
	var close: Array[String] = []
	var far: Array[String] = []
	var pocket: Array[String] = []
	var total: int = 0
	var sites: int = 0
	for s: Dictionary in (layout as Dictionary).get("sites", []):
		var docks: Array[Dictionary] = []
		for b: Dictionary in s.get("buildings", []):
			if PixelKitCivic.DOCKS.has(String(b["kit"])):
				docks.append(b)
		if docks.is_empty():
			continue
		total += docks.size()
		sites += 1
		var kind: String = String(s.get("kind", "city"))
		var rule: int = int(caps.get(kind, 2))
		var want: int = _site_docks((sites_src as Dictionary).get("site", {}), s)
		var low: float = _min_gap(docks)
		var tag: String = "%s %s docks %d rule cap %d SITE docks %d min spacing %.1f" % [s["name"], kind, docks.size(),
			rule, want, low]
		if docks.size() > maxi(rule, want):
			over.append(tag)
		if low < gap:
			close.append(tag)
		for b: Dictionary in docks:
			var at: String = "%s at %d,%d" % [tag, int(b["x"]), int(b["z"])]
			if _pocketed(s, b): pocket.append(at)
			elif _street_gap(s, Vector2(float(b["x"]), float(b["z"]))) > REACH: far.append(at)
	TestFixtures.check(res, "dock count within the rule cap or SITE docks", total > 0 and over.is_empty(),
		TestFixtures.detail(over, sites, "sites", over.size()))
	TestFixtures.check(res, "dock anchors keep the rule spacing less 2 px", close.is_empty(),
		TestFixtures.detail(close, sites, "sites", close.size()))
	TestFixtures.check(res, "every dock is within 60 px of a street point of its site", far.is_empty(),
		TestFixtures.detail(far, total, "docks", far.size()))
	print("NOTE pocketed docks: no street reachable from the door or dock edge, no join | %s"
		% TestFixtures.detail(pocket, total, "docks", pocket.size()))

#A dock the generator listed in dock_pockets (no join from its door or dock rect edge) is a NOTE, not a FAIL.
static func _pocketed(s: Dictionary, b: Dictionary) -> bool:
	var pk: Array = s.get("dock_pockets", [])
	for i: int in pk.size() >> 1:
		if int(pk[i * 2]) == int(b["x"]) and int(pk[i * 2 + 1]) == int(b["z"]):
			return true
	return false

static func _site_docks(overrides: Dictionary, s: Dictionary) -> int:
	var ov: Dictionary = overrides.get(String(s["name"]), {})
	if not String(s.get("parent", "")).is_empty():
		ov = ov.get("sub", {})
	return int(ov.get("docks", 0))

static func _min_gap(docks: Array[Dictionary]) -> float:
	var low: float = INF
	for i: int in docks.size():
		for j: int in range(i + 1, docks.size()):
			low = minf(low, Vector2(float(docks[i]["x"]), float(docks[i]["z"])).distance_to(
				Vector2(float(docks[j]["x"]), float(docks[j]["z"]))))
	return low

static func _street_gap(s: Dictionary, p: Vector2) -> float:
	var low: float = INF
	for st: Dictionary in s.get("streets", []):
		var pts: Array = st["pts"]
		for i: int in pts.size() >> 1:
			low = minf(low, p.distance_to(Vector2(float(pts[i * 2]), float(pts[i * 2 + 1]))))
	return low
