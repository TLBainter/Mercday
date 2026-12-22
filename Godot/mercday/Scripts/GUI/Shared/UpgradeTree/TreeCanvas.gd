class_name TreeCanvas extends Control

#The world an upgrade tree stands on: one draw pass for every line the router lays out from the def and the state,
#and one child per block, category box and requirement gate. The world keeps the fixed size the def names, so the tree
#never reflows; the tree slides this node around behind the frame. Content coordinates come out of the def and this
#node adds its lift once.

signal block_pressed(id: String)
#kind is "block", "cat" or "gate"; an empty kind means the pointer left.
signal hover_changed(kind: String, key: String)
signal sound(cue: StringName, control: Control, value: float)

var model: UpgradeTreeModel = null
var _lines: Array[Dictionary] = []
var _blocks: Dictionary = {}
var _boxes: Dictionary = {}
var _gates: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build()
	model.changed.connect(refresh)
	model.rebuilt.connect(_rebuild)
	refresh()


func connectors() -> Array[Dictionary]:
	return _lines


func block(id: String) -> TreeNodeTile:
	return _blocks.get(id, null) as TreeNodeTile


func cat_box(cat: String) -> TreeCategoryBox:
	return _boxes.get(cat, null) as TreeCategoryBox


func gate(id: String) -> TreeGate:
	return _gates.get(id, null) as TreeGate


func block_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in _blocks:
		out.append(String(key))
	return out


func gate_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in _gates:
		out.append(String(key))
	return out


#Where one block sits in this node's own space.
func block_position(id: String) -> Vector2:
	return model.def.node_rect(id).position + Vector2(0.0, model.def.lift)


#Routes the lines of the current state and hands it to every child.
func refresh() -> void:
	_lines = TreeRouter.lines(model)
	for id: String in gate_ids():
		var node: TreeGate = gate(id)
		node.setup(id, model.gate_have(id), node.need)
	for id: String in block_ids():
		block(id).refresh()
	for cat: String in _boxes:
		cat_box(cat).refresh()
	queue_redraw()


func _rebuild() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_blocks.clear()
	_boxes.clear()
	_gates.clear()
	_build()
	refresh()


func _build() -> void:
	var def: UpgradeTreeDef = model.def
	custom_minimum_size = def.world_size
	size = def.world_size
	var lift: Vector2 = Vector2(0.0, def.lift)
	for c: TreeCategoryDef in def.categories:
		var box: TreeCategoryBox = TreeCategoryBox.new()
		box.name = "Cat_" + c.id
		box.setup(model, c.id)
		add_child(box)
		box.position = def.cat_rect(c.id).position + lift
		box.mouse_entered.connect(_on_enter.bind("cat", c.id))
		box.mouse_exited.connect(_on_exit)
		_boxes[c.id] = box
	for g: TreeGateDef in def.gates:
		var node: TreeGate = TreeGate.new()
		node.name = "Gate_" + g.id
		node.box_size = def.metrics.gate_box
		node.clock = model.pulse
		add_child(node)
		node.setup(g.id, 0, g.need)
		node.position = g.rect.position + lift
		node.mouse_entered.connect(_on_enter.bind("gate", g.id))
		node.mouse_exited.connect(_on_exit)
		_gates[g.id] = node
	for n: TreeNodeDef in def.nodes:
		var tile: TreeNodeTile = TreeNodeTile.new()
		tile.name = "Block_" + n.id
		tile.setup(model, n.id)
		add_child(tile)
		tile.position = block_position(n.id)
		tile.pressed_block.connect(block_pressed.emit)
		tile.sound.connect(sound.emit)
		tile.mouse_entered.connect(_on_enter.bind("block", n.id))
		tile.mouse_exited.connect(_on_exit)
		_blocks[n.id] = tile


func _on_enter(kind: String, key: String) -> void:
	hover_changed.emit(kind, key)


func _on_exit() -> void:
	hover_changed.emit("", "")


func _draw() -> void:
	var lift: Vector2 = Vector2(0.0, model.def.lift)
	var width: float = model.def.metrics.line_width
	for row: Dictionary in _lines:
		var points: PackedVector2Array = row["points"]
		if points.size() < 2:
			continue
		var a: Vector2 = points[0] + lift
		var b: Vector2 = points[points.size() - 1] + lift
		var first: Color = row["color_a"]
		var last: Color = row["color_b"]
		var ca: Color = GuiColors.fade(first, float(row["alpha"]))
		var cb: Color = GuiColors.fade(last, float(row["alpha"]))
		if ca == cb:
			draw_rect(bar_rect(a, b, width), ca)
			continue
		draw_polygon(quad_points(a, b, width), _blend(ca, cb))


#A band of width along one axis aligned segment.
static func bar_rect(a: Vector2, b: Vector2, width: float = TreeMetrics.DEFAULT_LINE_WIDTH) -> Rect2:
	var half: float = width / 2.0
	if absf(a.y - b.y) < absf(a.x - b.x):
		return Rect2(minf(a.x, b.x), a.y - half, absf(b.x - a.x), width)
	return Rect2(a.x - half, minf(a.y, b.y) - half, width, absf(b.y - a.y) + width)


#The same band as a quad, so a two colour segment can be drawn as a gradient polygon.
static func quad_points(a: Vector2, b: Vector2, width: float = TreeMetrics.DEFAULT_LINE_WIDTH) -> PackedVector2Array:
	var half: float = width / 2.0
	if absf(a.y - b.y) < absf(a.x - b.x):
		return PackedVector2Array([Vector2(a.x, a.y - half), Vector2(a.x, a.y + half),
			Vector2(b.x, b.y + half), Vector2(b.x, b.y - half)])
	var rise: float = -half if a.y <= b.y else half
	return PackedVector2Array([Vector2(a.x - half, a.y + rise), Vector2(a.x + half, a.y + rise),
		Vector2(b.x + half, b.y - rise), Vector2(b.x - half, b.y - rise)])


func _blend(ca: Color, cb: Color) -> PackedColorArray:
	return PackedColorArray([ca, ca, cb, cb])
