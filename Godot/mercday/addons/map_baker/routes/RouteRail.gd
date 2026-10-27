@tool
class_name RouteRail extends RefCounted
#TRAIN edge specs: each aligned rail line from track end to track end; station nodes join by key.
#A spur follows its joined trunk to the far station.

const LINES: int = 15


#{"specs": [{"a", "b": station keys, "line": line id, "pts": PackedVector2Array}], "error": "" or the failure text}
static func edges(aligned: Array, stations: Array) -> Dictionary:
	aligned = RailJunction.trunks(aligned)
	var by_id: Dictionary = {}
	for st: Dictionary in stations:
		by_id[String(st.get("id", ""))] = st
	var specs: Array = []
	for line: Dictionary in aligned:
		var ends: Array[Dictionary] = []
		for side: String in ["from", "to"]:
			var sid: String = String(line.get(side, ""))
			var rec: Dictionary = by_id.get(sid, {})
			if rec.is_empty():
				return {"specs": [], "error": "rail station %s not in station_list" % sid}
			if String(rec.get("key", "")).is_empty():
				return {"specs": [], "error": "rail station %s has no key" % sid}
			ends.append(rec)
		var track: PackedVector2Array = flat_pts(line.get("pts", []))
		if track.is_empty():
			return {"specs": [], "error": "rail line %s has no samples" % String(line.get("id", ""))}
		var tail: PackedVector2Array = _tail(aligned, line.get("join", {}), String(line.get("to", "")))
		if line.has("join") and tail.is_empty():
			return {"specs": [], "error": "rail spur %s join %s does not reach %s" % [line["id"], line["join"]["line"], line["to"]]}
		track.append_array(tail)
		specs.append({"a": String(ends[0]["key"]), "b": String(ends[1]["key"]), "line": String(line.get("id", "")),
			"pts": track})
	return {"specs": specs, "error": "" if specs.size() == LINES else "rail lines %d of %d" % [specs.size(), LINES]}


static func flat_pts(flat: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in range(0, flat.size() - 1, 2):
		out.append(Vector2(float(flat[k]), float(flat[k + 1])))
	return out


static func _tail(aligned: Array, join: Dictionary, to: String) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for tr: Dictionary in aligned:
		var p: PackedVector2Array = flat_pts(tr["pts"]) if tr["id"] == join.get("line", "") else PackedVector2Array()
		var dir: int = 0 if p.is_empty() else (-1 if tr["from"] == to else (1 if tr["to"] == to else 0))
		var k: int = int(join.get("i", 0)) + dir
		while dir != 0 and k >= 0 and k < p.size():
			out.append(p[k])
			k += dir
	return out
