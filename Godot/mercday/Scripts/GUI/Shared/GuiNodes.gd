class_name GuiNodes

#Node tree helpers the GUI screens share: clearing a container, turning the pointer off for a whole
#subtree, collecting the children of one type and sizing a pool of row scenes.


#Takes every child out of parent at once and frees it at the end of the frame.
static func clear(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


#Sets MOUSE_FILTER_IGNORE on root and on every Control below it.
static func ignore_mouse(root: Node) -> void:
	var control: Control = root as Control
	if control != null:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in root.get_children():
		ignore_mouse(child)


#The direct children of parent that are instances of kind, a script class or a native class.
static func children_of(parent: Node, kind: Variant) -> Array:
	var out: Array = []
	for child: Node in parent.get_children():
		if is_instance_of(child, kind):
			out.append(child)
	return out


#Grows or shrinks items, a pool of scene instances under parent, to count; on_make wires each new one.
static func resize_pool(items: Array, parent: Node, scene: PackedScene, count: int, on_make: Callable) -> void:
	while items.size() > count:
		var last: Node = items.pop_back()
		parent.remove_child(last)
		last.queue_free()
	while items.size() < count:
		var made: Node = scene.instantiate()
		parent.add_child(made)
		on_make.call(made)
		items.append(made)


#Fills the typed array out with children_of(parent, kind); a parent not built yet leaves it empty.
static func children_into(out: Array, parent: Node, kind: Variant) -> void:
	if parent != null:
		out.assign(children_of(parent, kind))
