class_name DispatchRosterItem extends BevelButton

#One hireable merc in the Dispatch Window left column. A click fills the next open slot; a drag
#carries the uid to whichever slot it is dropped on. A merc already on the team stays listed,
#dimmed and ringed, and a click on that row takes them back off the team. A band across the top
#of the portrait says whether the merc is AVAILABLE or ASSIGNED. A merc still resting after a
#contract reads RESTING on that band, shows no stars and ignores clicks and drags. The time left
#sits on a second band under it that keeps full brightness and is colored by how much of the
#rest is done.

signal picked(uid: int)
signal remove_requested(uid: int)

#How far a row already on the team fades.
const ASSIGNED_ALPHA: float = 0.6
#How far the source row fades while its ghost rides the cursor.
const HELD_ALPHA: float = 0.45
#The ring an assigned row wears.
const RING_COLOR: Color = GuiColors.GREEN
const RING_WIDTH: float = 3.0
const PORTRAIT_SIZE: int = 48
const AVAILABLE_TEXT: String = "AVAILABLE"
const ASSIGNED_TEXT: String = "ASSIGNED"
const RESTING_TEXT: String = "RESTING"
const AVAILABLE_COLOR: Color = GuiColors.SKY
const ASSIGNED_COLOR: Color = GuiColors.GREEN
#Ink at 75 percent, so the portrait still reads under the band.
const STATUS_BAND: Color = Color(0.039216, 0.058824, 0.109804, 0.75)
const STATUS_FONT_PX: int = 7
const STATUS_HEIGHT: int = 10
#The fraction of the rest done at which the time left reads full green.
const REST_GREEN_AT: float = 0.9

@onready var portrait: MercPortrait = $Row/PortraitBox/Portrait
@onready var name_label: Label = $Row/Text/Name
@onready var tradition_label: Label = $Row/Text/Tradition
@onready var stars: Stars = $Row/Text/Stars
@onready var level_badge: LevelBadge = $Row/Level
@onready var status_panel: PanelContainer = $Row/PortraitBox/Status
@onready var status_label: Label = $Row/PortraitBox/Status/Text
@onready var rest_panel: PanelContainer = $Row/PortraitBox/Rest
@onready var rest_label: Label = $Row/PortraitBox/Rest/Text
@onready var text_column: VBoxContainer = $Row/Text

var view: MercView = null
var match_stars: float = 0.0
var assigned: bool = false
var resting: bool = false
var rest_hours: float = 0.0
#Same meaning as MercView.status_fraction_left; -1 is unknown.
var rest_fraction_left: float = -1.0
var odds_note: String = ""
#True from the moment this row hands out a drag payload until the drag ends.
var _held: bool = false
#The drag ghost hides the band; the flag outlives the row reaching the tree.
var _status_shown: bool = true


#The row stays see-through over the inset panel; its bevel is shaded from that panel colour.
func _init() -> void:
	fill = GuiColors.CLEAR
	hi = GuiColors.ROW_FILL.lightened(0.18)
	lo = GuiColors.ROW_FILL.darkened(0.25)
	hover_fill = GuiColors.BLUE_HI
	pressed_fill = GuiColors.BLUE_LO
	click_move = ButtonFx.ClickMove.NONE
	click_shade = ButtonFx.ClickShade.FLASH
	hover_move = ButtonFx.HoverMove.NONE
	hover_shade = ButtonFx.HoverShade.NONE
	stay_move = ButtonFx.StayMove.NONE
	stay_shade = ButtonFx.StayShade.NONE
	active_move = ButtonFx.HoverMove.NONE
	active_shade = ButtonFx.HoverShade.RING


func _ready() -> void:
	super()
	pressed.connect(_on_pressed)
	level_badge.mouse_filter = MOUSE_FILTER_IGNORE
	_refresh()


func set_merc(new_view: MercView, new_stars: float, new_assigned: bool = false, new_note: String = "") -> void:
	view = new_view
	match_stars = new_stars
	assigned = new_assigned
	odds_note = new_note
	_refresh()


func set_resting(hours: float, fraction_left: float = -1.0) -> void:
	resting = true
	rest_hours = hours
	rest_fraction_left = fraction_left
	_refresh()


func is_resting() -> bool:
	return resting


func set_assigned(on: bool) -> void:
	assigned = on
	_refresh()


func set_status_visible(on: bool) -> void:
	_status_shown = on
	if is_node_ready():
		status_panel.visible = on
		rest_panel.visible = on and rest_text() != ""


func status_text() -> String:
	if not is_node_ready():
		return ""
	return status_label.text


func rest_text() -> String:
	if not resting:
		return ""
	var minutes: int = int(round(rest_hours * 60.0))
	return "" if minutes <= 0 else MercStatusStrip.time_text(minutes)


static func rest_color(fraction_left: float) -> Color:
	if fraction_left < 0.0:
		return GuiColors.ramp_color(GuiTypes.BADGE_UNKNOWN_FRACTION)
	return GuiColors.ramp_color(clampf((1.0 - fraction_left) / REST_GREEN_AT, 0.0, 1.0))


func is_assigned() -> bool:
	return assigned


func is_held() -> bool:
	return _held


func merc_uid() -> int:
	return view.uid if view != null else 0


func badge() -> LevelBadge:
	return level_badge


func stars_value() -> float:
	return match_stars


func _refresh() -> void:
	if not is_node_ready() or view == null:
		return
	portrait.pixel_size = PORTRAIT_SIZE
	portrait.set_merc(view)
	name_label.text = view.name
	level_badge.level = view.level
	level_badge.current_xp = 0
	level_badge.next_level_xp = 1
	tradition_label.text = view.tradition
	tradition_label.add_theme_color_override("font_color", view.tradition_color())
	stars.value = match_stars
	stars.visible = not resting
	status_label.text = _status_text()
	status_label.add_theme_color_override("font_color",
		ASSIGNED_COLOR if assigned else (MercStatusStrip.OTHER_COLOR if resting else AVAILABLE_COLOR))
	status_panel.visible = _status_shown
	rest_label.text = rest_text()
	rest_label.add_theme_color_override("font_color", rest_color(rest_fraction_left))
	rest_panel.visible = _status_shown and rest_text() != ""
	_apply_dim()
	tooltip_text = "%s\nLevel %d\n%s" % [view.name, view.level, view.tradition]
	if odds_note != "":
		tooltip_text += "\n" + odds_note
	queue_redraw()


func _status_text() -> String:
	if resting:
		return RESTING_TEXT
	return ASSIGNED_TEXT if assigned else AVAILABLE_TEXT


#A resting row dims through its children so the time band can stay at full brightness.
func _apply_dim() -> void:
	var dimmed: float = 1.0
	if resting:
		modulate.a = 1.0
		self_modulate.a = ASSIGNED_ALPHA
		dimmed = ASSIGNED_ALPHA
	else:
		modulate.a = _alpha()
		self_modulate.a = 1.0
	portrait.modulate.a = dimmed
	status_panel.modulate.a = dimmed
	text_column.modulate.a = dimmed
	level_badge.modulate.a = dimmed
	rest_panel.modulate.a = 1.0


#An assigned row wears a green ring over its bevel.
func _draw_face(rect: Rect2) -> void:
	if not assigned:
		return
	var ring: Rect2 = rect.grow(-RING_WIDTH * 0.5)
	if ring.size.x <= 0.0 or ring.size.y <= 0.0:
		return
	draw_rect(ring, RING_COLOR, false, RING_WIDTH)


#Held beats assigned: a dragged row reads as lifted even when it is already on the team.
func _alpha() -> float:
	if _held:
		return HELD_ALPHA
	return ASSIGNED_ALPHA if assigned or resting else 1.0


func _notification(what: int) -> void:
	if what != NOTIFICATION_DRAG_END or not _held:
		return
	_held = false
	_refresh()


func _on_pressed() -> void:
	if resting:
		return
	if assigned:
		remove_requested.emit(merc_uid())
		return
	picked.emit(merc_uid())


func _get_drag_data(at_position: Vector2) -> Variant:
	if view == null or resting:
		return null
	MercDragGhost.attach(self, view)
	_held = true
	_refresh()
	return {"uid": view.uid}
