@tool
class_name ConsequenceSteppers extends VBoxContainer

#One stepper per consequence kind in CheckSheet.CONSEQUENCE_KINDS order, 0 to the kind's far bound (flaws counts up).
#Each scoped kind (hp, ep, mp) has a Roller / All pair shown while its value is not 0.
#set_values, set_scopes and clear stay silent; a user step or scope pick emits changed once.

signal changed

const CAPTIONS: Dictionary = {"retry": "Retry", "hp": "HP", "ep": "EP", "mp": "MP", "guild": "Guild",
	"flaws": "Flaws"}
const CAPTION_WIDTH: float = 60.0
const ROW_GAP: int = 8
const BUTTON_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolBevelButton.tscn")
const SCOPE_SIZE: Vector2 = Vector2(64.0, 30.0)

var _steppers: Dictionary = {}
var _scope_rows: Dictionary = {}
var _scope_buttons: Dictionary = {}


func _init() -> void:
	add_theme_constant_override(&"separation", 4)
	for kind: String in CheckSheet.CONSEQUENCE_KINDS:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", ROW_GAP)
		var caption: Label = Label.new()
		caption.text = String(CAPTIONS.get(kind, kind))
		caption.theme_type_variation = &"DescriptionLabel"
		caption.custom_minimum_size = Vector2(CAPTION_WIDTH, 0)
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(caption)
		var bounds: Vector2i = CheckSheet.consequence_bounds(kind)
		var made: ToolQuantityStepper = ToolQuantityStepper.make(mini(bounds.x, 0), maxi(bounds.y, 0), 0)
		made.value_changed.connect(_on_value_changed)
		row.add_child(made)
		if kind in CheckSheet.SCOPED_KINDS:
			row.add_child(_scope_pair(kind))
		add_child(row)
		_steppers[kind] = made


func values() -> Dictionary:
	var out: Dictionary = {}
	for kind: String in CheckSheet.CONSEQUENCE_KINDS:
		out[kind] = stepper(kind).value
	return out


#Silent; a kind missing from amounts goes to 0.
func set_values(amounts: Dictionary) -> void:
	for kind: String in CheckSheet.CONSEQUENCE_KINDS:
		stepper(kind).set_value_silent(int(amounts.get(kind, 0)))
	_show_scopes()


#{kind: "all"} for each scoped kind set to All; Roller is the default and is left out.
func scopes() -> Dictionary:
	var out: Dictionary = {}
	for kind: String in CheckSheet.SCOPED_KINDS:
		if ((_scope_buttons[kind] as Array)[1] as BaseButton).button_pressed:
			out[kind] = "all"
	return out


#Silent; a kind missing from picks goes to Roller.
func set_scopes(picks: Dictionary) -> void:
	for kind: String in CheckSheet.SCOPED_KINDS:
		var all: bool = String(picks.get(kind, "")) == "all"
		var pair: Array = _scope_buttons[kind] as Array
		(pair[0] as BaseButton).set_pressed_no_signal(not all)
		(pair[1] as BaseButton).set_pressed_no_signal(all)


func clear() -> void:
	set_values({})
	set_scopes({})


func scope_row(kind: String) -> Control:
	return _scope_rows.get(kind, null) as Control


func stepper(kind: String) -> ToolQuantityStepper:
	return _steppers.get(kind, null) as ToolQuantityStepper


func _scope_pair(kind: String) -> HBoxContainer:
	var pair: HBoxContainer = HBoxContainer.new()
	pair.add_theme_constant_override(&"separation", 0)
	pair.visible = false
	var group: ButtonGroup = ButtonGroup.new()
	var buttons: Array = []
	for scope: String in CheckSheet.CONSEQUENCE_SCOPES:
		var toggle: BevelButton = BUTTON_SCENE.instantiate() as BevelButton
		toggle.text = scope.capitalize()
		toggle.kind = &"blue"
		toggle.active_kind = &"orange"
		toggle.min_size = SCOPE_SIZE
		toggle.custom_minimum_size = SCOPE_SIZE
		toggle.toggle_mode = true
		toggle.button_group = group
		toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		toggle.toggled.connect(_on_scope_toggled)
		pair.add_child(toggle)
		buttons.append(toggle)
	(buttons[0] as BaseButton).set_pressed_no_signal(true)
	_scope_rows[kind] = pair
	_scope_buttons[kind] = buttons
	return pair


func _show_scopes() -> void:
	for kind: String in CheckSheet.SCOPED_KINDS:
		scope_row(kind).visible = stepper(kind).value != 0


func _on_value_changed(_new_value: int) -> void:
	_show_scopes()
	changed.emit()


func _on_scope_toggled(now_on: bool) -> void:
	if now_on:
		changed.emit()
