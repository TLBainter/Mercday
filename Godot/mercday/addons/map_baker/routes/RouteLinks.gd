@tool
class_name RouteLinks extends RefCounted

#MC trace rules 19-22 on trace state T: pieces split at bridge jumps, unused bridges, orphans, detours (MC:704-749).

const ORPHAN_PASSES: int = 3
const HUB_CELLS: int = 2
const DETOUR_MIN: int = 14
const DETOUR_MAX: int = 140
const DETOUR_STEP: int = 2
const DETOUR_RATIO: float = 3.0
const DETOUR_KEEP: float = 1.7
const DETOUR_PAD: int = 6
const DETOUR_SECTORS: int = 8
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const DX: Array[int] = [1, -1, 0, 0, 1, 1, -1, -1]
const DZ: Array[int] = [0, 0, 1, -1, 1, -1, 1, -1]
const CAPS: Dictionary = {"streets": RouteSearch.PROBE_EXPANSIONS, "net": RouteSearch.LINK_EXPANSIONS}
const UNION_DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]

#Each end of a bridge no path crossed links to a town street (probe cap) or else the network, skipping that bridge.
static func unused_bridges(t: Dictionary) -> int:
	var quads: PackedInt32Array = t["edges"]
	var made: int = 0
	for q: int in range(0, quads.size(), 4):
		var k: int = quads[q + 3]
		if (t["bridge_used"] as PackedByteArray)[k] != 0:
			continue
		for e: int in 2:
			var c: int = quads[q + e]
			var path: PackedInt32Array = PackedInt32Array()
			for key: String in ["streets", "net"]:
				var mask: PackedByteArray = t[key]
				var keep: int = mask[c]
				mask[c] = 0
				path = _search(t, PackedInt32Array([c]), -1, mask, CAPS[key], k)
				mask[c] = keep
				if not path.is_empty():
					break
			if not path.is_empty():
				_add(t, path, -1, k, _end_of(t, q, e))
				made += 1
	return made

#Towns whose trail hub shares no component with another town get one path into a component holding >= 2 towns.
static func orphans(t: Dictionary) -> int:
	var used: PackedByteArray = t["used"]
	var occ: PackedByteArray = t["occ"]
	var towns: Dictionary = t["towns"]
	var mask: PackedByteArray = t["mask"]
	var quads: PackedInt32Array = t["edges"]
	var par: PackedInt32Array = PackedInt32Array()
	par.resize(RW * RH)
	var made: int = 0
	for pass_i: int in ORPHAN_PASSES:
		var list: PackedInt32Array = PackedInt32Array()
		par.fill(-1)
		for j: int in used.size():
			if used[j] != 0 and occ[j] != SettlementGrid.OCC_STREET:
				list.append(j)
				par[j] = j
		for k: int in list:
			for d: Vector2i in UNION_DIRS:
				if k % RW + d.x >= 0 and k % RW + d.x < RW and k + d.y * RW + d.x < par.size():
					_union(par, k, k + d.y * RW + d.x)
		for q: int in range(0, quads.size(), 4):
			_union(par, _near1(par, quads[q]), _near1(par, quads[q + 1]))
		var hub: Dictionary = {}
		var cnt: Dictionary = {}
		var main: int = -1
		for owner: int in towns:
			var r: int = -1
			for k0: int in towns[owner] as PackedInt32Array:
				for dz: int in range(-HUB_CELLS, HUB_CELLS + 1):
					for dx: int in range(-HUB_CELLS, HUB_CELLS + 1):
						var k: int = k0 + dz * RW + dx
						if k >= 0 and k < par.size() and par[k] >= 0:
							r = k if r < 0 else r
							_union(par, r, k)
			hub[owner] = r
		for owner: int in towns:
			if int(hub[owner]) >= 0:
				cnt[_root(par, hub[owner])] = int(cnt.get(_root(par, hub[owner]), 0)) + 1
		for q0: int in cnt:
			main = q0 if main < 0 or int(cnt[q0]) > int(cnt[main]) else main
		var start: int = made
		for owner: int in towns:
			var tc: PackedInt32Array = towns[owner]
			var root: int = _root(par, hub[owner]) if int(hub[owner]) >= 0 else -1
			if (t["no_auto"] as PackedInt32Array).has(owner) or tc.is_empty() or (root >= 0 and int(cnt[root]) > 1):
				continue
			var marked: PackedInt32Array = PackedInt32Array()
			for k: int in list:
				var rk: int = _root(par, k)
				if (main < 0 or rk == main or int(cnt.get(rk, 0)) > 1) and rk != root:
					mask[k] = 1
					marked.append(k)
			var path: PackedInt32Array = _search(t, tc, -1, mask, RouteSearch.MAX_EXPANSIONS, -1)
			for k: int in marked:
				mask[k] = 0
			if not path.is_empty():
				_add(t, path, -1, -1, 0)
				made += 1
			elif pass_i == ORPHAN_PASSES - 1:
				(t["orphan_fail"] as Array).append(owner)
		if made == start:
			break
	return made

#Per town one shortcut to the nearest far trail cell per sector whose network distance > DETOUR_RATIO x straight.
static func detours(t: Dictionary) -> int:
	var used: PackedByteArray = t["used"]
	var net: PackedByteArray = t["net"]
	var towns: Dictionary = t["towns"]
	var mask: PackedByteArray = t["mask"]
	var nd: PackedInt32Array = t["nd"]
	var made: int = 0
	for owner: int in towns:
		var tc: PackedInt32Array = towns[owner]
		if (t["no_auto"] as PackedInt32Array).has(owner) or tc.is_empty():
			continue
		var q: PackedInt32Array = tc.duplicate()
		var sum: Vector2i = Vector2i.ZERO
		for j: int in tc:
			nd[j] = 0
			sum += Vector2i(j % RW, floori(j / float(RW)))
		var h: int = 0
		while h < q.size():
			var j: int = q[h]
			h += 1
			for k: int in 8 if nd[j] < ceili(DETOUR_MAX * DETOUR_RATIO) else 0:
				var n: int = j + DX[k] + DZ[k] * RW
				if j % RW + DX[k] >= 0 and j % RW + DX[k] < RW and n >= 0 and n < nd.size() and nd[n] < 0 and net[n] != 0:
					nd[n] = nd[j] + 1
					q.append(n)
		var cx: int = int(MapRng.jround(float(sum.x) / tc.size()))
		var cz: int = int(MapRng.jround(float(sum.y) / tc.size()))
		var best: Array = [null, null, null, null, null, null, null, null]
		for dz: int in range(-DETOUR_MAX, DETOUR_MAX + 1, DETOUR_STEP):
			for dx: int in range(-DETOUR_MAX, DETOUR_MAX + 1, DETOUR_STEP):
				var r: float = sqrt(float(dx * dx + dz * dz))
				var n: int = (cz + dz) * RW + cx + dx
				if r < DETOUR_MIN or r > DETOUR_MAX or cx + dx < 0 or cz + dz < 0 or cx + dx >= RW or cz + dz >= RH:
					continue
				if used[n] == 0 or (t["owner"] as PackedByteArray)[n] != 0 or (nd[n] >= 0 and nd[n] <= DETOUR_RATIO * r):
					continue
				var sc: int = int(floor((atan2(float(dz), float(dx)) + PI) / (PI / 4.0))) % DETOUR_SECTORS
				if best[sc] == null or r < float((best[sc] as Array)[0]):
					best[sc] = [r, n, sc]
		nd.fill(-1)
		var cands: Array = best.filter(func(b: Variant) -> bool: return b != null)
		cands.sort_custom(func(u: Array, v: Array) -> bool: return u[0] < v[0] or (u[0] == v[0] and u[2] < v[2]))
		for c: Array in cands:
			mask[c[1]] = 1
			var path: PackedInt32Array = _search(t, tc, c[1], mask, RouteSearch.LINK_EXPANSIONS, -1)
			mask[c[1]] = 0
			if not path.is_empty() and path.size() <= DETOUR_KEEP * float(c[0]) + DETOUR_PAD:
				_add(t, path, -1, -1, 0)
				made += 1
				break
	return made

#Appends cells to T.pieces split at bridge jumps (tail stub before, head stub after) and marks them used.
static func add_run(t: Dictionary, cells: PackedInt32Array, pair: int) -> void:
	_add(t, cells, pair, -1, 0)

#Piece = {"pair", "cells", "old" (used before this path), "head"/"tail" (bridge index or -1), "head_end"/"tail_end"}.
static func _add(t: Dictionary, cells: PackedInt32Array, pair: int, head_k: int, head_end: int) -> void:
	if cells.is_empty():
		return
	var used: PackedByteArray = t["used"]
	var jp: Dictionary = _jumps(t)
	var cur: Dictionary = {"pair": pair, "head": head_k, "head_end": head_end, "tail": -1, "tail_end": 0}
	var pc: PackedInt32Array = PackedInt32Array([cells[0]])
	var po: PackedByteArray = PackedByteArray([used[cells[0]]])
	for i: int in range(1, cells.size()):
		var a: int = cells[i - 1]
		var b: int = cells[i]
		var hit: Array = []
		if absi(b % RW - a % RW) > 1 or absi(floori(b / float(RW)) - floori(a / float(RW))) > 1:
			for e: Array in jp.get(a, []) as Array:
				hit = e if e[0] == b and hit.is_empty() else hit
		if hit.is_empty():
			pc.append(b)
			po.append(used[b])
			continue
		t["bridge_used"][hit[1]] = 1
		cur.merge({"tail": hit[1], "tail_end": hit[2], "cells": pc, "old": po}, true)
		(t["pieces"] as Array).append(cur)
		cur = {"pair": pair, "head": hit[1], "head_end": 1 - int(hit[2]), "tail": -1, "tail_end": 0}
		pc = PackedInt32Array([b])
		po = PackedByteArray([used[b]])
	cur.merge({"cells": pc, "old": po}, true)
	(t["pieces"] as Array).append(cur)
	for j: int in cells:
		used[j] = 1
		t["net"][j] = 1

static func _jumps(t: Dictionary) -> Dictionary:
	if not t.has("jp"):
		var jp: Dictionary = {}
		var quads: PackedInt32Array = t["edges"]
		for q: int in range(0, quads.size(), 4):
			for e: int in 2:
				jp[quads[q + e]] = (jp.get(quads[q + e], []) as Array) + [[quads[q + 1 - e], quads[q + 3], _end_of(t, q, e)]]
		t["jp"] = jp
	return t["jp"]

static func _end_of(t: Dictionary, q: int, e: int) -> int:
	var c: int = (t["edges"] as PackedInt32Array)[q + e]
	var br: Dictionary = (t["bridges"] as Array)[(t["edges"] as PackedInt32Array)[q + 3]]
	var p: Vector2 = Vector2(c % RW * 2 + 1, floori(c / float(RW)) * 2 + 1)
	var pa: Vector2 = Vector2(float(br["a"][0]), float(br["a"][1])) - p
	return 0 if pa.length_squared() <= p.distance_squared_to(Vector2(float(br["b"][0]), float(br["b"][1]))) else 1

static func _search(t: Dictionary, src: PackedInt32Array, g: int, gm: PackedByteArray, cap: int, sk: int) -> PackedInt32Array:
	var s: RouteSearch = t["search"]
	s.max_expansions = cap
	var path: PackedInt32Array = s.find(src, g, gm, t["used"], sk)
	s.max_expansions = RouteSearch.MAX_EXPANSIONS
	return path

static func _root(par: PackedInt32Array, a: int) -> int:
	while par[a] != a:
		par[a] = par[par[a]]
		a = par[a]
	return a

static func _union(par: PackedInt32Array, a: int, b: int) -> void:
	if a >= 0 and b >= 0 and par[a] >= 0 and par[b] >= 0 and _root(par, a) != _root(par, b):
		par[_root(par, a)] = _root(par, b)

static func _near1(par: PackedInt32Array, c0: int) -> int:
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var k: int = c0 + dz * RW + dx
			if c0 % RW + dx >= 0 and c0 % RW + dx < RW and k >= 0 and k < par.size() and par[k] >= 0:
				return k
	return -1
