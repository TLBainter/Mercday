class_name TreeConnectors
extends RefCounted

#Every connector line and requirement gate of the Customize tree, routed from the TreeLayout grid,
#so no line is placed by hand. Each line is a dictionary of points, end colours and alpha.

const DIM: float = 0.5
const GATE_LANE: float = 118.0
const GATE_STEP: float = 59.0
const LANE_GAP: float = 92.0
const LANE_HALF: float = 46.0
const BAR_LIFT: float = 40.0
const SIDE_EXIT: float = 44.0
const LEFT_EXIT: float = 30.0
const BR_DROP: float = 140.0
const BR_BACK: float = 60.0


#One requirement being routed: the target box, its sources with their ids and colours, and the
#colours and alphas of the lines into and out of the gate.
class GateRoute:
	var t: Dictionary
	var srcs: Array[Dictionary] = []
	var ids: Array[String] = []
	var cols: Array[Color] = []
	var req: Dictionary
	var merged: Color
	var gate_col: Color
	var in_alpha: float
	var out_alpha: float


#Every connector segment of one tree state, Base outward; gate_list collects the gates on the way.
static func build_connectors(tiers: Dictionary, enterprise: bool,
		gate_list: Array[Dictionary] = []) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	_base_lines(lines, tiers, enterprise)
	_kid_lines(lines, tiers, enterprise)
	_gate_lines(lines, gate_list, tiers, enterprise)
	return lines


#Every requirement gate of one tree state, with its lane position.
static func gates_for(tiers: Dictionary, enterprise: bool = true) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	var gate_list: Array[Dictionary] = []
	_gate_lines(lines, gate_list, tiers, enterprise)
	return gate_list


#The lines and the gates of one tree state from a single routing pass.
static func build(tiers: Dictionary, enterprise: bool) -> Dictionary:
	var gate_list: Array[Dictionary] = []
	var lines: Array[Dictionary] = build_connectors(tiers, enterprise, gate_list)
	return {"lines": lines, "gates": gate_list}


static func _seg(lines: Array[Dictionary], a: Vector2, b: Vector2, c: Color, o: float) -> void:
	_seg2(lines, a, b, c, o, c)


static func _seg2(lines: Array[Dictionary], a: Vector2, b: Vector2, c: Color, o: float,
		c2: Color) -> void:
	if a.x == b.x and a.y == b.y:
		return
	lines.append({"points": PackedVector2Array([a, b]), "color_a": c, "color_b": c2, "alpha": o})


#Leaves the bottom of a box: a stub, a gap for the label, then the rest of the drop. The line
#leaves at the box centre unless x names another column.
static func _down(lines: Array[Dictionary], g: Dictionary, y: float, c: Color, o: float,
		x: Variant = null) -> void:
	var cx: float = float(g["cx"]) if x == null else float(x)
	var b: float = float(g["b"])
	var tb: float = float(g["tb"])
	_seg(lines, Vector2(cx, b), Vector2(cx, b + float(g["stub"])), c, o)
	if y > tb:
		_seg(lines, Vector2(cx, tb), Vector2(cx, y), c, o)


#Enters a box from below: stops under its label, then the stub onto the box.
static func _up_into(lines: Array[Dictionary], g: Dictionary, y: float, c: Color,
		o: float) -> void:
	var cx: float = float(g["cx"])
	var b: float = float(g["b"])
	var tb: float = float(g["tb"])
	if y > tb:
		_seg(lines, Vector2(cx, y), Vector2(cx, tb), c, o)
	_seg(lines, Vector2(cx, b), Vector2(cx, b + float(g["stub"])), c, o)


static func _cats_via(via: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in TreeLayout.CATS:
		if String(c["via"]) == via:
			out.append(c)
	return out


#Base to every category box. A finished category turns its own arm green; a shared stem turns
#green only when every category on it is finished.
static func _base_lines(lines: Array[Dictionary], tiers: Dictionary, enterprise: bool) -> void:
	var base_col: Color = TreeLayout.base_line_color(enterprise)
	var done_col: Color = TreeLayout.done_color()
	var bg: Dictionary = TreeLayout.geo("base")
	var trunk: Array[Dictionary] = _cats_via("trunk")
	var trunk_x: float = float(bg["r"])
	if not trunk.is_empty():
		var nearest: float = INF
		var lowest: float = -INF
		for c: Dictionary in trunk:
			var g: Dictionary = TreeLayout.geo(String(c["id"]))
			nearest = minf(nearest, float(g["l"]))
			lowest = maxf(lowest, float(g["cy"]))
		trunk_x = (float(bg["r"]) + nearest) / 2.0
		var all_done: bool = true
		for c: Dictionary in trunk:
			if not TreeProgress.category_done(String(c["id"]), tiers):
				all_done = false
		var stem: Color = done_col if all_done else base_col
		_seg(lines, Vector2(float(bg["r"]), float(bg["cy"])), Vector2(trunk_x, float(bg["cy"])), stem, 1.0)
		_seg(lines, Vector2(trunk_x, float(bg["cy"])), Vector2(trunk_x, lowest), stem, 1.0)
	var left_arms: float = -INF
	for c: Dictionary in TreeLayout.CATS:
		var via: String = String(c["via"])
		if via == "leftHigh" or via == "leftLow":
			left_arms = maxf(left_arms, float(TreeLayout.geo(String(c["id"]))["r"]))
	for c: Dictionary in TreeLayout.CATS:
		var cat: String = String(c["id"])
		var g: Dictionary = TreeLayout.geo(cat)
		var via: String = String(c["via"])
		var col: Color = done_col if TreeProgress.category_done(cat, tiers) else base_col
		if via == "trunk":
			_seg(lines, Vector2(trunk_x, float(g["cy"])), Vector2(float(g["l"]), float(g["cy"])), col, 1.0)
		elif via == "left":
			_seg(lines, Vector2(float(bg["l"]), float(g["cy"])), Vector2(float(g["r"]), float(g["cy"])), col, 1.0)
		elif via == "leftHigh" or via == "leftLow":
			var up: bool = via == "leftHigh"
			var ey: float = float(bg["cy"]) + (-LEFT_EXIT if up else LEFT_EXIT)
			var fx: float = roundf((float(bg["l"]) + left_arms) / 2.0)
			_seg(lines, Vector2(float(bg["l"]), ey), Vector2(fx, ey), col, 1.0)
			_seg(lines, Vector2(fx, ey), Vector2(fx, float(g["cy"])), col, 1.0)
			_seg(lines, Vector2(fx, float(g["cy"])), Vector2(float(g["r"]), float(g["cy"])), col, 1.0)
		elif via == "top":
			_up_into(lines, g, float(bg["t"]), col, 1.0)
	_base_bottom(lines, tiers, enterprise)


#The two bottom exits of Base, one either side of its label: the left one splits to its
#categories, the right one runs across and into the left side of its category.
static func _base_bottom(lines: Array[Dictionary], tiers: Dictionary,
		enterprise: bool) -> void:
	var base_col: Color = TreeLayout.base_line_color(enterprise)
	var done_col: Color = TreeLayout.done_color()
	var bg: Dictionary = TreeLayout.geo("base")
	for via: String in ["bl", "br"]:
		var group: Array[Dictionary] = _cats_via(via)
		if group.is_empty():
			continue
		var ex: float = float(bg["cx"]) + (-SIDE_EXIT if via == "bl" else SIDE_EXIT)
		var top: float = INF
		var all_done: bool = true
		for c: Dictionary in group:
			top = minf(top, float(TreeLayout.geo(String(c["id"]))["t"]))
			if not TreeProgress.category_done(String(c["id"]), tiers):
				all_done = false
		var y2: float = top - BAR_LIFT
		var stem: Color = done_col if all_done else base_col
		if via == "bl":
			_down(lines, bg, y2, stem, 1.0, ex)
			for c: Dictionary in group:
				var cat: String = String(c["id"])
				var g: Dictionary = TreeLayout.geo(cat)
				var col: Color = done_col if TreeProgress.category_done(cat, tiers) else base_col
				_seg(lines, Vector2(ex, y2), Vector2(float(g["cx"]), y2), col, 1.0)
				_seg(lines, Vector2(float(g["cx"]), y2), Vector2(float(g["cx"]), float(g["t"])), col, 1.0)
		else:
			var y1: float = float(bg["cy"]) + BR_DROP
			var g0: Dictionary = TreeLayout.geo(String(group[0]["id"]))
			var xd: float = float(g0["l"]) - BR_BACK
			_down(lines, bg, y1, stem, 1.0, ex)
			_seg(lines, Vector2(ex, y1), Vector2(xd, y1), stem, 1.0)
			_seg(lines, Vector2(xd, y1), Vector2(xd, float(g0["cy"])), stem, 1.0)
			_seg(lines, Vector2(xd, float(g0["cy"])), Vector2(float(g0["l"]), float(g0["cy"])), stem, 1.0)


#Category box to the upgrades hanging off it.
static func _kid_lines(lines: Array[Dictionary], tiers: Dictionary, enterprise: bool) -> void:
	var full: float = 1.0 if enterprise else DIM
	for c: Dictionary in TreeLayout.CATS:
		var cat: String = String(c["id"])
		var g: Dictionary = TreeLayout.geo(cat)
		var col: Color = TreeLayout.out_color(cat, tiers, enterprise)
		var side: String = String(c["side"])
		var ks: Array[Dictionary] = []
		for kid: Variant in c["kids"] as Array:
			ks.append(TreeLayout.geo(String(kid)))
		if ks.is_empty():
			continue
		if side == "right" or side == "left":
			_spine(lines, g, ks, side == "right", col, full)
		elif side == "fork":
			var by: float = _min_of(ks, "t") - BAR_LIFT
			_down(lines, g, by, col, full)
			_seg(lines, Vector2(_min_of(ks, "cx"), by), Vector2(_max_of(ks, "cx"), by), col, full)
			for k: Dictionary in ks:
				_seg(lines, Vector2(float(k["cx"]), by), Vector2(float(k["cx"]), float(k["t"])), col, full)
		elif side == "down":
			for k: Dictionary in ks:
				_down(lines, g, float(k["t"]), col, full)
		elif side == "up":
			for k: Dictionary in ks:
				_up_into(lines, k, float(g["t"]), col, full)
		elif side == "upFork":
			var bar: float = roundf((float(g["t"]) + _max_of(ks, "tb")) / 2.0)
			_seg(lines, Vector2(float(g["cx"]), float(g["t"])), Vector2(float(g["cx"]), bar), col, full)
			_seg(lines, Vector2(_min_of(ks, "cx"), bar), Vector2(_max_of(ks, "cx"), bar), col,
				full)
			for k: Dictionary in ks:
				_up_into(lines, k, bar, col, full)


#One spine between a category box and the upgrades on that side.
static func _spine(lines: Array[Dictionary], g: Dictionary, ks: Array[Dictionary], right: bool,
		col: Color, alpha: float) -> void:
	var edge: float = float(g["r"]) if right else float(g["l"])
	var facing: float = _min_of(ks, "l") if right else _max_of(ks, "r")
	var sp: float = (edge + facing) / 2.0
	var low: float = float(g["cy"])
	var high: float = float(g["cy"])
	for k: Dictionary in ks:
		low = minf(low, float(k["cy"]))
		high = maxf(high, float(k["cy"]))
	_seg(lines, Vector2(edge, float(g["cy"])), Vector2(sp, float(g["cy"])), col, alpha)
	_seg(lines, Vector2(sp, low), Vector2(sp, high), col, alpha)
	for k: Dictionary in ks:
		var side: float = float(k["l"]) if right else float(k["r"])
		_seg(lines, Vector2(sp, float(k["cy"])), Vector2(side, float(k["cy"])), col, alpha)


static func _min_of(list: Array[Dictionary], key: String) -> float:
	var out: float = INF
	for d: Dictionary in list:
		out = minf(out, float(d[key]))
	return out


static func _max_of(list: Array[Dictionary], key: String) -> float:
	var out: float = -INF
	for d: Dictionary in list:
		out = maxf(out, float(d[key]))
	return out


#Gated upgrades: the sources converge in the gate lane, then one line runs into the target.
static func _gate_lines(lines: Array[Dictionary], gate_list: Array[Dictionary],
		tiers: Dictionary, enterprise: bool) -> void:
	for id: String in TreeLayout.upgrade_ids():
		var req: Dictionary = UpgradeDefs.req_of(id)
		if req.is_empty():
			continue
		var r: GateRoute = GateRoute.new()
		for src: Variant in req.get("ids", []) as Array:
			r.ids.append(String(src))
		if r.ids.is_empty():
			continue
		r.t = TreeLayout.geo(id)
		r.req = req
		for src: String in r.ids:
			r.srcs.append(TreeLayout.geo(src))
			r.cols.append(TreeLayout.out_color(src, tiers, enterprise))
		var need: int = UpgradeDefs.requirement_need(id)
		var have: int = mini(UpgradeDefs.requirement_have(id, tiers), need)
		r.merged = GuiColors.mix(r.cols)
		r.gate_col = GuiColors.gate_color(TreeProgress.gate_fraction(id, tiers))
		r.in_alpha = 1.0 if enterprise else DIM
		r.out_alpha = 1.0 if UpgradeDefs.requirement_met(id, tiers) and enterprise else DIM
		var lane: Vector2 = _gate_route(lines, r)
		gate_list.append({"id": id, "rect": Rect2(lane - TreeLayout.GATE_BOX / 2.0, TreeLayout.GATE_BOX),
			"have": have, "need": need})


#Chooses the lane for one requirement and draws every leg into it; returns the gate centre.
static func _gate_route(lines: Array[Dictionary], r: GateRoute) -> Vector2:
	var tcx: float = float(r.t["cx"])
	var tcy: float = float(r.t["cy"])
	var right_of: bool = true
	var left_of: bool = true
	var below: bool = true
	for g: Dictionary in r.srcs:
		if tcx - float(g["cx"]) < 2.0 * TreeLayout.GX:
			right_of = false
		if float(g["cx"]) - tcx < 2.0 * TreeLayout.GX:
			left_of = false
		if float(g["cy"]) <= tcy:
			below = false
	if right_of:
		return _route_from_left(lines, r)
	if left_of:
		return _route_from_right(lines, r)
	if below:
		return _route_from_below(lines, r)
	return _route_from_above(lines, r)


#Every source stands two or more columns left of the target: the legs merge in a lane on its left.
static func _route_from_left(lines: Array[Dictionary], r: GateRoute) -> Vector2:
	var t: Dictionary = r.t
	var tops: Array = r.req.get("top_exit", []) as Array
	var exit_dy: Dictionary = r.req.get("exit_dy", {}) as Dictionary
	var tcy: float = float(t["cy"])
	var cx: float = float(t["l"]) - GATE_LANE
	var lane: Vector2 = Vector2(float(t["l"]) - GATE_STEP, tcy)
	var merge: Vector2 = Vector2(cx, tcy)
	for i: int in range(r.srcs.size()):
		var g: Dictionary = r.srcs[i]
		var pts: Array[Vector2] = []
		if tops.has(r.ids[i]):
			pts = [Vector2(float(g["cx"]), float(g["t"])), Vector2(float(g["cx"]), tcy), merge]
		else:
			var dy: float = float(exit_dy.get(r.ids[i], 0))
			pts = [Vector2(float(g["r"]), float(g["cy"]) + dy),
				Vector2(cx, float(g["cy"]) + dy), merge]
		_leg(lines, pts, r.cols[i], r.in_alpha, r.merged)
	_seg(lines, merge, Vector2(lane.x - TreeLayout.GATE_BOX.x / 2.0, tcy), r.merged, r.in_alpha)
	_seg(lines, Vector2(lane.x + TreeLayout.GATE_BOX.x / 2.0, tcy), Vector2(float(t["l"]), tcy),
		r.gate_col, r.out_alpha)
	return lane


#Every source stands two or more columns right of the target: the legs merge in a lane on its right.
static func _route_from_right(lines: Array[Dictionary], r: GateRoute) -> Vector2:
	var t: Dictionary = r.t
	var tcy: float = float(t["cy"])
	var cx: float = float(t["r"]) + GATE_LANE
	var lane: Vector2 = Vector2(float(t["r"]) + GATE_STEP, tcy)
	var merge: Vector2 = Vector2(cx, tcy)
	for i: int in range(r.srcs.size()):
		var g: Dictionary = r.srcs[i]
		_leg(lines, [Vector2(float(g["l"]), float(g["cy"])), Vector2(cx, float(g["cy"])), merge],
			r.cols[i], r.in_alpha, r.merged)
	_seg(lines, merge, Vector2(lane.x + TreeLayout.GATE_BOX.x / 2.0, tcy), r.merged, r.in_alpha)
	_seg(lines, Vector2(lane.x - TreeLayout.GATE_BOX.x / 2.0, tcy), Vector2(float(t["r"]), tcy),
		r.gate_col, r.out_alpha)
	return lane


#Every source sits below the target: the legs merge in a lane under it and one line runs up into it.
static func _route_from_below(lines: Array[Dictionary], r: GateRoute) -> Vector2:
	var t: Dictionary = r.t
	var tcx: float = float(t["cx"])
	var cy: float = float(t["tb"]) + LANE_GAP
	var lane: Vector2 = Vector2(tcx, float(t["tb"]) + LANE_HALF)
	var merge: Vector2 = Vector2(tcx, cy)
	for i: int in range(r.srcs.size()):
		var g: Dictionary = r.srcs[i]
		_leg(lines, [Vector2(float(g["cx"]), float(g["t"])), Vector2(float(g["cx"]), cy), merge],
			r.cols[i], r.in_alpha, r.merged)
	_seg(lines, merge, Vector2(tcx, lane.y + TreeLayout.GATE_BOX.y / 2.0), r.merged, r.in_alpha)
	_up_into(lines, t, lane.y - TreeLayout.GATE_BOX.y / 2.0, r.gate_col, r.out_alpha)
	return lane


#Any other spread of sources: the legs merge in a lane over the target and one line drops into it.
static func _route_from_above(lines: Array[Dictionary], r: GateRoute) -> Vector2:
	var t: Dictionary = r.t
	var sides: Array = r.req.get("side_exit", []) as Array
	var tcx: float = float(t["cx"])
	var cy: float = float(t["t"]) - LANE_GAP
	if not sides.is_empty():
		cy = float(TreeLayout.geo(String(sides[0]))["cy"])
	var lane: Vector2 = Vector2(tcx, float(t["t"]) - LANE_HALF)
	var merge: Vector2 = Vector2(tcx, cy)
	for i: int in range(r.srcs.size()):
		var g: Dictionary = r.srcs[i]
		var left_side: bool = float(g["cx"]) < tcx
		var face: float = float(g["r"]) if left_side else float(g["l"])
		if sides.has(r.ids[i]) or absf(float(g["cy"]) - cy) < 2.0:
			_leg(lines, [Vector2(face, float(g["cy"])), Vector2(tcx, float(g["cy"])), merge], r.cols[i],
				r.in_alpha, r.merged)
			continue
		if float(g["b"]) + float(g["stub"]) > cy:
			var side_lane: float = float(t["r"]) + GATE_LANE
			if left_side:
				side_lane = float(t["l"]) - GATE_LANE
			_leg(lines, [Vector2(face, float(g["cy"])), Vector2(side_lane, float(g["cy"])),
				Vector2(side_lane, cy), merge], r.cols[i], r.in_alpha, r.merged)
			continue
		_seg(lines, Vector2(float(g["cx"]), float(g["b"])),
			Vector2(float(g["cx"]), float(g["b"]) + float(g["stub"])), r.cols[i], r.in_alpha)
		_leg(lines, [Vector2(float(g["cx"]), float(g["tb"])), Vector2(float(g["cx"]), cy), merge], r.cols[i],
			r.in_alpha, r.merged)
	_seg(lines, merge, Vector2(tcx, lane.y - TreeLayout.GATE_BOX.y / 2.0), r.merged, r.in_alpha)
	_seg(lines, Vector2(tcx, lane.y + TreeLayout.GATE_BOX.y / 2.0), Vector2(tcx, float(t["t"])), r.gate_col,
		r.out_alpha)
	return lane


#One source leg: its own colour all the way, fading into the merged colour on its last segment.
static func _leg(lines: Array[Dictionary], pts: Array[Vector2], c: Color, alpha: float,
		merged: Color) -> void:
	var kept: Array[Vector2] = []
	for p: Vector2 in pts:
		if kept.is_empty() or kept[kept.size() - 1] != p:
			kept.append(p)
	var last: int = kept.size() - 2
	for i: int in range(kept.size() - 1):
		_seg2(lines, kept[i], kept[i + 1], c, alpha, merged if i == last else c)
