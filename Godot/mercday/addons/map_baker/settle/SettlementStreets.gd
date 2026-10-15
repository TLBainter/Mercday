@tool
class_name SettlementStreets extends RefCounted

#Plaza, core ring road, main roads, alleys, station street and prune (C6; MS:186-221, 283-288).
#Street = {"pts": [x0, z0, x1, z1, ...], "dirs": heading per point, "main", "w", "ring", "cells": [j, point index,
#...], "used", "need", "parent": index in the site street list or -1, "pidx", "keep"}.
#field keys: dir, as, ax, az, rlim (tier radius), nbrs (filtered), ox, oz, nat, cut (cell -> true), grow.

const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]
const GAP := 16.0
const KEEP_RING := 1000000000

static func street(main: bool, w: int, ring_road: bool, parent: int, pidx: int) -> Dictionary:
	var pts: Array[int] = []
	var dirs: Array[int] = []
	var cells: Array[int] = []
	return {"pts": pts, "dirs": dirs, "main": main, "w": w, "ring": ring_road, "cells": cells, "used": -1, "need": -1,
		"parent": parent, "pidx": pidx, "keep": -1}

static func ev(v: float) -> int:
	return (int(MapRng.jround(v)) >> 1) << 1

static func hyp(dx: float, dz: float) -> float:
	return sqrt(dx * dx + dz * dz)

#MS:192 candidate order: square rings of radius d around (cx, cz), each point snapped to even px.
static func spiral_pts(cx: float, cz: float, max_d: int, step: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d: int in range(0, max_d + 1, step):
		for dz: int in range(-d, d + 1, step):
			for dx: int in range(-d, d + 1, step):
				if maxi(absi(dx), absi(dz)) == d:
					out.append(Vector2i(ev(cx + dx), ev(cz + dz)))
	return out

static func away(field: Dictionary, dx: float, dz: float) -> float:
	var dd: float = hyp(dx, dz)
	return 0.0 if dd == 0.0 else (dx * float(field["ax"]) + dz * float(field["az"])) / dd * float(field["as"])

static func inside(field: Dictionary, x: float, z: float) -> bool:
	var ox: float = field["ox"]
	var oz: float = field["oz"]
	var d0: float = hyp(x - ox, z - oz)
	if d0 > float(field["rlim"]) * (1.0 + 0.6 * away(field, x - ox, z - oz)):
		return false
	for n: Vector2 in field["nbrs"] as PackedVector2Array:
		if hyp(x - n.x, z - n.y) - d0 < GAP:
			return false
	return true

#JS land(): static dry land of the site nation; occupancy is tested separately.
static func land(g: SettlementGrid, j: int, nat: int) -> bool:
	return j >= 0 and g.dry_land(j) and g.nat[j] == nat

#Only occ 1 (buildings, forts, temples, landmarks) blocks roads; occ 3 cells take streets, as MS:171.
static func blocked(g: SettlementGrid, j: int, _field: Dictionary) -> bool:
	return g.occ[j] == SettlementGrid.OCC_BLD

static func road_cell(g: SettlementGrid, x: int, z: int, field: Dictionary, code: int, rd: Dictionary) -> bool:
	var j: int = g.idx(x, z)
	if not land(g, j, int(field["nat"])) or blocked(g, j, field):
		return false
	if not rd.is_empty() and g.occ[j] != SettlementGrid.OCC_STREET:
		(rd["cells"] as Array[int]).append_array([j, (rd["pts"] as Array[int]).size() >> 1])
	g.occ[j] = SettlementGrid.OCC_STREET
	g.paint[j] = code
	return true

#Returns [centre, top-left, size] in image px, or [] when no spot fits (MS:203-204).
static func plaza(g: SettlementGrid, site: Dictionary, tier: Dictionary, code: int, _r: MapRng) -> Array[Vector2i]:
	var pl: int = int(tier.get("plaza", 3)) * 2
	pl = 6 if pl == 0 else pl
	var max_d: int = int(MapRng.jround(40.0 * float(tier.get("grow", 1.0))))
	for p: Vector2i in spiral_pts(float(site["x"]), float(site["z"]), max_d, 2):
		if g.rect_ok(p.x - pl, p.y - pl, p.x + pl + 2, p.y + pl + 2, int(site["nat"]), 1, 1):
			g.mark(p.x - pl, p.y - pl, p.x + pl + 2, p.y + pl + 2, SettlementGrid.OCC_STREET)
			g.set_paint(p.x - pl, p.y - pl, p.x + pl + 2, p.y + pl + 2, code)
			return [p, Vector2i(p.x - pl, p.y - pl), Vector2i(pl * 2 + 2, pl * 2 + 2)]
	return []

#Ring road around the capital core (MS:199-201); "sides" holds the four streets in MS order bot, lef, rig, top.
static func ring(g: SettlementGrid, rect: Rect2i, code: int) -> Dictionary:
	var c: Vector2i = rect.get_center()
	var f: Dictionary = {"nat": int(g.nat[maxi(0, g.idx(c.x, c.y))]), "cut": {}}
	var sides: Array[Dictionary] = []
	for k: int in 4:
		var hor: bool = k == 0 or k == 3
		var fixed: int = [rect.end.y, rect.position.x, rect.end.x, rect.position.y][k]
		var sd: Dictionary = street(true, 2, true, -1, -1)
		for v: int in range(rect.position.x if hor else rect.position.y, (rect.end.x if hor else rect.end.y) + 1, 2):
			var x: int = v if hor else fixed
			var z: int = fixed if hor else v
			if road_cell(g, x, z, f, code, {}):
				(sd["pts"] as Array[int]).append_array([x, z])
				(sd["dirs"] as Array[int]).append(1 if hor else 0)
		sides.append(sd)
	return {"w": 2, "ring": true, "pts": [], "sides": sides}

#MS:186-191; returns the street, or {} when it had <= 2 points (its new cells are erased).
static func trace(g: SettlementGrid, sx: float, sz: float, d0: int, len_px: float, main: bool, parent: int,
		pidx: int, tier: Dictionary, field: Dictionary, code: int, r: MapRng) -> Dictionary:
	var rd: Dictionary = street(main, 4 if main else 2, false, parent, pidx)
	var pts: Array[int] = rd["pts"]
	var d: int = d0
	var lt: int = 0
	var pl: int = -1
	var x: int = ev(sx)
	var z: int = ev(sz)
	var s: int = 0
	while float(s) < len_px / 2.0:
		var j: int = g.idx(x, z)
		if not land(g, j, int(field["nat"])) or blocked(g, j, field) or not inside(field, x, z):
			break
		if pl >= 0 and absi(g.lvl[j] - pl) > 1:
			break
		pl = g.lvl[j]
		road_cell(g, x, z, field, code, rd)
		if main:
			road_cell(g, x + (2 if DIRS[d].x == 0 else 0), z + (2 if DIRS[d].y == 0 else 0), field, code, rd)
		pts.append_array([x, z])
		(rd["dirs"] as Array[int]).append(d)
		x += DIRS[d].x * 2
		z += DIRS[d].y * 2
		if s - lt > 4 and r.next() < float(tier["turn"]):
			var l1: int = (d + 1) % 4
			var l3: int = (d + 3) % 4
			var b1: bool = away(field, DIRS[l1].x, DIRS[l1].y) >= away(field, DIRS[l3].x, DIRS[l3].y)
			d = l1 if (r.next() < 0.75) == b1 else l3
			lt = s
		s += 1
	if pts.size() > 4:
		return rd
	var cells: Array[int] = rd["cells"]
	for k: int in range(0, cells.size(), 2):
		g.occ[cells[k]] = SettlementGrid.OCC_FREE
		g.paint[cells[k]] = 0
	return {}

static func rr(r: MapRng, ab: Array) -> float:
	return float(ab[0]) + r.next() * (float(ab[1]) - float(ab[0]))

static func ri(r: MapRng, ab: Array) -> int:
	return floori(float(ab[0]) + r.next() * (float(ab[1]) + 1.0 - float(ab[0])))

#starts: [x, z, d] each (MS:216).
static func mains(g: SettlementGrid, _site: Dictionary, tier: Dictionary, starts: Array, field: Dictionary,
		code: int, r: MapRng) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for st: Array in starts:
		var d: int = int(st[2])
		var len_px: float = rr(r, tier["roadLen"]) * (1.0 + 0.5 * away(field, DIRS[d].x, DIRS[d].y))
		var rd: Dictionary = trace(g, float(st[0]), float(st[1]), d, len_px, true, -1, -1, tier, field, code, r)
		if not rd.is_empty():
			out.append(rd)
	return out

#MS:219-221; parent indices count mains_in first, then the returned alleys in order.
static func alleys(g: SettlementGrid, _site: Dictionary, tier: Dictionary, mains_in: Array[Dictionary],
		field: Dictionary, code: int, r: MapRng) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	_branch(g, mains_in, 0, float(tier["branchP"][0]), 1.0, tier, field, code, r, made)
	var lvl2: Array[Dictionary] = made.duplicate()
	_branch(g, lvl2, mains_in.size(), float(tier["branchP"][1]), 0.6, tier, field, code, r, made)
	return made

static func _branch(g: SettlementGrid, list: Array[Dictionary], base: int, p: float, len_k: float, tier: Dictionary,
		field: Dictionary, code: int, r: MapRng, made: Array[Dictionary]) -> void:
	for k: int in list.size():
		var rd: Dictionary = list[k]
		var pts: Array[int] = rd["pts"]
		var nxt: float = ri(r, tier["branchEvery"]) / 2.0
		for i: int in pts.size() >> 1:
			if float(i) < nxt:
				continue
			nxt = i + ri(r, tier["branchEvery"]) / 2.0
			for sd: int in [1, 3]:
				if r.next() < p:
					var nd: int = (int(rd["dirs"][i]) + sd) % 4
					var off: int = int(rd["w"]) if nd <= 1 else 2
					var al: Dictionary = trace(g, pts[i * 2] + DIRS[nd].x * off, pts[i * 2 + 1] + DIRS[nd].y * off, nd,
						rr(r, tier["branchLen"]) * len_k, false, base + k, i, tier, field, code, r)
					if not al.is_empty():
						made.append(al)

#MS:210-215: BFS over own dry land to the nearest street cell; from is snapped to even px.
static func connect_street(g: SettlementGrid, from: Vector2i, _to_any: Array[Dictionary], max_px: int, code: int) -> Dictionary:
	var s: int = g.idx(ev(from.x), ev(from.y))
	if s < 0 or not land(g, s, g.nat[s]) or g.occ[s] != 0:
		return {}
	var nat: int = g.nat[s]
	var rw: int = SettlementGrid.RW
	var prev: Dictionary = {s: -1}
	var dep: Dictionary = {s: 0}
	var q: Array[int] = [s]
	var hit: int = -1
	var h: int = 0
	while h < q.size() and hit < 0:
		var j: int = q[h]
		h += 1
		if int(dep[j]) >= max_px >> 1:
			continue
		for n: int in [j + rw, j + 1, j - rw, j - 1]:
			if n < 0 or n >= rw * SettlementGrid.RH or prev.has(n) or not land(g, n, nat) \
					or g.occ[n] == SettlementGrid.OCC_BLD:
				continue
			prev[n] = j
			dep[n] = int(dep[j]) + 1
			if g.occ[n] == SettlementGrid.OCC_STREET:
				hit = n
				break
			q.append(n)
	if hit < 0:
		return {}
	var path: Array[int] = []
	var k: int = prev[hit]
	while k >= 0:
		path.push_front(k)
		k = prev[k]
	var rd: Dictionary = street(true, 2, true, -1, -1)
	for i: int in path.size():
		var c: int = path[i]
		var dd: int = (path[i + 1] if i + 1 < path.size() else hit) - c
		g.occ[c] = SettlementGrid.OCC_STREET
		g.paint[c] = code
		(rd["pts"] as Array[int]).append_array([(c % rw) * 2, floori(float(c) / rw) * 2])
		(rd["dirs"] as Array[int]).append(0 if dd == rw else (1 if dd == 1 else (2 if dd == -rw else 3)))
	return rd

#MS:285-286, children first; sets "keep" on every street and returns the kept ones. Cell clearing is the caller's.
static func prune(streets: Array[Dictionary], used: PackedInt32Array) -> Array[Dictionary]:
	for k: int in range(streets.size() - 1, -1, -1):
		var rd: Dictionary = streets[k]
		var u: int = used[k] if k < used.size() else -1
		rd["keep"] = KEEP_RING if rd["ring"] else maxi(u + 1 if u >= 0 else -1, int(rd["need"]))
		var par: int = int(rd["parent"])
		if int(rd["keep"]) >= 0 and par >= 0:
			streets[par]["need"] = maxi(int(streets[par]["need"]), int(rd["pidx"]))
	var out: Array[Dictionary] = []
	for rd: Dictionary in streets:
		if int(rd["keep"]) >= 0:
			out.append(rd)
	return out
