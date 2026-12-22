class_name LogoReveal extends HBoxContainer

#The finished logo at seven pixels per logo pixel inside two frames, beside the guild name.

const LOGO_SCALE: int = 7
const INNER_PX: int = 4
const OUTER_PX: int = 8
const NAME_SIZE: int = 24

@export var outer_path: NodePath
@export var inner_path: NodePath
@export var logo_path: NodePath
@export var name_path: NodePath


func _ready() -> void:
	(get_node(outer_path) as Control).add_theme_stylebox_override("panel",
		GuiStyle.flat(GuiColors.CLEAR, OUTER_PX, GuiColors.ORANGE, float(OUTER_PX)))
	(get_node(inner_path) as Control).add_theme_stylebox_override("panel",
		GuiStyle.flat(GuiColors.INK, INNER_PX, GuiColors.INK, float(INNER_PX)))
	(get_node(logo_path) as Control).custom_minimum_size = Vector2.ONE * float(GuildIdentity.SIDE * LOGO_SCALE)
	GuiStyle.paint(get_node(name_path) as Control, GuiStyle.SILK_BOLD, NAME_SIZE, GuiColors.CREAM)


#A pixel array that is not a full logo leaves the frame empty.
func set_identity(guild_name: String, pixels: PackedByteArray) -> void:
	(get_node(name_path) as Label).text = guild_name
	(get_node(logo_path) as TextureRect).texture = GuildIdentity.texture_of(pixels, LOGO_SCALE)
