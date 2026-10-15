@tool
class_name BakeRegionIds extends MapBakeStep

#Region id per 2 px block (R8, 0 none, else list position + 1) and the region table with label anchors.

const STAGE := 4
const PNG_KEY := "src/map-region.png"
const JSON_KEY := "src/map-region.json"
const WATER_NAMES: PackedStringArray = ["Marric Sea", "Gledd Sea", "Halen Ocean"]

func _init() -> void:
	step_name = &"BakeRegionIds"
	stage = STAGE
	inputs = PackedStringArray([PNG_KEY, JSON_KEY, "block_nation"])
	outputs = PackedStringArray(["region_id", "regions"])

func run(ctx: MapBakeContext) -> bool:
	var src: Image = ctx.get_image(PNG_KEY)
	var meta: Variant = ctx.get_value(JSON_KEY)
	var nat: Image = ctx.get_image("block_nation")
	if src == null or not (meta is Dictionary) or nat == null or src.get_size() != Vector2i(MapConst.IMG_W, MapConst.IMG_H) \
			or src.get_format() != Image.FORMAT_RGBA8 or nat.get_size() != Vector2i(MapConst.BLOCKS_X, MapConst.BLOCKS_Y):
		return ctx.fail("BakeRegionIds: region source or block_nation missing, not RGBA8, or of the wrong size")
	var list: Array = (meta as Dictionary).get("regions", [])
	var ids: PackedByteArray = _decode(src, list)
	var rows: Array = _rows(list, ids, nat.get_data())
	var water: Array = rows.filter(func(r: Dictionary) -> bool: return WATER_NAMES.has(r["name"])).map(
			func(r: Dictionary) -> Dictionary: return {"name": r["name"], "x": r["x"], "z": r["z"]})
	if list.size() > 255 or rows.is_empty() or water.size() != WATER_NAMES.size():
		return ctx.fail("BakeRegionIds: bad region count, a region without pixels, or open water missing")
	ctx.put_image("region_id", Image.create_from_data(MapConst.BLOCKS_X, MapConst.BLOCKS_Y, false, Image.FORMAT_R8, ids), true)
	ctx.put_json("regions", {"version": 1, "regions": rows, "water": water})
	ctx.log("BakeRegionIds: regions %d water %d" % [rows.size(), water.size()])
	return not ctx.failed

func _decode(src: Image, list: Array) -> PackedByteArray:
	var lut: PackedByteArray = PackedByteArray()
	lut.resize(1 << 24)
	for i: int in list.size():
		lut[Color.html(String((list[i] as Dictionary)["color"])).to_rgba32() >> 8] = i + 1
	var d: PackedByteArray = src.get_data()
	var stride: int = MapConst.IMG_W * 4
	var out: PackedByteArray = PackedByteArray()
	out.resize(MapConst.BLOCKS_X * MapConst.BLOCKS_Y)
	for by: int in MapConst.BLOCKS_Y:
		for bx: int in MapConst.BLOCKS_X:
			for o: int in [stride + 4, 0, 4, stride]:
				var p: int = by * 2 * stride + bx * 8 + o
				var id: int = lut[(d[p] << 16) | (d[p + 1] << 8) | d[p + 2]] if d[p + 3] >= 128 else 0
				if id != 0:
					out[by * MapConst.BLOCKS_X + bx] = id
					break
	return out

#Anchor = label_x, label_y when authored, else the block centre nearest the region centroid (image px).
func _rows(list: Array, ids: PackedByteArray, nat: PackedByteArray) -> Array:
	var w: int = MapConst.BLOCKS_X
	var sum: PackedFloat64Array = PackedFloat64Array()
	sum.resize(list.size() * 3)
	for z: int in MapConst.BLOCKS_Y:
		for x: int in w:
			var r: int = ids[z * w + x] - 1
			if r >= 0:
				sum[r * 3] += x * 2 + 1
				sum[r * 3 + 1] += z * 2 + 1
				sum[r * 3 + 2] += 1
	var near: PackedFloat64Array = PackedFloat64Array()
	near.resize(list.size() * 3)
	near.fill(INF)
	for z: int in MapConst.BLOCKS_Y:
		for x: int in w:
			var r: int = ids[z * w + x] - 1
			if r < 0 or (list[r] as Dictionary).has("label_x"):
				continue
			var d: float = Vector2(x * 2 + 1, z * 2 + 1).distance_squared_to(Vector2(sum[r * 3], sum[r * 3 + 1]) / sum[r * 3 + 2])
			if d < near[r * 3]:
				near[r * 3] = d
				near[r * 3 + 1] = x * 2 + 1
				near[r * 3 + 2] = z * 2 + 1
	var rows: Array = []
	for i: int in list.size():
		var rec: Dictionary = list[i]
		if not rec.has("label_x") and sum[i * 3 + 2] == 0.0:
			return []
		var px: int = int(rec.get("label_x", near[i * 3 + 1]))
		var pz: int = int(rec.get("label_y", near[i * 3 + 2]))
		rows.append({"index": i, "key": String(rec["name"]).to_lower().replace(" ", "_").replace("'", "").replace(".", ""),
			"name": rec["name"], "category": rec.get("category", ""), "x": px, "z": pz,
			"nation": nat[clampi(pz >> 1, 0, MapConst.BLOCKS_Y - 1) * w + clampi(px >> 1, 0, w - 1)] & MapData.NATION_MASK})
	return rows
