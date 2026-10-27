@tool
class_name RouteLand extends RefCounted

#Per-block land class and tone from the source land image, trail colour groups, the final-levels helper and the trail carve bit.

const GROUPS: int = 7
const NO_GROUP: int = 255
const CACHE_KEY := "route_land_index"
const MAX_INDEX: int = 71
#Tested in order, case-insensitive; the first hit gives the group, no hit gives 0 (MC TR_GRP, "Dark rock" lands in 3).
const GROUP_RES: Array[String] = ["snow|ice", "sand|beach", "rock|stony", "mud", "magma|lava", "dry|wheat"]
const GROUP_OF: Array[int] = [4, 2, 3, 5, 6, 1]


#Per block class * 4 + tone (0-71), 255 where the colour is unmatched or the layer is missing.
static func land_index(ctx: MapBakeContext) -> PackedByteArray:
	var cached: Variant = ctx.get_value(CACHE_KEY)
	if cached is PackedByteArray:
		return cached
	var out: PackedByteArray = PackedByteArray()
	var land: Image = ctx.get_image(BakeCellColor.LAND_KEY)
	var pal: Variant = ctx.get_value(BakePalette.LAND_KEY)
	if land == null or not (pal is Dictionary):
		ctx.fail("RouteLand: land colour layer or palette json missing")
		return out
	var table: Dictionary = BakePalette.pack(pal, {})["table"]
	var half: Vector2i = land.get_size() / 2
	var water: Image = Image.create_empty(land.get_width(), land.get_height(), false, Image.FORMAT_RGBA8)
	var zero: Image = Image.create_empty(half.x, half.y, false, Image.FORMAT_R8)
	var res: Dictionary = BakeCellColor.color_blocks(land, water, zero, zero, table)
	out = (res["image"] as Image).get_data()
	for j: int in out.size():
		if out[j] > MAX_INDEX:
			out[j] = 255
	ctx.put_value(CACHE_KEY, out)
	return out


#Trail group 0-6 per land index byte; 255 stays 255 and so does an id with no class name.
static func groups(land: PackedByteArray, class_names: PackedStringArray) -> PackedByteArray:
	var by_class: PackedByteArray = PackedByteArray()
	by_class.resize(class_names.size())
	for i: int in class_names.size():
		by_class[i] = _group_of(class_names[i]) if not class_names[i].is_empty() else NO_GROUP
	var out: PackedByteArray = PackedByteArray()
	out.resize(land.size())
	for j: int in land.size():
		var cls: int = land[j] >> 2
		out[j] = by_class[cls] if land[j] != 255 and cls < by_class.size() else NO_GROUP
	return out


#Palette json class names indexed by class id; ids without a class hold "".
static func class_names(ctx: MapBakeContext) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var pal: Variant = ctx.get_value(BakePalette.LAND_KEY)
	if not (pal is Dictionary):
		return out
	for c: Variant in (pal as Dictionary).get("classes", []):
		var id: int = int((c as Dictionary).get("id", -1))
		if id < 0 or id > BakePalette.MAX_ID:
			continue
		if out.size() <= id:
			out.resize(id + 1)
		out[id] = String((c as Dictionary).get("name", ""))
	return out


#block_level, then settle_level, then route_level when with_route and present (MapData.merge_levels order).
static func levels(ctx: MapBakeContext, with_route: bool) -> PackedByteArray:
	var base: Image = ctx.get_image("block_level")
	if base == null:
		return PackedByteArray()
	var out: PackedByteArray = base.get_data()
	for key: String in ["settle_level", "route_level"] if with_route else ["settle_level"]:
		var over: Image = ctx.get_image(key)
		if over != null and over.get_data().size() == out.size():
			out = MapData.merge_levels(out, over.get_data())
	return out


static func _group_of(cname: String) -> int:
	var low: String = cname.to_lower()
	for i: int in GROUP_RES.size():
		for part: String in GROUP_RES[i].split("|"):
			if low.contains(part):
				return GROUP_OF[i]
	return 0


static func mark_carve(lv: PackedByteArray, trail: PackedByteArray, width: int, rect: Rect2i, pad: int) -> void:
	var pw: int = rect.size.x + 2 * pad
	for i: int in lv.size():
		var x: int = rect.position.x - pad + i % pw
		var j: int = (rect.position.y - pad + i / pw) * width + x
		if x >= 0 and x < width and j >= 0 and j < trail.size() and trail[j] != 0 and lv[i] >= MapConst.LEVEL_SHORE:
			lv[i] |= MapConst.TRAIL_BIT if lv[i] < MapConst.POND_BIT else 0
