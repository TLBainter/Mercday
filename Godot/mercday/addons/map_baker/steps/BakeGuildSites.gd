@tool
class_name BakeGuildSites extends MapBakeStep

#Building areas for the guild hall: per legal nation, reserve origins on a lattice that pass the ground test, grouped
#into 8-connected clusters; the 5 largest clusters at least ZSEP_PX apart become areas. Every block of a candidate holds
#one block_lift group. A nation with no strict candidate falls down a ladder: ignore steepness, then roads and trails,
#then the border margin on a finer lattice.
#guild_mask marks, per 2 px block, the cells around the reserve centre of every candidate of a kept area.

const STAGE := 6
const ZS: int = 4
const ZS_FINE: int = 2
const ZSEP_PX: float = 260.0
const MAX_AREAS: int = 5
const MAX_ORIGINS: int = 400
const FLAG_MARGIN: int = 16
const MODE_STRICT: int = 0
const MODE_NO_ROAD: int = 1
const MODE_FINE: int = 2
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y


func _init() -> void:
	inputs = PackedStringArray(["block_level", "block_nation", "block_lift", "river_mask", "rail_mask", "settle_owner",
		"trail_mask"])
	optional = PackedStringArray(["settle_level", "route_level"])
	outputs = PackedStringArray(["guild_sites", "guild_mask"])


func run(ctx: MapBakeContext) -> bool:
	var imgs: Dictionary = {}
	for key: String in ["block_nation", "block_lift", "river_mask", "rail_mask", "settle_owner", "trail_mask"]:
		var img: Image = ctx.get_image(key)
		if img == null or img.get_width() != RW or img.get_height() != RH:
			return ctx.fail("BakeGuildSites: %s missing or not %dx%d" % [key, RW, RH])
		imgs[key] = SettlementGrid.bytes_of(img)
	var level: PackedByteArray = RouteLand.levels(ctx, true)
	if level.size() != RW * RH:
		return ctx.fail("BakeGuildSites: block_level missing")
	var layers: Dictionary = GuildSiteCheck.make_layers(level, imgs["block_nation"], imgs["river_mask"],
		imgs["rail_mask"], imgs["settle_owner"], imgs["trail_mask"], RW, RH, imgs["block_lift"])
	var bounds: Dictionary = _nation_bounds(layers["nation"])
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(RW * RH)
	var rows: Array = []
	var t0: int = Time.get_ticks_msec()
	for short_name: String in GuildSites.DIFFICULTY:
		var nation: int = GuildSites.nation_id(short_name)
		if not bounds.has(nation):
			ctx.log("BakeGuildSites: %s has no cells" % short_name)
			continue
		var found: Array[Dictionary] = _areas_for(layers, nation, bounds[nation] as Rect2i)
		ctx.log("BakeGuildSites: %s %d areas, rung %d" % [short_name, found.size(),
			int(found[0]["rung"]) if not found.is_empty() else -1])
		for a: Dictionary in found:
			_stamp(mask, a)
			rows.append(_row(a))
	ctx.put_json("guild_sites", {"version": 1, "reserve": [GuildSiteCheck.RESERVE_PX.x, GuildSiteCheck.RESERVE_PX.y],
		"areas": rows})
	ctx.put_image("guild_mask", Image.create_from_data(RW, RH, false, Image.FORMAT_R8, mask), true)
	ctx.log("BakeGuildSites: %d areas in %d ms" % [rows.size(), Time.get_ticks_msec() - t0])
	return not ctx.failed


#Cell bounding box per nation id present in the nation layer.
static func _nation_bounds(nat: PackedByteArray) -> Dictionary:
	var lo: Dictionary = {}
	var hi: Dictionary = {}
	for y: int in RH:
		var row: int = y * RW
		for x: int in RW:
			var n: int = nat[row + x] & GuildSiteCheck.NATION_MASK
			if n == 0:
				continue
			if not lo.has(n):
				lo[n] = Vector2i(x, y)
				hi[n] = Vector2i(x, y)
				continue
			var a: Vector2i = lo[n]
			var b: Vector2i = hi[n]
			if x < a.x:
				a.x = x
			if y < a.y:
				a.y = y
			if x > b.x:
				b.x = x
			b.y = y
			lo[n] = a
			hi[n] = b
	var out: Dictionary = {}
	for n: int in lo:
		var a: Vector2i = lo[n]
		var b: Vector2i = hi[n]
		out[n] = Rect2i(a.x, a.y, b.x - a.x + 1, b.y - a.y + 1)
	return out


#Lift classes of the cells of nation inside bb, ascending.
static func _groups(layers: Dictionary, nation: int, bb: Rect2i) -> PackedInt32Array:
	var nat: PackedByteArray = layers["nation"]
	var lift: PackedByteArray = layers["lift"]
	var seen: Dictionary = {}
	for y: int in range(bb.position.y, bb.end.y):
		var row: int = y * RW
		for x: int in range(bb.position.x, bb.end.x):
			if (nat[row + x] & GuildSiteCheck.NATION_MASK) == nation:
				seen[BakeLiftGroups.lift_class(lift[row + x])] = true
	var out: PackedInt32Array = PackedInt32Array(seen.keys())
	out.sort()
	return out


#Cell codes inside bb for reserves of lift group, with the border margin flag on cells that touch another nation or the
#map edge.
static func _codes(layers: Dictionary, nation: int, group: int, bb: Rect2i) -> PackedByteArray:
	var nat: PackedByteArray = layers["nation"]
	var lift: PackedByteArray = layers["lift"]
	var lv: PackedByteArray = layers["level"]
	var river: PackedByteArray = layers["river"]
	var town: PackedByteArray = layers["town"]
	var rail: PackedByteArray = layers["rail"]
	var trail: PackedByteArray = layers["trail"]
	var out: PackedByteArray = PackedByteArray()
	out.resize(bb.size.x * bb.size.y)
	for y: int in bb.size.y:
		var gy: int = bb.position.y + y
		for x: int in bb.size.x:
			var gx: int = bb.position.x + x
			var i: int = gy * RW + gx
			var c: int = GuildSiteCheck.cell_code(lv, river, town, rail, trail, nat, i, nation, lift, group)
			if c == GuildSiteCheck.CODE_OK or c == GuildSiteCheck.CODE_ROAD:
				if _touches_other(nat, gx, gy, nation):
					c |= FLAG_MARGIN
			out[y * bb.size.x + x] = c
	return out


static func _touches_other(nat: PackedByteArray, gx: int, gy: int, nation: int) -> bool:
	if gx == 0 or gy == 0 or gx == RW - 1 or gy == RH - 1:
		return true
	for dy: int in range(-1, 2):
		var row: int = (gy + dy) * RW + gx
		for dx: int in range(-1, 2):
			if (nat[row + dx] & GuildSiteCheck.NATION_MASK) != nation:
				return true
	return false


static func _blocked(mode: int, v: int) -> bool:
	var code: int = v & 15
	var margin: bool = (v & FLAG_MARGIN) != 0
	var hard: bool = code != 0 and code != GuildSiteCheck.CODE_ROAD
	match mode:
		MODE_STRICT:
			return code != 0 or margin
		MODE_NO_ROAD:
			return hard or margin
	return hard


#Summed area table of blocked cells under mode; (bw + 1) * (bh + 1) ints.
static func _table(codes: PackedByteArray, bw: int, bh: int, mode: int) -> PackedInt32Array:
	var lut: PackedByteArray = PackedByteArray()
	lut.resize(32)
	for v: int in 32:
		lut[v] = 1 if _blocked(mode, v) else 0
	var sw: int = bw + 1
	var sum: PackedInt32Array = PackedInt32Array()
	sum.resize(sw * (bh + 1))
	for y: int in bh:
		var run: int = 0
		var row: int = y * bw
		var above: int = y * sw
		var cur: int = (y + 1) * sw
		for x: int in bw:
			run += lut[codes[row + x]]
			sum[cur + x + 1] = sum[above + x + 1] + run
	return sum


#Lattice origins (cell coordinates inside bb) whose whole reserve holds no blocked cell under one of the code sets.
static func _candidates_any(code_sets: Array[PackedByteArray], bb: Rect2i, mode: int, stride: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for codes: PackedByteArray in code_sets:
		out.append_array(_candidates(codes, bb, mode, stride))
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


static func _candidates(codes: PackedByteArray, bb: Rect2i, mode: int, stride: int) -> Array[Vector2i]:
	var bw: int = bb.size.x
	var bh: int = bb.size.y
	var sum: PackedInt32Array = _table(codes, bw, bh, mode)
	var sw: int = bw + 1
	var rect: Rect2i = GuildSiteCheck.cell_rect(Vector2i.ZERO)
	var rw: int = rect.size.x
	var rh: int = rect.size.y
	var out: Array[Vector2i] = []
	for y: int in range(0, bh - rh + 1, stride):
		for x: int in range(0, bw - rw + 1, stride):
			var n: int = sum[(y + rh) * sw + x + rw] - sum[y * sw + x + rw] - sum[(y + rh) * sw + x] + sum[y * sw + x]
			if n == 0:
				out.append(Vector2i(x, y))
	return out


func _areas_for(layers: Dictionary, nation: int, bb: Rect2i) -> Array[Dictionary]:
	var codes: Array[PackedByteArray] = []
	for group: int in _groups(layers, nation, bb):
		codes.append(_codes(layers, nation, group, bb))
	var rung: int = 0
	var stride: int = ZS
	var found: Array[Vector2i] = _candidates_any(codes, bb, MODE_STRICT, ZS)
	var flat: Array[Vector2i] = []
	for p: Vector2i in found:
		var at: Rect2i = GuildSiteCheck.cell_rect(Vector2i.ZERO)
		at.position = bb.position + p
		if GuildSiteCheck.steps_off(layers["level"], RW, at) <= GuildSiteCheck.MAX_STEPS:
			flat.append(p)
	if not flat.is_empty():
		found = flat
	elif not found.is_empty():
		rung = 1
	else:
		rung = 2
		found = _candidates_any(codes, bb, MODE_NO_ROAD, ZS)
		if found.is_empty():
			rung = 3
			stride = ZS_FINE
			found = _candidates_any(codes, bb, MODE_FINE, ZS_FINE)
	return _clusters(found, bb, stride, rung, nation)


#The MAX_AREAS largest 8-connected lattice clusters at least ZSEP_PX apart, as area dictionaries in cell coordinates.
func _clusters(points: Array[Vector2i], bb: Rect2i, stride: int, rung: int, nation: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if points.is_empty():
		return out
	var lw: int = bb.size.x / stride + 1
	var lh: int = bb.size.y / stride + 1
	var grid: PackedByteArray = PackedByteArray()
	grid.resize(lw * lh)
	for p: Vector2i in points:
		grid[(p.y / stride) * lw + p.x / stride] = 1
	var clusters: Array[Array] = []
	for p: Vector2i in points:
		var start: int = (p.y / stride) * lw + p.x / stride
		if grid[start] != 1:
			continue
		var members: Array[Vector2i] = []
		var stack: PackedInt32Array = PackedInt32Array([start])
		grid[start] = 2
		while not stack.is_empty():
			var at: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var ax: int = at % lw
			var ay: int = at / lw
			members.append(Vector2i(ax * stride, ay * stride))
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var nx: int = ax + dx
					var ny: int = ay + dy
					if nx < 0 or ny < 0 or nx >= lw or ny >= lh:
						continue
					var ni: int = ny * lw + nx
					if grid[ni] == 1:
						grid[ni] = 2
						stack.append(ni)
		clusters.append(members)
	clusters.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	var centres: Array[Vector2] = []
	for members: Array in clusters:
		if out.size() >= MAX_AREAS:
			break
		var sum: Vector2 = Vector2.ZERO
		for p: Vector2i in members:
			sum += Vector2(p)
		var mean: Vector2 = sum / float(members.size()) + Vector2(bb.position)
		var far: bool = true
		for c: Vector2 in centres:
			if (c - mean).length() * 2.0 < ZSEP_PX:
				far = false
				break
		if not far:
			continue
		centres.append(mean)
		out.append(_area(members, bb, mean, rung, nation))
	return out


func _area(members: Array, bb: Rect2i, mean: Vector2, rung: int, nation: int) -> Dictionary:
	var cells: Array[Vector2i] = []
	for p: Vector2i in members:
		cells.append(p + bb.position)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var best: Vector2i = cells[0]
	var best_d: float = INF
	var lo: Vector2i = cells[0]
	var hi: Vector2i = cells[0]
	for c: Vector2i in cells:
		var d: float = (Vector2(c) - mean).length_squared()
		if d < best_d:
			best_d = d
			best = c
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return {"nation": nation, "rung": rung, "cells": cells, "centre": best, "lo": lo, "hi": hi}


static func _stamp(mask: PackedByteArray, a: Dictionary) -> void:
	var rect: Rect2i = GuildSiteCheck.cell_rect(Vector2i.ZERO)
	var half: int = (ZS_FINE if int(a["rung"]) == 3 else ZS) / 2
	for c: Vector2i in a["cells"]:
		var cx: int = c.x + (rect.size.x >> 1)
		var cy: int = c.y + (rect.size.y >> 1)
		for y: int in range(cy - half, cy + half):
			for x: int in range(cx - half, cx + half):
				if x >= 0 and y >= 0 and x < RW and y < RH:
					mask[y * RW + x] = 255


static func _row(a: Dictionary) -> Dictionary:
	var cells: Array = a["cells"]
	var step: int = maxi(1, ceili(float(cells.size()) / float(MAX_ORIGINS)))
	var origins: Array = []
	for i: int in range(0, cells.size(), step):
		var c: Vector2i = cells[i]
		origins.append(c.x * 2)
		origins.append(c.y * 2)
	var centre: Vector2i = a["centre"]
	var lo: Vector2i = a["lo"]
	var hi: Vector2i = a["hi"]
	return {"nation": a["nation"], "rung": a["rung"], "count": cells.size(), "centre": [centre.x * 2, centre.y * 2],
		"bounds": [lo.x * 2, lo.y * 2, hi.x * 2 + GuildSiteCheck.RESERVE_PX.x, hi.y * 2 + GuildSiteCheck.RESERVE_PX.y],
		"origins": origins}
