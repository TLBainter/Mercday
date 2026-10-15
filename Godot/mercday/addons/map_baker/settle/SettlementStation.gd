@tool
class_name SettlementStation
extends RefCounted

const KIT_W := 12
const KIT_D := 6
const OFF_PX := 5
const FORCE_PX := 160
const NEAR_PX := 60
const K: float = MapConst.TEXEL_K

#MS:208 town station: SITE.stationPlot exact, SITE.stnCity town side only, else either side (tol 1 then 3).
static func town(g: SettlementGrid, site: Dictionary, stn: Dictionary, _r: MapRng) -> Dictionary:
	var ov: Dictionary = overrides(site); var nat: int = nation_at(g, anchor(site))
	if stn.is_empty() or nat == 0: return {}
	var c: Vector2 = center(site, {}); var s: Vector2 = Vector2(float(stn.get("x", 0)), float(stn.get("z", 0)))
	var sp: Dictionary = {}; var plot: Dictionary = ov.get("stationPlot", {})
	if not plot.is_empty():
		sp = {"x0": float(ev(float(plot.get("x0", 0)))), "z0": float(ev(float(plot.get("z0", 0)))),
			"side": String(plot.get("side", "S")).to_lower()}
	elif bool(ov.get("stnCity", false)):
		for row: Vector2i in [Vector2i(1, OFF_PX), Vector2i(3, OFF_PX), Vector2i(4, OFF_PX + 4)]:
			sp = _fit(g, s, c, nat, row.x, row.y, "city")
			if not sp.is_empty(): break
	else:
		sp = _fit(g, s, c, nat, 1, OFF_PX, "")
		if sp.is_empty(): sp = _fit(g, s, c, nat, 3, OFF_PX, "")
	return {} if sp.is_empty() else _claim(g, sp)
#MS:136-145 findStn: SITE.stationAt, SITE.station forced to the nearest track point, else the first new town cell
#near rail and the track point nearest the centre within NEAR_PX of it. new_cells must be in row-major order.
static func find(g: SettlementGrid, site: Dictionary, new_cells: PackedInt32Array) -> Dictionary:
	var ov: Dictionary = overrides(site)
	if ov.get("station", null) is bool and not bool(ov["station"]): return {}
	var side: String = String((ov.get("stationPlot", {}) as Dictionary).get("side", "")).to_lower()
	var at: Array = ov.get("stationAt", [])
	if at.size() >= 2: return {"x": int(at[0]), "z": int(at[1]), "side": side}
	var c: Vector2 = center(site, {})
	var best: Vector4 = Vector4(-1, 0, 0, 0)
	if bool(ov.get("station", false)): best = _nearest(g, c, float(FORCE_PX), Vector2(-1, -1))
	for j: int in (new_cells if best.x < 0.0 else PackedInt32Array()):
		if g.occ[j] != 0 and g.rail_near(j):
			best = _nearest(g, c, 1e9, Vector2((j % SettlementGrid.RW) * 2, (j / SettlementGrid.RW) * 2)); break
	return {} if best.x < 0.0 else {"x": best.x, "z": best.y, "side": side}
#Track point nearest c within lim px (and within NEAR_PX of hit when hit.x >= 0); x = -1 when none.
static func _nearest(g: SettlementGrid, c: Vector2, lim: float, hit: Vector2) -> Vector4:
	var best: Vector4 = Vector4(-1, 0, 0, 0)
	for i: int in range(0, g.track.size() - 3, 4):
		var d: float = _dist(g, c, i)
		if d < lim and (hit.x < 0.0 or _dist(g, hit, i) < float(NEAR_PX)):
			lim = d; best = Vector4(g.track[i], g.track[i + 1], 0, 0)
	return best
#MS:108-120 standalone named station: track ladder, then a ring search <= 50 px, else the forced STN_SIDE plot.
static func standalone(g: SettlementGrid, ss: Dictionary, name: String, x: int, z: int) -> Dictionary:
	var so: Dictionary = (ss.get("stn_side", {}) as Dictionary).get(name, {})
	var south: bool = bool(so.get("south", false)); var force: bool = bool(so.get("force", false))
	var s2: Vector2 = Vector2(x + float(so.get("dx", 0)), z); var sp: Dictionary = {}
	for row: Vector2i in ([] if force else [Vector2i(0, OFF_PX), Vector2i(2, OFF_PX), Vector2i(2, OFF_PX + 4),
			Vector2i(3, OFF_PX + 8)]):
		sp = _fit(g, s2, Vector2(s2.x, z + 60 if south else z - 1), 0, row.x, row.y, "n" if south else "")
		if not sp.is_empty(): break
	var wd: Vector2 = size_of("s")
	for d: int in (range(4, 51, 2) if sp.is_empty() and not force else []):
		for dz: int in range(-d, d + 1, 2):
			for dx: int in range(-d, d + 1, 2):
				var x0: float = ev(x + dx - wd.x / 2.0); var z0: float = ev(z + dz - wd.y / 2.0)
				if maxi(absi(dx), absi(dz)) == d and sp.is_empty() and _fits(g, x0, z0, wd, 0, 3, true, false):
					sp = {"x0": x0, "z0": z0, "side": "s"}
	if sp.is_empty() and force:
		wd = size_of("n")
		for p: Vector4 in _track(g, s2, 40.0, true):
			for off: int in range(OFF_PX, OFF_PX + 11, 2):
				if sp.is_empty() and _fits(g, ev(p.x - wd.x / 2.0), ev(p.y + off), wd, 0, -1, false, false):
					sp = {"x0": float(ev(p.x - wd.x / 2.0)), "z0": float(ev(p.y + off)), "side": "n", "forced": true}
	if sp.is_empty(): return {}
	var b: Dictionary = _claim(g, sp); b["id"] = "stn_" + RegEx.create_from_string("\\W+").sub(name, "_", true)
	b["owner"] = 0; return b
static func kit_id(side: String) -> String:
	return "station_" + side
#Platform door point of a station Bld (MS:93), for the town street connector.
static func door(b: Dictionary) -> Vector2:
	var wd: Vector2 = size_of(String(b.get("dir", "s"))); var x0: float = float(b["x"]) - float(b["px"])
	var z0: float = float(b["z"]) - float(b["pb"])
	match String(b.get("dir", "s")):
		"s", "n":
			return Vector2(x0 + wd.x / 2.0, z0 - 2.0 if b["dir"] == "s" else z0 + wd.y + 2.0)
		_:
			return Vector2(x0 - 2.0 if b["dir"] == "e" else x0 + wd.x + 2.0, z0 + wd.y / 2.0)
static func size_of(side: String) -> Vector2:
	return (Vector2(KIT_W, KIT_D) if side == "s" or side == "n" else Vector2(KIT_D, KIT_W)) * K
static func overrides(site: Dictionary) -> Dictionary:
	var v: Variant = site.get("site", {}); return v if v is Dictionary else {}
#Layout anchor: SITE.at, else the site point.
static func anchor(site: Dictionary) -> Vector2:
	var at: Array = overrides(site).get("at", [])
	return Vector2(float(at[0]), float(at[1])) if at.size() >= 2 else Vector2(site.get("x", 0), site.get("z", 0))
#Plaza or core centre (MS ox, oz) when field or site carries "ox", "oz", else the anchor.
static func center(site: Dictionary, field: Dictionary) -> Vector2:
	if field.has("ox"): return Vector2(float(field["ox"]), float(field["oz"]))
	return Vector2(float(site["ox"]), float(site["oz"])) if site.has("ox") else anchor(site)
static func nation_at(g: SettlementGrid, c: Vector2) -> int:
	for d: int in range(0, 13, 2):
		for dz: int in range(-d, d + 1, 2):
			for dx: int in range(-d, d + 1, 2):
				var j: int = g.idx(int(c.x) + dx, int(c.y) + dz)
				if j >= 0 and g.nat[j] != 0: return g.nat[j]
	return 0
static func ev(v: float) -> int:
	return (int(MapRng.jround(v)) >> 1) << 1
static func bld(kit: String, x0: float, z0: float, wd: Vector2, gen: String, dir: String, low: bool,
		variant: int) -> Dictionary:
	return {"kit": kit, "x": int(MapRng.jround(x0 + wd.x / 2.0)), "z": int(MapRng.jround(z0 + wd.y)), "w": ev(wd.x),
		"d": ev(wd.y), "px": int(MapRng.jround(wd.x / 2.0)), "pb": int(MapRng.jround(wd.y)), "low": low, "nf": false,
		"dir": dir, "gen": gen, "variant": variant}
static func _claim(g: SettlementGrid, sp: Dictionary) -> Dictionary:
	var wd: Vector2 = size_of(sp["side"]); var x0: float = sp["x0"]; var z0: float = sp["z0"]
	g.mark(floori(x0), floori(z0), ceili(x0 + wd.x), ceili(z0 + wd.y), SettlementGrid.OCC_BLD)
	return bld("station", x0, z0, wd, "station", sp["side"], false, 0)
#MS:82-94 stationFit over the track points within 60 px of stn (every other point, nearest first).
static func _fit(g: SettlementGrid, stn: Vector2, c: Vector2, nat: int, tol: int, off: int, only: String) -> Dictionary:
	var pts: Array[Vector4] = _track(g, stn, 60.0, false)
	for i: int in range(0, pts.size(), 2):
		var p: Vector4 = pts[i]; var hor: bool = absf(p.z) >= absf(p.w)
		var sides: Array = (["s", "n"] if c.y < p.y else ["n", "s"]) if hor else (["e", "w"] if c.x < p.x else ["w", "e"])
		for side: String in ([sides[0]] if only == "city" else ([only] if only != "" and hor else sides)):
			var wd: Vector2 = size_of(side)
			var x0: float = ev(p.x - wd.x / 2.0) if hor else float(ev(p.x - off - wd.x) if side == "e" else ev(p.x + off))
			var z0: float = float(ev(p.y - off - wd.y) if side == "s" else ev(p.y + off)) if hor else ev(p.y - wd.y / 2.0)
			if _fits(g, x0, z0, wd, nat, tol, false, true): return {"x0": x0, "z0": z0, "side": side}
	return {}
#Footprint cells: dry0, off rail_hard, not a building (any_occ: nothing at all), one nation, level span <= tol.
static func _fits(g: SettlementGrid, x0: float, z0: float, wd: Vector2, nat: int, tol: int, any_occ: bool,
		use_nat: bool) -> bool:
	var n0: int = nat; var lo: int = 255; var hi: int = -1
	for cz: int in range(floori(z0 / 2.0), ceili((z0 + wd.y) / 2.0)):
		for cx: int in range(floori(x0 / 2.0), ceili((x0 + wd.x) / 2.0)):
			if cx < 0 or cz < 0 or cx >= SettlementGrid.RW or cz >= SettlementGrid.RH: return false
			var j: int = cz * SettlementGrid.RW + cx
			if g.dry0[j] == 0 or g.rail_hard(j) or g.occ[j] == SettlementGrid.OCC_BLD: return false
			if any_occ and g.occ[j] != 0: return false
			n0 = g.nat[j] if n0 == 0 else n0
			if use_nat and (n0 == 0 or g.nat[j] != n0): return false
			lo = mini(lo, g.lvl[j]); hi = maxi(hi, g.lvl[j])
	return tol < 0 or hi - lo <= tol
#Track points [x, z, ux, uz] in the box |d| < lim around c (circle and horizontal only when hor), nearest first.
static func _track(g: SettlementGrid, c: Vector2, lim: float, hor: bool) -> Array[Vector4]:
	var keys: Array[int] = []
	for i: int in range(0, g.track.size() - 3, 4):
		var dx: float = float(g.track[i]) - c.x; var dz: float = float(g.track[i + 1]) - c.y
		var dd: float = sqrt(dx * dx + dz * dz)
		if (not hor and absf(dx) < lim and absf(dz) < lim) or (hor and dd < lim and absf(g.track[i + 2]) >= absf(g.track[i + 3])):
			keys.append(i)
	keys.sort_custom(func(a: int, b: int) -> bool: return _cmp(g, c, a, b))
	var out: Array[Vector4] = []
	for i: int in keys:
		out.append(Vector4(g.track[i], g.track[i + 1], g.track[i + 2], g.track[i + 3]))
	return out
#Stable nearest-first order in float64: distance, then track index (JS Array.sort is stable).
static func _cmp(g: SettlementGrid, c: Vector2, i: int, k: int) -> bool:
	var a: float = _dist(g, c, i); var b: float = _dist(g, c, k)
	return a < b or (a == b and i < k)
static func _dist(g: SettlementGrid, c: Vector2, i: int) -> float:
	var dx: float = float(g.track[i]) - c.x; var dz: float = float(g.track[i + 1]) - c.y
	return sqrt(dx * dx + dz * dz)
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
			elif shore and not SettlementLots.land(g, j) and not SettlementLots.wet(g, j): return false
			elif shore and SettlementLots.land(g, j):
				hit += 1; lo = mini(lo, g.lvl[j]); hi = maxi(hi, g.lvl[j])
			elif not shore and SettlementLots.wet(g, j): hit += 1
	if not shore: return n > 0 and float(hit) / float(n) >= min_wet
	return n > 0 and float(hit) / float(n) >= 0.75 and hi - lo <= 1 and hi <= SettlementGrid.LVL_MIN + 2
