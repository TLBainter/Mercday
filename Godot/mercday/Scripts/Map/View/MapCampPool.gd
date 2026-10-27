class_name MapCampPool extends RefCounted
#Runtime copy of the baked RG8 light_map with merc camp fire splats; uploads only when the camp set changes.
#A splat writes R 1 - (d / r)^2 and G the camp ground y like BakeLightMap, so torch_pool lights a disc.

const RADIUS_PX: float = 5.0

var _tex: ImageTexture = null
var _base: PackedByteArray = PackedByteArray()
var _bytes: PackedByteArray = PackedByteArray()
var _img: Image = null
var _w: int = 0
var _h: int = 0
var _last: PackedVector2Array = PackedVector2Array()
var _touched: PackedInt32Array = PackedInt32Array()

#False (pool off) without both, when base is not RG8 or the sizes differ.
func setup(tex: Texture2D, base: Image) -> bool:
	_img = null
	_last = PackedVector2Array()
	_touched = PackedInt32Array()
	if not (tex is ImageTexture) or base == null or base.get_format() != Image.FORMAT_RG8:
		return false
	if Vector2i(tex.get_width(), tex.get_height()) != base.get_size():
		return false
	_tex = tex as ImageTexture
	_img = base.duplicate() as Image
	_base = base.get_data()
	_bytes = _base.duplicate()
	_w = base.get_width()
	_h = base.get_height()
	return true

#The baked image from disk; MapData keeps its own copy private and the texture has no CPU image headless.
static func load_base() -> Image:
	var path: String = MapData.BAKED_DIR + "light_map.res"
	if not ResourceLoader.exists(path):
		return null
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Image

#Splats each image px point over the BakeLightMap.splat blocks, max with the base R, ruin blocks (G 255) skipped.
func set_camps(points: PackedVector2Array) -> bool:
	if _img == null or points == _last:
		return false
	_last = points
	for j: int in _touched:
		_bytes[2 * j] = _base[2 * j]
		_bytes[2 * j + 1] = _base[2 * j + 1]
	_touched = PackedInt32Array()
	for at: Vector2 in points:
		var y: float = MapSpace.level_to_y(MapData.level_at_img(at))
		var g: int = clampi(roundi(maxf(y, MapSpace.height_to_y(MapConst.WATER_H))), 1, 254)
		var x0: int = clampi(floori((at.x - RADIUS_PX) / 2.0), 0, _w - 1)
		var x1: int = clampi(floori((at.x + RADIUS_PX) / 2.0), 0, _w - 1)
		var z0: int = clampi(floori((at.y - RADIUS_PX) / 2.0), 0, _h - 1)
		var z1: int = clampi(floori((at.y + RADIUS_PX) / 2.0), 0, _h - 1)
		for bz: int in range(z0, z1 + 1):
			for bx: int in range(x0, x1 + 1):
				var j: int = bz * _w + bx
				if _base[2 * j + 1] == 255:
					continue
				var d: float = at.distance_to(Vector2(2 * bx + 1, 2 * bz + 1)) / RADIUS_PX
				var v: int = roundi(clampf(1.0 - d * d, 0.0, 1.0) * 255.0)
				if v > _bytes[2 * j]:
					_bytes[2 * j] = v
					_bytes[2 * j + 1] = g
					_touched.append(j)
	_img.set_data(_w, _h, false, Image.FORMAT_RG8, _bytes)
	_tex.update(_img)
	return true

func image() -> Image:
	return _img
