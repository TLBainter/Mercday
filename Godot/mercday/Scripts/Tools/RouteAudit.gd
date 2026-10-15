extends SceneTree
#Headless audit of baked trails: centre-line gaps, bridge landings, cliffs and spikes beside trail cells.
#Run: Godot --headless --path . -s res://Scripts/Tools/RouteAudit.gd [-- --out=<folder>/]
const BAKED: String = "res://Resources/Map/Baked/"
const OUT: String = "res://Scripts/Tools/out/route_audit/"
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const TOP: int = 40
const TILE: int = 16
const PATCH_R: int = 6
const PATCH_MIN: int = 8
const OCC1_ZERO: Dictionary = {"cells": 0, "BLOCKED": 0, "SQUEEZE": 0, "other": 0, "raw_on": 0, "raw_near": 0}
const N8: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
var notes: PackedStringArray = PackedStringArray()
var lv: PackedByteArray = PackedByteArray()
var ter: PackedByteArray = PackedByteArray()
var mask: PackedByteArray = PackedByteArray()
var cc: PackedByteArray = PackedByteArray()
var river: PackedByteArray = PackedByteArray()
var occ: PackedByteArray = PackedByteArray()
var nat: PackedByteArray = PackedByteArray()
var bad: int = 0
var rail: PackedByteArray = PackedByteArray()
var deck: PackedByteArray = PackedByteArray()
var paint: PackedByteArray = PackedByteArray()
var slot: PackedByteArray = PackedByteArray()
var cost: PackedFloat32Array = PackedFloat32Array()
var raw: Dictionary = {}
var mt_order: String = "unknown"
var towns: Array = []
var nodes: Array = []
func _init() -> void:
	var t0: int = Time.get_ticks_msec()
	var out_dir: String = OUT
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	_load()
	var gaps: Array = _gaps()
	var ends: Array = _bridges()
	var cl: Dictionary = _cliffs()
	var by_cond: Dictionary = {}
	var gap_cells: int = 0
	var occ1: Dictionary = OCC1_ZERO.merged({"runs": 0})
	for g: Dictionary in gaps:
		by_cond[g["cond"]] = int(by_cond.get(g["cond"], 0)) + 1
		gap_cells += int(g["len"])
		for k: String in OCC1_ZERO:
			occ1[k] = int(occ1[k]) + int((g["occ1"] as Dictionary)[k])
		occ1["runs"] = int(occ1["runs"]) + (1 if int((g["occ1"] as Dictionary)["cells"]) > 0 else 0)
	var flagged: int = ends.filter(func(e: Dictionary) -> bool: return bool(e["flag"])).size()
	var totals: Dictionary = {"gap_runs": gaps.size(), "gap_cells": gap_cells, "gap_runs_by_cond": by_cond,
		"gap_runs_outside_stub": gaps.filter(func(g: Dictionary) -> bool: return not bool(g["stub"])).size(),
		"bridge_ends": ends.size(), "bridge_ends_flagged": flagged, "trail_cells": cl["trail"],
		"cliff_cells": cl["cliff"], "cliff_tiles": cl["cliff_tiles"], "spikes": cl["spike"],
		"spike_tiles": cl["spike_tiles"], "occ1": occ1, "mtime_order": mt_order, "notes": notes,
		"ms": Time.get_ticks_msec() - t0}
	var out: Dictionary = {"gap_runs": gaps, "bridge_ends": ends, "cliff_cells": cl["cliff_list"],
		"spikes": cl["spike_list"], "totals": totals}
	DirAccess.make_dir_recursive_absolute(out_dir)
	var f: FileAccess = FileAccess.open(out_dir + "audit.json", FileAccess.WRITE)
	if f == null:
		print("RouteAudit: cannot write %saudit.json" % out_dir)
	else:
		f.store_string(JSON.stringify(out, "\t"))
		f.close()
	print("RouteAudit totals ", JSON.stringify(totals))
	quit()
func _load() -> void:
	lv = _img("block_level")
	for key: String in ["settle_level", "route_level"]:
		lv = MapData.merge_levels(lv, _img(key))
	ter.resize(256)
	for code: int in 256:
		ter[code] = clampi(RouteGrid.terrace_of(code), 0, 255)
	mask = _img("trail_mask")
	cc = _img("cell_color")
	river = _img("river_mask")
	occ = _img("occupancy")
	rail = _img("rail_mask")
	deck = _img("bridge_occ")
	paint = _img("paint")
	slot.resize(256)
	var pal: Variant = _json("palette_table.json")
	if pal is Dictionary:
		for k: Variant in (pal as Dictionary).keys():
			var key: String = String(k)
			if key.begins_with("trail:") or key.begins_with("settle:"):
				slot[clampi(int((pal as Dictionary)[k]), 0, 255)] = 1 if key.begins_with("trail:") else 2
	var st: Variant = _json("settlements.json")
	if st is Dictionary:
		for s: Variant in (st as Dictionary).get("settlements", []):
			var d: Dictionary = s
			towns.append([float(d.get("x", 0)), float(d.get("z", 0)), String(d.get("name", "")), String(d.get("style", ""))])
	var rp: Variant = _json("route_pairs.json")
	if rp is Dictionary:
		nodes = (rp as Dictionary).get("nodes", [])
	_load_raw()
func _load_raw() -> void:
	var path: String = BAKED + "route_cost.res"
	var cimg: Image = (ResourceLoader.load(path) as Image) if ResourceLoader.exists(path) else null
	if cimg != null and cimg.get_width() == RW and cimg.get_height() == RH and cimg.get_format() == Image.FORMAT_RF:
		cost = cimg.get_data().to_float32_array()
	else:
		notes.append("could not read %s as RF" % path)
	nat = _img("block_nation")
	bad = BakeBridges.bad_nation(MapBakeContext.new().get_value(BakeBridges.NATIONS_KEY))
	var rr: Variant = _json("route_raw.json")
	for run: Variant in (rr as Dictionary).get("runs", []) if rr is Dictionary else []:
		for j: Variant in (run as Dictionary).get("cells", []):
			raw[int(j)] = true
	var t_occ: int = FileAccess.get_modified_time(BAKED + "occupancy.res")
	var t_raw: int = FileAccess.get_modified_time(BAKED + "route_raw.json")
	if t_occ > 0 and t_raw > 0:
		mt_order = "same" if t_occ == t_raw else ("occupancy_newer" if t_occ > t_raw else "route_raw_newer")
func _occ1(cur: Dictionary, j: int) -> void:
	var dry: bool = not _wet(j) and not (bad > 0 and (nat[j] & 0x7F) == bad)
	var kind: String = "other" if j >= cost.size() or cost[j] < RouteGrid.BLOCKED else ("SQUEEZE" if dry else "BLOCKED")
	var o: Dictionary = cur["occ1"]
	o["cells"] = int(o["cells"]) + 1
	o[kind] = int(o[kind]) + 1
	if raw.has(j):
		o["raw_on"] = int(o["raw_on"]) + 1
	elif N8.any(func(d: Vector2i) -> bool: return raw.has(j + d.y * RW + d.x)):
		o["raw_near"] = int(o["raw_near"]) + 1
func _img(key: String) -> PackedByteArray:
	var path: String = BAKED + key + ".res"
	var img: Image = (ResourceLoader.load(path) as Image) if ResourceLoader.exists(path) else null
	if img == null or img.get_width() != RW or img.get_height() != RH:
		notes.append("could not read %s" % path)
		return Image.create_empty(RW, RH, false, Image.FORMAT_R8).get_data()
	if img.get_format() != Image.FORMAT_R8:
		notes.append("%s format %d converted to R8" % [key, img.get_format()])
		img.convert(Image.FORMAT_R8)
	return img.get_data()
func _json(file: String) -> Variant:
	var text: String = FileAccess.get_file_as_string(BAKED + file)
	var v: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if v == null:
		notes.append("could not read %s" % file)
	return v
func _cell(x: float, z: float) -> int:
	var cx: int = int(MapRng.jround(x)) >> 1
	var cz: int = int(MapRng.jround(z)) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= RW or cz >= RH else cz * RW + cx
func _wet(j: int) -> bool:
	return lv[j] < MapConst.LEVEL_SHORE or river[j] != 0
func _t(j: int) -> int:
	return ter[lv[j]]
func _near(x: float, z: float) -> String:
	var best: float = INF
	var name: String = ""
	for t: Array in towns:
		var d: float = Vector2(float(t[0]) - x, float(t[1]) - z).length()
		if d < best:
			best = d
			name = "%s (%s) %d px" % [t[2], t[3], roundi(d)]
	return name
func _node(x: float, z: float) -> String:
	for n: Variant in nodes:
		var d: Dictionary = n
		if Vector2(float(d.get("x", 0)) - x, float(d.get("z", 0)) - z).length() <= 48.0:
			return String(d.get("name", ""))
	return ""
func _why(j: int) -> String:
	var m: int = mask[j]
	if m == RoutePaint.NONE:
		if lv[j] < MapConst.LEVEL_SHORE:
			return "none:low"
		for pair: Array in [[river, "river"], [deck, "deck"], [paint, "paint"]]:
			if (pair[0] as PackedByteArray)[j] != 0 and (String(pair[1]) != "deck" or deck[j] == 1):
				return "none:" + String(pair[1])
		if occ[j] == 1 or occ[j] == 3:
			return "none:occ%d" % occ[j]
		return "none:rail" if rail[j] == 2 else "none:other"
	if m == RoutePaint.GRASS:
		return "grass"
	if slot[cc[j]] != 1:
		return "kept_settle" if slot[cc[j]] == 2 else "not_trail_slot"
	return ""
func _gaps() -> Array:
	var lv_v: Variant = _json("route_lines.json")
	var lines: Array = (lv_v as Dictionary).get("lines", []) if lv_v is Dictionary else []
	var runs: Array = []
	for li: int in lines.size():
		var ln: Dictionary = lines[li]
		var s: PackedFloat32Array = RoutePaint.samples(ln, lv, RouteHash.hh(li, 7) * TAU, RW)
		var n: int = s.size() >> 2
		var cur: Dictionary = {}
		var last: int = -1
		for i: int in n + 1:
			var why: String = ""
			if i < n:
				var j: int = _cell(s[i * 4], s[i * 4 + 1])
				if j < 0 or j == last:
					continue
				last = j
				why = _why(j)
				if why != "":
					if cur.is_empty():
						cur = {"i0": i, "x0": s[i * 4], "z0": s[i * 4 + 1], "len": 0, "why": {}, "rut_cover": 0,
								"occ1": OCC1_ZERO.duplicate()}
					cur["len"] = int(cur["len"]) + 1
					cur["i1"] = i
					cur["x1"] = s[i * 4]
					cur["z1"] = s[i * 4 + 1]
					if why == "none:occ1":
						_occ1(cur, j)
					(cur["why"] as Dictionary)[why] = int((cur["why"] as Dictionary).get(why, 0)) + 1
					for sg: float in [-2.0, 2.0]:
						var k: int = _cell(s[i * 4] + s[i * 4 + 2] * sg, s[i * 4 + 1] + s[i * 4 + 3] * sg)
						if k >= 0 and mask[k] != 0 and slot[cc[k]] == 1:
							cur["rut_cover"] = int(cur["rut_cover"]) + 1
							break
					continue
			if not cur.is_empty() and int(cur["len"]) >= 2:
				runs.append(_run_rec(cur, ln, li, n))
			cur = {}
	runs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["len"]) > int(b["len"]))
	return runs
func _run_rec(cur: Dictionary, ln: Dictionary, li: int, n: int) -> Dictionary:
	var counts: Dictionary = {"none": 0, "grass": 0, "not_trail_slot": 0}
	var why: Dictionary = cur["why"]
	for w: String in why:
		var c: String = "none" if w.begins_with("none") else ("grass" if w == "grass" else "not_trail_slot")
		counts[c] = int(counts[c]) + int(why[w])
	var cond: String = "none"
	for c: String in counts:
		cond = c if int(counts[c]) > int(counts[cond]) else cond
	var pts: Array = ln["pts"]
	var stub: bool = int(cur["i0"]) < int(ln.get("stub_a", 0)) or int(cur["i1"]) >= n - int(ln.get("stub_b", 0))
	var mx: float = (float(cur["x0"]) + float(cur["x1"])) / 2.0
	var mz: float = (float(cur["z0"]) + float(cur["z1"])) / 2.0
	return {"line": li, "len": cur["len"], "cond": cond, "why": why, "rut_cover": cur["rut_cover"], "stub": stub,
		"occ1": cur["occ1"], "mtime_order": mt_order,
		"px0": [roundi(float(cur["x0"])), roundi(float(cur["z0"]))], "px1": [roundi(float(cur["x1"])),
		roundi(float(cur["z1"]))], "ends": [_node(float(pts[0]), float(pts[1])), _node(float(pts[pts.size() - 2]),
		float(pts[pts.size() - 1]))], "near": _near(mx, mz)}
func _flood(seed: int, c0: Vector2i, seen: Dictionary) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array([seed])
	seen[seed] = true
	var t: int = _t(seed)
	var k: int = 0
	while k < out.size():
		var j: int = out[k]
		k += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var p: Vector2i = Vector2i(j % RW, j / RW) + d
			if p.x < 0 or p.y < 0 or p.x >= RW or p.y >= RH or (p - c0).length_squared() > PATCH_R * PATCH_R:
				continue
			var q: int = p.y * RW + p.x
			if not seen.has(q) and not _wet(q) and _t(q) == t:
				seen[q] = true
				out.append(q)
	return out
func _bridges() -> Array:
	var bl: Variant = _json("bridge_list.json")
	var out: Array = []
	if not (bl is Dictionary):
		return out
	for b_v: Variant in (bl as Dictionary).get("bridges", []):
		var b: Dictionary = b_v
		var u: Vector2 = Vector2(float(b["ux"]), float(b["uz"]))
		var wt: int = ter[clampi(int(b["walk_level"]), 0, 255)]
		var gc: Array = b.get("gc", [])
		for side: int in 2:
			var p: Array = b["b"] if side == 1 else b["a"]
			var sg: float = 1.0 if side == 1 else -1.0
			var lvls: Array = []
			var step: int = 0
			for k: int in 4:
				var j: int = _cell(float(p[0]) + u.x * sg * 2.0 * k, float(p[1]) + u.y * sg * 2.0 * k)
				lvls.append(-1 if j < 0 or _wet(j) else _t(j))
				var prev: int = wt if k == 0 else int(lvls[k - 1])
				if int(lvls[k]) >= 0 and prev >= 0:
					step = maxi(step, absi(int(lvls[k]) - prev))
			var j0: int = _cell(float(p[0]), float(p[1]))
			var c0: Vector2i = Vector2i(j0 % RW, j0 / RW)
			var patch: int = 0 if _wet(j0) else _flood(j0, c0, {}).size()
			var best: Dictionary = _best_patch(c0)
			var g0: int = int(gc[gc.size() - 1 if side == 1 else 0]) if not gc.is_empty() else -1
			out.append({"id": b["id"], "index": b.get("index", -1), "end": "b" if side == 1 else "a",
				"px": [roundi(float(p[0])), roundi(float(p[1]))], "deck_y": b["deck_y"], "walk_terrace": wt,
				"walk_level": b["walk_level"], "approach_terraces": lvls, "max_step": step, "patch": patch,
				"best_patch": best, "bake_gc": g0, "level_now": lv[j0],
				"flag": step >= 2 or patch < PATCH_MIN, "near": _near(float(p[0]), float(p[1]))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["max_step"]) * 1000 - int(a["patch"]) > int(b["max_step"]) * 1000 - int(b["patch"]))
	return out
func _best_patch(c0: Vector2i) -> Dictionary:
	var seen: Dictionary = {}
	var best: Dictionary = {"size": 0, "terrace": -1, "cell_px": []}
	for dz: int in range(-PATCH_R, PATCH_R + 1):
		for dx: int in range(-PATCH_R, PATCH_R + 1):
			var p: Vector2i = c0 + Vector2i(dx, dz)
			if p.x < 0 or p.y < 0 or p.x >= RW or p.y >= RH or dx * dx + dz * dz > PATCH_R * PATCH_R:
				continue
			var j: int = p.y * RW + p.x
			if seen.has(j) or _wet(j):
				continue
			var comp: PackedInt32Array = _flood(j, c0, seen)
			if comp.size() > int(best["size"]):
				best = {"size": comp.size(), "terrace": _t(j), "cell_px": [p.x * 2, p.y * 2]}
	return best
func _cliffs() -> Dictionary:
	var trail: int = 0
	var cliff: int = 0
	var ctile: Dictionary = {}
	var stile: Dictionary = {}
	var spiked: Dictionary = {}
	for j: int in RW * RH:
		if mask[j] == 0:
			continue
		trail += 1
		var c: Vector2i = Vector2i(j % RW, j / RW)
		if c.x < 1 or c.y < 1 or c.x >= RW - 1 or c.y >= RH - 1:
			continue
		var t: int = _t(j)
		var jump: int = 0
		for d: Vector2i in N8:
			var q: int = (c.y + d.y) * RW + c.x + d.x
			if _wet(q):
				continue
			jump = maxi(jump, absi(_t(q) - t))
			if mask[q] == 0 and _t(q) >= t + 2 and not spiked.has(q) and _spike(q):
				spiked[q] = true
				_keep(stile, q, _t(q) - t)
		if jump >= 2:
			cliff += 1
			_keep(ctile, j, jump)
	return {"trail": trail, "cliff": cliff, "cliff_tiles": ctile.size(), "spike": spiked.size(),
		"spike_tiles": stile.size(), "cliff_list": _top(ctile), "spike_list": _top(stile)}
func _spike(q: int) -> bool:
	var c: Vector2i = Vector2i(q % RW, q / RW)
	if _wet(q) or c.x < 1 or c.y < 1 or c.x >= RW - 1 or c.y >= RH - 1:
		return false
	var lower: int = 0
	for d: Vector2i in N8:
		lower += 1 if _t((c.y + d.y) * RW + c.x + d.x) < _t(q) else 0
	return lower >= 6
func _keep(tiles: Dictionary, j: int, v: int) -> void:
	var key: int = (j / RW / TILE) * 1000 + (j % RW) / TILE
	var rec: Array = tiles.get(key, [0, j, 0])
	rec[2] = int(rec[2]) + 1
	if v > int(rec[0]):
		rec[0] = v
		rec[1] = j
	tiles[key] = rec
func _top(tiles: Dictionary) -> Array:
	var recs: Array = tiles.values()
	recs.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) * 100000 + int(a[2]) > int(b[0]) * 100000 + int(b[2]))
	var out: Array = []
	for r: Array in recs.slice(0, TOP):
		var j: int = int(r[1])
		var px: Vector2 = Vector2(float(j % RW) * 2.0, float(j / RW) * 2.0)
		out.append({"px": [roundi(px.x), roundi(px.y)], "terraces": r[0], "cells_in_tile": r[2], "level": lv[j],
			"trail": mask[j], "near": _near(px.x, px.y)})
	return out
