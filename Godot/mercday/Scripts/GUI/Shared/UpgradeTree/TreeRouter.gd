class_name TreeRouter
extends RefCounted

#Routes and colours every connector of an upgrade tree from the edges and gates of its def and the state in its
#model. A line row is {points: PackedVector2Array([a, b]), color_a, color_b, alpha}, one row per straight segment.
#Edges draw in def order, a spine or bus at its first edge, then the gates. A block leaves in its level colour (the
#closed gate colour while unbuilt), a category box in its progress colour (the lit colour while empty); a shared stem
#takes the colour all its arms agree on, the lit colour otherwise. Legs into a gate fade to the mix of their sources.


class Run:
	var def: UpgradeTreeDef
	var m: TreeMetrics
	var out: Array[Dictionary] = []

	func _init(tree_def: UpgradeTreeDef) -> void:
		def = tree_def
		m = tree_def.metrics


#Every line of the tree in its current state.
static func lines(model: UpgradeTreeModel) -> Array[Dictionary]:
	var r: Run = Run.new(model.def)
	var drawn: Dictionary = {}
	for e: TreeEdgeDef in model.def.edges:
		if r.def.box(e.from).is_empty() or r.def.box(e.to).is_empty():
			continue
		if e.route == &"elbow":
			_elbow(r, e, edge_color(model, e), _alpha(model, e))
			continue
		var key: String = _group_key(e)
		if drawn.has(key):
			continue
		drawn[key] = true
		var group: Array[TreeEdgeDef] = _group(model.def, key)
		var cols: Array[Color] = []
		for g: TreeEdgeDef in group:
			cols.append(edge_color(model, g))
		var stem: Color = _agreed(cols, model.lit)
		if e.route == &"spine":
			_spine(r, group, cols, stem, _alpha(model, e))
		else:
			_bus(r, group, cols, stem, _alpha(model, e))
	for g: TreeGateDef in model.def.gates:
		_gate(r, model, g)
	return r.out


#Gate rows of the current state: {id, rect, have, need}.
static func gates(model: UpgradeTreeModel) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: TreeGateDef in model.def.gates:
		out.append({"id": g.id, "rect": g.rect, "have": mini(model.gate_have(g.id), g.need), "need": g.need})
	return out


#Fills the rect of every gate from the def geometry alone.
static func seat_gates(def: UpgradeTreeDef) -> void:
	for g: TreeGateDef in def.gates:
		var r: Run = Run.new(def)
		var t: Dictionary = def.box(g.id)
		if t.is_empty() or g.sources.is_empty():
			continue
		var cols: Array[Color] = []
		cols.resize(g.sources.size())
		cols.fill(Color.WHITE)
		var lane: Vector2 = _gate_route(r, g, cols, Color.WHITE, Color.WHITE, 1.0, 1.0)
		g.rect = Rect2(lane - def.metrics.gate_box / 2.0, def.metrics.gate_box)


#The colour a line takes leaving one block or category box.
static func out_color(model: UpgradeTreeModel, id: String) -> Color:
	if model.def.is_cat(id):
		var c: TreeCategoryState = model.cat(id)
		return GuiColors.cat_color(c.progress) if c.have > 0 else model.lit
	var n: TreeNodeState = model.node(id)
	if n.level > 0:
		return GuiColors.tier_color(n.level - 1, maxi(1, n.max_level))
	return GuiColors.gate_color(0.0)


static func is_done(model: UpgradeTreeModel, id: String) -> bool:
	if model.def.is_cat(id):
		var c: TreeCategoryState = model.cat(id)
		return c.total > 0 and c.have >= c.total
	var n: TreeNodeState = model.node(id)
	return n.max_level > 0 and n.level >= n.max_level


static func edge_color(model: UpgradeTreeModel, e: TreeEdgeDef) -> Color:
	if e.color == &"lit":
		return model.lit
	if e.color == &"done":
		return GuiColors.cat_color(1.0) if is_done(model, e.to) else model.lit
	return out_color(model, e.from)


static func _alpha(model: UpgradeTreeModel, e: TreeEdgeDef) -> float:
	return model.def.metrics.dim if e.dims and not model.open else 1.0


static func _agreed(cols: Array[Color], fallback: Color) -> Color:
	for c: Color in cols:
		if c != cols[0]:
			return fallback
	return fallback if cols.is_empty() else cols[0]


static func _group_key(e: TreeEdgeDef) -> String:
	return "%s|%s|%s|%s" % [e.from, e.route, e.exit, e.exit_offset]


static func _group(def: UpgradeTreeDef, key: String) -> Array[TreeEdgeDef]:
	var out: Array[TreeEdgeDef] = []
	for e: TreeEdgeDef in def.edges:
		if e.route != &"elbow" and _group_key(e) == key and not def.box(e.to).is_empty():
			out.append(e)
	return out


static func _seg(r: Run, a: Vector2, b: Vector2, c: Color, o: float, c2: Variant = null) -> void:
	if a.x == b.x and a.y == b.y:
		return
	var last: Color = c if c2 == null else c2 as Color
	r.out.append({"points": PackedVector2Array([a, b]), "color_a": c, "color_b": last, "alpha": o})


#Draws a polyline, dropping repeated points and, when joined, collinear ones; the last segment fades to fade_to.
static func _path(r: Run, pts: Array[Vector2], c: Color, o: float, fade_to: Variant = null, joined: bool = true) -> void:
	var kept: Array[Vector2] = []
	for p: Vector2 in pts:
		if not kept.is_empty() and kept[kept.size() - 1] == p:
			continue
		if joined and kept.size() >= 2:
			var a: Vector2 = kept[kept.size() - 2]
			var b: Vector2 = kept[kept.size() - 1]
			if (a.x == b.x and b.x == p.x) or (a.y == b.y and b.y == p.y):
				kept[kept.size() - 1] = p
				continue
		kept.append(p)
	var last: int = kept.size() - 2
	for i: int in range(kept.size() - 1):
		_seg(r, kept[i], kept[i + 1], c, o, fade_to if i == last else null)


#The stub off the bottom of a box; the line resumes under the caption at tb.
static func _stub(r: Run, g: Dictionary, x: float, c: Color, o: float) -> void:
	_seg(r, Vector2(x, float(g["b"])), Vector2(x, float(g["b"]) + float(g["stub"])), c, o)


static func _is_upright(side: StringName) -> bool:
	return side == &"top" or side == &"bottom"


static func _elbow(r: Run, e: TreeEdgeDef, c: Color, o: float) -> void:
	var a: Dictionary = r.def.box(e.from)
	var b: Dictionary = r.def.box(e.to)
	var s: Vector2
	match e.exit:
		&"top":
			s = Vector2(float(a["cx"]) + e.exit_offset, float(a["t"]))
		&"left":
			s = Vector2(float(a["l"]), float(a["cy"]) + e.exit_offset)
		&"right":
			s = Vector2(float(a["r"]), float(a["cy"]) + e.exit_offset)
		_:
			_stub(r, a, float(a["cx"]) + e.exit_offset, c, o)
			s = Vector2(float(a["cx"]) + e.exit_offset, float(a["tb"]))
	var d: Vector2
	match e.enter:
		&"bottom":
			d = Vector2(float(b["cx"]), float(b["tb"]))
		&"left":
			d = Vector2(float(b["l"]), float(b["cy"]))
		&"right":
			d = Vector2(float(b["r"]), float(b["cy"]))
		_:
			d = Vector2(float(b["cx"]), float(b["t"]))
	var turn: float = -1.0 if e.exit == &"top" else 1.0
	var pts: Array[Vector2] = [s]
	if _is_upright(e.exit) and _is_upright(e.enter):
		if not is_equal_approx(s.x, d.x):
			var by: float = (s.y + d.y) / 2.0 if e.bend < 0.0 else s.y + turn * e.bend
			pts.append_array([Vector2(s.x, by), Vector2(d.x, by)])
	elif _is_upright(e.exit):
		if e.bend >= 0.0:
			var lx: float = (float(a["cx"]) + float(b["cx"])) / 2.0
			if e.lane >= 0.0:
				lx = d.x - e.lane if e.enter == &"left" else d.x + e.lane
			var y: float = s.y + turn * e.bend
			pts.append_array([Vector2(s.x, y), Vector2(lx, y), Vector2(lx, d.y)])
		else:
			pts.append(Vector2(s.x, d.y))
	elif not _is_upright(e.enter):
		if s.y != d.y:
			var x: float = roundf((s.x + d.x) / 2.0)
			if e.lane >= 0.0:
				x = d.x - e.lane if e.enter == &"left" else d.x + e.lane
			pts.append_array([Vector2(x, s.y), Vector2(x, d.y)])
	else:
		pts.append(Vector2(d.x, s.y))
	pts.append(d)
	_path(r, pts, c, o)
	if e.enter == &"bottom":
		_stub(r, b, float(b["cx"]), c, o)


#One upright line beside the source, one arm across to each target.
static func _spine(r: Run, group: Array[TreeEdgeDef], cols: Array[Color], stem: Color, o: float) -> void:
	var first: TreeEdgeDef = group[0]
	var g: Dictionary = r.def.box(first.from)
	var right: bool = first.exit != &"left"
	var edge: float = float(g["r"]) if right else float(g["l"])
	var facing: float = INF if right else -INF
	var low: float = float(g["cy"])
	var high: float = float(g["cy"])
	for e: TreeEdgeDef in group:
		var k: Dictionary = r.def.box(e.to)
		facing = minf(facing, float(k["l"])) if right else maxf(facing, float(k["r"]))
		low = minf(low, float(k["cy"]))
		high = maxf(high, float(k["cy"]))
	var sp: float = (edge + facing) / 2.0
	_seg(r, Vector2(edge, float(g["cy"])), Vector2(sp, float(g["cy"])), stem, o)
	_seg(r, Vector2(sp, low), Vector2(sp, high), stem, o)
	for i: int in range(group.size()):
		var k: Dictionary = r.def.box(group[i].to)
		var face: float = float(k["l"]) if right else float(k["r"])
		_seg(r, Vector2(sp, float(k["cy"])), Vector2(face, float(k["cy"])), cols[i], o)


#One stem to a bar across the targets, one drop to each. A bar below rises up into each target's caption.
static func _bus(r: Run, group: Array[TreeEdgeDef], cols: Array[Color], stem: Color, o: float) -> void:
	var first: TreeEdgeDef = group[0]
	var g: Dictionary = r.def.box(first.from)
	var x: float = float(g["cx"]) + first.exit_offset
	var ks: Array[Dictionary] = []
	for e: TreeEdgeDef in group:
		ks.append(r.def.box(e.to))
	var up: bool = first.exit == &"top"
	var y: float
	if up:
		var deepest: float = _max_of(ks, "tb")
		y = deepest + first.bend if first.bend >= 0.0 else roundf((float(g["t"]) + deepest) / 2.0)
		_seg(r, Vector2(x, float(g["t"])), Vector2(x, y), stem, o)
	else:
		y = _min_of(ks, "t") - (first.bend if first.bend >= 0.0 else r.m.bus_gap)
		_stub(r, g, x, stem, o)
		if y > float(g["tb"]):
			_seg(r, Vector2(x, float(g["tb"])), Vector2(x, y), stem, o)
	var shared: bool = _agreed(cols, Color(0, 0, 0, 0)) == stem and not cols.is_empty()
	if shared:
		_seg(r, Vector2(minf(x, _min_of(ks, "cx")), y), Vector2(maxf(x, _max_of(ks, "cx")), y), stem, o)
	for i: int in range(ks.size()):
		var k: Dictionary = ks[i]
		var kx: float = float(k["cx"])
		if not shared:
			_seg(r, Vector2(x, y), Vector2(kx, y), cols[i], o)
		if not up:
			_seg(r, Vector2(kx, y), Vector2(kx, float(k["t"])), cols[i], o)
			continue
		if y > float(k["tb"]):
			_seg(r, Vector2(kx, y), Vector2(kx, float(k["tb"])), cols[i], o)
		_stub(r, k, kx, cols[i], o)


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


#One gate leg: its source colour, fading into the merged colour on its last segment.
static func _leg(r: Run, pts: Array[Vector2], c: Color, o: float, merged: Color) -> void:
	_path(r, pts, c, o, merged, false)


static func _gate(r: Run, model: UpgradeTreeModel, g: TreeGateDef) -> void:
	if r.def.box(g.id).is_empty() or g.sources.is_empty():
		return
	var cols: Array[Color] = []
	for src: String in g.sources:
		cols.append(out_color(model, src))
	var have: int = mini(model.gate_have(g.id), g.need)
	var fraction: float = 1.0 if g.need <= 0 else float(have) / float(g.need)
	var in_alpha: float = 1.0 if model.open else r.m.dim
	var out_alpha: float = 1.0 if have >= g.need and model.open else r.m.dim
	_gate_route(r, g, cols, GuiColors.mix(cols), GuiColors.gate_color(fraction), in_alpha, out_alpha)


#Picks the lane for one gate and draws every leg into it; returns the gate centre.
static func _gate_route(r: Run, g: TreeGateDef, cols: Array[Color], merged: Color, gate_col: Color,
		in_alpha: float, out_alpha: float) -> Vector2:
	var t: Dictionary = r.def.box(g.id)
	var srcs: Array[Dictionary] = []
	for src: String in g.sources:
		srcs.append(r.def.box(src))
	var tcx: float = float(t["cx"])
	var tcy: float = float(t["cy"])
	var right_of: bool = true
	var left_of: bool = true
	var below: bool = true
	for s: Dictionary in srcs:
		if tcx - float(s["cx"]) < r.m.gate_reach:
			right_of = false
		if float(s["cx"]) - tcx < r.m.gate_reach:
			left_of = false
		if float(s["cy"]) <= tcy:
			below = false
	var box: Vector2 = r.m.gate_box
	if right_of or left_of:
		var dir: float = -1.0 if right_of else 1.0
		var face: float = float(t["l"]) if right_of else float(t["r"])
		var cx: float = face + dir * r.m.gate_lane
		var lane: Vector2 = Vector2(face + dir * r.m.gate_step, tcy)
		var merge: Vector2 = Vector2(cx, tcy)
		for i: int in range(srcs.size()):
			var s: Dictionary = srcs[i]
			var pts: Array[Vector2] = []
			if right_of and g.top_exit.has(g.sources[i]):
				pts = [Vector2(float(s["cx"]), float(s["t"])), Vector2(float(s["cx"]), tcy), merge]
			else:
				var dy: float = float(g.exit_dy.get(g.sources[i], 0)) if right_of else 0.0
				var leave: float = float(s["r"]) if right_of else float(s["l"])
				pts = [Vector2(leave, float(s["cy"]) + dy), Vector2(cx, float(s["cy"]) + dy), merge]
			_leg(r, pts, cols[i], in_alpha, merged)
		_seg(r, merge, Vector2(lane.x + dir * box.x / 2.0, tcy), merged, in_alpha)
		_seg(r, Vector2(lane.x - dir * box.x / 2.0, tcy), Vector2(face, tcy), gate_col, out_alpha)
		return lane
	if below:
		var cy: float = float(t["tb"]) + r.m.lane_gap
		var lane_b: Vector2 = Vector2(tcx, float(t["tb"]) + r.m.lane_half)
		var merge_b: Vector2 = Vector2(tcx, cy)
		for i: int in range(srcs.size()):
			var s: Dictionary = srcs[i]
			_leg(r, [Vector2(float(s["cx"]), float(s["t"])), Vector2(float(s["cx"]), cy), merge_b], cols[i],
				in_alpha, merged)
		_seg(r, merge_b, Vector2(tcx, lane_b.y + box.y / 2.0), merged, in_alpha)
		var top: float = lane_b.y - box.y / 2.0
		if top > float(t["tb"]):
			_seg(r, Vector2(tcx, top), Vector2(tcx, float(t["tb"])), gate_col, out_alpha)
		_stub(r, t, tcx, gate_col, out_alpha)
		return lane_b
	return _from_above(r, g, srcs, cols, merged, gate_col, in_alpha, out_alpha)


#Any other spread of sources: the legs merge in a lane over the target and one line drops into it.
static func _from_above(r: Run, g: TreeGateDef, srcs: Array[Dictionary], cols: Array[Color], merged: Color,
		gate_col: Color, in_alpha: float, out_alpha: float) -> Vector2:
	var t: Dictionary = r.def.box(g.id)
	var tcx: float = float(t["cx"])
	var cy: float = float(t["t"]) - r.m.lane_gap
	if not g.side_exit.is_empty():
		cy = float(r.def.box(g.side_exit[0])["cy"])
	var lane: Vector2 = Vector2(tcx, float(t["t"]) - r.m.lane_half)
	var merge: Vector2 = Vector2(tcx, cy)
	for i: int in range(srcs.size()):
		var s: Dictionary = srcs[i]
		var left_side: bool = float(s["cx"]) < tcx
		var face: float = float(s["r"]) if left_side else float(s["l"])
		if g.side_exit.has(g.sources[i]) or absf(float(s["cy"]) - cy) < 2.0:
			_leg(r, [Vector2(face, float(s["cy"])), Vector2(tcx, float(s["cy"])), merge], cols[i], in_alpha, merged)
			continue
		if float(s["b"]) + float(s["stub"]) > cy:
			var side_lane: float = float(t["l"]) - r.m.gate_lane if left_side else float(t["r"]) + r.m.gate_lane
			_leg(r, [Vector2(face, float(s["cy"])), Vector2(side_lane, float(s["cy"])), Vector2(side_lane, cy), merge],
				cols[i], in_alpha, merged)
			continue
		_stub(r, s, float(s["cx"]), cols[i], in_alpha)
		_leg(r, [Vector2(float(s["cx"]), float(s["tb"])), Vector2(float(s["cx"]), cy), merge], cols[i], in_alpha,
			merged)
	_seg(r, merge, Vector2(tcx, lane.y - r.m.gate_box.y / 2.0), merged, in_alpha)
	_seg(r, Vector2(tcx, lane.y + r.m.gate_box.y / 2.0), Vector2(tcx, float(t["t"])), gate_col, out_alpha)
	return lane
