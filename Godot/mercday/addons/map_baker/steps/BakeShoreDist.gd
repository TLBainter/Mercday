@tool
class_name BakeShoreDist extends MapBakeStep

#R8 block grid for map_water: distance in cells to the nearest land, bridge deck or building cell (0 on them),
#0..SHORE_DIST_MAX, 255 past it. Two-pass 3-4 chamfer, so diagonal steps count about 1.33 cells.

const STAGE := 5
const HELPER_REV := 1
const W: int = SettlementGrid.RW
const H: int = SettlementGrid.RH
#Mirrors map_water.gdshader SHORE_DIST_MAX.
const SHORE_DIST_MAX: int = 15
const OPEN_SEA: int = 255
#Palette indices below this are land (BakePalette EMPTY_INDEX).
const LAND_BELOW: int = 126
const STEP: int = 3
const STEP_DIAG: int = 4


func _init() -> void:
	inputs = PackedStringArray(["cell_color", "bridge_occ", "occupancy"])
	outputs = PackedStringArray(["shore_dist"])


func run(ctx: MapBakeContext) -> bool:
	var cell: Image = ctx.get_image("cell_color")
	var bridges: Image = ctx.get_image("bridge_occ")
	var occ: Image = ctx.get_image("occupancy")
	if cell == null or bridges == null or occ == null:
		return ctx.fail("BakeShoreDist: cell_color, bridge_occ or occupancy missing")
	var t0: int = Time.get_ticks_msec()
	var seeds: PackedByteArray = obstacles(SettlementGrid.bytes_of(cell), SettlementGrid.bytes_of(bridges),
		SettlementGrid.bytes_of(occ))
	var dist: PackedByteArray = build(seeds, W, H)
	ctx.put_image("shore_dist", Image.create_from_data(W, H, false, Image.FORMAT_R8, dist), true)
	ctx.log("shore_dist open %d cells, %d ms" % [dist.count(OPEN_SEA), Time.get_ticks_msec() - t0])
	return not ctx.failed


#1 on land, on bridge decks and on building cells; 0 on open water.
static func obstacles(cells: PackedByteArray, bridges: PackedByteArray, occ: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(cells.size())
	for i: int in cells.size():
		if cells[i] < LAND_BELOW or bridges[i] != 0 or occ[i] == SettlementGrid.OCC_BLD:
			out[i] = 1
	return out


#Distance per cell from the nearest seed (seeds nonzero) on a w x h grid, rounded, OPEN_SEA past SHORE_DIST_MAX.
static func build(seeds: PackedByteArray, w: int, h: int) -> PackedByteArray:
	var cap: int = (SHORE_DIST_MAX + 1) * STEP
	var d: PackedByteArray = PackedByteArray()
	d.resize(w * h)
	d.fill(cap)
	for i: int in d.size():
		if seeds[i] != 0:
			d[i] = 0
	for y: int in range(1, h):
		var row: int = y * w
		for x: int in range(1, w - 1):
			var i: int = row + x
			var v: int = d[i]
			if v == 0:
				continue
			v = mini(v, d[i - 1] + STEP)
			v = mini(v, d[i - w] + STEP)
			v = mini(v, d[i - w - 1] + STEP_DIAG)
			d[i] = mini(v, d[i - w + 1] + STEP_DIAG)
	for y: int in range(h - 2, -1, -1):
		var row: int = y * w
		for x: int in range(w - 2, 0, -1):
			var i: int = row + x
			var v: int = d[i]
			if v == 0:
				continue
			v = mini(v, d[i + 1] + STEP)
			v = mini(v, d[i + w] + STEP)
			v = mini(v, d[i + w + 1] + STEP_DIAG)
			d[i] = mini(v, d[i + w - 1] + STEP_DIAG)
	for i: int in d.size():
		var cells: int = (d[i] + 1) / STEP
		d[i] = cells if cells <= SHORE_DIST_MAX else OPEN_SEA
	return d
