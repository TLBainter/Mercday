class_name MapGlowTests extends RefCounted
#Glow levels on the lighting setting: level constants, pool gain mirror, the shared fire orange, map_glow per level and
#zoom, the Environment pass per level and its fog threshold, the centre weight, the settlement light cases and no
#render token.
#Run: godot --headless --path . -- --map-glow-tests

const SH: String = "res://Scripts/Map/Shaders/"
const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_levels(res)
	_case_uniform(res)
	_case_environment(res)
	MapSettleLightCases.run_all(res)
	await _case_view(res, host)
	return TestFixtures.summarize(res, "MAP GLOW")


static func _case_levels(res: Dictionary) -> void:
	TestFixtures.check(res, "default, high and maximum match the AVERAGE, HIGH and ULTRA light tiers",
		MapConst.GLOW_DEFAULT == Q.AVERAGE and MapConst.GLOW_HIGH == Q.HIGH and MapConst.GLOW_MAXIMUM == Q.ULTRA)
	var inc: String = FileAccess.get_file_as_string(SH + "map_common.gdshaderinc")
	var gains: PackedStringArray = PackedStringArray()
	for g: float in MapConst.GLOW_POOL_GAIN:
		gains.append(String.num(g, 3) if g != floorf(g) else "%.1f" % g)
	var mirror: String = "float[5](%s)" % ", ".join(gains)
	TestFixtures.check(res, "shader pool gain mirrors MapConst", inc.contains(mirror), mirror)
	TestFixtures.check(res, "light_pool scales by the glow level gain",
		MapGlowCases._body(inc, "vec3 light_pool(").contains("GLOW_POOL_GAIN[clamp(map_light_quality, 0, 4)]"))
	var gain: PackedFloat32Array = MapConst.GLOW_POOL_GAIN
	TestFixtures.check(res, "pool gain rises per level, maximum about 1.5 x default",
		gain[0] == 0.0 and gain[1] < gain[2] and gain[2] < gain[3] and gain[3] < gain[4]
		and absf(gain[4] - gain[2] * 1.5) < 0.05, str(gain))
	_case_fire_orange(res, inc)


static func _case_fire_orange(res: Dictionary, inc: String) -> void:
	var fire: Color = shader_fire_orange(inc)
	var o: Color = MapNations.GLOW_ORANGE
	TestFixtures.check(res, "FIRE_ORANGE mirrors MapNations.GLOW_ORANGE",
		absf(fire.r - o.r) < 0.003 and absf(fire.g - o.g) < 0.003 and absf(fire.b - o.b) < 0.003, str(fire))
	var pool: String = MapGlowCases._body(inc, "vec3 light_pool(")
	TestFixtures.check(res, "light_pool adds FIRE_ORANGE, never the nation glow rgb",
		pool.contains("lit + FIRE_ORANGE * a * l * gain * map_night") and not pool.contains(".rgb"))
	var suorr: int = nation_id("Suorr")
	var glow: Color = MapNations.glow_color(suorr)
	var white: bool = glow.is_equal_approx(MapNations.GLOW_WHITE)
	var fire_pool: Color = fire * glow.a
	TestFixtures.check(res, "a Suorr fire pool tone is FIRE_ORANGE while Suorr glows white",
		suorr > 0 and white and fire_pool.is_equal_approx(fire), "suorr %d glow %s pool %s" % [suorr, glow, fire_pool])
	var emissive: String = MapGlowCases._body(inc, "vec3 light_emissive(")
	TestFixtures.check(res, "a Suorr lit window takes the nation glow at full night",
		emissive.contains("return mix(dark, glow.rgb, map_night);") and white)


#FIRE_ORANGE as written in map_common.
static func shader_fire_orange(inc: String) -> Color:
	return MapSettleLightCases.const_vec3(inc, "FIRE_ORANGE")


static func nation_id(short: String) -> int:
	for id: int in range(1, MapNations.COUNT + 1):
		if MapNations.short_name_of(id) == short:
			return id
	return 0


static func _case_uniform(res: Dictionary) -> void:
	var u: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		u.append(MapGlow.uniform_for(q, MapConst.ZOOM_MAX))
	TestFixtures.check(res, "no HDR boost at none and minimal", u[0].x == 0.0 and u[1].x == 0.0)
	TestFixtures.check(res, "boost at default, more at high and most at maximum",
		u[2].x > 0.0 and u[Q.HIGH].x > u[2].x and u[Q.ULTRA].x > u[Q.HIGH].x)
	TestFixtures.check(res, "centre band rides y at every level",
		u.all(func(v: Vector2) -> bool: return is_equal_approx(v.y, MapGlow.CENTRE_BAND)))
	TestFixtures.check(res, "zoom weight rises toward ZOOM_MAX",
		MapGlow.uniform_for(Q.ULTRA, MapConst.ZOOM_MIN).x < u[Q.ULTRA].x
		and is_equal_approx(MapGlow.zoom_weight(MapConst.ZOOM_MAX), 1.0))
	TestFixtures.check(res, "centre weight 1 at the centre, 0 at the band edge",
		is_equal_approx(MapGlow.centre_weight(Vector2(0.5, 0.5)), 1.0)
		and MapGlow.centre_weight(Vector2(0.5 + MapGlow.CENTRE_BAND, 0.5)) == 0.0)


static func _case_environment(res: Dictionary) -> void:
	var on: Array = []
	var counts: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		var env: Environment = Environment.new()
		MapGlow.apply_environment(env, q, 0.0)
		on.append(env.glow_enabled)
		var n: int = 0
		for i: int in 7:
			n += int(env.get_glow_level(i) > 0.0) if env.glow_enabled else 0
		counts.append(n)
	TestFixtures.check(res, "Environment glow off at none and minimal, on at default, high and maximum",
		on == [false, false, true, true, true], str(on))
	TestFixtures.check(res, "glow levels 1-3 at default, 1-4 at high and 1-5 at maximum",
		counts[2] == 3 and counts[3] == 4 and counts[4] == 5, str(counts))
	var clear: Environment = Environment.new()
	var foggy: Environment = Environment.new()
	MapGlow.apply_environment(clear, Q.ULTRA, 0.0)
	MapGlow.apply_environment(foggy, Q.ULTRA, 0.8)
	TestFixtures.check(res, "fog raises the glow threshold",
		foggy.glow_hdr_threshold > clear.glow_hdr_threshold and clear.glow_hdr_threshold >= 1.0
		and clear.glow_blend_mode == Environment.GLOW_BLEND_MODE_ADDITIVE)
	var prop: String = FileAccess.get_file_as_string(SH + "map_prop.gdshader")
	var sprite: String = FileAccess.get_file_as_string(SH + "map_sprite.gdshader")
	TestFixtures.check(res, "lit texels and flame cards take the HDR boost",
		prop.contains("ALBEDO *= 1.0 + glow_boost(SCREEN_UV) * lit_k;") and sprite.contains("ALBEDO *= 1.0 + glow_boost(SCREEN_UV);"))


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: int = GameSettings.map_light_quality
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var glow: MapGlow = view.get_node_or_null("Glow") as MapGlow
	var env: Environment = (view.get_node("Container/Viewport/World/Env") as WorldEnvironment).environment
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	if glow == null:
		TestFixtures.check(res, "MapView has a Glow child", false)
		MapTestFixtures.drop(view)
		return
	var tokens: Dictionary = gate._tokens.duplicate()
	var seen: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		GameSettings.set_map_light_quality(q, false)
		var u: Variant = MapUniforms.last(&"map_glow")
		var want: Vector2 = MapGlow.uniform_for(q, view.camera().zoom())
		seen.append([glow.level, env.glow_enabled, u is Vector2 and (u as Vector2).is_equal_approx(want)])
	TestFixtures.check(res, "lighting setting drives the glow level and Environment pass",
		seen == [[0, false, true], [1, false, true], [2, true, true], [3, true, true],
		[4, true, true]], str(seen))
	TestFixtures.check(res, "glow holds no gate token at any level", gate._tokens.keys() == tokens.keys(),
		"%s vs %s" % [gate._tokens.keys(), tokens.keys()])
	GameSettings.set_map_light_quality(saved, false)
	MapTestFixtures.drop(view)
