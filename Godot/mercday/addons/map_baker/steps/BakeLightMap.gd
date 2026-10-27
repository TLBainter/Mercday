@tool
class_name BakeLightMap extends MapBakeStep

#RG8 block grid: R 1 - (d / r)^2 of the strongest fire, G its base y in px (1..254), 255 in ruin rects.

const STAGE := 8
const HELPER_REV := 2
const W: int = SettlementGrid.RW
const H: int = SettlementGrid.RH
const RADIUS_TORCH: float = 8.0
const RADIUS_BRAZIER: float = 6.0
#Vertical reach of every pool in px; mirrors map_common POOL_RY.
const POOL_RY: float = 8.0
#Brazier pools reference the tower deck: flame base minus FLAME_UP 3.2 x KY 1.6 (WallMesh).
const BRAZIER_DECK_DROP: float = 5.12


func _init() -> void:
	inputs = PackedStringArray(["fire_placements", "settlements"])
	outputs = PackedStringArray(["light_map"])


func run(ctx: MapBakeContext) -> bool:
	var ps: MapPlacementSet = ctx.get_value("fire_placements") as MapPlacementSet
	if ps == null:
		ps = ResourceLoader.load(ctx.path_of("fire_placements"), "", ResourceLoader.CACHE_MODE_IGNORE) as MapPlacementSet
	if ps == null:
		return ctx.fail("BakeLightMap: fire_placements missing")
	var sets: Variant = ctx.get_value("settlements")
	if not (sets is Dictionary):
		return ctx.fail("BakeLightMap: settlements missing")
	var buf: PackedByteArray = PackedByteArray()
	buf.resize(W * H)
	var gy: PackedByteArray = PackedByteArray()
	gy.resize(W * H)
	for i: int in ps.count():
		var model: String = ps.model_of(i)
		var r: float = radius_of(model)
		if r <= 0.0:
			return ctx.fail("BakeLightMap: bad model %s" % model)
		var p: Vector3 = ps.pos(i)
		splat(buf, gy, p.x, p.y - (BRAZIER_DECK_DROP if model == BakeFires.BRAZIER else 0.0), p.z, r)
	var rects: Array[Rect2] = BakeFires.ruin_rects(sets)
	var ruin: PackedInt32Array = ruin_blocks(rects)
	for j: int in ruin:
		buf[j] = 0
	var rg: PackedByteArray = PackedByteArray()
	rg.resize(W * H * 2)
	for j: int in W * H:
		rg[2 * j] = buf[j]
		rg[2 * j + 1] = gy[j]
	for j: int in ruin:
		rg[2 * j + 1] = 255
	ctx.put_image("light_map", Image.create_from_data(W, H, false, Image.FORMAT_RG8, rg), true)
	var top: int = 255
	while top > 0 and not buf.has(top):
		top -= 1
	ctx.log("light_map fires %d texels %d max %d ruin_rects %d ruin_texels %d"
		% [ps.count(), buf.size() - buf.count(0), top, rects.size(), ruin.size()])
	return not ctx.failed


static func splat(buf: PackedByteArray, gy: PackedByteArray, x: float, y: float, z: float, r: float) -> void:
	var x0: int = clampi(floori((x - r) / 2.0), 0, W - 1)
	var x1: int = clampi(floori((x + r) / 2.0), 0, W - 1)
	var z0: int = clampi(floori((z - r) / 2.0), 0, H - 1)
	var z1: int = clampi(floori((z + r) / 2.0), 0, H - 1)
	var at: Vector2 = Vector2(x, z)
	for bz: int in range(z0, z1 + 1):
		for bx: int in range(x0, x1 + 1):
			var d: float = at.distance_to(Vector2(2 * bx + 1, 2 * bz + 1))
			var v: int = roundi(clampf(1.0 - (d / r) * (d / r), 0.0, 1.0) * 255.0)
			var j: int = bz * W + bx
			if v > buf[j]:
				buf[j] = v
				gy[j] = clampi(roundi(y), 1, 254)


#Block indices whose centre (2bx + 1, 2bz + 1) lies in a ruin rect, each once.
static func ruin_blocks(rects: Array[Rect2]) -> PackedInt32Array:
	var seen: Dictionary = {}
	for rc: Rect2 in rects:
		var one: Array[Rect2] = [rc]
		for bz: int in range(clampi(floori(rc.position.y / 2.0), 0, H - 1), clampi(floori(rc.end.y / 2.0), 0, H - 1) + 1):
			for bx: int in range(clampi(floori(rc.position.x / 2.0), 0, W - 1), clampi(floori(rc.end.x / 2.0), 0, W - 1) + 1):
				if BakeFires.in_ruin(2 * bx + 1, 2 * bz + 1, one):
					seen[bz * W + bx] = true
	return PackedInt32Array(seen.keys())


static func radius_of(model: String) -> float:
	return RADIUS_TORCH if model == BakeFires.TORCH else (RADIUS_BRAZIER if model == BakeFires.BRAZIER else 0.0)


static func pool_at(l: float, dy: float) -> float:
	return clampf(l - (dy / POOL_RY) * (dy / POOL_RY), 0.0, 1.0)
