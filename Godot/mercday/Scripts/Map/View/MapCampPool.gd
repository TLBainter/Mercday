class_name MapCampPool extends RefCounted
#Runtime copy of the baked RG8 light_map with merc camp fire splats; uploads only when the camp set changes.
#A splat writes R 1 - (d / r)^2 and G the camp ground y like BakeLightMap, so torch_pool lights a disc.

const RADIUS_PX: float = 5.0
#Camp light list for camp_light in map_common.gdshaderinc: texel i of a LIGHT_MAX x 1 RGBAF image holds x, y image px,
#radius px and flicker phase, nearest camp first. The constants below mirror the shader ones of the same meaning.
const LIGHT_MAX: int = 32
#Reaches the seat ring (MapWalkerSource.RING_PX 11.4) plus a seated walker and the kit and coach boxes.
const LIGHT_RADIUS_PX: float = 20.0
#Light quality from which the camp light is added to the baked disc, and from which the falloff is wide and soft.
const LIGHT_MIN_QUALITY: int = 2
const LIGHT_SOFT_QUALITY: int = 3
const LIGHT_WIDE: float = 1.25
const LIGHT_CAP: float = 1.25
const FLICKER_AMP: Array[float] = [0.0, 0.0, 0.18, 0.22, 0.25]
const FLICKER_HZ: Vector3 = Vector3(7.3, 12.9, 23.1)
const FLICKER_MIX: Vector3 = Vector3(0.5, 0.3, 0.2)
const FLICKER_PHASE: Vector3 = Vector3(1.0, 1.7, 2.3)
#Per camp phase from its image position.
const PHASE_X: float = 0.731
const PHASE_Y: float = 1.379
#Strength from camera nearness: NEAR_FAR at ZOOM_MIN rising to 1 at NEAR_FULL_ZOOM and above.
const NEAR_FAR: float = 0.2
const NEAR_FULL_ZOOM: float = 1.75

var _tex: ImageTexture = null
var _base: PackedByteArray = PackedByteArray()
var _bytes: PackedByteArray = PackedByteArray()
var _img: Image = null
var _w: int = 0
var _h: int = 0
var _last: PackedVector2Array = PackedVector2Array()
var _touched: PackedInt32Array = PackedInt32Array()
var _lights_img: Image = null
var _lights_tex: ImageTexture = null
#Camps of the last set_lights call left out past LIGHT_MAX.
var light_overflow: int = 0
var light_count: int = 0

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
	MapTickTiming.mark(MapTickTiming.CAMP_UPLOAD)
	return true

func image() -> Image:
	return _img


#Fills the camp light list from points (image px) nearest centre first, binds it and sets the count and nearness.
func set_lights(points: PackedVector2Array, centre: Vector2, zoom: float) -> void:
	var kept: PackedVector2Array = nearest(points, centre, LIGHT_MAX)
	light_overflow = points.size() - kept.size()
	light_count = kept.size()
	if _lights_img == null:
		_lights_img = Image.create(LIGHT_MAX, 1, false, Image.FORMAT_RGBAF)
		_lights_tex = ImageTexture.create_from_image(_lights_img)
		MapUniforms.bind_texture(&"map_camp_lights", _lights_tex)
	for i: int in LIGHT_MAX:
		var c: Color = Color(0.0, 0.0, 0.0, 0.0)
		if i < kept.size():
			var at: Vector2 = kept[i]
			c = Color(at.x, at.y, LIGHT_RADIUS_PX, phase_of(at))
		_lights_img.set_pixel(i, 0, c)
	_lights_tex.update(_lights_img)
	MapUniforms.set_camp_count(light_count)
	MapUniforms.set_camp_near(near_strength(zoom))

func lights_image() -> Image:
	return _lights_img

#Up to cap points ordered by distance to centre, nearest first.
static func nearest(points: PackedVector2Array, centre: Vector2, cap: int) -> PackedVector2Array:
	var order: Array[Vector2] = []
	for p: Vector2 in points:
		order.append(p)
	order.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(centre) < b.distance_squared_to(centre))
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in mini(cap, order.size()):
		out.append(order[i])
	return out

static func phase_of(at: Vector2) -> float:
	return fposmod(at.x * PHASE_X + at.y * PHASE_Y, TAU)

static func near_strength(zoom: float) -> float:
	var t: float = clampf((zoom - MapConst.ZOOM_MIN) / (NEAR_FULL_ZOOM - MapConst.ZOOM_MIN), 0.0, 1.0)
	return lerpf(NEAR_FAR, 1.0, t)

static func flicker_amp(quality: int) -> float:
	return FLICKER_AMP[clampi(quality, 0, 4)]

static func flicker(phase: float, quality: int, time: float) -> float:
	var w: Vector3 = Vector3(sin(time * FLICKER_HZ.x + phase * FLICKER_PHASE.x),
		sin(time * FLICKER_HZ.y + phase * FLICKER_PHASE.y), sin(time * FLICKER_HZ.z + phase * FLICKER_PHASE.z))
	return 1.0 + flicker_amp(quality) * w.dot(FLICKER_MIX)

#Radial falloff of one camp light at distance d from a fire of list radius r: 1 at the fire, 0 at the reach and beyond.
static func falloff(d: float, r: float, quality: int) -> float:
	var soft: bool = quality >= LIGHT_SOFT_QUALITY
	var t: float = d / maxf(r * (LIGHT_WIDE if soft else 1.0), 0.001)
	if t >= 1.0:
		return 0.0
	if soft:
		return 1.0 - smoothstep(0.0, 1.0, t)
	return (1.0 - t * t) * (1.0 - t * t)

#CPU copy of camp_light: the summed, flickered falloff of the listed camps at img, capped at LIGHT_CAP.
static func camp_light(img: Vector2, lights: PackedVector2Array, quality: int, time: float) -> float:
	var sum: float = 0.0
	for i: int in mini(lights.size(), LIGHT_MAX):
		var f: float = falloff(img.distance_to(lights[i]), LIGHT_RADIUS_PX, quality)
		if f > 0.0:
			sum += f * flicker(phase_of(lights[i]), quality, time)
	return minf(sum, LIGHT_CAP)
