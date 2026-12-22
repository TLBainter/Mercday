class_name HintShield extends Control

#The input shield of an open MercDave card: covers the screen under the card, so a click outside closes the card and
#reaches nothing beneath, Escape closes the card only, and keyboard focus returns to its owner on close. In event mode the
#shield stays up and stops every press, wheel turn and pointer move outside its holes, refuses a press there with the
#reject cue and a nudge of the control beneath, and closes nothing; Escape is left alone.

var card: Control = null
var event_mode: bool = false:
	set(value):
		if value == event_mode:
			return
		event_mode = value
		if card != null:
			_sync()
#In event mode, lets every press pass to the game; the card still takes its own presses.
var pass_all: bool = false

var _prior: Control = null
var _holes: Array[Rect2] = []


func _ready() -> void:
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	set_process_input(false)
	card = get_node("../Card") as Control
	card.visibility_changed.connect(_sync)
	_sync()


#Replaces the holes, global rects the pointer passes through in event mode.
func set_holes(rects: Array[Rect2]) -> void:
	_holes.clear()
	for rect: Rect2 in rects:
		_holes.append(rect)


func _sync() -> void:
	var on: bool = card.visible or event_mode
	if on == visible:
		return
	visible = on
	mouse_filter = MOUSE_FILTER_STOP if on else MOUSE_FILTER_IGNORE
	set_process_input(on)
	if on:
		_prior = get_viewport().gui_get_focus_owner()
		grab_focus()
		return
	if has_focus():
		release_focus()
	if is_instance_valid(_prior) and _prior.is_visible_in_tree():
		_prior.grab_focus()
	_prior = null


func _has_point(point: Vector2) -> bool:
	if event_mode and (pass_all or in_hole(get_global_transform() * point)):
		return false
	return Rect2(Vector2.ZERO, size).has_point(point)


#True when the global point lies inside one of the open holes.
func in_hole(at: Vector2) -> bool:
	for hole: Rect2 in _holes:
		if hole.has_point(at):
			return true
	return false


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if event_mode:
		if click != null and click.pressed and not _is_wheel(click.button_index):
			accept_event()
			UiSfx.reject_press()
			DisabledFx.reject(_control_at(get_global_transform_with_canvas() * click.position))
		return
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		Mercdave.close()


func _input(event: InputEvent) -> void:
	if event_mode or event.is_echo() or not event.is_action_pressed(&"ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	Mercdave.close()


static func _is_wheel(button: MouseButton) -> bool:
	return (button == MOUSE_BUTTON_WHEEL_UP or button == MOUSE_BUTTON_WHEEL_DOWN
		or button == MOUSE_BUTTON_WHEEL_LEFT or button == MOUSE_BUTTON_WHEEL_RIGHT)


#The topmost visible control under the viewport point that takes mouse input, other than the shield; null when none does.
func _control_at(point: Vector2) -> Control:
	return _scan(get_viewport(), point)


func _scan(parent: Node, point: Vector2) -> Control:
	for i: int in range(parent.get_child_count() - 1, -1, -1):
		var child: Node = parent.get_child(i)
		if child == self or _skipped(child):
			continue
		var control: Control = child as Control
		if control != null and control.clip_contents and not _inside(control, point):
			continue
		var found: Control = _scan(child, point)
		if found != null:
			return found
		if control != null and control.mouse_filter != Control.MOUSE_FILTER_IGNORE and _inside(control, point):
			return control
	return null


static func _skipped(node: Node) -> bool:
	if node is Viewport or node is Node3D:
		return true
	if node is CanvasItem:
		return not (node as CanvasItem).visible
	if node is CanvasLayer:
		return not (node as CanvasLayer).visible
	return false


static func _inside(control: Control, point: Vector2) -> bool:
	var local: Vector2 = control.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, control.size).has_point(local)
