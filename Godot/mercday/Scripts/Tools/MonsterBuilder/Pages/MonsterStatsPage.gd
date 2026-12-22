@tool
class_name MonsterStatsPage extends BuilderPage

#CGN, DEX, VGR and WIL weights from 0 to 4 with a total of 5 or less. Each stepper's ceiling follows the points the
#others leave, so a step past the total is refused. The preview spreads the stat points at the lowest and highest level.

const STEPPER_WIDTH: float = 140.0
const PREVIEW_WIDTH: float = 90.0
const BLANK_LOW: int = 1
const BLANK_HIGH: int = 20
const TIE_NOTE: String = "Leftover points go to a highest weight stat; ties pick one at random each roll."
const NO_DICE: String = "No extra dice"

var steppers: Dictionary = {}
var total_label: Label = null
var preview_grid: GridContainer = null
var preview_cells: Dictionary = {}
var level_heads: Array[Label] = []
var dice_stepper: ToolQuantityStepper = null
var dice_label: Label = null

var _loading: bool = false
var _levels: Vector2i = Vector2i(BLANK_LOW, BLANK_HIGH)


func _init() -> void:
	page_title = "Stats"
	summary = "Weights steer where a monster's stat points go as it levels. Each is 0 to 4; together they reach 5 at most."


func _build() -> void:
	for i: int in range(MonsterRowParser.WEIGHT_COLUMNS.size()):
		var column: String = MonsterRowParser.WEIGHT_COLUMNS[i]
		var row: HBoxContainer = _row(body, column)
		var stepper: ToolQuantityStepper = ToolQuantityStepper.make(0, MonsterRowParser.WEIGHT_MAX, 0)
		stepper.custom_minimum_size.x = STEPPER_WIDTH
		stepper.value_changed.connect(_on_weight_changed)
		row.add_child(stepper)
		row.add_child(_label(MonsterDef.WEIGHT_KEYS[i].capitalize(), &"DescriptionLabel"))
		steppers[column] = stepper
	var total_row: HBoxContainer = _row(body, "Total")
	total_label = _label("", &"")
	total_row.add_child(total_label)
	var dice_row: HBoxContainer = _row(body, "Level dice shift")
	dice_stepper = ToolQuantityStepper.make(MonsterRowParser.DICE_SHIFT_MIN, MonsterRowParser.DICE_SHIFT_MAX, 0)
	dice_stepper.custom_minimum_size.x = STEPPER_WIDTH
	dice_stepper.value_changed.connect(_on_weight_changed)
	dice_row.add_child(dice_stepper)
	dice_label = _label("", &"DescriptionLabel")
	dice_label.name = "DiceBands"
	dice_row.add_child(dice_label)
	var preview_panel: VBoxContainer = _panel(body, "StatPreview")
	preview_panel.visible = true
	preview_panel.add_child(_label("Stat points preview", &"HeadingLabel"))
	preview_grid = GridContainer.new()
	preview_grid.columns = 3
	preview_grid.add_theme_constant_override(&"h_separation", 16)
	preview_panel.add_child(preview_grid)
	preview_grid.add_child(_sized_label("Stat", &"HeadingLabel"))
	for i: int in range(2):
		var head: Label = _sized_label("", &"HeadingLabel")
		level_heads.append(head)
		preview_grid.add_child(head)
	for i: int in range(MonsterDef.WEIGHT_KEYS.size()):
		preview_grid.add_child(_sized_label(MonsterRowParser.WEIGHT_COLUMNS[i], &""))
		var pair: Array[Label] = []
		for j: int in range(2):
			var cell: Label = _sized_label("", &"")
			pair.append(cell)
			preview_grid.add_child(cell)
		preview_cells[MonsterDef.WEIGHT_KEYS[i]] = pair
	var note: Label = _label(TIE_NOTE, &"DescriptionLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preview_panel.add_child(note)
	_refresh()


func is_complete() -> bool:
	return total() <= MonsterRowParser.WEIGHT_TOTAL_MAX


func total() -> int:
	var sum: int = 0
	for column: String in steppers:
		sum += (steppers[column] as ToolQuantityStepper).value
	return sum


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	_loading = true
	_levels = preview_levels(draft.level_min, draft.level_max)
	for column: String in steppers:
		var stepper: ToolQuantityStepper = steppers[column]
		stepper.max_value = MonsterRowParser.WEIGHT_MAX
		stepper.set_value_silent(clampi(int(draft.weights.get(column, 0)), 0, MonsterRowParser.WEIGHT_MAX))
	dice_stepper.set_value_silent(clampi(draft.level_dice, MonsterRowParser.DICE_SHIFT_MIN, MonsterRowParser.DICE_SHIFT_MAX))
	_loading = false
	_refresh()


func store_draft(builder_draft: BuilderDraft) -> void:
	var draft: MonsterDraft = builder_draft as MonsterDraft
	for column: String in steppers:
		draft.weights[column] = (steppers[column] as ToolQuantityStepper).value
	draft.level_dice = dice_stepper.value


#The band lines of the previewed levels with the shift applied, one per line; NO_DICE when no level adds a die.
static func dice_text(levels: Vector2i, shift: int) -> String:
	var lines: Array[String] = MonsterDice.band_lines(levels.x, levels.y, shift)
	return "\n".join(lines) if not lines.is_empty() else NO_DICE


#The lowest and highest level to preview: the row's own when filled, else 1 and 20, kept inside the sheet level range.
static func preview_levels(level_min: int, level_max: int) -> Vector2i:
	var low: int = level_min if level_min >= MonsterRowParser.LEVEL_MIN else BLANK_LOW
	var high: int = level_max if level_max >= MonsterRowParser.LEVEL_MIN else maxi(low, BLANK_HIGH)
	low = clampi(low, MonsterRowParser.LEVEL_MIN, ContractDataValidator.LEVEL_CAP)
	high = clampi(high, low, ContractDataValidator.LEVEL_CAP)
	return Vector2i(low, high)


func weights_by_key() -> Dictionary:
	var out: Dictionary = {}
	for i: int in range(MonsterRowParser.WEIGHT_COLUMNS.size()):
		out[MonsterDef.WEIGHT_KEYS[i]] = (steppers[MonsterRowParser.WEIGHT_COLUMNS[i]] as ToolQuantityStepper).value
	return out


func _refresh() -> void:
	var sum: int = total()
	total_label.text = "%d of %d" % [sum, MonsterRowParser.WEIGHT_TOTAL_MAX]
	for column: String in steppers:
		var stepper: ToolQuantityStepper = steppers[column]
		var room: int = MonsterRowParser.WEIGHT_TOTAL_MAX - (sum - stepper.value)
		stepper.max_value = clampi(room, stepper.value, MonsterRowParser.WEIGHT_MAX)
	dice_label.text = dice_text(_levels, dice_stepper.value)
	var weights: Dictionary = weights_by_key()
	var levels: Array[int] = [_levels.x, _levels.y]
	for j: int in range(2):
		level_heads[j].text = "Level %d (%d pts)" % [levels[j], MonsterStats.points_for(levels[j])]
		var spread: Dictionary = MonsterStats.distribute(weights, levels[j])
		for key: String in preview_cells:
			(preview_cells[key][j] as Label).text = str(int(spread.get(key, 0)))


func _on_weight_changed(_new_value: int) -> void:
	if _loading:
		return
	_refresh()
	notify_changed()


static func _sized_label(text: String, variation: StringName) -> Label:
	var made: Label = _label(text, variation)
	made.custom_minimum_size.x = PREVIEW_WIDTH
	return made
