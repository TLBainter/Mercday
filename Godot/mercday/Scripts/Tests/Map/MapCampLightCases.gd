class_name MapCampLightCases extends RefCounted
#Camp light cases: nearest-first light list, radial falloff, flicker by light quality, strength by zoom, shader
#mirror and loop bound; camp fire smoke size by fire kind and camera zoom, continuous between the floor and the cap.

const ZOOM_STEPS: int = 20
#Puff age shares the size table prints and the plateau scan checks.
const AGES: PackedFloat32Array = [0.2, 0.5, 0.8]
const COMMON: String = "res://Scripts/Map/Shaders/map_common.gdshaderinc"
const READERS: PackedStringArray = ["res://Scripts/Map/Shaders/map_terrain.gdshader",
	"res://Scripts/Map/Shaders/map_ground.gdshader"]
const LIST_CAMPS: int = 40
const FALLOFF_STEPS: int = 50


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	run_all(res)
	return TestFixtures.summarize(res, "MAP CAMP LIGHT")


static func run_all(res: Dictionary) -> void:
	_print_extents()
	_light_list(res)
	_light_falloff(res)
	_light_flicker(res)
	_light_near(res)
	_light_shader(res)
	_print_sizes()
	_smoke_continuous(res)
	_smoke_kind(res)
	_smoke_bounds(res)


#Zoom of step i of ZOOM_STEPS from FIRE_SMOKE_MIN_ZOOM to ZOOM_MAX.
static func zoom_at(i: int) -> float:
	var t: float = float(i) / float(ZOOM_STEPS - 1)
	return lerpf(MapVehicleConst.FIRE_SMOKE_MIN_ZOOM, MapConst.ZOOM_MAX, t)


static func _print_sizes() -> void:
	for z: float in [MapVehicleConst.FIRE_SMOKE_MIN_ZOOM, MapConst.ZOOM_DEFAULT, MapConst.ZOOM_MAX]:
		var row: PackedStringArray = PackedStringArray()
		for k: float in AGES:
			row.append("k %.1f brazier %.3f camp %.3f" % [k, MapSmoke.fire_size(k, false, z), MapSmoke.fire_size(k, true, z)])
		print("fire smoke size at zoom %.2f: %s" % [z, ", ".join(row)])


#On-screen size (world size times zoom) rises at every one of ZOOM_STEPS zoom steps: no equal-size plateau.
static func _smoke_continuous(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	for camp: bool in [false, true]:
		for k: float in AGES:
			var prev: float = -1.0
			for i: int in ZOOM_STEPS:
				var z: float = zoom_at(i)
				var screen: float = MapSmoke.fire_size(k, camp, z) * z
				if screen <= prev + 1e-5:
					bad.append("%s k %.1f zoom %.3f" % ["camp" if camp else "brazier", k, z])
				prev = screen
	TestFixtures.check(res, "fire smoke size grows with zoom at each of %d steps" % ZOOM_STEPS, bad.is_empty(),
		", ".join(bad))


static func _smoke_kind(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	for k: float in AGES:
		for i: int in ZOOM_STEPS:
			var z: float = zoom_at(i)
			if MapSmoke.fire_size(k, true, z) <= MapSmoke.fire_size(k, false, z):
				bad.append("k %.1f zoom %.3f" % [k, z])
	TestFixtures.check(res, "camp fire smoke is larger than brazier smoke", bad.is_empty(), ", ".join(bad))


#Shown sizes stay inside FIRE_SIZE_FLOOR and FIRE_SIZE_CAP and are not rounded to quarter steps.
static func _smoke_bounds(res: Dictionary) -> void:
	var lo: float = INF
	var hi: float = 0.0
	var off_grid: int = 0
	for camp: bool in [false, true]:
		for k: float in AGES:
			for i: int in ZOOM_STEPS:
				var q: float = MapSmoke.shown_size(MapSmoke.fire_size(k, camp, zoom_at(i)))
				lo = minf(lo, q)
				hi = maxf(hi, q)
				if absf(q * 4.0 - roundf(q * 4.0)) > 1e-3:
					off_grid += 1
	TestFixtures.check(res, "fire smoke size stays between the floor and the cap and is continuous",
		lo >= MapSmoke.FIRE_SIZE_FLOOR and hi <= MapSmoke.FIRE_SIZE_CAP and off_grid > 0,
		"min %.3f max %.3f off quarter grid %d" % [lo, hi, off_grid])
	TestFixtures.check(res, "a tiny fire puff shows at the floor", is_equal_approx(MapSmoke.shown_size(0.13),
		MapSmoke.FIRE_SIZE_FLOOR), "%.3f" % MapSmoke.shown_size(0.13))


static func _print_extents() -> void:
	var kit: Vector2 = MapCoachTow.camp_shape()["kit_half"]
	var seat: float = MapWalkerSource.RING_PX + MapCardSpec.WALKER_SIZE.x * 0.5
	print("camp light radius %.1f px: seat ring %.3f px, ring plus walker half width %.3f px, kit corner %.3f px" % [
		MapCampPool.LIGHT_RADIUS_PX, MapWalkerSource.RING_PX, seat, kit.length()])


#LIST_CAMPS camps at distances 1..LIST_CAMPS from the centre in a scrambled order.
static func _list_points(centre: Vector2) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in LIST_CAMPS:
		var d: int = (i * 17) % LIST_CAMPS + 1
		pts.append(centre + Vector2.from_angle(float(i)) * float(d))
	return pts


static func _light_list(res: Dictionary) -> void:
	var centre: Vector2 = Vector2(600.0, 400.0)
	var pool: MapCampPool = MapCampPool.new()
	pool.set_lights(_list_points(centre), centre, MapConst.ZOOM_MAX)
	var img: Image = pool.lights_image()
	var bad: PackedStringArray = PackedStringArray()
	for i: int in MapCampPool.LIGHT_MAX:
		var c: Color = img.get_pixel(i, 0)
		var d: float = Vector2(c.r, c.g).distance_to(centre)
		if absf(d - float(i + 1)) > 0.01 or not is_equal_approx(c.b, MapCampPool.LIGHT_RADIUS_PX):
			bad.append("texel %d distance %.2f radius %.2f" % [i, d, c.b])
	TestFixtures.check(res, "camp light list holds the nearest %d camps nearest first" % MapCampPool.LIGHT_MAX,
		bad.is_empty() and pool.light_count == MapCampPool.LIGHT_MAX, ", ".join(bad))
	var count: Variant = MapUniforms.last(&"map_camp_count")
	TestFixtures.check(res, "camp light list counts the camps past the cap",
		pool.light_overflow == LIST_CAMPS - MapCampPool.LIGHT_MAX and count == MapCampPool.LIGHT_MAX,
		"overflow %d count %s" % [pool.light_overflow, str(count)])
	pool.set_lights(PackedVector2Array([centre]), centre, MapConst.ZOOM_MAX)
	TestFixtures.check(res, "a shorter camp list clears the texels past its count",
		pool.light_count == 1 and pool.light_overflow == 0 and pool.lights_image().get_pixel(1, 0).b == 0.0, "")


#At every light quality: 1 at the fire, falling at each of FALLOFF_STEPS steps, 0 at the reach and beyond.
static func _light_falloff(res: Dictionary) -> void:
	var r: float = MapCampPool.LIGHT_RADIUS_PX
	var bad: PackedStringArray = PackedStringArray()
	for q: int in 5:
		var reach: float = r * (MapCampPool.LIGHT_WIDE if q >= MapCampPool.LIGHT_SOFT_QUALITY else 1.0)
		if not is_equal_approx(MapCampPool.falloff(0.0, r, q), 1.0):
			bad.append("q %d at the fire %.3f" % [q, MapCampPool.falloff(0.0, r, q)])
		var prev: float = 2.0
		for i: int in FALLOFF_STEPS:
			var v: float = MapCampPool.falloff(reach * float(i) / float(FALLOFF_STEPS), r, q)
			if v >= prev:
				bad.append("q %d step %d" % [q, i])
			prev = v
		for d: float in [reach, reach + 0.5, reach * 2.0]:
			if MapCampPool.falloff(d, r, q) != 0.0:
				bad.append("q %d at %.1f px %.3f" % [q, d, MapCampPool.falloff(d, r, q)])
	TestFixtures.check(res, "camp light is 1 at the fire, falls monotonically and is 0 past its radius", bad.is_empty(),
		", ".join(bad))
	var fire: PackedVector2Array = PackedVector2Array([Vector2(300.0, 200.0)])
	var far: Vector2 = fire[0] + Vector2(r * 2.0, 0.0)
	TestFixtures.check(res, "steady camp light at the fire is 1 at light quality 0 and 1",
		is_equal_approx(MapCampPool.camp_light(fire[0], fire, 0, 1.3), 1.0)
			and is_equal_approx(MapCampPool.camp_light(fire[0], fire, 1, 1.3), 1.0)
			and MapCampPool.camp_light(far, fire, 1, 1.3) == 0.0, "")


#Flicker over the fire frames the shader clock steps through.
static func _light_flicker(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	for q: int in 5:
		var lo: float = INF
		var hi: float = -INF
		for frame: int in MapConst.FIRE_FRAMES:
			var t: float = float(frame) / float(MapConst.FIRE_FPS)
			var f: float = MapCampPool.flicker(1.2, q, t)
			lo = minf(lo, f)
			hi = maxf(hi, f)
		var steady: bool = q < MapCampPool.LIGHT_MIN_QUALITY
		if steady and (MapCampPool.flicker_amp(q) != 0.0 or hi - lo > 1e-6):
			bad.append("q %d flickers %.4f" % [q, hi - lo])
		if not steady and (MapCampPool.flicker_amp(q) <= 0.0 or hi - lo <= 0.01):
			bad.append("q %d steady %.4f" % [q, hi - lo])
	TestFixtures.check(res, "camp light flicker is 0 at light quality 0 and 1 and above 0 at 2 to 4", bad.is_empty(),
		", ".join(bad))


#Strength rises with zoom (camera nearness) from NEAR_FAR at ZOOM_MIN to 1 from NEAR_FULL_ZOOM.
static func _light_near(res: Dictionary) -> void:
	var bad: PackedStringArray = PackedStringArray()
	var prev: float = -1.0
	for i: int in ZOOM_STEPS:
		var z: float = lerpf(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, float(i) / float(ZOOM_STEPS - 1))
		var v: float = MapCampPool.near_strength(z)
		if v < prev:
			bad.append("zoom %.3f %.3f" % [z, v])
		prev = v
	var far: float = MapCampPool.near_strength(MapConst.ZOOM_MIN)
	var full: bool = is_equal_approx(MapCampPool.near_strength(MapCampPool.NEAR_FULL_ZOOM), 1.0) \
		and is_equal_approx(MapCampPool.near_strength(MapConst.ZOOM_MAX), 1.0)
	TestFixtures.check(res, "camp light strength falls as the camera pulls back", bad.is_empty() and far < 0.5 and full,
		"far %.3f %s" % [far, ", ".join(bad)])


#Text of the shader function that starts at head, up to its closing brace.
static func _body(src: String, head: String) -> String:
	var at: int = src.find(head)
	if at < 0:
		return ""
	var end: int = src.find("\n}\n", at)
	return src.substr(at, (end if end > at else src.length()) - at)


#The shader constants mirror MapCampPool, the camp light functions run one loop stopped at CAMP_LIGHT_MAX and both
#ground readers call camp_pool.
static func _light_shader(res: Dictionary) -> void:
	var src: String = FileAccess.get_file_as_string(COMMON)
	var amp: PackedStringArray = PackedStringArray()
	for a: float in MapCampPool.FLICKER_AMP:
		amp.append(_num(a))
	var want: PackedStringArray = [
		"const int CAMP_LIGHT_MAX = %d;" % MapCampPool.LIGHT_MAX,
		"const float CAMP_FLICKER_FRAME_S = 1.0 / %d.0;" % MapConst.FIRE_FPS,
		"const int CAMP_LIGHT_MIN_QUALITY = %d;" % MapCampPool.LIGHT_MIN_QUALITY,
		"const int CAMP_LIGHT_SOFT_QUALITY = %d;" % MapCampPool.LIGHT_SOFT_QUALITY,
		"const float CAMP_LIGHT_WIDE = %s;" % _num(MapCampPool.LIGHT_WIDE),
		"const float CAMP_LIGHT_CAP = %s;" % _num(MapCampPool.LIGHT_CAP),
		"const float CAMP_FLICKER_AMP[5] = float[5](%s);" % ", ".join(amp),
		"const vec3 CAMP_FLICKER_HZ = vec3%s;" % _vec(MapCampPool.FLICKER_HZ),
		"const vec3 CAMP_FLICKER_MIX = vec3%s;" % _vec(MapCampPool.FLICKER_MIX),
		"const vec3 CAMP_FLICKER_PHASE = vec3%s;" % _vec(MapCampPool.FLICKER_PHASE)]
	var miss: PackedStringArray = PackedStringArray()
	for w: String in want:
		if not src.contains(w):
			miss.append(w)
	TestFixtures.check(res, "camp light shader constants mirror MapCampPool", miss.is_empty(), " | ".join(miss))
	var loops: int = 0
	var bounded: int = 0
	for head: String in ["float camp_flicker(", "float camp_light(", "float camp_pool("]:
		var body: String = _body(src, head)
		loops += body.count("for (")
		bounded += body.count("for (int i = 0; i < CAMP_LIGHT_MAX; i++)")
	print("camp light loop bounds: %d loop of at most %d texel reads per lit ground fragment"
		% [loops, MapCampPool.LIGHT_MAX])
	TestFixtures.check(res, "camp light runs one loop bounded by CAMP_LIGHT_MAX at most 32",
		loops == 1 and bounded == 1 and MapCampPool.LIGHT_MAX <= 32, "loops %d bounded %d" % [loops, bounded])
	var readers: PackedStringArray = PackedStringArray()
	for path: String in READERS:
		if not FileAccess.get_file_as_string(path).contains("camp_pool("):
			readers.append(path.get_file())
	TestFixtures.check(res, "terrain and ground cover read the camp light", readers.is_empty(), ", ".join(readers))


static func _vec(v: Vector3) -> String:
	return "(%s, %s, %s)" % [_num(v.x), _num(v.y), _num(v.z)]


#Shader float literal of v to 4 decimals, always with a point.
static func _num(v: float) -> String:
	var s: String = String.num(v, 4)
	return s if s.contains(".") else s + ".0"
