class_name MapCurveTests extends RefCounted
#Planet bend and lean maths, curvature amount, edge fade, zoom pitch, camera curve uniform and view rect, picker and screen
#points, label horizon fade, cull margin, prop height alpha, MapWorld curvature exports, shader and scene wiring.
#Run: godot --headless --path . -- --map-curve-tests

const SHADER_DIR: String = "res://Scripts/Map/Shaders/"
const MAP_SHADERS: Array[String] = ["map_terrain", "map_ground", "map_prop", "map_sprite", "map_water", "map_vehicle"]
const SKY_MATERIAL: String = "res://Resources/Map/Materials/sky.tres"
const WORLD_SCENE: String = "res://Scenes/Map/World.tscn"
const CORNERS: Array[Vector2] = [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var was: Vector2 = MapCurve.center
	var was_k: float = MapCurve.k
	var was_fade: Vector2 = Vector2(MapCurve.fade_start, MapCurve.fade_end)
	MapCurve.set_amount(true, 0.5)
	MapCurve.center = Vector2(MapConst.PLAY_W, MapConst.PLAY_H) * 0.5
	_case_drop(res)
	_case_near_vertical(res)
	_case_slanted(res)
	_case_tangent(res)
	_case_pitch(res)
	_case_tilt(res)
	_case_lean(res)
	_case_place_flat(res)
	_case_round_trip(res)
	_case_column_prop(res)
	_case_k_scale(res)
	_case_to_model(res)
	_case_edge_fade(res)
	var vp: SubViewport = MapCameraTests._rig(host)
	var cam: MapCamera = vp.get_node("Camera") as MapCamera
	_case_uniform(res, cam)
	_case_rect(res, cam)
	_case_picker(res, host, cam)
	_case_screen(res, cam)
	_case_extent(res, cam)
	_case_label_fade(res, cam)
	_case_flat(res, cam)
	_case_world_export(res, host, cam)
	MapTestFixtures.drop(vp)
	_case_cull(res)
	_case_guild_cull(res)
	_case_prop_h(res)
	_case_shaders(res)
	_case_scene(res)
	_case_loads(res)
	MapCurve.center = was
	MapCurve.k = was_k
	MapUniforms.set_curve_k(was_k)
	MapCurve.fade_start = was_fade.x
	MapCurve.fade_end = was_fade.y
	return TestFixtures.summarize(res, "MAP CURVE")


static func _centre3(y: float) -> Vector3:
	return Vector3(MapCurve.center.x, y, MapCurve.center.y)


static func _zoom(cam: MapCamera, z: float) -> void:
	cam.start_zoom = z
	cam.settle()


static func _case_drop(res: Dictionary) -> void:
	var c: Vector2 = MapCurve.center
	TestFixtures.check(res, "drop is 0 at the centre", MapCurve.drop(c) == 0.0, str(MapCurve.drop(c)))
	var d: float = MapCurve.drop(c + Vector2(600.0, 800.0))
	TestFixtures.check(res, "drop 1000 units out is 1000^2 k", is_equal_approx(d, 1000000.0 * MapCurve.k), str(d))
	var w: Vector3 = Vector3(c.x + 300.0, MapConst.CURVE_REF_Y, c.y - 400.0)
	var b: Vector3 = MapCurve.bend(w)
	var kept: bool = absf(b.x - w.x) < 1e-4 and absf(b.z - w.z) < 1e-4 \
		and is_equal_approx(b.y, w.y - 250000.0 * MapCurve.k)
	TestFixtures.check(res, "bend keeps xz and lowers y by the drop at CURVE_REF_Y", kept, str(b))


static func _case_near_vertical(res: Dictionary) -> void:
	var o: Vector3 = _centre3(500.0)
	var d: Vector3 = Vector3(0.001, -1.0, 0.0005).normalized()
	var hit: Variant = MapCurve.ray_hit(o, d, 50.0)
	var flat: Vector2 = MapSpace.plane_hit(o, d, 50.0)
	var ok: bool = hit != null and (hit as Vector2).distance_to(flat) < 0.01
	TestFixtures.check(res, "near vertical ray over the centre matches plane_hit", ok, "%s vs %s" % [hit, flat])


static func _case_slanted(res: Dictionary) -> void:
	var o: Vector3 = _centre3(500.0)
	var d: Vector3 = Vector3(0.6, -0.4, -0.3).normalized()
	var y: float = 50.0
	var hit: Variant = MapCurve.ray_hit(o, d, y)
	if hit == null:
		TestFixtures.check(res, "slanted ray hits the bent ground", false, "null")
		return
	var w: Vector3 = MapSpace.img_to_world(hit as Vector2, y)
	var b: Vector3 = MapCurve.bend(w)
	var on_ray: Vector3 = o + d * (b - o).dot(d)
	var line_ok: bool = on_ray.distance_to(b) < 0.001
	var surf_ok: bool = absf(MapCurve.unbend(on_ray).y - y) < 0.001
	var flat: Vector2 = MapSpace.plane_hit(o, d, y)
	var eye: Vector2 = MapSpace.world_to_img(o)
	var farther: bool = (hit as Vector2).distance_to(eye) > flat.distance_to(eye)
	var why: String = "hit %s flat %s gap %.4f" % [hit, flat, on_ray.distance_to(b)]
	TestFixtures.check(res, "slanted hit lies on the ray and the bent surface, past the flat hit", line_ok and surf_ok
		and farther, why)


static func _case_tangent(res: Dictionary) -> void:
	var o: Vector3 = _centre3(520.0)
	var miss: Variant = MapCurve.ray_hit(o, Vector3(0.0, -0.05, -1.0).normalized(), 0.0)
	TestFixtures.check(res, "ray above the tangent misses", miss == null, str(miss))
	var hd: float = MapCurve.horizon_dist(520.0)
	var want: float = sqrt(520.0 / MapCurve.k)
	TestFixtures.check(res, "horizon_dist(520) is sqrt(h / k)", is_equal_approx(hd, want), "%f vs %f" % [hd, want])


static func _case_pitch(res: Dictionary) -> void:
	var lo: float = MapCamera.pitch_for(MapConst.ZOOM_MIN)
	var hi: float = MapCamera.pitch_for(MapConst.ZOOM_MAX)
	var mid: float = MapCamera.pitch_for((MapConst.ZOOM_MIN + MapConst.ZOOM_MAX) * 0.5)
	var rising: bool = true
	var prev: float = -INF
	for i: int in 9:
		var p: float = MapCamera.pitch_for(lerpf(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, float(i) / 8.0))
		rising = rising and p > prev
		prev = p
	var ok: bool = is_equal_approx(lo, 35.0) and is_equal_approx(hi, 55.0) and is_equal_approx(mid, 45.0) and rising
	TestFixtures.check(res, "pitch_for is 35 at ZOOM_MIN, 55 at ZOOM_MAX, 45 between, rising", ok,
		"%s %s %s" % [lo, mid, hi])


#GDScript copy of planet_tilt in map_common.gdshaderinc.
static func _shader_tilt(o: Vector3, xz: Vector2) -> Vector3:
	var n: Vector3 = MapCurve.up(xz)
	var a: Vector3 = Vector3(n.z, 0.0, -n.x)
	return o * n.y + a.cross(o) + a * (a.dot(o) / (1.0 + n.y))


#GDScript copy of to_model in map_common.gdshaderinc.
static func _to_model(w: Vector3, b: Basis) -> Vector3:
	return Vector3(b.x.dot(w) / maxf(b.x.length_squared(), 1e-8), b.y.dot(w) / maxf(b.y.length_squared(), 1e-8),
		b.z.dot(w) / maxf(b.z.length_squared(), 1e-8))


static func _case_tilt(res: Dictionary) -> void:
	var c: Vector2 = MapCurve.center
	var e: Vector3 = MapCurve.up(c + Vector2(1000.0, 0.0))
	var ang: float = rad_to_deg(Vector3.UP.angle_to(e))
	var want: float = rad_to_deg(atan(2000.0 * MapCurve.k))
	TestFixtures.check(res, "up is UP at the centre and leans away from it", MapCurve.up(c).is_equal_approx(Vector3.UP)
		and e.x > 0.0 and absf(ang - want) < 0.01, "%.3f vs %.3f" % [ang, want])
	var ok: bool = true
	var why: String = ""
	for dist: float in [500.0, 1000.0, 2000.0]:
		var xz: Vector2 = c + Vector2(0.6, -0.8) * dist
		var b: Basis = MapCurve.tilt_basis(xz)
		var o: Vector3 = Vector3(3.0, 20.0, -7.0)
		var a: float = rad_to_deg(Vector3.UP.angle_to(b * Vector3.UP))
		var good: bool = (b * Vector3.UP).is_equal_approx(MapCurve.up(xz)) and b.is_conformal() \
			and is_equal_approx(b.determinant(), 1.0) and absf(a - rad_to_deg(atan(2.0 * dist * MapCurve.k))) < 0.01 \
			and (b * o).distance_to(_shader_tilt(o, xz)) < 1e-4
		ok = ok and good
		why += "%.0f: %.2f deg " % [dist, a]
	TestFixtures.check(res, "tilt_basis turns UP onto up, is a rotation and matches planet_tilt", ok, why)
	var pv: Vector3 = Vector3(c.x + 700.0, 30.0, c.y + 400.0)
	var top: Vector3 = MapCurve.place(pv, Vector3(0.0, 25.0, 0.0))
	var want_top: Vector3 = MapCurve.bend(pv) + 25.0 * MapCurve.up(Vector2(pv.x, pv.z))
	TestFixtures.check(res, "place lifts along up from the bent pivot", top.is_equal_approx(want_top)
		and MapCurve.place(pv, Vector3.ZERO).is_equal_approx(MapCurve.bend(pv)), "%s vs %s" % [top, want_top])


#GDScript copy of the map_prop vertex placement for a vertex at world v (flat delta and lift 0).
static func _prop_vertex(v: Vector3) -> Vector3:
	return MapCurve.bend(v)


#Longhand copy of the map_terrain vertex placement for a vertex at world v.
static func _terrain_vertex(v: Vector3) -> Vector3:
	var xz: Vector2 = Vector2(v.x, v.z)
	return Vector3(v.x, v.y - MapCurve.drop(xz), v.z) + (v.y - MapConst.CURVE_REF_Y) * (MapCurve.up(xz) - Vector3.UP)


static func _case_lean(res: Dictionary) -> void:
	var c: Vector2 = MapCurve.center
	var dir: Vector2 = Vector2(0.6, -0.8)
	var ref: float = MapConst.CURVE_REF_Y
	var zero: bool = MapCurve.lean(ref + 40.0, c).is_zero_approx() and MapCurve.lean(ref, c + dir * 1000.0).is_zero_approx()
	TestFixtures.check(res, "lean is zero at the centre and at CURVE_REF_Y", zero,
		"%s %s" % [MapCurve.lean(ref + 40.0, c), MapCurve.lean(ref, c + dir * 1000.0)])
	var up_h: Array[float] = []
	var down_h: Array[float] = []
	var by_d: Array[float] = []
	for i: int in 3:
		up_h.append(MapCurve.lean(ref + 20.0 * (i + 1), c + dir * 1000.0).length())
		down_h.append(MapCurve.lean(ref - 20.0 * (i + 1), c + dir * 1000.0).length())
		by_d.append(MapCurve.lean(ref + 40.0, c + dir * 500.0 * (i + 1)).length())
	var grows: bool = up_h[0] < up_h[1] and up_h[1] < up_h[2] and down_h[0] < down_h[1] and down_h[1] < down_h[2] \
		and by_d[0] < by_d[1] and by_d[1] < by_d[2]
	TestFixtures.check(res, "lean length grows with height off CURVE_REF_Y and with distance from the centre", grows,
		"%s %s %s" % [up_h, down_h, by_d])
	var v: Vector3 = Vector3(c.x - 640.0, 152.0, c.y + 480.0)
	var xz: Vector2 = Vector2(v.x, v.z)
	var off: Vector3 = MapCurve.bend(v) - Vector3(v.x, v.y - MapCurve.drop(xz), v.z)
	var lean: Vector3 = MapCurve.lean(v.y, xz)
	TestFixtures.check(res, "lean is bend minus the dropped point and leans away from the centre",
		off.distance_to(lean) < 1e-4 and lean.x < 0.0 and lean.z > 0.0, "%s vs %s" % [off, lean])


#Seeded world points over the image, y from -64 to 400.
static func _samples(n: int) -> Array[Vector3]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7151
	var out: Array[Vector3] = []
	for _i: int in n:
		var img: Vector2 = Vector2(rng.randf() * MapConst.IMG_W, rng.randf() * MapConst.IMG_H)
		out.append(MapSpace.img_to_world(img, rng.randf_range(-64.0, 400.0)))
	return out


#Copy of the parabola ray hit: image px where o + d * t first meets y - k |xz - c|^2; null when it never does.
static func _quad_hit(o: Vector3, d: Vector3, y: float, c: Vector2) -> Variant:
	var k: float = MapCurve.k
	var a: Vector2 = Vector2(o.x, o.z) - c
	var b: Vector2 = Vector2(d.x, d.z)
	var qa: float = b.length_squared() * k
	var qb: float = 2.0 * k * a.dot(b) + d.y
	var qc: float = a.length_squared() * k + o.y - y
	var t: float = -1.0
	if qa < 1e-9:
		if absf(qb) > 1e-12:
			t = -qc / qb
	else:
		var disc: float = qb * qb - 4.0 * qa * qc
		if disc < 0.0:
			return null
		var q: float = -0.5 * (qb + signf(qb) * sqrt(disc)) if qb != 0.0 else sqrt(-qa * qc)
		var t1: float = q / qa
		var t2: float = qc / q if q != 0.0 else -1.0
		t = minf(t1, t2) if t1 > 0.0 and t2 > 0.0 else maxf(t1, t2)
	if t <= 0.0 or not is_finite(t):
		return null
	return MapSpace.world_to_img(o + d * t)


static func _case_place_flat(res: Dictionary) -> void:
	var k0: float = MapCurve.k
	MapCurve.set_amount(false, 0.0)
	var same: bool = true
	var hits: bool = true
	var why: String = ""
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2207
	for w: Vector3 in _samples(50):
		if MapCurve.bend(w) != w or MapCurve.unbend(w) != w:
			same = false
			why = "%s -> %s / %s" % [w, MapCurve.bend(w), MapCurve.unbend(w)]
		var o: Vector3 = w + Vector3(rng.randf_range(-600.0, 600.0), rng.randf_range(100.0, 900.0), rng.randf_range(0.0, 900.0))
		var d: Vector3 = (w - o).normalized()
		var got: Variant = MapCurve.ray_hit(o, d, w.y)
		var want: Variant = _quad_hit(o, d, w.y, MapCurve.center)
		if got != want:
			hits = false
			why += " ray %s vs %s" % [got, want]
	MapCurve.k = k0
	MapUniforms.set_curve_k(k0)
	TestFixtures.check(res, "k 0: bend and unbend return the point and ray_hit is the plain plane hit, bit for bit",
		same and hits, why)


static func _case_round_trip(res: Dictionary) -> void:
	var k0: float = MapCurve.k
	MapCurve.set_amount(true, 1.0)
	var ys: Array[float] = [-64.0, MapConst.CURVE_REF_Y, 160.0, 300.0]
	var worst_u: float = 0.0
	var worst_r: float = 0.0
	var worst_a: float = 0.0
	var misses: int = 0
	for cc: Vector2 in [MapCurve.center, MapCurve.center + Vector2(1500.0, -800.0)]:
		var o: Vector3 = MapCurve.bend_about(Vector3(cc.x, 0.0, cc.y), cc) + Vector3(0.0, 900.0, 600.0)
		for i: int in 8:
			var dir: Vector2 = Vector2.from_angle(TAU * float(i) / 8.0 + 0.3)
			for dist: float in [0.0, 500.0, 1000.0, 2000.0, 3500.0]:
				for y: float in ys:
					var w: Vector3 = Vector3(cc.x + dir.x * dist, y, cc.y + dir.y * dist)
					var b: Vector3 = MapCurve.bend_about(w, cc)
					worst_u = maxf(worst_u, MapCurve.unbend_about(b, cc).distance_to(w))
					if dist > 1000.0:
						continue
					var hit: Variant = MapCurve.ray_hit_about(o, (b - o).normalized(), y, cc)
					if hit == null:
						misses += 1
						continue
					var miss: float = (hit as Vector2).distance_to(MapSpace.world_to_img(w))
					if cc == MapCurve.center:
						worst_r = maxf(worst_r, miss)
					else:
						worst_a = maxf(worst_a, miss)
	var o0: Vector3 = MapCurve.bend(_centre3(0.0)) + Vector3(0.0, 900.0, 600.0)
	var w0: Vector3 = Vector3(MapCurve.center.x - 400.0, 160.0, MapCurve.center.y - 700.0)
	var h0: Variant = MapCurve.ray_hit(o0, (MapCurve.bend(w0) - o0).normalized(), w0.y)
	var plain: float = (h0 as Vector2).distance_to(MapSpace.world_to_img(w0)) if h0 != null else INF
	MapCurve.k = k0
	MapUniforms.set_curve_k(k0)
	TestFixtures.check(res, "curvature 1: unbend undoes bend out to 3500 from the centre at every height",
		worst_u < 1e-3, "worst %f" % worst_u)
	TestFixtures.check(res, "curvature 1: ray_hit toward a bent point returns its image px, about center and about c",
		misses == 0 and worst_r < 1e-2 and worst_a < 1e-2 and plain < 1e-2,
		"misses %d center %f about %f ray_hit %f" % [misses, worst_r, worst_a, plain])


static func _case_column_prop(res: Dictionary) -> void:
	var xz: Vector2 = MapCurve.center + Vector2(-0.6, -0.8) * 2500.0
	var top: float = 140.0
	var w: Vector3 = Vector3(xz.x, top, xz.y)
	var gap: float = _terrain_vertex(w).distance_to(_prop_vertex(w))
	TestFixtures.check(res, "a terrain column top and a prop vertex at the same world point coincide", gap < 1e-4,
		"gap %f" % gap)
	var foot: Vector3 = MapCurve.bend(Vector3(xz.x, MapConst.CURVE_REF_Y, xz.y))
	var along: float = MapCurve.bend(w).distance_to(foot + (top - MapConst.CURVE_REF_Y) * MapCurve.up(xz))
	TestFixtures.check(res, "columns run along up through their CURVE_REF_Y point", along < 1e-4, "gap %f" % along)


static func _case_k_scale(res: Dictionary) -> void:
	var k0: float = MapCurve.k
	var xz: Vector2 = MapCurve.center + Vector2(800.0, -600.0)
	var d1: float = MapCurve.drop(xz)
	var u1: Vector3 = MapCurve.up(xz)
	MapCurve.k = 2.0 * k0
	var d2: float = MapCurve.drop(xz)
	var u2: Vector3 = MapCurve.up(xz)
	MapCurve.k = k0
	var t1: float = Vector2(u1.x, u1.z).length() / u1.y
	var t2: float = Vector2(u2.x, u2.z).length() / u2.y
	TestFixtures.check(res, "doubling k doubles the drop and the lean tangent",
		is_equal_approx(d2, 2.0 * d1) and is_equal_approx(t2, 2.0 * t1), "%f %f / %f %f" % [d1, d2, t1, t2])
	MapCurve.set_amount(true, 0.25)
	var quarter: bool = is_equal_approx(MapCurve.k, MapConst.CURVE_K * 0.5)
	MapCurve.set_amount(true, 1.0)
	var full: bool = is_equal_approx(MapCurve.k, MapConst.CURVE_K * 2.0)
	MapCurve.set_amount(false, 1.0)
	var off: bool = MapCurve.k == 0.0
	MapCurve.set_amount(true, 0.5)
	var u: Variant = MapUniforms.last(&"map_curve_k")
	var sent: bool = u is float and is_equal_approx(u as float, MapCurve.k)
	TestFixtures.check(res, "set_amount scales CURVE_K by 2a, off is 0, and writes map_curve_k",
		quarter and full and off and sent and is_equal_approx(MapCurve.k, MapConst.CURVE_K), str(u))


static func _case_to_model(res: Dictionary) -> void:
	var w: Vector3 = Vector3(0.0, -37.5, 0.0)
	var any: Vector3 = Vector3(4.0, -12.0, 9.0)
	var ok: bool = true
	var bases: Array[Basis] = [Basis.from_scale(Vector3(4.0, 0.9, 3.0)),
		Basis.from_euler(Vector3(0.2, 1.1, 0.0)) * Basis.from_scale(Vector3(2.5, 2.5, 2.5)),
		Basis.from_euler(Vector3(-0.15, -2.3, 0.0)) * Basis.from_scale(Vector3(1.5, 0.7, 2.0))]
	for b: Basis in bases:
		ok = ok and (b * _to_model(w, b)).is_equal_approx(w) and (b * _to_model(any, b)).is_equal_approx(any)
	TestFixtures.check(res, "to_model maps a world drop back through scaled and turned instance bases", ok, "")


static func _case_edge_fade(res: Dictionary) -> void:
	var inner: float = MapCurve.edge_fade(Vector2(800.0, 1500.0))
	var rim: float = MapCurve.edge_fade(Vector2(0.0, 1500.0))
	var half: float = MapCurve.edge_fade(Vector2(400.0, 1500.0))
	var corner: float = MapCurve.edge_fade(Vector2(400.0, 250.0))
	var axis: float = maxf(half, MapCurve.edge_fade(Vector2(2000.0, 250.0)))
	var far: Vector2 = Vector2(MapConst.IMG_W, MapConst.IMG_H)
	var ok: bool = inner == 0.0 and rim == 1.0 and absf(half - 0.5) < 0.01 and corner > axis + 0.01 \
		and MapCurve.edge_fade(far) == 1.0 and MapCurve.edge_fade(Vector2(MapConst.PLAY_RECT.get_center())) == 0.0
	TestFixtures.check(res, "edge_fade is 0 on the play rect, 1 at the image edge, half way in the band, round corners",
		ok, "%f %f %f corner %f axis %f" % [inner, rim, half, corner, axis])
	var c: Vector2 = Vector2(MapConst.PLAY_W, MapConst.PLAY_H) * 0.5
	var was: Vector2 = Vector2(MapCurve.fade_start, MapCurve.fade_end)
	MapCurve.fade_start = MapConst.FLAT_HORIZON
	MapCurve.fade_end = 2.0 * MapConst.FLAT_HORIZON
	var edge: float = MapCurve.fade(Vector2(-400.0, c.y))
	var mid: float = MapCurve.fade(c)
	MapCurve.fade_start = was.x
	MapCurve.fade_end = was.y
	TestFixtures.check(res, "MapCurve.fade takes the edge fade in the west pad band", absf(edge - 0.5) < 0.01 and mid == 0.0,
		"edge %f centre %f" % [edge, mid])


static func _case_uniform(res: Dictionary, cam: MapCamera) -> void:
	_zoom(cam, 1.0)
	var look: Vector3 = MapSpace.img_to_world(cam.target(), cam.ground_y(cam.target()))
	var u: Variant = MapUniforms.last(&"map_curve")
	var lr: float = minf(MapCamera.load_radius(cam.view_rect_img(), cam.target(), cam.view_margin_px),
		MapCamera.horizon_radius(cam.zoom(), MapCamera.edge_tilt(cam.target(), cam.zoom()).x))
	var ok: bool = u is Vector4 and is_equal_approx((u as Vector4).x, look.x) and is_equal_approx((u as Vector4).y, look.z) \
		and is_equal_approx((u as Vector4).w, lr) and is_equal_approx((u as Vector4).z, MapConst.HORIZON_FADE_START * lr) \
		and is_equal_approx(MapCurve.fade_end, lr)
	TestFixtures.check(res, "map_curve holds the target world xz and the load radius fade distances capped at the horizon",
		ok, "%s fade radius %f" % [u, lr])
	var before: Vector2 = Vector2(look.x, look.z)
	cam.set_target(cam.target() + Vector2(300.0, -200.0))
	cam.settle()
	var v: Variant = MapUniforms.last(&"map_curve")
	var moved: Vector2 = Vector2((v as Vector4).x, (v as Vector4).y) if v is Vector4 else before
	var at: Vector3 = MapSpace.img_to_world(cam.target(), 0.0)
	var follows: bool = moved != before and moved.is_equal_approx(Vector2(at.x, at.z)) and MapCurve.center.is_equal_approx(moved)
	TestFixtures.check(res, "set_target moves map_curve xy and MapCurve.center", follows, "%s %s" % [moved, MapCurve.center])
	cam.set_target(Vector2(MapConst.PLAY_RECT.get_center()))
	cam.settle()


#Rect of the four frustum corner rays on the flat plane at the target ground height.
static func _flat_rect(cam: MapCamera) -> Rect2:
	var view: Vector2 = cam.get_viewport().get_visible_rect().size
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	var tx: float = ty * view.x / view.y
	var p: float = _pose_pitch(cam)
	var y: float = cam.ground_y(cam.target())
	var r: Rect2 = Rect2()
	for i: int in CORNERS.size():
		var c: Vector2 = CORNERS[i]
		var q: Vector2 = MapSpace.plane_hit(cam.global_position, MapCamera.frustum_ray(p, c.x * tx, c.y * ty), y)
		r = Rect2(q, Vector2.ZERO) if i == 0 else r.expand(q)
	return r


#Pose pitch in radians at the camera target, with the resting edge tilt there.
static func _pose_pitch(cam: MapCamera) -> float:
	return deg_to_rad(MapCamera.view_pitch(cam.zoom(), cam.tilt_at(cam.target()).x))


static func _corner_misses(cam: MapCamera) -> int:
	var view: Vector2 = cam.get_viewport().get_visible_rect().size
	var ty: float = tan(deg_to_rad(MapConst.CAM_FOV) * 0.5)
	var tx: float = ty * view.x / view.y
	var p: float = _pose_pitch(cam)
	var n: int = 0
	for c: Vector2 in CORNERS:
		var d: Vector3 = MapCamera.frustum_ray(p, c.x * tx, c.y * ty).normalized()
		n += 1 if MapCurve.ray_hit(cam.global_position, d, cam.ground_y(cam.target())) == null else 0
	return n


static func _case_rect(res: Dictionary, cam: MapCamera) -> void:
	_zoom(cam, 1.0)
	var r: Rect2 = cam.view_rect_img()
	var flat: Rect2 = _flat_rect(cam)
	var eye: Vector2 = MapSpace.world_to_img(cam.global_position)
	var north: float = cam.target().y - r.position.y
	var finite: bool = r.position.is_finite() and r.end.is_finite()
	for q: Vector2 in [r.position, r.end]:
		finite = finite and absf(q.x - eye.x) <= MapCamera.RAY_MAX and absf(q.y - eye.y) <= MapCamera.RAY_MAX
	var fe: float = MapCurve.fade_end
	var t: Vector2 = cam.target()
	var in_fade: bool = r.position.y >= t.y - fe - 1.0 and r.end.y <= t.y + fe + 1.0 \
		and r.position.x >= t.x - fe - 1.0 and r.end.x <= t.x + fe + 1.0
	var why: String = "rect %s flat %s north %.1f misses %d fade_end %.1f" % [r, flat, north, _corner_misses(cam), fe]
	TestFixtures.check(res, "zoom 1 rect reaches over 800 north of the target and past the flat corner hits",
		north > 800.0 and r.position.y < flat.position.y - 1.0 and _corner_misses(cam) == 2, why)
	TestFixtures.check(res, "zoom 1 rect stays inside the fade end distance around the target", in_fade, why)
	TestFixtures.check(res, "zoom 1 rect stays within RAY_MAX of the eye", finite, str(r))
	_zoom(cam, 2.0)
	r = cam.view_rect_img()
	flat = _flat_rect(cam)
	var gap: float = maxf(maxf(absf(r.position.x - flat.position.x), absf(r.position.y - flat.position.y)),
		maxf(absf(r.end.x - flat.end.x), absf(r.end.y - flat.end.y)))
	var near: bool = _corner_misses(cam) == 0 and r.position.y < flat.position.y - 0.5 and r.end.y < flat.end.y \
		and gap < 0.05 * flat.size.length()
	why = "rect %s flat %s gap %.2f" % [r, flat, gap]
	TestFixtures.check(res, "zoom 2 rect has no horizon, reaches past the flat top and stays within 5% of it", near, why)
	_zoom(cam, MapConst.ZOOM_DEFAULT)


static func _case_picker(res: Dictionary, host: Node, cam: MapCamera) -> void:
	cam.field = MapCameraTests._flat_field(MapConst.WATER_H)
	_zoom(cam, 1.5)
	var picker: MapPicker = MapPicker.new()
	picker.camera = cam
	picker.levels = Image.create_empty(4, 4, false, Image.FORMAT_R8)
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var mid: Vector2 = picker.band_to_img(size * 0.5)
	var dm: float = mid.distance_to(cam.target())
	TestFixtures.check(res, "band centre picks the target", dm < 0.5, "%s vs %s" % [mid, cam.target()])
	var top: Vector2 = Vector2(size.x * 0.5, 10.0)
	var bent: Vector2 = picker.band_to_img(top)
	var flat: Vector2 = MapSpace.plane_hit(cam.project_ray_origin(top), cam.project_ray_normal(top), cam.ground_y(cam.target()))
	var farther: bool = bent.x >= 0.0 and bent.distance_to(cam.target()) > flat.distance_to(cam.target())
	TestFixtures.check(res, "a pick near the band top lands past the flat hit", farther, "%s flat %s" % [bent, flat])
	var w: Vector3 = MapSpace.img_to_world(cam.target() + Vector2(-300.0, -900.0), picker.surface_y(cam.target()))
	var sp: Variant = MapCurve.screen_point(cam, w)
	var back: Vector2 = picker.band_to_img(sp as Vector2) if sp != null else Vector2(-1.0, -1.0)
	var gap: float = back.distance_to(MapSpace.world_to_img(w))
	TestFixtures.check(res, "screen_point then a band pick returns the image px of the point", gap < 0.5,
		"%s vs %s gap %f" % [back, MapSpace.world_to_img(w), gap])
	picker.free()
	cam.field = MapCameraTests._flat_field(0.3)
	_zoom(cam, MapConst.ZOOM_DEFAULT)


static func _case_screen(res: Dictionary, cam: MapCamera) -> void:
	_zoom(cam, 1.0)
	var y: float = cam.ground_y(cam.target())
	var c: Vector2 = MapCurve.center
	var w: Vector3 = Vector3(c.x, y, c.y - 1500.0)
	var bent: Variant = MapCurve.screen_point(cam, w)
	var flat: Vector2 = cam.unproject_position(w)
	var lower: bool = bent != null and (bent as Vector2).y > flat.y
	TestFixtures.check(res, "a point 1500 out lands lower on screen than its flat projection", lower, "%s vs %s" % [bent, flat])
	var back: Variant = MapCurve.screen_point(cam, Vector3(c.x, y, c.y + 3000.0))
	TestFixtures.check(res, "a point behind the camera gives null", back == null, str(back))
	_zoom(cam, MapConst.ZOOM_DEFAULT)


static func _case_extent(res: Dictionary, cam: MapCamera) -> void:
	_zoom(cam, 1.0)
	var r: Rect2 = cam.view_rect_img()
	var north: float = cam.target().y - r.position.y
	TestFixtures.check(res, "zoom 1 view rect reaches 1500 north and no farther than the fade end",
		north >= 1500.0 and north <= MapCurve.fade_end + 1.0, "north %.1f fade_end %.1f" % [north, MapCurve.fade_end])
	var c: Vector2 = MapCurve.center
	var edge_a: float = MapLabels.horizon_alpha(Vector3(c.x, 0.0, c.y - north))
	var max_a: float = 0.0
	for px: float in MapConst.VIEW_DIST_PX:
		cam.set_view_margin(px)
		max_a = maxf(max_a, MapLabels.horizon_alpha(Vector3(c.x, 0.0, c.y - north)))
	cam.set_view_margin(MapConst.VIEW_DIST_PX[MapConst.VIEW_DIST_DEFAULT])
	TestFixtures.check(res, "zoom 1 a label on the horizon at the north rect edge is hidden at every view distance",
		edge_a == 0.0 and max_a == 0.0, "alpha %f highest %f north %.1f fade_end %.1f" % [edge_a, max_a, north, MapCurve.fade_end])
	_zoom(cam, MapConst.ZOOM_DEFAULT)


static func _case_label_fade(res: Dictionary, cam: MapCamera) -> void:
	_zoom(cam, 1.0)
	var c: Vector2 = MapCurve.center
	var at: float = MapLabels.horizon_alpha(Vector3(c.x, 0.0, c.y))
	var far: float = MapLabels.horizon_alpha(Vector3(c.x, 0.0, c.y - 0.9 * MapCurve.fade_end))
	var gone: float = MapLabels.horizon_alpha(Vector3(c.x, 0.0, c.y - MapCurve.fade_end))
	TestFixtures.check(res, "label horizon alpha is 1 at the target, under 1 at 0.9 of the fade end, 0 at the end",
		at == 1.0 and far < 1.0 and gone == 0.0, "%f %f %f" % [at, far, gone])
	var fracs: Array[float] = [0.1, 0.3, 0.5, 0.7, 0.9]
	var alphas: Array[float] = []
	var falls: bool = true
	var dx: float = 1.0 if c.x < MapConst.PLAY_W * 0.5 else -1.0
	for k: int in fracs.size():
		var d: float = lerpf(MapCurve.fade_start, MapCurve.fade_end, fracs[k])
		var a: float = MapLabels.horizon_alpha(Vector3(c.x + dx * d, 0.0, c.y))
		falls = falls and (k == 0 or a <= alphas[k - 1])
		alphas.append(a)
	TestFixtures.check(res, "label horizon alpha never rises along the fade ramp and sits strictly inside 0..1 at its middle",
		falls and alphas[2] > 0.0 and alphas[2] < 1.0, str(alphas))
	_zoom(cam, MapConst.ZOOM_DEFAULT)


static func _case_flat(res: Dictionary, cam: MapCamera) -> void:
	MapCurve.set_amount(false, 0.5)
	cam.curve_changed()
	var c: Vector2 = MapCurve.center
	var w: Vector3 = Vector3(c.x + 900.0, 12.0, c.y - 1300.0)
	var o: Vector3 = _centre3(500.0)
	var d: Vector3 = Vector3(0.6, -0.4, -0.3).normalized()
	var hit: Variant = MapCurve.ray_hit(o, d, 50.0)
	var flat: Vector2 = MapSpace.plane_hit(o, d, 50.0)
	var maths: bool = MapCurve.drop(Vector2(w.x, w.z)) == 0.0 and MapCurve.bend(w) == w and MapCurve.unbend(w) == w \
		and MapCurve.up(Vector2(w.x, w.z)).is_equal_approx(Vector3.UP) and hit != null \
		and (hit as Vector2).distance_to(flat) < 0.01 and is_finite(MapCurve.horizon_dist(520.0))
	TestFixtures.check(res, "k 0 is flat: no drop, UP normal, plane hits, finite horizon", maths, "%s vs %s" % [hit, flat])
	var u: Variant = MapUniforms.last(&"map_curve")
	var r: Rect2 = cam.view_rect_img()
	var finite: bool = u is Vector4 and (u as Vector4).is_finite() and r.position.is_finite() and r.end.is_finite() \
		and r.has_area() and MapUniforms.last(&"map_curve_k") == 0.0
	TestFixtures.check(res, "curvature off writes k 0 and keeps the fade distances and view rect finite", finite,
		"%s %s" % [u, r])
	MapCurve.set_amount(true, 0.5)
	cam.curve_changed()


static func _case_world_export(res: Dictionary, host: Node, cam: MapCamera) -> void:
	var names: Array[String] = []
	var probe: MapWorld = MapWorld.new()
	for p: Dictionary in probe.get_property_list():
		names.append(String(p["name"]))
	probe.free()
	var order: bool = names.find("Curvature") >= 0 and names.find("Curvature") < names.find("curvature_on") \
		and names.find("curvature_on") < names.find("curvature") and names.find("curvature") < names.find("Editor Preview")
	TestFixtures.check(res, "MapWorld Curvature group sits before Editor Preview", order, str(names.slice(0, 40)))
	var src: MapWorld = (load(WORLD_SCENE) as PackedScene).instantiate() as MapWorld
	var packed: PackedScene = PackedScene.new()
	var made: bool = src != null and src.curvature_on and is_equal_approx(src.curvature, 0.5)
	if src != null:
		src.curvature = 0.25
		made = made and packed.pack(src) == OK
		src.free()
	MapCurve.k = -1.0
	var world: MapWorld = packed.instantiate() as MapWorld if made else null
	var loaded_k: float = MapCurve.k
	var lk: Variant = MapUniforms.last(&"map_curve_k")
	var quarter: bool = world != null and is_equal_approx(loaded_k, MapConst.CURVE_K * 0.5) and lk is float \
		and is_equal_approx(lk, loaded_k)
	TestFixtures.check(res, "a World scene saved at curvature 0.25 halves k on load, before any _ready",
		made and quarter, "made %s k %f uniform %s" % [made, loaded_k, lk])
	var lr: float = NAN
	var w: float = NAN
	if world != null:
		host.add_child(world)
		var wc: MapCamera = world.get_node_or_null(^"Camera") as MapCamera
		var u: Variant = MapUniforms.last(&"map_curve")
		if wc != null and u is Vector4:
			lr = MapCamera.load_radius(wc.view_rect_img(), wc.target(), wc.view_margin_px)
			w = (u as Vector4).w
		MapTestFixtures.drop(world)
	TestFixtures.check(res, "the World camera's first map_curve.w is the load radius of its view rect at the loaded k",
		is_finite(lr) and absf(w - lr) < 0.01 * lr, "w %f load radius %f" % [w, lr])
	MapCurve.set_amount(true, 0.5)
	cam.curve_changed()


static func _case_cull(res: Dictionary) -> void:
	var layer: MapLayer = MapLayer.new()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	layer._setup(mi)
	var flat: MapLayer = MapLayer.new()
	flat._index = MapChunkIndex.new()
	flat._index.layer = &"ground"
	var fi: MeshInstance3D = MeshInstance3D.new()
	fi.mesh = BoxMesh.new()
	flat._setup(fi)
	var d: float = MapConst.CURVE_CULL_MARGIN
	var ref: float = MapConst.CURVE_REF_Y
	var h: float = maxf(maxf(0.5 + MapConst.CULL_RISE - ref, ref + 0.5), 0.0)
	var lean_box: AABB = AABB(Vector3(-0.5 - h, -0.5 - d, -0.5 - h), Vector3(1.0 + 2.0 * h, 1.0 + d + MapConst.CULL_RISE,
		1.0 + 2.0 * h))
	TestFixtures.check(res, "prop chunks cull in their AABB grown by the radial lean bound",
		is_equal_approx(d, 560.0) and mi.custom_aabb.is_equal_approx(lean_box) and is_zero_approx(mi.extra_cull_margin),
		"%s %f" % [mi.custom_aabb, mi.extra_cull_margin])
	TestFixtures.check(res, "ground and terrain chunks cull in their AABB grown by the radial lean bound",
		fi.custom_aabb.is_equal_approx(lean_box), str(fi.custom_aabb))
	var inst: MapInstanceLayer = MapInstanceLayer.new()
	var mmi: MultiMeshInstance3D = inst._instance(&"probe", BoxMesh.new(), null)
	TestFixtures.check(res, "instance layers cull with the 560 curve margin",
		is_equal_approx(mmi.extra_cull_margin, MapConst.CURVE_CULL_MARGIN), str(mmi.extra_cull_margin))
	mi.free()
	fi.free()
	inst.free()
	layer.free()
	flat.free()


static func _case_guild_cull(res: Dictionary) -> void:
	var box: MeshInstance3D = GuildHallMarker._make_box()
	TestFixtures.check(res, "the guild hall marker box culls with the curve margin",
		is_equal_approx(box.extra_cull_margin, MapConst.CURVE_CULL_MARGIN), str(box.extra_cull_margin))
	box.free()
	var walkers: GuildWalkers = GuildWalkers.new()
	var crowd: MultiMeshInstance3D = walkers._layer("probe", ArrayMesh.new(), false)
	TestFixtures.check(res, "guild walker layers cull with the curve margin",
		is_equal_approx(crowd.extra_cull_margin, MapConst.CURVE_CULL_MARGIN), str(crowd.extra_cull_margin))
	walkers.free()
	for f: String in ["GuildHall", "GuildRailLayer"]:
		var src: String = FileAccess.get_file_as_string("res://Scripts/Map/Guild/%s.gd" % f)
		TestFixtures.check(res, "%s meshes cull with the curve margin" % f,
			src.contains("mi.extra_cull_margin = MapConst.CURVE_CULL_MARGIN"), "")


static func _case_prop_h(res: Dictionary) -> void:
	var was: float = PixelMeshBuilder.h_peak
	var c: Color = Color(0.2, 0.4, 0.6, 0.3)
	var top: float = MapConst.PROP_H_MAX
	var hs: Array[float] = [PixelMeshBuilder.with_h(c, top * 0.5).a, PixelMeshBuilder.with_h(c, -5.0).a,
		PixelMeshBuilder.with_h(c, INF).a, PixelMeshBuilder.with_h(c, top * 1.5).a]
	TestFixtures.check(res, "with_h writes h / PROP_H_MAX: half is 0.5, negative and INF are 0, over the ceiling is 1",
		is_equal_approx(hs[0], 0.5) and hs[1] == 0.0 and hs[2] == 0.0 and hs[3] == 1.0, str(hs))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(1.0, top, 0.0), Vector3(0.0, top * 4.0, 1.0)])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([c, c, c])
	var t: Transform3D = Transform3D(Basis.from_scale(Vector3(1.0, 0.5, 1.0)), Vector3(5.0, 10.0, 7.0))
	var bent: BakeChunkMerge.Surf = BakeChunkMerge.Surf.new()
	bent.add(a, t, 0, 0.0, Vector2i(-1, -1))
	var kept: BakeChunkMerge.Surf = BakeChunkMerge.Surf.new()
	kept.add(a, t, 0, 0.0, Vector2i(-1, -1), true)
	var al: Array[float] = []
	for k: Color in bent.col:
		al.append(k.a)
	TestFixtures.check(res, "Surf.add writes COLOR.a as the placed height above the transform origin over PROP_H_MAX",
		al.size() == 3 and al[0] == 0.0 and is_equal_approx(al[1], 0.5) and al[2] == 1.0, str(al))
	var same: bool = kept.col.size() == 3
	for k: Color in kept.col:
		same = same and is_equal_approx(k.a, 0.3)
	TestFixtures.check(res, "Surf.add with keep_h keeps the source alpha", same, str(kept.col))
	PixelMeshBuilder.h_peak = was
	var index_path: String = MapData.BAKED_DIR + "props/foliage/index.tres"
	var idx: MapChunkIndex = load(index_path) as MapChunkIndex if ResourceLoader.exists(index_path) else null
	if idx == null or idx.paths.is_empty():
		TestFixtures.skip(res, "baked foliage chunk alpha", "needs the foliage bake")
		return
	var lo: float = INF
	var hi: float = -INF
	var tall: int = 0
	var n: int = 0
	for path: String in idx.paths:
		if n >= 1000:
			break
		var mesh: ArrayMesh = load(path) as ArrayMesh
		for s: int in mesh.get_surface_count() if mesh != null else 0:
			var cl: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
			if not (cl is PackedColorArray):
				continue
			for k: Color in cl as PackedColorArray:
				lo = minf(lo, k.a)
				hi = maxf(hi, k.a)
				tall += 1 if k.a >= 1.0 else 0
				n += 1
	TestFixtures.check(res, "baked foliage chunks carry COLOR.a heights in 0..1 from near 0, not all 1",
		n > 0 and lo >= 0.0 and hi <= 1.0 and lo < 0.05 and tall < n, "n %d lo %f hi %f tall %d" % [n, lo, hi, tall])


static func _case_shaders(res: Dictionary) -> void:
	var near: Array[String] = []
	for s: String in MAP_SHADERS:
		var place: String = "planet_place(" if s == "map_terrain" or s == "map_prop" else "planet_lean"
		MapTestFixtures.shader_calls(res, "%s places radially and fades at the image edge" % s, SHADER_DIR + s + ".gdshader",
			[place, "edge_fade("])
		var src: String = FileAccess.get_file_as_string(SHADER_DIR + s + ".gdshader")
		if src.contains("horizon_fade(") or src.contains("map_curve.z") or src.contains("map_curve.w"):
			near.append(s)
	var common: String = FileAccess.get_file_as_string(SHADER_DIR + "map_common.gdshaderinc")
	var gd_steps: RegExMatch = RegEx.create_from_string("for _i: int in (\\d+):").search(
		FileAccess.get_file_as_string("res://Scripts/Map/Core/MapCurve.gd"))
	var sh_steps: RegExMatch = RegEx.create_from_string("planet_unplace[\\s\\S]*?i < (\\d+);").search(common)
	TestFixtures.check(res, "planet_unplace runs as many Newton steps as MapCurve.unbend",
		gd_steps != null and sh_steps != null and gd_steps.get_string(1) == sh_steps.get_string(1),
		"%s %s" % [gd_steps.get_string(1) if gd_steps else "?", sh_steps.get_string(1) if sh_steps else "?"])
	if common.contains("horizon_fade") or common.contains("map_curve.z") or common.contains("map_curve.w"):
		near.append("map_common")
	TestFixtures.check(res, "no map shader fades by distance from the look point", near.is_empty(), ", ".join(near))
	for s: String in ["map_terrain", "map_ground", "map_prop"]:
		MapTestFixtures.shader_calls(res, "%s dithers in by map_fade" % s, SHADER_DIR + s + ".gdshader",
			["stream_dither(FRAGCOORD.xy, map_fade)", "discard;"])
	var whole: Array[String] = []
	for s: String in ["map_sprite", "map_water", "map_vehicle"]:
		if FileAccess.get_file_as_string(SHADER_DIR + s + ".gdshader").contains("stream_dither("):
			whole.append(s)
	TestFixtures.check(res, "fire, water and vehicle shaders draw outside the chunk stream and never dither",
		whole.is_empty(), ", ".join(whole))
	MapTestFixtures.shader_calls(res, "map_prop keeps structure vertices out of the stream dither",
		SHADER_DIR + "map_prop.gdshader", ["(int(v_tag.w) & STRUCT_BIT) == 0 && stream_dither("])
	MapTestFixtures.shader_calls(res, "map_common declares map_fade and the 4x4 Bayer dither",
		SHADER_DIR + "map_common.gdshaderinc", ["instance uniform float map_fade = 1.0;", "const float BAYER4[16]",
		"bool stream_dither(vec2 frag, float fade)"])
	MapTestFixtures.shader_calls(res, "map_common includes map_sky_common", SHADER_DIR + "map_common.gdshaderinc",
		["#include \"res://Scripts/Map/Shaders/map_sky_common.gdshaderinc\"", "global uniform vec4 map_curve;"])
	MapTestFixtures.shader_calls(res, "map_sky is a sky shader on the shared gradient", SHADER_DIR + "map_sky.gdshader",
		["shader_type sky", "sky_color_srgb("])
	MapTestFixtures.shader_calls(res, "map_common places about the water surface y", SHADER_DIR + "map_common.gdshaderinc",
		["const float MAP_CURVE_REF_Y = 77.0 / 255.0 * 160.0;", "vec3 planet_lean_y(float y, vec2 world_xz)",
		"vec3 planet_place(vec3 w)", "vec3 planet_unplace(vec3 p)"])
	TestFixtures.check(res, "map_common MAP_CURVE_REF_Y matches MapConst.CURVE_REF_Y",
		absf(77.0 / 255.0 * 160.0 - MapConst.CURVE_REF_Y) < 1e-5, str(MapConst.CURVE_REF_Y))
	MapTestFixtures.shader_calls(res, "map_vehicle tilts and maps back to model space", SHADER_DIR + "map_vehicle.gdshader",
		["planet_tilt(", "to_model("])
	MapTestFixtures.shader_calls(res, "map_ground divides the drop by the y column", SHADER_DIR + "map_ground.gdshader",
		["dot(m1, m1)"])
	MapTestFixtures.shader_calls(res, "map_sprite leans each vertex by its world height and drops through to_model",
		SHADER_DIR + "map_sprite.gdshader", ["\n\tfloat y = MODEL_MATRIX[3].y + dl + VERTEX.y * length(MODEL_MATRIX[1].xyz);\n",
		"\n\tvec3 w = vec3(0.0, d, 0.0) + planet_lean_y(y, v_xz);\n",
		"\n\tVERTEX += to_model(w, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz);\n"])
	var sprite: String = FileAccess.get_file_as_string(SHADER_DIR + "map_sprite.gdshader")
	TestFixtures.check(res, "map_sprite reads no block level for the lean and writes no COLOR",
		not sprite.is_empty() and not sprite.contains("map_block_level") and not sprite.contains("level_top_y(")
		and not sprite.contains("COLOR ="), "")
	MapTestFixtures.shader_calls(res, "map_common reads the curve k global", SHADER_DIR + "map_common.gdshaderinc",
		["global uniform float map_curve_k;"])
	TestFixtures.check(res, "map_common carries no prop height constant",
		not FileAccess.get_file_as_string(SHADER_DIR + "map_common.gdshaderinc").contains("PROP_H_MAX"), "")
	var pad_end: String = "const vec2 MAP_PAD_END = vec2(%.1f, %.1f);" % [MapConst.PAD_R, MapConst.PAD_B]
	var pad: String = "const vec2 MAP_PAD = vec2(%.1f, %.1f);" % [MapConst.PAD_L, MapConst.PAD_T]
	var img: String = "const vec2 MAP_IMG_SIZE = vec2(%.1f, %.1f);" % [MapConst.IMG_W, MapConst.IMG_H]
	MapTestFixtures.shader_calls(res, "map_common fades the pad bands in edge_fade and mirrors the pads",
		SHADER_DIR + "map_common.gdshaderinc", ["float edge_fade(vec2 img)", pad, pad_end])
	MapTestFixtures.shader_calls(res, "map_sky_common mirrors the image size",
		SHADER_DIR + "map_sky_common.gdshaderinc", [img])
	var named: Array[String] = []
	for s: String in MAP_SHADERS:
		if FileAccess.get_file_as_string(SHADER_DIR + s + ".gdshader").contains("PLANET_RADIUS"):
			named.append(s)
	if FileAccess.get_file_as_string(SHADER_DIR + "map_common.gdshaderinc").contains("PLANET_RADIUS"):
		named.append("map_common")
	TestFixtures.check(res, "no map shader names PLANET_RADIUS", named.is_empty(), ", ".join(named))


static func _subdiv(text: String, key: String) -> int:
	var re: RegEx = RegEx.create_from_string(key + " = (\\d+)")
	var m: RegExMatch = re.search(text)
	return int(m.get_string(1)) if m != null else 0


static func _case_scene(res: Dictionary) -> void:
	var text: String = FileAccess.get_file_as_string(WORLD_SCENE)
	var sky: bool = text.contains("background_mode = 2") and text.contains("[sub_resource type=\"Sky\"") \
		and text.contains("sky_material = ExtResource(") and text.contains("path=\"" + SKY_MATERIAL + "\"")
	TestFixtures.check(res, "World.tscn draws a sky from sky.tres", sky, "")
	var sw: int = _subdiv(text, "subdivide_width")
	var sd: int = _subdiv(text, "subdivide_depth")
	TestFixtures.check(res, "water plane is subdivided", sw >= 200 and sd >= 200, "%d x %d" % [sw, sd])
	var proj: String = FileAccess.get_file_as_string("res://project.godot")
	var glob: bool = proj.contains("\nmap_curve={\n\"type\": \"vec4\"") and MapUniforms.NAMES.has(&"map_curve")
	TestFixtures.check(res, "map_curve is a vec4 global in project.godot and MapUniforms.NAMES", glob, "")
	var kg: bool = proj.contains("\nmap_curve_k={\n\"type\": \"float\"") and MapUniforms.NAMES.has(&"map_curve_k")
	TestFixtures.check(res, "map_curve_k is a float global in project.godot and MapUniforms.NAMES", kg, "")
	var cv: Variant = (ProjectSettings.get_setting("shader_globals/map_curve", {}) as Dictionary).get("value")
	var fades: bool = cv is Vector4 and is_equal_approx((cv as Vector4).z, MapConst.FADE_DEFAULT.x) \
		and is_equal_approx((cv as Vector4).w, MapConst.FADE_DEFAULT.y)
	TestFixtures.check(res, "project.godot map_curve z and w are MapConst.FADE_DEFAULT", fades, str(cv))
	var kv: Variant = (ProjectSettings.get_setting("shader_globals/map_curve_k", {}) as Dictionary).get("value")
	TestFixtures.check(res, "project.godot map_curve_k is MapConst.CURVE_K",
		(kv is float or kv is int) and is_equal_approx(float(kv), MapConst.CURVE_K), str(kv))


static func _case_loads(res: Dictionary) -> void:
	for s: String in MAP_SHADERS + ["map_sky"]:
		var sh: Shader = load(SHADER_DIR + s + ".gdshader") as Shader
		TestFixtures.check(res, "%s loads with code" % s, sh != null and not sh.code.is_empty(), "")
	var mat: ShaderMaterial = ResourceLoader.load(SKY_MATERIAL) as ShaderMaterial
	var ok: bool = mat != null and mat.shader != null and mat.shader.resource_path == SHADER_DIR + "map_sky.gdshader"
	TestFixtures.check(res, "sky.tres is a ShaderMaterial on map_sky", ok, "")
