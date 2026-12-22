class_name SettingRow extends HBoxContainer
#One row of the settings window for one SettingDefs row: an indent by depth, a caret on a parent row, the label, a
#caption and the value control. Level and choice rows use an OptionDropdown, volume rows a PixelSlider in percent and
#check rows a FilterCheckRow. A row with nothing backed under it is greyed with the tooltip UNBACKED_TIP. The row only
#emits picked; the owner stores the value.

signal picked(key: StringName, value: Variant)
signal caret_toggled(key: StringName, open: bool)

const DROPDOWN_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/OptionDropdown.tscn")
const SLIDER_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/PixelSlider.tscn")
const INDENT_BASE: float = 8.0
const INDENT_STEP: float = 28.0
const UNBACKED_TIP: String = "Not available yet"
const CUSTOM_TEXT: String = "Custom"
const CUSTOM_COLOR: Color = GuiColors.AMBER
const TOGGLE_SIZE: Vector2 = Vector2(150, 30)
const SLIDER_WIDTH: float = 200.0
const VOLUME_STEPS: float = 100.0
const DISABLED_ALPHA: float = 0.4

@export var indent_path: NodePath
@export var caret_path: NodePath
@export var name_path: NodePath
@export var caption_path: NodePath
@export var slot_path: NodePath

var key: StringName = &""
var def: Dictionary = {}
var depth: int = 0
var expanded: bool = true
var enabled: bool = true
var dropdown: OptionDropdown = null
var slider: PixelSlider = null
var check: FilterCheckRow = null

var _indent: Control = null
var _caret: Button = null
var _name: Label = null
var _caption: Label = null
var _slot: HBoxContainer = null


func _ready() -> void:
	_indent = get_node(indent_path) as Control
	_caret = get_node(caret_path) as Button
	_name = get_node(name_path) as Label
	_caption = get_node(caption_path) as Label
	_slot = get_node(slot_path) as HBoxContainer
	_caret.pressed.connect(func() -> void: set_expanded(not expanded, true))


#Builds the row for row_def at depth; call once, after the row is in the tree.
func setup(row_def: Dictionary, row_depth: int) -> void:
	def = row_def
	key = row_def.key
	depth = row_depth
	name = String(key)
	_indent.custom_minimum_size.x = indent_width(row_depth)
	_name.text = str(row_def.get("label", ""))
	_caret.visible = not SettingDefs.children(key).is_empty()
	_paint_caret()
	enabled = is_live(row_def)
	match row_def.kind:
		&"level", &"choice":
			dropdown = DROPDOWN_SCENE.instantiate() as OptionDropdown
			_slot.add_child(dropdown)
			dropdown.toggle.custom_minimum_size = TOGGLE_SIZE
			dropdown.set_options(row_options(row_def))
			dropdown.disabled = not enabled
			dropdown.option_selected.connect(_on_option)
		&"volume":
			slider = SLIDER_SCENE.instantiate() as PixelSlider
			_slot.add_child(slider)
			slider.custom_minimum_size.x = SLIDER_WIDTH
			slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slider.min_value = 0.0
			slider.max_value = VOLUME_STEPS
			slider.step = 1.0
			slider.disabled = not enabled
			slider.value_changed.connect(func(v: float) -> void: picked.emit(key, v / VOLUME_STEPS))
		&"check":
			check = FilterCheckRow.make_check("", bool(row_def.get("default", false)))
			_slot.add_child(check)
			check.disabled = not enabled
			check.toggled.connect(func(on: bool) -> void: picked.emit(key, on))
	tooltip_text = "" if enabled else UNBACKED_TIP
	_name.tooltip_text = tooltip_text
	_name.mouse_filter = Control.MOUSE_FILTER_PASS
	_name.modulate.a = 1.0 if enabled else DISABLED_ALPHA
	_apply_tip()


#A greyed row carries UNBACKED_TIP on its control; the drop-down toggle needs it again after each refresh.
func _apply_tip() -> void:
	if enabled or control() == null:
		return
	control().tooltip_text = UNBACKED_TIP
	if dropdown != null:
		dropdown.toggle.tooltip_text = UNBACKED_TIP


static func indent_width(row_depth: int) -> float:
	return INDENT_BASE + INDENT_STEP * row_depth


#True when the row is backed or a backed row sits below it.
static func is_live(row_def: Dictionary) -> bool:
	if row_def.get("backed", false):
		return true
	for leaf: Dictionary in SettingDefs.leaves(row_def.key):
		if leaf.get("backed", false):
			return true
	return false


#NONE_OPTION first on a row with none true, then the row options.
static func row_options(row_def: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if row_def.get("none", false):
		out.append(SettingDefs.NONE_OPTION)
	out.append_array(row_def.get("options", SettingDefs.NO_OPTIONS))
	return out


#Replaces the drop-down options; an option may carry a value that picked hands out in place of its key.
func set_choices(opts: Array[Dictionary]) -> void:
	if dropdown != null:
		dropdown.set_options(opts)
		_apply_tip()


#Shows v without emitting picked. &"custom" on a drop-down reads CUSTOM_TEXT in CUSTOM_COLOR.
func show_value(v: Variant) -> void:
	if dropdown != null:
		_show_option(v)
	elif slider != null:
		slider.set_value_silent(float(v) * VOLUME_STEPS)
	elif check != null:
		check.set_pressed_no_signal(bool(v))
	_apply_tip()


func set_caption(text: String) -> void:
	_caption.text = text
	_caption.visible = text != ""


func caption_text() -> String:
	return _caption.text if _caption.visible else ""


func value_text() -> String:
	return dropdown.button_text() if dropdown != null else ""


#The drop-down, slider or check of the row.
func control() -> Control:
	if dropdown != null:
		return dropdown
	if slider != null:
		return slider
	return check


func has_caret() -> bool:
	return _caret.visible


func set_expanded(open: bool, emit: bool = false) -> void:
	expanded = open
	_paint_caret()
	if emit:
		caret_toggled.emit(key, open)


func _paint_caret() -> void:
	_caret.icon = Icons.tinted("caret_down" if expanded else "caret_right", GuiColors.CREAM, 1, true)


func _show_option(v: Variant) -> void:
	var found: StringName = &""
	for opt: Dictionary in dropdown.options:
		var shown: Variant = opt.get("value", opt.key)
		if typeof(shown) == typeof(v) and shown == v:
			found = opt.key
			break
	dropdown.selected = found
	var custom: bool = found == &"" and v is StringName and v == &"custom"
	if custom:
		dropdown.toggle.text = CUSTOM_TEXT
	for slot: StringName in [&"font_color", &"font_hover_color", &"font_focus_color"]:
		if custom:
			dropdown.toggle.add_theme_color_override(slot, CUSTOM_COLOR)
		else:
			dropdown.toggle.remove_theme_color_override(slot)


func _on_option(option_key: StringName) -> void:
	for opt: Dictionary in dropdown.options:
		if opt.key == option_key:
			picked.emit(key, opt.get("value", option_key))
			return
