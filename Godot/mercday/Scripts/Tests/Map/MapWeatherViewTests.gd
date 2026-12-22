class_name MapWeatherViewTests extends RefCounted
#Simulated weather on the map: dust and sea state columns, scaled and blended looks, the zoom gain, the dust pool, the
#sea state global and water storm term, the system masses pool, the sampled look and its crossfade, the wind heading,
#same kind strength fades, the weather shader compile, the sea footprint, the nation look return over the sea on a pan,
#pinned looks, token release on a hidden or locked map, the world sampled weather and strikes (MapWeatherWorldCases),
#the wind ease and gusts (MapWindGustCases), the storm eye and overlap looks (MapStormLookCases), the heat shimmer
#(MapHeatShimmerCases), and the MapShot system, season, hour and strike suffixes.
#Run: godot --headless --path . -- --map-weather-view-tests

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality
const PAN_SAMPLES: int = 12


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_table(res)
	_case_shaders(res)
	_case_shot(res)
	MapStormLookCases.run(res)
	MapHeatShimmerCases.run_table(res)
	MapWindGustCases.run(res, host)
	await _case_view(res, host)
	return TestFixtures.summarize(res, "MAP WEATHER VIEW")


static func _case_table(res: Dictionary) -> void:
	var kinds: MapWeatherKinds = MapWeatherKinds.load_default()
	var local: Array = []
	for r: Dictionary in MapAtmosphereRules.shared().rules:
		local.append(r["kind"])
	var dusty: Array = kinds.ids().filter(func(k: StringName) -> bool:
		return kinds.profile(k)["dust"] >= 0.5 and not local.has(k))
	var roughest: StringName = &"clear"
	for k: StringName in kinds.ids():
		if kinds.profile(k)["sea"] > kinds.profile(roughest)["sea"]:
			roughest = k
	TestFixtures.check(res, "sandstorm alone of the regional kinds carries dust and seastorm the roughest sea", dusty == [&"sandstorm"]
		and roughest == &"seastorm" and kinds.profile(&"clear")["sea"] == 0.0, "%s %s" % [dusty, roughest])
	var none: Dictionary = kinds.scaled(&"thunderstorm", 0.0)
	var full: Dictionary = kinds.scaled(&"thunderstorm", 1.0)
	TestFixtures.check(res, "strength 0 is the clear look and 1 the kind's own",
		none["grade"] == MapAtmosphere.IDENTITY_GRADE and none["rain"] == 0.0 and none["flash_rate"] == 0.0
		and full["grade"] == kinds.profile(&"thunderstorm")["grade"] and full["flash_rate"] == kinds.profile(&"thunderstorm")["flash_rate"])
	var half: Dictionary = kinds.scaled(&"heavy_rain", 0.5)
	TestFixtures.check(res, "half strength halves the amounts and quarters the flash rate",
		is_equal_approx(half["rain"], 0.5) and is_equal_approx(kinds.scaled(&"seastorm", 0.5)["flash_rate"],
		kinds.profile(&"seastorm")["flash_rate"] * 0.25), str(half["rain"]))
	var mid: Dictionary = MapWeatherKinds.lerp_look(kinds.profile(&"snow"), kinds.profile(&"heavy_rain"), 0.5)
	TestFixtures.check(res, "a blend sits between both looks", is_equal_approx(mid["snow"], 0.3) and is_equal_approx(mid["rain"], 0.5)
		and mid["fog"].is_equal_approx(kinds.profile(&"snow")["fog"].lerp(kinds.profile(&"heavy_rain")["fog"], 0.5)))
	TestFixtures.check(res, "zoom gain 0.35 at ZOOM_MIN and 1 at ZOOM_MAX",
		is_equal_approx(MapWeather.zoom_gain(MapConst.ZOOM_MIN), 0.35) and is_equal_approx(MapWeather.zoom_gain(MapConst.ZOOM_MAX), 1.0)
		and MapWeather.zoom_gain(1.5) > 0.35 and MapWeather.zoom_gain(1.5) < 1.0)
	var far: Dictionary = MapWeather.look_for(&"heavy_rain", 1.0, MapWeather.zoom_gain(MapConst.ZOOM_MIN))
	TestFixtures.check(res, "zoom gain scales the over camera amounts, not the grade or cover",
		is_equal_approx(far["rain"], 0.35) and far["grade"] == kinds.profile(&"heavy_rain")["grade"]
		and is_equal_approx(far["cloud"], kinds.profile(&"heavy_rain")["cloud"]), str(far["rain"]))
	var dust: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		dust.append(MapAtmosphere.dust_count(q, 1.0))
	TestFixtures.check(res, "dust: none at minimal, full sandstorm density only at ultra",
		dust[Q.MINIMAL] == 0 and dust[Q.LOW] > 0 and dust[Q.AVERAGE] > dust[Q.LOW] and dust[Q.ULTRA] == MapConst.DUST_COUNT[Q.ULTRA]
		and dust[Q.ULTRA] > dust[Q.AVERAGE], str(dust))
	var pollen: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		pollen.append(MapAtmosphere.pollen_count(q, 1.0))
	TestFixtures.check(res, "pollen: none at minimal or without pollen, full density only at ultra", pollen[Q.MINIMAL] == 0
		and pollen[Q.LOW] > 0 and pollen[Q.AVERAGE] > pollen[Q.LOW] and pollen[Q.ULTRA] == MapConst.POLLEN_COUNT[Q.ULTRA]
		and MapAtmosphere.pollen_count(Q.ULTRA, 0.0) == 0, str(pollen))
	var bloom: Dictionary = kinds.profile(&"pollen")
	TestFixtures.check(res, "the Pollen kind carries the motes and no dust", float(bloom.get("pollen", 0.0)) > 0.0
		and float(bloom.get("dust", 1.0)) == 0.0 and float(kinds.profile(&"clear")["pollen"]) == 0.0, str(bloom))
	TestFixtures.check(res, "pollen shader loads and rides the precip columns",
		load("res://Scripts/Map/Shaders/map_weather_pollen.gdshader") is Shader and FileAccess.get_file_as_string(
		"res://Scripts/Map/Shaders/map_weather_pollen.gdshader").contains("precip_vertex("))
	var sand: Vector4 = kinds.profile(&"sandstorm")["fog"]
	var clear: Vector4 = kinds.profile(&"clear")["fog"]
	var tint: Vector3 = kinds.profile(&"sandstorm")["dust_tint"]
	TestFixtures.check(res, "sandstorm dust tint sits by the sandstorm fog tint, away from the clear one",
		tint.distance_to(Vector3(sand.x, sand.y, sand.z)) < 0.25 and tint.distance_to(Vector3(clear.x, clear.y, clear.z)) > 0.2,
		str(tint))


static func _case_shaders(res: Dictionary) -> void:
	var proj: String = FileAccess.get_file_as_string("res://project.godot")
	TestFixtures.check(res, "map_sea_state declared and named", proj.contains("\nmap_sea_state={\n\"type\": \"vec4\"")
		and MapUniforms.NAMES.has(&"map_sea_state"))
	var keep: Variant = MapUniforms.last(&"map_sea_state")
	MapUniforms.set_sea_state(Vector4(10.0, 20.0, -5.0, 3.0))
	TestFixtures.check(res, "sea state setter clamps the state and radius",
		MapUniforms.last(&"map_sea_state") == Vector4(10.0, 20.0, 0.0, 1.0))
	MapUniforms.set_sea_state(keep if keep is Vector4 else Vector4.ZERO)
	var water: String = FileAccess.get_file_as_string("res://Scripts/Map/Shaders/map_water.gdshader")
	var storm: String = MapGlowCases._body(water, "float sea_storm(")
	TestFixtures.check(res, "water reads the sea state for whitecaps and a larger swell",
		storm.contains("map_sea_state") and water.contains("k *= 1.0 + WATER_STORM_SWELL * sea_storm(v_img)")
		and water.contains("float sea = low ||"))
	TestFixtures.check(res, "whitecaps run as crest streaks across the wind plus foam patches seen at any zoom",
		water.contains("WATER_CAP_STREAK") and water.contains("on_crest") and water.contains("* WATER_CAP_PATCH")
		and not water.contains("float sea = low || !shown || index < WATER_INDEX_MIN ? 0.0 : sea_storm(at) * lit"))
	var bad: Array = ["map_water.gdshader", "map_weather_dust.gdshader", "map_weather_mass.gdshader"].filter(
		func(f: String) -> bool: return not (load("res://Scripts/Map/Shaders/" + f) is Shader))
	TestFixtures.check(res, "water, dust and mass shaders load", bad.is_empty(), str(bad))
	_case_compile(res)


#Compiles every weather shader and the ground mist; a shader that fails to compile lists no uniforms. Every weather
#include must sit under one of them, so a broken include fails too. A local that shares a uniform name passes this
#compile but fails the GPU one, so no local in a shader or its includes may carry a uniform name.
static func _case_compile(res: Dictionary) -> void:
	var dir: String = "res://Scripts/Map/Shaders/"
	var shaders: Array = ["map_ground_mist.gdshader"]
	var incs: Array = []
	for f: String in DirAccess.get_files_at(dir):
		if f.begins_with("map_weather_") and f.ends_with(".gdshader"):
			shaders.append(f)
		elif f.begins_with("map_weather_") and f.ends_with(".gdshaderinc"):
			incs.append(f)
	var failed: Array = shaders.filter(func(f: String) -> bool:
		var s: Shader = load(dir + f) as Shader
		return s == null or s.get_shader_uniform_list().is_empty())
	TestFixtures.check(res, "every weather shader and the ground mist compile", shaders.size() >= 9 and failed.is_empty(),
		"%d shaders, failed %s" % [shaders.size(), failed])
	var reached: Array = []
	for f: String in shaders:
		reached.append_array(_includes_of(dir, f))
	var loose: Array = incs.filter(func(f: String) -> bool: return not reached.has(f))
	TestFixtures.check(res, "every weather include sits under a compiled shader", incs.size() >= 3 and loose.is_empty(),
		"%s" % [loose])
	var shadows: Array = []
	var decl := RegEx.create_from_string("^\\s+(?:float|int|bool|[iu]?vec[234]|mat[234])\\s+(\\w+)\\s*[=;]")
	for f: String in shaders:
		var s: Shader = load(dir + f) as Shader
		if s == null:
			continue
		var names: Array = s.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u["name"])
		for src: String in [f] + _includes_of(dir, f):
			for line: String in FileAccess.get_file_as_string(dir + src).split("\n"):
				var m: RegExMatch = decl.search(line)
				if m != null and names.has(m.get_string(1)):
					shadows.append("%s: %s in %s" % [f, m.get_string(1), src])
	TestFixtures.check(res, "no local in a weather shader or its includes shares a uniform name", shadows.is_empty(),
		str(shadows))


#Includes under shader f in dir, nested ones too, by file name.
static func _includes_of(dir: String, f: String) -> Array:
	var reached: Array = []
	var todo: Array = [f]
	while not todo.is_empty():
		for line: String in FileAccess.get_file_as_string(dir + str(todo.pop_back())).split("\n"):
			if line.begins_with("#include"):
				var inc: String = line.get_slice("\"", 1).get_file()
				if not reached.has(inc):
					reached.append(inc)
					todo.append(inc)
	return reached


static func _case_shot(res: Dictionary) -> void:
	var d: Dictionary = MapShot.parse("@100,200:system=seastorm@10,20,150,0.8;sandstorm@5,6,90,1:season=winter:hour=6")
	var sys: Array = d["systems"]
	TestFixtures.check(res, "system, season and hour suffixes parse", d["error"] == "" and sys.size() == 2
		and sys[0]["kind"] == &"seastorm" and sys[0]["at"] == Vector2(10.0, 20.0) and is_equal_approx(sys[0]["i"], 0.8)
		and d["min"] == MapShot.season_minute("winter", 6), str(d))
	var sk: Dictionary = MapShot.parse("@100,200:strike=150,250,400")
	TestFixtures.check(res, "a strike suffix parses and a bad one is refused", sk["error"] == ""
		and sk["strike"] == Vector3(150.0, 250.0, 400.0) and String(MapShot.parse("@1,2:strike=1,2")["error"]) != ""
		and String(MapShot.parse("@1,2:strike=1,2,0")["error"]) != "", str(sk))
	var date: Dictionary = TrynnCalendar.date_of(MapShot.season_minute("summer", -1))
	TestFixtures.check(res, "a season picks its middle month's 15th at noon", date["season"] == "summer" and date["day"] == 15
		and date["hour"] == MapShot.SEASON_HOUR, str(date))
	var bad: Array = ["@1,2:system=hail@1,2,3,0.5", "@1,2:system=snow@1,2,3", "@1,2:system=snow@1,2,3,2",
		"@1,2:season=monsoon", "@1,2:hour=24", "@1,2:season=winter:min=5", "@1,2:hour=3:night"].filter(
		func(l: String) -> bool: return String(MapShot.parse(l)["error"]) == "")
	TestFixtures.check(res, "bad system, season and hour suffixes refused", bad.is_empty(), str(bad))
	var gif: Dictionary = MapShot.parse(MapWeatherGifShot.point_spec(Vector2(100.0, 200.0)))
	TestFixtures.check(res, "weather GIF shots set the weather tier to ultra, so the shimmer and full pollen show",
		gif["error"] == "" and int(gif["wtier"]) == Q.ULTRA and int(gif["quality"]) == Q.ULTRA, str(gif))


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: int = GameSettings.map_weather
	GameSettings.set_map_weather(Q.AVERAGE, false)
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var weather: MapWeather = view.get_node_or_null("Weather") as MapWeather
	var atm: MapAtmosphere = view.get_node_or_null("Atmosphere") as MapAtmosphere
	var sim: MapWeatherSim = MapWeather.sim()
	if weather == null or atm == null or sim == null:
		TestFixtures.check(res, "MapView has a Weather child and a simulation", false)
		GameSettings.set_map_weather(saved, false)
		MapTestFixtures.drop(view)
		return
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	var mm: MultiMesh = weather.masses.mesh.multimesh
	TestFixtures.check(res, "dust, pollen and mass pools allocated once at their max counts",
		atm.pools.dust.multimesh.instance_count == MapConst.DUST_COUNT[Q.ULTRA] and mm.instance_count == MapConst.SYSTEM_MASS_MAX
		and atm.pools.pollen.multimesh.instance_count == MapConst.POLLEN_COUNT[Q.ULTRA])
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	var t: Vector2 = cam.target()
	var keep: Array[Dictionary] = sim.systems.duplicate()
	sim.systems.clear()
	sim.add_system(&"sandstorm", t, 200.0, 1.0)
	sim.add_system(&"fog", t + Vector2(3000.0, 0.0), 150.0, 0.8)
	MapShot._pose(cam, t, MapConst.ZOOM_MAX)
	weather.snap()
	TestFixtures.check(res, "the sample under the camera leads the look", weather.last_sample()["kind"] == &"sandstorm"
		and atm.kind == &"sandstorm" and not atm.pinned, str(weather.last_sample()))
	TestFixtures.check(res, "sandstorm shows dust at full zoom", atm.pools.shown_count(&"dust")
		== MapAtmosphere.dust_count(Q.AVERAGE, (atm.current_look()["precip_peak"] as Vector3).z) and atm.pools.dust.visible)
	TestFixtures.check(res, "a sampled sandstorm draws its dust in the dust kind tint, not the frame fog blend",
		(atm.pools.param(&"dust", &"dust_tint") as Vector3).distance_to(MapAtmosphere.kinds().profile(&"sandstorm")["dust_tint"])
		< 0.005, str(atm.pools.param(&"dust", &"dust_tint")))
	sim.systems.clear()
	sim.add_system(&"sandstorm", t, 200.0, 1.0)
	sim.add_system(&"fog", t + Vector2(3000.0, 0.0), 150.0, 0.8)
	weather.place_masses(sim, CampaignClock.now())
	weather.masses.settle()
	TestFixtures.check(res, "a curtain system takes two mass slots and a cloud only one", mm.visible_instance_count == 3,
		str(mm.visible_instance_count))
	var heading: Vector2 = (view.get_node("VehicleRig") as MapVehicleRig).wind().heading_goal()
	TestFixtures.check(res, "the wind heading follows the climate wind", heading != Vector2.ZERO, str(heading))
	var near: float = float(atm.current_look()["dust"])
	MapShot._pose(cam, t, MapConst.ZOOM_MIN)
	weather.snap()
	TestFixtures.check(res, "zooming out thins the over camera dust", float(atm.current_look()["dust"]) < near,
		"%s -> %s" % [near, atm.current_look()["dust"]])
	MapShot._pose(cam, t, MapConst.ZOOM_MAX)
	sim.systems.clear()
	sim.add_system(&"seastorm", t, 220.0, 1.0)
	weather.sample()
	var sea: Vector4 = weather.sea_target(sim, t, CampaignClock.now(), false)
	TestFixtures.check(res, "a new kind crossfades and only the fade runs _process", weather.is_fading()
		and weather.is_processing(), "kind %s" % atm.kind)
	TestFixtures.check(res, "seastorm aims the sea state at its centre", is_equal_approx(sea.w, 1.0)
		and sea.z > 0.0 and Vector2(sea.x, sea.y).is_equal_approx(t), str(sea))
	weather._process(MapConst.WEATHER_FADE_S * 0.25)
	var during: bool = weather.is_fading() and atm.kind == &"seastorm"
	var took: float = _ease_out(weather, MapConst.WEATHER_FADE_S * 4.0)
	TestFixtures.check(res, "the fade ends on the target look", during and not weather.is_fading()
		and not weather.is_processing() and is_equal_approx(float(atm.current_look()["sea"]),
		float(weather.target_look()["sea"])), "took %.1f s during %s sea %s to %s" % [took, during,
		atm.current_look()["sea"], weather.target_look()["sea"]])
	weather.sample()
	sea = MapUniforms.last(&"map_sea_state")
	TestFixtures.check(res, "a fully shown seastorm keeps its sea inside the footprint", is_equal_approx(sea.w, 1.0)
		and sea.z > 0.0 and Vector2(sea.x, sea.y).is_equal_approx(t), str(sea))
	var full_rain: float = float(atm.current_look()["rain"])
	sim.systems[0]["i"] = 0.5
	sim.systems[0]["i_prev"] = 0.5
	weather.sample()
	var eased: bool = weather.is_fading() and weather.is_processing() \
		and is_equal_approx(float(atm.current_look()["rain"]), full_rain)
	weather._process(MapConst.PRECIP_FADE_S * 0.1)
	var half_rain: float = float(atm.current_look()["rain"])
	_ease_out(weather, MapConst.WEATHER_FADE_S * 4.0)
	var target: float = float(weather.target_look()["rain"])
	TestFixtures.check(res, "a strength change of the same kind fades instead of stepping", eased and half_rain < full_rain
		and half_rain > target and not weather.is_fading() and is_equal_approx(float(atm.current_look()["rain"]), target),
		"%s %s %s" % [full_rain, half_rain, target])
	_case_rain_clears(res, weather, atm, sim, t)
	_case_smooth(res, weather, atm, sim, cam, t)
	_case_nation_pan(res, view, weather, atm, sim, cam)
	MapShot._pose(cam, t, MapConst.ZOOM_MAX)
	sim.systems.clear()
	sim.add_system(&"seastorm", t, 220.0, 1.0)
	sim.systems[0]["i"] = 1.0
	weather.snap()
	TestFixtures.check(res, "visible masses hold their token", gate.is_held(MapWeather.TOKEN))
	var timer: Timer = weather.get_child(0) as Timer
	view.set_locked(true)
	var locked_ok: bool = weather.masses.visible and not gate.is_held(MapWeather.TOKEN) and timer.is_stopped()
	view.set_locked(false)
	TestFixtures.check(res, "a locked map stops the sample timer and drops the masses token but keeps them in view",
		locked_ok and weather.masses.visible and gate.is_held(MapWeather.TOKEN) and not timer.is_stopped())
	GameSettings.set_map_weather(Q.MINIMAL, false)
	TestFixtures.check(res, "minimal hides the masses and drops their token", not weather.masses.visible
		and not gate.is_held(MapWeather.TOKEN))
	GameSettings.set_map_weather(Q.AVERAGE, false)
	atm.set_kind(&"snow")
	weather.snap()
	TestFixtures.check(res, "a pinned kind ignores the sampled look", atm.kind == &"snow" and atm.pinned)
	atm.release()
	weather.snap()
	TestFixtures.check(res, "release returns the look to the sample", atm.kind == &"seastorm" and not atm.pinned,
		"kind %s pinned %s" % [atm.kind, atm.pinned])
	weather.sample()
	view.visible = false
	TestFixtures.check(res, "hidden map: no timer, no fade, no masses token", not weather.is_processing()
		and not gate.is_held(MapWeather.TOKEN) and weather.get_child(0) is Timer and (weather.get_child(0) as Timer).is_stopped())
	view.visible = true
	MapWeatherWorldCases.run(res, view, weather, atm, sim)
	MapHeatShimmerCases.run_view(res, weather, atm, sim, cam, gate)
	sim.systems.assign(keep)
	GameSettings.set_map_weather(saved, false)
	MapTestFixtures.drop(view)


#Eased look, vignette, precipitation box, intensity and sea state: none of them steps.
static func _case_smooth(res: Dictionary, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim, cam: MapCamera,
		t: Vector2) -> void:
	weather.retarget(MapWeather.look_for(&"heavy_rain", 0.2, 1.0), &"heavy_rain")
	_ease_out(weather, MapConst.WEATHER_FADE_S * 4.0)
	var prev: float = float(weather.shown_look()["rain"])
	var rising: bool = true
	var stalls: int = 0
	for k: int in 8:
		weather.retarget(MapWeather.look_for(&"heavy_rain", 0.3 + 0.1 * k, 1.0), &"heavy_rain")
		var start: float = prev
		for f: int in 15:
			weather._process(1.0 / 30.0)
			var now_rain: float = float(weather.shown_look()["rain"])
			rising = rising and now_rain >= prev - 1e-6
			prev = now_rain
		stalls += 1 if prev <= start + 1e-4 else 0
	TestFixtures.check(res, "a target moved on every sample keeps the look moving toward it", rising and stalls == 0,
		"stalls %d last %.3f" % [stalls, prev])
	weather.retarget(MapWeather.look_for(MapAtmosphere.CLEAR, 1.0, 1.0), MapAtmosphere.CLEAR)
	_ease_out(weather, MapConst.WEATHER_FADE_S * 4.0)
	weather.retarget(MapWeather.look_for(&"thunderstorm", 1.0, 1.0), &"thunderstorm")
	weather._process(1.0 / 30.0)
	var look: Dictionary = weather.shown_look()
	var vig: float = MapAtmosphere.vignette_for(Q.ULTRA, float(look.get("cloud", 0.0)),
		(look.get("fog", Vector4.ZERO) as Vector4).w)
	TestFixtures.check(res, "the vignette starts near 0 when a storm fades in", vig < 0.05, str(vig))
	var mid: float = lerpf(MapConst.ZOOM_MIN, MapConst.ZOOM_MAX, 0.5)
	var step: float = (MapConst.ZOOM_MAX - MapConst.ZOOM_MIN) * 0.02
	var edges: Array = []
	for z: float in [mid, mid + step, mid - step, mid]:
		MapShot._pose(cam, t, z)
		atm._on_moved()
		edges.append(float(atm.pools.param(&"rain", &"box_size")))
	TestFixtures.check(res, "a small zoom either way keeps the precipitation box", edges.count(edges[0]) == edges.size(),
		str(edges))
	MapShot._pose(cam, t, MapConst.ZOOM_MIN)
	atm._on_moved()
	atm.pools.settle_box()
	var sys: Dictionary = {"i_prev": 0.2, "i": 0.8, "r_prev": 100.0, "r": 140.0}
	var keep_step: int = sim.step
	var before: Vector2 = Vector2(sim.i_at(sys, sim.minute() + MapWeatherSim.STEP_MINUTES - 1),
		sim.r_at(sys, sim.minute() + MapWeatherSim.STEP_MINUTES - 1))
	sim.step += 1
	sys["i_prev"] = sys["i"]
	sys["r_prev"] = sys["r"]
	sys["i"] = 0.5
	sys["r"] = 90.0
	var after: Vector2 = Vector2(sim.i_at(sys, sim.minute()), sim.r_at(sys, sim.minute()))
	sim.step = keep_step
	TestFixtures.check(res, "intensity and radius run on across an hour step", absf(after.x - before.x) < 0.02
		and absf(after.y - before.y) < 1.0, "%s -> %s" % [before, after])
	sim.systems.clear()
	var r: float = 200.0
	var sea: Array = []
	for d: float in [2.98, 3.0, 3.02]:
		sim.systems.clear()
		sim.add_system(&"seastorm", t + Vector2(r * d, 0.0), r, 1.0)
		sea.append(weather.sea_target(sim, t, sim.minute(), false).w)
	TestFixtures.check(res, "the sea state runs to 0 as a storm reaches three radii", float(sea[0]) < 0.01
		and float(sea[1]) == 0.0 and float(sea[2]) == 0.0, str(sea))


#Camera pan from the Cyfrolaef interior out over the Marric Sea in heavy rain, sampled at 2 Hz: over the sea the frame
#grades, fog, rain tint and flash colour ease back to the weather kind's own, and the pan back eases the nation look in.
static func _case_nation_pan(res: Dictionary, view: MapView, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim,
		cam: MapCamera) -> void:
	var look: MapNationLook = view.get_node_or_null("NationLook") as MapNationLook
	if look == null:
		TestFixtures.check(res, "MapView has NationLook", false)
		return
	var cy: int = MapAmbienceTable.nation_id("Cyfrolaef")
	var land: Vector2 = Vector2(1481.0, 1569.0)
	var sea: Vector2 = Vector2(847.0, 2367.0)
	var plain: Dictionary = MapNationLook.parts_of(MapNationLookTable.plain())
	var cy_parts: Dictionary = MapNationLook.parts_of(MapNationLookTable.shared().look_of(cy))
	sim.systems.clear()
	sim.add_system(&"heavy_rain", land.lerp(sea, 0.5), 2400.0, 1.0)
	MapShot._pose(cam, land, MapConst.ZOOM_MAX)
	weather.snap()
	look.snap()
	var start: bool = (look.nation == cy and MapNationLook.same_look(look.current(), cy_parts)
		and MapData.nation_at_img(sea) == 0)
	var out_n: int = _pan(weather, look, cam, land, sea, 0)
	var shown: Dictionary = atm.current_look()
	var grade: Vector4 = shown.get("grade", MapAtmosphere.IDENTITY_GRADE)
	var tint: Vector3 = shown.get("rain_tint", MapAtmosphere._vec3(MapWeatherKinds.RAIN_TINT))
	var day_u: Variant = MapUniforms.last(&"map_weather_grade")
	var night_u: Variant = MapUniforms.last(&"map_weather_grade_night")
	var fog_u: Variant = MapUniforms.last(&"map_fog")
	var tint_u: Variant = MapUniforms.last(&"map_rain_tint")
	var out_max: int = MapNationLook.SEA_CONFIRM_SAMPLES + 16
	TestFixtures.check(res, "a rainy pan from Cyfrolaef over the sea eases grade, fog, rain tint and flash back within %d samples"
		% out_max, start and out_n >= 0 and out_n <= out_max and MapNationLook.same_look(look.current(), plain)
		and day_u is Vector4 and (day_u as Vector4).is_equal_approx(grade)
		and night_u is Vector4 and (night_u as Vector4).is_equal_approx(grade)
		and fog_u is Vector4 and (fog_u as Vector4).is_equal_approx(shown.get("fog", Vector4.ZERO))
		and tint_u is Vector3 and (tint_u as Vector3).is_equal_approx(tint)
		and atm.lightning != null and atm.lightning.color.is_equal_approx(MapLightning.COLOR),
		"start %s samples %d grade %s/%s want %s fog %s tint %s" % [start, out_n, day_u, night_u, grade, fog_u, tint_u])
	var in_n: int = _pan(weather, look, cam, sea, land, cy)
	var in_max: int = MapNationLook.CONFIRM_SAMPLES + 16
	TestFixtures.check(res, "the pan back over Cyfrolaef eases its look in within %d samples" % in_max,
		in_n >= 0 and in_n <= in_max and MapNationLook.same_look(look.current(), cy_parts), "samples %d" % in_n)


#Pans the camera from a to b over PAN_SAMPLES 2 Hz samples, then holds at b; returns the samples at b until the look
#settles on nation id, or -1. The weather fade runs out at the end.
static func _pan(weather: MapWeather, look: MapNationLook, cam: MapCamera, a: Vector2, b: Vector2, id: int) -> int:
	for k: int in range(1, PAN_SAMPLES + 1):
		MapShot._pose(cam, a.lerp(b, float(k) / PAN_SAMPLES), MapConst.ZOOM_MAX)
		_tick(weather, look)
	for n: int in 40:
		if look.nation == id and not look.is_easing():
			_ease_out(weather, MapConst.WEATHER_FADE_S * 4.0)
			return n
		_tick(weather, look)
	return -1


#One weather sample, then half a second of the look ease and weather fade at 30 Hz.
static func _tick(weather: MapWeather, look: MapNationLook) -> void:
	weather.sample()
	var dt: float = 1.0 / 30.0
	for i: int in roundi(30.0 / MapWeather.SAMPLE_HZ):
		if look.is_easing():
			look.step(dt)
		if weather.is_processing():
			weather._process(dt)


#Steps _process at 30 Hz until the ease ends or max_s passes; returns the seconds taken.
static func _ease_out(weather: MapWeather, max_s: float) -> float:
	var step: float = 1.0 / 30.0
	var took: float = 0.0
	while weather.is_processing() and took < max_s:
		weather._process(step)
		took += step
	return took


#Heavy rain under the camera, then a dry fog system whose strength keeps changing on every sample: the rain still
#reaches 0 and its pool hides within two seconds.
static func _case_rain_clears(res: Dictionary, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim,
		t: Vector2) -> void:
	sim.systems.clear()
	sim.add_system(&"heavy_rain", t, 220.0, 1.0)
	weather.snap()
	var wet: bool = atm.pools.rain.visible and MapUniforms.last(&"map_precip").x > 0.0
	sim.systems.clear()
	sim.add_system(&"fog", t, 2000.0, 0.9)
	var step: float = 1.0 / 30.0
	var elapsed: float = 0.0
	var since_sample: float = 0.0
	var flip: bool = false
	while elapsed < 2.0:
		if since_sample <= 0.0:
			flip = not flip
			sim.systems[0]["i"] = 0.6 if flip else 0.9
			weather.sample()
			since_sample = 1.0 / MapWeather.SAMPLE_HZ
		weather._process(step)
		elapsed += step
		since_sample -= step
	var precip: Vector2 = MapUniforms.last(&"map_precip")
	TestFixtures.check(res, "moving from rain to a dry place clears the rain within two seconds while the look still fades",
		wet and precip.x == 0.0 and not atm.pools.rain.visible and atm.pools.rain.multimesh.visible_instance_count == 0,
		"wet %s precip %s count %d peak %s to %s" % [wet, precip, atm.pools.rain.multimesh.visible_instance_count,
		atm.current_look().get("precip_peak"), weather.target_look().get("precip_peak")])
