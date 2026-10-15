@tool
class_name OverviewPage extends BuilderPage

#Page 1: name, level range, merc range, local, type, issuer, difficulty range, unsavory, story, style and special roles.
#The issuer is a check list within the picked issuer type; several names store as one comma list.
#load_draft fills the widgets with _loading set, so only the edits of the user reach notify_changed.

const BUTTON_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolBevelButton.tscn")
const DROPDOWN_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolOptionDropdown.tscn")
const PICKER_SCENE: PackedScene = preload("res://Scenes/Tools/Shared/ToolStarRangePicker.tscn")
const CAPTION_WIDTH: float = 150.0
const ROW_HEIGHT: float = 30.0
const ROW_GAP: int = 10
const ITEM_GAP: int = 8
const FLOW_GAP: int = 6
const TEXT_WIDTH: float = 260.0
const LEVEL_EDIT_WIDTH: float = 56.0
const LEVEL_SLIDER_WIDTH: float = 320.0
const LEVEL_MIN: int = 0
const LEVEL_MAX: int = 240
const LEVEL_DIGITS: int = 3
const MERC_SLIDER_WIDTH: float = 160.0
const MERC_TEXT: String = "%d to %d"
const UNSAVORY_TEXT: String = "%d%%"
const RADIO_SIZE: Vector2 = Vector2(150.0, 30.0)
const SUGGESTION_MAX: int = 8
const SUGGESTION_SIZE: Vector2 = Vector2(0.0, 26.0)
const ADD_SIZE: Vector2 = Vector2(80.0, 30.0)
const ISSUER_LIST_HEIGHT: float = 120.0
const LIST_PANEL_WIDTH: float = 460.0
const LIST_TITLE: String = "Existing contracts"
const LIST_SORT_WIDTH: float = 180.0
const COLUMN_GAP: int = 16
const LIST_BAR_GAP: int = 8
const LEGEND_SWATCH: Vector2 = Vector2(10.0, 10.0)
const SUMMARY_LABELS: Dictionary = {"name": "Name", "level": "Avg Level", "difficulty": "Avg Difficulty",
	"issuer_type": "Issuer Type", "type": "Contract Type"}
const DESC_TEXT: String = "Descending"
const NEW_LABEL: String = "(new contract)"
const NEW_TYPE_TEXT: String = "New type: %s"
const COUNT_TEXT: String = "%d / %d"
const STORY_TEXT: String = "Story contract"
const LOCAL_TEXT: String = "Local (no travel, no respite)"
const ORG_KEY: String = "org"
const ISSUER_KEYS: Array[String] = ["person", "place", "org"]
const ISSUER_TEXTS: Array[String] = ["Person", "Place", "Organization"]
const ISSUER_ICONS: Array[String] = ["person", "house", "building"]
const STYLE_KEYS: Array[String] = ["check", "event", "timeline"]
const STYLE_TEXTS: Array[String] = ["Single check", "Single event", "Multi-event"]
#Every team offers these roles; only Leader has a fixed row, Support is a paired role that is never off.
const FIXED_ROLES: Array[String] = ["Leader", "Support"]
const PAIRED_ROLES: Array[String] = ["Support", "Driver", "Assassin", "Guide", "Escort", "Investigator"]
const ROLE_NAME_WIDTH: float = 90.0
const FIRST_CHAR: int = 32
const LAST_CHAR: int = 126
const QUOTE_CHAR: int = 34
const DIGIT_FIRST: int = 48
const DIGIT_LAST: int = 57

var load_dropdown: ToolOptionDropdown = null
var name_edit: LineEdit = null
var name_count: Label = null
var level_slider: ToolDualSlider = null
var level_min_edit: LineEdit = null
var level_max_edit: LineEdit = null
var merc_slider: ToolDualSlider = null
var merc_label: Label = null
var local_row: ToolFilterCheckRow = null
var type_edit: LineEdit = null
var type_caption: Label = null
var suggestion_box: HFlowContainer = null
var issuer_group: ButtonGroup = null
var issuer_buttons: Array[BevelButton] = []
var issuer_scroll: ScrollContainer = null
var issuer_list: VBoxContainer = null
var issuer_rows: Array[ToolFilterCheckRow] = []
var org_row: HBoxContainer = null
var org_edit: LineEdit = null
var org_add: BevelButton = null
var list_panel: PanelContainer = null
var list_sort: ToolOptionDropdown = null
var list_desc: ToolFilterCheckRow = null
var list_scroll: ScrollContainer = null
var list_box: VBoxContainer = null
var legend: HFlowContainer = null
var list_key: String = "name"
var list_descending: bool = false
var difficulty_picker: ToolStarRangePicker = null
var unsavory_slider: ToolPixelSlider = null
var unsavory_label: Label = null
var story_row: ToolFilterCheckRow = null
var style_group: ButtonGroup = null
var style_buttons: Array[BevelButton] = []
var leader_row: ToolFilterCheckRow = null
#Paired role name to {"req": row, "opt": row}; the two boxes exclude each other.
var role_pairs: Dictionary = {}

var _rows: VBoxContainer = null
var _loading: bool = false
var _name_text: String = ""
var _issuer_type: String = ""
var _issuers: Array[String] = []
var _style: String = ""
var _extra_roles: Array[String] = []
var _type_names: Array[String] = []
var _load_key: StringName = &""
var _pending_row: Dictionary = {}
var _pending_clear: bool = false
#The draft's Min and Max Mercs as loaded; store_draft writes them back, blanks kept, until the slider is moved.
var _merc_loaded: Vector2i = Vector2i.ZERO
var _merc_moved: bool = false
var _pairing: bool = false


func _init() -> void:
	page_title = "Overview"
	summary = "Name, Level Range, Merc Range, Local, Type, Issuer Type, Issuer, Difficulty Range, Unsavory, Story, Style and Special Roles."


func _build() -> void:
	ToolIcons.prime()
	var columns: HBoxContainer = HBoxContainer.new()
	columns.name = "Columns"
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", COLUMN_GAP)
	body.add_child(columns)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	columns.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", ROW_GAP)
	scroll.add_child(_rows)
	_build_list_panel(columns)
	_build_load_row()
	_build_name_row()
	_build_level_row()
	_build_merc_row()
	_build_local_row()
	_build_type_row()
	_build_issuer_rows()
	_build_difficulty_row()
	_build_unsavory_row()
	_build_story_row()
	_build_style_row()
	_build_roles_row()
	load_draft(ContractDraft.new())


func is_complete() -> bool:
	if body == null:
		return false
	var title: String = name_edit.text
	return (title.strip_edges() != "" and ContractDraft.name_length(title) <= ContractDraft.NAME_MAX
		and type_edit.text.strip_edges() != "" and ISSUER_KEYS.has(_issuer_type) and not _issuers.is_empty()
		and STYLE_KEYS.has(_style) and level_slider.low <= level_slider.high and merc_slider.low <= merc_slider.high
		and difficulty_picker.low <= difficulty_picker.high)


func load_draft(draft: ContractDraft) -> void:
	if body == null:
		return
	_loading = true
	_pending_row = {}
	_pending_clear = false
	_type_names = ContractBuilderData.contract_type_names()
	_refresh_load_options(draft.source_name)
	_refresh_list()
	_name_text = draft.contract_name
	name_edit.text = draft.contract_name
	_refresh_count()
	var top: int = draft.level_max if draft.level_max > 0 else LEVEL_MAX
	level_slider.set_range_silent(float(draft.level_min), float(top))
	_show_levels()
	var cfg: ContractConfig = ContractLibrary.config()
	var most: int = draft.merc_max if draft.merc_max > 0 else cfg.default_max_mercs
	var least: int = draft.merc_min if draft.merc_min > 0 else cfg.board_merc_min
	merc_slider.set_range_silent(float(least), float(most))
	_merc_loaded = Vector2i(draft.merc_min, draft.merc_max)
	_merc_moved = int(merc_slider.low) != least or int(merc_slider.high) != most
	_show_mercs()
	local_row.on = draft.local
	type_edit.text = draft.contract_type
	_refresh_type()
	_issuer_type = draft.issuer_type
	_issuers = ContractDraft.issuer_list(draft.issuer)
	for i: int in range(ISSUER_KEYS.size()):
		issuer_buttons[i].set_pressed_no_signal(ISSUER_KEYS[i] == _issuer_type)
	_refresh_issuer()
	if draft.difficulty_min == 0.0 and draft.difficulty_max == 0.0:
		difficulty_picker.set_range(StarRangePicker.MIN_VALUE, StarRangePicker.MAX_VALUE)
	else:
		difficulty_picker.set_range(draft.difficulty_min, draft.difficulty_max)
	unsavory_slider.set_value_silent(float(draft.unsavory))
	_show_unsavory()
	story_row.on = draft.story
	_style = draft.style
	for i: int in range(STYLE_KEYS.size()):
		style_buttons[i].set_pressed_no_signal(STYLE_KEYS[i] == _style)
	_extra_roles = []
	for role: String in draft.roles:
		if role != "Leader" and not PAIRED_ROLES.has(role) and not _extra_roles.has(role):
			_extra_roles.append(role)
	_pairing = true
	for role: String in PAIRED_ROLES:
		var required: bool = draft.required_roles.has(role)
		role_pairs[role]["req"].on = required
		role_pairs[role]["opt"].on = not required and (role == "Support" or draft.roles.has(role))
	_pairing = false
	_loading = false


#A pending Load existing pick replaces or clears the draft and refills the page instead of storing the widgets.
func store_draft(draft: ContractDraft) -> void:
	if body == null:
		return
	if not _pending_row.is_empty() or _pending_clear:
		var row: Dictionary = _pending_row
		var wipe: bool = _pending_clear
		_pending_row = {}
		_pending_clear = false
		if wipe:
			draft.clear()
		else:
			draft.from_row(row)
		load_draft(draft)
		return
	draft.contract_name = name_edit.text
	draft.level_min = int(level_slider.low)
	draft.level_max = int(level_slider.high)
	if _merc_moved:
		draft.merc_min = int(merc_slider.low)
		draft.merc_max = int(merc_slider.high)
	else:
		draft.merc_min = _merc_loaded.x
		draft.merc_max = _merc_loaded.y
	draft.local = local_row.button_pressed
	var kind: String = type_edit.text.strip_edges()
	if kind != draft.contract_type:
		draft.apply_template(ContractBuilderData.template_row(kind))
	draft.contract_type = kind
	draft.issuer_type = _issuer_type
	draft.issuer = ContractDraft.issuer_cell(_issuers)
	draft.difficulty_min = difficulty_picker.low
	draft.difficulty_max = difficulty_picker.high
	draft.unsavory = int(unsavory_slider.value)
	draft.story = story_row.button_pressed
	draft.style = _style
	draft.roles = _picked_roles()
	draft.required_roles = _picked_required()


#Printable ASCII without the double quote: the rule for a contract name, a type and an organization name.
static func clean_text(text: String) -> String:
	return _keep(text, false)


#An organization name also refuses a comma, the separator of the Issuer cell list.
static func org_name_valid(text: String) -> bool:
	return text != "" and clean_text(text) == text and not text.contains(",")


func _build_load_row() -> void:
	var row: HBoxContainer = _row("Load existing")
	load_dropdown = _dropdown(row)
	load_dropdown.option_selected.connect(_on_load_selected)


#Read-only Contracts.tsv rows in a framed panel right of the form: sort and Descending on top, one ContractModule per
#row, and the Contract Type legend under the list. A click on a module loads that contract like the Load pick.
func _build_list_panel(columns: HBoxContainer) -> void:
	list_panel = PanelContainer.new()
	list_panel.name = "ListPanel"
	list_panel.theme_type_variation = &"InsetPanel"
	list_panel.custom_minimum_size = Vector2(LIST_PANEL_WIDTH, 0.0)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(list_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", ITEM_GAP)
	list_panel.add_child(column)
	column.add_child(_label(LIST_TITLE, &"CaptionLabel"))
	var sort_row: HBoxContainer = HBoxContainer.new()
	sort_row.add_theme_constant_override(&"separation", ITEM_GAP)
	column.add_child(sort_row)
	list_sort = _dropdown(sort_row, LIST_SORT_WIDTH)
	var opts: Array[Dictionary] = []
	for key: String in ContractBuilderData.SUMMARY_KEYS:
		opts.append({"key": StringName(key), "label": String(SUMMARY_LABELS[key])})
	list_sort.options = opts
	list_sort.selected = StringName(list_key)
	list_sort.option_selected.connect(_on_list_sort)
	list_desc = ToolFilterCheckRow.make_row(DESC_TEXT, false)
	list_desc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	list_desc.toggled.connect(_on_list_desc)
	sort_row.add_child(list_desc)
	list_scroll = ScrollContainer.new()
	list_scroll.name = "ListScroll"
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(list_scroll)
	var list_pad: MarginContainer = MarginContainer.new()
	list_pad.name = "ListPad"
	list_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_pad.add_theme_constant_override(&"margin_right", LIST_BAR_GAP)
	list_scroll.add_child(list_pad)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override(&"separation", FLOW_GAP)
	list_pad.add_child(list_box)
	legend = HFlowContainer.new()
	legend.add_theme_constant_override(&"h_separation", ITEM_GAP)
	column.add_child(legend)
	for kind: String in ContractModule.TYPE_COLORS:
		legend.add_child(_legend_entry(kind, ContractModule.type_color(kind)))


func _legend_entry(text: String, tint: Color) -> HBoxContainer:
	var entry: HBoxContainer = HBoxContainer.new()
	entry.add_theme_constant_override(&"separation", FLOW_GAP)
	var swatch: ColorRect = ColorRect.new()
	swatch.color = tint
	swatch.custom_minimum_size = LEGEND_SWATCH
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	entry.add_child(swatch)
	entry.add_child(_label(text, &"DescriptionLabel"))
	return entry


#Modules are reused in place, so a re-sort keeps the nodes and only the rows past the summary count are freed.
func _refresh_list() -> void:
	var summaries: Array[Dictionary] = ContractBuilderData.sorted_summaries(list_key, list_descending)
	while list_box.get_child_count() > summaries.size():
		var spare: Node = list_box.get_child(list_box.get_child_count() - 1)
		list_box.remove_child(spare)
		spare.queue_free()
	for i: int in range(summaries.size()):
		var module: ContractModule = null
		if i < list_box.get_child_count():
			module = list_box.get_child(i) as ContractModule
		else:
			module = ContractModule.make_module()
			module.pressed.connect(_on_module_pressed.bind(module))
			list_box.add_child(module)
		module.show_summary(summaries[i])
		module.selected = module.summary_name() != "" and StringName(module.summary_name()) == _load_key


func _build_name_row() -> void:
	var row: HBoxContainer = _row("Name")
	name_edit = _edit(row, TEXT_WIDTH, "Contract name")
	name_edit.text_changed.connect(_on_name_changed)
	name_count = _label("", &"DescriptionLabel")
	name_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_count)


func _build_level_row() -> void:
	var row: HBoxContainer = _row("Level Range")
	level_min_edit = _level_edit(row, true)
	level_slider = ToolDualSlider.make()
	level_slider.min_value = float(LEVEL_MIN)
	level_slider.max_value = float(LEVEL_MAX)
	level_slider.step = 1.0
	level_slider.custom_minimum_size.x = LEVEL_SLIDER_WIDTH
	level_slider.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	level_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_slider.set_range_silent(float(LEVEL_MIN), float(LEVEL_MAX))
	level_slider.range_changed.connect(_on_level_slid)
	row.add_child(level_slider)
	level_max_edit = _level_edit(row, false)


func _build_merc_row() -> void:
	var row: HBoxContainer = _row("Merc Range")
	merc_slider = ToolDualSlider.make()
	merc_slider.min_value = 1.0
	merc_slider.max_value = float(ContractDataValidator.MERC_CAP)
	merc_slider.step = 1.0
	merc_slider.custom_minimum_size.x = MERC_SLIDER_WIDTH
	merc_slider.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	merc_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	merc_slider.set_range_silent(1.0, float(ContractDataValidator.MERC_CAP))
	merc_slider.range_changed.connect(_on_merc_slid)
	row.add_child(merc_slider)
	merc_label = _label("", &"DescriptionLabel")
	merc_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(merc_label)


func _build_local_row() -> void:
	var row: HBoxContainer = _row("Local")
	local_row = ToolFilterCheckRow.make_row(LOCAL_TEXT, false)
	local_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	local_row.toggled.connect(_on_check_toggled)
	row.add_child(local_row)


func _build_type_row() -> void:
	var row: HBoxContainer = _row("Type")
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", FLOW_GAP)
	row.add_child(column)
	type_edit = _edit(column, TEXT_WIDTH, "Search, or name a new type")
	type_edit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	type_edit.text_changed.connect(_on_type_changed)
	type_caption = _label("", &"DescriptionLabel")
	type_caption.visible = false
	column.add_child(type_caption)
	suggestion_box = HFlowContainer.new()
	suggestion_box.add_theme_constant_override(&"h_separation", FLOW_GAP)
	suggestion_box.add_theme_constant_override(&"v_separation", FLOW_GAP)
	column.add_child(suggestion_box)
	for i: int in range(SUGGESTION_MAX):
		var pick: BevelButton = _button("", &"neutral", SUGGESTION_SIZE)
		pick.visible = false
		pick.pressed.connect(_on_suggestion_pressed.bind(pick))
		suggestion_box.add_child(pick)


func _build_issuer_rows() -> void:
	var kinds: HBoxContainer = _row("Issuer Type")
	issuer_group = ButtonGroup.new()
	for i: int in range(ISSUER_KEYS.size()):
		var radio: BevelButton = _radio(kinds, ISSUER_TEXTS[i], issuer_group)
		radio.icon = Icons.tex(ISSUER_ICONS[i])
		radio.toggled.connect(_on_issuer_type_toggled.bind(ISSUER_KEYS[i]))
		issuer_buttons.append(radio)
	var row: HBoxContainer = _row("Issuer")
	issuer_scroll = ScrollContainer.new()
	issuer_scroll.name = "IssuerScroll"
	issuer_scroll.custom_minimum_size = Vector2(TEXT_WIDTH, ISSUER_LIST_HEIGHT)
	issuer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	issuer_scroll.follow_focus = true
	row.add_child(issuer_scroll)
	issuer_list = VBoxContainer.new()
	issuer_list.name = "Rows"
	issuer_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	issuer_scroll.add_child(issuer_list)
	org_row = _row("New organization")
	org_edit = _edit(org_row, TEXT_WIDTH, "Organization name")
	org_edit.text_changed.connect(_on_org_typed)
	org_edit.text_submitted.connect(_on_org_submitted)
	org_add = _button("Add", &"blue", ADD_SIZE)
	org_add.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	org_add.pressed.connect(_on_org_add_pressed)
	org_row.add_child(org_add)
	org_row.visible = false
	_refresh_org_add()


func _build_difficulty_row() -> void:
	var row: HBoxContainer = _row("Difficulty Range")
	difficulty_picker = PICKER_SCENE.instantiate() as ToolStarRangePicker
	difficulty_picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	difficulty_picker.range_changed.connect(_on_difficulty_changed)
	row.add_child(difficulty_picker)


func _build_unsavory_row() -> void:
	var row: HBoxContainer = _row("Unsavory")
	unsavory_slider = ToolPixelSlider.make()
	unsavory_slider.min_value = 0.0
	unsavory_slider.max_value = 100.0
	unsavory_slider.step = 1.0
	unsavory_slider.curve = UnsavoryCurve.new()
	unsavory_slider.custom_minimum_size.x = LEVEL_SLIDER_WIDTH
	unsavory_slider.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	unsavory_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unsavory_slider.value_changed.connect(_on_unsavory_slid)
	row.add_child(unsavory_slider)
	unsavory_label = _label("", &"DescriptionLabel")
	unsavory_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(unsavory_label)
	_show_unsavory()


func _build_story_row() -> void:
	var row: HBoxContainer = _row("Story")
	story_row = ToolFilterCheckRow.make_row(STORY_TEXT, false)
	story_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	story_row.toggled.connect(_on_check_toggled)
	row.add_child(story_row)


func _build_style_row() -> void:
	var row: HBoxContainer = _row("Style")
	style_group = ButtonGroup.new()
	for i: int in range(STYLE_KEYS.size()):
		var radio: BevelButton = _radio(row, STYLE_TEXTS[i], style_group)
		radio.toggled.connect(_on_style_toggled.bind(STYLE_KEYS[i]))
		style_buttons.append(radio)


func _build_roles_row() -> void:
	var row: HBoxContainer = _row("Special Roles")
	var lines: VBoxContainer = VBoxContainer.new()
	row.add_child(lines)
	leader_row = ToolFilterCheckRow.make_row("Leader", true)
	leader_row.disabled = true
	leader_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lines.add_child(leader_row)
	for role: String in PAIRED_ROLES:
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override(&"separation", ITEM_GAP)
		lines.add_child(line)
		var caption: Label = _label(role, &"CaptionLabel")
		caption.custom_minimum_size = Vector2(ROLE_NAME_WIDTH, 0)
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(caption)
		var req: ToolFilterCheckRow = _pair_box(line, "Required", false, role, true)
		var opt: ToolFilterCheckRow = _pair_box(line, "Optional", role == "Support", role, false)
		role_pairs[role] = {"req": req, "opt": opt}


#The handler connects after FilterCheckRow._ready so the row's on already matches when a box is re-checked.
func _pair_box(line: HBoxContainer, text: String, is_on: bool, role: String, required: bool) -> ToolFilterCheckRow:
	var box: ToolFilterCheckRow = ToolFilterCheckRow.make_row(text, is_on)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var handler: Callable = _on_pair_toggled.bind(role, required)
	if box.is_node_ready():
		box.toggled.connect(handler)
	else:
		box.ready.connect(func() -> void: box.toggled.connect(handler), CONNECT_ONE_SHOT)
	line.add_child(box)
	return box


func _row(caption: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", ITEM_GAP)
	_rows.add_child(row)
	var label: Label = _label(caption, &"CaptionLabel")
	label.custom_minimum_size = Vector2(CAPTION_WIDTH, ROW_HEIGHT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(label)
	return row


func _edit(parent: Control, width: float, hint: String) -> LineEdit:
	var edit: LineEdit = LineEdit.new()
	edit.custom_minimum_size = Vector2(width, ROW_HEIGHT)
	edit.placeholder_text = hint
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(edit)
	return edit


func _level_edit(row: HBoxContainer, is_min: bool) -> LineEdit:
	var edit: LineEdit = _edit(row, LEVEL_EDIT_WIDTH, "")
	edit.max_length = LEVEL_DIGITS
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.text_changed.connect(_on_level_typed.bind(edit))
	edit.text_submitted.connect(_on_level_submitted.bind(is_min))
	edit.focus_exited.connect(_commit_level.bind(is_min))
	return edit


func _button(text: String, look: StringName, wanted: Vector2) -> BevelButton:
	var button: BevelButton = BUTTON_SCENE.instantiate() as BevelButton
	button.text = text
	button.kind = look
	button.min_size = wanted
	button.custom_minimum_size = wanted
	return button


func _radio(row: HBoxContainer, text: String, group: ButtonGroup) -> BevelButton:
	var radio: BevelButton = _button(text, &"blue", RADIO_SIZE)
	radio.toggle_mode = true
	radio.button_group = group
	radio.active_kind = &"orange"
	radio.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(radio)
	return radio


#The toggle is widened before the dropdown enters the tree; its scene minimum is 92 px with clipped text.
func _dropdown(row: HBoxContainer, width: float = TEXT_WIDTH) -> ToolOptionDropdown:
	var dropdown: ToolOptionDropdown = DROPDOWN_SCENE.instantiate() as ToolOptionDropdown
	(dropdown.get_node(^"Toggle") as Control).custom_minimum_size = Vector2(width, ROW_HEIGHT)
	dropdown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dropdown)
	return dropdown


func _refresh_load_options(source: String) -> void:
	var opts: Array[Dictionary] = [{"key": &"", "label": NEW_LABEL}]
	var names: Array[String] = ContractBuilderData.contract_names()
	for title: String in names:
		opts.append({"key": StringName(title), "label": title})
	load_dropdown.options = opts
	_load_key = StringName(source) if names.has(source) else &""
	load_dropdown.selected = _load_key


func _refresh_count() -> void:
	name_count.text = COUNT_TEXT % [ContractDraft.name_length(name_edit.text), ContractDraft.NAME_MAX]


func _show_mercs() -> void:
	merc_label.text = MERC_TEXT % [int(merc_slider.low), int(merc_slider.high)]


func _show_levels() -> void:
	level_min_edit.text = str(int(level_slider.low))
	level_max_edit.text = str(int(level_slider.high))


func _refresh_type() -> void:
	var typed: String = type_edit.text.strip_edges()
	var shown: int = 0
	for title: String in _type_names:
		if shown >= SUGGESTION_MAX:
			break
		if typed != "" and title.findn(typed) < 0:
			continue
		var pick: BevelButton = suggestion_box.get_child(shown) as BevelButton
		pick.text = title
		pick.visible = true
		shown += 1
	for i: int in range(shown, SUGGESTION_MAX):
		(suggestion_box.get_child(i) as BevelButton).visible = false
	var fresh: bool = typed != "" and not ContractBuilderData.type_exists(typed)
	type_caption.text = NEW_TYPE_TEXT % typed if fresh else ""
	type_caption.visible = fresh


#The options of the issuer type, plus each picked name the list lacks (a loaded or added name).
func _refresh_issuer() -> void:
	var names: Array[String] = ContractBuilderData.issuer_options(_issuer_type)
	for title: String in _issuers:
		if not names.has(title):
			names.append(title)
	for child: Node in issuer_list.get_children():
		issuer_list.remove_child(child)
		child.queue_free()
	issuer_rows.clear()
	for title: String in names:
		var check: ToolFilterCheckRow = ToolFilterCheckRow.make_row(title, _issuers.has(title))
		issuer_list.add_child(check)
		issuer_rows.append(check)
		#Connected after add_child: FilterCheckRow._ready sets button_pressed and emits toggled.
		check.toggled.connect(_on_issuer_toggled.bind(title))
	org_row.visible = _issuer_type == ORG_KEY
	_refresh_org_add()


func _refresh_org_add() -> void:
	org_add.disabled = not org_name_valid(org_edit.text.strip_edges())


#Paired roles with a box on, in PAIRED_ROLES order; Support only when required, since optional Support is implied.
func _picked_roles() -> Array[String]:
	var out: Array[String] = []
	for role: String in PAIRED_ROLES:
		var required: bool = role_pairs[role]["req"].button_pressed
		if required or (role != "Support" and role_pairs[role]["opt"].button_pressed):
			out.append(role)
	out.append_array(_extra_roles)
	return out


func _picked_required() -> Array[String]:
	var out: Array[String] = []
	for role: String in PAIRED_ROLES:
		if role_pairs[role]["req"].button_pressed:
			out.append(role)
	return out


#Drops the characters the rule refuses and keeps the caret after the same typed character.
func _filter_edit(edit: LineEdit, new_text: String, digits_only: bool) -> String:
	var kept: String = _keep(new_text, digits_only)
	if kept == new_text:
		return new_text
	var caret: int = edit.caret_column
	var before: String = new_text.left(caret)
	edit.text = kept
	edit.caret_column = caret - (before.length() - _keep(before, digits_only).length())
	return kept


static func _keep(text: String, digits_only: bool) -> String:
	var out: String = ""
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		var ok: bool = code >= DIGIT_FIRST and code <= DIGIT_LAST
		if not digits_only:
			ok = code >= FIRST_CHAR and code <= LAST_CHAR and code != QUOTE_CHAR
		if ok:
			out += text[i]
	return out


static func _common_head(a: String, b: String) -> int:
	var count: int = 0
	var most: int = mini(a.length(), b.length())
	while count < most and a.unicode_at(count) == b.unicode_at(count):
		count += 1
	return count


static func _common_tail(a: String, b: String, head: int) -> int:
	var count: int = 0
	var most: int = mini(a.length(), b.length()) - head
	while count < most and a.unicode_at(a.length() - 1 - count) == b.unicode_at(b.length() - 1 - count):
		count += 1
	return count


func _on_list_sort(key: StringName) -> void:
	list_key = String(key)
	_refresh_list()


func _on_list_desc(now_on: bool) -> void:
	list_descending = now_on
	_refresh_list()


#Picks the module's contract in the Load dropdown, which runs _on_load_selected; a name the sheet cannot load keeps
#the current pick and frame.
func _on_module_pressed(module: ContractModule) -> void:
	if _loading or module.summary_name() == "":
		return
	load_dropdown.select(StringName(module.summary_name()), true)
	var picked: StringName = _load_key if _pending_row.is_empty() else StringName(module.summary_name())
	for child: Node in list_box.get_children():
		var other: ContractModule = child as ContractModule
		other.selected = other.summary_name() != "" and StringName(other.summary_name()) == picked


func _on_load_selected(key: StringName) -> void:
	if _loading:
		return
	var title: String = String(key)
	if title == "":
		_pending_row = {}
		_pending_clear = true
		notify_changed()
		return
	var row: Dictionary = ContractBuilderData.contract_row(title)
	if row.is_empty():
		load_dropdown.selected = _load_key
		return
	_pending_row = row
	_pending_clear = false
	notify_changed()


#An edit that pushes name_length past NAME_MAX loses the end of the inserted text, or is undone when that
#is not enough; a loaded name already over the limit can still shrink.
func _on_name_changed(new_text: String) -> void:
	var text: String = _filter_edit(name_edit, new_text, false)
	var old: String = _name_text
	var limit: int = maxi(ContractDraft.NAME_MAX, ContractDraft.name_length(old))
	if ContractDraft.name_length(text) > limit:
		var head: int = _common_head(text, old)
		var tail: int = _common_tail(text, old, head)
		var front: String = text.left(head)
		var back: String = text.substr(text.length() - tail)
		var added: String = text.substr(head, text.length() - head - tail)
		while added != "" and ContractDraft.name_length(front + added + back) > limit:
			added = added.left(-1)
		var caret: int = head + added.length()
		text = front + added + back
		if ContractDraft.name_length(text) > limit:
			text = old
			caret = old.length() - tail
		name_edit.text = text
		name_edit.caret_column = caret
	if text == old:
		return
	_name_text = text
	_refresh_count()
	if not _loading:
		notify_changed()


func _on_level_slid(_low: float, _high: float) -> void:
	_show_levels()
	if not _loading:
		notify_changed()


func _on_merc_slid(_low: float, _high: float) -> void:
	_show_mercs()
	if not _loading:
		_merc_moved = true
		notify_changed()


func _on_level_typed(new_text: String, edit: LineEdit) -> void:
	_filter_edit(edit, new_text, true)


func _on_level_submitted(_text: String, is_min: bool) -> void:
	_commit_level(is_min)


#A typed end is clamped to 0 to 240 and to the other end, so min <= max always holds.
func _commit_level(is_min: bool) -> void:
	var low: float = level_slider.low
	var high: float = level_slider.high
	var typed: String = (level_min_edit if is_min else level_max_edit).text.strip_edges()
	if typed.is_valid_int():
		if is_min:
			level_slider.low = float(clampi(typed.to_int(), LEVEL_MIN, int(high)))
		else:
			level_slider.high = float(clampi(typed.to_int(), int(low), LEVEL_MAX))
	_show_levels()
	if not _loading and (level_slider.low != low or level_slider.high != high):
		notify_changed()


func _on_type_changed(new_text: String) -> void:
	_filter_edit(type_edit, new_text, false)
	_refresh_type()
	if not _loading:
		notify_changed()


func _on_suggestion_pressed(pick: BevelButton) -> void:
	type_edit.text = pick.text
	type_edit.caret_column = pick.text.length()
	_on_type_changed(pick.text)


func _on_issuer_type_toggled(on_now: bool, key: String) -> void:
	if _loading or not on_now:
		return
	if key != _issuer_type:
		_issuers.clear()
	_issuer_type = key
	_refresh_issuer()
	notify_changed()


func _on_issuer_toggled(on_now: bool, title: String) -> void:
	if _loading:
		return
	if on_now and not _issuers.has(title):
		_issuers.append(title)
	elif not on_now:
		_issuers.erase(title)
	var ordered: Array[String] = []
	for check: ToolFilterCheckRow in issuer_rows:
		if _issuers.has(check.label):
			ordered.append(check.label)
	_issuers = ordered
	notify_changed()


func _on_org_typed(_new_text: String) -> void:
	_refresh_org_add()


func _on_org_submitted(_text: String) -> void:
	_on_org_add_pressed()


func _on_org_add_pressed() -> void:
	var title: String = org_edit.text.strip_edges()
	if _issuer_type != ORG_KEY or not org_name_valid(title):
		return
	if not _issuers.has(title):
		_issuers.append(title)
	org_edit.text = ""
	_refresh_issuer()
	if not _loading:
		notify_changed()


func _show_unsavory() -> void:
	unsavory_label.text = UNSAVORY_TEXT % int(unsavory_slider.value)


func _on_unsavory_slid(_value: float) -> void:
	_show_unsavory()
	if not _loading:
		notify_changed()


func _on_difficulty_changed(_low: float, _high: float) -> void:
	if not _loading:
		notify_changed()


func _on_style_toggled(on_now: bool, key: String) -> void:
	if _loading or not on_now:
		return
	_style = key
	notify_changed()


func _on_check_toggled(_on_now: bool) -> void:
	if not _loading:
		notify_changed()


#Turning one box on turns its partner off; Support keeps exactly one box on, the other roles may have neither.
func _on_pair_toggled(now_on: bool, role: String, required: bool) -> void:
	if _pairing:
		return
	var box: ToolFilterCheckRow = role_pairs[role]["req" if required else "opt"]
	var partner: ToolFilterCheckRow = role_pairs[role]["opt" if required else "req"]
	_pairing = true
	if now_on:
		partner.on = false
	elif role == "Support" and not partner.button_pressed:
		box.on = true
	_pairing = false
	_on_check_toggled(now_on)
