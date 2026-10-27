class_name InvestBevelButton extends BevelButton

#A bevelled button: the body, the bevel bands and a hard ink outline, all painted by the
#core BevelButton so the Invest page shades like every other action button. _init gives the blue
#fill, lo and hover_fill; a panel or a dialog retints one side by setting those and hi.
#The fill covers the built-in text, so the caption rides in a child Label named Caption.

const BAND: float = 3.0
const OUTLINE: float = 3.0
#The caption child of a painted Button.
const CAPTION_NAME: String = "Caption"

@export var caption: String = "":
	set(v):
		caption = v
		_write_caption()

var _caption: Label = null


func _init() -> void:
	fill = GuiColors.BLUE_LO
	lo = GuiColors.EDGE_LO
	hover_fill = GuiColors.BLUE
	hover_move = ButtonFx.HoverMove.NONE
	hover_shade = ButtonFx.HoverShade.PING


func _ready() -> void:
	super()
	#The built-in text is empty here, so the font colour the caption copies stays readable.
	add_theme_color_override(&"font_color", text_color)
	edge = BAND
	outline = OUTLINE
	_caption = caption_label(self)
	if caption == "" and text != "":
		caption = text
	text = ""
	_write_caption()


func caption_text() -> String:
	return caption


func caption_node() -> Label:
	return _caption


func _write_caption() -> void:
	if _caption == null:
		return
	_caption.text = caption


#The Invest body never dims on its own: a panel greys an unusable button through modulate.
func body_color() -> Color:
	return hover_color() if is_hovered() and not disabled else fill


#The button carries no padding: the caption Label fills the whole face.
func _apply_boxes() -> void:
	var box := StyleBoxEmpty.new()
	for state: StringName in STATES:
		add_theme_stylebox_override(state, box)


#Godot paints the built-in text of a Button before the script _draw, so a bevel fill covers it.
#The caption of a painted button therefore rides in a child Label, which paints after the fill.
static func caption_label(host: Button) -> Label:
	var found: Label = host.get_node_or_null(NodePath(CAPTION_NAME)) as Label
	if found != null:
		return found
	var made := Label.new()
	made.name = CAPTION_NAME
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	host.add_child(made)
	made.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	copy_button_font(host, made)
	return made


#The font, the size and the colour the Button carries, written as Label overrides; no text outline.
static func copy_button_font(host: Button, target: Label) -> void:
	var face: Font = host.get_theme_font("font")
	if face != null:
		target.add_theme_font_override("font", face)
	target.add_theme_font_size_override("font_size", host.get_theme_font_size("font_size"))
	target.add_theme_color_override("font_color", host.get_theme_color("font_color"))
