class_name MapSwayTests extends RefCounted
#Foliage sway on the particles setting: tier and radius per level and zoom, the shader radius cap, map_sway written on
#camera moves only, the wind offsets that hold still across a wind write, and the sway token from average up only while
#resident foliage lies within the radius.
#Run: godot --headless --path . -- --map-sway-tests

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_tiers(res)
	_case_shader(res)
	_case_rebase(res, host)
	await _case_view(res, host)
	return TestFixtures.summarize(res, "MAP SWAY")


static func _case_tiers(res: Dictionary) -> void:
	var far: Array = []
	var near: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		far.append(MapSway.tier_for(q, MapConst.ZOOM_MIN))
		near.append(MapSway.tier_for(q, MapConst.ZOOM_MAX))
	TestFixtures.check(res, "minimal off, low far tier only, average up near tier from SWAY_NEAR_ZOOM",
		far == [0, 1, 1, 1, 1] and near == [0, 1, 2, 2, 2], "far %s near %s" % [far, near])
	TestFixtures.check(res, "near tier starts at SWAY_NEAR_ZOOM",
		MapSway.tier_for(Q.AVERAGE, MapConst.SWAY_NEAR_ZOOM - 0.01) == 1
		and MapSway.tier_for(Q.AVERAGE, MapConst.SWAY_NEAR_ZOOM) == 2)
	var u_average: Vector4 = MapSway.uniform_for(Q.AVERAGE, 1.0, Vector2(10.0, 20.0))
	var u_ultra: Vector4 = MapSway.uniform_for(Q.ULTRA, 1.0, Vector2(10.0, 20.0))
	TestFixtures.check(res, "radius 600 px at average and 900 px at ultra, target in xy",
		u_average.z == 600.0 and u_ultra.z == 900.0 and u_average.x == 10.0 and u_average.y == 20.0, "%s %s" % [u_average, u_ultra])


static func _case_shader(res: Dictionary) -> void:
	var prop: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_prop.gdshader")
	var body: String = MapGlowCases._body(prop, "vec2 sway_offset(")
	TestFixtures.check(res, "sway skips past the radius and off tier",
		body.contains("map_sway.w < 0.5 || d >= map_sway.z") and body.contains("smoothstep(0.8 * map_sway.z, map_sway.z, d)"))
	TestFixtures.check(res, "gust noise scrolls along the wind, bend only at tier 2",
		body.contains("map_wind_scroll.xy + map_wind_dir * (TIME - map_wind_scroll.z) * SWAY_GUST_SPEED")
		and body.contains("if (map_sway.w > 1.5) {"))
	TestFixtures.check(res, "vertex applies the sway along the wind", prop.contains("VERTEX.xz += sway_offset("))


#A heading write rebases the gust scroll, drift and precipitation offsets: each shows the same offset just before and
#just after the write.
static func _case_rebase(res: Dictionary, host: Node) -> void:
	var wind: MapWind = MapTestFixtures.node(host, MapWind.new()) as MapWind
	var names: Array[StringName] = [&"map_wind_scroll", &"map_weather_drift_vel", &"map_precip_offset"]
	var before: Array = []
	for n: StringName in names:
		before.append(MapUniforms.last(n))
	var vels: Array[Vector2] = [wind._scroll_vel, wind._drift_vel, wind._precip_vel]
	var d: Vector2 = wind._written_dir()
	wind._write_dir(Vector2(-d.y, d.x) if d != Vector2.ZERO else Vector2.UP)
	var after: Array = []
	for n: StringName in names:
		after.append(MapUniforms.last(n))
	var t: float = (after[0] as Vector4).z
	var ok: bool = true
	var why: String = ""
	for i: int in names.size():
		var b: Vector4 = before[i]
		var a: Vector4 = after[i]
		var was: Vector2 = MapWind.offset_at(Vector4(b.x, b.y, (before[0] as Vector4).z, 0.0), vels[i], t)
		ok = ok and was.distance_to(Vector2(a.x, a.y)) < 0.001
		why += " %s %s->%s" % [names[i], was, Vector2(a.x, a.y)]
	TestFixtures.check(res, "a wind write moves no shader offset", ok and wind._scroll_vel.is_equal_approx(
		wind._written_dir() * MapWind.SWAY_GUST_SPEED), why)
	MapTestFixtures.drop(wind)


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: int = GameSettings.map_particles
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var sway: MapSway = view.get_node_or_null("Sway") as MapSway
	if sway == null:
		TestFixtures.check(res, "MapView has a Sway child", false)
		MapTestFixtures.drop(view)
		return
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	GameSettings.set_map_particles(Q.ULTRA, false)
	var before: Variant = MapUniforms.last(&"map_sway")
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	TestFixtures.check(res, "map_sway not rewritten while the camera rests", MapUniforms.last(&"map_sway") == before)
	cam.set_target(cam.target() + Vector2(300.0, 0.0))
	var after: Variant = MapUniforms.last(&"map_sway")
	TestFixtures.check(res, "camera move writes the new target",
		after is Vector4 and is_equal_approx((after as Vector4).x, cam.target().x), "%s -> %s" % [before, after])
	var held: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		GameSettings.set_map_particles(q, false)
		held.append(gate.is_held(MapSway.TOKEN))
	var near: bool = sway._foliage_near(cam.target(), MapConst.SWAY_RADIUS_PX[Q.ULTRA])
	TestFixtures.check(res, "sway token only from average up with foliage near",
		held == [false, false, near, near, near], "held %s foliage near %s" % [held, near])
	GameSettings.set_map_particles(Q.MINIMAL, false)
	var low: Variant = MapUniforms.last(&"map_sway")
	cam.set_target(cam.target() + Vector2(-300.0, 0.0))
	TestFixtures.check(res, "camera move at minimal leaves map_sway alone",
		low is Vector4 and (low as Vector4).w == 0.0 and MapUniforms.last(&"map_sway") == low, "%s" % [low])
	view.visible = false
	TestFixtures.check(res, "hidden map releases the sway token", not gate.is_held(MapSway.TOKEN))
	view.visible = true
	GameSettings.set_map_particles(saved, false)
	MapTestFixtures.drop(view)
