class_name MapAtmosphereTests extends RefCounted
#Weather look layer: globals and setters, the grade term in day_night and the sky, the per point nation grade fields,
#tier counts and post quad rules, cloud zoom fade, fixed pool allocation across tiers, the weather token, and camera
#move writes.
#Run: godot --headless --path . -- --map-atmosphere-tests

const SH: String = "res://Scripts/Map/Shaders/"
const GLOBALS: Dictionary = {"map_weather_grade": "vec4", "map_flash": "vec4", "map_cloud_cover": "float",
	"map_fog": "vec4", "map_glow": "vec2", "map_sway": "vec4", "map_settle_light": "sampler2D",
	"map_night_late": "float", "map_wind_scroll": "vec4", "map_weather_grade_night": "vec4",
	"map_weather_drift_vel": "vec4", "map_precip_offset": "vec4", "map_nation_grade": "sampler2D",
	"map_nation_grade_night": "sampler2D"}
const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_globals(res)
	_case_shaders(res)
	_case_tier_rules(res)
	_case_dust_tints(res)
	await _case_view(res, host)
	return TestFixtures.summarize(res, "MAP ATMOSPHERE")


static func _case_globals(res: Dictionary) -> void:
	var proj: String = FileAccess.get_file_as_string("res://project.godot")
	var missing: Array = GLOBALS.keys().filter(func(k: String) -> bool:
		return not proj.contains("\n%s={\n\"type\": \"%s\"" % [k, GLOBALS[k]]) or not MapUniforms.NAMES.has(StringName(k)))
	TestFixtures.check(res, "weather, glow and sway globals declared and named", missing.is_empty(), str(missing))
	var keep: Array = [MapUniforms.last(&"map_weather_grade"), MapUniforms.last(&"map_cloud_cover"),
		MapUniforms.last(&"map_fog"), MapUniforms.last(&"map_flash")]
	MapUniforms.set_weather_grade(Vector4(0.5, 0.6, 0.7, 0.2))
	MapUniforms.set_cloud_cover(3.0)
	MapUniforms.set_fog(Vector4(0.1, 0.2, 0.3, 0.4))
	MapUniforms.set_flash(Vector4(1.0, 1.0, 1.0, 0.5))
	var ok: bool = MapUniforms.last(&"map_weather_grade") == Vector4(0.5, 0.6, 0.7, 0.2)
	ok = ok and is_equal_approx(float(MapUniforms.last(&"map_cloud_cover")), 1.0)
	ok = ok and MapUniforms.last(&"map_fog") == Vector4(0.1, 0.2, 0.3, 0.4)
	ok = ok and MapUniforms.last(&"map_flash") == Vector4(1.0, 1.0, 1.0, 0.5)
	TestFixtures.check(res, "weather setters write and clamp the cover", ok)
	MapUniforms.set_weather_grade(keep[0] if keep[0] is Vector4 else MapAtmosphere.IDENTITY_GRADE)
	MapUniforms.set_cloud_cover(float(keep[1]) if keep[1] != null else 0.0)
	MapUniforms.set_fog(keep[2] if keep[2] is Vector4 else Vector4.ZERO)
	MapUniforms.set_flash(keep[3] if keep[3] is Vector4 else Vector4.ZERO)
	_case_motion_globals(res)


static func _case_motion_globals(res: Dictionary) -> void:
	var names: Array[StringName] = [&"map_wind_scroll", &"map_weather_grade_night", &"map_weather_drift_vel",
		&"map_precip_offset"]
	var keep: Array = names.map(func(g: StringName) -> Variant: return MapUniforms.last(g))
	var v := Vector4(12345.5, -6789.25, 3.0, 0.125)
	_write_motion(v, v, v, v)
	var ok: bool = names.all(func(g: StringName) -> bool: return MapUniforms.last(g) == v)
	_write_motion(keep[0] if keep[0] is Vector4 else Vector4.ZERO,
		keep[1] if keep[1] is Vector4 else MapAtmosphere.IDENTITY_GRADE,
		keep[2] if keep[2] is Vector4 else Vector4.ZERO, keep[3] if keep[3] is Vector4 else Vector4.ZERO)
	TestFixtures.check(res, "wind scroll, night grade, drift velocity and precip offset setters write", ok)
	var roll: float = float(ProjectSettings.get_setting("rendering/limits/time/time_rollover_secs", 0.0))
	TestFixtures.check(res, "shader TIME rolls over once a day", is_equal_approx(roll, 86400.0), str(roll))
	var weather: int = AudioServer.get_bus_index(MapAudioBuses.WEATHER)
	TestFixtures.check(res, "weather bus holds a low-pass filter as effect 0", weather >= 0
		and AudioServer.get_bus_effect_count(weather) >= 1
		and AudioServer.get_bus_effect(weather, 0) is AudioEffectLowPassFilter)


static func _write_motion(scroll: Vector4, grade_night: Vector4, drift_vel: Vector4, precip: Vector4) -> void:
	MapUniforms.set_wind_scroll(scroll)
	MapUniforms.set_weather_grade_night(grade_night)
	MapUniforms.set_weather_drift_vel(drift_vel)
	MapUniforms.set_precip_offset(precip)


static func _case_shaders(res: Dictionary) -> void:
	var sky: String = FileAccess.get_file_as_string(SH + "map_sky_common.gdshaderinc")
	var inc: String = FileAccess.get_file_as_string(SH + "map_common.gdshaderinc")
	var both: bool = MapGlowCases._body(sky, "vec3 sky_zenith_srgb(").contains("weather_grade(")
	both = both and MapGlowCases._body(sky, "vec3 sky_horizon_srgb(").contains("weather_grade(")
	TestFixtures.check(res, "sky zenith and horizon take the weather grade", both)
	TestFixtures.check(res, "day_night takes the weather grade",
		MapGlowCases._body(inc, "vec3 day_night(").contains("return weather_grade("))
	var grade: String = MapGlowCases._body(sky, "vec3 weather_grade(")
	var with: String = MapGlowCases._body(sky, "vec3 grade_with(")
	TestFixtures.check(res, "grade blends day to night, multiplies and desaturates",
		grade.contains("mix(map_weather_grade, map_weather_grade_night") and with.contains("gr.a")
		and with.contains("max(gr.rgb") and with.contains("isnan(g)"))
	var at: String = MapGlowCases._body(sky, "vec3 weather_grade_at(")
	var nat: String = MapGlowCases._body(sky, "vec4 nation_grade_at(")
	TestFixtures.check(res, "the point grade reads the nation grade fields at the image point, mixed by map_night",
		at.contains("nation_grade_at(img)") and not at.contains("vec4 n = mix(map_nation_grade")
		and sky.contains("global uniform sampler2D map_nation_grade :")
		and sky.contains("global uniform sampler2D map_nation_grade_night :")
		and nat.contains("textureLod(map_nation_grade, uv") and nat.contains("textureLod(map_nation_grade_night, uv")
		and nat.contains("1.0 - g.a"))
	TestFixtures.check(res, "flash lights only within the strike radius and the sky takes the strike share",
		MapGlowCases._body(sky, "float flash_k_at(").contains("map_strike.xy")
		and MapGlowCases._body(sky, "float flash_k_at(").contains("map_strike.z")
		and MapGlowCases._body(sky, "vec3 sky_flash(").contains("map_flash.a * map_strike.w"))
	var light: String = MapGlowCases._body(sky, "vec3 flash_light(")
	TestFixtures.check(res, "flash light keeps its hue by scaling down the brightest channel instead of clipping",
		light.contains("flash_falloff(core)") and light.contains("/ max(1.0, max(o.r, max(o.g, o.b)))"))
	var flash: String = FileAccess.get_file_as_string(SH + "map_weather_flash.gdshader")
	TestFixtures.check(res, "screen flash blends over everything without adding",
		flash.contains("blend_mix") and flash.contains("depth_test_disabled") and flash.contains("map_flash.a")
		and flash.contains("glow.xy") and flash.contains("glow.w"))
	var bad: Array = ["map_cloud.gdshader", "map_weather_fog.gdshader", "map_weather_post.gdshader",
		"map_weather_flash.gdshader"].filter(
		func(f: String) -> bool: return not (load(SH + f) is Shader))
	TestFixtures.check(res, "cloud, fog and post shaders load", bad.is_empty(), str(bad))
	var post: String = FileAccess.get_file_as_string(SH + "map_weather_post.gdshader")
	TestFixtures.check(res, "post quad reads no screen copy", not post.contains("hint_screen_texture"))


static func _case_tier_rules(res: Dictionary) -> void:
	var counts: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		counts.append([MapAtmosphere.cloud_count(q, 0.5), MapAtmosphere.fog_count(q, 0.5)])
	TestFixtures.check(res, "minimal has no clouds or fog sheets, ultra the largest counts",
		counts[Q.MINIMAL] == [0, 0] and counts[Q.LOW][0] > 0 and counts[Q.LOW][1] > 0
		and counts[Q.ULTRA][0] >= counts[Q.HIGH][0] and counts[Q.HIGH][0] >= counts[Q.AVERAGE][0]
		and counts[Q.AVERAGE][0] >= counts[Q.LOW][0], str(counts))
	TestFixtures.check(res, "no cover or density, no instances",
		MapAtmosphere.cloud_count(Q.ULTRA, 0.0) == 0 and MapAtmosphere.fog_count(Q.ULTRA, 0.0) == 0)
	var clear: float = float(MapAtmosphere.kinds().profile(MapAtmosphere.CLEAR).get("cloud", 0.0))
	var vig: Array = [MapAtmosphere.vignette_for(Q.AVERAGE, 1.0, 1.0), MapAtmosphere.vignette_for(Q.ULTRA, clear, 0.0),
		MapAtmosphere.vignette_for(Q.ULTRA, clear + MapAtmosphere.VIGNETTE_FULL * 0.5, 0.0),
		MapAtmosphere.vignette_for(Q.ULTRA, 1.0, 0.0), MapAtmosphere.vignette_for(Q.ULTRA, 0.0, 1.0)]
	TestFixtures.check(res, "vignette only at ultra, 0 at clear cover, rising with cover or fog to full",
		vig[0] == 0.0 and vig[1] == 0.0 and is_equal_approx(vig[2], MapAtmosphere.VIGNETTE * 0.5)
		and is_equal_approx(vig[3], MapAtmosphere.VIGNETTE) and is_equal_approx(vig[4], MapAtmosphere.VIGNETTE), str(vig))
	TestFixtures.check(res, "cloud alpha 1 at ZOOM_MIN and 0 from CLOUD_FADE_ZOOM to ZOOM_MAX",
		is_equal_approx(MapAtmosphere.cloud_alpha(MapConst.ZOOM_MIN), 1.0)
		and MapAtmosphere.cloud_alpha(MapConst.CLOUD_FADE_ZOOM) == 0.0 and MapAtmosphere.cloud_alpha(MapConst.ZOOM_MAX) == 0.0)
	TestFixtures.check(res, "fog sheets thin with zoom",
		MapAtmosphere.fog_alpha(MapConst.ZOOM_MAX) < MapAtmosphere.fog_alpha(MapConst.ZOOM_MIN))
	var kinds: MapWeatherKinds = MapAtmosphere.kinds()
	TestFixtures.check(res, "twenty one table kinds with clear at identity", kinds.ids().size() == 21
		and kinds.profile(MapAtmosphere.CLEAR)["grade"] == MapAtmosphere.IDENTITY_GRADE, str(kinds.ids()))


#Ash carries its own dust tint, and a look that blends it in from a dustless look keeps that tint; Pollen draws motes,
#not dust.
static func _case_dust_tints(res: Dictionary) -> void:
	var kinds: MapWeatherKinds = MapAtmosphere.kinds()
	var sand: Vector3 = kinds.profile(&"sandstorm")["dust_tint"]
	var bad: Array = []
	var pollen: Dictionary = kinds.profile(&"pollen")
	TestFixtures.check(res, "pollen draws motes and no dust", float(pollen["dust"]) == 0.0 and float(pollen["pollen"]) > 0.0,
		str(pollen))
	for k: StringName in [&"ash"]:
		var own: Vector3 = kinds.profile(k)["dust_tint"]
		var mixed: Vector3 = MapWeatherKinds.lerp_look(kinds.scaled(&"clear", 1.0), kinds.scaled(k, 1.0), 0.3)["dust_tint"]
		if own.distance_to(sand) < 0.1 or mixed.distance_to(own) > 0.001:
			bad.append("%s %s %s" % [k, str(own), str(mixed)])
	TestFixtures.check(res, "ash draws dust in its own tint, apart from sandstorm", bad.is_empty(), str(bad))


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: int = GameSettings.map_weather
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var atm: MapAtmosphere = view.get_node_or_null("Atmosphere") as MapAtmosphere
	if atm == null:
		TestFixtures.check(res, "MapView has an Atmosphere child", false)
		MapTestFixtures.drop(view)
		return
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	var pools: MapWeatherPools = atm.pools
	var mm: MultiMesh = pools.clouds.multimesh
	var fm: MultiMesh = pools.fog.multimesh
	TestFixtures.check(res, "pools allocated at the ultra counts",
		mm.instance_count == MapConst.CLOUD_COUNT[Q.ULTRA] and fm.instance_count == MapConst.FOG_SHEET_COUNT[Q.ULTRA])
	TestFixtures.check(res, "pools sit in the world and the haze quad under the camera",
		pools.get_parent() == view.get_node("Container/Viewport/World")
		and pools.post.get_parent() == view.get_node("Container/Viewport/World/Camera"))
	atm.set_kind(&"heavy_rain")
	var seen: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		GameSettings.set_map_weather(q, false)
		seen.append([mm.visible_instance_count, fm.visible_instance_count, pools.post.visible,
			float(pools.param(&"clouds", &"flash_lit"))])
	var want: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		want.append([MapConst.CLOUD_COUNT[q], MapConst.FOG_SHEET_COUNT[q], q >= Q.AVERAGE,
			MapAtmosphere.FLASH_LIT if q == Q.ULTRA else 0.0])
	TestFixtures.check(res, "setting tiers set counts, post quad and flash lighting", seen == want, "%s want %s" % [seen, want])
	TestFixtures.check(res, "tier changes keep the same MultiMesh and size",
		pools.clouds.multimesh == mm and mm.instance_count == MapConst.CLOUD_COUNT[Q.ULTRA])
	TestFixtures.check(res, "heavy rain grade written at every tier",
		MapUniforms.last(&"map_weather_grade") == MapAtmosphere.kinds().profile(&"heavy_rain")["grade"])
	GameSettings.set_map_weather(Q.MINIMAL, false)
	TestFixtures.check(res, "minimal holds no weather token", not gate.is_held(MapAtmosphere.TOKEN))
	GameSettings.set_map_weather(Q.AVERAGE, false)
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	var near: bool = MapAtmosphere.cloud_alpha(cam.zoom()) > 0.0
	TestFixtures.check(res, "average rain holds the weather token while shown", gate.is_held(MapAtmosphere.TOKEN),
		"zoom %.2f clouds seen %s" % [cam.zoom(), near])
	view.visible = false
	TestFixtures.check(res, "hidden map releases the weather token", not gate.is_held(MapAtmosphere.TOKEN))
	view.visible = true
	TestFixtures.check(res, "unknown kind falls back to clear", not atm.set_kind(&"hail") and atm.kind == MapAtmosphere.CLEAR)
	TestFixtures.check(res, "clear: identity grade, no instances, no token",
		MapUniforms.last(&"map_weather_grade") == MapAtmosphere.IDENTITY_GRADE and mm.visible_instance_count == 0
		and fm.visible_instance_count == 0 and not pools.post.visible and not gate.is_held(MapAtmosphere.TOKEN))
	var before: Variant = pools.param(&"clouds", &"box_origin")
	cam.set_target(cam.target() + Vector2(400.0, 0.0))
	var after: Variant = pools.param(&"clouds", &"box_origin")
	TestFixtures.check(res, "camera move recentres the weather box by the move", before is Vector2 and after is Vector2
		and ((after as Vector2) - (before as Vector2)).distance_to(Vector2(400.0, 0.0)) < 40.0, "%s -> %s" % [before, after])
	TestFixtures.check(res, "atmosphere, glow and sway run no per frame process",
		not atm.is_processing() and not view.get_node("Glow").is_processing() and not view.get_node("Sway").is_processing())
	_check_framed_bend(res, cam)
	GameSettings.set_map_weather(saved, false)
	var post: Node = pools.post
	atm.queue_free()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	TestFixtures.check(res, "freeing the atmosphere frees its pools and haze quad",
		not is_instance_valid(pools) and not is_instance_valid(post))
	MapTestFixtures.drop(view)


#framed_ground at k 0 matches the flat plane rect; bent, the far corners reach past it and stay inside the reach cap.
static func _check_framed_bend(res: Dictionary, cam: Camera3D) -> void:
	var saved_k: float = MapCurve.k
	var gy: float = MapConst.CURVE_REF_Y
	MapCurve.k = 0.0
	var flat: Rect2 = MapAtmosphere.framed_ground(cam, gy)
	var want: Rect2 = _flat_framed(cam, gy)
	TestFixtures.check(res, "framed ground at curvature 0 equals the flat plane rect", flat.is_equal_approx(want),
		"%s want %s" % [flat, want])
	MapCurve.k = maxf(saved_k, MapConst.CURVE_K) * 4.0
	var bent: Rect2 = MapAtmosphere.framed_ground(cam, gy)
	MapCurve.k = saved_k
	var eye: Vector3 = cam.global_position
	var eye_img: Vector2 = MapSpace.world_to_img(eye)
	var look: Vector3 = -cam.global_transform.basis.z
	var cap_px: float = MapAtmosphere.FRAME_REACH * (eye.y - gy) / maxf(-look.y, 0.05) / MapConst.WORLD_PER_PX
	var far_flat: float = _far_corner(flat, eye_img)
	var far_bent: float = _far_corner(bent, eye_img)
	TestFixtures.check(res, "bent framed ground reaches past the flat rect inside the reach cap",
		far_bent > far_flat - 0.01 and far_bent <= cap_px * 1.02 + 1.0,
		"far %.1f flat %.1f cap %.1f" % [far_bent, far_flat, cap_px])


static func _flat_framed(cam: Camera3D, ground_y: float) -> Rect2:
	var eye: Vector3 = cam.global_position
	var look: Vector3 = -cam.global_transform.basis.z
	var reach: float = MapAtmosphere.FRAME_REACH * (eye.y - ground_y) / maxf(-look.y, 0.05)
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var r: Rect2 = Rect2()
	for i: int in 4:
		var d: Vector3 = cam.project_ray_normal(Vector2(float(i & 1), float(i >> 1)) * size)
		var s: float = (ground_y - eye.y) / d.y if d.y < -0.0001 else reach
		var p: Vector2 = MapSpace.world_to_img(eye + d * minf(s, reach))
		r = Rect2(p, Vector2.ZERO) if i == 0 else r.expand(p)
	return r


static func _far_corner(r: Rect2, from: Vector2) -> float:
	var far: float = 0.0
	for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		far = maxf(far, from.distance_to(c))
	return far
