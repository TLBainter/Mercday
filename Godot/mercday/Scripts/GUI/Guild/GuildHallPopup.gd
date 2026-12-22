class_name GuildHallPopup extends PanelContainer

#The popup of one clicked hall piece: icon, category, name, level and pips, the construction strip while a job runs, the
#part description and one row per merc inside, over a footer that names the next level with More Upgrades and Upgrade.
#Upgrade asks the shared confirm before the job starts. A click outside or Esc closes it. Rows are built in code, so the
#scene file holds nothing but the root.

signal manage_requested(id: StringName)
signal upgraded(id: StringName)

const WIDTH: float = 400.0
const TOP_MIN: float = 88.0
const MARGIN: float = 8.0
const POINTER_GAP: float = 16.0
const PAD_SIDE: int = 16
const PAD_TOP: int = 14
const PAD_BOTTOM: int = 12
const GAP: int = 10
const CLOSE_INSET: float = 6.0
const ICON_SCALE: int = 3
const LIST_MAX_H: float = 260.0
const PIPS_SIZE: Vector2 = Vector2(120.0, 12.0)
const PIP_GAP: float = 3.0
const ENERGY_CELLS: int = 10
const ENERGY_HIGH: int = 60
const ENERGY_MID: int = 30
const ENERGY_GOOD: Color = GuiColors.GREEN
const ENERGY_LOW: Color = GuiColors.AMBER
const ENERGY_BAD: Color = GuiColors.RED
const STAT_COLOR: Color = GuiColors.SKY
const REFRESH_S: float = 1.0
const STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_dialog.tres")
const STRIP_STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_row_next.tres")
const BADGE_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/LevelBadge.tscn")
const BAR_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/CellBar.tscn")
const HEAD_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/SectionHead.tscn")
const CONFIRM_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/ConfirmDialog.tscn")
const DESC_CAPTION: String = "Description"
const MERCS_CAPTION: String = "Mercs here"
const EMPTY_TEXT: String = "Nobody is in here right now."
const NEXT_TEXT: String = "Next: Level %d"
const MORE_TEXT: String = "More Upgrades"
const UPGRADE_TEXT: String = "Upgrade"
const BUILD_TEXT: String = "Build"
const ENERGY_TEXT: String = "Energy"
const BEDROOM_NAME: String = "Bedroom %s"

#Returns the resident rows of the roster; GuildResidents.gather when not set.
var source: Callable = Callable()

var _key: String = ""
var _part: StringName = &""
var _wait: float = 0.0
var _icon: IconRect = null
var _kicker: Label = null
var _name: Label = null
var _level: Label = null
var _pips: Control = null
var _strip: PanelContainer = null
var _job: Label = null
var _desc: Label = null
var _count: SectionHead = null
var _empty: Label = null
var _rows: VBoxContainer = null
var _next: Label = null
var _more: BevelButton = null
var _upgrade: BevelButton = null
var _why: Label = null
var _close: Button = null
var _confirm: ConfirmDialog = null


#Part id behind piece key: the bedroom quality for a bedroom, else the key itself.
static func part_of(key: String) -> StringName:
	if key.begins_with(GuildHall.BED_PREFIX):
		return GuildBuild.KEY_BED_QUALITY
	return StringName(key)


static func title_of(key: String) -> String:
	if key.begins_with(GuildHall.BED_PREFIX):
		return BEDROOM_NAME % key.substr(GuildHall.BED_PREFIX.length())
	return GuildBuildText.part_label(part_of(key))


#The running job of part, or the renovation that holds every part; "" while neither runs.
static func job_text(part: StringName) -> String:
	if GuildBuild.is_busy(part):
		return GuildBuildText.job_line(part)
	if GuildBuild.is_busy(GuildBuild.KEY_RENOVATE):
		return GuildBuildText.job_line(GuildBuild.KEY_RENOVATE)
	return ""


#Occupant rows of piece key for the residents source gives, at the current time bucket.
static func occupants_of(key: String, source: Callable) -> Array[Dictionary]:
	var residents: Array[Dictionary] = []
	residents.assign(source.call() if source.is_valid() else GuildResidents.gather())
	var now: int = GuildResidents.now_sec()
	var assignment: Dictionary = GuildResidents.assign(residents, now)
	return GuildResidents.occupants(key, residents, assignment, now)


static func energy_color(energy: int) -> Color:
	if energy > ENERGY_HIGH:
		return ENERGY_GOOD
	if energy > ENERGY_MID:
		return ENERGY_LOW
	return ENERGY_BAD


#Level chunks across the canvas, lit up to level, in the tree's chunk colours.
static func draw_pips(canvas: Control, level: int, top: int) -> void:
	if top <= 0:
		return
	var w: float = maxf(2.0, (canvas.size.x - PIP_GAP * float(top - 1)) / float(top))
	for i: int in top:
		var cell: Rect2 = Rect2(Vector2((w + PIP_GAP) * float(i), 0.0), Vector2(w, canvas.size.y))
		canvas.draw_rect(cell, GuiColors.INK)
		canvas.draw_rect(cell.grow(-1.0), TreeNodeTile.chunk_color(i, level, top))


func _ready() -> void:
	custom_minimum_size = Vector2(WIDTH, 0.0)
	add_theme_stylebox_override("panel", STYLE)
	_build()
	resized.connect(_keep_in_band)
	minimum_size_changed.connect(_fit, CONNECT_DEFERRED)
	GuildBuild.changed_hooks.append(_on_build_changed)
	set_process(false)
	hide()


func _exit_tree() -> void:
	GuildBuild.changed_hooks.erase(_on_build_changed)
	GuiFrameStack.remove(self)


#Opens the popup on piece key beside the pointer at; the box stays inside the band below TOP_MIN.
func open_for(key: String, at: Vector2) -> void:
	if key == "":
		return
	var was_open: bool = visible
	_key = key
	_part = part_of(key)
	refresh()
	show()
	reset_size()
	global_position = at + Vector2(POINTER_GAP, -POINTER_GAP)
	_keep_in_band()
	_fit.call_deferred()
	_wait = REFRESH_S
	set_process(true)
	GuiFrameStack.push(self)
	if not was_open:
		UiSfx.play_summon()


func close() -> void:
	if _confirm != null and _confirm.is_open():
		_confirm.close()
	if visible:
		UiSfx.play_dismiss()
	_key = ""
	set_process(false)
	hide()
	GuiFrameStack.remove(self)


func is_open() -> bool:
	return visible


func is_confirming() -> bool:
	return _confirm != null and _confirm.is_open()


func key() -> String:
	return _key


func part() -> StringName:
	return _part


func _unhandled_input(event: InputEvent) -> void:
	if GuiFrameStack.consume_escape(self, event):
		close()


#A left press outside the box closes it and is not accepted, so the click still reaches the map.
func _input(event: InputEvent) -> void:
	if not is_open() or is_confirming():
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not get_global_rect().has_point(click.position):
		close()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = REFRESH_S
	refresh()


func _on_build_changed() -> void:
	if visible:
		refresh()


func band_rect() -> Rect2:
	return band_of(self)


#The band a popup box stays in: below TOP_MIN and above the bottom frame band, MARGIN px inside the viewport.
static func band_of(box: Control) -> Rect2:
	var view: Vector2 = box.get_viewport_rect().size
	var top: float = TOP_MIN
	return Rect2(Vector2(MARGIN, top), Vector2(view.x - MARGIN * 2.0, GuiFrameStack.band_height(view.y) - top - MARGIN))


#Moves a shown box inside band_of; a box larger than the band keeps its top left corner on the band.
static func keep_in_band(box: Control) -> void:
	if not box.visible or not box.is_inside_tree():
		return
	var band: Rect2 = band_of(box)
	var rect: Rect2 = box.get_global_rect()
	var x: float = clampf(rect.position.x, band.position.x, maxf(band.position.x, band.end.x - rect.size.x))
	var y: float = clampf(rect.position.y, band.position.y, maxf(band.position.y, band.end.y - rect.size.y))
	if not is_equal_approx(x, rect.position.x) or not is_equal_approx(y, rect.position.y):
		box.global_position = Vector2(x, y)


#A wrapped label measured before its width settles grows the box; the box shrinks back to its content after.
func _fit() -> void:
	if not visible or not is_inside_tree():
		return
	reset_size()
	_keep_in_band()


func _keep_in_band() -> void:
	keep_in_band(self)


func refresh() -> void:
	if _key == "":
		return
	var p: GuildPartData = GuildBuild.part(_part)
	_icon.set_id(GuildBuildText.icon_id(_part), ICON_SCALE)
	_kicker.text = GuildBuildText.category_name(_part)
	_name.text = title_of(_key)
	_level.text = GuildBuildText.level_line(_part)
	_pips.queue_redraw()
	_job.text = job_text(_part)
	_strip.visible = _job.text != ""
	_desc.text = p.description if p != null else ""
	_fill_rows(occupants_of(_key, source))
	var check: Dictionary = GuildBuild.can_upgrade(_part)
	var maxed: bool = bool(check["max"])
	_next.text = GuildBuildText.FULLY_UPGRADED if maxed else NEXT_TEXT % int(check["to"])
	_upgrade.visible = not maxed
	_upgrade.text = BUILD_TEXT if GuildBuild.level(_part) == 0 else UPGRADE_TEXT
	_upgrade.disabled = not bool(check["ok"])
	_upgrade.modulate = Color(1.0, 1.0, 1.0, 1.0 if bool(check["ok"]) else 0.5)
	_why.text = "" if maxed or bool(check["ok"]) else str(check["why"])
	_why.visible = _why.text != ""


func _fill_rows(occ: Array[Dictionary]) -> void:
	_count.count_text = str(occ.size())
	_empty.visible = occ.is_empty()
	while _rows.get_child_count() > occ.size():
		var extra: Node = _rows.get_child(_rows.get_child_count() - 1)
		_rows.remove_child(extra)
		extra.queue_free()
	while _rows.get_child_count() < occ.size():
		_rows.add_child(_new_row())
	for i: int in occ.size():
		_fill_row(_rows.get_child(i) as PanelContainer, occ[i])


func _fill_row(row: PanelContainer, occ: Dictionary) -> void:
	var merc: MercenaryData = GameState.merc_by_uid(int(occ["id"]))
	(row.get_node("Line/Badge") as LevelBadge).level = ExperienceSystem.level_for(merc.xp) if merc != null else 1
	(row.get_node("Line/Text/Top/Name") as Label).text = str(occ["name"])
	var mood: Label = row.get_node("Line/Text/Top/Mood") as Label
	mood.text = str(occ["mood"])
	mood.add_theme_color_override("font_color", occ.get("mood_color", GuiColors.CREAM))
	(row.get_node("Line/Text/Activity") as Label).text = str(occ["activity"])
	var energy: int = clampi(int(occ["energy"]), 0, 100)
	var bar: CellBar = row.get_node("Line/Text/Energy/Bar") as CellBar
	bar.fill_color = energy_color(energy)
	bar.set_ratio(energy / 100.0)
	(row.get_node("Line/Text/Energy/Value") as Label).text = "%d%%" % energy
	var stat_line: HBoxContainer = row.get_node("Line/Text/Stat") as HBoxContainer
	var progress: float = float(occ.get("progress", -1.0))
	stat_line.visible = str(occ.get("stat", "")) != "" and progress >= 0.0
	if stat_line.visible:
		(stat_line.get_node("Caption") as Label).text = str(occ["stat"])
		(stat_line.get_node("Bar") as CellBar).set_ratio(progress)
		(stat_line.get_node("Value") as Label).text = "%d%%" % roundi(progress * 100.0)


func press_more() -> void:
	var id: StringName = _part
	close()
	manage_requested.emit(id)


#Asks the shared confirm for the next level; the right button starts the job.
func press_upgrade() -> void:
	if _key == "" or not bool(GuildBuild.can_upgrade(_part)["ok"]):
		UiSfx.reject_press()
		return
	if _confirm == null:
		_confirm = CONFIRM_SCENE.instantiate() as ConfirmDialog
		_confirm.name = "Confirm"
		add_child(_confirm)
		_confirm.chosen.connect(_on_confirm_chosen)
	var ask: Dictionary = GuildTreeConfig.confirm_for(String(_part))
	var rows: Array[Dictionary] = []
	rows.assign(ask.get("rows", []))
	var labels: Array[String] = []
	labels.assign(ask.get("labels", []))
	var kinds: Array[int] = [ConfirmDialog.Kind.NEUTRAL, ConfirmDialog.Kind.GO]
	_confirm.ask_recap(String(ask.get("title", "")), String(ask.get("body", "")), [], rows, labels,
		ConfirmDialog.Severity.ORANGE, kinds)


func _on_confirm_chosen(index: int) -> void:
	if index != 1 or _key == "":
		return
	if GuildBuild.start_upgrade(_part):
		upgraded.emit(_part)
		refresh()


func confirm_dialog() -> ConfirmDialog:
	return _confirm


func close_button() -> Button:
	return _close


func more_button() -> BevelButton:
	return _more


func upgrade_button() -> BevelButton:
	return _upgrade


func kicker_text() -> String:
	return _kicker.text


func name_text() -> String:
	return _name.text


func level_text() -> String:
	return _level.text


func job_line() -> String:
	return _job.text if _strip.visible else ""


func desc_text() -> String:
	return _desc.text


func next_text() -> String:
	return _next.text


func why_text() -> String:
	return _why.text if _why.visible else ""


func empty_shown() -> bool:
	return _empty.visible


func row_count() -> int:
	return _rows.get_child_count()


func row_node(i: int) -> PanelContainer:
	return _rows.get_child(i) as PanelContainer


func _new_row() -> PanelContainer:
	var row: PanelContainer = PanelContainer.new()
	row.add_theme_stylebox_override("panel", GuiStyle.pad(GuiStyle.flat(GuiColors.ROW_HOVER), 8.0, 6.0))
	var line: HBoxContainer = GuiStyle.hbox(10)
	line.name = "Line"
	row.add_child(line)
	var badge: LevelBadge = BADGE_SCENE.instantiate() as LevelBadge
	badge.name = "Badge"
	badge.size_mode = LevelBadge.SizeMode.PAYROLL
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(badge)
	var text: VBoxContainer = GuiStyle.vbox(3)
	text.name = "Text"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var top: HBoxContainer = GuiStyle.hbox(8)
	top.name = "Top"
	text.add_child(top)
	var name_label: Label = GuiStyle.label("", GuiStyle.SILK_BOLD, 11, GuiColors.CREAM, "Name")
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	top.add_child(name_label)
	top.add_child(GuiStyle.label("", GuiStyle.SILK, 9, GuiColors.CREAM, "Mood"))
	text.add_child(GuiStyle.label("", GuiStyle.BODY, 12, GuiColors.SKY, "Activity"))
	text.add_child(_bar_line("Energy", ENERGY_TEXT, ENERGY_GOOD))
	text.add_child(_bar_line("Stat", "", STAT_COLOR))
	return row


func _bar_line(node_name: String, caption: String, tint: Color) -> HBoxContainer:
	var line: HBoxContainer = GuiStyle.hbox(6)
	line.name = node_name
	var cap: Label = GuiStyle.label(caption, GuiStyle.SILK, 8, GuiColors.SKY, "Caption")
	cap.custom_minimum_size = Vector2(56.0, 0.0)
	line.add_child(cap)
	var bar: CellBar = BAR_SCENE.instantiate() as CellBar
	bar.name = "Bar"
	bar.cells = ENERGY_CELLS
	bar.cell_height = 8
	bar.fill_color = tint
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(bar)
	var value: Label = GuiStyle.label("", GuiStyle.SILK_BOLD, 9, GuiColors.CREAM, "Value")
	value.custom_minimum_size = Vector2(36.0, 0.0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value)
	return line


func _build() -> void:
	var pad: MarginContainer = MarginContainer.new()
	pad.name = "Pad"
	pad.add_theme_constant_override("margin_left", PAD_SIDE)
	pad.add_theme_constant_override("margin_right", PAD_SIDE)
	pad.add_theme_constant_override("margin_top", PAD_TOP)
	pad.add_theme_constant_override("margin_bottom", PAD_BOTTOM)
	add_child(pad)
	var col: VBoxContainer = GuiStyle.vbox(GAP)
	col.name = "Col"
	pad.add_child(col)
	col.add_child(_build_head())
	_strip = PanelContainer.new()
	_strip.name = "Strip"
	_strip.add_theme_stylebox_override("panel", STRIP_STYLE)
	col.add_child(_strip)
	_job = GuiStyle.label("", GuiStyle.SILK_BOLD, 10, GuiColors.AMBER, "Job")
	_job.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_strip.add_child(_job)
	_desc = GuiStyle.label("", GuiStyle.BODY, 12, GuiColors.CREAM, "Desc")
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var desc_box: PanelContainer = GuiStyle.stat_cell(DESC_CAPTION, _desc)
	desc_box.name = "Description"
	col.add_child(desc_box)
	_count = HEAD_SCENE.instantiate() as SectionHead
	_count.name = "MercsHead"
	_count.caption = MERCS_CAPTION
	col.add_child(_count)
	_empty = GuiStyle.label(EMPTY_TEXT, GuiStyle.BODY, 12, GuiColors.MUTED, "Empty")
	col.add_child(_empty)
	var scroll: ScrollContainer = GuiStyle.scroll()
	scroll.name = "Mercs"
	scroll.size_flags_vertical = Control.SIZE_FILL
	col.add_child(scroll)
	_rows = GuiStyle.vbox(6)
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.minimum_size_changed.connect(_fit_list.bind(scroll))
	scroll.add_child(_rows)
	col.add_child(_build_footer())
	_close = CloseX.make(CloseX.SCALE_WINDOW)
	_close.name = "CloseX"
	_close.pressed.connect(close)
	CloseX.pin(_close, self, CloseX.SCALE_WINDOW, CLOSE_INSET)


#The list grows with its rows up to LIST_MAX_H, then scrolls.
func _fit_list(scroll: ScrollContainer) -> void:
	scroll.custom_minimum_size = Vector2(0.0, minf(LIST_MAX_H, _rows.get_combined_minimum_size().y))


func _build_head() -> HBoxContainer:
	var head: HBoxContainer = GuiStyle.hbox(12)
	head.name = "Head"
	_icon = IconRect.new()
	_icon.name = "Icon"
	_icon.pixel_scale = ICON_SCALE
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_icon)
	var title: VBoxContainer = GuiStyle.vbox(4)
	title.name = "Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_kicker = GuiStyle.label("", GuiStyle.SILK, 8, GuiColors.SKY, "Kicker")
	title.add_child(_kicker)
	_name = GuiStyle.label("", GuiStyle.SILK_BOLD, 14, GuiColors.ORANGE, "Name")
	title.add_child(_name)
	var lv: HBoxContainer = GuiStyle.hbox(8)
	lv.name = "Level"
	title.add_child(lv)
	_level = GuiStyle.label("", GuiStyle.SILK_BOLD, 10, GuiColors.CREAM, "Line")
	lv.add_child(_level)
	_pips = Control.new()
	_pips.name = "Pips"
	_pips.custom_minimum_size = PIPS_SIZE
	_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pips.draw.connect(_draw_pips)
	lv.add_child(_pips)
	return head


func _build_footer() -> VBoxContainer:
	var foot: VBoxContainer = GuiStyle.vbox(4)
	foot.name = "Footer"
	var line: HBoxContainer = GuiStyle.hbox(8)
	line.name = "Line"
	foot.add_child(line)
	_next = GuiStyle.label("", GuiStyle.SILK_BOLD, 10, GuiColors.CREAM, "Next")
	_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_next)
	_more = GuiStyle.button(MORE_TEXT, &"blue")
	_more.name = "More"
	_more.pressed.connect(press_more)
	line.add_child(_more)
	_upgrade = GuiStyle.button(UPGRADE_TEXT, &"orange")
	_upgrade.name = "Upgrade"
	_upgrade.pressed.connect(press_upgrade)
	line.add_child(_upgrade)
	_why = GuiStyle.label("", GuiStyle.BODY, 12, GuiColors.RED, "Why")
	_why.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_why)
	return foot


func _draw_pips() -> void:
	if _key != "":
		draw_pips(_pips, GuildBuild.level(_part), GuildBuild.max_level(_part))
