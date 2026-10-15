extends SceneTree
class_name RailAudit
#Headless audit of baked rail: profile, spans, trail crossings, plot cuts, bridge end cliffs and stations.
#Run: Godot --headless --path . -s res://Scripts/Tools/RailAudit.gd [-- --out=<folder>/]
const BAKED: String = "res://Resources/Map/Baked/"
const OUT: String = "res://Scripts/Tools/out/rail_audit/"
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
const CUT_R2: int = 36
const WIN: int = 10
const LIST_MAX: int = 40
const TRACK_GAP_MAX: float = 48.0
const RECT_DIST_MAX: float = 12.0
const JSONS: Array[String] = ["rail_profile.json", "rail_bridge_list.json", "rail_lines.json", "station_list.json",
	"route_lines.json", "bridge_list.json"]
const IMAGES: Array[String] = ["block_raw", "block_level", "settle_level", "route_level", "rail_mask", "settle_owner",
	"river_mask"]
const FWD: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]
var docs: Dictionary = {}
var imgs: Dictionary = {}
var missing: PackedStringArray = PackedStringArray()
var ter: PackedByteArray = PackedByteArray()
var final_lv: PackedByteArray = PackedByteArray()
func _init() -> void:
	var out_dir: String = OUT
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	if not out_dir.ends_with("/"):
		out_dir += "/"
	_load()
	if not missing.is_empty():
		print("RailAudit: missing input " + ", ".join(missing))
		quit(1)
		return
	var cuts: Dictionary = _cuts(_footprint())
	var lines: Array = _lines(cuts)
	var spans: Dictionary = _spans()
	var trails: Dictionary = _trails()
	var cliffs: Dictionary = _cliffs()
	var stations: Array = _stations()
	var summary: Dictionary = {"lines": lines.size(), "spans": (spans["list"] as Array).size(),
		"crossings": (trails["crossings"] as Array).size(), "plot_cuts": cuts["plot_count"],
		"cliff_ends": cliffs["flagged"]}
	var out: Dictionary = {"summary": summary, "lines": lines, "cut_total": {"cells": cuts["total"],
		"max_depth": cuts["max_depth"], "unattributed": cuts["unattributed"]}, "spans": spans, "trails": trails,
		"plot_cuts": {"count": cuts["plot_count"], "list": cuts["plots"]}, "cliffs": cliffs, "stations": stations}
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ok: bool = _write(out_dir + "rail_audit.json", JSON.stringify(out, "\t"))
	ok = _write(out_dir + "rail_audit.txt", _text(out)) and ok
	print("RailAudit: lines %d spans %d crossings %d plot_cuts %d cliff_ends %d" % [summary["lines"], summary["spans"],
		summary["crossings"], summary["plot_cuts"], summary["cliff_ends"]])
	quit(0 if ok else 1)
func _write(path: String, text: String) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("RailAudit: cannot write " + path)
		return false
	f.store_string(text)
	f.close()
	return true
func _load() -> void:
	for f: String in JSONS:
		var path: String = BAKED + f
		var text: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
		var v: Variant = JSON.parse_string(text) if not text.is_empty() else null
		if v is Dictionary:
			docs[f] = v
		else:
			missing.append(f)
	for key: String in IMAGES:
		var path: String = BAKED + key + ".res"
		var im: Image = (ResourceLoader.load(path) as Image) if ResourceLoader.exists(path) else null
		if im == null or im.get_width() != RW or im.get_height() != RH:
			missing.append(key + ".res")
			continue
		if im.get_format() != Image.FORMAT_R8:
			im.convert(Image.FORMAT_R8)
		imgs[key] = im.get_data()
	if not missing.is_empty():
		return
	ter.resize(256)
	for code: int in 256:
		ter[code] = clampi(RouteGrid.terrace_of(code), 0, 255)
	final_lv = imgs["block_level"]
	for key: String in ["settle_level", "route_level"]:
		final_lv = MapData.merge_levels(final_lv, imgs[key])
func _list(file: String, key: String) -> Array:
	return (docs[file] as Dictionary).get(key, [])
func _cell(x: float, z: float) -> int:
	var cx: int = int(MapRng.jround(x)) >> 1
	var cz: int = int(MapRng.jround(z)) >> 1
	return -1 if cx < 0 or cz < 0 or cx >= RW or cz >= RH else cz * RW + cx
func _wet(j: int) -> bool:
	return final_lv[j] < MapConst.LEVEL_SHORE or (imgs["river_mask"] as PackedByteArray)[j] != 0
func _pt(pts: Array, i: int) -> Vector2:
	return Vector2(float(pts[i * 2]), float(pts[i * 2 + 1]))
func _footprint() -> Dictionary:
	var foot: Dictionary = {}
	var profile: Array = _list("rail_profile.json", "lines")
	for li: int in profile.size():
		var lp: Dictionary = profile[li]
		var pts: Array = lp["pts"]
		var br: Array = lp["br"]
		for i: int in pts.size() >> 1:
			if int(br[i]) != 0:
				continue
			for dz: int in range(-6, 7, 2):
				for dx: int in range(-6, 7, 2):
					if dx * dx + dz * dz > CUT_R2:
						continue
					var j: int = _cell(float(pts[i * 2]) + dx, float(pts[i * 2 + 1]) + dz)
					if j >= 0 and not foot.has(j):
						foot[j] = li
	return foot
func _cuts(foot: Dictionary) -> Dictionary:
	var raw: PackedByteArray = imgs["block_raw"]
	var cut: PackedByteArray = imgs["block_level"]
	var own: PackedByteArray = imgs["settle_owner"]
	var per: Dictionary = {}
	var plots: Array = []
	var plot_count: int = 0
	var total: int = 0
	var max_depth: int = 0
	var lost: int = 0
	for j: int in RW * RH:
		if raw[j] == cut[j]:
			continue
		var depth: int = absi(int(raw[j]) - int(cut[j]))
		total += 1
		max_depth = maxi(max_depth, depth)
		if foot.has(j):
			var rec: Array = per.get(int(foot[j]), [0, 0])
			rec[0] = int(rec[0]) + 1
			rec[1] = maxi(int(rec[1]), depth)
			per[int(foot[j])] = rec
		else:
			lost += 1
		if own[j] != 0:
			plot_count += 1
			if plots.size() < LIST_MAX:
				plots.append({"cell": [j % RW, j / RW], "owner": own[j], "depth": depth})
	return {"per": per, "total": total, "max_depth": max_depth, "unattributed": lost, "plots": plots,
		"plot_count": plot_count}
func _lines(cuts: Dictionary) -> Array:
	var by_id: Dictionary = {}
	for l: Variant in _list("rail_lines.json", "lines"):
		by_id[String((l as Dictionary)["id"])] = l
	var out: Array = []
	var profile: Array = _list("rail_profile.json", "lines")
	for li: int in profile.size():
		var lp: Dictionary = profile[li]
		var pts: Array = lp["pts"]
		var y: Array = lp["y"]
		var n: int = pts.size() >> 1
		var gmax: float = 0.0
		for i: int in range(2, n - 1):
			gmax = maxf(gmax, absf(float(y[i]) - float(y[i - 1])))
		var pcs: Array = (by_id.get(String(lp["id"]), {}) as Dictionary).get("pieces", [])
		var nat: Array = []
		for k: int in range(1, pcs.size()):
			var a: Dictionary = pcs[k - 1]
			var b: Dictionary = pcs[k]
			if int(a["nation"]) != int(b["nation"]):
				var s: int = clampi(int(b["i0"]), 0, n - 1)
				nat.append({"sample": s, "px": [roundi(_pt(pts, s).x), roundi(_pt(pts, s).y)],
					"from": int(a["nation"]), "to": int(b["nation"])})
		var rec: Array = (cuts["per"] as Dictionary).get(li, [0, 0])
		out.append({"id": lp["id"], "samples": n, "max_grade": gmax, "cut_cells": rec[0], "max_cut_depth": rec[1],
			"nation_crossings": nat})
	return out
func _spans() -> Dictionary:
	var out: Array = []
	var longest: Dictionary = {"line": "", "len": 0.0}
	for sv: Variant in _list("rail_bridge_list.json", "spans"):
		var s: Dictionary = sv
		var i0: float = float(s["i0"])
		var i1: float = float(s["i1"])
		var ps: Array = []
		for p: Variant in s["piers"]:
			ps.append(float((p as Dictionary)["s"]))
		ps.sort()
		var gap: float = 0.0
		var prev: float = i0
		var bad: int = 0
		for v: float in ps:
			gap = maxf(gap, v - prev)
			prev = v
			bad += 1 if v < i0 or v > i1 else 0
		gap = maxf(gap, i1 - prev)
		for jt: Variant in s["joints"]:
			bad += 1 if float(jt) < 0.0 or float(jt) > i1 - i0 else 0
		var span_len: float = float(s["len"])
		if span_len > float(longest["len"]):
			longest = {"line": s["line"], "len": span_len}
		out.append({"line": s["line"], "i0": int(i0), "i1": int(i1), "len": span_len, "n_mid": int(s["n_mid"]),
			"piers": ps.size(), "pier_gap_max": gap, "out_of_range": bad})
	var doc: Dictionary = docs["rail_bridge_list.json"]
	return {"list": out, "longest": longest, "file_longest": doc.get("longest", -1),
		"file_longest_line": doc.get("longest_line", "")}
func _trails() -> Dictionary:
	var rm: PackedByteArray = imgs["rail_mask"]
	var tp: PackedVector2Array = PackedVector2Array()
	var tl: PackedInt32Array = PackedInt32Array()
	var profile: Array = _list("rail_profile.json", "lines")
	for li: int in profile.size():
		var rp: Array = (profile[li] as Dictionary)["pts"]
		for i: int in rp.size() >> 1:
			tp.append(_pt(rp, i))
			tl.append(li)
	var longest: Dictionary = {"cells": 0, "line": -1, "px": [0, 0]}
	var cross: Array = []
	var lines: Array = _list("route_lines.json", "lines")
	for li: int in lines.size():
		var pts: Array = (lines[li] as Dictionary)["pts"]
		var n: int = pts.size() >> 1
		var last: int = -1
		var cells: int = 0
		var r0: int = 0
		var r1: int = 0
		var rj: int = 0
		for i: int in n + 1:
			var j: int = _cell(float(pts[i * 2]), float(pts[i * 2 + 1])) if i < n else -1
			if i < n and j == last:
				continue
			last = j
			if j >= 0 and rm[j] == 2:
				if cells == 0:
					r0 = i
					rj = j
				cells += 1
				r1 = i
			elif cells > 0:
				if cells > int(longest["cells"]):
					longest = {"cells": cells, "line": li, "px": [(rj % RW) * 2, (rj / RW) * 2]}
				var mid: int = (r0 + r1) >> 1
				var td: Vector2 = _pt(pts, mini(n - 1, mid + 3)) - _pt(pts, maxi(0, mid - 3))
				var at: Vector2 = _pt(pts, mid)
				cross.append({"line": li, "px": [roundi(at.x), roundi(at.y)], "cells": cells,
					"cell": [roundi(at.x) >> 1, roundi(at.y) >> 1], "angle": _angle(td, _track_dir(tp, tl, at))})
				cells = 0
	return {"longest_run": longest, "longest_run_px": int(longest["cells"]) * 2, "crossings": _ranked(cross, "angle", 1.0)}
func _ranked(rows: Array, key: String, dir: float) -> Array:
	var idx: Array = range(rows.size())
	idx.sort_custom(func(a: int, b: int) -> bool:
		var ka: float = float((rows[a] as Dictionary)[key]) * dir
		var kb: float = float((rows[b] as Dictionary)[key]) * dir
		return ka < kb or (ka == kb and a < b))
	return idx.map(func(k: int) -> Dictionary: return rows[k] as Dictionary)
func _track_dir(tp: PackedVector2Array, tl: PackedInt32Array, at: Vector2) -> Vector2:
	var best: int = 0
	var bd: float = INF
	for k: int in tp.size():
		var d: float = tp[k].distance_squared_to(at)
		if d < bd:
			bd = d
			best = k
	var a: int = best
	var b: int = best
	while a > best - 2 and a > 0 and tl[a - 1] == tl[best]:
		a -= 1
	while b < best + 2 and b < tp.size() - 1 and tl[b + 1] == tl[best]:
		b += 1
	return tp[b] - tp[a]
func _angle(u: Vector2, v: Vector2) -> float:
	if u.length() < 1.0e-9 or v.length() < 1.0e-9:
		return 90.0
	return rad_to_deg(acos(clampf(absf(u.normalized().dot(v.normalized())), 0.0, 1.0)))
func _cliffs() -> Dictionary:
	var rows: Array = []
	var total: int = 0
	var flagged: int = 0
	for bv: Variant in _list("bridge_list.json", "bridges"):
		var br: Dictionary = bv
		for end: String in ["a", "b"]:
			var p: Array = br[end]
			var c: Vector2i = Vector2i(floori(float(p[0]) + 0.5) >> 1, floori(float(p[1]) + 0.5) >> 1)
			var pairs: int = _pairs(c)
			total += pairs
			flagged += 1 if pairs > 0 else 0
			rows.append({"id": br["id"], "end": end, "px": [roundi(float(p[0])), roundi(float(p[1]))],
				"cell": [c.x, c.y], "pairs": pairs})
	return {"ends": rows.size(), "flagged": flagged, "total_pairs": total, "rows": _ranked(rows, "pairs", -1.0)}
func _dry_at(c: Vector2i, p: Vector2i) -> bool:
	if p.x < 0 or p.y < 0 or p.x >= RW or p.y >= RH or absi(p.x - c.x) > WIN or absi(p.y - c.y) > WIN:
		return false
	return not _wet(p.y * RW + p.x)
func _pairs(c: Vector2i) -> int:
	var n: int = 0
	for dz: int in range(-WIN, WIN + 1):
		for dx: int in range(-WIN, WIN + 1):
			var p: Vector2i = c + Vector2i(dx, dz)
			if not _dry_at(c, p):
				continue
			for d: Vector2i in FWD:
				var q: Vector2i = p + d
				if _dry_at(c, q) and absi(int(ter[final_lv[p.y * RW + p.x]]) - int(ter[final_lv[q.y * RW + q.x]])) >= 2:
					n += 1
	return n
func _stations() -> Array:
	var by_id: Dictionary = {}
	for lp: Variant in _list("rail_profile.json", "lines"):
		by_id[String((lp as Dictionary)["id"])] = (lp as Dictionary)["pts"]
	var out: Array = []
	for sv: Variant in _list("station_list.json", "stations"):
		var st: Dictionary = sv
		var r: Array = st["rect"]
		var best: float = INF
		for lid: Variant in st["lines"]:
			var pts: Array = by_id.get(String(lid), [])
			for i: int in pts.size() >> 1:
				var p: Vector2 = _pt(pts, i)
				var dx: float = maxf(maxf(float(r[0]) - p.x, p.x - float(r[2])), 0.0)
				var dz: float = maxf(maxf(float(r[1]) - p.y, p.y - float(r[3])), 0.0)
				best = minf(best, sqrt(dx * dx + dz * dz))
		var gap: float = float(st["track_gap"])
		out.append({"name": st["name"], "track_gap": gap, "rect_dist": best,
			"ok": gap <= TRACK_GAP_MAX and best <= RECT_DIST_MAX})
	return out
func _text(r: Dictionary) -> String:
	var t: PackedStringArray = PackedStringArray()
	t.append("RailAudit " + JSON.stringify(r["summary"]))
	t.append("1 Lines: id samples max_grade cut_cells max_cut_depth nation_crossings")
	for l: Dictionary in r["lines"]:
		t.append("  %s %d %.4f %d %d %s" % [l["id"], l["samples"], l["max_grade"], l["cut_cells"], l["max_cut_depth"],
			JSON.stringify(l["nation_crossings"])])
	var ct: Dictionary = r["cut_total"]
	t.append("  cut total %d cells, max depth %d, outside every footprint %d" % [ct["cells"], ct["max_depth"],
		ct["unattributed"]])
	var sp: Dictionary = r["spans"]
	t.append("2 Spans: line i0 i1 len n_mid piers pier_gap_max out_of_range")
	for s: Dictionary in sp["list"]:
		t.append("  %s %d %d %.1f %d %d %.1f %d" % [s["line"], s["i0"], s["i1"], s["len"], s["n_mid"], s["piers"],
			s["pier_gap_max"], s["out_of_range"]])
	var lg: Dictionary = sp["longest"]
	t.append("  longest %s %.1f px (file: %s %s)" % [lg["line"], lg["len"], sp["file_longest_line"], sp["file_longest"]])
	var trl: Dictionary = r["trails"]
	t.append("3 Trails: longest run on rail_mask 2: %s, %d px" % [JSON.stringify(trl["longest_run"]), trl["longest_run_px"]])
	t.append("  crossings %d (smallest angle first; top %d)" % [(trl["crossings"] as Array).size(), LIST_MAX])
	for c: Dictionary in (trl["crossings"] as Array).slice(0, LIST_MAX):
		t.append("  line %d cell %s px %s run %d cells angle %.1f" % [c["line"], c["cell"], c["px"], c["cells"], c["angle"]])
	t.append("4 Plot cuts: %d (expected 0)" % [(r["plot_cuts"] as Dictionary)["count"]])
	for c: Dictionary in (r["plot_cuts"] as Dictionary)["list"]:
		t.append("  cell %s owner %d depth %d" % [c["cell"], c["owner"], c["depth"]])
	var cl: Dictionary = r["cliffs"]
	t.append("5 Bridge end cliffs: ends %d flagged %d total pairs %d" % [cl["ends"], cl["flagged"], cl["total_pairs"]])
	for c: Dictionary in cl["rows"]:
		t.append("  %s:%s px %s cell %s pairs %d%s" % [c["id"], c["end"], c["px"], c["cell"], c["pairs"],
			" FLAG" if int(c["pairs"]) > 0 else ""])
	t.append("6 Stations: name track_gap rect_dist")
	for s: Dictionary in r["stations"]:
		t.append("  %s %.1f %.1f%s" % [s["name"], s["track_gap"], s["rect_dist"], "" if bool(s["ok"]) else " FLAG"])
	return "\n".join(t) + "\n"
