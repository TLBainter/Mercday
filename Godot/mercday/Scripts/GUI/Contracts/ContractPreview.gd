class_name ContractPreview extends PanelContainer

#The right column of the Dispatch Window: how long the journey runs, what it costs and what is
#left of the reward. preview() is static so the numbers can be read without a scene.

const ROW_FONT: String = "res://Resources/GUI/Theme/Fonts/SilkscreenBold.tres"
const CAPTION_SIZE: int = 10
const VALUE_SIZE: int = 13

@onready var travel_to_row: InfoField = $Rows/TravelTo
@onready var completion_row: InfoField = $Rows/Completion
@onready var return_row: InfoField = $Rows/Return
@onready var total_days_row: InfoField = $Rows/TotalDays
@onready var travel_costs_row: InfoField = $Rows/TravelCosts
@onready var final_reward_row: InfoField = $Rows/FinalReward
@onready var merc_bonus_row: InfoField = $Rows/MercBonus
@onready var guild_cut_row: InfoField = $Rows/GuildCut

var data: Dictionary = {}


func _ready() -> void:
	var font: Font = load(ROW_FONT) as Font
	for field: InfoField in rows():
		field.size_flags_horizontal = SIZE_EXPAND_FILL
		field.caption_label.uppercase = true
		GuiStyle.paint(field.caption_label, font, CAPTION_SIZE, GuiColors.SKY)
		field.value_label.add_theme_font_override("font", font)
		field.value_label.add_theme_font_size_override("font_size", VALUE_SIZE)
	_refresh()


func set_preview(new_data: Dictionary) -> void:
	data = new_data
	_refresh()


func values() -> Dictionary:
	return data


func row(row_name: String) -> InfoField:
	return $Rows.get_node(row_name) as InfoField


func rows() -> Array[InfoField]:
	var out: Array[InfoField] = []
	for child: Node in $Rows.get_children():
		if child is InfoField:
			out.append(child)
	return out


func row_count() -> int:
	return rows().size()


func _refresh() -> void:
	if not is_node_ready() or data.is_empty():
		return
	var travel_cost: int = int(data.get("travel_cost", 0))
	var final_reward: int = int(data.get("final_reward", 0))
	var pct: int = int(data.get("bonus_pct", bonus_pct()))
	var merc_bonus: int = int(data.get("merc_bonus", 0))
	var guild_cut: int = int(data.get("guild_cut", final_reward))
	var reward_tint: Color = GuiColors.GREEN if final_reward >= 0 else GuiColors.RED
	var cut_tint: Color = GuiColors.GREEN if guild_cut >= 0 else GuiColors.RED
	var bonus_tint: Color = GuiColors.RAMP_YELLOW if merc_bonus > 0 else GuiColors.SKY
	_fill_row(travel_to_row, "Travel To", days_text(float(data.get("travel_to_hours", 0.0))),
		GuiColors.CREAM, false)
	_fill_row(completion_row, "Completion", days_text(float(data.get("completion_hours", 0.0))),
		GuiColors.CREAM, false)
	_fill_row(return_row, "Return", days_text(float(data.get("return_hours", 0.0))),
		GuiColors.CREAM, false)
	_fill_row(total_days_row, "Total Days", "%d" % int(data.get("total_days", 0)),
		GuiColors.CREAM, false)
	_fill_row(travel_costs_row, "Travel Costs", "-%d" % travel_cost, GuiColors.RED, true)
	_fill_row(final_reward_row, "Final Reward", "%d" % final_reward, reward_tint, true)
	_fill_row(merc_bonus_row, "Mercenary Bonus (%d%%)" % pct, "%d" % merc_bonus, bonus_tint, true)
	_fill_row(guild_cut_row, "Guild Cut", "%d" % guild_cut, cut_tint, true)


func _fill_row(field: InfoField, caption: String, value: String, tint: Color, note: bool) -> void:
	field.set_field(caption, value)
	field.value_color = tint
	field.show_note = note


static func bonus_pct() -> int:
	return BenefitsManager.per_contract


#The notes one leg of the trip costs for a crew of team_size; a foot leg bills foot_minutes when 0 or more, else the
#view's foot minutes out. A side with legs (DispatchTravel.side) bills them by chain_fare. The fare is the one the mercs
#in team bill at.
static func leg_cost(contract: ContractView, mode: Dictionary, team_size: int, foot_minutes: int = -1,
		side: Dictionary = {}, team: Array = []) -> int:
	return DispatchLogic.side_fare(mode, side.get("legs", []), team_size, contract.merc_min, contract.distance_km,
		foot_minutes if foot_minutes >= 0 else contract.foot_minutes, team)


#Hours out, on the job and back; the crew size changes no leg's time. foot_out and foot_back, when 0 or more, are the
#foot minutes of the party's class, else the view's. out_side and back_side as leg_hours.
static func total_hours(contract: ContractView, venture: Dictionary, ret: Dictionary, foot_out: int = -1,
		foot_back: int = -1, out_side: Dictionary = {}, back_side: Dictionary = {}) -> float:
	var legs: PackedFloat64Array = _legs(contract, venture, ret, foot_out, foot_back, out_side, back_side)
	return legs[0] + legs[1] + legs[2]


#Hours out, on the job and back in that order. Arguments as total_hours.
static func _legs(contract: ContractView, venture: Dictionary, ret: Dictionary, foot_out: int, foot_back: int,
		out_side: Dictionary, back_side: Dictionary) -> PackedFloat64Array:
	return PackedFloat64Array([leg_hours(contract, venture, _pick(foot_out, contract.foot_minutes), out_side),
		float(contract.completion_hours),
		leg_hours(contract, ret, _pick(foot_back, contract.foot_back_minutes), back_side)])


static func _pick(minutes: int, fallback: int) -> int:
	return minutes if minutes >= 0 else fallback


#One leg in hours: a side with legs reads its chain minutes, a foot leg the view's foot route minutes when it holds
#them, every leg else the km table.
static func leg_hours(contract: ContractView, mode: Dictionary, foot_minutes: int, side: Dictionary = {}) -> float:
	if not (side.get("legs", []) as Array).is_empty():
		return float(int(side.get("minutes", 0))) / 60.0
	if foot_minutes >= 0 and str(mode.get("key", "")) == Reachability.FOOT:
		return float(foot_minutes) / 60.0
	return DispatchLogic.travel_hours(mode, contract.distance_km)


#foot_out, foot_back, out_side and back_side as total_hours; the return leg bills foot_back when 0 or more, as the
#venture bills foot_out. The cost is the fare the mercs in team bill at.
static func preview(contract: ContractView, venture: Dictionary, ret: Dictionary,
		team_size: int, foot_out: int = -1, foot_back: int = -1, out_side: Dictionary = {},
		back_side: Dictionary = {}, team: Array = []) -> Dictionary:
	if contract == null:
		return {}
	var legs: PackedFloat64Array = _legs(contract, venture, ret, foot_out, foot_back, out_side, back_side)
	var cost: int = leg_cost(contract, venture, team_size, foot_out, out_side, team) \
		+ leg_cost(contract, ret, team_size, foot_back, back_side, team)
	var final_reward: int = contract.reward - cost
	var pct: int = bonus_pct()
	var merc_bonus: int = ContractResultData.bonus_of(contract.reward, pct)
	var guild_cut: int = final_reward - merc_bonus
	return {
		"travel_to_hours": legs[0],
		"completion_hours": legs[1],
		"return_hours": legs[2],
		"total_hours": legs[0] + legs[1] + legs[2],
		"total_days": ceili(_shown(legs) / 24.0),
		"travel_cost": cost,
		"final_reward": final_reward,
		"bonus_pct": pct,
		"merc_bonus": merc_bonus,
		"guild_cut": guild_cut,
	}


#The hours a span shows: a part hour counts as a whole one, so shown legs add up to the shown total.
static func whole_hours(hours: float) -> int:
	return maxi(0, ceili(snappedf(hours, 0.001)))


#The total a dispatch shows: the sum of its legs as days_text shows them. Arguments as total_hours.
static func shown_hours(contract: ContractView, venture: Dictionary, ret: Dictionary, foot_out: int = -1,
		foot_back: int = -1, out_side: Dictionary = {}, back_side: Dictionary = {}) -> int:
	return _shown(_legs(contract, venture, ret, foot_out, foot_back, out_side, back_side))


#The sum of the legs of _legs, each as days_text shows it.
static func _shown(legs: PackedFloat64Array) -> int:
	return whole_hours(legs[0]) + whole_hours(legs[1]) + whole_hours(legs[2])


#"2 Days, 1 Hour" of whole_hours; a span with no time in it arrives at once.
static func days_text(hours: float) -> String:
	if hours <= 0.0:
		return "Instant"
	return GuiDates.duration_text(whole_hours(hours))
