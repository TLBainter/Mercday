@tool
class_name MapLabelStyle extends RefCounted

#Fonts, sizes, colours, outlines and pin chips of the map labels; hover eases size, chip border, city and nation colour.
#The map draws Silkscreen from its own MSDF imports, so a Label scaled by a fraction of a font step stays sharp.

const FONT: FontFile = preload("res://Art/Map/Fonts/SilkscreenMap-Regular.ttf")
const FONT_BOLD: FontFile = preload("res://Art/Map/Fonts/SilkscreenMap-Bold.ttf")
const WATER_COLOR: Color = Color("#9cc6ef")
const LAND_COLOR: Color = Color("#f3ead7")
const LEAD_COLOR: Color = Color("#e8d9b8")
const OUTLINE_COLOR: Color = Color("#0a0f1c")
const CHIP: Color = Color("#0e1628")
const ORANGE: Color = Color("#f28c28")
const GUILD_CATEGORY: String = "guild"
const ICON_COLOR: Dictionary = {"capital": Color("#f2d33d"), "poi": WATER_COLOR, "volcano": Color("#ff7a1a"),
	GUILD_CATEGORY: Color("#f2d33d")}
const ICON_ID: Dictionary = {"capital": "map_capital", "city": "map_city", "poi": "map_poi", "volcano": "map_poi",
	"station": "map_station", GUILD_CATEGORY: "g_main"}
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


#Rest colour of the text; a city is its nation colour mixed with white, other pinned names are pure white.
#A hovered nation eases toward hover_color, a hovered city toward city_color at t 1.
static func color(tier: int, category: String, nation: int = 0) -> Color:
	if tier == MapLabelSet.Tier.CITY:
		return city_color(nation, 0.0)
	if is_pinned(tier):
		return Color.WHITE
	return WATER_COLOR if is_water(tier, category) else LAND_COLOR


#City text at hover amount t: the nation colour mixed with LABEL_CITY_REST_WHITE white at rest, easing to
#LABEL_CITY_HOVER_WHITE.
static func city_color(nation: int, t: float) -> Color:
	var white: float = lerpf(MapConst.LABEL_CITY_REST_WHITE, MapConst.LABEL_CITY_HOVER_WHITE, t)
	return MapNations.label_color(nation).lerp(Color.WHITE, white)


static func hover_color(rest: Color, nation: int, t: float) -> Color:
	return rest.lerp(MapNations.label_color(nation), t)


#A hovered nation whose colour reads poorly on dark ink eases its outline to white.
static func outline(nation: int, t: float) -> Color:
	return OUTLINE_COLOR.lerp(OUTLINE_WHITE, t) if MapNations.outline_white(nation) else OUTLINE_COLOR


#Atlas icon id of a pin: a station or volcano type wins over the category; anything unlisted is a point of interest.
static func icon_id_for(typ: String, cat: String) -> String:
	var key: String = typ if typ == "station" or typ == "volcano" else cat
	return String(ICON_ID.get(key, ICON_ID["poi"]))


#Type colour of a capital or POI pin; a volcano keeps its own colour, anything unlisted is a POI. pin_tint builds on it.
static func pin_color(typ: String, cat: String) -> Color:
	var key: String = "volcano" if typ == "volcano" else cat
	return ICON_COLOR.get(key, ICON_COLOR["poi"]) as Color


#Colour of record i's pin dot, badge ring, icon and chip border at hover amount t: a city takes its text colour,
#any other pin eases from its type colour to ORANGE.
static func pin_tint(label_set: MapLabelSet, i: int, t: float) -> Color:
	if label_set.tiers[i] == MapLabelSet.Tier.CITY:
		return city_color(label_set.nations[i], t)
	return pin_color(label_set.types[i], label_set.categories[i]).lerp(ORANGE, t)


#Colour of record i's pin icon: the guild hall's icon stays white inside its coloured ring, any other icon takes the ring.
static func icon_tint(label_set: MapLabelSet, i: int, ring: Color) -> Color:
	if label_set.categories[i] == GUILD_CATEGORY:
		return Color.WHITE
	return Color(ring, 1.0)


static func is_pinned(tier: int) -> bool:
	return tier == MapLabelSet.Tier.CAPITAL or tier == MapLabelSet.Tier.CITY or tier == MapLabelSet.Tier.POI


static func font_for(tier: int) -> FontFile:
	return FONT_BOLD if tier == MapLabelSet.Tier.NATION else FONT


#Rest and fully hovered font size of record i's title line, or of its lead line when lead.
static func sizes(label_set: MapLabelSet, i: int, lead: bool) -> Vector2i:
	if lead:
		return Vector2i(MapConst.LABEL_LEAD, MapConst.LABEL_LEAD + MapConst.LABEL_LEAD_HOVER_ADD)
	return Vector2i(font_size(label_set.tiers[i], label_set.categories[i], false),
		font_size(label_set.tiers[i], label_set.categories[i], true))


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


#Exact font size of a label at hover size lerp t and drawn factor k (drawn scale times text px per canvas px).
static func exact_size(rest: int, hot: int, t: float, k: float) -> float:
	return lerpf(rest, hot, t) * k


#Whole font size a label is styled at: the exact size rounded.
static func font_step(rest: int, hot: int, t: float, k: float) -> int:
	return maxi(1, roundi(exact_size(rest, hot, t, k)))


#Label scale that draws a label styled at its whole font step at the exact size.
static func step_scale(rest: int, hot: int, t: float, k: float) -> Vector2:
	return Vector2.ONE * (exact_size(rest, hot, t, k) / font_step(rest, hot, t, k))


#t is the eased hover amount 0..1; the size lerps by it, a pinned chip border follows pin_tint (a city's border
#matches its text), a city's text whitens and a nation eases to its label colour and outline. k sizes the font: a
#whole step plus the Label scale for the fraction left over. ws (text px per canvas px) and the drawn size factor set
#the outline, chip border and padding.
#chip is the slot's own box, reused across calls; a pinned record without one gets a new box.
static func apply(label: Label, label_set: MapLabelSet, i: int, t: float, chip: StyleBoxFlat = null, k: float = 1.0,
		ws: float = 1.0) -> void:
	var tier: int = label_set.tiers[i]
	var category: String = label_set.categories[i]
	var text: String = label_set.texts[i]
	label.text = text.to_upper() if tier == MapLabelSet.Tier.NATION else text
	var pair: Vector2i = sizes(label_set, i, false)
	var sc: Vector2 = step_scale(pair.x, pair.y, t, k)
	var w: Vector4i = line_widths(pair.x, pair.y, t, k, ws)
	var box: StyleBoxFlat = null
	if is_pinned(tier):
		box = chip if chip != null else new_chip()
		box.border_color = pin_tint(label_set, i, t)
		box.set_border_width_all(w.x)
		box.content_margin_left = w.y
		box.content_margin_right = w.y
		box.content_margin_top = w.z
		box.content_margin_bottom = w.z
	var tint: Color = color(tier, category, label_set.nations[i])
	var ring: Color = OUTLINE_COLOR
	if tier == MapLabelSet.Tier.CITY:
		tint = city_color(label_set.nations[i], t)
	elif tier == MapLabelSet.Tier.NATION:
		tint = hover_color(tint, label_set.nations[i], t)
		ring = outline(label_set.nations[i], t)
	_paint(label, font_for(tier), font_step(pair.x, pair.y, t, k), tint, ring, box, w.w)
	label.scale = sc


#The small first line of a nation label, in the same label pool; it eases with the title.
static func apply_lead(label: Label, label_set: MapLabelSet, i: int, t: float, k: float = 1.0, ws: float = 1.0) -> void:
	label.text = label_set.leads[i].strip_edges()
	var pair: Vector2i = sizes(label_set, i, true)
	var nation: int = label_set.nations[i]
	var sc: Vector2 = step_scale(pair.x, pair.y, t, k)
	_paint(label, FONT, font_step(pair.x, pair.y, t, k), hover_color(LEAD_COLOR, nation, t), outline(nation, t), null,
		line_widths(pair.x, pair.y, t, k, ws).w)
	label.scale = sc


#Drawn size factor of a line at hover lerp t and font k: its exact size over its rest size at ws, so distance and hover.
static func size_factor(rest: int, hot: int, t: float, k: float, ws: float) -> float:
	return exact_size(rest, hot, t, k) / (rest * ws)


#widths of a line at its Label scale and drawn size factor.
static func line_widths(rest: int, hot: int, t: float, k: float, ws: float) -> Vector4i:
	return widths(ws, step_scale(rest, hot, t, k).x, size_factor(rest, hot, t, k, ws))


#Chip border, chip padding x and y, and outline in theme px for a Label drawn at Label scale sc and size factor f, so
#each drawn width stays within half a px of its base px times ws times f. An outline target under 3 px keeps its whole
#width at every Label scale, so it never toggles across font steps. Border and outline keep at least 1 theme px; a
#zero scale or size factor gives the 1 px border and outline with no padding.
static func widths(ws: float, sc: float, f: float) -> Vector4i:
	if sc <= 0.0 or f <= 0.0:
		return Vector4i(1, 0, 0, 1)
	var u: float = ws * f / sc
	var r: float = OUTLINE_SIZE * ws * f
	var ring: int = maxi(1, roundi(r)) if r < 3.0 else maxi(1, roundi(r / sc))
	return Vector4i(maxi(1, roundi(CHIP_BORDER * u)), roundi(CHIP_PAD.x * u), roundi(CHIP_PAD.y * u), ring)


#No drop shadow; the outline, whose outer edge map_label_halo.gdshader inks. Chip null clears a reused slot's box.
static func _paint(label: Label, font: Font, size: int, tint: Color, ring: Color, chip: StyleBoxFlat,
		ring_px: int) -> void:
	GuiStyle.paint(label, font, size, tint)
	label.add_theme_color_override("font_outline_color", ring)
	label.add_theme_constant_override("outline_size", ring_px)
	label.add_theme_constant_override("shadow_outline_size", 0)
	if chip != null:
		label.add_theme_stylebox_override("normal", chip)
	elif label.has_theme_stylebox_override("normal"):
		label.remove_theme_stylebox_override("normal")
