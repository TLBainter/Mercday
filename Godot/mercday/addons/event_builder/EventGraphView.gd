@tool
class_name EventGraphView extends GraphEdit

#The nodes of an event script as boxes in node order. Each box has one input and the outputs next, go, to and one
#per branch; a link drawn from go, to or a branch output to a labelled box sets that field, removing one clears it.
#Positions are layout only: a column per node, and a branch target sits one row down per branch.

signal node_picked(index: int)
signal node_dropped(index: int)
signal edited
signal refused(text: String)

const COLUMN_W: float = 260.0
const ROW_H: float = 150.0
const BOX_W: float = 220.0
const TEXT_CHARS: int = 60
const PORT_NEXT: int = 0
const PORT_GO: int = 1
const PORT_TO: int = 2
const PORT_BRANCH: int = 3
const LINK_COLOR: Color = Color("#e0b040")

var script_data: EventScript = null
var rows: Dictionary = {}


func _ready() -> void:
	right_disconnects = true
	if not connection_request.is_connected(_on_connection_request):
		connection_request.connect(_on_connection_request)
		disconnection_request.connect(_on_disconnection_request)
		node_selected.connect(_on_node_selected)
		node_deselected.connect(_on_node_deselected)


func show_script(script: EventScript, sheet_rows: Dictionary) -> void:
	script_data = script
	rows = sheet_rows
	refresh()


func refresh() -> void:
	clear_connections()
	set_block_signals(true)
	for child: Node in get_children():
		if child is GraphNode:
			remove_child(child)
			child.free()
	set_block_signals(false)
	if script_data == null:
		return
	var rows_down: Dictionary = _branch_rows()
	for i: int in range(script_data.nodes.size()):
		var box: GraphNode = _box(i, script_data.nodes[i])
		box.position_offset = Vector2(i * COLUMN_W, int(rows_down.get(i, 0)) * ROW_H)
		add_child(box)
	for i: int in range(script_data.nodes.size()):
		_link_box(i)


func box_name(index: int) -> StringName:
	return StringName("n%d" % index)


func box(index: int) -> GraphNode:
	return get_node_or_null(NodePath(String(box_name(index)))) as GraphNode


#Selects the box of index without sending node_picked.
func reselect(index: int) -> void:
	var graph_box: GraphNode = box(index)
	if graph_box == null:
		return
	set_block_signals(true)
	set_selected(graph_box)
	set_block_signals(false)


func links() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for link: Dictionary in get_connection_list():
		out.append(link)
	return out


func title_of(node: EventNode) -> String:
	if node == null:
		return "(empty)"
	if node.label != &"":
		return String(node.label)
	return String(node.id) if node.id != &"" else "(fx %s)" % node.fx


func _box(index: int, node: EventNode) -> GraphNode:
	var graph_box: GraphNode = GraphNode.new()
	graph_box.name = String(box_name(index))
	graph_box.title = title_of(node)
	graph_box.custom_minimum_size.x = BOX_W
	var row: Dictionary = rows.get(String(node.id), {}) as Dictionary if node != null else {}
	var head: Label = Label.new()
	var kind: String = String(row.get("kind", "fx")) if node != null and node.id != &"" else "fx"
	var text: String = EventBook.parse_line(String(row.get("text", ""))).plain()
	head.text = "%s: %s" % [kind, text.left(TEXT_CHARS)]
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	graph_box.add_child(head)
	_out_row(graph_box, "go %s" % (node.go if node != null else &""))
	_out_row(graph_box, "to %s" % (node.to if node != null else &""))
	if node != null:
		for choice: Variant in node.branches:
			_out_row(graph_box, "%s > %s" % [choice, node.branches[choice]])
	for slot: int in range(graph_box.get_child_count()):
		graph_box.set_slot(slot, slot == 0, 0, LINK_COLOR, true, 0, LINK_COLOR)
	return graph_box


func _out_row(graph_box: GraphNode, text: String) -> void:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	graph_box.add_child(label)


func _link_box(index: int) -> void:
	var node: EventNode = script_data.nodes[index]
	if node == null:
		return
	if node.go == &"" and node.to == &"" and index + 1 < script_data.nodes.size():
		connect_node(box_name(index), PORT_NEXT, box_name(index + 1), 0)
	_link_label(index, PORT_GO, node.go)
	_link_label(index, PORT_TO, node.to)
	var port: int = PORT_BRANCH
	for choice: Variant in node.branches:
		_link_label(index, port, StringName(str(node.branches[choice])))
		port += 1


func _link_label(index: int, port: int, label: StringName) -> void:
	var at: int = script_data.index_of(label)
	if at >= 0:
		connect_node(box_name(index), port, box_name(at), 0)


func _branch_rows() -> Dictionary:
	var rows_down: Dictionary = {}
	for node: EventNode in script_data.nodes:
		if node == null:
			continue
		var row_down: int = 0
		for choice: Variant in node.branches:
			var at: int = script_data.index_of(StringName(str(node.branches[choice])))
			if at >= 0 and row_down > 0:
				rows_down[at] = row_down
			row_down += 1
	return rows_down


func _index_of_box(box_id: StringName) -> int:
	var text: String = String(box_id)
	return text.substr(1).to_int() if text.begins_with("n") else -1


func _on_connection_request(from_box: StringName, from_port: int, to_box: StringName, _to_port: int) -> void:
	var from: int = _index_of_box(from_box)
	var to: int = _index_of_box(to_box)
	if script_data == null or from < 0 or to < 0 or from >= script_data.nodes.size() or to >= script_data.nodes.size():
		return
	var target: EventNode = script_data.nodes[to]
	if target == null or target.label == &"":
		refused.emit("a link needs a box with a label")
		return
	_set_port(script_data.nodes[from], from_port, target.label)


func _on_disconnection_request(from_box: StringName, from_port: int, _to_box: StringName, _to_port: int) -> void:
	var from: int = _index_of_box(from_box)
	if script_data == null or from < 0 or from >= script_data.nodes.size() or from_port == PORT_NEXT:
		return
	_set_port(script_data.nodes[from], from_port, &"")


#Next and go both write go: a drawn next link is a jump.
func _set_port(node: EventNode, port: int, label: StringName) -> void:
	if node == null:
		return
	if port <= PORT_GO:
		node.go = label
	elif port == PORT_TO:
		node.to = label
	else:
		var keys: Array = node.branches.keys()
		var at: int = port - PORT_BRANCH
		if at >= keys.size():
			return
		node.branches[keys[at]] = label
	refresh()
	edited.emit()


func _on_node_selected(graph_box: Node) -> void:
	node_picked.emit(_index_of_box(StringName(graph_box.name)))


func _on_node_deselected(graph_box: Node) -> void:
	node_dropped.emit(_index_of_box(StringName(graph_box.name)))
