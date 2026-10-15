@tool
class_name RailCutFill extends MapBakeStep

#Cuts the track bed into block_raw and publishes the result as block_level (R11, MC:466-490). Cut only: a cell is
#never raised, never below LEVEL_SHORE, and sea or river_mask cells keep their level.

const STAGE := 6
const CUT_R: int = 6
const CUT_STEP: int = 2
const CUT_EPS: float = 1e-4
const SEA_BYTE: int = 128
const T_W: float = MapConst.TERRACE * MapConst.HEIGHT_SCALE


func _init() -> void:
	step_name = &"RailCutFill"
	stage = STAGE
	inputs = PackedStringArray(["block_raw", "rail_profile", "sea_frac", "river_mask"])
	outputs = PackedStringArray(["block_level"])


func run(ctx: MapBakeContext) -> bool:
	var raw: Image = ctx.get_image("block_raw")
	if raw == null:
		return ctx.fail("RailCutFill: block_raw missing")
	var profile: Variant = ctx.get_value("rail_profile")
	if not (profile is Dictionary) or not ((profile as Dictionary).get("lines") is Array):
		return ctx.fail("RailCutFill: rail_profile missing")
	var sea: Image = ctx.get_image("sea_frac")
	var river: Image = ctx.get_image("river_mask")
	if sea == null or river == null:
		return ctx.fail("RailCutFill: sea_frac or river_mask missing")
	var rw: int = raw.get_width()
	var rh: int = raw.get_height()
	var levels: PackedByteArray = raw.get_data().duplicate()
	var got: Vector2i = cut(levels, (profile as Dictionary)["lines"], sea.get_data(), river.get_data(), rw, rh)
	ctx.put_image("block_level", Image.create_from_data(rw, rh, false, Image.FORMAT_R8, levels), true)
	ctx.log("RailCutFill: cut cells %d max depth %d" % [got.x, got.y])
	return not ctx.failed


static func target_code(y: float) -> int:
	return maxi(MapConst.LEVEL_SHORE, floori(y / T_W + CUT_EPS) - MapConst.LEVEL_TERRACE_OFFSET)


static func offsets() -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for dz: int in range(-CUT_R, CUT_R + 1, CUT_STEP):
		for dx: int in range(-CUT_R, CUT_R + 1, CUT_STEP):
			if dx * dx + dz * dz <= CUT_R * CUT_R:
				out.append(dx)
				out.append(dz)
	return out


#A cell is only ever lowered, so it is counted once, on its first change from raw (rule 5).
static func cut(levels: PackedByteArray, lines: Array, sea: PackedByteArray, river: PackedByteArray, rw: int,
		rh: int) -> Vector2i:
	var raw: PackedByteArray = levels.duplicate()
	var offs: PackedInt32Array = offsets()
	var changed: int = 0
	var depth: int = 0
	for line: Dictionary in lines:
		var pts: Array = Array(line["pts"])
		var ys: Array = Array(line["y"])
		var br: Array = Array(line["br"])
		var n: int = mini(ys.size(), mini(br.size(), pts.size() >> 1))
		for i: int in n:
			if int(br[i]) != 0:
				continue
			var t: int = target_code(float(ys[i]))
			var x: int = int(MapRng.jround(float(pts[2 * i])))
			var z: int = int(MapRng.jround(float(pts[2 * i + 1])))
			for k: int in range(0, offs.size(), 2):
				var px: int = x + offs[k]
				var pz: int = z + offs[k + 1]
				if px < 0 or pz < 0 or (px >> 1) >= rw or (pz >> 1) >= rh:
					continue
				var j: int = (pz >> 1) * rw + (px >> 1)
				if sea[j] >= SEA_BYTE or river[j] != 0 or levels[j] < MapConst.LEVEL_SHORE or levels[j] <= t:
					continue
				if levels[j] == raw[j]:
					changed += 1
				levels[j] = t
				depth = maxi(depth, raw[j] - t)
	return Vector2i(changed, depth)
