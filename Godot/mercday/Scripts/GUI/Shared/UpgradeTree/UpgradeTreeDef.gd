class_name UpgradeTreeDef
extends Resource

#Everything about an upgrade tree that holds still while it is shown: the world, the blocks, the category
#boxes, the edges, the gates and the words the parts print. Coordinates are content space; lift moves them all down
#once. With a grid pitch, layout() places every block and box from its cell, closes up stacks, frames home_ids and
#seats the gates.

@export var world_size: Vector2 = Vector2(1600.0, 1200.0)
@export var lift: float = 0.0
#The block every branch starts from; "" for none. It takes no click and shows the plain card.
@export var root_id: String = ""
@export var metrics: TreeMetrics = TreeMetrics.new()
@export var nodes: Array[TreeNodeDef] = []
@export var categories: Array[TreeCategoryDef] = []
@export var gates: Array[TreeGateDef] = []
@export var edges: Array[TreeEdgeDef] = []
#Content point of cell (0, 0) and the step of one cell; a zero pitch keeps the centers as given.
@export var grid_origin: Vector2 = Vector2.ZERO
@export var grid_pitch: Vector2 = Vector2.ZERO
#Optional y of rows 0, 1, 2 and so on; a fractional row sits between two listed rows, a row past the list steps on by
#grid_pitch.y. Empty puts row r at grid_origin.y + r * grid_pitch.y.
@export var row_ys: PackedFloat32Array = PackedFloat32Array()
#When set, the first view centres on the box around these blocks and category boxes, captions included.
@export var home_ids: PackedStringArray = PackedStringArray()
#The content point the first view centres on.
@export var home_center: Vector2 = Vector2.ZERO
#At 0 or more the first view puts home_center.y this far below the frame top instead of centring it.
@export var home_top: float = -1.0
#False hides the minus button of the level dialog.
@export var lowers: bool = true

@export_group("Words")
#Printed after every amount that carries the cost glyph.
@export var cost_suffix: String = ""
@export var cat_kind: String = ""
@export var gate_kind: String = ""
#Printed after the owned count in the category card.
@export var owned_suffix: String = ""
@export var next_label: String = ""
@export var dialog_head: String = ""
@export var close_tip: String = ""
@export var link_label: String = ""
@export var meter_label: String = ""

var _node_index: Dictionary = {}
var _cat_index: Dictionary = {}


func node(id: String) -> TreeNodeDef:
	_index()
	return _node_index.get(id, null) as TreeNodeDef


func category(id: String) -> TreeCategoryDef:
	_index()
	return _cat_index.get(id, null) as TreeCategoryDef


func node_ids() -> Array[String]:
	var out: Array[String] = []
	for n: TreeNodeDef in nodes:
		out.append(n.id)
	return out


func cat_ids() -> Array[String]:
	var out: Array[String] = []
	for c: TreeCategoryDef in categories:
		out.append(c.id)
	return out


func is_root(id: String) -> bool:
	return root_id != "" and id == root_id


#True for every block a level dialog can open on.
func has_upgrade(id: String) -> bool:
	return node(id) != null and not is_root(id)


func node_rect(id: String) -> Rect2:
	var n: TreeNodeDef = node(id)
	return Rect2() if n == null else n.rect()


func cat_rect(id: String) -> Rect2:
	var c: TreeCategoryDef = category(id)
	var at: Vector2 = Vector2.ZERO if c == null else c.center
	return Rect2(at - metrics.cat_box / 2.0, metrics.cat_box)


#Edges of one block or category box: l, r, t, b, centre cx and cy, tb under its caption, stub the leg off its bottom.
func box(id: String) -> Dictionary:
	var n: TreeNodeDef = node(id)
	if n != null:
		var half: float = n.side / 2.0
		return {"cx": n.center.x, "cy": n.center.y, "l": n.center.x - half, "r": n.center.x + half,
			"t": n.center.y - half, "b": n.center.y + half, "tb": n.center.y + half + metrics.label_drop,
			"stub": metrics.node_stub}
	var c: TreeCategoryDef = category(id)
	if c == null:
		return {}
	var p: Vector2 = c.center
	return {"cx": p.x, "cy": p.y, "l": p.x - metrics.cat_box.x / 2.0, "r": p.x + metrics.cat_box.x / 2.0,
		"t": p.y - metrics.cat_box.y / 2.0, "b": p.y + metrics.cat_box.y / 2.0, "tb": p.y + metrics.cat_total_drop,
		"stub": metrics.cat_stub}


func is_cat(id: String) -> bool:
	return category(id) != null


func add_category(id: String, title: String, desc: String, icon_id: String, cell: Vector2) -> TreeCategoryDef:
	var c: TreeCategoryDef = TreeCategoryDef.new()
	c.id = id
	c.title = title
	c.desc = desc
	c.icon_id = icon_id
	c.cell = cell
	categories.append(c)
	return c


func add_gate(id: String, need: int, sources: Array) -> TreeGateDef:
	var g: TreeGateDef = TreeGateDef.new()
	g.id = id
	g.need = need
	g.sources = PackedStringArray(sources)
	gates.append(g)
	return g


#Appends one edge; shape maps TreeEdgeDef property names to values and anything it leaves out keeps its default.
func link(src: String, dst: String, shape: Dictionary = {}) -> TreeEdgeDef:
	var e: TreeEdgeDef = TreeEdgeDef.new()
	e.from = src
	e.to = dst
	for key: Variant in shape:
		e.set(StringName(key), shape[key])
	edges.append(e)
	return e


#One edge of the same shape from src to each of dsts, in order.
func fan(src: String, dsts: Array, shape: Dictionary = {}) -> Array[TreeEdgeDef]:
	var out: Array[TreeEdgeDef] = []
	for dst: Variant in dsts:
		out.append(link(src, String(dst), shape))
	return out


#One edge of the same shape from each id to the next.
func chain(ids: Array, shape: Dictionary = {}) -> Array[TreeEdgeDef]:
	var out: Array[TreeEdgeDef] = []
	for i: int in range(1, ids.size()):
		out.append(link(String(ids[i - 1]), String(ids[i]), shape))
	return out


#Spine edges down the given side of src, one arm to each of dsts.
func lane(src: String, dsts: Array, side: StringName, shape: Dictionary = {}) -> Array[TreeEdgeDef]:
	return fan(src, dsts, shape.merged({"route": &"spine", "exit": side}, true))


#Content point of a grid cell.
func cell_point(cell: Vector2) -> Vector2:
	return Vector2(grid_origin.x + cell.x * grid_pitch.x, _row_y(cell.y))


#Places blocks and boxes from their cells, frames home_ids and seats the gates. Safe to run more than once.
func layout() -> void:
	_node_index.clear()
	_cat_index.clear()
	if grid_pitch != Vector2.ZERO:
		var rows: Dictionary = _stack_rows()
		for n: TreeNodeDef in nodes:
			var cell: Vector2 = n.cell
			if rows.has(n.id):
				cell.y = float(rows[n.id])
			n.center = cell_point(cell)
		for c: TreeCategoryDef in categories:
			c.center = cell_point(c.cell)
	if not home_ids.is_empty():
		_frame_home()
	TreeRouter.seat_gates(self)


func _row_y(row: float) -> float:
	if row_ys.is_empty():
		return grid_origin.y + row * grid_pitch.y
	var last: int = row_ys.size() - 1
	if row >= float(last):
		return float(row_ys[last]) + (row - float(last)) * grid_pitch.y
	if row <= 0.0:
		return float(row_ys[0]) + row * grid_pitch.y
	var low: int = floori(row)
	var t: float = row - float(low)
	return lerpf(float(row_ys[low]), float(row_ys[low + 1]), t)


#Block id -> row for every block in a stack: the row of the first block of the stack, then one more for each after it.
func _stack_rows() -> Dictionary:
	var next: Dictionary = {}
	var out: Dictionary = {}
	for n: TreeNodeDef in nodes:
		if n.stack == &"":
			continue
		var row: float = float(next.get(n.stack, n.cell.y))
		out[n.id] = row
		next[n.stack] = row + 1.0
	return out


func _frame_home() -> void:
	var l: float = INF
	var r: float = -INF
	var t: float = INF
	var tb: float = -INF
	for id: String in home_ids:
		var g: Dictionary = box(id)
		if g.is_empty():
			continue
		l = minf(l, float(g["l"]))
		r = maxf(r, float(g["r"]))
		t = minf(t, float(g["t"]))
		tb = maxf(tb, float(g["tb"]))
	if l <= r:
		home_center = Vector2((l + r) / 2.0, (t + tb) / 2.0)


func home_pan(view: Vector2) -> Vector2:
	if home_top >= 0.0:
		return Vector2(view.x / 2.0 - home_center.x, home_top - home_center.y - lift)
	return Vector2(view.x / 2.0 - home_center.x, view.y / 2.0 - home_center.y - lift)


#The pan that puts one block in the middle of the frame.
func focus_pan(id: String, view: Vector2) -> Vector2:
	var n: TreeNodeDef = node(id)
	var c: Vector2 = Vector2.ZERO if n == null else n.center
	return Vector2(view.x / 2.0 - c.x, view.y / 2.0 - c.y - lift)


func clamp_pan(pan: Vector2, view: Vector2) -> Vector2:
	var m: float = metrics.pan_margin
	return Vector2(clampf(pan.x, view.x - world_size.x - m, m), clampf(pan.y, view.y - world_size.y - m, m))


func _index() -> void:
	if _node_index.size() == nodes.size() and _cat_index.size() == categories.size():
		return
	_node_index.clear()
	_cat_index.clear()
	for n: TreeNodeDef in nodes:
		_node_index[n.id] = n
	for c: TreeCategoryDef in categories:
		_cat_index[c.id] = c
