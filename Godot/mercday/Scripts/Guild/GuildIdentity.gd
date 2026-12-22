class_name GuildIdentity

#Who the guild is: its name and its 32 by 32 palette logo.

const SIDE: int = 32
#24 hues with two lightnesses alternating, then 8 greys from white to black.
const PALETTE: Array[Color] = [
	Color("#ee2f2f"), Color("#b64620"), Color("#ee8f2f"), Color("#b69120"), Color("#eeee2f"), Color("#91b620"),
	Color("#8fee2f"), Color("#46b620"), Color("#2fee2f"), Color("#20b646"), Color("#2fee8f"), Color("#20b691"),
	Color("#2feeee"), Color("#2091b6"), Color("#2f8fee"), Color("#2046b6"), Color("#2f2fee"), Color("#4620b6"),
	Color("#8f2fee"), Color("#9120b6"), Color("#ee2fee"), Color("#b62091"), Color("#ee2f8f"), Color("#b62046"),
	Color("#ffffff"), Color("#d8d8d8"), Color("#b0b0b0"), Color("#888888"), Color("#606060"), Color("#404040"),
	Color("#202020"), Color("#000000"),
]

static var guild_name: String = GenConstants.GUILD_NAME
#One palette index per pixel, row by row; empty when no logo is set.
static var logo: PackedByteArray = PackedByteArray()


#Named set_guild_name because a call of set_name on a class name reaches the Resource method of that name.
static func set_guild_name(v: String) -> void:
	guild_name = v


#Takes a full logo or an empty one and keeps a copy; any other size leaves the logo as it is.
static func set_logo(pixels: PackedByteArray) -> void:
	if pixels.is_empty() or pixels.size() == SIDE * SIDE:
		logo = pixels.duplicate()


#The stored logo; null while none is set.
static func texture(scale: int = 1) -> ImageTexture:
	return texture_of(logo, scale)


#The picture of any index array, scale pixels per logo pixel; null unless pixels holds a full logo.
static func texture_of(pixels: PackedByteArray, scale: int = 1) -> ImageTexture:
	if pixels.size() != SIDE * SIDE:
		return null
	var image: Image = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for y: int in SIDE:
		for x: int in SIDE:
			var index: int = pixels[y * SIDE + x]
			image.set_pixel(x, y, PALETTE[index] if index < PALETTE.size() else Color.TRANSPARENT)
	if scale > 1:
		image.resize(SIDE * scale, SIDE * scale, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)


static func to_dict() -> Dictionary:
	return {"guild_name": guild_name, "logo": logo.duplicate()}


static func from_dict(d: Dictionary) -> void:
	guild_name = str(d.get("guild_name", GenConstants.GUILD_NAME))
	logo = PackedByteArray()
	var stored: Variant = d.get("logo", logo)
	if stored is PackedByteArray:
		set_logo(stored)


static func reset() -> void:
	guild_name = GenConstants.GUILD_NAME
	logo = PackedByteArray()
