@tool
class_name RouteThin extends RefCounted

#MC trace rules 24-25 on trace state T: dead-end prune by simple-point removal, then run emission (MC:796-809).

const RUN_EXTEND: int = 4
const CENTRE_SNAP_CELLS: int = 5
const MAX_VISITS: int = 4000000
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const OFFS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]


#Thins the union of piece cells to its skeleton, leaf-eroded back to anchors; pieces split where cells went.
static func prune(t: Dictionary) -> int:
	var pieces: Array = t["pieces"]
	var anchors: PackedByteArray = t["anchors"]
	var u: PackedByteArray = PackedByteArray()
	u.resize(RW * RH)
	var q: PackedInt32Array = PackedInt32Array()
	for pc: Dictionary in pieces:
		var cells: PackedInt32Array = pc["cells"]
		for j: int in cells:
			if u[j] == 0:
				u[j] = 1
				q.append(j)
		if int(pc["head"]) >= 0:
			anchors[cells[0]] = 1
		if int(pc["tail"]) >= 0:
			anchors[cells[cells.size() - 1]] = 1
	var nodes: Array = t["nodes"]
	var node_cell: PackedInt32Array = t["node_cell"]
	for i: int in mini(nodes.size(), node_cell.size()):
		if node_cell[i] >= 0 and not String((nodes[i] as Dictionary)["name"]).begins_with("@"):
			anchors[node_cell[i]] = 1
	for owner: int in t["towns"] as Dictionary:
		for j: int in (t["towns"] as Dictionary)[owner] as PackedInt32Array:
			anchors[j] = 1
	q.sort()
	var qi: int = 0
	while qi < q.size() and qi < MAX_VISITS:
		var j: int = q[qi]
		qi += 1
		if u[j] == 0 or anchors[j] != 0:
			continue
		var o: Array[Vector2i] = _neighbours(u, j)
		if not _simple(o):
			continue
		u[j] = 0
		for d: Vector2i in o:
			q.append(j + d.y * RW + d.x)
	var cut: int = 0
	var out: Array = []
	for pc: Dictionary in pieces:
		var cells: PackedInt32Array = pc["cells"]
		var old: PackedByteArray = pc["old"]
		var seg: Dictionary = {}
		var sc: PackedInt32Array = PackedInt32Array()
		var so: PackedByteArray = PackedByteArray()
		for i: int in cells.size() + 1:
			if i < cells.size() and _kept(u, cells[i]):
				if seg.is_empty():
					seg = {"pair": pc["pair"], "head": -1, "head_end": 0, "tail": -1, "tail_end": 0}
					if i == 0:
						seg.merge({"head": pc["head"], "head_end": pc["head_end"]}, true)
				sc.append(cells[i])
				so.append(old[i])
				if i == cells.size() - 1:
					seg.merge({"tail": pc["tail"], "tail_end": pc["tail_end"]}, true)
				continue
			if i < cells.size():
				cut += 1
			if sc.size() > 1:
				seg["cells"] = sc
				seg["old"] = so
				out.append(seg)
			seg = {}
			sc = PackedInt32Array()
			so = PackedByteArray()
	t["pieces"] = out
	return cut


#Per piece, every stretch of cells no earlier path used, extended RUN_EXTEND cells into shared trail at each side.
static func runs(t: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var line: PackedByteArray = PackedByteArray()
	line.resize(RW * RH)
	for pc: Dictionary in t["pieces"] as Array:
		var cells: PackedInt32Array = pc["cells"]
		var old: PackedByteArray = pc["old"]
		var n: int = cells.size()
		var i: int = 0
		while i < n:
			if old[i] != 0:
				i += 1
				continue
			var e: int = i
			while e + 1 < n and old[e + 1] == 0:
				e += 1
			var a: int = maxi(0, i - RUN_EXTEND)
			var b: int = mini(n - 1, e + RUN_EXTEND)
			var run: PackedInt32Array = cells.slice(a, b + 1)
			if a < i:
				run[0] = _snap_line(line, run[0])
			if b > e:
				run[run.size() - 1] = _snap_line(line, run[run.size() - 1])
			var head: int = int(pc["head"]) if i == 0 else -1
			var tail: int = int(pc["tail"]) if e == n - 1 else -1
			var stub_a: PackedInt32Array = _stub(t, head, int(pc["head_end"]), run[0])
			var stub_b: PackedInt32Array = _stub(t, tail, int(pc["tail_end"]), run[run.size() - 1])
			stub_b.reverse()
			run = stub_a + run + stub_b
			for j: int in run:
				line[j] = 1
			out.append({"pair": pc["pair"], "cells": Array(run), "ja": a < i, "jb": b > e, "stub_a": stub_a.size(),
				"stub_b": stub_b.size(), "bridge_a": head, "bridge_b": tail, "dark": false})
			i = e + 1
	return out


#Occupied 8-neighbour offsets of j in raster order.
static func _neighbours(u: PackedByteArray, j: int) -> Array[Vector2i]:
	var o: Array[Vector2i] = []
	var x: int = j % RW
	var z: int = floori(j / float(RW))
	for d: Vector2i in OFFS:
		if x + d.x >= 0 and z + d.y >= 0 and x + d.x < RW and z + d.y < RH and u[j + d.y * RW + d.x] != 0:
			o.append(d)
	return o


#True when the occupied neighbours form one 8-connected group (removing the centre splits nothing).
static func _simple(o: Array[Vector2i]) -> bool:
	if o.size() <= 1:
		return true
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(o.size())
	seen[0] = 1
	var stack: PackedInt32Array = PackedInt32Array([0])
	var count: int = 1
	while not stack.is_empty():
		var a: Vector2i = o[stack[stack.size() - 1]]
		stack.resize(stack.size() - 1)
		for k: int in o.size():
			if seen[k] == 0 and absi(a.x - o[k].x) <= 1 and absi(a.y - o[k].y) <= 1:
				seen[k] = 1
				count += 1
				stack.append(k)
	return count == o.size()


#A piece cell survives the prune when any cell of its 3x3 block is still set.
static func _kept(u: PackedByteArray, j: int) -> bool:
	var x: int = j % RW
	var z: int = floori(j / float(RW))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if x + dx >= 0 and z + dz >= 0 and x + dx < RW and z + dz < RH and u[j + dz * RW + dx] != 0:
				return true
	return false


#Nearest cell an earlier run emitted within CENTRE_SNAP_CELLS (squared distance, raster order first), else j.
static func _snap_line(line: PackedByteArray, j: int) -> int:
	if line[j] != 0:
		return j
	var x: int = j % RW
	var z: int = floori(j / float(RW))
	var best: int = j
	var bd: int = 1 << 30
	for dz: int in range(-CENTRE_SNAP_CELLS, CENTRE_SNAP_CELLS + 1):
		for dx: int in range(-CENTRE_SNAP_CELLS, CENTRE_SNAP_CELLS + 1):
			var k: int = j + dz * RW + dx
			if x + dx < 0 or z + dz < 0 or x + dx >= RW or z + dz >= RH or line[k] == 0 or dx * dx + dz * dz >= bd:
				continue
			bd = dx * dx + dz * dz
			best = k
	return best


#Cells from the deck end of bridge k (end 0 = "a", 1 = "b") toward the approach cell, approach excluded.
static func _stub(t: Dictionary, k: int, end: int, approach: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if k < 0:
		return out
	var p: Array = (t["bridges"] as Array)[k]["a" if end == 0 else "b"]
	var e: Vector2 = Vector2(floorf(float(p[0]) / 2.0), floorf(float(p[1]) / 2.0))
	var c: Vector2 = Vector2(approach % RW, floori(approach / float(RW)))
	var steps: int = int(maxf(absf(c.x - e.x), absf(c.y - e.y)))
	for s: int in steps:
		var v: Vector2 = e.lerp(c, float(s) / steps).round()
		var j: int = clampi(int(v.y), 0, RH - 1) * RW + clampi(int(v.x), 0, RW - 1)
		if j != approach and (out.is_empty() or out[out.size() - 1] != j):
			out.append(j)
	return out
