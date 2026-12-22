@tool
class_name BakeWildMask extends MapBakeStep

#Wild mask per 2 px block (bits WILD 1, LAND 2, COAST 4, WILD_LOOSE 8) and wild_regions: block counts and inclusive
#image px bounds per regions row (bbox_img over all its blocks).
#Looser path clearance sets WILD_LOOSE on every WILD block too.

const STAGE := 5
const BIT_WILD: int = 1
const BIT_LAND: int = 2
const BIT_COAST: int = 4
const BIT_LOOSE: int = 8
const SETTLE_PX: float = 39.73
const PATH_BLOCKS: int = 4
const LOOSE_BLOCKS: int = 2
const COAST_BLOCKS: int = 8
const LEVEL_SHORE: int = MapConst.LEVEL_SHORE
const RW: int = MapConst.BLOCKS_X
const RH: int = MapConst.BLOCKS_Y
#Per-region stat slots; the *_LO slots hold RW - min x and RH - min z so that maxi grows every slot.
enum { ST_LAND, ST_WILD, ST_LOOSE, ST_COAST, ST_X_LO, ST_Z_LO, ST_X_HI, ST_Z_HI, ST_N }


func _init() -> void:
	inputs = PackedStringArray(["region_id", "regions", "block_level", "river_mask", "trail_mask", "rail_aligned",
		"settlements"])
	outputs = PackedStringArray(["wild_mask", "wild_regions"])


func run(ctx: MapBakeContext) -> bool:
	var bytes: Dictionary = {}
	for key: String in ["region_id", "block_level", "river_mask", "trail_mask"]:
		var img: Image = ctx.get_image(key)
		if img == null or img.get_width() != RW or img.get_height() != RH:
			return ctx.fail("BakeWildMask: %s missing" % key)
		bytes[key] = img.get_data()
	var regions: Variant = ctx.get_value("regions")
	var rails: Variant = ctx.get_value("rail_aligned")
	var sets: Variant = ctx.get_value("settlements")
	for pair: Array in [["regions", regions is Dictionary], ["rail_aligned", rails is Array],
			["settlements", sets is Dictionary]]:
		if not pair[1]:
			return ctx.fail("BakeWildMask: %s missing" % pair[0])
	var lv: PackedByteArray = bytes["block_level"]
	var river: PackedByteArray = bytes["river_mask"]
	var trail: PackedByteArray = bytes["trail_mask"]
	var rid: PackedByteArray = bytes["region_id"]
	var land: PackedByteArray = PackedByteArray()
	land.resize(RW * RH)
	var track: PackedByteArray = PackedByteArray()
	track.resize(RW * RH)
	for j: int in RW * RH:
		land[j] = 1 if lv[j] >= LEVEL_SHORE and river[j] == 0 else 0
		track[j] = 1 if trail[j] > 0 else 0
	_stamp_rails(track, rails as Array)
	var path: PackedByteArray = dist_blocks(track, RW, RH, 8)
	var shore: PackedByteArray = dist_blocks(land, RW, RH, COAST_BLOCKS + 1)
	var near: PackedByteArray = _near_settlements((sets as Dictionary).get("settlements", []))
	var rows: Array = (regions as Dictionary).get("regions", [])
	var nrows: int = rows.size()
	var stat: PackedInt32Array = PackedInt32Array()
	stat.resize(nrows * ST_N)
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(RW * RH)
	for z: int in RH:
		for x: int in RW:
			var j: int = z * RW + x
			var m: int = 0
			if land[j] == 1:
				m = BIT_LAND
				if near[j] == 0 and path[j] >= LOOSE_BLOCKS:
					m |= BIT_LOOSE | (BIT_WILD if path[j] >= PATH_BLOCKS else 0)
			elif lv[j] <= MapConst.LEVEL_WATER and shore[j] <= COAST_BLOCKS:
				m = BIT_COAST
			mask[j] = m
			var ri: int = rid[j] - 1
			if ri < 0 or ri >= nrows:
				continue
			var b: int = ri * ST_N
			stat[b + ST_LAND] += (m >> 1) & 1
			stat[b + ST_WILD] += m & 1
			stat[b + ST_LOOSE] += m >> 3
			stat[b + ST_COAST] += (m >> 2) & 1
			stat[b + ST_X_LO] = maxi(stat[b + ST_X_LO], RW - x)
			stat[b + ST_Z_LO] = maxi(stat[b + ST_Z_LO], RH - z)
			stat[b + ST_X_HI] = maxi(stat[b + ST_X_HI], x + 1)
			stat[b + ST_Z_HI] = maxi(stat[b + ST_Z_HI], z + 1)
	ctx.put_image("wild_mask", Image.create_from_data(RW, RH, false, Image.FORMAT_R8, mask), true)
	ctx.put_json("wild_regions", {"version": 1, "km_per_px": MapConst.KM_PER_PX, "settle_px": SETTLE_PX,
		"path_blocks": PATH_BLOCKS, "loose_path_blocks": LOOSE_BLOCKS, "regions": _region_rows(rows, stat)})
	var wild: int = mask.count(BIT_LAND | BIT_LOOSE | BIT_WILD)
	var loose: int = wild + mask.count(BIT_LAND | BIT_LOOSE)
	ctx.log("wild_mask land %d wild %d loose %d coast %d regions %d" % [mask.count(BIT_LAND) + loose, wild, loose,
		mask.count(BIT_COAST), nrows])
	return not ctx.failed



#Chessboard distance in blocks to the nearest nonzero src cell, 0 on a source, capped at cap. Two chamfer passes
#over a copy padded by one cap-valued cell on every side.
static func dist_blocks(src: PackedByteArray, w: int, h: int, cap: int) -> PackedByteArray:
	var pw: int = w + 2
	var d: PackedByteArray = PackedByteArray()
	d.resize(pw * (h + 2))
	d.fill(cap)
	for z: int in h:
		for x: int in w:
			if src[z * w + x] != 0:
				d[(z + 1) * pw + x + 1] = 0
	for z: int in range(1, h + 1):
		for x: int in range(1, w + 1):
			var j: int = z * pw + x
			d[j] = mini(d[j], mini(mini(d[j - 1], d[j - pw - 1]), mini(d[j - pw], d[j - pw + 1])) + 1)
	for z: int in range(h, 0, -1):
		for x: int in range(w, 0, -1):
			var j: int = z * pw + x
			d[j] = mini(d[j], mini(mini(d[j + 1], d[j + pw + 1]), mini(d[j + pw], d[j + pw - 1])) + 1)
	var out: PackedByteArray = PackedByteArray()
	for z: int in h:
		out.append_array(d.slice((z + 1) * pw + 1, (z + 1) * pw + 1 + w))
	return out


static func _stamp_rails(track: PackedByteArray, lines: Array) -> void:
	for line: Dictionary in lines:
		var pts: Array = line["pts"]
		for i: int in range(0, pts.size() - 1, 2):
			var bx: int = clampi(int(MapRng.jround(float(pts[i]))) >> 1, 0, RW - 1)
			var bz: int = clampi(int(MapRng.jround(float(pts[i + 1]))) >> 1, 0, RH - 1)
			track[bz * RW + bx] = 1


#1 on every block whose centre is closer than SETTLE_PX to the rect of any settlements row, ruins included.
static func _near_settlements(rows: Array) -> PackedByteArray:
	var near: PackedByteArray = PackedByteArray()
	near.resize(RW * RH)
	var pad: int = ceili(SETTLE_PX)
	for row: Dictionary in rows:
		var rect: Array = row.get("rect", [])
		if rect.size() != 4:
			continue
		var x0: float = float(rect[0])
		var z0: float = float(rect[1])
		var x1: float = float(rect[2])
		var z1: float = float(rect[3])
		for bz: int in range(maxi(0, (int(z0) - pad) >> 1), mini(RH - 1, (int(z1) + pad) >> 1) + 1):
			var dz: float = maxf(maxf(z0 - (bz * 2 + 1), (bz * 2 + 1) - z1), 0.0)
			for bx: int in range(maxi(0, (int(x0) - pad) >> 1), mini(RW - 1, (int(x1) + pad) >> 1) + 1):
				var dx: float = maxf(maxf(x0 - (bx * 2 + 1), (bx * 2 + 1) - x1), 0.0)
				if dx * dx + dz * dz < SETTLE_PX * SETTLE_PX:
					near[bz * RW + bx] = 1
	return near


#stat holds ST_N slots per region; ST_X_HI 0 = no block.
static func _region_rows(rows: Array, stat: PackedInt32Array) -> Array:
	var out: Array = []
	for r: int in rows.size():
		var b: int = r * ST_N
		out.append({"index": int((rows[r] as Dictionary).get("index", r)), "key": String((rows[r] as Dictionary).get("key", "")),
			"bbox_img": _box(stat, b + ST_X_LO), "land": stat[b + ST_LAND], "wild": stat[b + ST_WILD],
			"loose": stat[b + ST_LOOSE], "coast": stat[b + ST_COAST]})
	return out


#Inclusive image px box from the four stat slots x_lo, z_lo, x_hi, z_hi at o; all zero when x_hi is 0.
static func _box(stat: PackedInt32Array, o: int) -> Array:
	if stat[o + 2] <= 0:
		return [0, 0, 0, 0]
	return [(RW - stat[o]) * 2, (RH - stat[o + 1]) * 2, stat[o + 2] * 2 - 1, stat[o + 3] * 2 - 1]
