@tool
class_name ContractModule extends ToolListRow

#One Existing contracts line: level badge | name | difficulty stars | issuer type | contract type. The strip on the
#left takes the Contract Type color and the badge the band of the average level. The children ignore the pointer, so
#a click anywhere presses the row. LevelBadge is not a tool script, so its text and tint are written on its nodes.

const BADGE_SCENE: PackedScene = preload("res://Scenes/GUI/Shared/LevelBadge.tscn")
const TYPE_COLORS: Dictionary = {"Entertain": Color(0.85, 0.6, 0.2), "Escort": Color(0.3, 0.6, 0.9),
	"Help": Color(0.4, 0.75, 0.45)}
const GREY: Color = GuiColors.GRAY
const BADGE_WIDTH: float = 36.0
const ISSUER_WIDTH: float = 48.0
const TYPE_WIDTH: float = 80.0
const GAP: int = 6
const LOW_BAND: float = 4.0
const MID_BAND: float = 8.0
const BAND_COLORS: Array[Color] = [GuiColors.GREEN, GuiColors.ORANGE, GuiColors.RED]
const BADGE_EDGE_DARKEN: float = 0.4
const MISSING_TEXT: String = "-"
const TIP_TEXT: String = "%s\nAverage level %s (max %s)\nAverage difficulty %s (max %s)\nIssuer type %s\nContract type %s"

var summary: Dictionary = {}
var grid: HBoxContainer = null
var badge: PanelContainer = null
var name_label: Label = null
var stars: Stars = null
var issuer_label: Label = null
var type_label: Label = null

#The chip box of the scene, read before any tint replaces it.
var _badge_box: StyleBoxFlat = null


#Mirrors ToolListRow.make_row, then swaps in this script; the swap runs ListRow._init again, which sets the row look.
#Not named make: BevelButton.make(label, ...) holds that name with another signature.
static func make_module() -> ContractModule:
	var row: ToolListRow = ToolListRow.make_row()
	row.set_script(ContractModule)
	return row as ContractModule


#The tint and band of an average level; -1.0 (no level) is grey.
static func band_color(level: float) -> Color:
	if level < 0.0:
		return GREY
	if level < LOW_BAND:
		return BAND_COLORS[0]
	if level < MID_BAND:
		return BAND_COLORS[1]
	return BAND_COLORS[2]


static func type_color(kind_name: String) -> Color:
	return TYPE_COLORS.get(kind_name, GREY) as Color


func _init() -> void:
	super()
	ToolIcons.prime()


func _ready() -> void:
	super()
	_ensure_grid()
	_place_grid()
	GuiNodes.ignore_mouse(grid)
	_apply()


func show_summary(data: Dictionary) -> void:
	summary = data.duplicate()
	_ensure_grid()
	_apply()


func summary_name() -> String:
	return String(summary.get("name", ""))


func _ensure_grid() -> void:
	if grid != null:
		return
	grid = HBoxContainer.new()
	grid.name = "Grid"
	grid.add_theme_constant_override(&"separation", GAP)
	add_child(grid)
	badge = BADGE_SCENE.instantiate() as PanelContainer
	#The badge's XP tip hides itself only when its non-tool script runs; the editor shows it and it swells the badge.
	(badge.get_node(^"Tip") as Control).hide()
	_badge_box = badge.get(&"theme_override_styles/panel") as StyleBoxFlat
	badge.custom_minimum_size = Vector2(BADGE_WIDTH, 0.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(badge)
	name_label = _cell(&"DescriptionLabel", 0.0)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stars = Stars.new()
	stars.star_px = 1
	stars.ramp = Stars.DIFFICULTY
	stars.snap_half = true
	stars.value_tip = false
	stars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(stars)
	issuer_label = _cell(&"CaptionLabel", ISSUER_WIDTH)
	type_label = _cell(&"CaptionLabel", TYPE_WIDTH)
	_place_grid()


func _cell(variation: StringName, width: float) -> Label:
	var label: Label = Label.new()
	label.theme_type_variation = variation
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = width
	grid.add_child(label)
	return label


#The grid starts past the type strip and keeps the row margin on the right.
func _place_grid() -> void:
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.offset_left = content_margin + STRIP_WIDTH + GAP
	grid.offset_right = -content_margin


func _apply() -> void:
	var kind_name: String = String(summary.get("type", ""))
	var level: float = float(summary.get("level", -1.0))
	var difficulty: float = float(summary.get("difficulty", -1.0))
	var issuer: String = String(summary.get("issuer_type", "")).capitalize()
	strip_color = type_color(kind_name)
	name_label.text = summary_name()
	stars.value = maxf(difficulty, 0.0)
	issuer_label.text = issuer
	type_label.text = kind_name
	tooltip_text = TIP_TEXT % [summary_name(), _number(level), _number(float(summary.get("level_max", -1.0))),
		_number(difficulty), _number(float(summary.get("diff_max", -1.0))), issuer, kind_name]
	_show_level(level)


#Setting level refreshes a live badge, which puts back the chip box and the LVL tag, so the tint and the text follow it.
func _show_level(level: float) -> void:
	badge.set(&"level", maxi(roundi(level), 0))
	(badge.get_node(^"Row/Tag") as Control).hide()
	(badge.get_node(^"Row") as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(badge.get_node(^"Row/Number") as Label).text = MISSING_TEXT if level < 0.0 else str(roundi(level))
	var box: StyleBoxFlat = _badge_box.duplicate() as StyleBoxFlat
	var tint: Color = band_color(level)
	box.bg_color = tint
	box.border_color = tint.darkened(BADGE_EDGE_DARKEN)
	badge.add_theme_stylebox_override(&"panel", box)


static func _number(value: float) -> String:
	return MISSING_TEXT if value < 0.0 else "%.1f" % value
