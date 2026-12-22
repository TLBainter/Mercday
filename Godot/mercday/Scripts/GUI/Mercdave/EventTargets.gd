class_name EventTargets

#Where an event finds the control a click line waits on, and when that control can take the click.

const WAIT_LIMIT_S: float = 2.5
const GROUP: StringName = &"event_targets"
const _READY_ALPHA: float = 0.6
const SCENE_PREFIX: String = "scene_"

static var _scenes: Dictionary = {}


#The first control find_all returns for event_id; null when none shows.
static func find(event_id: StringName) -> Control:
	var all: Array[Control] = find_all(event_id)
	return all[0] if not all.is_empty() else null


#Every visible control, in tree order, that answers to event_id: the members of the event_targets group that carry
#it, or for scene_<ClassName> every node of that script class. A HelpTarget stands for the control it targets.
static func find_all(event_id: StringName) -> Array[Control]:
	var out: Array[Control] = []
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if event_id == &"" or tree == null:
		return out
	var id: String = String(event_id)
	if id.begins_with(SCENE_PREFIX):
		for node: Node in _scene_nodes(tree, id.trim_prefix(SCENE_PREFIX)):
			if node is Control and (node as Control).is_visible_in_tree():
				out.append(node as Control)
		return out
	for member: Node in tree.get_nodes_in_group(GROUP):
		var control: Control = _stands_for(member, event_id)
		if control != null and control.is_visible_in_tree() and not out.has(control):
			out.append(control)
	return out


#Makes a control built at run time answer to id with no HelpTarget node.
static func tag(control: Control, id: StringName) -> void:
	control.set_meta(&"event_id", id)
	control.add_to_group(GROUP)


#True when c is shown, enabled, not faded and, when it has an event_ready method, that method agrees.
static func is_ready(c: Control) -> bool:
	if c == null or not c.is_visible_in_tree():
		return false
	if c is BaseButton and (c as BaseButton).disabled:
		return false
	if c.modulate.a < _READY_ALPHA:
		return false
	return not c.has_method(&"event_ready") or bool(c.call(&"event_ready"))


#A plain control carries its id as an event_id property or, without one, as event_id meta.
static func _stands_for(member: Node, event_id: StringName) -> Control:
	if member is HelpTarget:
		var help: HelpTarget = member
		return help.control() if help.event_id == event_id else null
	if not (member is Control):
		return null
	var own: Control = member
	var carried: Variant = own.get(&"event_id")
	if carried == null:
		carried = own.get_meta(&"event_id", &"")
	return own if str(carried) == String(event_id) else null


#The nodes of script class class_id; the tree is searched again only when its node count changed or a cached node left it.
static func _scene_nodes(tree: SceneTree, class_id: String) -> Array[Node]:
	var count: int = tree.get_node_count()
	var hit: Array = _scenes.get(class_id, [])
	if not hit.is_empty() and int(hit[0]) == count and _all_inside(hit[1]):
		return hit[1]
	var found: Array[Node] = tree.root.find_children("*", class_id, true, false)
	_scenes[class_id] = [count, found]
	return found


static func _all_inside(nodes: Array[Node]) -> bool:
	for n: Variant in nodes:
		if not is_instance_valid(n) or not (n as Node).is_inside_tree():
			return false
	return true
