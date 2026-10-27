@tool
class_name SettlementGenerator extends RefCounted
#MS generate() and build(). The site copy handed to the later layout passes adds x, z (layout centre), nat,
#lv, grow, counts, ox, oz, cut; field also holds "streets", "code" and "dock_doors" (unjoined docks: door, ld, ax, az).

const MIN_BUILD := 9
const GROW: Array[float] = [1.0, 1.5, 2.2]
const MULT := 7919.0
const K: float = MapConst.TEXEL_K
#ME.kit rng draws per kit id; ids not listed draw none. The draw counts keep the rng in step with the JS oracle.
const KIT_DRAWS: Dictionary = {"dar": 1, "riad": 1, "dock": 1, "kt_adobe": 1, "kt_falsefront": 1, "kt_saloon": 1,
	"al_stuga": 1, "su_casa": 1, "ml_rondavel": 1, "ml_mudhouse": 1, "ae_pub": 1, "co_shack": 1, "co_tenement": 1,
	"co_victorian": 1, "al_block": 2, "zk_shop": 2, "ml_compound": 2, "ae_terrace": 3}
#ME.core front-court fill per style (z limit 18 for the dar styles, else 16) and the fill kits' W x D units.
const DAR_FILL: Array = ["dar", "dar", "domed", "riad"]
const CORE_FILL: Dictionary = {"buern": DAR_FILL, "vaernebo": DAR_FILL, "rossade": DAR_FILL,
	"kathaya": ["kt_adobe", "kt_shack", "kt_adobe"], "aldurstein": ["al_stuga", "al_ottoman", "al_stuga"],
	"zukei": ["zk_machiya", "zk_minka"], "suorr": ["su_cottage", "su_casa", "su_terrace"],
	"miliim": ["ml_rondavel", "ml_mudhouse", "ml_rondavel"], "aerdis": ["ae_cottage", "ae_pub"],
	"copari": ["co_mansard", "co_victorian", "co_shack"]}
const FILL_WD: Dictionary = {"dar": Vector2i(5, 5), "domed": Vector2i(6, 6), "riad": Vector2i(8, 6), "kt_adobe": Vector2i(5, 4),
	"kt_shack": Vector2i(3, 3), "al_stuga": Vector2i(3, 4), "al_ottoman": Vector2i(6, 5), "zk_machiya": Vector2i(5, 6),
	"zk_minka": Vector2i(4, 4), "su_cottage": Vector2i(3, 4), "su_casa": Vector2i(5, 5), "su_terrace": Vector2i(10, 4),
	"ml_rondavel": Vector2i(3, 3), "ml_mudhouse": Vector2i(5, 5), "ae_cottage": Vector2i(4, 3), "ae_pub": Vector2i(7, 5),
	"co_mansard": Vector2i(6, 5), "co_victorian": Vector2i(5, 5), "co_shack": Vector2i(3, 3)}

var grid: SettlementGrid
var rules: Dictionary
var ss: Dictionary
#[{"name", "x", "z"}] named rail stations for SITE.stationName; set by BakeSettlementLayout.
var stations: Array = []
func _init(g: SettlementGrid, sr: Dictionary, sites_src: Dictionary) -> void:
	grid = g
	rules = sr
	ss = sites_src
static func rng_for(seed_id: String, grow: float) -> MapRng:
	return MapRng.mulberry32((MapRng.hstr(seed_id) + int(MapRng.jround(grow * MULT))) & 0xFFFFFFFF)
static func grown_tier(tier: Dictionary, g: float) -> Dictionary:
	var t: Dictionary = tier.duplicate(true)
	if g == 1.0:
		return t
	t["radius"] = float(tier["radius"]) * g
	t["roadLen"] = [float(tier["roadLen"][0]) * g, float(tier["roadLen"][1]) * g]
	t["branchLen"] = [float(tier["branchLen"][0]) * sqrt(g), float(tier["branchLen"][1]) * sqrt(g)]
	t["roads"] = [mini(4, int(tier["roads"][0]) + 1), 4]
	t["branchP"] = [minf(0.85, float(tier["branchP"][0]) + 0.15), minf(0.85, float(tier["branchP"][1]) + 0.15)]
	t["buildings"] = [maxf(float(tier["buildings"][0]), 12.0), maxf(float(tier["buildings"][1]), 12.0)]
	t["infill"] = MapRng.jround(float(tier["infill"]) * g)
	return t
static func kit_draws(kit: String) -> int:
	return int(KIT_DRAWS.get(kit, 0))
static func advance(r: MapRng, n: int) -> void:
	for i: int in n: r.next_u32()
#One ME.kit(id, style, r) call: consumes the kit's draws; the variant is the first draw halved (0 for drawless kits).
static func kit_variant(r: MapRng, kit: String) -> int:
	var n: int = kit_draws(kit)
	if n == 0: return 0
	var v: int = int(r.next() * 2.0); advance(r, n - 1)
	return v
#ME.core(style, r) rng use: the two front courts of the walled core.
static func core_draws(style: String, r: MapRng) -> void:
	var ids: Array = CORE_FILL.get(style, DAR_FILL)
	var zmax: int = 18 if ids == DAR_FILL else 16
	for zx: Vector2i in [Vector2i(5, 14), Vector2i(26, 35)]:
		var at: Vector3i = Vector3i(zx.x, 6, 0)
		for k: int in 8:
			var id: String = ids[floori(r.next() * ids.size()) % ids.size()]
			advance(r, kit_draws(id))
			var wd: Vector2i = FILL_WD[id]
			if at.x + wd.x > zx.y:
				at = Vector3i(zx.x, at.y + at.z + 1, 0)
			if at.y + wd.y > zmax:
				break
			at = Vector3i(at.x + wd.x + 1, at.y, maxi(at.z, wd.y))
func generate(site: Dictionary, nbrs: PackedVector2Array) -> Dictionary:
	var so: Dictionary = SettlementStation.overrides(site)
	var s: Dictionary = site.duplicate()
	var at: Vector2 = SettlementStation.anchor(site)
	s.merge({"x": int(at.x), "z": int(at.y), "nbrs_all": nbrs}, true)
	var cut: Dictionary = _mark_cut(so["cut"]) if not site.get("sub", false) and so.get("cut") is Array else {}
	s["cut"] = cut
	var tier0: Dictionary = (rules["TIERS"] as Dictionary).get(site["kind"], rules["TIERS"]["city"])
	var box: int = ceili(float(tier0["radius"]) * 1.6 * GROW[GROW.size() - 1] + 90.0)
	var s0: Dictionary = grid.snapshot()
	var gm: float = float(so.get("grow", 1.0))
	var stn: Dictionary = {}
	var last: Dictionary = {}
	var best: Vector2i = Vector2i(-1, 0)
	for a: int in GROW.size():
		if a > 0:
			grid.restore(s0)
		last = _attempt(s, tier0, GROW[a] * gm, stn, a)
		if stn.is_empty():
			stn = _find_stn(s, so, last, s0, box)
			if not stn.is_empty():
				grid.restore(s0)
				last = _attempt(s, tier0, GROW[a] * gm, stn, a)
		best = Vector2i((last["buildings"] as Array).size(), a) if (last["buildings"] as Array).size() > best.x else best
		if (last["buildings"] as Array).size() >= MIN_BUILD:
			break
	if (last["buildings"] as Array).size() < MIN_BUILD and best.y != GROW.size() - 1:
		grid.restore(s0)
		last = _attempt(s, tier0, GROW[best.y] * gm, stn, best.y)
	for j: int in cut:
		if grid.occ[j] == SettlementGrid.OCC_RES:
			grid.occ[j] = SettlementGrid.OCC_FREE
	var out: Dictionary = {"owner": 0, "ruin": bool(so.get("ruin", false)), "label_x": site["x"], "label_z": site["z"]}
	for k: String in ["id", "seed_id", "name", "kind", "style", "nation", "x", "z", "parent"]:
		out[k] = site[k]
	for k: String in ["grow", "attempt", "station", "plazas", "core", "streets", "buildings", "station_name", "dock_pockets"]:
		out[k] = last.get(k, [])
	return out
func _attempt(s: Dictionary, tier0: Dictionary, gk: float, stn: Dictionary, a: int) -> Dictionary:
	var tier: Dictionary = grown_tier(tier0, gk)
	tier["grow"] = gk
	var rec: Dictionary = build(s, tier, rng_for(String(s["seed_id"]), gk), stn)
	rec.merge({"grow": gk, "attempt": a}, true)
	return rec
#Port deviation: a cell is cut when its 2 px quad overlaps the polygon; the JS reference tests the centre.
func _mark_cut(poly: Array) -> Dictionary:
	var pv: PackedVector2Array = PackedVector2Array()
	for p: Array in poly: pv.append(Vector2(float(p[0]), float(p[1])))
	var bb: Rect2i = Rect2i(Vector2i(pv[0]), Vector2i.ZERO)
	for p: Vector2 in pv:
		bb = bb.expand(Vector2i(p))
	var cut: Dictionary = {}
	for z: int in range(maxi(0, bb.position.y >> 1), mini(SettlementGrid.RH - 1, bb.end.y >> 1) + 1):
		for x: int in range(maxi(0, bb.position.x >> 1), mini(SettlementGrid.RW - 1, bb.end.x >> 1) + 1):
			var j: int = z * SettlementGrid.RW + x
			var q: Vector2 = Vector2(x, z) * 2.0
			var cell: PackedVector2Array = PackedVector2Array([q, q + Vector2(2, 0), q + Vector2(2, 2), q + Vector2(0, 2)])
			if grid.occ[j] == SettlementGrid.OCC_FREE and not Geometry2D.intersect_polygons(cell, pv).is_empty():
				grid.occ[j] = SettlementGrid.OCC_RES
				cut[j] = true
	return cut
#SITE.station false, stationAt and station true are handled inside SettlementStation.find.
func _find_stn(s: Dictionary, so: Dictionary, last: Dictionary, s0: Dictionary, box: int) -> Dictionary:
	if not last.has("cx") or (so.get("station") is bool and not bool(so["station"])):
		return {}
	if so.get("stationName") is String and not (so.get("stationAt") is Array):
		for st: Dictionary in stations:
			if st["name"] == so["stationName"]:
				return {"x": int(st["x"]), "z": int(st["z"]), "name": st["name"]}
	var cells: PackedInt32Array = PackedInt32Array()
	var b_occ: PackedByteArray = s0["occ"]
	var x0: int = maxi(0, (int(s["x"]) - box) >> 1)
	var x1: int = mini(SettlementGrid.RW - 1, (int(s["x"]) + box) >> 1)
	for z: int in range(maxi(0, (int(s["z"]) - box) >> 1), mini(SettlementGrid.RH - 1, (int(s["z"]) + box) >> 1) + 1):
		for x: int in range(x0, x1 + 1):
			var j: int = z * SettlementGrid.RW + x
			if grid.occ[j] != 0 and grid.occ[j] != b_occ[j]:
				cells.append(j)
	var q: Dictionary = s.duplicate()
	q.merge({"ox": last["cx"], "oz": last["cz"]}, true)
	return SettlementStation.find(grid, q, cells)
func build(site: Dictionary, tier: Dictionary, r: MapRng, stn: Dictionary) -> Dictionary:
	var blds: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	var rec: Dictionary = {"buildings": blds, "streets": kept, "plazas": [], "core": [], "station": false, "station_name": ""}
	var sp: Vector2 = Vector2(float(site["x"]), float(site["z"]))
	var nat: int = SettlementStation.nation_at(grid, sp)
	if nat == 0:
		return rec
	var radius: float = float(tier["radius"])
	var nb_src: PackedVector2Array = site.get("nbrs_last", site["nbrs_all"]) if tier["grow"] >= 2.0 else site["nbrs_all"]
	var nb: PackedVector2Array = PackedVector2Array()
	var av: Vector2 = Vector2.ZERO
	for p: Vector2 in nb_src:
		if sp.distance_to(p) < radius * 3.0:
			nb.append(p)
			var dd: float = sp.distance_to(p) if sp != p else 1.0
			av += (sp - p) / dd * radius / dd
	var an: Vector2 = av.normalized()
	var field: Dictionary = {"ax": an.x, "az": an.y, "dir": an, "as": minf(1.0, av.length()), "rlim": radius, "nbrs": nb,
		"ox": SettlementStreets.ev(sp.x), "oz": SettlementStreets.ev(sp.y), "nat": nat, "cut": site["cut"], "grow": tier["grow"]}
	var counts: Dictionary = {}
	var so: Dictionary = SettlementStation.overrides(site)
	var q: Dictionary = site.duplicate()
	q.merge({"nat": nat, "lv": int(so.get("lv", 1)), "grow": tier["grow"], "counts": counts}, true)
	var style: StringName = StringName(site["style"])
	var code: int = grid.paint_code(style, &"street")
	var roads: Array[Dictionary] = []
	var starts: Array = []
	if tier.get("core", false):
		var cs: Dictionary = (ss["core"] as Dictionary).get(String(style), ss["core"]["buern"])
		var wd: Vector2 = Vector2(float(cs["W"]), float(cs["D"])) * K
		for p: Vector2i in SettlementStreets.spiral_pts(sp.x, sp.y, 60, 4):
			core_draws(String(style), r)
			var x0: int = SettlementStreets.ev(p.x - wd.x / 2.0)
			var z0: int = SettlementStreets.ev(p.y - wd.y / 2.0)
			if not grid.rect_ok(x0 - 6, z0 - 6, ceili(x0 + wd.x + 6.0), ceili(z0 + wd.y + 6.0), nat, 3, 1):
				continue
			grid.set_paint(floori(x0 + 2.0 * K), floori(z0 + 2.0 * K), ceili(x0 + wd.x - 2.0 * K), ceili(z0 + wd.y - 2.0 * K),
				grid.paint_code(style, &"plaza"))
			SettlementLots.add(grid, blds, "walled_core", x0, z0, wd, "core", "", false, 0)
			rec["core"] = [x0, z0, SettlementStreets.ev(wd.x), SettlementStreets.ev(wd.y)]
			field.merge({"ox": p.x, "oz": p.y}, true)
			var e: Array[int] = [SettlementStreets.ev(x0 - 4.0), SettlementStreets.ev(z0 - 4.0),
				SettlementStreets.ev(x0 + wd.x + 2.0), SettlementStreets.ev(z0 + wd.y + 2.0)]
			roads.append_array(SettlementStreets.ring(grid, Rect2i(e[0], e[1], e[2] - e[0], e[3] - e[1]), code)["sides"])
			starts = [[x0 + float(cs["gate_x"]) * K - 2.0, e[3] + 2, 0], [e[0] - 2, p.y, 3], [e[2] + 2, p.y, 1], [p.x, e[1] - 2, 2]]
			break
	if starts.is_empty():
		var pz: Array[Vector2i] = SettlementStreets.plaza(grid, q, tier, grid.paint_code(style, &"plaza"))
		if pz.is_empty():
			return rec
		field.merge({"ox": pz[0].x, "oz": pz[0].y}, true)
		(rec["plazas"] as Array).append([pz[1].x, pz[1].y, pz[2].x, pz[2].y])
		var h: int = (pz[2].x >> 1) + 1
		var cand: Array = []
		for d: int in 4:
			var dv: Vector2i = SettlementStreets.DIRS[d]
			cand.append([[pz[0].x + dv.x * h, pz[0].y + dv.y * h, d], SettlementStreets.away(field, dv.x, dv.y) + r.next() * 0.8])
		cand.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
		for i: int in mini(SettlementStreets.ri(r, tier["roads"]), cand.size()):
			starts.append(cand[i][0])
	q.merge({"ox": field["ox"], "oz": field["oz"]}, true)
	var st_bld: Dictionary = SettlementStation.town(grid, q, stn) if not stn.is_empty() else {}
	if not st_bld.is_empty():
		blds.append(st_bld)
		rec.merge({"station": true, "station_name": String(stn.get("name", ""))}, true)
	roads.append_array(SettlementStreets.mains(grid, tier, starts, field, code, r))
	roads.append_array(SettlementStreets.alleys(grid, tier, roads, field, code, r))
	if not st_bld.is_empty():
		var dp: Vector2 = SettlementStation.door(st_bld)
		var cn: Dictionary = SettlementStreets.connect_street(grid, Vector2i(SettlementStreets.ev(dp.x), SettlementStreets.ev(dp.y)),
			SettlementStation.FORCE_PX, code)
		if not cn.is_empty():
			roads.append(cn)
	field.merge({"streets": roads, "code": code}, true)
	blds.append_array(SettlementLots.docks(grid, q, tier, field, rules, ss, r))
	var lots: Array[Dictionary] = SettlementLots.lots(grid, q, tier, roads, field, rules, ss, r)
	blds.append_array(lots)
	blds.append_array(SettlementLots.infill(grid, q, tier, roads, lots, rules, ss, r))
	blds.append_array(SettlementLots.gap_fill(grid, q, roads, rules, ss, r))
	var used: PackedInt32Array = PackedInt32Array()
	for rd: Dictionary in roads:
		used.append(int(rd.get("used", -1)))
	SettlementStreets.prune(roads, used)
	_clear_streets(roads, code)
	for j: int in site["cut"]:
		if grid.occ[j] == SettlementGrid.OCC_FREE:
			grid.occ[j] = SettlementGrid.OCC_RES
	if not (so.get("pack") is bool and not bool(so["pack"])):
		blds.append_array(SettlementPack.pack(grid, q, field, counts, rules, ss, r))
	var pockets: Array[int] = _join_docks(field, roads, code)
	blds.append_array(SettlementLots.gates(grid, q, roads, rules))
	_keep_streets(roads, kept)
	rec.merge({"cx": field["ox"], "cz": field["oz"], "dock_pockets": pockets}, true)
	return rec
#Two passes over the pruned streets: free the dropped cells, then stamp the kept ones.
func _clear_streets(roads: Array[Dictionary], code: int) -> void:
	for pass_keep: bool in [false, true]:
		for rd: Dictionary in roads:
			var cells: Array = rd.get("cells", [])
			for c: int in range(0, cells.size(), 2):
				var j: int = cells[c]
				var keep: bool = int(cells[c + 1]) <= int(rd["keep"])
				if pass_keep == keep and (keep or grid.occ[j] == SettlementGrid.OCC_STREET):
					grid.occ[j] = SettlementGrid.OCC_STREET if keep else SettlementGrid.OCC_FREE
					grid.paint[j] = code if keep else 0
#Joins each dock door, or else a cell around its land rect, to a street; returns the [ax, az] pairs left unjoined.
func _join_docks(field: Dictionary, roads: Array[Dictionary], code: int) -> Array[int]:
	var pockets: Array[int] = []
	for dd: Dictionary in field.get("dock_doors", []):
		var lr: PackedFloat64Array = dd["ld"]
		var sv: Array[Vector2i] = [dd["door"]]
		var cn: Dictionary = {}
		var dj: int = grid.idx(sv[0].x, sv[0].y)
		if dj >= 0 and grid.occ[dj] == SettlementGrid.OCC_STREET:
			continue
		var e: Array[int] = [floori(lr[0]) >> 1, floori(lr[1]) >> 1, (ceili(lr[2]) + 1) >> 1, (ceili(lr[3]) + 1) >> 1]
		for z: int in [e[1] - 1, e[3]]:
			sv.append_array(range(e[0], e[2]).map(func(x: int) -> Vector2i: return Vector2i(x, z) * 2))
		for x: int in [e[0] - 1, e[2]]:
			sv.append_array(range(e[1], e[3]).map(func(z: int) -> Vector2i: return Vector2i(x, z) * 2))
		for st: Vector2i in sv:
			cn = SettlementStreets.connect_street(grid, st, SettlementLots.DOCK_JOIN_PX, code)
			if not cn.is_empty():
				break
		if cn.is_empty():
			pockets.append_array([int(dd["ax"]), int(dd["az"])])
		else:
			roads.append(cn.merged({"keep": SettlementStreets.KEEP_RING}, true))
	return pockets
#Appends each street's kept prefix to kept as {w, ring, pts}.
func _keep_streets(roads: Array[Dictionary], kept: Array[Dictionary]) -> void:
	for rd: Dictionary in roads:
		var pts: Array = rd["pts"]
		var flat: Array[int] = []
		for i: int in mini(int(rd["keep"]) + 1, pts.size() >> 1):
			flat.append_array([int(pts[i * 2]), int(pts[i * 2 + 1])])
		if int(rd["keep"]) >= 0:
			kept.append({"w": rd["w"], "ring": rd["ring"], "pts": flat})
