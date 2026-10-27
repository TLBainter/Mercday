@tool
class_name MapLabelStyle extends RefCounted

#Fonts, sizes, colours, outlines and pin chips of the map labels; hover eases size, chip border and nation colour.

const WATER_COLOR: Color = Color("#9cc6ef")
const LAND_COLOR: Color = Color("#f3ead7")
const LEAD_COLOR: Color = Color("#e8d9b8")
const OUTLINE_COLOR: Color = Color("#0a0f1c")
const CHIP: Color = Color("#0e1628")
const ORANGE: Color = Color("#f28c28")
const ICON_COLOR: Dictionary = {"capital": Color("#f2d33d"), "city": LAND_COLOR, "poi": WATER_COLOR,
	"volcano": Color("#ff7a1a")}
const ICON_ID: Dictionary = {"capital": "map_capital", "city": "map_city", "poi": "map_poi", "volcano": "map_poi",
	"station": "map_station"}
const OUTLINE_WHITE: Color = Color.WHITE
const OUTLINE_SIZE: int = 1
const CHIP_BORDER: int = 2
const CHIP_PAD: Vector2 = Vector2(4.0, 3.0)
const WATER_CATEGORIES: PackedStringArray = [
	"sea", "bay", "bight", "channel", "cove", "fjord", "gulf", "lake", "river", "strait", "waterway",
]


static func is_water(tier: int, category: String) -> bool:
	return tier == MapLabelSet.Tier.WATER or WATER_CATEGORIES.has(category)


static func font_size(tier: int, category: String, hovered: bool) -> int:
	match tier:
		MapLabelSet.Tier.NATION:
			return MapConst.LABEL_TITLE + (MapConst.LABEL_TITLE_HOVER_ADD if hovered else 0)
		MapLabelSet.Tier.REGION:
			var base: int = MapConst.LABEL_REGION_OTHER
			if category == "sea":
				base = MapConst.LABEL_REGION_SEA
			elif category == "river":
				base = MapConst.LABEL_REGION_RIVER
			return base + (MapConst.LABEL_REGION_HOVER_ADD if hovered else 0)
	return MapConst.LABEL_POI_HOVER if hovered else MapConst.LABEL_POI


#Rest colour of the text; pinned names are pure white. A hovered nation eases toward hover_color.
static func color(tier: int, category: String) -> Color:
	if is_pinned(tier):
		return Color.WHITE
	return WATER_COLOR if is_water(tier, category) else LAND_COLOR


static func hover_color(rest: Color, nation: int, t: float) -> Color:
	return rest.lerp(MapNations.label_color(nation), t)


#A hovered nation whose colour reads poorly on dark ink eases its outline to white.
static func outline(nation: int, t: float) -> Color:
	return OUTLINE_COLOR.lerp(OUTLINE_WHITE, t) if MapNations.outline_white(nation) else OUTLINE_COLOR


#Atlas icon id of a pin: a station or volcano type wins over the category; anything unlisted is a point of interest.
static func icon_id_for(typ: String, cat: String) -> String:
	var key: String = typ if typ == "station" or typ == "volcano" else cat
	return String(ICON_ID.get(key, ICON_ID["poi"]))


#Type colour of a pin's ring and chip border at rest; a volcano keeps its own colour, anything unlisted is a POI.
static func pin_color(typ: String, cat: String) -> Color:
	var key: String = "volcano" if typ == "volcano" else cat
	return ICON_COLOR.get(key, ICON_COLOR["poi"]) as Color


static func is_pinned(tier: int) -> bool:
	return tier == MapLabelSet.Tier.CAPITAL or tier == MapLabelSet.Tier.CITY or tier == MapLabelSet.Tier.POI


static func font_for(tier: int) -> FontVariation:
	return GuiStyle.SILK_BOLD if tier == MapLabelSet.Tier.NATION else GuiStyle.SILK


#The chip behind a pinned name: CHIP fill, a 2 px border and padding, so the Label's own size holds it.
static func new_chip() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = CHIP
	box.set_border_width_all(CHIP_BORDER)
	box.content_margin_left = CHIP_PAD.x
	box.content_margin_right = CHIP_PAD.x
	box.content_margin_top = CHIP_PAD.y
	box.content_margin_bottom = CHIP_PAD.y
	return box


#t is the eased hover amount 0..1; the size lerps by it (rounded), a pinned chip border eases to ORANGE and a nation
#eases to its label colour and outline.
#chip is the slot's own box, reused across calls; a pinned record without one gets a new box.
static func apply(label: Label, set: MapLabelSet, i: int, t: float, chip: StyleBoxFlat = null) -> void:
	var tier: int = set.tiers[i]
	var category: String = set.categories[i]
	var text: String = set.texts[i]
	label.text = text.to_upper() if tier == MapLabelSet.Tier.NATION else text
	var size: int = roundi(lerpf(font_size(tier, category, false), font_size(tier, category, true), t))
	var box: StyleBoxFlat = null
	if is_pinned(tier):
		box = chip if chip != null else new_chip()
		box.border_color = pin_color(set.types[i], category).lerp(ORANGE, t)
	var tint: Color = color(tier, category)
	var ring: Color = OUTLINE_COLOR
	if tier == MapLabelSet.Tier.NATION:
		tint = hover_color(tint, set.nations[i], t)
		ring = outline(set.nations[i], t)
	_paint(label, font_for(tier), size, tint, ring, box)


#The small first line of a nation label, in the same label pool; it eases with the title.
static func apply_lead(label: Label, set: MapLabelSet, i: int, t: float) -> void:
	label.text = set.leads[i].strip_edges()
	var size: int = roundi(lerpf(MapConst.LABEL_LEAD, MapConst.LABEL_LEAD + MapConst.LABEL_LEAD_HOVER_ADD, t))
	var nation: int = set.nations[i]
	_paint(label, GuiStyle.SILK, size, hover_color(LEAD_COLOR, nation, t), outline(nation, t), null)


#No drop shadow; the 1 px outline, whose outer edge map_label_halo.gdshader inks. Chip null clears a reused slot's box.
static func _paint(label: Label, font: Font, size: int, tint: Color, ring: Color, chip: StyleBoxFlat) -> void:
	GuiStyle.paint(label, font, size, tint)
	label.add_theme_color_override("font_outline_color", ring)
	label.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	label.add_theme_constant_override("shadow_outline_size", 0)
	if chip != null:
		label.add_theme_stylebox_override("normal", chip)
	elif label.has_theme_stylebox_override("normal"):
		label.remove_theme_stylebox_override("normal")
