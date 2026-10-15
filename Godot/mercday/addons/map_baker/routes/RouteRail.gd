@tool
class_name RouteRail extends RefCounted
#TRAIN edge specs: each aligned rail line joined to its two station nodes by straight 1 px connectors.

const LINES: int = 14


#{"specs": [{"a", "b": station keys, "line": line id, "pts": PackedVector2Array}], "error": "" or the failure text}
static func edges(aligned: Array, stations: Array) -> Dictionary:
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
		var pts: PackedVector2Array = connector(_node(ends[0]), track[0])
		pts.append_array(track.slice(1))
		pts.append_array(connector(track[track.size() - 1], _node(ends[1])).slice(1))
		specs.append({"a": String(ends[0]["key"]), "b": String(ends[1]["key"]), "line": String(line.get("id", "")),
			"pts": pts})
	return {"specs": specs, "error": "" if specs.size() == LINES else "rail lines %d of %d" % [specs.size(), LINES]}


#Coincident ends (p == q) give the one point p.
static func connector(p: Vector2, q: Vector2) -> PackedVector2Array:
	var n: int = ceili(p.distance_to(q))
	var out: PackedVector2Array = PackedVector2Array([p])
	for k: int in range(1, n):
		out.append(p.lerp(q, float(k) / float(n)))
	if n > 0:
		out.append(q)
	return out


static func flat_pts(flat: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in range(0, flat.size() - 1, 2):
		out.append(Vector2(float(flat[k]), float(flat[k + 1])))
	return out


static func _node(rec: Dictionary) -> Vector2:
	return Vector2(float(rec.get("x", 0.0)), float(rec.get("z", 0.0)))
