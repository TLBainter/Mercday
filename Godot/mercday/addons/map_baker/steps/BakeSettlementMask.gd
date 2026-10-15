@tool
class_name BakeSettlementMask extends MapBakeStep

#Hover hit mask: each owned block marks a rectangle DILATE blocks around it and NORTH blocks toward smaller z (MC:578-581).
#Cells are stamped in raster order and only empty cells are written, so the first write wins (MC:580-581).
#Then temple, landmark and station rows force their footprint cells and NORTH rows above them to their owner and
#stamp the dilated rectangle around each cell into empty cells (MC:618-620).

const STAGE := 4
const DILATE := 2
const NORTH := 8
const OWN_KINDS: PackedStringArray = ["temple", "landmark", "station"]

func _init() -> void:
	step_name = &"BakeSettlementMask"
	stage = STAGE
	inputs = PackedStringArray(["settle_owner", "settlements"])
	outputs = PackedStringArray(["settle_hit"])

func run(ctx: MapBakeContext) -> bool:
	var own: Image = ctx.get_image("settle_owner")
	var meta: Variant = ctx.get_value("settlements")
	var w: int = MapConst.BLOCKS_X
	var h: int = MapConst.BLOCKS_Y
	if own == null or not (meta is Dictionary) or own.get_size() != Vector2i(w, h) or own.get_data().size() != w * h:
		return ctx.fail("BakeSettlementMask: settle_owner or settlements missing, or settle_owner has the wrong size")
	var rows: Array = (meta as Dictionary).get("settlements", [])
	var n: int = mini(255, rows.size())
	var d: PackedByteArray = own.get_data()
	var hit: PackedByteArray = PackedByteArray()
	hit.resize(w * h)
	for z: int in h:
		var row: int = z * w
		var x: int = 0
		while x < w:
			var v: int = d[row + x]
			if v == 0 or v > n:
				x += 1
				continue
			var a: int = x
			while x < w and d[row + x] == v:
				x += 1
			_stamp(hit, a, x - 1, z, v)
	var forced: int = 0
	for i: int in n:
		var r: Dictionary = rows[i]
		if not OWN_KINDS.has(String(r.get("kind", ""))):
			continue
		var v: int = int(r.get("owner", i + 1))
		var rc: Array = r["rect"]
		for z: int in range(floori(float(rc[1]) / 2.0), ceili(float(rc[3]) / 2.0)):
			for x: int in range(floori(float(rc[0]) / 2.0), ceili(float(rc[2]) / 2.0)):
				if x < 0 or z < 0 or x >= w or z >= h:
					continue
				for zz: int in range(maxi(0, z - NORTH), z + 1):
					hit[zz * w + x] = v
				_stamp(hit, x, x, z, v)
		forced += 1
	var out: Image = Image.create_from_data(w, h, false, Image.FORMAT_R8, hit)
	ctx.put_image("settle_hit", out, true)
	ctx.log("BakeSettlementMask: owners %d temples, landmarks and stations %d" % [n, forced])
	return not ctx.failed

#Cells xa..xb of row z dilated DILATE blocks and NORTH blocks toward smaller z; empty cells only.
static func _stamp(hit: PackedByteArray, xa: int, xb: int, z: int, v: int) -> void:
	var w: int = MapConst.BLOCKS_X
	var h: int = MapConst.BLOCKS_Y
	for zz: int in range(maxi(0, z - NORTH), mini(h - 1, z + DILATE) + 1):
		for xx: int in range(maxi(0, xa - DILATE), mini(w - 1, xb + DILATE) + 1):
			if hit[zz * w + xx] == 0:
				hit[zz * w + xx] = v
