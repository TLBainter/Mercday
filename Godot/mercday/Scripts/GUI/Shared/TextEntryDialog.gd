class_name TextEntryDialog extends ModalDialog

#Modal on-screen keyboard text entry on the shared dialog chrome, so Esc reaches the topmost open
#dialog. Shift is sticky: it stays on or off until pressed again and never resets after a typed key.
#The physical keyboard drives it too: a held Shift and the Caps Lock state read from typed letters set it,
#so the key faces and the ABC or abc badge always show the case the next letter gets; CAPS lights while
#Caps Lock is known to be on.
#charset is the body of a regex character class (A-Za-z0-9 _-): keys outside it are not built and
#typed or starting characters outside it are dropped. rule is "min..max": the trimmed text needs
#min characters to confirm and max caps the length together with max_length.

signal done(text: String)

const RED: Color = GuiColors.RED
const COUNT_COLOR: Color = GuiColors.SKY
const ON_FG: Color = GuiColors.INK
const KEY_WIDTH: float = 52.0
const WIDE_KEY_WIDTH: float = 84.0
const SPACE_WIDTH: float = 360.0
const KEY_HEIGHT: float = 42.0
const ROW_GAP: float = 6.0
const LETTERS: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

const KEY_ON_STYLE: StyleBoxFlat = preload("res://Resources/GUI/Theme/Styles/PopupRowSelected.tres")
const KEY_DIM_STYLE: StyleBoxFlat = preload("res://Resources/GUI/Theme/Styles/ButtonBluePressed.tres")

@export var max_length: int = 64
@export var charset: String = "":
	set(value):
		if value == charset:
			return
		charset = value
		_filter = _make_filter(value)
		if is_node_ready():
			_build_keyboard()
@export var rule: String = ""

@onready var count_label: Label = $Box/Pad/Rows/Head/TitleRow/Count
@onready var text_label: Label = $Box/Pad/Rows/Field/FieldRow/Text
@onready var placeholder_label: Label = $Box/Pad/Rows/Field/FieldRow/Placeholder
@onready var rule_label: Label = $Box/Pad/Rows/Rule
@onready var keyboard: VBoxContainer = $Box/Pad/Rows/Keyboard
@onready var case_badge: Label = $Box/Pad/Rows/Field/FieldRow/CaseBadge
@onready var caps_chip: Label = $Box/Pad/Rows/Field/FieldRow/CapsChip

var _text: String = ""
var _shift: bool = true
#Caps Lock as last seen: -1 unknown, 0 off, 1 on.
var _caps: int = -1
var _held_shift: bool = false
var _shift_button: Button = null
var _letter_buttons: Array[Button] = []
var _letter_chars: Array[String] = []
var _filter: RegEx = null


func _ready() -> void:
	super()
	confirmed.connect(func() -> void: done.emit(_text.strip_edges()))
	caps_chip.add_theme_stylebox_override(&"normal", KEY_ON_STYLE)
	caps_chip.add_theme_color_override(&"font_color", ON_FG)
	_build_keyboard()


func open(new_title: String, start_value: String = "", length_limit: int = 64, new_charset: String = "",
		new_rule: String = "") -> void:
	title = new_title
	max_length = length_limit
	charset = new_charset
	rule = new_rule
	_text = _filtered(start_value).left(_cap())
	_shift = true
	_caps = -1
	_held_shift = false
	_refresh()
	present()


func text() -> String:
	return _text


#Single characters, or "Shift", "Del", "Space".
func press_key(k: String) -> void:
	match k:
		"Shift":
			_shift = not _shift
			_refresh()
		"Del":
			_text = _text.substr(0, maxi(0, _text.length() - 1))
			_refresh()
		"Space":
			_append(" ")
		_:
			_append(_cased(k) if _is_letter(k) else k)


func _on_confirm() -> bool:
	return _text.strip_edges().length() >= maxi(1, _bounds().x)


func _append(c: String) -> void:
	if _text.length() >= _cap() or not _allows(c):
		return
	_text += c
	_refresh()


func _is_letter(k: String) -> bool:
	return k.length() == 1 and k.to_upper() != k.to_lower()


#The case Shift selects, or the other case when only that one is allowed.
func _cased(ch: String) -> String:
	var shown: String = ch.to_upper() if _shift else ch.to_lower()
	if _allows(shown):
		return shown
	return ch.to_lower() if _shift else ch.to_upper()


#The rule as (min, max); a max of 0 means no rule.
func _bounds() -> Vector2i:
	var parts: PackedStringArray = rule.split("..")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i.ZERO
	return Vector2i(parts[0].to_int(), parts[1].to_int())


func _cap() -> int:
	var top: int = _bounds().y
	return mini(max_length, top) if top > 0 else max_length


func _rule_text() -> String:
	var bounds: Vector2i = _bounds()
	return "%d to %d characters" % [maxi(1, bounds.x), bounds.y] if bounds.y > 0 else ""


func _make_filter(body: String) -> RegEx:
	if body.is_empty():
		return null
	var re: RegEx = RegEx.create_from_string("^[%s]$" % body)
	return re if re.is_valid() else null


func _allows(c: String) -> bool:
	return _filter == null or _filter.search(c) != null


#A letter key shows either case, so it is built when either case is allowed.
func _key_allowed(ch: String) -> bool:
	return _allows(ch.to_upper()) or _allows(ch.to_lower())


func _filtered(value: String) -> String:
	var kept: String = ""
	for i: int in value.length():
		if _allows(value[i]):
			kept += value[i]
	return kept


func _build_keyboard() -> void:
	for old_row: Node in keyboard.get_children():
		keyboard.remove_child(old_row)
		old_row.queue_free()
	_letter_buttons.clear()
	_letter_chars.clear()
	_shift_button = null
	_add_row(_row_from_chars("1234567890"))
	_add_row(_row_from_chars("QWERTYUIOP"))
	_add_row(_row_from_chars("ASDFGHJKL'"))
	_add_row(_middle_row())
	_add_row(_row_from_chars(".,!?&#@()"))
	_add_row(_bottom_row())
	_refresh()


func _row_from_chars(chars: String) -> Array[Dictionary]:
	var row: Array[Dictionary] = []
	for i: int in chars.length():
		var ch: String = chars.substr(i, 1)
		if _key_allowed(ch):
			row.append({"char": ch, "kind": "normal", "width": KEY_WIDTH})
	return row


#Shift only does something while some letter is allowed in both cases.
func _has_two_case_letter() -> bool:
	for i: int in LETTERS.length():
		var ch: String = LETTERS.substr(i, 1)
		if _allows(ch) and _allows(ch.to_lower()):
			return true
	return false


func _middle_row() -> Array[Dictionary]:
	var row: Array[Dictionary] = []
	if _has_two_case_letter():
		row.append({"char": "Shift", "kind": "dim", "width": WIDE_KEY_WIDTH})
	row.append_array(_row_from_chars("ZXCVBNM"))
	row.append({"char": "Del", "kind": "dim", "width": WIDE_KEY_WIDTH})
	return row


func _bottom_row() -> Array[Dictionary]:
	var row: Array[Dictionary] = _row_from_chars("-")
	if _allows(" "):
		row.append({"char": "Space", "kind": "dim", "width": SPACE_WIDTH})
	row.append_array(_row_from_chars("_"))
	return row


func _add_row(specs: Array[Dictionary]) -> void:
	if specs.is_empty():
		return
	var row_box: HBoxContainer = HBoxContainer.new()
	row_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row_box.add_theme_constant_override("separation", int(ROW_GAP))
	for spec: Dictionary in specs:
		row_box.add_child(_make_key(spec))
	keyboard.add_child(row_box)


func _make_key(spec: Dictionary) -> Button:
	var ch: String = spec["char"]
	var kind: String = spec["kind"]
	var width: float = spec["width"]
	var b: Button = Button.new()
	b.text = ch
	b.custom_minimum_size = Vector2(width, KEY_HEIGHT)
	b.focus_mode = Control.FOCUS_NONE
	_apply_key_font(b, ch)
	b.pressed.connect(press_key.bind(ch))
	if _is_letter(ch):
		_letter_buttons.append(b)
		_letter_chars.append(ch)
	elif ch == "Shift":
		_shift_button = b
	if kind == "dim":
		_style_key(b, "dim")
	return b


func _apply_key_font(b: Button, ch: String) -> void:
	if ch.length() > 1:
		b.add_theme_font_override("font", GuiStyle.SILK_BOLD)
		b.add_theme_font_size_override("font_size", 10)
	elif _is_letter(ch):
		b.add_theme_font_override("font", GuiStyle.BODY)
		b.add_theme_font_size_override("font_size", 16)
	elif ch >= "0" and ch <= "9":
		b.add_theme_font_override("font", GuiStyle.SILK_BOLD)
		b.add_theme_font_size_override("font_size", 14)
	else:
		b.add_theme_font_override("font", GuiStyle.BODY)
		b.add_theme_font_size_override("font_size", 18)


func _style_key(b: Button, kind: String) -> void:
	if kind == "on":
		b.add_theme_stylebox_override("normal", KEY_ON_STYLE)
		b.add_theme_stylebox_override("hover", KEY_ON_STYLE)
		b.add_theme_stylebox_override("pressed", KEY_ON_STYLE)
		b.add_theme_color_override("font_color", ON_FG)
		b.add_theme_color_override("font_hover_color", ON_FG)
		b.add_theme_color_override("font_pressed_color", ON_FG)
	else:
		b.add_theme_stylebox_override("normal", KEY_DIM_STYLE)
		b.remove_theme_stylebox_override("hover")
		b.remove_theme_stylebox_override("pressed")
		b.remove_theme_color_override("font_color")
		b.remove_theme_color_override("font_hover_color")
		b.remove_theme_color_override("font_pressed_color")


func _refresh() -> void:
	if not is_node_ready():
		return
	text_label.text = _text
	placeholder_label.visible = _text.is_empty()
	var cap: int = _cap()
	count_label.text = "%d / %d" % [_text.length(), cap]
	count_label.add_theme_color_override("font_color", RED if _text.length() >= cap else COUNT_COLOR)
	rule_label.text = _rule_text()
	rule_label.visible = rule_label.text != ""
	confirm_button.disabled = not _on_confirm()
	for i: int in _letter_buttons.size():
		_letter_buttons[i].text = _cased(_letter_chars[i])
	if _shift_button != null:
		_style_key(_shift_button, "on" if _shift else "dim")
	case_badge.text = "ABC" if _shift else "abc"
	caps_chip.visible = _caps == 1


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key: InputEventKey = event as InputEventKey
	if not visible or GuiFrameStack.top() != self:
		return
	_read_case(key)
	if not key.pressed:
		return
	#Esc falls through to the base, which cancels.
	if key.keycode == KEY_ESCAPE:
		return
	if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		press_confirm()
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_BACKSPACE:
		press_key("Del")
		get_viewport().set_input_as_handled()
		return
	if key.unicode > 0:
		_append(String.chr(key.unicode))
		get_viewport().set_input_as_handled()


#Tracks the physical Shift and Caps Lock and points the sticky shift at the case the next letter gets; until a typed
#letter shows the Caps Lock state, a physical Shift counts it as off.
func _read_case(key: InputEventKey) -> void:
	if key.keycode == KEY_SHIFT:
		_held_shift = key.pressed
	elif key.keycode == KEY_CAPSLOCK:
		if key.pressed and not key.echo and _caps >= 0:
			_caps = 1 - _caps
	elif key.pressed and key.unicode > 0:
		var ch: String = String.chr(key.unicode)
		if _is_letter(ch):
			_caps = int((ch == ch.to_upper()) != key.shift_pressed)
	else:
		return
	if _caps >= 0 or key.keycode == KEY_SHIFT:
		_shift = (_caps == 1) != _held_shift
	_refresh()
