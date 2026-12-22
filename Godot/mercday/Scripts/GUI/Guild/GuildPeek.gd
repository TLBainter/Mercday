class_name GuildPeek extends PanelContainer

#The hover card of one hall piece in the close zoom: icon, name and level pips, the construction line while a job runs,
#and one row per merc inside with their status and the minutes it has left. It ignores the mouse and refreshes once a
#second while shown.

const WIDTH: float = 300.0
const PEEK_Z: int = 49
const PAD: int = 10
const GAP: int = 6
const ICON_SCALE: int = 2
const FACE: float = 28.0
const RING_PX: int = 2
const TOP_MIN: float = 4.0
const POINTER_GAP: float = 12.0
const REFRESH_S: float = 1.0
const PIPS_SIZE: Vector2 = Vector2(64.0, 8.0)
const STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_tooltip.tres")
const PORTRAIT_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/MercPortrait.tscn")
const EMPTY_TEXT: String = "Nobody inside"
const REMAIN_TEXT: String = "%s - %s remaining"

#Returns the resident rows of the roster; GuildResidents.gather when not set.
var source: Callable = Callable()

var _key: String = ""
var _pointer: Vector2 = Vector2.ZERO
var _wait: float = 0.0
var _icon: IconRect = null
var _name: Label = null
var _pips: Control = null
var _job: Label = null
var _empty: Label = null
var _rows: VBoxContainer = null


func _ready() -> void:
	z_index = PEEK_Z
	z_as_relative = false
	custom_minimum_size = Vector2(WIDTH, 0.0)
	add_theme_stylebox_override("panel", STYLE)
	_build()
	GuiNodes.ignore_mouse(self)
	minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	set_process(false)
	hide()


#Shows the card of piece key at the pointer; an empty key hides it.
func show_for(key: String, pointer: Vector2) -> void:
	if key == "":
		hide_peek()
		return
	_key = key
	_pointer = pointer
	refresh()
	show()
	_wait = REFRESH_S
	set_process(true)
	follow(pointer)


func hide_peek() -> void:
	_key = ""
	set_process(false)
	hide()


func key() -> String:
	return _key


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_S
	refresh()
	follow(_pointer)


#Below and right of the pointer; the card flips above or to the left where it would leave the view.
func follow(pointer: Vector2) -> void:
	_pointer = pointer
	if not visible:
		return
	var view: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size).grow(-TOP_MIN)
	var wanted: Vector2 = Vector2(WIDTH, get_combined_minimum_size().y)
	var cursor: Rect2 = Rect2(pointer, Vector2(POINTER_GAP, POINTER_GAP))
	var beside: Vector2 = TooltipPanel.tip_position(cursor, wanted, view, &"right")
	var under: Vector2 = TooltipPanel.tip_position(cursor, wanted, view, &"below")
	size = wanted
	global_position = Vector2(beside.x, under.y)


func refresh() -> void:
	if _key == "":
		return
	var part: StringName = GuildHallPopup.part_of(_key)
	_icon.set_id(GuildBuildText.icon_id(part), ICON_SCALE)
	_name.text = GuildHallPopup.title_of(_key)
	_pips.queue_redraw()
	_job.text = GuildHallPopup.job_text(part)
	_job.visible = _job.text != ""
	var occ: Array[Dictionary] = GuildHallPopup.occupants_of(_key, source)
	_empty.visible = occ.is_empty()
	while _rows.get_child_count() > occ.size():
		var extra: Node = _rows.get_child(_rows.get_child_count() - 1)
		_rows.remove_child(extra)
		extra.queue_free()
	while _rows.get_child_count() < occ.size():
		var row: HBoxContainer = _new_row()
		if row == null:
			break
		_rows.add_child(row)
	for i: int in _rows.get_child_count():
		_fill_row(_rows.get_child(i) as HBoxContainer, occ[i])
	_fit.call_deferred()


#The card shrinks back to its content once the rows and wrapped lines settle.
func _fit() -> void:
	if not visible or not is_inside_tree():
		return
	size = Vector2(WIDTH, 0.0)
	follow(_pointer)


func name_text() -> String:
	return _name.text


func job_text() -> String:
	return _job.text if _job.visible else ""


func empty_shown() -> bool:
	return _empty.visible


func row_count() -> int:
	return _rows.get_child_count()


#"Name|Status - N Minutes remaining" of row i.
func row_text(i: int) -> String:
	var row: Node = _rows.get_child(i)
	return "%s|%s" % [(row.get_node("Text/Name") as Label).text, (row.get_node("Text/Status") as Label).text]


func row_status_color(i: int) -> Color:
	return (_rows.get_child(i).get_node("Text/Status") as Label).get_theme_color("font_color")


func _fill_row(row: HBoxContainer, occ: Dictionary) -> void:
	var ring: PanelContainer = row.get_node("Ring") as PanelContainer
	ring.add_theme_stylebox_override("panel", GuiStyle.flat(GuiColors.CLEAR, RING_PX, occ.get("color", GuiColors.SKY)))
	var face: MercPortrait = ring.get_node("Face") as MercPortrait
	if face.merc_uid != int(occ["id"]):
		face.show_uid(int(occ["id"]), str(occ["name"]))
	(row.get_node("Text/Name") as Label).text = str(occ["name"])
	var status: Label = row.get_node("Text/Status") as Label
	status.text = REMAIN_TEXT % [str(occ["status"]), GuildBuildText.duration(int(occ["remain_min"]))]
	status.add_theme_color_override("font_color", occ.get("status_color", GuiColors.SKY))


func _new_row() -> HBoxContainer:
	var row: HBoxContainer = GuiStyle.hbox(8)
	var ring: PanelContainer = PanelContainer.new()
	ring.name = "Ring"
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ring)
	var face: MercPortrait = PORTRAIT_SCENE.instantiate() as MercPortrait
	if face == null:
		row.free()
		return null
	face.name = "Face"
	face.show_badge = false
	face.pixel_size = int(FACE)
	face.custom_minimum_size = Vector2(FACE, FACE)
	ring.add_child(face)
	var text: VBoxContainer = GuiStyle.vbox(2)
	text.name = "Text"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	text.add_child(GuiStyle.label("", GuiStyle.SILK_BOLD, 10, GuiColors.CREAM, "Name"))
	text.add_child(GuiStyle.label("", GuiStyle.BODY, 12, GuiColors.SKY, "Status"))
	GuiNodes.ignore_mouse(row)
	return row


func _build() -> void:
	var pad: MarginContainer = MarginContainer.new()
	pad.name = "Pad"
	GuiStyle.margins(pad, PAD)
	add_child(pad)
	var col: VBoxContainer = GuiStyle.vbox(GAP)
	col.name = "Col"
	pad.add_child(col)
	var head: HBoxContainer = GuiStyle.hbox(8)
	head.name = "Head"
	col.add_child(head)
	_icon = IconRect.new()
	_icon.name = "Icon"
	_icon.pixel_scale = ICON_SCALE
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_icon)
	var title: VBoxContainer = GuiStyle.vbox(4)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(title)
	_name = GuiStyle.label("", GuiStyle.SILK_BOLD, 12, GuiColors.CREAM, "Name")
	title.add_child(_name)
	_pips = Control.new()
	_pips.name = "Pips"
	_pips.custom_minimum_size = PIPS_SIZE
	_pips.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_pips.draw.connect(_draw_pips)
	title.add_child(_pips)
	_job = GuiStyle.label("", GuiStyle.BODY, 12, GuiColors.AMBER, "Job")
	_job.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_job)
	_empty = GuiStyle.label(EMPTY_TEXT, GuiStyle.BODY, 12, GuiColors.MUTED, "Empty")
	col.add_child(_empty)
	_rows = GuiStyle.vbox(6)
	_rows.name = "Rows"
	col.add_child(_rows)


func _draw_pips() -> void:
	if _key == "":
		return
	var part: StringName = GuildHallPopup.part_of(_key)
	GuildHallPopup.draw_pips(_pips, GuildBuild.level(part), GuildBuild.max_level(part))
