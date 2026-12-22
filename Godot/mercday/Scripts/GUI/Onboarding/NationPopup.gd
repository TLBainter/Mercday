class_name NationPopup extends PanelContainer
#Nation card beside the pointer: the name in the nation colour between the cycle arrows, centred difficulty stars, the
#description and flag groups of its nat_ sheet row and a centred Confirm button. A nation where no guild may be founded
#shows the sys_nobuild line instead of stars and Confirm.

signal picked(nation: int)
signal step_requested(dir: int)

const STYLE: StyleBox = preload("res://Resources/GUI/Theme/Styles/tree_dialog.tres")
const ICON_BOX: StyleBox = preload("res://Resources/GUI/Theme/Styles/dark_box_compact.tres")
const HEAD_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/SectionHead.tscn")
const ROW_PREFIX: String = "nat_"
const NOBUILD_ROW: StringName = &"sys_nobuild"
const TIP_PREFIX: String = "sys_flag_"
const GROUP_ORDER: Array[String] = ["ban", "allow"]
const GROUP_WORDS: Dictionary = {"allow": "Allowed", "ban": "Banned"}
const FLAG_ICONS: Dictionary = {"tech": "promo_methods", "train": "g_station"}
const NAME_SIZE: int = 14
const BODY_SIZE: int = 12
const ICON_SCALE: int = 2
const ICON_GAP: int = 4
const SQUARE_SIDE: float = 40.0
const SQUARE_PAD: float = 4.0
const CONTENT_PAD: float = 12.0

@export var name_path: NodePath
@export var stars_path: NodePath
@export var desc_path: NodePath
@export var groups_path: NodePath
@export var nobuild_path: NodePath
@export var confirm_path: NodePath
@export var prev_path: NodePath
@export var next_path: NodePath

var _nation: int = 0
var _name: Label = null
var _stars: Stars = null
var _desc: Label = null
var _groups: VBoxContainer = null
var _nobuild: Label = null
var _confirm: Button = null
var _prev: Button = null
var _next: Button = null
var _square_style: StyleBox = null


func _ready() -> void:
	var style: StyleBox = STYLE.duplicate()
	style.set_content_margin_all(CONTENT_PAD)
	add_theme_stylebox_override("panel", style)
	_square_style = ICON_BOX.duplicate()
	_square_style.set_content_margin_all(SQUARE_PAD)
	_name = get_node(name_path) as Label
	_stars = get_node(stars_path) as Stars
	_desc = get_node(desc_path) as Label
	_groups = get_node(groups_path) as VBoxContainer
	_nobuild = get_node(nobuild_path) as Label
	_confirm = get_node(confirm_path) as Button
	_prev = get_node(prev_path) as Button
	_next = get_node(next_path) as Button
	GuiStyle.paint(_name, GuiStyle.SILK_BOLD, NAME_SIZE, GuiColors.CREAM)
	GuiStyle.paint(_desc, GuiStyle.BODY, BODY_SIZE, GuiColors.CREAM)
	GuiStyle.paint(_nobuild, GuiStyle.BODY, BODY_SIZE, GuiColors.AMBER)
	_confirm.custom_minimum_size = ConfirmDialog.BUTTON_SIZE
	_confirm.pressed.connect(_on_confirm)
	_prev.pressed.connect(func() -> void: step_requested.emit(-1))
	_next.pressed.connect(func() -> void: step_requested.emit(1))
	set_cycling(false)
	resized.connect(func() -> void: GuildHallPopup.keep_in_band(self))
	hide()


func _exit_tree() -> void:
	GuiFrameStack.remove(self)


#Opens on nation beside the pointer at, kept inside the popup band.
func open_for(nation: int, at: Vector2) -> void:
	if nation <= 0:
		return
	_nation = nation
	_fill()
	show()
	reset_size()
	global_position = at + Vector2(GuildHallPopup.POINTER_GAP, -GuildHallPopup.POINTER_GAP)
	GuildHallPopup.keep_in_band(self)
	GuiFrameStack.push(self)


func close() -> void:
	_nation = 0
	hide()
	GuiFrameStack.remove(self)


func is_open() -> bool:
	return visible


func nation() -> int:
	return _nation


#Shows the previous and next arrows beside the name.
func set_cycling(on: bool) -> void:
	_prev.visible = on
	_next.visible = on


func confirm_button() -> Button:
	return _confirm


func step_button(dir: int) -> Button:
	return _next if dir > 0 else _prev


func _unhandled_input(event: InputEvent) -> void:
	if GuiFrameStack.consume_escape(self, event):
		close()


#A left press outside the box closes it and is not accepted, so the click still reaches the map.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not get_global_rect().has_point(click.position):
		close()


func _on_confirm() -> void:
	var n: int = _nation
	close()
	picked.emit(n)


func _fill() -> void:
	var row: StringName = StringName(ROW_PREFIX + str(_nation))
	var parts: PackedStringArray = EventBook.text(row).split("|", true, 1)
	_name.text = parts[0] if parts[0] != "" else MapNations.name_of(_nation)
	_name.add_theme_color_override("font_color", MapNations.label_color(_nation))
	_desc.text = description(parts[1] if parts.size() > 1 else "")
	_desc.visible = _desc.text != ""
	var legal: bool = GuildSites.is_legal(_nation)
	_stars.value = float(GuildSites.difficulty(_nation))
	_stars.visible = legal
	_confirm.visible = legal
	_nobuild.text = EventBook.text(NOBUILD_ROW)
	_nobuild.visible = not legal
	_fill_groups(String(EventBook.data(row).get("flags", "")))


#The description cell, empty while it still holds a {placeholder} token.
static func description(cell: String) -> String:
	var text: String = cell.strip_edges()
	return "" if text.begins_with("{") and text.ends_with("}") else text


#One group per flag kind, banned first: a heading, then a row of boxed icons named by tooltips; a token with no atlas
#icon shows its word in the box.
func _fill_groups(cell: String) -> void:
	for child: Node in _groups.get_children():
		_groups.remove_child(child)
		child.queue_free()
	var by_kind: Dictionary = {}
	for token: String in cell.split(",", false):
		var pair: PackedStringArray = token.strip_edges().split(":", true, 1)
		if pair.size() < 2 or not GROUP_WORDS.has(pair[0]):
			continue
		if not by_kind.has(pair[0]):
			by_kind[pair[0]] = []
		(by_kind[pair[0]] as Array).append(pair[1])
	for kind: String in GROUP_ORDER:
		if not by_kind.has(kind):
			continue
		var head: SectionHead = HEAD_SCENE.instantiate() as SectionHead
		head.caption = String(GROUP_WORDS[kind])
		_groups.add_child(head)
		var line: HFlowContainer = HFlowContainer.new()
		line.alignment = FlowContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("h_separation", ICON_GAP)
		line.add_theme_constant_override("v_separation", ICON_GAP)
		for token: String in by_kind[kind] as Array:
			line.add_child(_flag_box(token))
		_groups.add_child(line)
	_groups.visible = _groups.get_child_count() > 0


#A square box at least SQUARE_SIDE wide with the token's icon, or its word, at the centre.
func _flag_box(token: String) -> PanelContainer:
	var box: PanelContainer = PanelContainer.new()
	box.add_theme_stylebox_override("panel", _square_style)
	box.tooltip_text = flag_tip(token)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var centre: CenterContainer = CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(centre)
	var id: String = flag_icon(token)
	if id != "":
		var icon: IconRect = IconRect.new()
		icon.set_id(id, ICON_SCALE)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		centre.add_child(icon)
	else:
		centre.add_child(_body_label(token.capitalize()))
	var need: Vector2 = centre.get_combined_minimum_size() + _square_style.get_minimum_size()
	box.custom_minimum_size = Vector2.ONE * maxf(SQUARE_SIDE, maxf(need.x, need.y))
	return box


#The atlas id drawn for a flag token: its mapped icon or the token itself; empty when the atlas holds neither.
static func flag_icon(token: String) -> String:
	return Icons.pick(String(FLAG_ICONS.get(token, token)), "")


#The tooltip of a flag token: its sys_flag_ sheet row when one exists, else the token as a word.
static func flag_tip(token: String) -> String:
	var tip: String = EventBook.text(StringName(TIP_PREFIX + token))
	return tip if tip != "" else token.capitalize()


func _body_label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GuiStyle.paint(label, GuiStyle.BODY, BODY_SIZE, GuiColors.CREAM)
	return label
