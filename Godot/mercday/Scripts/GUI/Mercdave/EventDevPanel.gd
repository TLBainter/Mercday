class_name EventDevPanel extends PanelContainer

#The dev panel of an event line: the Position and Screen Shake picks of one sheet row and the data cell they make.
#A Position press emits pos_picked; Test plays the bound ScreenShake at the slider level and emits shake_picked.
#The data field holds EventCell.format of the row's keys with the picks laid over them; Copy puts it on the
#clipboard. The panel writes no file. show_row is called once the panel is in the tree.

signal pos_picked(pos: StringName)
signal shake_picked(level: int)

const NAMED: Array[StringName] = [&"auto", &"beside", &"time", &"guild"]
const DEFAULT_POS: StringName = &"auto"
const KEY_POS: String = "pos"
const KEY_SHAKE: String = "shake"
const DEFAULTS: Dictionary = {"pos": "auto", "shake": 0}
const BUTTON_HEIGHT: float = 28.0
const SELECTED_KIND: StringName = &"orange"

@export var title_path: NodePath
@export var named_path: NodePath
@export var grid_path: NodePath
@export var slider_path: NodePath
@export var level_path: NodePath
@export var test_path: NodePath
@export var data_path: NodePath
@export var copy_path: NodePath

#The card and the shake the picks are for, stored by bind.
var card: HintCard = null
var shake: ScreenShake = null
var row_id: StringName = &""
#The Position buttons by pos: the four named ones, then the nine anchors.
var pos_buttons: Dictionary = {}
var title: Label = null
var level_label: Label = null
var slider: PixelSlider = null
var test_button: BevelButton = null
var data_field: LineEdit = null
var copy_button: BevelButton = null

var _picks: Dictionary = {}
var _group: ButtonGroup = ButtonGroup.new()


func _ready() -> void:
	title = get_node(title_path) as Label
	level_label = get_node(level_path) as Label
	slider = get_node(slider_path) as PixelSlider
	test_button = get_node(test_path) as BevelButton
	data_field = get_node(data_path) as LineEdit
	copy_button = get_node(copy_path) as BevelButton
	_fill(get_node(named_path), NAMED)
	_fill(get_node(grid_path), CardPlacement.ANCHORS)
	slider.max_value = float(ScreenShake.MAX_LEVEL)
	slider.value_changed.connect(_on_level_changed)
	test_button.pressed.connect(_on_test)
	copy_button.pressed.connect(copy_data)
	show_row(&"", {})


func bind(for_card: HintCard, for_shake: ScreenShake) -> void:
	card = for_card
	shake = for_shake


#Shows the row id, selects the Position button of data pos (auto when absent) and sets the slider to data shake (0 when
#absent). The picks start as the row's own keys, so the data string keeps the keys the panel does not edit.
func show_row(id: StringName, data: Dictionary) -> void:
	row_id = id
	title.text = String(id)
	_picks.clear()
	for key: Variant in data:
		_picks[str(key)] = data[key]
	_mark(StringName(str(_picks.get(KEY_POS, DEFAULT_POS))))
	slider.set_value_silent(float(str(_picks.get(KEY_SHAKE, 0)).to_int()))
	_pick_level(int(slider.value))
	_refresh()


#Puts the data string on the clipboard; a display server without one leaves it alone.
func copy_data() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(data_field.text)


func _fill(row: Node, ids: Array[StringName]) -> void:
	for pos: StringName in ids:
		var button: BevelButton = BevelButton.make(String(pos), &"blue", Vector2(0.0, BUTTON_HEIGHT))
		button.name = String(pos)
		button.toggle_mode = true
		button.button_group = _group
		button.active_kind = SELECTED_KIND
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_pos_pressed.bind(pos))
		row.add_child(button)
		pos_buttons[pos] = button


func _mark(pos: StringName) -> void:
	_picks[KEY_POS] = String(pos)
	for key: StringName in pos_buttons:
		(pos_buttons[key] as BevelButton).set_pressed_no_signal(key == pos)


func _pick_level(level: int) -> void:
	_picks[KEY_SHAKE] = level
	level_label.text = str(level)


func _refresh() -> void:
	data_field.text = EventCell.format(_picks, DEFAULTS)


func _on_pos_pressed(pos: StringName) -> void:
	_mark(pos)
	_refresh()
	pos_picked.emit(pos)


func _on_level_changed(value: float) -> void:
	_pick_level(int(value))
	_refresh()


func _on_test() -> void:
	var level: int = int(slider.value)
	if is_instance_valid(shake):
		shake.shake(level)
	shake_picked.emit(level)
