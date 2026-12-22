@tool
class_name BakeStations extends MapBakeStep

#One record per railroad station: node position, nearest track point, plot rect, lines and nation.
#station_list: {version, stations: [{id, name, key, source, x, z, track, track_gap, lines, rect, nation}],
#stops: [{key, name, source std|town|label, x, z, nation}]}, one stop per station building, kit centre.
#id is the RJ station name that rail_aligned from and to carry. Marida has no settlements row and uses its label.

const STAGE := 6
const MARIDA_KEY: String = "poi_marida_station"
const TRACK_MAX: float = 48.0
const RECT_MAX: float = 12.0


func _init() -> void:
	inputs = PackedStringArray([RailAlign.SRC_KEY, "settle_layout", "settlements", "labels", "rail_aligned", "block_nation"])
	outputs = PackedStringArray(["station_list"])


func run(ctx: MapBakeContext) -> bool:
	var src: Variant = ctx.get_value(RailAlign.SRC_KEY)
	var layout: Variant = ctx.get_value("settle_layout")
	var sets: Variant = ctx.get_value("settlements")
	var labels: MapLabelSet = ctx.get_value("labels") as MapLabelSet
	var aligned: Variant = ctx.get_value("rail_aligned")
	var nation: Image = ctx.get_image("block_nation")
	for pair: Array in [[RailAlign.SRC_KEY, src is Dictionary], ["settle_layout", layout is Dictionary],
			["settlements", sets is Dictionary], ["labels", labels != null], ["rail_aligned", aligned is Array],
			["block_nation", nation != null]]:
		if not pair[1]:
			return ctx.fail("BakeStations: %s missing" % pair[0])
	var rows: Array = (sets as Dictionary).get("settlements", [])
	var plots: Dictionary = {}
	for b: Dictionary in (layout as Dictionary).get("stations", []):
		plots[String(b.get("id", ""))] = b
	var out: Array = []
	var from_rows: int = 0
	var max_gap: float = 0.0
	for st: Dictionary in (src as Dictionary).get("stations", []):
		var rec: Dictionary = {"id": String(st["name"]), "name": String(st["name"])}
		var ri: int = match_row(st, rows)
		var node: Vector2 = Vector2.ZERO
		var rect: Array = []
		if ri >= 0:
			var row: Dictionary = rows[ri]
			node = Vector2(float(row.get("label_x", 0)), float(row.get("label_z", 0)))
			rec["key"] = String(row["id"])
			rec["source"] = "row"
			from_rows += 1
			if plots.has(rec["key"]):
				var b: Dictionary = plots[rec["key"]]
				var px: float = float(b["x"]) - float(b["px"])
				var pz: float = float(b["z"]) - float(b["pb"])
				rect = [px, pz, float(b["x"]) + float(b["px"]), float(b["z"])]
		else:
			var li: int = labels.keys.find(MARIDA_KEY)
			if li < 0:
				return ctx.fail("BakeStations: station %s has no row or label" % rec["id"])
			node = Vector2(labels.pos[li].x, labels.pos[li].z)
			rec["key"] = MARIDA_KEY
			rec["source"] = "label"
		if rect.is_empty():
			rect = [node.x, node.y, node.x, node.y]
		var near: Dictionary = _near(RailJunction.trunks(aligned as Array), String(rec["id"]), node, rect)
		rec["x"] = node.x
		rec["z"] = node.y
		rec["track"] = near["track"]
		rec["track_gap"] = near["gap"]
		rec["lines"] = near["lines"]
		rec["rect"] = rect
		rec["nation"] = _nation(nation, node)
		max_gap = maxf(max_gap, float(near["gap"]))
		if float(near["gap"]) > TRACK_MAX or float(near["rect_gap"]) > RECT_MAX:
			ctx.log("BakeStations: review %s node gap %.1f px rect gap %.1f px" % [rec["id"], near["gap"], near["rect_gap"]])
		var jgap: float = RailJunction.rect_gap(aligned as Array, rect)
		if jgap < RailJunction.RECT_CLEAR:
			ctx.log("BakeStations: review %s junction curve %.1f px from the plot rect" % [rec["id"], jgap])
		out.append(rec)
	if out.size() != 15 or from_rows != 14:
		return ctx.fail("BakeStations: %d stations, %d rows, %d labels (expected 15, 14, 1)" % [
			out.size(), from_rows, out.size() - from_rows])
	var stops: Array = stop_list(layout as Dictionary, out, nation)
	ctx.put_json("station_list", {"version": 1, "stations": out, "stops": stops})
	ctx.log("stations %d rows %d labels %d max_gap %.1f px stops %d" % [out.size(), from_rows, out.size() - from_rows,
		max_gap, stops.size()])
	return not ctx.failed


#Settlements row index of the kind "station" row named like the RJ station: exact name first, then case-insensitive.
static func match_row(st: Dictionary, rows: Array) -> int:
	var want: String = String(st.get("name", ""))
	var folded: int = -1
	for i: int in rows.size():
		var row: Dictionary = rows[i]
		if String(row.get("kind", "")) != "station":
			continue
		var nm: String = String(row.get("name", ""))
		if nm == want:
			return i
		if folded < 0 and nm.to_lower() == want.to_lower():
			folded = i
	return folded


#Lines ending at the station, the nearest point of their samples to the node, the node to line end gap and the rect gap.
static func _near(aligned: Array, id: String, node: Vector2, rect: Array) -> Dictionary:
	var ids: Array = []
	var track: Vector2 = node
	var best: float = INF
	var gap: float = INF
	var rect_gap: float = INF
	for line: Dictionary in aligned:
		var is_from: bool = String(line["from"]) == id
		if not is_from and String(line["to"]) != id:
			continue
		ids.append(line["id"])
		var raw_pts: Array = line["pts"]
		var m: int = raw_pts.size()
		var end: int = 0 if is_from else m - 2
		gap = minf(gap, node.distance_to(Vector2(float(raw_pts[end]), float(raw_pts[end + 1]))))
		for k: int in range(0, m, 2):
			var p: Vector2 = Vector2(float(raw_pts[k]), float(raw_pts[k + 1]))
			if node.distance_squared_to(p) < best:
				best = node.distance_squared_to(p)
				track = p
			var dx: float = maxf(maxf(float(rect[0]) - p.x, p.x - float(rect[2])), 0.0)
			var dz: float = maxf(maxf(float(rect[1]) - p.y, p.y - float(rect[3])), 0.0)
			rect_gap = minf(rect_gap, Vector2(dx, dz).length())
	return {"lines": ids, "track": [track.x, track.y], "gap": 0.0 if ids.is_empty() else gap,
		"rect_gap": 0.0 if ids.is_empty() else rect_gap}


#One stop per station building: standalone kits, town kits, then the Marida label; x, z kit centre, image px.
static func stop_list(layout: Dictionary, out: Array, nation: Image) -> Array:
	var names: Dictionary = {}
	for rec: Dictionary in out:
		names[rec["key"]] = rec["name"]
	var stops: Array = []
	for b: Dictionary in layout.get("stations", []):
		var c: Vector2 = Vector2(float(b["x"]), float(b["z"]) - float(b["d"]) / 2.0)
		stops.append({"key": String(b["id"]), "name": String(names.get(String(b["id"]), b["id"])), "source": "std",
			"x": c.x, "z": c.y, "nation": _nation(nation, c)})
	for site: Dictionary in layout.get("sites", []):
		for b: Dictionary in site.get("buildings", []):
			if String(b.get("gen", "")) == "station":
				stops.append({"key": String(site["id"]), "name": String(site["name"]), "source": "town",
					"x": float(b["x"]), "z": float(b["z"]) - float(b["d"]) / 2.0, "nation": int(site["nation"])})
	for rec: Dictionary in out:
		if rec["source"] == "label":
			stops.append({"key": rec["key"], "name": rec["name"], "source": "label", "x": rec["x"], "z": rec["z"],
				"nation": rec["nation"]})
	return stops


#block_nation byte under an image px point (the mask is half resolution).
static func _nation(img: Image, p: Vector2) -> int:
	return img.get_pixel(clampi(int(MapRng.jround(p.x)) >> 1, 0, img.get_width() - 1),
		clampi(int(MapRng.jround(p.y)) >> 1, 0, img.get_height() - 1)).r8
