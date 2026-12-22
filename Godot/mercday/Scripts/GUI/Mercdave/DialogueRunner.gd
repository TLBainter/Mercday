class_name DialogueRunner extends Node

#Plays an event script on the MercDave card of its parent layer: one node at a time, with jumps, branches, timed and
#clicked waits, the clock hold of spoken lines and the scold timer of a waiting node. Drawing stays in the card, the
#focus and the shield; the runner only tells them what the current node needs.

signal line_shown(id: StringName)
signal label_reached(label: StringName)
signal camera_wanted(cam: StringName, pan: StringName)
signal finished

const TARGETS_PATH: String = "res://Resources/Mercdave/Events/targets.tres"
const ENTRY_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/TextEntryDialog.tscn")
const AUTO_MS: int = 2200
const RESULTS: Array[StringName] = [&"good", &"mid", &"low", &"ok", &"fail"]
const FX_KINDS: Array[StringName] = [&"pick", &"paint"]
const DATA_KINDS: Array[StringName] = [&"sys", &"nation", &""]
const SCOLD_MINUTES: int = 1440
const SCOLD_FACE_FROM: int = 3
const SCOLD_FACE_TO: int = -5
const JITTER_FROM: float = 0.15
const SHAKE_FROM: float = 0.6
const JITTER_MS: int = 90

#The click targets a click row looks up by its click name.
var targets: EventTargetSet = null
#Seconds a click row waits for its target before it drops the shield.
var wait_limit_s: float = EventTargets.WAIT_LIMIT_S
#Every warning and error the runner pushed, in order.
var warnings: PackedStringArray = PackedStringArray()
#Quiet mode when false: notes land in warnings only and nothing reaches the log.
var echo: bool = true
#The name entry of a type row; made on the first type row.
var entry: TextEntryDialog = null

var _script: EventScript = null
var _index: int = 0
var _serial: int = 0
var _label: StringName = &""
var _vars: Dictionary = {}
var _choices: Array[String] = []
var _once: Array[StringName] = []
var _misses: int = 0
var _fx: Dictionary = {}
var _fx_targets: Dictionary = {}
var _fx_holds: Array[StringName] = []
var _untils: Dictionary = {}
var _done: Dictionary = {}
var _held: bool = false
var _suppressed_before: bool = false
var _step: int = 0
var _wait: StringName = &""
var _advanced: bool = false
var _picked: String = ""
var _pressed: bool = false
var _ready_targets: Array = []
var _hooks: Dictionary = {}
var _typed: Variant = null
var _pos_override: StringName = &""
var _line_pos: StringName = &""
var _target_rect: Rect2 = Rect2()
var _aim_key: Array = []
var _target_rings: Array[Rect2] = []
var _extra_holes: Array[Rect2] = []
#True during an fx wait with no registered targets: the shield lets the game take every press.
var _open: bool = false
var _scold_node: EventNode = null
var _scold_minutes: int = 0
var _scold_hour: int = -1
var _scold_due: bool = false
var _jitter_until: int = 0
var _resume_at: int = -1


func _ready() -> void:
	if targets == null:
		targets = load(TARGETS_PATH) as EventTargetSet
	var card: HintCard = mercdave_layer().get_node(^"Card") as HintCard
	card.advanced.connect(_on_advanced)
	card.choice.connect(_on_choice)


func _exit_tree() -> void:
	_release()
	if _script != null:
		_serial += 1
		_script = null
		Mercdave.hints_suppressed = _suppressed_before


func play(script: EventScript, from: StringName = &"") -> void:
	_start(script, from, false)


func stop() -> void:
	if _script == null:
		return
	_serial += 1
	_teardown()


func is_running() -> bool:
	return _script != null


func set_var(var_name: StringName, value: String) -> void:
	_vars[var_name] = value


#An fx registered with holds_time keeps the clock held while it waits; any other fx waits with the clock free.
func register_fx(fx_name: StringName, fn: Callable, holds_time: bool = false) -> void:
	_fx[fx_name] = fn
	if not holds_time:
		_fx_holds.erase(fx_name)
	elif not _fx_holds.has(fx_name):
		_fx_holds.append(fx_name)


#find(node) returns the controls the fx waits on; while it runs each one is a lit shield hole and the card keeps off them.
func register_fx_target(fx_name: StringName, find: Callable) -> void:
	_fx_targets[fx_name] = find


func register_until(target: StringName, fn: Callable) -> void:
	_untils[target] = fn


#fn() is true once the part of the script at label has met its goal; a restore at a done label moves on to the next
#label that has a check, while its goal holds too. A caller passes the result to restore_state as the label.
func register_done(label: StringName, fn: Callable) -> void:
	_done[label] = fn


#The label a restore at label starts from: label, or past every done label the first one whose goal is still open.
func open_label(script: EventScript, label: StringName) -> StringName:
	var at: int = script.index_of(label)
	while at >= 0 and _done.has(label) and bool((_done[label] as Callable).call()):
		var next: int = -1
		for i: int in range(at + 1, script.nodes.size()):
			var node: EventNode = script.nodes[i]
			if node != null and _done.has(node.label):
				next = i
				break
		if next < 0:
			break
		at = next
		label = script.nodes[next].label
	return label


func save_state() -> Dictionary:
	return {"script": _script.resource_path if _script != null else "", "label": _label, "choices": _choices.duplicate(),
		"vars": _vars.duplicate(), "once": _once.duplicate(), "misses": _misses}


func restore_state(d: Dictionary) -> void:
	var path: String = String(d.get("script", ""))
	var script: EventScript = load(path) as EventScript if path != "" and ResourceLoader.exists(path) else null
	if script == null:
		_note("DialogueRunner: no event script at '%s'" % path, true)
		return
	_vars = (d.get("vars", {}) as Dictionary).duplicate()
	_choices.assign(d.get("choices", []))
	_once.assign(d.get("once", []))
	_misses = int(d.get("misses", 0))
	_start(script, StringName(String(d.get("label", ""))), true)


#Places the current line at pos instead of its data pos, at once; an empty pos gives the line its own pos back.
func place_at(pos: StringName) -> void:
	_pos_override = pos
	if is_running():
		_place()


func warn(text: String) -> void:
	_note(text, false)


func _start(script: EventScript, from: StringName, keep: bool) -> void:
	if _script != null:
		stop()
	if script == null:
		return
	_serial += 1
	_script = script
	_index = maxi(script.index_of(from), 0)
	_label = &""
	_step = 0
	_resume_at = -1
	if not keep:
		_choices.clear()
		_once.clear()
		_misses = 0
	_suppressed_before = Mercdave.hints_suppressed
	Mercdave.hints_suppressed = true
	var layer: MercdaveLayer = mercdave_layer()
	layer.card.set_event_mode(true)
	layer.shield.event_mode = true
	layer.refresh()
	if GameState.clock != null and not GameState.clock.ticked.is_connected(_on_ticked):
		GameState.clock.ticked.connect(_on_ticked)
	_run(_serial)


func _teardown() -> void:
	_script = null
	_release()
	_end_wait()
	_pos_override = &""
	if GameState.clock != null and GameState.clock.ticked.is_connected(_on_ticked):
		GameState.clock.ticked.disconnect(_on_ticked)
	var layer: MercdaveLayer = mercdave_layer()
	layer.focus.follow(Rect2(), &"", false)
	layer.focus.blank_dim = -1.0
	layer.shield.set_holes([] as Array[Rect2])
	layer.shield.pass_all = false
	layer.shield.event_mode = false
	layer.card.set_event_mode(false)
	layer.card.face.scolding = false
	layer.place_line(&"", Rect2(), Rect2())
	Mercdave.hints_suppressed = _suppressed_before
	layer.refresh()


func _run(serial: int) -> void:
	await get_tree().process_frame
	while serial == _serial and _index < _script.nodes.size():
		var node: EventNode = _script.nodes[_index]
		var next: int = _index + 1
		if node == null or _skipped(node):
			_index = next
			continue
		if node.label != &"":
			_label = node.label
			label_reached.emit(node.label)
		if node.once:
			_once.append(_once_key(node))
		var jump: StringName = &""
		if node.fx != &"":
			mercdave_layer().card.clear_line()
			var result: Variant = await _call_fx(node.fx, node, serial)
			if serial != _serial:
				return
			jump = _result_jump(node, result)
			if jump == &"" and (node.good != &"" or node.mid != &"" or node.low != &""):
				_note("DialogueRunner: fx %s gave no result; the flow stops" % node.fx, false)
				stop()
				return
			if node.id == &"" and node.cam != &"":
				camera_wanted.emit(node.cam, &"")
		if jump == &"" and node.id != &"":
			jump = await _row(node, serial)
			if serial != _serial:
				return
		var back: int = _resume_at if _resume_at >= 0 else _script.index_of(node.resume) if node.resume != &"" else -1
		if jump == &"" and node.resume != &"" and back >= 0:
			next = back
			_resume_at = -1
		elif jump == &"":
			jump = node.go if node.go != &"" else node.to
		if jump != &"":
			var at: int = _script.index_of(jump)
			if at < 0:
				_note("DialogueRunner: no node labelled %s" % jump, false)
			else:
				next = at
		_index = next
	if serial != _serial:
		return
	_serial += 1
	_teardown()
	finished.emit()


func _skipped(node: EventNode) -> bool:
	if node.only != &"" and node.only != StringName(String(_vars.get(&"mode", ""))):
		return true
	return node.once and _once.has(_once_key(node))


func _once_key(node: EventNode) -> StringName:
	return node.label if node.label != &"" else StringName("#%d" % _index)


func _call_fx(fx_name: StringName, node: EventNode, serial: int) -> Variant:
	var fn: Callable = _fx.get(fx_name, Callable())
	if not fn.is_valid():
		_note("DialogueRunner: no fx registered as %s (row %s)" % [fx_name, node.id], false)
		return null
	var holds: bool = _fx_holds.has(fx_name)
	var took: bool = holds and not _held
	if holds:
		_hold()
	else:
		_release()
	_wait = &"fx"
	var find: Callable = _fx_targets.get(fx_name, Callable())
	var result: Variant = null
	if find.is_valid():
		var box: Array = [false, null]
		_run_fx(fn, node, box)
		await _until(serial, func() -> bool:
			_aim_controls(find.call(node))
			return box[0])
		result = box[1]
		if serial == _serial:
			_end_wait()
			mercdave_layer().focus.focus(Rect2(), true)
			_sync_holes()
	else:
		_extra_holes.clear()
		_target_rect = Rect2()
		_aim_key = []
		_target_rings = []
		_open = true
		mercdave_layer().focus.focus(Rect2(), true)
		_sync_holes()
		result = await fn.call(node)
	if serial == _serial:
		_wait = &""
		_open = false
		_sync_holes()
		if took:
			_release()
	return result


func _run_fx(fn: Callable, node: EventNode, box: Array) -> void:
	box[1] = await fn.call(node)
	box[0] = true


func _result_jump(node: EventNode, result: Variant) -> StringName:
	if not (result is StringName or result is String) or not RESULTS.has(StringName(result)):
		return &""
	return StringName(node.get(StringName(result)))


#Shows the row of node and waits for it to complete; returns the label its answer jumps to, or empty. Data rows (system
#text and nation records) never show.
func _row(node: EventNode, serial: int) -> StringName:
	var kind: StringName = EventBook.kind(node.id)
	if DATA_KINDS.has(kind):
		return &""
	_release_card_hold()
	var data: Dictionary = EventBook.data(node.id)
	var line: EventLine = EventBook.parse_line(EventBook.text(node.id), _vars)
	if kind == &"click":
		return await _click(node, line, data, serial)
	if FX_KINDS.has(kind) and (kind != &"pick" or (line.pick == &"" and line.choices.is_empty())):
		line.pick = kind
	if String(data.get("time", "")) != "run":
		_hold()
	_focus_marks(data)
	_show(node, line, data, _wait_hint(kind, line))
	if FX_KINDS.has(kind):
		var result: Variant = await _call_fx(kind, node, serial)
		if serial != _serial:
			return &""
		_release()
		return _result_jump(node, result)
	var jump: StringName = &""
	match kind:
		&"ask":
			jump = await _ask(node, serial)
		&"type":
			await _type(line, data, serial)
		_:
			if String(data.get("auto", "")) == "1":
				await _auto(int(data.get("ms", AUTO_MS)), serial)
			else:
				_wait = &"say"
				await _until(serial, func() -> bool: return _advanced)
	if serial == _serial:
		_end_wait()
		_release()
	return jump


func _show(node: EventNode, line: EventLine, data: Dictionary, wait_hint: String) -> void:
	_step += 1
	_line_pos = StringName(String(data.get("pos", "")))
	mercdave_layer().card.show_line(line, _step, wait_hint, String(EventBook.row(node.id).get("step", "")))
	mercdave_layer().focus.rearm()
	_place()
	line_shown.emit(node.id)
	var level: int = int(data.get("shake", 0))
	if level > 0:
		mercdave_layer().shake.shake(level)
	var cam: StringName = node.cam if node.cam != &"" else StringName(String(data.get("cam", "")))
	if cam != &"":
		camera_wanted.emit(cam, &"slow" if String(data.get("pan", "")) == "slow" else &"")


func _wait_hint(kind: StringName, line: EventLine) -> String:
	if kind == &"type":
		return EventBook.text(&"sys_type")
	if line.pick != &"":
		return EventBook.text(StringName("sys_wait_" + String(line.pick)))
	return ""


func _ask(node: EventNode, serial: int) -> StringName:
	_wait = &"ask"
	await _until(serial, func() -> bool: return _picked != "")
	if serial != _serial:
		return &""
	_choices.append(_picked)
	var to: Variant = node.branches.get(_picked, node.branches.get(StringName(_picked), &""))
	return StringName(String(to))


func _type(line: EventLine, data: Dictionary, serial: int) -> void:
	_wait = &"type"
	var card: HintCard = mercdave_layer().card
	await _until(serial, func() -> bool: return not card.is_typing())
	if serial != _serial:
		return
	if entry == null:
		entry = ENTRY_SCENE.instantiate() as TextEntryDialog
		mercdave_layer().add_child(entry)
		entry.done.connect(func(text: String) -> void: _typed = text)
		entry.cancelled.connect(func() -> void: _typed = false)
	var top: int = int(data.get("max", 0))
	var rule: String = "%d..%d" % [int(data.get("min", 0)), top] if data.has("min") or data.has("max") else ""
	_typed = null
	while serial == _serial and not (_typed is String):
		_typed = null
		entry.open(EventBook.text(&"sys_type"), String(_vars.get(line.type_var, "")), top if top > 0 else 64,
			String(data.get("allow", "")), rule)
		await _until(serial, func() -> bool:
			_aim_rect(entry.panel_rect(), [] as Array[Rect2], [entry], entry.panel_rect())
			return _typed != null)
	if serial == _serial:
		set_var(line.type_var, String(_typed))


func _auto(ms: int, serial: int) -> void:
	_wait = &"auto"
	var card: HintCard = mercdave_layer().card
	await _until(serial, func() -> bool: return not card.is_typing())
	var end: int = Time.get_ticks_msec() + ms
	await _until(serial, func() -> bool: return Time.get_ticks_msec() >= end)


#A click row: skipped when its until already holds, else its line shows at once and the row ends when the until holds
#or, with no until, when the target emits pressed. A target that is not ready warns once after wait_limit_s while the
#holes stay on its window and allow list. Speed rows and scold rows leave the clock running; others hold it unless
#the row data says time=run.
func _click(node: EventNode, line: EventLine, data: Dictionary, serial: int) -> StringName:
	var row: EventTargetRow = targets.row(line.click) if targets != null else null
	if row == null:
		_note("DialogueRunner: no click target %s (row %s)" % [line.click, node.id], false)
		return &""
	_release()
	var layer: MercdaveLayer = mercdave_layer()
	layer.card.clear_line()
	var fn: Callable = _untils.get(row.until, Callable()) if row.until != &"" else Callable()
	if fn.is_valid() and bool(fn.call(node)):
		return &""
	_scold_node = node if node.scold != &"" else null
	_scold_minutes = 0
	_scold_hour = -1
	_scold_due = false
	if _scold_node != null and GameState.clock != null and GameState.clock.speed > ClockRunner.Speed.PLAY:
		GameState.set_speed(ClockRunner.Speed.PLAY)
	if row.speed < 0 and _scold_node == null and String(data.get("time", "")) != "run":
		_hold()
	_show(node, line, data, _wait_hint(&"click", line))
	_wait = &"click"
	var limit: int = Time.get_ticks_msec() + int(wait_limit_s * 1000.0)
	var warned: bool = false
	var hooked: Array[Control] = []
	var done: bool = false
	while serial == _serial and not done and not _scold_due:
		var found: Array[Control] = _find_all(row)
		if found != hooked:
			_unhook()
			for c: Control in found:
				_hook_press(c)
			hooked = found
		done = bool(fn.call(node)) if fn.is_valid() else _pressed
		if done:
			break
		_ready_targets.clear()
		for c: Control in found:
			if EventTargets.is_ready(c):
				_ready_targets.append(c)
		if _ready_targets.is_empty() and not warned and Time.get_ticks_msec() >= limit:
			warned = true
			_note("DialogueRunner: click target %s is not ready" % row.id, false)
		_aim(found, row)
		layer.focus.set_waiting(not layer.card.is_typing())
		await _frame(serial)
	_unhook()
	_ready_targets.clear()
	layer.focus.set_waiting(false)
	if serial != _serial:
		return &""
	_end_wait()
	_release()
	if _scold_due:
		return _miss(node)
	_scold_node = null
	return &""


func _find(row: EventTargetRow) -> Control:
	var all: Array[Control] = _find_all(row)
	return all[0] if not all.is_empty() else null


#The controls of the first find id that shows any: all of them on a many row, else the first.
func _find_all(row: EventTargetRow) -> Array[Control]:
	for id: StringName in row.find:
		var all: Array[Control] = EventTargets.find_all(id)
		if not all.is_empty() and not row.many:
			all.resize(1)
		if not all.is_empty():
			return all
	var none: Array[Control] = []
	return none


#Focus and holes of a click wait over the ready targets, one box per target; the focus restarts only when they change.
#With no ready target the focus is blank and the holes are the window of the first target and the allow list.
func _aim(found: Array[Control], row: EventTargetRow) -> void:
	var window: Rect2 = HintScope.window_rect(found[0] if not found.is_empty() else null)
	var rect: Rect2 = Rect2()
	var holes: Array[Rect2] = []
	for c: Control in _ready_targets:
		var own: Rect2 = c.get_global_rect()
		holes.append(own)
		rect = own if not rect.has_area() else rect.merge(own)
	var rings: Array[Rect2] = holes.duplicate()
	if _ready_targets.is_empty() and window.has_area():
		holes.append(window)
	for id: StringName in row.allow:
		var other: Control = EventTargets.find(id)
		if other != null:
			holes.append(other.get_global_rect())
	_aim_rect(rect, holes, _ready_targets.duplicate(), window, rings)


#Holes over each shown control of an fx wait; one focus box and the card target take the merged rect of the innermost
#ones, so a control that holds another shown one (the map under its nation card) gives way to it.
func _aim_controls(controls: Array[Control]) -> void:
	var holes: Array[Rect2] = []
	var shown: Array = []
	for c: Control in controls:
		if is_instance_valid(c) and c.is_visible_in_tree():
			holes.append(c.get_global_rect())
			shown.append(c)
	var rect: Rect2 = Rect2()
	for i: int in holes.size():
		var own: Rect2 = holes[i]
		var holds: bool = false
		for j: int in holes.size():
			holds = holds or (j != i and own.encloses(holes[j]) and own != holes[j])
		if not holds:
			rect = own if not rect.has_area() else rect.merge(own)
	_aim_rect(rect, holes, shown, Rect2())


#The card moves whenever the target rect changes; the focus boxes, one per rect of rings or one on rect when rings is
#empty, restart only for new targets (key) and otherwise follow their rects, so a target that moves every frame still
#settles. window is left undimmed around the boxes.
func _aim_rect(rect: Rect2, holes: Array[Rect2], key: Array, window: Rect2, rings: Array[Rect2] = []) -> void:
	_extra_holes = holes
	var focus: HintFocus = mercdave_layer().focus
	focus.set_window(window)
	if rect == _target_rect and key == _aim_key and rings == _target_rings:
		return
	if key == _aim_key and _target_rect.has_area():
		focus.move(rect, rings)
	else:
		focus.focus(rect, true, rings)
	_aim_key = key
	_target_rect = rect
	_target_rings = rings
	_place()


#The target and its buttons complete the row through their own argument-free pressed signal, fired once the control
#accepted the press; a target with no pressed signal completes on a left release inside it. A press on a target that
#was not ready on the last frame never completes the row.
func _hook_press(target: Control) -> void:
	var links: Array = []
	var nodes: Array[Node] = [target]
	nodes.append_array(target.find_children("*", "BaseButton", true, false))
	for node: Node in nodes:
		if _bare_pressed(node):
			links.append([node, &"pressed", _on_target_pressed.bind(target)])
	if links.is_empty():
		links.append([target, &"gui_input", _on_target_input.bind(target)])
	for link: Array in links:
		(link[0] as Object).connect(link[1], link[2])
	_hooks[target] = links


static func _bare_pressed(node: Node) -> bool:
	for sig: Dictionary in node.get_signal_list():
		if sig["name"] == "pressed":
			return (sig["args"] as Array).is_empty()
	return false


func _unhook() -> void:
	for links: Array in _hooks.values():
		for link: Array in links:
			if is_instance_valid(link[0]) and (link[0] as Object).is_connected(link[1], link[2]):
				(link[0] as Object).disconnect(link[1], link[2])
	_hooks.clear()


func _miss(node: EventNode) -> StringName:
	_misses += 1
	_scold_due = false
	_scold_minutes = 0
	_scold_node = null
	_resume_at = _index
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	mercdave_layer().card.face.scolding = false
	mercdave_layer().card.face.set_level_override(MercdaveFace.LEVEL_CLEAR)
	var order: Array[StringName] = _scold_order()
	if _misses <= order.size():
		return order[_misses - 1]
	var again: StringName = StringName(String(node.scold) + "2")
	if _misses > 1 and _script.index_of(again) >= 0:
		return again
	return node.scold


#The distinct scold labels of the script in row order; the nth miss of a play goes to the nth of them.
func _scold_order() -> Array[StringName]:
	var order: Array[StringName] = []
	for node: EventNode in _script.nodes:
		if node != null and node.scold != &"" and not order.has(node.scold) and _script.index_of(node.scold) >= 0:
			order.append(node.scold)
	return order


#The hl controls of a row get the box; their window, or with none the open frame, stays undimmed. Data dim sets the
#shade of a row without a box.
func _focus_marks(data: Dictionary) -> void:
	var rect: Rect2 = Rect2()
	var window: Rect2 = Rect2()
	for id: String in String(data.get("hl", "")).split(",", false):
		var c: Control = EventTargets.find(StringName(id.strip_edges()))
		if c != null:
			rect = c.get_global_rect() if not rect.has_area() else rect.merge(c.get_global_rect())
			if not window.has_area():
				window = HintScope.window_rect(c)
	if not rect.has_area() and GuiFrameStack.top() != null:
		window = CardPlacement.box_of(GuiFrameStack.top())
	_target_rect = Rect2()
	_aim_key = []
	_target_rings = []
	_extra_holes.clear()
	var focus: HintFocus = mercdave_layer().focus
	focus.blank_dim = float(data["dim"]) if data.has("dim") else -1.0
	focus.set_window(window)
	focus.focus(rect, true)


func _place() -> void:
	var pos: StringName = _pos_override if _pos_override != &"" else _line_pos
	var layer: MercdaveLayer = mercdave_layer()
	var pos_rect: Rect2 = layer.time_rect() if pos == &"time" else layer.guild_rect() if pos == &"guild" else Rect2()
	layer.place_line(pos, pos_rect, _target_rect)


#Awaits frames until done returns true or the play that started the wait ends.
func _until(serial: int, done: Callable) -> void:
	while serial == _serial and not bool(done.call()):
		await _frame(serial)


func _frame(serial: int) -> void:
	if not _held:
		_release_card_hold()
	_sync_holes()
	_jitter()
	await get_tree().process_frame
	if serial == _serial:
		_sync_holes()


func _sync_holes() -> void:
	var layer: MercdaveLayer = mercdave_layer()
	var holes: Array[Rect2] = [layer.card.get_global_rect()]
	var dev: Rect2 = layer.dev_rect()
	if dev.has_area():
		holes.append(dev)
	if entry != null and entry.visible:
		holes.append(entry.panel_rect())
	holes.append_array(_extra_holes)
	layer.shield.set_holes(holes)
	layer.shield.pass_all = _open or _wait == &"say" or _wait == &"auto"


func _jitter() -> void:
	var f: float = _scold_f()
	var layer: MercdaveLayer = mercdave_layer()
	if f > JITTER_FROM and Time.get_ticks_msec() >= _jitter_until and randf() < f * 0.5:
		var reach: float = 2.0 + f * 7.0
		layer.jitter(Vector2(randf_range(-reach, reach), randf_range(-reach, reach) * 0.5))
		_jitter_until = Time.get_ticks_msec() + JITTER_MS
	elif Time.get_ticks_msec() >= _jitter_until:
		layer.jitter(Vector2.ZERO)


func _scold_f() -> float:
	return clampf(float(_scold_minutes) / SCOLD_MINUTES, 0.0, 1.0) if _scold_node != null else 0.0


func _on_ticked(from_minute: int, to_minute: int) -> void:
	if _scold_node == null or _scold_due or GameState.clock.speed == ClockRunner.Speed.PAUSE:
		return
	_scold_minutes += to_minute - from_minute
	var f: float = _scold_f()
	mercdave_layer().card.face.scolding = true
	mercdave_layer().card.face.set_level_override(roundi(lerpf(SCOLD_FACE_FROM, SCOLD_FACE_TO, f)))
	var hour: int = _scold_minutes / 60
	if f > SHAKE_FROM and hour != _scold_hour:
		_scold_hour = hour
		mercdave_layer().shake.shake(1 + int(f * 4.0))
	if _scold_minutes >= SCOLD_MINUTES:
		_scold_due = true


func _on_advanced() -> void:
	if _wait == &"say":
		_advanced = true


func _on_choice(label: String) -> void:
	if _wait == &"ask":
		_picked = label


func _on_target_pressed(target: Control) -> void:
	if _wait == &"click" and _ready_targets.has(target):
		_pressed = true
		mercdave_layer().focus.calm()


func _on_target_input(event: InputEvent, target: Control) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if (_wait == &"click" and click != null and not click.pressed and click.button_index == MOUSE_BUTTON_LEFT
			and Rect2(Vector2.ZERO, target.size).has_point(click.position) and _ready_targets.has(target)):
		_pressed = true
		mercdave_layer().focus.calm()


func _end_wait() -> void:
	_wait = &""
	_advanced = false
	_picked = ""
	_pressed = false
	_open = false
	_extra_holes.clear()
	_target_rect = Rect2()
	_aim_key = []
	_target_rings = []


func _hold() -> void:
	if not _held:
		_held = true
		GameState.hold_time(self)


func _release() -> void:
	if _held:
		_held = false
		GameState.release_time(self)
	_release_card_hold()


#The card holds the clock through its TimeHold whenever it shows; a runner row decides about the clock itself.
func _release_card_hold() -> void:
	for child: Node in mercdave_layer().card.get_children():
		if child is TimeHold:
			GameState.release_time(child)


func _note(text: String, error: bool) -> void:
	warnings.append(text)
	if not echo:
		return
	if error:
		push_error(text)
	else:
		push_warning(text)


#The layer that holds this runner, its card and its shield.
func mercdave_layer() -> MercdaveLayer:
	return get_parent() as MercdaveLayer
