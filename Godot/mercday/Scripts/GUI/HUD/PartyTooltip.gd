class_name PartyTooltip extends TooltipPanel

#The tip over a party on the map: what it is doing, where, and when it arrives or leaves. The caller supplies the screen
#anchor and the map area the tip stays inside; a click on the party opens the contract elsewhere.

const ANCHOR_DX: float = -26.0
const ANCHOR_DY: float = -60.0
const ANCHOR_W: float = 48.0
const HINT: String = "Click to open contract"
const MOVING: Array[int] = [ContractScheduler.Phase.TRAVEL_OUT, ContractScheduler.Phase.TRAVEL_BACK]

#The map area in global px; an empty rect keeps the visible viewport.
var map_area: Rect2 = Rect2()

var _verb: Label = null
var _eta: Label = null


func _ready() -> void:
	super()
	side = &"right"
	var rows: Control = title_label.get_parent()
	rows.add_theme_constant_override("separation", 8)
	_verb = _row(rows, GuiColors.SKY, 10, 0)
	_eta = _row(rows, GuiColors.AMBER, 11, 2)
	title_label.add_theme_color_override("font_color", GuiColors.CREAM)
	title_label.add_theme_font_size_override("font_size", 12)
	body_label.add_theme_color_override("font_color", GuiColors.SKY)
	body_label.add_theme_font_size_override("font_size", 9)


#The anchor rect for a party drawn at screen point p.
static func anchor_for(p: Vector2) -> Rect2:
	return Rect2(p.x + ANCHOR_DX, p.y + ANCHOR_DY, ANCHOR_W, 0.0)


#The verb, the place and the arrival or departure line of a run; an empty eta means nothing is due.
static func describe(run: ActiveRun) -> Dictionary:
	var entry: BoardEntry = GameState.board.entry(run.entry_id) if GameState.board != null else null
	var view: ContractView = GameState.contract_view(run.entry_id)
	var place_name: String = view.location if view != null and view.location != "" else GuildHallState.place_name()
	var out: Dictionary = {"verb": "Stopped at", "place": place_name, "eta": ""}
	var left: int = -1
	if entry == null or entry.scheduler == null:
		out["place"] = GuildHallState.place_name()
		left = run.depart_minute - CampaignClock.now() if run.depart_minute >= 0 else -1
		out["eta"] = eta_text(left, false)
		return out
	var phase: int = entry.scheduler.phase
	left = entry.scheduler.next_minute - CampaignClock.now()
	#A camp keeps the leg it broke off: on the road the tip names that leg's end and counts to arrival.
	var leg: int = entry.scheduler.resume_phase if phase == ContractScheduler.Phase.NIGHT else phase
	if phase == ContractScheduler.Phase.NIGHT and MOVING.has(leg):
		left += entry.scheduler.resume_minutes
	if leg == ContractScheduler.Phase.TRAVEL_BACK:
		out["place"] = GuildHallState.place_name()
	if MOVING.has(leg):
		out["verb"] = "En route to"
	elif phase == ContractScheduler.Phase.NIGHT:
		out["verb"] = "Resting in"
	out["eta"] = eta_text(left, MOVING.has(leg))
	return out


#"ETA 2h 15m" while moving, "leaves 12m" while stopped; empty when no minutes are left to count.
static func eta_text(minutes: int, moving: bool) -> String:
	if minutes <= 0:
		return ""
	var hours: int = floori(float(minutes) / 60.0)
	var span: String = "%dh %dm" % [hours, minutes % 60] if hours > 0 else "%dm" % minutes
	return ("ETA " if moving else "leaves ") + span


func show_for(run: ActiveRun, anchor: Rect2, shared: int = 0) -> void:
	var info: Dictionary = describe(run)
	set_text(String(info["place"]) + (" +%d" % shared if shared > 0 else ""), HINT)
	_verb.text = String(info["verb"])
	_eta.text = String(info["eta"])
	_eta.visible = _eta.text != ""
	reset_size()
	place(anchor, map_area)
	show()


func _row(rows: Control, color: Color, font_px: int, index: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_px)
	rows.add_child(label)
	rows.move_child(label, index)
	return label
