class_name MapHeatShimmerCases extends RefCounted
#Heat shimmer ripple: the Shimmer column, the shimmer shader, its gate and ripple size, the tier rule, and the shimmer
#quad over a pinned Heat Haze look and over a Heat Shimmer patch under the camera; patches spawned between minutes
#reaching the weather field, and the pollen motes a patch holds. Also the Sandstorm wall and the shot fade wait.
#Run from --map-weather-view-tests.

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality
const SH: String = "res://Scripts/Map/Shaders/"
const PATCH_R: float = 1500.0
const POLLEN_R: float = 260.0
const POLLEN_ZOOM: float = 1.5
const POLLEN_MIN_INSIDE: float = 300.0
#Field value indexes of values_at: layer 2 green is the shimmer, blue the pollen.
const FIELD_SHIMMER: int = 9
const FIELD_POLLEN: int = 10
const FIELD_PROBE_R: float = 120.0
#Least shift in screen px and least glare share of the full ripple.
const RIPPLE_MIN_PX: float = 6.0
const GLARE_MIN: float = 0.25
#Showcase sandstorm radius, the streak count in it that is too few for a wall, the least Sandstorm fog density, and the
#share of the low dust pool the haze sheets may take.
const SAND_R: float = 120.0
const SAND_FEW: float = 20.0
const SAND_FOG_MIN: float = 0.85
const SAND_SHEET_SHARE: float = 0.4


static func run_table(res: Dictionary) -> void:
	var kinds: MapWeatherKinds = MapWeatherKinds.load_default()
	var others: Array = kinds.ids().filter(func(k: StringName) -> bool:
		return k != &"heat_haze" and float(kinds.profile(k)["shimmer"]) != 0.0)
	TestFixtures.check(res, "Heat Haze alone carries the shimmer", float(kinds.profile(&"heat_haze")["shimmer"]) == 1.0
		and others.is_empty(), str(others))
	var half: Dictionary = MapWeatherKinds.lerp_look(kinds.profile(&"clear"), kinds.profile(&"heat_haze"), 0.5)
	TestFixtures.check(res, "a blend toward Heat Haze carries half the shimmer", is_equal_approx(float(half["shimmer"]), 0.5),
		str(half.get("shimmer")))
	var rule: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		rule.append(MapAtmosphere.shimmer_for(q, 1.0))
	TestFixtures.check(res, "shimmer only from average up and none under the floor",
		rule == [0.0, 0.0, 1.0, 1.0, 1.0]
		and MapAtmosphere.shimmer_for(Q.ULTRA, MapAtmosphere.SHIMMER_MIN * 0.5) == 0.0, str(rule))
	var sh: Shader = load(SH + "map_weather_shimmer.gdshader") as Shader
	var src: String = FileAccess.get_file_as_string(SH + "map_weather_shimmer.gdshader")
	TestFixtures.check(res, "shimmer shader loads, copies the screen and scales the shift by strength", sh != null
		and src.contains("hint_screen_texture") and src.contains("clamp(strength / full_at, 0.0, 1.0)")
		and src.contains("d > 0.0"))
	TestFixtures.check(res, "the ripple follows the field shimmer and keeps to land blocks", src.contains("shimmer_at(img)")
		and src.contains("land_at(img)") and src.contains("map_block_level") and src.contains("level < 2 ? 0.0 : 1.0"))
	_case_ripple_size(res, sh, src)
	_case_sand(res, kinds)
	_case_shot_fade(res)
	var rules: MapAtmosphereRules = MapAtmosphereRules.shared()
	var land: Array = []
	for n: String in ["Heat Shimmer", "Pollen", "Haar", "Sea Smoke"]:
		var i: int = rules.find(n)
		land.append(MapAtmoSim.land_only(rules.rules[i]) if i >= 0 else null)
	TestFixtures.check(res, "Heat Shimmer and Pollen are land only, Haar and Sea Smoke are not",
		land == [true, true, false, false], str(land))
	var post: String = FileAccess.get_file_as_string(SH + "map_weather_post.gdshader")
	TestFixtures.check(res, "the haze post quad stays free of the screen copy", not post.contains("hint_screen_texture"))


#A Heat Shimmer patch at its Peak reaches the full ripple, and the full ripple moves the ground by at least RIPPLE_MIN_PX
#with a warm glare of at least GLARE_MIN, so two frames a second apart differ plainly over hot land.
static func _case_ripple_size(res: Dictionary, sh: Shader, src: String) -> void:
	if sh == null:
		TestFixtures.check(res, "shimmer shader loads for its defaults", false)
		return
	var rules: MapAtmosphereRules = MapAtmosphereRules.shared()
	var i: int = rules.find("Heat Shimmer")
	var peak: float = float(rules.rules[i]["peak"]) if i >= 0 else 0.0
	var full_at: float = _uniform(src, "full_at")
	var amp: float = _uniform(src, "amp_px")
	var glare: float = _uniform(src, "glare")
	var speed: float = _uniform(src, "speed")
	TestFixtures.check(res, "a Heat Shimmer patch at its Peak gets the full ripple", peak > 0.0 and full_at > 0.0
		and peak >= full_at, "peak %.2f full_at %.2f" % [peak, full_at])
	TestFixtures.check(res, "the full ripple shifts the ground several px with a plain warm glare and moves each second",
		amp >= RIPPLE_MIN_PX and glare >= GLARE_MIN and speed > 0.0 and src.contains("TIME * speed"),
		"amp %.1f glare %.2f speed %.2f" % [amp, glare, speed])


#Sandstorm reads as a thick tan wall: the row carries dust and dense tan fog and no rain, and the dust pool lays haze
#sheets over the whole camera box that read the dust field per pixel, since a storm of showcase size holds only a few
#of the box spread streaks.
static func _case_sand(res: Dictionary, kinds: MapWeatherKinds) -> void:
	var p: Dictionary = kinds.profile(&"sandstorm")
	var fog: Vector4 = p["fog"]
	TestFixtures.check(res, "Sandstorm carries full dust, dense tan fog and no rain or snow",
		float(p["dust"]) == 1.0 and fog.w >= SAND_FOG_MIN and fog.x > fog.z and float(p["rain"]) == 0.0
		and float(p["snow"]) == 0.0, "dust %.2f fog %s rain %.2f" % [float(p["dust"]), fog, float(p["rain"])])
	var box: float = MapConst.PRECIP_BOX_PX
	var in_disc: float = MapConst.DUST_COUNT[3] * PI * SAND_R * SAND_R / (box * box)
	var src: String = FileAccess.get_file_as_string(SH + "map_weather_dust.gdshader")
	var grid: int = _const_int(src, "SHEET_GRID")
	var layers: int = _const_int(src, "SHEET_LAYERS")
	TestFixtures.check(res, "a showcase sandstorm holds few streaks, so the dust pool draws field read haze sheets",
		in_disc < SAND_FEW and grid > 0 and layers > 0 and src.contains("INSTANCE_ID < SHEET_IDS")
		and src.contains("precip_wet(v_img)") and src.contains("box_size / float(SHEET_GRID)"),
		"streaks in disc %.1f grid %d layers %d" % [in_disc, grid, layers])
	TestFixtures.check(res, "the haze sheets fit in the dust pool from low up, and scroll on their own",
		grid * grid * layers <= roundi(MapConst.DUST_COUNT[1] * SAND_SHEET_SHARE) and src.contains("TIME * run_px"),
		"sheets %d of %d" % [grid * grid * layers, MapConst.DUST_COUNT[1]])


#The first series image waits until no streamed chunk dithers in or out, so no fade stipple lies over the capture.
static func _case_shot_fade(res: Dictionary) -> void:
	var src: String = FileAccess.get_file_as_string("res://Scripts/Tools/MapShot.gd")
	var at: int = src.find("func _await_gate(")
	var body: String = src.substr(at, src.find("\nfunc ", at + 1) - at) if at >= 0 else ""
	TestFixtures.check(res, "map shots wait for streamed chunk fades before the first image", body.contains("is_fading()"))


static func _uniform(src: String, name: String) -> float:
	var key: String = "uniform float %s = " % name
	var at: int = src.find(key)
	return src.substr(at + key.length()).get_slice(";", 0).to_float() if at >= 0 else 0.0


static func _const_int(src: String, name: String) -> int:
	var at: int = src.find("const int %s = " % name)
	if at < 0:
		return 0
	var tail: String = src.substr(at + ("const int %s = " % name).length())
	return tail.get_slice(";", 0).to_int()


static func run_view(res: Dictionary, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim, cam: MapCamera,
		gate: MapRenderGate) -> void:
	var pools: MapWeatherPools = atm.pools
	TestFixtures.check(res, "shimmer quad rides the camera and draws ahead of the other transparent passes",
		pools.shimmer.get_parent() == cam and (pools.shimmer.material_override as ShaderMaterial).render_priority
		== Material.RENDER_PRIORITY_MIN)
	GameSettings.set_map_weather(Q.AVERAGE, false)
	atm.set_kind(&"sandstorm")
	TestFixtures.check(res, "no Heat Haze in the look: strength 0 and the quad hidden",
		float(pools.param(&"shimmer", &"strength")) == 0.0 and not pools.shimmer.visible)
	atm.set_kind(&"heat_haze")
	var average: bool = float(pools.param(&"shimmer", &"strength")) > 0.0 and pools.shimmer.visible
	GameSettings.set_map_weather(Q.LOW, false)
	var low: bool = not pools.shimmer.visible and float(pools.param(&"shimmer", &"strength")) == 0.0
	GameSettings.set_map_weather(Q.AVERAGE, false)
	TestFixtures.check(res, "pinned Heat Haze shows the shimmer at average and hides it at low", average and low)
	atm.release()
	if sim.atmo == null:
		TestFixtures.check(res, "simulation has an atmosphere layer", false)
		return
	var ri: int = sim.atmo.table.find("Heat Shimmer")
	var keep: Array[Dictionary] = sim.atmo.patches.duplicate()
	var keep_sys: Array[Dictionary] = sim.systems.duplicate()
	sim.systems.clear()
	sim.atmo.reset()
	var t: Vector2 = cam.target()
	MapShot._pose(cam, t, MapConst.ZOOM_MAX)
	weather.snap()
	var none: bool = float(atm.current_look().get("shimmer", 0.0)) == 0.0 and not pools.shimmer.visible
	var p: Dictionary = sim.atmo.spawn_at(ri, t, PATCH_R)
	p["i"] = 1.0
	p["i_prev"] = 1.0
	weather.snap()
	var s: float = float(pools.param(&"shimmer", &"strength"))
	TestFixtures.check(res, "a Heat Shimmer patch under the camera turns the ripple on and holds the token",
		ri >= 0 and none and s > 0.0 and pools.shimmer.visible and gate.is_held(MapAtmosphere.TOKEN),
		"rule %d none %s strength %.3f" % [ri, none, s])
	var framed: Rect2 = MapAtmosphere.framed_ground(cam, cam.ground_y(cam.target()))
	var held: float = _field_peak(weather, t, FIELD_SHIMMER)
	TestFixtures.check(res, "a patch placed inside the same minute reaches the field cells the ripple reads", held > 0.0,
		"field shimmer %.3f" % held)
	TestFixtures.check(res, "a settled field box keeps the framing that sized it", not weather.field.needs_box(framed),
		"%s in %s" % [framed, weather.field.box()])
	sim.atmo.reset()
	weather.snap()
	_case_pollen(res, weather, atm, sim, cam, t)
	sim.atmo.reset()
	weather.snap()
	TestFixtures.check(res, "the patch gone, the ripple goes", not pools.shimmer.visible
		and float(pools.param(&"shimmer", &"strength")) == 0.0)
	sim.atmo.patches.assign(keep)
	sim.systems.assign(keep_sys)


#A Pollen patch of the showcase radius spawned inside the same minute at ultra reaches the field and the pool spreads
#enough motes over the camera box that the patch's share of it holds a dense drift.
static func _case_pollen(res: Dictionary, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim, cam: MapCamera,
		t: Vector2) -> void:
	var ri: int = sim.atmo.table.find("Pollen")
	GameSettings.set_map_weather(Q.ULTRA, false)
	MapShot._pose(cam, t, POLLEN_ZOOM)
	weather.snap()
	var p: Dictionary = sim.atmo.spawn_at(ri, t, POLLEN_R)
	p["i"] = 1.0
	p["i_prev"] = 1.0
	weather.snap()
	var field: float = _field_peak(weather, t, FIELD_POLLEN)
	var box: float = float(atm.pools.param(&"pollen", &"box_size"))
	var n: int = atm.pools.shown_count(&"pollen")
	var inside: float = n * PI * POLLEN_R * POLLEN_R / maxf(box * box, 1.0)
	TestFixtures.check(res, "a Pollen patch placed inside the same minute reaches the field and holds a dense drift",
		ri >= 0 and field > 0.0 and atm.pools.pollen.visible and inside >= POLLEN_MIN_INSIDE,
		"rule %d field %.3f motes %d box %.0f inside %.0f" % [ri, field, n, box, inside])
	GameSettings.set_map_weather(Q.AVERAGE, false)
	MapShot._pose(cam, t, MapConst.ZOOM_MAX)


#Highest field value at index ch over a ring of points around image px t; 0 while the field is off.
static func _field_peak(weather: MapWeather, t: Vector2, ch: int) -> float:
	var best: float = 0.0
	for k: int in 9:
		var at: Vector2 = t if k == 0 else t + Vector2.from_angle(TAU * k / 8.0) * FIELD_PROBE_R
		var v: PackedFloat32Array = weather.field.values_at(at)
		if v.size() > ch:
			best = maxf(best, v[ch])
	return best
