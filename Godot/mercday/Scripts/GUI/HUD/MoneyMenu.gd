class_name MoneyMenu extends HBoxContainer

#Bank notes and month-end expenses; follows GameState.money_changed, roster_changed and views_refreshed.
#set_tint is the MoneyFly hook: the counter tints while a fly runs and clears when it ends.
#IDLE_COLOR is the BigNumber theme colour, so clearing the tint leaves the palette cream.
#A fly ticks each sprite's value as that sprite lands (leaves, for a spend); a cued fly sounds each step.

const LOSS_COLOR: Color = GuiColors.RED
const GAIN_COLOR: Color = GuiColors.GREEN
const IDLE_COLOR: Color = GuiColors.CREAM
const EXPENSES_TIP: String = "Monthly salaries due at the month end"
const GROUP: StringName = &"money_counters"
const CHANGE_STEPS: int = 16
const CHANGE_GAP: float = 0.045

var _tint: Color = IDLE_COLOR
#The amount on show, the step values still to show, the run clock, each step's time and whether steps sound.
var _shown: int = 0
var _ticks: Array[int] = []
var _tick_at: PackedFloat32Array = PackedFloat32Array()
var _tick_clock: float = 0.0
var _tick_audible: bool = false

@onready var amount_label: Label = $Amount
@onready var expenses_label: Label = $Expenses


func _ready() -> void:
	add_to_group(GROUP)
	GameState.money_changed.connect(_on_money_changed)
	GameState.roster_changed.connect(_on_roster_changed)
	GameState.views_refreshed.connect(_refresh)
	GameState.money_fly_cued.connect(_on_fly_cued)
	set_process(false)
	_refresh()


#The month-end expenses note: a minus sign only in front of an amount owed.
static func expenses_line(amount: int) -> String:
	return "- %d expenses" % amount if amount > 0 else "0 expenses"


#Steps from from_value to to_value, the last exactly to_value; no steps gives [to_value].
static func tick_values(from_value: int, to_value: int, steps: int) -> Array[int]:
	var values: Array[int] = []
	if steps <= 0:
		values.append(to_value)
		return values
	var span: int = to_value - from_value
	for i: int in range(1, steps + 1):
		values.append(from_value + span * i / steps)
	return values


func _on_fly_cued(_amount: int) -> void:
	_tick_audible = is_ticking()


#The fly carries notes the bank already moved, so the counter starts back at the old balance
#and steps by each sprite's value at that sprite's time; the last step is the bank.
func follow_fly(fly: MoneyFly) -> void:
	_tick_audible = false
	var values: PackedInt32Array = fly.note_values()
	var times: PackedFloat32Array = fly.tick_times()
	var order: Array[int] = []
	for i in values.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return times[a] < times[b] or (times[a] == times[b] and a < b))
	_shown = GameState.bank_notes - fly.amount()
	var direction: int = -1 if fly.amount() < 0 else 1
	var running: int = _shown
	_ticks.clear()
	_tick_at.clear()
	for i: int in order:
		running += direction * values[i]
		_ticks.append(running)
		_tick_at.append(times[i])
	_tick_clock = 0.0
	set_process(not _ticks.is_empty())
	_refresh()


func _start_ticks(from_value: int, first_at: float) -> void:
	_shown = from_value
	_ticks = tick_values(from_value, GameState.bank_notes, mini(CHANGE_STEPS, absi(GameState.bank_notes - from_value)))
	_tick_at.clear()
	for k in _ticks.size():
		_tick_at.append(first_at + float(k) * CHANGE_GAP)
	_tick_clock = 0.0
	set_process(_shown != GameState.bank_notes)
	if not is_ticking():
		_ticks.clear()
		_tick_at.clear()
	_refresh()


func _process(delta: float) -> void:
	_tick_clock += delta
	while not _ticks.is_empty() and _tick_clock >= _tick_at[0]:
		_step()


func _step() -> void:
	var value: int = _ticks.pop_front()
	_tick_at.remove_at(0)
	var moved: int = value - _shown
	_shown = value
	if _ticks.is_empty():
		set_process(false)
	if _tick_audible and moved != 0:
		GameSfx.play_money(moved)
	_refresh()


func is_ticking() -> bool:
	return is_processing() and not _ticks.is_empty()


func shown() -> int:
	return _shown if is_ticking() else GameState.bank_notes


#Lands every step still waiting in silence.
func finish_ticks() -> void:
	_ticks.clear()
	_tick_at.clear()
	set_process(false)
	_refresh()


#A balance change mid-run starts a new run from the amount on show, one stagger apart.
func _on_money_changed(_bank_notes: int) -> void:
	if is_ticking():
		_start_ticks(_shown, CHANGE_GAP)
		return
	_refresh()


func _on_roster_changed() -> void:
	_refresh()


func _refresh() -> void:
	amount_label.text = "%d" % shown()
	expenses_label.text = expenses_line(GameState.month_expenses())
	if _tint == IDLE_COLOR:
		_show_sign()


#A balance below zero reads red; at zero or above the label keeps the theme cream.
func _show_sign() -> void:
	if shown() < 0:
		amount_label.add_theme_color_override("font_color", LOSS_COLOR)
	else:
		amount_label.remove_theme_color_override("font_color")


func text() -> String:
	return "%s %s" % [amount_label.text, expenses_label.text]


func expenses_text() -> String:
	return expenses_label.text


func set_tint(color: Color) -> void:
	_tint = color
	if amount_label == null:
		return
	amount_label.add_theme_color_override("font_color", color)


#The fly ending lands the counter on the bank.
func clear_tint() -> void:
	_tint = IDLE_COLOR
	if amount_label == null:
		return
	if is_ticking():
		finish_ticks()
	_show_sign()


func tint() -> Color:
	return _tint


func tint_for(amount: int) -> Color:
	return LOSS_COLOR if amount < 0 else GAIN_COLOR


#The counter centre in global space; MoneyFly aims its notes here.
func counter_point() -> Vector2:
	if amount_label == null or not amount_label.is_inside_tree():
		return Vector2.ZERO
	return amount_label.global_position + amount_label.size * 0.5
