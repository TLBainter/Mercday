class_name SalaryModule extends PanelContainer

#The monthly wage chip at the foot of the merc card. The colour warns as the wage eats into the
#bank and a click hands the merc to the SalaryDialog.

const AFFORDABLE_SHARE: float = 0.1
const EDGE_HI: Color = GuiColors.BLUE_HI
const EDGE_LO: Color = GuiColors.BLUE_LO
const EDGE_PX: float = 3.0
const TOOLTIP: String = "Click to manage salary"
const OWED_TEXT: String = "Owed: %d notes"
const OWED_COLOR: Color = GuiColors.AMBER

#UiSfx plays its click on this signal too.
signal pressed

@export var monthly_salary: int = 0:
	set(value):
		monthly_salary = value
		_refresh()
@export var notes: int = 0:
	set(value):
		notes = value
		_refresh()
#Notes the guild still owes the merc; the chip lists them under the wage while above zero.
@export var owed: int = 0:
	set(value):
		owed = value
		_refresh()
@export var text_path: NodePath = ^"Row/Text"

@onready var value_label: Label = $Row/Text/Value

var owed_label: Label = null


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = TOOLTIP
	owed_label = Label.new()
	owed_label.name = "Owed"
	owed_label.add_theme_color_override("font_color", OWED_COLOR)
	get_node(text_path).add_child(owed_label)
	_refresh()


#The bevel rides the panel edge: a stylebox has no inset shadow and a child of a
#PanelContainer would be laid inside the content margins.
func _draw() -> void:
	BevelButton.paint_edges(self, Rect2(Vector2.ZERO, size), EDGE_HI, EDGE_LO, EDGE_PX,
		BevelButton.BEVEL_TOP | BevelButton.BEVEL_BOTTOM)


func set_salary(salary: int, bank_notes: int, owed_total: int = 0) -> void:
	monthly_salary = salary
	notes = bank_notes
	owed = owed_total


func color() -> Color:
	return color_for(monthly_salary, notes)


static func color_for(salary: int, bank_notes: int) -> Color:
	if salary > bank_notes:
		return GuiColors.RED
	if float(salary) > float(bank_notes) * AFFORDABLE_SHARE:
		return GuiColors.ORANGE
	return GuiColors.GREEN


func _refresh() -> void:
	if not is_node_ready():
		return
	value_label.text = str(monthly_salary)
	value_label.add_theme_color_override("font_color", color())
	if owed_label != null:
		owed_label.text = OWED_TEXT % owed
		owed_label.visible = owed > 0


func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press != null and press.pressed and press.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()
