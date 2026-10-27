@tool
class_name SettlementLots
extends RefCounted

const K: float = MapConst.TEXEL_K
const GAP: float = SettlementStreets.GAP
const DIRS: Array[Vector2i] = SettlementStreets.DIRS
#Land depth Dl and water length Lp in kit units; settlement-sites.json does not carry them.
const DOCK_DL_LP: Dictionary = {"dock": Vector2(5, 9), "harbor": Vector2(7, 6), "shipyard": Vector2(6, 8)}
const DOCK_JOIN_PX := SettlementStation.FORCE_PX

#MS build() locals shared by docks, lots, infill, gap fill, pack and gates of one build.
static var state: Dictionary = {}

static func docks(g: SettlementGrid, site: Dictionary, tier: Dictionary, field: Dictionary, sr: Dictionary,
		ss: Dictionary, r: MapRng) -> Array[Dictionary]:
	begin(g, site, tier, field, sr, ss, r, true)
	state["stage"] = "docks"
	var out: Array[Dictionary] = []
	var dstreets: Array[Dictionary] = []
	var ddoors: Array[Dictionary] = []
	field["dock_streets"] = dstreets
	field["dock_doors"] = ddoors
	var dk: Dictionary = sr.get("DOCKS", {})
	var o0: Vector2 = Vector2(state["ox"], state["oz"])
	var rr: float = float(tier.get("radius", 46)) * 1.15
	var rw: int = SettlementGrid.RW
	var tip: int = int(MapRng.jround(float(dk.get("open", 44)) / 4.0))
	var sd: int = int(MapRng.jround(float(dk.get("side", 12)) / 2.0))
	var cand: Array[PackedFloat64Array] = []
	var nat: int = int(state["nat"])
	for cz: int in range(maxi(1, int(o0.y - rr) >> 1), mini(SettlementGrid.RH - 2, int(o0.y + rr) >> 1) + 1):
		for cx: int in range(maxi(1, int(o0.x - rr) >> 1), mini(rw - 2, int(o0.x + rr) >> 1) + 1):
			var j: int = cz * rw + cx
			var p: Vector2 = Vector2(cx * 2 + 1, cz * 2 + 1)
			if nat == 0 or not SettlementStreets.land(g, j, nat) or g.occ[j] == 1 or p.distance_to(o0) > reach(p.x, p.y) * 1.15 \
					or not fair_rect(p.x, p.y, p.x, p.y, GAP) or g.lvl[j] > SettlementGrid.LVL_MIN + int(dk.get("maxRise", 2)):
				continue
			for d: int in 4:
				var o: int = DIRS[d].y * rw + DIRS[d].x
				var lat: int = rw if DIRS[d].x != 0 else 1
				var k: int = 0
				while k < 40 and wet(g, j + o * (k + 1)):
					k += 1
				if k > 0 and k * 2 >= int(dk.get("open", 44)) \
						and wet(g, j + o * tip + lat * sd) and wet(g, j + o * tip - lat * sd):
					cand.append(PackedFloat64Array([cx, cz, d,
						p.distance_to(o0) + (g.lvl[j] - SettlementGrid.LVL_MIN) * 40, cand.size()]))
	cand.sort_custom(func(a: PackedFloat64Array, b: PackedFloat64Array) -> bool:
		return a[3] < b[3] or (a[3] == b[3] and a[4] < b[4]))
	var style: StringName = state["style"]
	var ds: Dictionary = (dk.get("kits", {}) as Dictionary).duplicate()
	ds.merge((dk.get("styles", {}) as Dictionary).get(String(style), {}), true)
	var want: int = int(SettlementStation.overrides(site).get("docks", 0))
	if want <= 0:
		var mx: int = int((dk.get("max", {}) as Dictionary).get(String(site.get("kind", "city")), 2))
		want = mini(mx, maxi(1, int(MapRng.jround(float(state["target"]) / float(dk.get("per", 10))))))
	var list: Array[String] = []
	for k: Variant in (dk.get("capital", []) if String(site.get("kind", "")) == "capital" else []):
		if float(ds.get(k, 0)) > 0.0:
			list.append(String(k))
	var ks: Array[String] = []
	var ws: PackedFloat64Array = []
	for k: Variant in ds:
		if float(ds[k]) > 0.0:
			ks.append(String(k))
			ws.append(float(ds[k]))
	while not cand.is_empty() and list.size() < want and not ks.is_empty():
		list.append(SettlementPack.wpick(ks, ws, r))
	var done: Array[Vector2] = []
	for id: String in list:
		for ci: int in mini(cand.size(), 1500):
			var c: Vector2 = Vector2(cand[ci][0], cand[ci][1]) * 2.0
			if done.any(func(q: Vector2) -> bool: return q.distance_to(c) < float(dk.get("spacing", 34))):
				continue
			var dir: String = "senw"[int(cand[ci][2])]
			var wd: Vector2 = Vector2(kit_wd(ss, id + "_" + dir, style)) * K
			var variant: int = SettlementGenerator.kit_variant(r, id)
			var dl: Vector2 = (DOCK_DL_LP.get(id, Vector2(5, 9)) as Vector2) * K
			var x0: float = SettlementStreets.ev(c.x + 1 - wd.x / 2.0)
			var z0: float = SettlementStreets.ev(c.y + 1 - wd.y / 2.0)
			var ld: PackedFloat64Array = []
			var wr: PackedFloat64Array = []
			var door: Vector2 = Vector2(x0 + wd.x / 2.0, z0 + wd.y / 2.0)
			if dir == "s" or dir == "n":
				z0 = c.y + 2 - dl.x if dir == "s" else c.y - dl.y
				var zs: float = z0 + (dl.x if dir == "s" else dl.y)
				ld = [x0, z0, x0 + wd.x, zs] if dir == "s" else [x0, zs, x0 + wd.x, zs + dl.x]
				wr = [x0, zs, x0 + wd.x, zs + dl.y] if dir == "s" else [x0, z0, x0 + wd.x, zs]
				door.y = z0 - 2 if dir == "s" else zs + dl.x + 2
			else:
				x0 = c.x + 2 - dl.x if dir == "e" else c.x - dl.y
				var xs: float = x0 + (dl.x if dir == "e" else dl.y)
				ld = [x0, z0, xs, z0 + wd.y] if dir == "e" else [xs, z0, xs + dl.x, z0 + wd.y]
				wr = [xs, z0, xs + dl.y, z0 + wd.y] if dir == "e" else [x0, z0, xs, z0 + wd.y]
				door.x = x0 - 2 if dir == "e" else xs + dl.x + 2
			if not fair_rect(ld[0], ld[1], ld[2], ld[3], GAP) or not dock_scan(g, ld, true) \
					or not dock_scan(g, wr, false, float(dk.get("minWater", 0.7))):
				continue
			add(g, out, id, x0, z0, wd, "dock", dir, true, variant)
			done.append(c)
			var dv: Vector2i = Vector2i(SettlementStreets.ev(door.x), SettlementStreets.ev(door.y))
			var cs: Dictionary = SettlementStreets.connect_street(g, dv, 60, g.paint_code(style, &"street"))
			if not cs.is_empty():
				dstreets.append(cs)
			else:
				ddoors.append({"door": dv, "ld": ld, "ax": float(out.back()["x"]), "az": float(out.back()["z"])})
			break
	return out
#Dock land part (shore: >= 75% own land, rest wet, <= 2 levels, low) or water part (wet fraction >= min_wet).
static func dock_scan(g: SettlementGrid, q: PackedFloat64Array, shore: bool, min_wet: float = 0.0) -> bool:
	var m: int = 1 if shore else 0; var n: int = 0; var hit: int = 0
	var lo: int = 255; var hi: int = -1
	for cz: int in range(floori(q[1] / 2.0) - m, ceili(q[3] / 2.0) + m):
		for cx: int in range(floori(q[0] / 2.0) - m, ceili(q[2] / 2.0) + m):
			var inner: bool = not shore or (cx >= floori(q[0] / 2.0) and cx < ceili(q[2] / 2.0) and cz >= floori(q[1] / 2.0)
				and cz < ceili(q[3] / 2.0))
			var j: int = g.idx(cx * 2, cz * 2); n += 1 if inner else 0
			if j < 0 and inner and shore: return false
			elif j < 0 or (not inner and g.occ[j] != 1): continue
			elif g.occ[j] == 1 or (shore and g.occ[j] != 0): return false
			elif shore and not SettlementStreets.land(g, j, int(state["nat"])) and not wet(g, j): return false
			elif shore and SettlementStreets.land(g, j, int(state["nat"])):
				hit += 1; lo = mini(lo, g.lvl[j]); hi = maxi(hi, g.lvl[j])
			elif not shore and wet(g, j): hit += 1
	if not shore: return n > 0 and float(hit) / float(n) >= min_wet
	return n > 0 and float(hit) / float(n) >= 0.75 and hi - lo <= 1 and hi <= SettlementGrid.LVL_MIN + 2
static func lots(g: SettlementGrid, site: Dictionary, tier: Dictionary, streets: Array[Dictionary],
		field: Dictionary, sr: Dictionary, ss: Dictionary, r: MapRng) -> Array[Dictionary]:
	if not _same(site, r) or state.get("stage", "") != "docks": begin(g, site, tier, field, sr, ss, r, true)
	state["stage"] = "lots"
	for s: Variant in field.get("dock_streets", []):
		if not streets.has(s): streets.append(s as Dictionary)
	var out: Array[Dictionary] = []
	for rd: Dictionary in streets: _walk(g, rd, false, false, false, out)
	return out
static func infill(g: SettlementGrid, site: Dictionary, tier: Dictionary, streets: Array[Dictionary],
		placed: Array[Dictionary], sr: Dictionary, ss: Dictionary, r: MapRng) -> Array[Dictionary]:
	if not _same(site, r):
		begin(g, site, tier, {}, sr, ss, r, false)
		state["placed"] = placed.filter(func(b: Dictionary) -> bool: return b.get("gen", "") == "lot").size()
	state["tier"] = tier; var out: Array[Dictionary] = []
	for rd: Dictionary in streets.filter(func(q: Dictionary) -> bool: return int(q.get("used", -1)) >= 0):
		_walk(g, rd, true, false, false, out)
	return out
static func gap_fill(g: SettlementGrid, site: Dictionary, streets: Array[Dictionary], sr: Dictionary,
		ss: Dictionary, r: MapRng) -> Array[Dictionary]:
	ensure(g, site, {}, sr, ss, r); var out: Array[Dictionary] = []
	for k: int in 3:
		for rd: Dictionary in streets: _walk(g, rd, false, true, k > 0, out)
	return out
static func gates(g: SettlementGrid, site: Dictionary, streets: Array[Dictionary],
		sr: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []; var gk: String = String(SettlementPack.style_of(sr, site).get("gates", ""))
	var own: bool = String(state.get("sid", "")) == String(site.get("id", "")) and g != null; var seen: Array[Vector2] = []
	var n: int = 0
	for rd: Dictionary in streets:
		var pts: Array = rd.get("pts", []); var keep: int = mini(int(rd.get("keep", pts.size() / 2 - 1)), pts.size() / 2 - 1)
		if gk == "" or n >= 3 or int(rd.get("w", 2)) != 4 or bool(rd.get("ring", false)) or keep < 3: continue
		n += 1
		for i: int in [2, keep]:
			var ax: String = "x" if pt_dir(rd, i) % 2 == 0 else "z"
			var wd: Vector2 = Vector2(kit_wd(state.get("ss", {}) if own else {}, gk + "_" + ax,
				StringName(site.get("style", ""))))
			wd = (wd if wd != Vector2.ZERO else (Vector2(5, 1) if ax == "x" else Vector2(1, 5))) * K
			var variant: int = SettlementGenerator.kit_variant(state["r"], gk) if own else 0
			var x0: float = float(pts[i * 2]) + (2.0 if ax == "x" else 1.0) - wd.x / 2.0
			var z0: float = float(pts[i * 2 + 1]) + (1.0 if ax == "x" else 2.0) - wd.y / 2.0
			var c: Vector2 = Vector2(x0 + wd.x / 2.0, z0 + wd.y)
			if not seen.any(func(p: Vector2) -> bool: return p.distance_to(c) < 14.0):
				seen.append(c); out.append(SettlementStation.bld(gk, x0, z0, wd, "gate", ax, false, variant))
	return out
static func kit_wd(ss: Dictionary, kit: String, style: StringName) -> Vector2i:
	var row: Variant = ((ss.get("kits_style", {}) as Dictionary).get(String(style), {}) as Dictionary).get(kit, null)
	if not (row is Dictionary): row = (ss.get("kits", {}) as Dictionary).get(kit, {})
	return Vector2i(int((row as Dictionary).get("W", 0)), int((row as Dictionary).get("D", 0)))
static func begin(g: SettlementGrid, site: Dictionary, tier: Dictionary, field: Dictionary, sr: Dictionary,
		ss: Dictionary, r: MapRng, draw: bool) -> void:
	var b: Array = tier.get("buildings", [34, 48]); var c: Vector2 = SettlementStation.center(site, field)
	state = {"sid": String(site.get("id", "")), "tier": tier, "field": field, "counts": {}, "placed": 0, "lm": 0,
		"lmt": 0, "nat": SettlementStation.nation_at(g, SettlementStation.anchor(site)), "ss": ss, "sr": sr, "r": r,
		"lv": int(SettlementStation.overrides(site).get("lv", 1)), "st": SettlementPack.style_of(sr, site), "ox": c.x,
		"oz": c.y, "style": StringName(site.get("style", "buern")),
		"target": floori(float(b[0]) + r.next() * (float(b[1]) + 1.0 - float(b[0]))) if draw else int(b[0])}
static func ensure(g: SettlementGrid, site: Dictionary, field: Dictionary, sr: Dictionary, ss: Dictionary,
		r: MapRng) -> void:
	if not _same(site, r):
		var tiers: Dictionary = sr.get("TIERS", {})
		begin(g, site, tiers.get(String(site.get("kind", "city")), tiers.get("city", {})), field, sr, ss, r, false)
static func add(g: SettlementGrid, out: Array[Dictionary], kit: String, x0: float, z0: float, wd: Vector2, gen: String,
		dir: String, low: bool, variant: int) -> void:
	g.mark(floori(x0), floori(z0), ceili(x0 + wd.x), ceili(z0 + wd.y), SettlementGrid.OCC_BLD)
	out.append(SettlementStation.bld(kit, x0, z0, wd, gen, dir, low, variant))
static func reach(x: float, z: float) -> float:
	var f: Dictionary = state["field"]; var v: Vector2 = Vector2(x - float(state["ox"]), z - float(state["oz"]))
	var aw: float = v.normalized().dot(f.get("dir", Vector2.ZERO)) * float(f.get("as", 0.0)) if v != Vector2.ZERO else 0.0
	return float((state["tier"] as Dictionary).get("radius", 46)) * (1.0 + 0.6 * aw)
static func fair_rect(x0: float, z0: float, x1: float, z1: float, gap: float) -> bool:
	var nb: PackedVector2Array = (state["field"] as Dictionary).get("nbrs", PackedVector2Array())
	var o: Vector2 = Vector2(state["ox"], state["oz"])
	return SettlementGrid.fair(x0, z0, o.x, o.y, nb, gap) and SettlementGrid.fair(x1, z0, o.x, o.y, nb, gap) \
		and SettlementGrid.fair(x0, z1, o.x, o.y, nb, gap) and SettlementGrid.fair(x1, z1, o.x, o.y, nb, gap)
static func rect(g: SettlementGrid, x0: float, z0: float, x1: float, z1: float, max_lv: int, margin: int) -> bool:
	return g.rect_ok(floori(x0), floori(z0), ceili(x1), ceili(z1), int(state["nat"]), max_lv, margin)
static func dir_at(pts: Array, i: int) -> int:
	var k: int = mini(i, pts.size() / 2 - 2)
	if k < 0: return 0
	var dv: Vector2 = Vector2(float(pts[k * 2 + 2]) - float(pts[k * 2]), float(pts[k * 2 + 3]) - float(pts[k * 2 + 1]))
	if absf(dv.x) >= absf(dv.y): return 1 if dv.x > 0.0 else 3
	return 0 if dv.y > 0.0 else 2
#JS rd.pts[i][2]: the stored heading, else the segment direction.
static func pt_dir(rd: Dictionary, i: int) -> int:
	var dirs: Array = rd.get("dirs", [])
	return int(dirs[i]) if i < dirs.size() else dir_at(rd.get("pts", []), i)
#lots(rd, small, fill, relax): both sides of every street point, then the back-row lot.
static func _walk(g: SettlementGrid, rd: Dictionary, small: bool, fill: bool, relax: bool, out: Array[Dictionary]) -> void:
	var s: Dictionary = state; var r: MapRng = s["r"]; var tier: Dictionary = s["tier"]
	var pts: Array = rd.get("pts", []); var w: int = int(rd.get("w", 2))
	var main: bool = w == 4 or bool(rd.get("ring", false))
	var cap: int = 1 << 30 if fill else int(s["target"]) + (int(tier.get("infill", 0)) if small else 0)
	var nxt: PackedInt32Array = [0, 0]; var lms: Array = (s["st"] as Dictionary).get("landmarks", [])
	for i: int in pts.size() / 2:
		var p: Vector2 = Vector2(float(pts[i * 2]), float(pts[i * 2 + 1])); var d: int = pt_dir(rd, i)
		var zr: float = p.distance_to(Vector2(s["ox"], s["oz"])) / float(tier.get("radius", 46))
		var zone: StringName = &"inner" if zr < 0.45 else &"outer"
		for sd: int in 2:
			if int(s["placed"]) >= cap: return
			var lm: bool = not small and not fill and main and int(s["lm"]) < int(tier.get("landmarks", 0)) \
				and int(s["lmt"]) < 12
			var ids: Array[String] = []
			if i < nxt[sd]: continue
			elif fill:
				ids = [_pick(s["sr"], s["st"], zone, main, false, s["counts"], r),
					_pick(s["sr"], s["st"], zone, main, true, {}, r), _pick(s["sr"], s["st"], zone, main, true, {}, r)]
			elif lm:
				ids = [String(lms[s["lm"]]) if int(s["lm"]) < lms.size() else ""]; s["lmt"] = int(s["lmt"]) + 1
			else: ids = [_pick(s["sr"], s["st"], zone, main, small, s["counts"], r)]
			for id: String in ids:
				var wd: Vector2 = Vector2(kit_wd(s["ss"], id, s["style"])) * K
				var variant: int = SettlementGenerator.kit_variant(r, id) if id != "" else 0
				var q: PackedFloat64Array = _fit(g, p, d, sd, w, wd, fill, relax) if id != "" else PackedFloat64Array()
				if q.is_empty(): continue
				add(g, out, id, q[0], q[1], wd, "gap" if fill else ("infill" if small else "lot"), "", false, variant)
				s["placed"] = int(s["placed"]) + 1; rd["used"] = maxi(int(rd.get("used", -1)), i)
				s["counts"][id] = int(s["counts"].get(id, 0)) + 1
				if lm:
					s["lm"] = int(s["lm"]) + 1; s["lmt"] = 0
				nxt[sd] = i + ceili(((wd.y if d % 2 == 0 else wd.x) + 1.0) / 2.0)
				if r.next() < float(tier.get("backP", 0.0)): _back(g, out, q, d, sd, wd, r)
				break
static func _fit(g: SettlementGrid, p: Vector2, d: int, sd: int, w: int, wd: Vector2, fill: bool,
		relax: bool) -> PackedFloat64Array:
	for sb: int in ([1, 0] if relax else [1]):
		for sh: int in ([0, 2, -2, 4, -4] if fill else [0]):
			var x0: float = (p.x + w + sb if sd else p.x - sb - wd.x) if d % 2 == 0 else (p.x if d == 1 else p.x - wd.x) + sh
			var z0: float = ((p.y if d == 0 else p.y - wd.y) + sh) if d % 2 == 0 else (p.y + w + sb if sd else p.y - sb - wd.y)
			if fair_rect(x0, z0, x0 + wd.x, z0 + wd.y, GAP / 4.0 if relax else GAP) \
					and rect(g, x0, z0, x0 + wd.x, z0 + wd.y, int(state["lv"]) + (1 if fill else 0), 0 if relax else 1):
				return PackedFloat64Array([x0, z0])
	return PackedFloat64Array()
static func _back(g: SettlementGrid, out: Array[Dictionary], q: PackedFloat64Array, d: int, sd: int, wd: Vector2,
		r: MapRng) -> void:
	var bid: String = _pick(state["sr"], state["st"], &"outer", false, true, {}, r)
	if bid == "": return
	var bw: Vector2 = Vector2(kit_wd(state["ss"], bid, state["style"])) * K
	var variant: int = SettlementGenerator.kit_variant(r, bid)
	var bx: float = q[0] if d % 2 != 0 else (q[0] + wd.x + 2 if sd else q[0] - 2 - bw.x)
	var bz: float = q[1] if d % 2 == 0 else (q[1] + wd.y + 2 if sd else q[1] - 2 - bw.y)
	if fair_rect(bx, bz, bx + bw.x, bz + bw.y, GAP) and rect(g, bx, bz, bx + bw.x, bz + bw.y, int(state["lv"]), 1):
		add(g, out, bid, bx, bz, bw, "back", "", false, variant); state["counts"][bid] = int(state["counts"].get(bid, 0)) + 1
#MS choose (all kits by zone weight, RULES front and max) and pickSmall (small kits with weight > 0).
static func _pick(sr: Dictionary, stl: Dictionary, zone: StringName, main: bool, small: bool, counts: Dictionary,
		r: MapRng) -> String:
	var kits: Dictionary = stl.get("kits", {}); var ks: Array[String] = []; var ws: PackedFloat64Array = []
	for k: Variant in (stl.get("small", sr.get("SMALL", [])) if small else kits.keys()):
		var ru: Dictionary = SettlementPack.rule(sr, String(k))
		var wt: float = float(kits.get(k, 0)) * (1.0 if small else float(ru.get(zone, 1)))
		if not (small and float(kits.get(k, 0)) <= 0.0) and (ru.get("front", "any") != "main" or main) \
				and not (int(ru.get("max", 0)) > 0 and int(counts.get(k, 0)) >= int(ru.get("max", 0))):
			ks.append(String(k)); ws.append(wt)
	return SettlementPack.wpick(ks, ws, r)
static func _same(site: Dictionary, r: MapRng) -> bool:
	return String(state.get("sid", "")) == String(site.get("id", "")) and state.get("r") == r
static func wet(g: SettlementGrid, j: int) -> bool:
	return j >= 0 and j < g.wet.size() and g.wet[j] != 0
