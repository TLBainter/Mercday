@tool
class_name StepTree extends VBoxContainer

#The timeline steps as a nested tree: pooled StepNodes placed from TimelineLayout, children inside their parent's slots.
#Nodes are re-parented, never freed, and a rebuild in the tree runs deferred so a control can finish its own signal.

signal plus_pressed(index: int, where: String)
signal selected(index: int)
signal double_clicked(index: int)
signal collapse_toggled(index: int, collapsed: bool)
signal dropped(from_index: int, index: int, where: String)

var _pool: Array[StepNode] = []
var _views: Array[Dictionary] = []
var _steps: Array = []
var _selected: int = -1
var _records: Array[Dictionary] = []
var _collapsed: Dictionary = {}
var _queued: bool = false
var _dragging: bool = false


func _init() -> void:
	ToolIcons.prime()
	add_theme_constant_override(&"separation", 2)


#views[i] is StepNode.show_step's view for steps[i].
func show_tree(views: Array[Dictionary], steps: Array, selected_index: int) -> void:
	_views = views
	_steps = steps
	_selected = selected_index
	if not is_inside_tree():
		rebuild_now()
		return
	if not _queued:
		_queued = true
		_rebuild.call_deferred()


func rebuild_now() -> void:
	_queued = false
	var scroll: ScrollContainer = get_parent() as ScrollContainer
	var held: int = scroll.scroll_vertical if scroll != null else 0
	_records = TimelineLayout.build(_steps)
	for step_node: StepNode in _pool:
		var parent: Node = step_node.get_parent()
		if parent != null:
			parent.remove_child(step_node)
	var live: Dictionary = {}
	for item: Variant in _steps:
		if _collapsed.has(item):
			live[item] = true
	_collapsed = live
	var at_cap: bool = _steps.size() >= TimelineGrammar.MAX_STEPS
	var lead: float = 0.0
	for record: Dictionary in _records:
		var i: int = int(record["index"])
		var step_node: StepNode = _node_for(i)
		var parent_index: int = int(record["parent"])
		if parent_index < 0:
			add_child(step_node)
		else:
			_pool[parent_index].children_box(String(record["outcome"])).add_child(step_node)
		var view: Dictionary = _views[i] if i < _views.size() else {}
		step_node.show_step(view, record, i == _selected, _collapsed.has(_steps[i]), at_cap)
		lead = maxf(lead, step_node.lead_need())
	for record: Dictionary in _records:
		_pool[int(record["index"])].set_lead(lead)
	if scroll != null:
		_restore_scroll.call_deferred(scroll, held)


#Runs a queued rebuild now, so a reader sees the current steps.
func flush() -> void:
	if _queued:
		rebuild_now()


func node(i: int) -> StepNode:
	flush()
	return _pool[i] if i >= 0 and i < _pool.size() else null


func plus_button(i: int, where: String) -> BevelButton:
	return node(i).plus_button(where)


func badge_text(i: int) -> String:
	return node(i).badge_label.text


func is_collapsed(i: int) -> bool:
	return i >= 0 and i < _steps.size() and _collapsed.has(_steps[i])


func records() -> Array[Dictionary]:
	flush()
	return _records


func count() -> int:
	return _records.size()


#A rebuild re-parents every node, which would drop the dragged row; it waits for the drag to end.
func _rebuild() -> void:
	if _queued and not _dragging:
		rebuild_now()


func _node_for(i: int) -> StepNode:
	while _pool.size() <= i:
		var made: StepNode = StepNode.new()
		made.plus_pressed.connect(plus_pressed.emit)
		made.selected.connect(selected.emit)
		made.double_clicked.connect(double_clicked.emit)
		made.dropped.connect(dropped.emit)
		made.collapse_toggled.connect(_on_collapse_toggled)
		_pool.append(made)
	return _pool[i]


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		_dragging = true
		return
	#Out of the tree no DRAG_END arrives, so leaving it ends the wait as well.
	if what == NOTIFICATION_DRAG_END or what == NOTIFICATION_EXIT_TREE:
		_dragging = false
		if _queued:
			_rebuild.call_deferred()
		return
	if what != NOTIFICATION_PREDELETE:
		return
	for made: StepNode in _pool:
		if is_instance_valid(made) and made.get_parent() == null:
			made.free()


func _on_collapse_toggled(i: int, collapsed: bool) -> void:
	if i < 0 or i >= _steps.size():
		return
	if collapsed:
		_collapsed[_steps[i]] = true
	else:
		_collapsed.erase(_steps[i])
	collapse_toggled.emit(i, collapsed)
	show_tree(_views, _steps, _selected)


func _restore_scroll(scroll: ScrollContainer, value: int) -> void:
	if is_instance_valid(scroll):
		scroll.scroll_vertical = value
