class_name LevelUpDialog extends ModalDialog

#One gain record of one merc: the full body portrait, the level badge struck inside its burst, the
#stat changes that arrive on plates on a local clock and a tabbed pane for the lifepath events,
#perks and skills the record carries. Every animated value is a pure function of the clock, so a
#suite reads one moment with set_time. The box is a fixed 560 square: every column has a named
#width, a long name clips, a long list scrolls and no ornament resizes the box. A row the guild's
#plan does not open wears question marks and a lock, and that lock and its tooltip carry the copy.

#A row lock or a pane lock asking to be taken to the plan it wants. The results page owns the trip
#and the way back; the dialog neither closes itself nor opens anything.
signal plan_requested(target: Dictionary)

const ROW_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/ValueRow.tscn")
const LOCK_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/FeatureLock.tscn")
const BLOCK_SCENE: PackedScene = preload("res://Scenes/GUI/Mercs/LockBlock.tscn")

const BOX_SIDE: float = 560.0
#The box content margins plus the Pad margins of ModalDialog, taken off the inner width once.
const BOX_PAD: float = 36.0
#The 192 px portrait inside the 8 px margin its frame panel keeps on either side.
const LEFT_WIDTH: float = 208.0
const BODY_GAP: float = 14.0
#The one inner width of the right column. Every child of it fits inside this, so nothing widens
#the box: the lists scroll, the captions clip and the value columns take what is left over.
const RIGHT_WIDTH: float = BOX_SIDE - BOX_PAD - LEFT_WIDTH - BODY_GAP

const BADGE_SPAN: float = 0.45
#The gap between the badge landing and the first change row.
const ROWS_GAP: float = 0.15
const ROW_STAGGER: float = 0.12
const FLASH_SPAN: float = 0.3
const FLASH_TINT: Color = Color(1.8, 1.7, 1.3)
#The burst, the scale punch of the plate and the pop in of one row, all off the badge landing.
const BURST_SPAN: float = 0.55
const PUNCH_SPAN: float = 0.22
const PUNCH_PEAK: float = 1.16
const ROW_POP_SPAN: float = 0.14
const ROW_POP_FROM: float = 0.82
const ROW_FADE_FROM: float = 0.3
#The fanfare sizes of the badge; LevelBadge is shared by five screens, so the dialog asks for them.
const BADGE_KICKER: int = 13
const BADGE_VALUE: int = 54

const KICKER_LEVEL: String = "LEVEL UP"
const KICKER_LIFEPATH: String = "LIFEPATH"
const NEXT_TEXT: String = "Next"
const CLOSE_TEXT: String = "Close"
const PERK_TAG: String = "Perk"
const DRAWBACK_TAG: String = "Drawback"

const TAB_LIFEPATH: String = "Lifepath"
const TAB_PERKS: String = "Perks"
const TAB_SKILLS: String = "Skills"
#MercLocks.TAB_KEYS lists Merc Viewer tabs only; the viewer gates lifepaths as a panel inside the
#overview tab, keyed K_LIFEPATH. These panes gate on the same keys, so a pane shows what the viewer
#would show the same guild.
const PANE_LOCKS: Dictionary = {
	TAB_LIFEPATH: MercLocks.K_LIFEPATH,
	TAB_PERKS: MercLocks.K_PERKS,
	TAB_SKILLS: MercLocks.K_SKILLS,
}

const PANE_CAPTION: float = 170.0
const PANE_VALUE: float = 76.0
#Every change row is a plate of this height, locked or not, so a plan change never reflows the
#list. The caption sits in a struck chip of a fixed width and the values take the rest.
const PLATE_HEIGHT: float = 34.0
const PLATE_PAD: float = 5.0
const PLATE_EDGE_PX: int = 2
const PLATE_GAP: int = 6
const CHIP_PAD: float = 4.0
const CAPTION_WIDTH: float = 58.0
const CAPTION_SIZE: int = 11
const NUMBER_WIDTH: float = 26.0
const DELTA_WIDTH: float = 40.0
const NUMBER_SIZE: int = 14
const DELTA_GAP: int = 4
const ARROW_UP: String = "trend_up"
const ARROW_DOWN: String = "trend_down"
#A locked row may not leak its direction, so it wears the flat glyph.
const ARROW_FLAT: String = "caret_right"
const HIDDEN_MARK: String = "?"
const HIDDEN_DELTA: String = "(+?)"
const BLOCK_HEIGHT: float = 96.0

@onready var portrait: MercPortrait = $Box/Pad/Rows/Body/Left/Frame/Portrait
@onready var name_label: Label = $Box/Pad/Rows/Body/Left/Name
@onready var sub_label: Label = $Box/Pad/Rows/Body/Left/Sub
@onready var left_column: VBoxContainer = $Box/Pad/Rows/Body/Left
@onready var right_column: VBoxContainer = $Box/Pad/Rows/Body/Right
@onready var burst: BadgeBurst = $Box/Pad/Rows/Body/Right/Badge/Burst
@onready var badge: LevelBadge = $Box/Pad/Rows/Body/Right/Badge/Level
@onready var change_scroll: ScrollContainer = $Box/Pad/Rows/Body/Right/ChangeScroll
@onready var changes: VBoxContainer = $Box/Pad/Rows/Body/Right/ChangeScroll/Changes
@onready var detail: PanelContainer = $Box/Pad/Rows/Body/Right/Detail
@onready var tabs: HBoxContainer = $Box/Pad/Rows/Body/Right/Detail/DetailBox/Tabs
@onready var pane: VBoxContainer = $Box/Pad/Rows/Body/Right/Detail/DetailBox/PaneScroll/Pane

var _record: Dictionary = {}
#The guild's entitlements as they stood when the record opened; every row gate reads this copy.
var _ent: Dictionary = {}
var _clock: float = 0.0
var _running: bool = false
var _landed: bool = true
var _tab: String = ""
#One entry per change row: the line a suite reads, the plate that carries it and its lock.
var _rows: Array[Dictionary] = []
var _pane_locks: Array[String] = []


func _ready() -> void:
	box_width = BOX_SIDE
	super()
	box.custom_minimum_size = Vector2(BOX_SIDE, BOX_SIDE)
	left_column.custom_minimum_size.x = LEFT_WIDTH
	right_column.custom_minimum_size.x = RIGHT_WIDTH
	badge.kicker_size = BADGE_KICKER
	badge.value_size = BADGE_VALUE
	for button: BevelButton in tab_buttons():
		button.pressed.connect(select_tab.bind(String(button.name)))
	set_process(false)


#Shows one gain record for one merc; index and total drive the Next or Close label. sub carries the
#tradition and role line when the caller has one, else the merc's tradition fills it.
func open_for(view: MercView, record: Dictionary, index: int, total: int, sub: String = "") -> void:
	if record.is_empty():
		return
	_record = record
	_ent = SubscriptionManager.entitlements()
	portrait.set_merc(view)
	var who: String = view.name if view != null else ""
	name_label.text = who
	title = who
	sub_label.text = sub if sub != "" else (view.tradition if view != null else "")
	sub_label.visible = sub_label.text != ""
	kicker = KICKER_LEVEL if fanfare() else KICKER_LIFEPATH
	confirm_text = NEXT_TEXT if index + 1 < total else CLOSE_TEXT
	badge.current_xp = view.xp if view != null else 0
	badge.next_level_xp = ExperienceSystem.xp_for_level(level() + 1)
	burst.visible = fanfare()
	_build_changes()
	_build_tabs()
	_clock = 0.0
	_landed = not fanfare()
	_running = true
	set_process(true)
	_apply()
	present()


func fanfare() -> bool:
	return bool(_record.get("fanfare", false))


func level() -> int:
	return maxi(int(_record.get("level", 1)), 1)


#The moment the first change row appears.
func rows_at() -> float:
	return BADGE_SPAN + ROWS_GAP if fanfare() else 0.0


func full_at() -> float:
	return rows_at() + ROW_STAGGER * maxf(float(_rows.size()) - 1.0, 0.0)


#The moment nothing moves any more. A short record fills before the burst fades, so the clock has
#to outlive the rows or the badge keeps its tint and its rays for good.
func end_at() -> float:
	if not fanfare():
		return full_at()
	return maxf(full_at(), BADGE_SPAN + maxf(FLASH_SPAN, BURST_SPAN))


func rows_full() -> bool:
	return _shown_rows(_clock) >= _rows.size()


#Puts every remaining change row on screen at once, settled rather than mid pop.
func fill_all() -> void:
	_clock = maxf(_clock, full_at() + ROW_POP_SPAN)
	_apply()


#Test probe: stops the local clock on one moment, as ContractResults.set_time does.
func set_time(t: float) -> void:
	_running = false
	set_process(false)
	_clock = maxf(t, 0.0)
	_apply()


func clock() -> float:
	return _clock


#Test probe: the change lines on screen, in order.
func change_rows() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in _rows:
		var node: Control = row["node"]
		if node.visible:
			out.append(String(row["text"]))
	return out


#Test probe: the record key of every change row, in order; a worded note carries none.
func row_keys() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in _rows:
		out.append(String(row.get("key", "")))
	return out


#Test probe: the MercLocks key of every locked row, one entry each, in row order.
func locked_keys() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in _rows:
		if not bool(row.get("locked", false)):
			continue
		var key: String = String(row.get("lock", ""))
		if key != "" and not out.has(key):
			out.append(key)
	return out


#Test probe: the lock a row carries, so a suite reads the copy it sells.
func row_lock(lock_key: String) -> FeatureLock:
	for row: Dictionary in _rows:
		if String(row.get("lock", "")) == lock_key:
			return row.get("gate", null) as FeatureLock
	return null


#Test probe: the laid out size of every change plate, so locked and open rows can be measured.
func row_sizes() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for row: Dictionary in _rows:
		var node: Control = row["node"]
		out.append(node.size)
	return out


#Test probe: the pop in scale of every change plate, in row order.
func row_scales() -> Array[float]:
	var out: Array[float] = []
	for row: Dictionary in _rows:
		var node: Control = row["node"]
		out.append(node.scale.x)
	return out


func burst_phase() -> float:
	return burst.phase


func burst_shown() -> bool:
	return burst.visible


func badge_punch() -> float:
	return badge.scale.x


#Test probe: the captions of the selected tab's pane.
func pane_rows() -> Array[String]:
	var out: Array[String] = []
	for row: ValueRow in GuiNodes.children_of(pane, ValueRow):
		out.append(row.caption)
	return out


#Test probe: the MercLocks key of every lock block standing in for rows in the selected pane.
func pane_locks() -> Array[String]:
	var out: Array[String] = []
	out.append_array(_pane_locks)
	return out


#Test probe: the number the badge shows, which counts up while the fanfare runs.
func badge_text() -> String:
	return badge.number_label.text


func active_tab() -> String:
	return _tab


func detail_shown() -> bool:
	return detail.visible


func tab_buttons() -> Array[BevelButton]:
	var out: Array[BevelButton] = []
	for child: Node in tabs.get_children():
		var button: BevelButton = child as BevelButton
		if button != null:
			out.append(button)
	return out


func select_tab(tab: String) -> void:
	_tab = tab
	for button: BevelButton in tab_buttons():
		button.button_pressed = String(button.name) == tab
	GuiNodes.clear(pane)
	_pane_locks.clear()
	for group: Dictionary in tab_groups(tab):
		_fill_group(group)


#Every list the pane of a tab holds, each with the MercLocks key that sells it.
func tab_groups(tab: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match tab:
		TAB_LIFEPATH:
			out.append(_group("lifepaths", MercLocks.K_LIFEPATH, "", GuiColors.CREAM))
		TAB_PERKS:
			out.append(_group("perks", MercLocks.K_PERKS, PERK_TAG, GuiColors.GREEN))
			out.append(_group("drawbacks", MercLocks.K_DRAWBACKS, DRAWBACK_TAG, GuiColors.RED))
		TAB_SKILLS:
			out.append(_group("skills", MercLocks.K_SKILLS, "", GuiColors.CREAM))
	return out


func tab_rows(tab: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for group: Dictionary in tab_groups(tab):
		for row: Dictionary in group["rows"]:
			out.append(row)
	return out


#The lock key of a tab, for a suite that reads what the pane is gated on.
func tab_lock(tab: String) -> String:
	return String(PANE_LOCKS.get(tab, ""))


func _process(delta: float) -> void:
	if not _running:
		return
	var span: float = end_at()
	_clock = minf(_clock + delta, span)
	#_apply runs while the clock still counts as running, so a long frame never swallows the cue.
	_apply()
	if _clock >= span:
		_running = false
		set_process(false)


#Any press fills the rest of the list at once and is swallowed, so Enter does not also reach
#Confirm. Once the list is full the press falls through and Enter and Esc work as they always do.
func _input(event: InputEvent) -> void:
	if not visible or rows_full() or GuiFrameStack.top() != self:
		return
	if not event.is_pressed() or not (event is InputEventMouseButton or event is InputEventKey):
		return
	fill_all()
	get_viewport().set_input_as_handled()


func _apply() -> void:
	if not is_node_ready():
		return
	var t: float = _clock
	badge.level = _badge_level(t)
	badge.modulate = Color.WHITE.lerp(FLASH_TINT, _badge_flash(t))
	badge.pivot_offset = badge.size * 0.5
	badge.scale = Vector2.ONE * _badge_punch(t)
	burst.phase = _burst_phase(t)
	if _running and not _landed and t >= BADGE_SPAN:
		_landed = true
		GameSfx.play_permit()
	var shown: int = _shown_rows(t)
	for i: int in _rows.size():
		var node: Control = _rows[i]["node"]
		node.visible = i < shown
		if node.visible:
			_pop_row(node, _row_in(t, i))


#The plate strikes in from the caption edge, so the pop can never reach past the column.
func _pop_row(node: Control, step: float) -> void:
	node.pivot_offset = Vector2(0.0, node.size.y * 0.5)
	var grow: float = lerpf(ROW_POP_FROM, 1.0, step)
	node.scale = Vector2(grow, grow)
	node.modulate = Color(1.0, 1.0, 1.0, lerpf(ROW_FADE_FROM, 1.0, step))


#How far a row is through its pop in, eased, 0 the moment it appears and 1 once it has settled.
func _row_in(t: float, index: int) -> float:
	var step: float = rows_at() + ROW_STAGGER * float(index)
	var raw: float = ResultsTimeline.clamp01((t - step) / ROW_POP_SPAN)
	return 1.0 - pow(1.0 - raw, 2.0)


func _badge_level(t: float) -> int:
	var after: int = level()
	if not fanfare() or t >= BADGE_SPAN:
		return after
	return maxi(after - 1, 1)


func _badge_flash(t: float) -> float:
	if not fanfare() or t < BADGE_SPAN:
		return 0.0
	return 1.0 - ResultsTimeline.clamp01((t - BADGE_SPAN) / FLASH_SPAN)


#The one scale punch the plate takes on the landing, settling back to its own size.
func _badge_punch(t: float) -> float:
	if not fanfare() or t < BADGE_SPAN:
		return 1.0
	var raw: float = ResultsTimeline.clamp01((t - BADGE_SPAN) / PUNCH_SPAN)
	return lerpf(PUNCH_PEAK, 1.0, 1.0 - pow(1.0 - raw, 2.0))


func _burst_phase(t: float) -> float:
	if not fanfare() or t < BADGE_SPAN:
		return 0.0
	return ResultsTimeline.clamp01((t - BADGE_SPAN) / BURST_SPAN)


func _shown_rows(t: float) -> int:
	if _rows.is_empty() or t < rows_at():
		return 0
	#The epsilon keeps a step boundary from rounding short, so full_at() really shows every row.
	return mini(_rows.size(), int(floorf((t - rows_at()) / ROW_STAGGER + 0.001)) + 1)


func _build_changes() -> void:
	GuiNodes.clear(changes)
	_rows.clear()
	#GainRecord inserts every change in SHOWN order, so the record's own order is the row order.
	for raw: Variant in _list("changes"):
		if raw is Dictionary:
			_add_change(raw as Dictionary)
	for text: String in _strings("notes"):
		_add_note(text)


#A named row carries a name and no numbers; a numeric row carries both and no name.
func _add_change(entry: Dictionary) -> void:
	var key: String = String(entry.get("key", ""))
	var caption: String = GainRecord.label_of(key)
	if caption == "":
		return
	var before: int = int(entry.get("before", 0))
	var after: int = int(entry.get("after", 0))
	var named: bool = entry.has("name")
	if not named and before == after:
		return
	var lock_key: String = GainRecord.lock_of(key)
	var shut: bool = MercLocks.locked(lock_key, _ent)
	var gate: FeatureLock = _lock(lock_key) if shut else null
	var plate: PanelContainer = _plate()
	var row: HBoxContainer = _plate_row(plate)
	row.add_child(_chip(caption))
	var line: String = ""
	if named:
		var gained: String = String(entry.get("name", ""))
		line = "%s %s" % [caption, HIDDEN_MARK if shut else gained]
		row.add_child(_named_box(gained, shut, gate))
	else:
		line = _numeric_line(caption, before, after, shut)
		row.add_child(_numeric_box(before, after, shut, gate))
	_rows.append({"text": line, "node": plate, "key": key, "lock": lock_key, "locked": shut,
		"gate": gate})


func _numeric_line(caption: String, before: int, after: int, shut: bool) -> String:
	if shut:
		return "%s %s > %s %s" % [caption, HIDDEN_MARK, HIDDEN_MARK, HIDDEN_DELTA]
	return "%s %d > %d %s" % [caption, before, after, _delta_text(before, after)]


func _delta_text(before: int, after: int) -> String:
	var delta: int = after - before
	return "(+%d)" % [delta] if delta > 0 else "(%d)" % [delta]


#A worded pick takes the same plate as a numeric row, so the list reads as one set, and spans it
#instead of wearing a chip it has no caption for.
func _add_note(text: String) -> void:
	var plate: PanelContainer = _plate()
	var row: HBoxContainer = _plate_row(plate)
	var worded: Label = GuiStyle.label(text, GuiStyle.SILK, CAPTION_SIZE, GuiColors.CREAM)
	worded.clip_text = true
	worded.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	worded.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(worded)
	_rows.append({"text": text, "node": plate, "key": "", "lock": "", "locked": false,
		"gate": null})


#The flat plate behind one change row. Its height is fixed and it asks for no width of its own, so
#the list holds its shape whatever a row carries and whatever the guild's plan hides.
func _plate() -> PanelContainer:
	var made: PanelContainer = PanelContainer.new()
	made.add_theme_stylebox_override(&"panel", GuiStyle.flat(GuiColors.ROW_FILL, PLATE_EDGE_PX,
			GuiColors.INK, PLATE_PAD))
	made.custom_minimum_size.y = PLATE_HEIGHT
	made.mouse_filter = Control.MOUSE_FILTER_PASS
	changes.add_child(made)
	return made


func _plate_row(plate: PanelContainer) -> HBoxContainer:
	var row: HBoxContainer = GuiStyle.hbox(PLATE_GAP)
	plate.add_child(row)
	return row


#The struck caption chip. It clips, so a long label costs the value column nothing.
func _chip(caption: String) -> PanelContainer:
	var made: PanelContainer = PanelContainer.new()
	made.add_theme_stylebox_override(&"panel", GuiStyle.flat(GuiColors.INK, 0, GuiColors.CLEAR,
			CHIP_PAD))
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var text: Label = GuiStyle.label(caption, GuiStyle.SILK_BOLD, CAPTION_SIZE, GuiColors.ORANGE)
	text.custom_minimum_size.x = CAPTION_WIDTH
	text.clip_text = true
	made.add_child(text)
	return made


#The before value, the atlas arrow, the after value and the signed delta, right aligned.
func _numeric_box(before: int, after: int, shut: bool, gate: FeatureLock) -> HBoxContainer:
	var holder: HBoxContainer = _value_box()
	holder.add_child(_number(HIDDEN_MARK if shut else str(before), GuiColors.DIM_TEXT))
	holder.add_child(_arrow(before, after, shut))
	holder.add_child(_number(HIDDEN_MARK if shut else str(after), GuiColors.CREAM))
	holder.add_child(_delta(before, after, shut))
	if gate != null:
		holder.add_child(gate)
	return holder


#What a tool or knowledge gain reads instead of numbers. A locked row never carries the name.
func _named_box(gained: String, shut: bool, gate: FeatureLock) -> HBoxContainer:
	var holder: HBoxContainer = _value_box()
	var text: Label = GuiStyle.label(HIDDEN_MARK if shut else gained, GuiStyle.SILK_BOLD,
			NUMBER_SIZE, GuiColors.CREAM)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	text.clip_text = true
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.add_child(text)
	if gate != null:
		holder.add_child(gate)
	return holder


func _value_box() -> HBoxContainer:
	var holder: HBoxContainer = GuiStyle.hbox(DELTA_GAP)
	holder.alignment = BoxContainer.ALIGNMENT_END
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return holder


func _number(text: String, color: Color) -> Label:
	var made: Label = GuiStyle.label(text, GuiStyle.SILK_BOLD, NUMBER_SIZE, color)
	made.custom_minimum_size.x = NUMBER_WIDTH
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.clip_text = true
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


func _delta(before: int, after: int, shut: bool) -> Label:
	var color: Color = GuiColors.DIM_TEXT
	if not shut:
		color = GuiColors.GREEN if after > before else GuiColors.RED
	var made: Label = GuiStyle.label(HIDDEN_DELTA if shut else _delta_text(before, after),
			GuiStyle.SILK_BOLD, NUMBER_SIZE, color)
	made.custom_minimum_size.x = DELTA_WIDTH
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	made.clip_text = true
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


func _arrow(before: int, after: int, shut: bool) -> IconRect:
	var glyph: IconRect = IconRect.new()
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if shut:
		glyph.set_id(ARROW_FLAT, 1)
	else:
		glyph.set_id(ARROW_UP if after > before else ARROW_DOWN, 1)
	return glyph


#The row's own lock, filled from the MercLocks row its key names.
func _lock(lock_key: String) -> FeatureLock:
	var made: FeatureLock = LOCK_SCENE.instantiate() as FeatureLock
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MercLocks.apply(made, lock_key, MercLocks.LOCK_HEIGHT)
	_wire_lock(made)
	return made


#A lock that asks to be taken to its plan hands the target on and nothing else; the results page
#decides whether to stash the result and leave.
func _wire_lock(lock: FeatureLock) -> void:
	if lock == null or lock.take_me_there.is_connected(_on_take_me_there):
		return
	lock.take_me_there.connect(_on_take_me_there)


func _on_take_me_there(target: Dictionary) -> void:
	plan_requested.emit(target)


func _group(field: String, lock_key: String, value: String, color: Color) -> Dictionary:
	var listed: Array[Dictionary] = []
	for text: String in _strings(field):
		listed.append({"caption": text, "value": value, "color": color})
	return {"lock": lock_key, "rows": listed}


#A gated list leaves its lock block behind instead of its rows, as the Merc Viewer's tabs do.
func _fill_group(group: Dictionary) -> void:
	var listed: Array = group["rows"]
	if listed.is_empty():
		return
	var lock_key: String = String(group["lock"])
	if MercLocks.locked(lock_key, _ent):
		_add_lock_block(lock_key)
		_pane_locks.append(lock_key)
		return
	for row: Dictionary in listed:
		pane.add_child(_pane_row(row))


#The block's copy label takes the column it is given rather than the length of its caption, so a
#long feature name wraps inside the pane instead of widening the box.
func _add_lock_block(lock_key: String) -> void:
	var made: LockBlock = BLOCK_SCENE.instantiate() as LockBlock
	made.set_key(lock_key, BLOCK_HEIGHT)
	pane.add_child(made)
	made.caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wire_lock(made.lock)


func _pane_row(row: Dictionary) -> ValueRow:
	var made: ValueRow = ROW_SCENE.instantiate() as ValueRow
	made.caption = String(row["caption"])
	made.caption_variation = &""
	made.caption_width = PANE_CAPTION
	made.value_text = String(row["value"])
	made.value_width = PANE_VALUE
	made.value_color = row["color"]
	return made


#A tab with nothing in this record is blocked; with no tab filled the pane goes and the change
#list takes the freed height. A tab the plan gates keeps its rows and shows the lock instead.
func _build_tabs() -> void:
	var filled: String = ""
	for button: BevelButton in tab_buttons():
		var has_rows: bool = not tab_rows(String(button.name)).is_empty()
		button.disabled = not has_rows
		if has_rows and filled == "":
			filled = String(button.name)
	detail.visible = filled != ""
	change_scroll.size_flags_vertical = Control.SIZE_FILL if detail.visible \
			else Control.SIZE_EXPAND_FILL
	select_tab(filled)


func _strings(key: String) -> Array[String]:
	var out: Array[String] = []
	for entry: Variant in _list(key):
		out.append(String(entry))
	return out


func _list(key: String) -> Array:
	var raw: Variant = _record.get(key, [])
	if not (raw is Array):
		return []
	return raw as Array
