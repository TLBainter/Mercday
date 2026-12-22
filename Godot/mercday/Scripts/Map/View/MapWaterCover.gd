class_name MapWaterCover extends RefCounted
#Water share of a view rect in image px, from MapData.cell_color sampled every STRIDE_CELLS cells.
#The samples sit in a summed table built once per cell image, so a rect costs four table reads.
#update writes map_water_cover when the rect moved a block or more and the share moved WRITE_MIN or more.

const STRIDE_CELLS: int = 16
const WRITE_MIN: float = 1.0 / 32.0
const WATER_INDEX_MIN: int = 128

static var _source: Image = null
static var _sum: PackedInt32Array = PackedInt32Array()
static var _gw: int = 0
static var _gh: int = 0

var _last: float = -1.0
var _rect: Rect2 = Rect2(Vector2.INF, Vector2.ZERO)
var _writes: int = 0


#Water share 0..1 of rect_img; a rect wholly off the image counts as open sea.
static func fraction(rect_img: Rect2) -> float:
	if not _ensure_table():
		return 0.0
	var span: float = float(STRIDE_CELLS * MapConst.BLOCK_PX)
	var x0: int = clampi(floori(rect_img.position.x / span), 0, _gw)
	var y0: int = clampi(floori(rect_img.position.y / span), 0, _gh)
	var x1: int = clampi(ceili(rect_img.end.x / span), 0, _gw)
	var y1: int = clampi(ceili(rect_img.end.y / span), 0, _gh)
	if x1 <= x0 or y1 <= y0:
		return 1.0
	var row: int = _gw + 1
	var water: int = _sum[y1 * row + x1] - _sum[y0 * row + x1] - _sum[y1 * row + x0] + _sum[y0 * row + x0]
	return float(water) / float((x1 - x0) * (y1 - y0))


static func _ensure_table() -> bool:
	var img: Image = MapData.cell_color()
	if img == null:
		return false
	if img == _source:
		return true
	var w: int = img.get_width()
	var h: int = img.get_height()
	var data: PackedByteArray = img.get_data()
	var bpp: int = maxi(int(float(data.size()) / float(maxi(w * h, 1))), 1)
	_gw = ceili(float(w) / float(STRIDE_CELLS))
	_gh = ceili(float(h) / float(STRIDE_CELLS))
	var row: int = _gw + 1
	_sum = PackedInt32Array()
	_sum.resize(row * (_gh + 1))
	for gy: int in _gh:
		var cy: int = mini(gy * STRIDE_CELLS + (STRIDE_CELLS >> 1), h - 1)
		var run: int = 0
		for gx: int in _gw:
			var cx: int = mini(gx * STRIDE_CELLS + (STRIDE_CELLS >> 1), w - 1)
			if data[(cy * w + cx) * bpp] >= WATER_INDEX_MIN:
				run += 1
			_sum[(gy + 1) * row + gx + 1] = _sum[gy * row + gx + 1] + run
	_source = img
	return true


#True when map_water_cover was written.
func update(rect_img: Rect2) -> bool:
	var step: float = float(MapConst.BLOCK_PX)
	var moved: Vector2 = (rect_img.position - _rect.position).abs()
	var grown: Vector2 = (rect_img.size - _rect.size).abs()
	if maxf(moved.x, moved.y) < step and maxf(grown.x, grown.y) < step:
		return false
	_rect = rect_img
	var c: float = fraction(rect_img)
	if _last >= 0.0 and absf(c - _last) < WRITE_MIN:
		return false
	_last = c
	_writes += 1
	MapUniforms.set_water_cover(c)
	return true


func writes() -> int: return _writes


func last() -> float: return _last
