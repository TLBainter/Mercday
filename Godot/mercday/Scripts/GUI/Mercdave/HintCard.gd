class_name HintCard extends PanelContainer

#The MercDave card: face, title, step and text of the hint Mercdave shows, with Tell Me More, Next
#Hint and Ok (rightmost). The sys_none card is titled Mercdave and shows Ok only. The face shows +5
#while the pointer is over the card.
#Event mode shows one event line at a time in EventText: the text types out with a glitch burst on its
#glitch segments, then the line waits for Ok, a choice button or the step its input names. Ok and the choice
#buttons take their own presses. A left click on the card body, Space or Enter first finishes the typing, then
#counts as Ok on a line that waits for nothing; any other key and any press outside the card pass to the game.
#A press outside the card on a line that waits also finishes the typing. A cleared line leaves the text up and
#takes no input. The choice buttons sit negative left, positive right.

signal advanced
signal choice(label: String)

const TITLE_NONE: String = "Mercdave"
const TITLE_NEW: String = "New: %s"
const STEP: String = "%d of %d"
const EVENT_STEP: String = "Step %s"
const EVENT_W: float = 520.0
const TYPE_CHARS: int = 2
const TYPE_TICK_S: float = 0.026
const GLITCH_S: float = 0.3
const GLITCH_EVERY_S: float = 1.0
const GLITCH_GLYPHS: String = "#$%&*+=?@<>/|~^"
const BUTTON_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/BevelButton.tscn")
const ADVANCE_KEYS: Array[Key] = [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
const NEGATIVE_CHOICES: Array[String] = ["no", "go back", "back", "cancel"]

@onready var face: MercdaveFace = $Row/Face
@onready var title: Label = $Row/Body/Head/Title
@onready var step: Label = $Row/Body/Head/Step
@onready var body: Label = $Row/Body/Text
@onready var event_text: RichTextLabel = $Row/Body/EventText
@onready var wait_label: Label = $Row/Body/Buttons/Wait
@onready var choices: HBoxContainer = $Row/Body/Buttons/Choices
@onready var tell_more: BevelButton = $Row/Body/Buttons/TellMore
@onready var next_hint: BevelButton = $Row/Body/Buttons/NextHint
@onready var ok: BevelButton = $Row/Body/Buttons/Ok

#The pointer target of the last aim and the number of aims; tests read them since warp_mouse does nothing headless.
var aim_point: Vector2 = Vector2(-1, -1)
var aim_count: int = 0
#Called once per typing tick that adds characters.
var type_cue: Callable
#Called once per event line shown.
var line_cue: Callable
var event_mode: bool = false
var _aim_key: Array = []
var _aim_wait: int = 0
var _hint_min_w: float = 0.0
var _line: EventLine = null
var _plain: String = ""
var _typing: bool = false
var _tick_left: float = 0.0
var _clock: float = 0.0
#One entry per glitch segment: from, to, kind, next (burst start time), until (burst end), glyphs.
var _spans: Array[Dictionary] = []


func _ready() -> void:
	add_child(TimeHold.new())
	type_cue = GameSfx.play_mercdave_type
	line_cue = GameSfx.play_mercdave_text
	for button: BevelButton in [tell_more, next_hint, ok]:
		_use_card_sfx(button)
	tell_more.pressed.connect(Mercdave.tell_more)
	next_hint.pressed.connect(Mercdave.next_hint)
	ok.pressed.connect(_on_ok)
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	item_rect_changed.connect(_queue_aim)
	minimum_size_changed.connect(_refit, CONNECT_DEFERRED)
	event_text.add_theme_font_override(&"normal_font", body.get_theme_font(&"font"))
	event_text.add_theme_font_size_override(&"normal_font_size", body.get_theme_font_size(&"font_size"))
	event_text.add_theme_color_override(&"default_color", body.get_theme_color(&"font_color"))
	set_process(false)
	fill()


#Reads the shown hint from Mercdave; the layer sets the width (344 docked, else 384). Event mode keeps its line.
func fill() -> void:
	if not is_node_ready() or event_mode:
		return
	var id: StringName = Mercdave.current
	var none: bool = id == HintBook.SYS_NONE or not HintBook.is_valid(id)
	title.text = TITLE_NONE if none else TITLE_NEW % HintBook.label(id)
	step.visible = not none and Mercdave.step >= 0
	step.text = STEP % [Mercdave.step + 1, Mercdave.step_total]
	var shown: StringName = HintBook.SYS_NONE if none else id
	body.text = HintBook.more(shown) if Mercdave.showing_more else HintBook.text(shown)
	tell_more.visible = not none and HintBook.has_more(id) and not Mercdave.showing_more
	next_hint.visible = Mercdave.has_next()
	reset_size()
	_queue_aim()


func set_event_mode(on: bool) -> void:
	if on == event_mode:
		return
	event_mode = on
	if on:
		_hint_min_w = custom_minimum_size.x
		custom_minimum_size.x = EVENT_W
		step.visible = false
		tell_more.visible = false
		next_hint.visible = false
	else:
		custom_minimum_size.x = _hint_min_w
		_line = null
		_typing = false
		_spans.clear()
		event_text.text = ""
		_clear_choices()
		wait_label.visible = false
		ok.visible = true
		face.set_level_override(MercdaveFace.LEVEL_CLEAR)
	body.visible = not on
	event_text.visible = on
	_sync_process()
	fill()
	reset_size()


#Shows line as event step step and starts typing it. wait_hint shows in the button row of a line whose type,
#pick or click input the card does not answer itself.
#step_name, when set, is shown as the step in place of step_number.
func show_line(line: EventLine, step_number: int, wait_hint: String = "", step_name: String = "") -> void:
	if not event_mode:
		set_event_mode(true)
	_line = line
	if line_cue.is_valid():
		line_cue.call()
	face.set_level_override(line.face)
	step.visible = true
	step.text = EVENT_STEP % (step_name if step_name != "" else str(step_number))
	_plain = ""
	_spans.clear()
	for segment: Dictionary in line.segments:
		var text: String = String(segment["text"])
		var kind: StringName = segment.get("glitch", &"")
		if kind != &"" and not text.is_empty():
			_spans.append({"from": _plain.length(), "to": _plain.length() + text.length(), "kind": kind,
				"next": 0.0, "until": -1.0, "glyphs": ""})
		_plain += text
	event_text.text = _plain
	event_text.visible_characters = 0
	_tick_left = 0.0
	_clock = 0.0
	_typing = not _plain.is_empty()
	_clear_choices()
	for label: String in ordered_choices(line.choices):
		var button: BevelButton = BUTTON_SCENE.instantiate() as BevelButton
		button.text = label
		button.min_size = Vector2(0, 28)
		button.custom_minimum_size = Vector2(0, 28)
		button.pad_x = 4.0
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		_use_card_sfx(button)
		button.pressed.connect(_on_choice.bind(label))
		choices.add_child(button)
	choices.visible = not line.choices.is_empty()
	var asks: bool = line.type_var != &"" or line.pick != &"" or line.click != &""
	wait_label.text = wait_hint
	wait_label.visible = asks and line.choices.is_empty() and not wait_hint.is_empty()
	ok.visible = not _waits()
	if not _typing:
		_end_typing()
	_sync_process()
	reset_size()
	_queue_aim()


#Leaves the shown text up with no Ok, no choices and no input, so a stale line never takes a press.
func clear_line() -> void:
	if _line == null:
		return
	_line = null
	_typing = false
	event_text.visible_characters = -1
	_clear_choices()
	ok.visible = false
	wait_label.visible = false
	_sync_process()


#The choice labels left to right: the negative ones (No, Go Back) first, then the rest, each in sheet order.
static func ordered_choices(labels: PackedStringArray) -> PackedStringArray:
	var left: PackedStringArray = PackedStringArray()
	var right: PackedStringArray = PackedStringArray()
	for label: String in labels:
		if NEGATIVE_CHOICES.has(label.strip_edges().to_lower()):
			left.append(label)
		else:
			right.append(label)
	left.append_array(right)
	return left


#Shows the whole line at once; no signal and no typing cue.
func finish_typing() -> void:
	if _typing:
		_end_typing()
		_sync_process()


func is_typing() -> bool:
	return _typing


#A wrapped label measured before its width settles grows the card; it shrinks back once it has.
func _refit() -> void:
	if visible and size != get_combined_minimum_size():
		reset_size()


func _end_typing() -> void:
	_typing = false
	event_text.visible_characters = -1


func _use_card_sfx(button: BevelButton) -> void:
	button.click_sfx = UiSfx.config.mercdave_click
	button.hover_sfx = UiSfx.config.mercdave_hover


#True while the shown line waits for a choice or for the step its input names, never for Ok.
func _waits() -> bool:
	return _line != null and (not _line.choices.is_empty() or _line.type_var != &"" or _line.pick != &""
		or _line.click != &"")


func _clear_choices() -> void:
	for button: Node in choices.get_children():
		choices.remove_child(button)
		button.queue_free()
	choices.visible = false


func _on_ok() -> void:
	if not event_mode:
		Mercdave.ok()
	elif _typing:
		finish_typing()
	elif _line != null and not _waits():
		advanced.emit()


func _on_choice(label: String) -> void:
	if not event_mode:
		return
	if _typing:
		finish_typing()
	else:
		choice.emit(label)


func _input(event: InputEvent) -> void:
	if take_press(event):
		get_viewport().set_input_as_handled()


#Acts on a click or key press while an event line is up and returns whether the card took it.
func take_press(event: InputEvent) -> bool:
	if not event_mode or _line == null or not is_visible_in_tree():
		return false
	var key: InputEventKey = event as InputEventKey
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if key != null:
		if not key.pressed or key.echo or not ADVANCE_KEYS.has(key.keycode) or key.alt_pressed:
			return false
	elif mouse != null:
		if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
			return false
		if not _holds(self, mouse):
			if _typing and _waits():
				finish_typing()
			return false
		if _on_button(mouse):
			return false
	else:
		return false
	if _typing:
		finish_typing()
	elif _waits():
		return false
	else:
		advanced.emit()
	UiSfx.play_click(ok)
	if ok.is_visible_in_tree():
		ok.button_down.emit()
	return true


#True when the press lands on Ok or a choice that is shown and enabled, so the button takes it itself.
func _on_button(mouse: InputEventMouseButton) -> bool:
	var buttons: Array[Node] = [ok]
	buttons.append_array(choices.get_children())
	for node: Node in buttons:
		var button: BaseButton = node as BaseButton
		if button != null and button.is_visible_in_tree() and not button.disabled and _holds(button, mouse):
			return true
	return false


static func _holds(control: Control, mouse: InputEventMouseButton) -> bool:
	var local: InputEventMouseButton = control.make_input_local(mouse) as InputEventMouseButton
	return Rect2(Vector2.ZERO, control.size).has_point(local.position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		if not visible:
			face.hovered = false
			_aim_key = []
			set_process(false)
		elif event_mode:
			_sync_process()


#The first visible of Tell Me More, Next Hint and Ok, the button the pointer jumps to.
func aim_button() -> BevelButton:
	for button: BevelButton in [tell_more, next_hint, ok]:
		if button.visible:
			return button
	return null


#An open, moved or refilled card aims two frames later, once the layout has settled; nothing aims per frame.
func _queue_aim() -> void:
	if not visible:
		return
	_aim_wait = 2
	set_process(true)


func _process(delta: float) -> void:
	if _aim_wait > 0:
		_aim_wait -= 1
		if _aim_wait == 0:
			_aim_now()
	if _line != null:
		_type(delta)
		_glitch(delta)
	_sync_process()


func _sync_process() -> void:
	var busy: bool = _line != null and (_typing or _spans.any(func(span: Dictionary) -> bool:
		return float(span["until"]) >= 0.0 or float(span["next"]) < INF))
	set_process(visible and (_aim_wait > 0 or busy))


func _type(delta: float) -> void:
	if not _typing:
		return
	_tick_left += delta
	while _typing and _tick_left >= TYPE_TICK_S:
		_tick_left -= TYPE_TICK_S
		event_text.visible_characters = mini(event_text.visible_characters + TYPE_CHARS, _plain.length())
		if type_cue.is_valid():
			type_cue.call()
		if event_text.visible_characters >= _plain.length():
			_end_typing()


#A typed glitch segment swaps its characters for random glyphs for GLITCH_S; a continuous one repeats it
#every GLITCH_EVERY_S. Spaces stay, so the text keeps its length.
func _glitch(delta: float) -> void:
	_clock += delta
	var changed: bool = false
	for span: Dictionary in _spans:
		var until: float = span["until"]
		if until >= 0.0 and _clock >= until:
			span["until"] = -1.0
			changed = true
		var typed: bool = not _typing or event_text.visible_characters >= int(span["to"])
		if typed and float(span["until"]) < 0.0 and _clock >= float(span["next"]):
			span["until"] = _clock + GLITCH_S
			span["next"] = _clock + GLITCH_EVERY_S if span["kind"] == &"continuous" else INF
			span["glyphs"] = _scramble(_plain.substr(int(span["from"]), int(span["to"]) - int(span["from"])))
			changed = true
	if changed:
		_render()


func _render() -> void:
	var shown: String = _plain
	for span: Dictionary in _spans:
		if float(span["until"]) >= 0.0:
			var from: int = span["from"]
			shown = shown.substr(0, from) + String(span["glyphs"]) + shown.substr(int(span["to"]))
	var count: int = event_text.visible_characters
	event_text.text = shown
	event_text.visible_characters = count


static func _scramble(text: String) -> String:
	var out: String = ""
	for i: int in text.length():
		var c: String = text[i]
		out += c if c == " " else GLITCH_GLYPHS[randi() % GLITCH_GLYPHS.length()]
	return out


#Warps the pointer once per new button, card rect, hint or page; a hover animation of the button never re-aims.
func _aim_now() -> void:
	if not is_visible_in_tree():
		return
	var button: BevelButton = aim_button()
	if button == null:
		return
	var key: Array = [button.name, _line] if event_mode else [button.name, global_position, size, Mercdave.current,
		Mercdave.showing_more]
	if key == _aim_key:
		return
	_aim_key = key
	aim_count += 1
	aim_point = button.get_global_rect().get_center()
	get_viewport().warp_mouse(aim_point)


#The card buttons pass the mouse (PASS filter), so moving onto one keeps the card hovered.
func _set_hover(on: bool) -> void:
	face.hovered = on and visible
