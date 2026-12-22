@tool
class_name LocationPage extends BuilderPage

#Page 2: the checked Primary Locations make the Possible Locations cell, the checked Sub-Locations the Terrain Odds cell.
#load_draft sets every row with _loading set and without toggled, so only the edits of the user reach notify_changed.
#The checked Sub-Location shares and the Location terrain remainder always total 100 (ShareBalance).

const LIST_GAP: int = 4
const LEFT_WIDTH: float = 380.0
const NAME_WIDTH: float = 200.0
const SLIDER_WIDTH: float = 200.0
const EDIT_SIZE: Vector2 = Vector2(56.0, 26.0)
const BUTTON_SIZE: Vector2 = Vector2(150.0, 30.0)
const PERCENT_MIN: int = 1
const PERCENT_MAX: int = 100
const DEFAULT_PERCENT: int = 10
const PERCENT_DIGITS: int = 3
const PRIMARY_CAPTION: String = "Primary Locations"
const SUB_CAPTION: String = "Sub-Locations"
#Parallel to ContractBuilderData.PLACE_TYPES.
const PLACE_CAPTIONS: Array[String] = ["Nations", "Settlements", "Regions"]
const UNKNOWN_PLACE_CAPTION: String = "Not in Locations.tsv"
const UNKNOWN_AREA_CAPTION: String = "Not in Areas.tsv or Buildings.tsv"
const DESELECT_TEXT: String = "Deselect all"
const NATIONS_TEXT: String = "Select all nations"
const ALL_TEXT: String = "Select all"
const NATION_TYPE: String = ContractBuilderData.PLACE_TYPES[0]
const ISSUER_KIND: String = "Issuer"
const UNKNOWN_TYPE: String = ""
const UNKNOWN_NODE: String = "Unknown"
const PERCENT_SIGN: String = "%"
const TBD_TYPE: String = "TBD"
const REMAINDER_CAPTION: String = "Location terrain"
const REMAINDER_NODE: String = "Remainder"
const STATUS_NODE: String = "Status"
const NOTE_NO_PERCENT: String = "%s has no valid percent: left unchecked"
const NOTE_TWICE: String = "%s is listed twice: the first entry is kept"
const NOTE_TWICE_PERCENT: String = "%s is listed twice: the entry with a percent is kept"
const NOTE_NO_ROOM: String = "%s does not fit in 100: left unchecked"
const NOTE_LOWERED: String = "%s lowered to %d to keep the total at 100"
const NOTE_TBD: String = "%s is TBD: its share falls to the location terrain until the area exists"

var primaries: Array[PrimaryRow] = []
var issuer_row: ToolFilterCheckRow = null
var deselect_all: BevelButton = null
var select_nations: BevelButton = null
var select_all: BevelButton = null
var primary_scroll: ScrollContainer = null
var subs: Array[SubRow] = []
var sub_scroll: ScrollContainer = null
var remainder_slider: ToolPixelSlider = null
var remainder_value: Label = null

var _primary_list: VBoxContainer = null
var _sub_list: VBoxContainer = null
var _loading: bool = false
var _known_places: Array[Dictionary] = []
var _known_primary: int = 0
var _known_areas: Array[Dictionary] = []
var _status: Label = null
var _load_notes: Array[String] = []
var _shown_cell: String = ""


func _init() -> void:
	page_title = "Location"
	summary = ("Checked Primary Locations become the Possible Locations cell; checked Sub-Locations and their shares"
		+ " become the Terrain Odds cell. The shares and the Location terrain row always total 100. Next needs one"
		+ " Primary Location.")


func _build() -> void:
	var columns: HBoxContainer = HBoxContainer.new()
	columns.name = "Columns"
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", ITEM_GAP)
	body.add_child(columns)
	var left: VBoxContainer = _column(columns, "Primary", PRIMARY_CAPTION)
	left.custom_minimum_size.x = LEFT_WIDTH
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override(&"separation", ITEM_GAP)
	left.add_child(buttons)
	deselect_all = ToolBevelButton.make_tool(DESELECT_TEXT, &"neutral", BUTTON_SIZE)
	select_nations = ToolBevelButton.make_tool(NATIONS_TEXT, &"blue", BUTTON_SIZE)
	select_all = ToolBevelButton.make_tool(ALL_TEXT, &"blue", BUTTON_SIZE)
	for button: BevelButton in [deselect_all, select_nations, select_all]:
		buttons.add_child(button)
	deselect_all.pressed.connect(_on_deselect_all)
	select_nations.pressed.connect(_on_select_nations)
	select_all.pressed.connect(_on_select_all)
	primary_scroll = _scroll(left)
	_primary_list = _list(primary_scroll)
	var right: VBoxContainer = _column(columns, "Sub", SUB_CAPTION)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_remainder_row(right)
	sub_scroll = _scroll(right)
	_sub_list = _list(sub_scroll)
	_status = _label("", &"DescriptionLabel")
	_status.name = STATUS_NODE
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.visible = false
	right.add_child(_status)
	load_draft(ContractDraft.new())


func is_complete() -> bool:
	if body == null:
		return false
	for primary: PrimaryRow in primaries:
		if primary.row.button_pressed:
			return true
	return false


func load_draft(builder_draft: BuilderDraft) -> void:
	var draft: ContractDraft = builder_draft as ContractDraft
	if body == null:
		return
	_loading = true
	_sync_known()
	_drop_unknown()
	for primary: PrimaryRow in primaries:
		_set_row(primary.row, false)
	for raw: String in draft.possible_locations:
		var place: String = raw.strip_edges()
		if place == "":
			continue
		var at: int = primaries.find_custom(func(primary: PrimaryRow) -> bool: return primary.place == place)
		if at < 0:
			_caption_unknown(_primary_list, UNKNOWN_PLACE_CAPTION)
			_add_primary(place, UNKNOWN_TYPE)
			at = primaries.size() - 1
		_set_row(primaries[at].row, true)
	_set_issuer_allowed(ContractBuilderData.ISSUER_PLACE_TYPES.has(draft.issuer_type))
	for sub: SubRow in subs:
		_set_row(sub.row, false)
		sub.slider.set_value_silent(float(DEFAULT_PERCENT))
	_load_notes.clear()
	var entries: Array[Dictionary] = []
	var with_percent: Array[String] = []
	for entry: Dictionary in ContractTerrain.parse_odds(draft.terrain_odds):
		#parse_odds collapses inner spaces only when a number follows; collapse them here too so the name finds its row.
		var area: String = " ".join(String(entry.get("area", "")).split(" ", false))
		var raw: int = int(entry.get("percent", -1))
		if area == "":
			continue
		entries.append({"area": area, "raw": raw})
		if raw >= PERCENT_MIN and not with_percent.has(area):
			with_percent.append(area)
	var accepted: Array[String] = []
	var raws: Array[int] = []
	for entry: Dictionary in entries:
		var area: String = String(entry["area"])
		var raw: int = int(entry["raw"])
		#An entry with no valid percent beside one with a percent gives one note for the area, in either order.
		if raw < PERCENT_MIN and with_percent.has(area):
			_note(NOTE_TWICE_PERCENT % area)
		elif accepted.has(area):
			_note(NOTE_TWICE % area)
		elif raw < PERCENT_MIN:
			_note(NOTE_NO_PERCENT % area)
		else:
			accepted.append(area)
			raws.append(raw)
	var clipped: Array[int] = ShareBalance.clip(raws)
	for k: int in range(accepted.size()):
		var area: String = accepted[k]
		if clipped[k] <= 0:
			_note(NOTE_NO_ROOM % area)
			continue
		var found: int = subs.find_custom(func(sub: SubRow) -> bool: return sub.area == area)
		if found < 0:
			_caption_unknown(_sub_list, UNKNOWN_AREA_CAPTION)
			_add_sub(area, UNKNOWN_TYPE)
			found = subs.size() - 1
		_set_row(subs[found].row, true)
		subs[found].slider.set_value_silent(float(clipped[k]))
		if clipped[k] != raws[k]:
			_note(NOTE_LOWERED % [area, clipped[k]])
	for sub: SubRow in subs:
		_show_percent(sub)
	_show_remainder()
	_shown_cell = _cell()
	_refresh_status()
	_loading = false


func store_draft(builder_draft: BuilderDraft) -> void:
	var draft: ContractDraft = builder_draft as ContractDraft
	if body == null:
		return
	var places: Array[String] = []
	for primary: PrimaryRow in primaries:
		if primary.row.button_pressed:
			places.append(primary.place)
	draft.possible_locations = places
	draft.terrain_odds = _cell()


#What the Location terrain row holds: 100 less the checked shares.
func remainder() -> int:
	return ShareBalance.remainder(_checked_values())


func status_text() -> String:
	return _status.text if _status != null else ""


#"<name> <percent>" per pair, joined by ContractDraft.LIST_SEP; "" when no pair is given.
static func odds_cell(names: Array[String], percents: Array[int]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i: int in range(mini(names.size(), percents.size())):
		parts.append("%s %d" % [names[i], percents[i]])
	return ContractDraft.LIST_SEP.join(parts)


func _column(parent: HBoxContainer, key: String, title: String) -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.name = key
	column.add_theme_constant_override(&"separation", LIST_GAP)
	parent.add_child(column)
	var caption: Label = _label(title, &"CaptionLabel")
	caption.custom_minimum_size = Vector2(CAPTION_WIDTH, ROW_HEIGHT)
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(caption)
	return column


#The Location terrain row: never stored, never scrolled, its columns line up with the Sub-Location rows.
func _remainder_row(column: VBoxContainer) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.name = REMAINDER_NODE
	line.custom_minimum_size.y = ROW_HEIGHT
	line.add_theme_constant_override(&"separation", ITEM_GAP)
	column.add_child(line)
	var caption: Label = _label(REMAINDER_CAPTION, &"DescriptionLabel")
	caption.custom_minimum_size.x = NAME_WIDTH
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(caption)
	remainder_slider = ToolPixelSlider.make(0.0, float(ShareBalance.TOTAL), 1.0,
		Vector2(SLIDER_WIDTH, ToolPixelSlider.MAKE_SIZE.y), Control.SIZE_SHRINK_BEGIN)
	remainder_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remainder_slider.disabled = true
	line.add_child(remainder_slider)
	remainder_value = _label("", &"DescriptionLabel")
	remainder_value.custom_minimum_size.x = EDIT_SIZE.x
	remainder_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	remainder_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(remainder_value)
	var percent_label: Label = _label(PERCENT_SIGN, &"DescriptionLabel")
	percent_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(percent_label)


func _scroll(column: VBoxContainer) -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)
	return scroll


func _list(scroll: ScrollContainer) -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	list.name = "Rows"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", LIST_GAP)
	scroll.add_child(list)
	return list


#A list rebuilds its known rows only when the sheet rows differ from the rows shown; its unknown rows go too.
func _sync_known() -> void:
	var places: Array[Dictionary] = ContractBuilderData.place_rows()
	if places != _known_places or issuer_row == null:
		_clear(_primary_list)
		primaries.clear()
		issuer_row = null
		_known_places = places
		if not places.any(func(place: Dictionary) -> bool: return String(place.get("type", "")) == NATION_TYPE):
			_primary_list.add_child(_label(ISSUER_KIND, &"DescriptionLabel"))
			_add_issuer_row()
		var shown: String = UNKNOWN_TYPE
		for place: Dictionary in places:
			var kind: String = String(place.get("type", ""))
			if kind != shown:
				shown = kind
				_primary_list.add_child(_label(_place_caption(kind), &"DescriptionLabel"))
				if kind == NATION_TYPE and issuer_row == null:
					_add_issuer_row()
			_add_primary(String(place.get("name", "")), kind)
		_known_primary = primaries.size()
	var areas: Array[Dictionary] = ContractBuilderData.area_rows()
	if areas != _known_areas:
		_clear(_sub_list)
		subs.clear()
		_known_areas = areas
		var kinds: Array[String] = []
		for area: Dictionary in areas:
			var kind: String = String(area.get("type", ""))
			if not kinds.has(kind):
				kinds.append(kind)
		for kind: String in kinds:
			_sub_list.add_child(_label(kind, &"DescriptionLabel"))
			for area: Dictionary in areas:
				if String(area.get("type", "")) == kind:
					_add_sub(String(area.get("name", "")), kind)


#The rows a draft added for names the sheets lack follow the known rows, so the lists keep the known part.
func _drop_unknown() -> void:
	_cut_unknown(_primary_list)
	_cut_unknown(_sub_list)
	primaries.resize(_known_primary)
	subs.resize(_known_areas.size())


#Frees the UNKNOWN_NODE caption of a list and every row after it.
func _cut_unknown(list: VBoxContainer) -> void:
	var caption: Node = list.get_node_or_null(UNKNOWN_NODE)
	if caption == null:
		return
	for i: int in range(list.get_child_count() - 1, caption.get_index() - 1, -1):
		var child: Node = list.get_child(i)
		list.remove_child(child)
		child.queue_free()


func _clear(list: VBoxContainer) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()


func _caption_unknown(list: VBoxContainer, text: String) -> void:
	if list.get_node_or_null(UNKNOWN_NODE) != null:
		return
	var caption: Label = _label(text, &"DescriptionLabel")
	caption.name = UNKNOWN_NODE
	list.add_child(caption)


func _add_primary(place: String, kind: String) -> void:
	var row: ToolFilterCheckRow = ToolFilterCheckRow.make_row(place, false)
	_primary_list.add_child(row)
	row.toggled.connect(_on_primary_toggled)
	primaries.append(PrimaryRow.new(row, place, kind))


func _add_issuer_row() -> void:
	_add_primary(ContractBuilderData.ISSUER_LOCATION, ISSUER_KIND)
	issuer_row = primaries[-1].row


#Issuer Location suits only a place or org issuer; otherwise its row is disabled and off.
func _set_issuer_allowed(allowed: bool) -> void:
	if issuer_row == null:
		return
	issuer_row.disabled = not allowed
	if not allowed:
		_set_row(issuer_row, false)


#One Sub-Location row under its type caption: the check row, the percent slider, the percent edit and a percent sign.
func _add_sub(area: String, kind: String) -> void:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", ITEM_GAP)
	_sub_list.add_child(line)
	var row: ToolFilterCheckRow = ToolFilterCheckRow.make_row(area, false)
	row.custom_minimum_size.x = NAME_WIDTH
	line.add_child(row)
	var slider: ToolPixelSlider = ToolPixelSlider.make(float(PERCENT_MIN), float(PERCENT_MAX), 1.0,
		Vector2(SLIDER_WIDTH, ToolPixelSlider.MAKE_SIZE.y), Control.SIZE_SHRINK_BEGIN)
	slider.set_value_silent(float(DEFAULT_PERCENT))
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(slider)
	var edit: LineEdit = LineEdit.new()
	edit.custom_minimum_size = EDIT_SIZE
	edit.max_length = PERCENT_DIGITS
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(edit)
	var percent_label: Label = _label(PERCENT_SIGN, &"DescriptionLabel")
	percent_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(percent_label)
	var sub: SubRow = SubRow.new(row, area, kind, slider, edit)
	subs.append(sub)
	row.toggled.connect(_on_sub_toggled.bind(sub))
	slider.value_changed.connect(_on_slider_changed.bind(sub))
	edit.text_changed.connect(func(new_text: String) -> void: _filter_edit(edit, new_text, true))
	edit.text_submitted.connect(_on_percent_submitted.bind(sub))
	edit.focus_exited.connect(_commit_percent.bind(sub))


func _show_percent(sub: SubRow) -> void:
	var now_on: bool = sub.row.button_pressed
	sub.slider.disabled = not now_on
	sub.edit.editable = now_on
	sub.edit.text = str(int(sub.slider.value))


func _checked_values() -> Array[int]:
	var values: Array[int] = []
	for sub: SubRow in subs:
		if sub.row.button_pressed:
			values.append(int(sub.slider.value))
	return values


func _cell() -> String:
	var areas: Array[String] = []
	var percents: Array[int] = []
	for sub: SubRow in subs:
		if sub.row.button_pressed:
			areas.append(sub.area)
			percents.append(int(sub.slider.value))
	return odds_cell(areas, percents)


#Rebalances the checked shares around row `moved` (none when that row is unchecked) and shows the new values.
func _balance(moved: SubRow) -> void:
	var rows: Array[SubRow] = []
	for sub: SubRow in subs:
		if sub.row.button_pressed:
			rows.append(sub)
	var values: Array[int] = _checked_values()
	var out: Array[int] = ShareBalance.rebalance(values, rows.find(moved))
	for k: int in range(rows.size()):
		if out[k] != values[k]:
			rows[k].slider.set_value_silent(float(out[k]))
		_show_percent(rows[k])


func _show_remainder() -> void:
	var left: int = remainder()
	remainder_slider.set_value_silent(float(left))
	remainder_value.text = str(left)


func _note(text: String) -> void:
	if not _load_notes.has(text):
		_load_notes.append(text)


func _refresh_status() -> void:
	var lines: Array[String] = []
	lines.assign(_load_notes)
	for sub: SubRow in subs:
		if sub.row.button_pressed and sub.kind == TBD_TYPE:
			lines.append(NOTE_TBD % sub.area)
	_status.text = "\n".join(lines)
	_status.visible = not lines.is_empty()


#One user action that changes the cell notifies once; the first such change ends the load notes.
func _after_change() -> void:
	_show_remainder()
	var cell: String = _cell()
	if cell == _shown_cell:
		return
	_shown_cell = cell
	_load_notes.clear()
	_refresh_status()
	notify_changed()


#Sets a row without emitting toggled: the `on` setter then finds the button already set. True when the row changed.
func _set_row(row: ToolFilterCheckRow, now_on: bool) -> bool:
	if row.button_pressed == now_on and row.on == now_on:
		return false
	row.set_pressed_no_signal(now_on)
	row.on = now_on
	return true


static func _place_caption(kind: String) -> String:
	var at: int = ContractBuilderData.PLACE_TYPES.find(kind)
	return PLACE_CAPTIONS[at] if at >= 0 and at < PLACE_CAPTIONS.size() else kind


func _on_primary_toggled(_now_on: bool) -> void:
	if not _loading:
		notify_changed()


#A check takes its share from the remainder first; an uncheck frees it. A check past TOTAL / FLOOR rows is undone.
func _on_sub_toggled(now_on: bool, sub: SubRow) -> void:
	sub.slider.set_value_silent(float(DEFAULT_PERCENT))
	if now_on and _checked_values().size() * ShareBalance.FLOOR > ShareBalance.TOTAL:
		_set_row(sub.row, false)
		_show_percent(sub)
		return
	if now_on:
		_balance(sub)
	_show_percent(sub)
	if not _loading:
		_after_change()


func _on_slider_changed(_v: float, sub: SubRow) -> void:
	if not sub.row.button_pressed:
		sub.slider.set_value_silent(float(DEFAULT_PERCENT))
		_show_percent(sub)
		return
	_balance(sub)
	if not _loading:
		_after_change()


func _on_percent_submitted(_text: String, sub: SubRow) -> void:
	_commit_percent(sub)


#A typed percent on a checked row clamps to 1 to 100 and rebalances; blank or bad text shows the slider value again.
func _commit_percent(sub: SubRow) -> void:
	var typed: String = sub.edit.text.strip_edges()
	if sub.row.button_pressed and typed.is_valid_int():
		sub.slider.set_value_silent(float(clampi(typed.to_int(), PERCENT_MIN, PERCENT_MAX)))
		_balance(sub)
	sub.edit.text = str(int(sub.slider.value))
	if not _loading:
		_after_change()


func _on_deselect_all() -> void:
	var moved: bool = false
	for primary: PrimaryRow in primaries:
		moved = _set_row(primary.row, false) or moved
	if moved:
		notify_changed()


func _on_select_nations() -> void:
	var moved: bool = false
	for primary: PrimaryRow in primaries:
		if primary.kind == NATION_TYPE:
			moved = _set_row(primary.row, true) or moved
	if moved:
		notify_changed()


#The known rows come first in primaries; unknown rows keep their state.
func _on_select_all() -> void:
	var moved: bool = false
	for i: int in range(_known_primary):
		if primaries[i].kind != ISSUER_KIND:
			moved = _set_row(primaries[i].row, true) or moved
	if moved:
		notify_changed()


#One Primary Location row: its check row, the place it names and the place type (or ISSUER_KIND, UNKNOWN_TYPE).
class PrimaryRow:
	var row: ToolFilterCheckRow
	var place: String
	var kind: String

	func _init(check_row: ToolFilterCheckRow, place_name: String, place_kind: String) -> void:
		row = check_row
		place = place_name
		kind = place_kind


#One Sub-Location row: its check row, the area it names, the area type, and its percent slider and edit.
class SubRow:
	var row: ToolFilterCheckRow
	var area: String
	var kind: String
	var slider: ToolPixelSlider
	var edit: LineEdit

	func _init(check_row: ToolFilterCheckRow, area_name: String, area_kind: String, percent_slider: ToolPixelSlider,
			percent_edit: LineEdit) -> void:
		row = check_row
		area = area_name
		kind = area_kind
		slider = percent_slider
		edit = percent_edit
