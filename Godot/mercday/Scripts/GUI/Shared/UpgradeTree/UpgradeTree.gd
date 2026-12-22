class_name UpgradeTree extends Control

#An upgrade tree inside its frame: it holds the world canvas, drags it under the pointer, opens the level popover
#on a block and shows the hover card. The frame decides the size; every coordinate this node hands out is frame
#space, so the canvas offset is added once here. Raise, lower and link requests and every sound cue leave through
#signals.

signal raise_requested(id: String)
signal lower_requested(id: String)
signal link_pressed
#cue: summon, dismiss, step, refuse, disabled_press, disabled_hover; value is the owned share on step.
signal sound(cue: StringName, control: Control, value: float)
#Sound hooks for a block press and a hover on a block that takes a click.
signal pressed
signal sfx_hovered
#kind is "block", "cat" or "gate"; an empty kind means the pointer left.
signal hovered(kind: String, key: String)

const DIALOG_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/UpgradeTree/TreeLevelDialog.tscn")
const DEFAULT_VIEW: Vector2 = Vector2(1200.0, 540.0)
const DIALOG_GAP: float = 10.0
const DIALOG_MARGIN: float = 8.0

var model: UpgradeTreeModel = UpgradeTreeModel.new()

var _clock: GlowClock = null
var _canvas: TreeCanvas = null
var _tip: TreeTooltip = null
var _dialog: TreeLevelDialog = null
var _pan: Vector2 = Vector2.ZERO
var _drag: bool = false
var _dragged: bool = false
var _press_at: Vector2 = Vector2.ZERO
var _pan_at: Vector2 = Vector2.ZERO
var _moved: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_clock = GlowClock.new()
	_clock.name = "Clock"
	add_child(_clock)
	model.pulse = _clock
	_canvas = TreeCanvas.new()
	_canvas.name = "Canvas"
	_canvas.model = model
	add_child(_canvas)
	_canvas.block_pressed.connect(_on_block_pressed)
	_canvas.hover_changed.connect(_on_hover)
	_canvas.sound.connect(sound.emit)
	_tip = TreeTooltip.new()
	_tip.name = "Tip"
	_tip.model = model
	add_child(_tip)
	_dialog = DIALOG_SCENE.instantiate() as TreeLevelDialog
	_dialog.name = "Dialog"
	_dialog.model = model
	add_child(_dialog)
	_dialog.link_pressed.connect(_on_link_pressed)
	_dialog.raise_requested.connect(raise_requested.emit)
	_dialog.lower_requested.connect(lower_requested.emit)
	_dialog.sound.connect(sound.emit)
	resized.connect(_on_resized)
	home()


#The clock every glow of this tree runs on.
func pulse_clock() -> GlowClock:
	return _clock


func canvas() -> TreeCanvas:
	return _canvas


func tooltip() -> TreeTooltip:
	return _tip


func dialog() -> TreeLevelDialog:
	return _dialog


#The frame the tree is seen through; headless the frame has no size yet, so a default stands in.
func view() -> Vector2:
	if size.x > 1.0 and size.y > 1.0:
		return size
	return DEFAULT_VIEW


func pan() -> Vector2:
	return _pan


#Slides the world; a drag stays inside the pan margin, a focus jump does not.
func set_pan(at: Vector2, keep_inside: bool = true) -> void:
	_pan = model.def.clamp_pan(at, view()) if keep_inside else at
	_canvas.position = _pan
	_moved = true


#The first view the def names. Clears the moved flag, so a resize that follows this call still tracks the frame
#until the player moves the view.
func home() -> void:
	set_pan(model.def.home_pan(view()))
	_moved = false


#Deep link: centre the block, open its popover, show the level asked for.
func focus_upgrade(id: String, tier: int = 0) -> void:
	if not model.def.has_upgrade(id):
		return
	_tip.hide_tip()
	set_pan(model.def.focus_pan(id, view()), false)
	_dialog.open_for(id, _dialog_at(id))
	_dialog.scroll_to_tier(maxi(1, tier))


#A click on one block: the popover only opens while the tree is open and the requirement is met.
func press_block(id: String) -> void:
	if not model.def.has_upgrade(id):
		return
	if not model.open or model.node(id).gated:
		return
	_tip.hide_tip()
	set_pan(model.def.focus_pan(id, view()), false)
	_dialog.open_for(id, _dialog_at(id))
	_dialog.scroll_to_tier(model.node(id).level + 1)


#The owner's answer to a refused raise or lower, passed to the open popover.
func refuse(reason: String, flash: bool = false) -> void:
	_dialog.refuse(reason, flash)


func close_dialog() -> void:
	_dialog.close()


func is_dragging() -> bool:
	return _dragged


#Where the popover sits: to the left of the block, centred on it, inside the frame.
func _dialog_at(id: String) -> Vector2:
	var frame: Vector2 = view()
	var centre: Vector2 = _pan + model.def.node(id).center + Vector2(0.0, model.def.lift)
	var half: float = model.def.node(id).side / 2.0
	var box: Vector2 = TreeLevelDialog.BOX
	var x: float = centre.x - half - box.x - DIALOG_GAP
	var y: float = centre.y - box.y / 2.0
	var right: float = maxf(DIALOG_MARGIN, frame.x - box.x - DIALOG_MARGIN)
	var bottom: float = maxf(DIALOG_MARGIN, frame.y - box.y - DIALOG_MARGIN)
	return Vector2(clampf(x, DIALOG_MARGIN, right), clampf(y, DIALOG_MARGIN, bottom))


func _on_block_pressed(id: String) -> void:
	if _dragged:
		return
	pressed.emit()
	press_block(id)


func _on_link_pressed() -> void:
	_dialog.close()
	link_pressed.emit()


#While the player has not moved the view, a resize of the frame runs the first view again.
func _on_resized() -> void:
	if not _moved:
		home()


func hover_blocked() -> bool:
	return _drag or _dialog.is_open()


#No hover card behind an open popover, and none while the world is being dragged.
func _on_hover(kind: String, key: String) -> void:
	hovered.emit(kind, key)
	if kind == "" or hover_blocked():
		_tip.hide_tip()
		return
	var mod: TreeNodeTile = _canvas.block(key) if kind == "block" else null
	if mod != null and mod.is_usable():
		sfx_hovered.emit()
	_tip.show_for(kind, key, view())
	_tip.follow(get_local_mouse_position())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click.button_index != MOUSE_BUTTON_LEFT:
			return
		if click.pressed:
			_drag = true
			_dragged = false
			_press_at = click.position
			_pan_at = _pan
			return
		_drag = false
		if _dragged:
			accept_event()
		_dragged = false
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	var move: InputEventMouseMotion = event as InputEventMouseMotion
	if move == null:
		return
	if not _drag:
		_tip.follow(move.position)
		return
	var delta: Vector2 = move.position - _press_at
	if not _dragged and delta.length() < model.def.metrics.drag_slop:
		return
	_dragged = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_tip.hide_tip()
	set_pan(_pan_at + delta)
