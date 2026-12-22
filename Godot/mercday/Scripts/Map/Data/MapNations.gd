@tool
class_name MapNations extends RefCounted

#Nation names and rim colours from map-nations.json, plus the 256x1 glow and rim colour textures.
#Index 0 means no nation. Row texel i holds nation id i.

const COUNT := 11
const JSON_PATH := "res://Art/Map/Source/map-nations.json"
const TEX_SIZE := 256
const RIM_DEFAULT := Color("#f2d33d")
const COLOR_BY_SHORT: Dictionary = {
	"Vaernebo": Color("#4fd35a"), "Rossade": Color("#4fd35a"), "Buern": Color("#4fd35a"),
	"Cyfrolaef": Color("#0a0a0a"), "Aerdis": Color("#2fe0cf"), "Aldurstein": Color("#f2b51d"),
	"Copari": Color("#9b4dff"), "Zukei": Color("#ff2fd6"), "Kathaya": Color("#ff3b30"),
	"Miliim": Color("#ff8a1f"), "Suorr": Color("#a7adb8"),
}
const LABEL_OVERRIDES: Dictionary = {"Suorr": Color("#6e7480"), "Cyfrolaef": Color("#b48ae8")}
#Hover rim colours that differ from the nation colour: a near-black rim would paint the lifted cliff faces black.
const RIM_OVERRIDES: Dictionary = {"Cyfrolaef": Color("#6c48d8")}
const WHITE_OUTLINE: PackedStringArray = ["Kathaya", "Aldurstein", "Copari", "Zukei", "Suorr", "Cyfrolaef"]
const GLOW_YELLOW := Color("#ffd95a")
const GLOW_WHITE := Color("#fff6e6")
const GLOW_ORANGE := Color("#ff8c2e")
const GLOW_BY_SHORT: Dictionary = {
	"Kathaya": GLOW_YELLOW, "Zukei": GLOW_YELLOW, "Aerdis": GLOW_YELLOW, "Aldurstein": GLOW_YELLOW,
	"Copari": GLOW_YELLOW, "Miliim": GLOW_YELLOW, "Suorr": GLOW_WHITE,
	"Vaernebo": GLOW_ORANGE, "Rossade": GLOW_ORANGE, "Buern": GLOW_ORANGE,
}
#Nation colour in the prop palette band: hue kept, S clamped to kit p25-p75, V x 0.6 clamped to p25-p50.
const TINT_S := Vector2(0.42, 0.59)
const TINT_V := Vector2(0.43, 0.60)
const TINT_V_MUL := 0.6

static var _names: Dictionary = {}
static var _glow_tex: ImageTexture = null
static var _rim_tex: ImageTexture = null
static var _rects: Dictionary = {}


#Bounding rect in image px of the blocks that carry nation id; islet blocks never match. Rect2() for no blocks.
static func rect_of(id: int) -> Rect2:
	if _rects.is_empty():
		_rects = _scan_rects()
	return _rects.get(id, Rect2())


static func _scan_rects() -> Dictionary:
	var out: Dictionary = {}
	var img: Image = MapData.block_nation()
	if img == null:
		return out
	var w: int = img.get_width()
	var data: PackedByteArray = img.get_data()
	var lo: Dictionary = {}
	var hi: Dictionary = {}
	for y: int in img.get_height():
		var row: PackedByteArray = data.slice(y * w, (y + 1) * w)
		for id: int in range(1, COUNT + 1):
			var x0: int = row.find(id)
			if x0 < 0:
				continue
			var x1: int = row.rfind(id)
			var a: Vector2i = lo.get(id, Vector2i(x0, y))
			var b: Vector2i = hi.get(id, Vector2i(x1, y))
			lo[id] = Vector2i(mini(a.x, x0), mini(a.y, y))
			hi[id] = Vector2i(maxi(b.x, x1), maxi(b.y, y))
	var px: float = float(MapConst.BLOCK_PX)
	for id: int in lo:
		var a: Vector2i = lo[id]
		var size: Vector2i = hi[id] - a + Vector2i.ONE
		out[id] = Rect2(Vector2(a) * px, Vector2(size) * px)
	return out


static func name_of(id: int) -> String:
	_load_names()
	return String(_names.get(id, ""))


static func short_name_of(id: int) -> String:
	var full: String = name_of(id)
	return full.get_slice(" of ", full.count(" of "))


static func rim_color(id: int) -> Color:
	var short: String = short_name_of(id)
	return RIM_OVERRIDES.get(short, COLOR_BY_SHORT.get(short, RIM_DEFAULT))


static func label_color(id: int) -> Color:
	var short: String = short_name_of(id)
	return LABEL_OVERRIDES.get(short, COLOR_BY_SHORT.get(short, MapConst.SETTLEMENT_TINT))


static func prop_tint(c: Color) -> Color:
	return Color.from_hsv(c.h, clampf(c.s, TINT_S.x, TINT_S.y), clampf(c.v * TINT_V_MUL, TINT_V.x, TINT_V.y), c.a)


static func outline_white(id: int) -> bool:
	return WHITE_OUTLINE.has(short_name_of(id))


static func glow_color(id: int) -> Color:
	return GLOW_BY_SHORT.get(short_name_of(id), Color(0.0, 0.0, 0.0, 0.0))


static func glow_texture() -> ImageTexture:
	if _glow_tex == null:
		_glow_tex = _row_texture(glow_color)
		var img: Image = _glow_tex.get_image()
		img.set_pixel(0, 0, GLOW_YELLOW)
		_glow_tex.update(img)
	return _glow_tex


static func rim_texture() -> ImageTexture:
	if _rim_tex == null:
		_rim_tex = _row_texture(rim_color)
	return _rim_tex


static func bind_all() -> void:
	MapUniforms.bind_texture(&"map_nation_glow", glow_texture())
	MapUniforms.bind_texture(&"map_nation_rim", rim_texture())


static func _row_texture(color_of: Callable) -> ImageTexture:
	var img: Image = Image.create_empty(TEX_SIZE, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	for id: int in range(1, COUNT + 1):
		if not name_of(id).is_empty():
			img.set_pixel(id, 0, color_of.call(id))
	return ImageTexture.create_from_image(img)


static func _load_names() -> void:
	if not _names.is_empty():
		return
	var parsed: Variant = MapData.read_json(JSON_PATH)
	if not (parsed is Dictionary):
		return
	for row: Variant in (parsed as Dictionary).get("nations", []):
		var d: Dictionary = row
		_names[int(d.get("id", 0))] = String(d.get("name", ""))
