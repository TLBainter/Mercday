class_name MapWeatherTests extends RefCounted
#Weather kinds and precipitation: the MapWeatherKinds table, rain and snow counts per tier on fixed pools, the minimal tier,
#the lightning flash token, cloud fade at full zoom, the precipitation box and ground, wind step drift, the wind push,
#token release on a hidden map, lightning from systems and the weather sound layers (MapWeatherStackCases) and a thirty
#day simulation soak (MapWeatherSoakCases).
#Run: godot --headless --path . -- --map-weather-tests

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_table(res)
	_case_counts(res)
	await _case_view(res, host)
	await MapWeatherStackCases.run(res, host)
	MapWeatherSoakCases.run(res)
	return TestFixtures.summarize(res, "MAP WEATHER")


static func _case_table(res: Dictionary) -> void:
	var rows: Array[Dictionary] = TsvReader.load_header_rows(MapWeatherKinds.PATH)
	var missing: Array = Array(MapWeatherKinds.COLUMNS).filter(func(c: String) -> bool:
		return rows.is_empty() or not rows[0].has(c))
	TestFixtures.check(res, "table has every column", missing.is_empty(), str(missing))
	var kinds: MapWeatherKinds = MapWeatherKinds.load_default()
	var want: Array = [&"clear", &"overcast", &"light_rain", &"heavy_rain", &"thunderstorm", &"fog", &"dark_fog",
		&"windy", &"smog", &"snow", &"blizzard", &"sandstorm", &"seastorm", &"partly_cloudy", &"mist", &"sea_smoke",
		&"ice_fog", &"dust_haze", &"pollen", &"ash", &"heat_haze"]
	TestFixtures.check(res, "twenty one kinds load by id", kinds.ids().size() == 21
		and want.all(func(k: StringName) -> bool: return kinds.has(k)), str(kinds.ids()))
	var clear: Dictionary = kinds.profile(&"clear")
	TestFixtures.check(res, "clear is the identity look", clear["grade"] == MapAtmosphere.IDENTITY_GRADE
		and clear["rain"] == 0.0 and clear["snow"] == 0.0 and clear["cloud"] == 0.0 and clear["fog"].w == 0.0
		and clear["flash_rate"] == 0.0 and clear["wind_push"] == 0.0)
	var bad: Array = kinds.ids().filter(func(k: StringName) -> bool:
		var p: Dictionary = kinds.profile(k)
		for key: String in ["rain", "snow", "cloud", "wind_push"]:
			if float(p[key]) < 0.0 or float(p[key]) > 1.0:
				return true
		return p["fog"].w < 0.0 or p["fog"].w > 1.0 or p["grade"].w < 0.0 or p["grade"].w > 1.0 or p["flash_rate"] < 0.0)
	TestFixtures.check(res, "every value inside its range", bad.is_empty(), str(bad))
	TestFixtures.check(res, "only storms flash and only rain kinds rain",
		kinds.ids().filter(func(k: StringName) -> bool: return kinds.profile(k)["flash_rate"] > 0.0) == [&"thunderstorm", &"seastorm"]
		and kinds.profile(&"blizzard")["snow"] > kinds.profile(&"snow")["snow"]
		and kinds.profile(&"heavy_rain")["rain"] > kinds.profile(&"light_rain")["rain"])


static func _case_counts(res: Dictionary) -> void:
	var seen: Array = []
	for q: int in GameSettings.QUALITY_NAMES.size():
		seen.append([MapAtmosphere.rain_count(q, 1.0), MapAtmosphere.snow_count(q, 1.0)])
	TestFixtures.check(res, "minimal has no precipitation, low 60% of average, average up full",
		seen[Q.MINIMAL] == [0, 0] and seen[Q.LOW][0] == roundi(seen[Q.AVERAGE][0] * 0.6)
		and seen[Q.LOW][1] == roundi(seen[Q.AVERAGE][1] * 0.6) and seen[Q.ULTRA] == seen[Q.AVERAGE], str(seen))
	TestFixtures.check(res, "amount scales the count",
		MapAtmosphere.rain_count(Q.AVERAGE, 0.5) == roundi(MapConst.RAIN_COUNT[Q.AVERAGE] * 0.5)
		and MapAtmosphere.snow_count(Q.ULTRA, 0.0) == 0)
	var near: int = MapAtmosphere.rain_count(Q.ULTRA, 1.0, 1.0)
	TestFixtures.check(res, "rain grows with zoom to RAIN_ZOOM_GAIN and fits the pool",
		MapAtmosphere.rain_count(Q.ULTRA, 1.0, 0.5) > MapAtmosphere.rain_count(Q.ULTRA, 1.0)
		and near == roundi(MapConst.RAIN_COUNT[Q.ULTRA] * MapConst.RAIN_ZOOM_GAIN) and near < MapWeatherPools.rain_pool(),
		"%d pool %d" % [near, MapWeatherPools.rain_pool()])


static func _case_view(res: Dictionary, host: Node) -> void:
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: int = GameSettings.map_weather
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var atm: MapAtmosphere = view.get_node_or_null("Atmosphere") as MapAtmosphere
	if atm == null or atm.lightning == null:
		TestFixtures.check(res, "MapView has an Atmosphere child with lightning", false)
		MapTestFixtures.drop(view)
		return
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	var pools: MapWeatherPools = atm.pools
	var rm: MultiMesh = pools.rain.multimesh
	var sm: MultiMesh = pools.snow.multimesh
	TestFixtures.check(res, "rain and snow pools allocated at the ultra counts",
		rm.instance_count == MapWeatherPools.rain_pool() and sm.instance_count == MapConst.SNOW_COUNT[Q.ULTRA])
	var seen: Array = []
	var want: Array = []
	for k: StringName in [&"heavy_rain", &"blizzard"]:
		atm.set_kind(k)
		var p: Dictionary = atm.profile()
		for q: int in GameSettings.QUALITY_NAMES.size():
			GameSettings.set_map_weather(q, false)
			seen.append([pools.shown_count(&"rain"), pools.shown_count(&"snow")])
			want.append([MapAtmosphere.rain_count(q, p["rain"], atm.zoom_t()), MapAtmosphere.snow_count(q, p["snow"])])
	TestFixtures.check(res, "rain and snow counts follow kind and tier", seen == want, "%s want %s" % [seen, want])
	TestFixtures.check(res, "tier and kind changes keep the same MultiMesh and size", pools.rain.multimesh == rm
		and pools.snow.multimesh == sm and rm.instance_count == MapWeatherPools.rain_pool())
	TestFixtures.check(res, "precipitation amounts written", MapUniforms.last(&"map_precip") == Vector2(0.0, 1.0))
	atm.set_kind(&"heavy_rain")
	GameSettings.set_map_weather(Q.MINIMAL, false)
	var none: bool = rm.visible_instance_count == 0 and sm.visible_instance_count == 0
	none = none and pools.clouds.multimesh.visible_instance_count == 0 and pools.fog.multimesh.visible_instance_count == 0
	TestFixtures.check(res, "minimal: no rain, snow, cloud or fog instances and no weather token",
		none and not pools.rain.visible and not gate.is_held(MapAtmosphere.TOKEN))
	TestFixtures.check(res, "minimal still writes the kind grade",
		MapUniforms.last(&"map_weather_grade") == atm.profile()["grade"])
	GameSettings.set_map_weather(Q.LOW, false)
	TestFixtures.check(res, "visible rain holds the weather token", pools.rain.visible and gate.is_held(MapAtmosphere.TOKEN))
	var light: MapLightning = atm.lightning
	TestFixtures.check(res, "rain without flash rate schedules no strikes", not light.is_scheduled())
	atm.set_kind(&"thunderstorm")
	TestFixtures.check(res, "thunderstorm schedules strikes while shown", light.is_scheduled())
	var idle: bool = not gate.is_held(MapLightning.TOKEN) and not light.is_processing()
	light.strike()
	var during: bool = gate.is_held(MapLightning.TOKEN) and light.is_processing()
	during = during and is_equal_approx(light.level(), MapLightning.ATTACK_FROM) and MapUniforms.last(&"map_flash").w == 0.0
	light._process(MapLightning.ATTACK_S * 0.5)
	during = during and light.level() > 0.0 and MapUniforms.last(&"map_flash").w > 0.0
	var quad: bool = atm.pools.flash.visible
	light._process(MapLightning.DECAY_S * 0.5)
	during = during and gate.is_held(MapLightning.TOKEN)
	light._process(MapLightning.LENGTH_S)
	var after: bool = not gate.is_held(MapLightning.TOKEN) and not light.is_processing() and light.level() == 0.0
	after = after and MapUniforms.last(&"map_flash").w == 0.0 and not atm.pools.flash.visible
	TestFixtures.check(res, "flash token and screen quad held only while the flash runs", idle and during and after
		and quad, "idle %s during %s after %s quad %s" % [idle, during, after, quad])
	var e: Callable = MapLightning.envelope
	TestFixtures.check(res, "flash envelope: quick attack to full, decay, a second flicker, then dark",
		is_equal_approx(e.call(MapLightning.ATTACK_S), 1.0) and e.call(0.1) < 0.6
		and e.call(MapLightning.FLICKER_AT_S) > e.call(MapLightning.FLICKER_AT_S - MapLightning.FLICKER_W_S * 0.6) + 0.2
		and e.call(MapLightning.LENGTH_S) == 0.0 and e.call(MapLightning.LENGTH_S - 0.01) < 0.01,
		"%s %s %s" % [e.call(0.1), e.call(MapLightning.FLICKER_AT_S), e.call(MapLightning.LENGTH_S - 0.01)])
	TestFixtures.check(res, "a tinted flash peaks higher than the white one",
		is_equal_approx(MapLightning.peak_for(MapLightning.COLOR), MapLightning.PEAK)
		and MapLightning.peak_for(Vector3(0.81, 0.61, 1.0)) > MapLightning.PEAK + 0.15
		and MapLightning.peak_for(Vector3.ZERO) <= MapLightning.PEAK_TINTED)
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	MapShot._pose(cam, cam.target(), MapConst.ZOOM_MAX)
	atm._on_moved()
	TestFixtures.check(res, "clouds fade to 0 at full zoom", float(pools.param(&"clouds", &"zoom_alpha")) == 0.0,
		"zoom %.2f alpha %s" % [cam.zoom(), pools.param(&"clouds", &"zoom_alpha")])
	var wide: float = float(pools.param(&"rain", &"box_size"))
	MapShot._pose(cam, cam.target(), MapConst.ZOOM_MIN)
	atm._on_moved()
	TestFixtures.check(res, "precipitation box follows the view size", float(pools.param(&"rain", &"box_size")) >= wide
		and wide >= MapAtmosphere.PRECIP_MIN_PX, "%s at max zoom, %s at min" % [wide, pools.param(&"rain", &"box_size")])
	var origin: Vector2 = pools.param(&"rain", &"box_origin")
	var edge: float = float(pools.param(&"rain", &"box_size"))
	TestFixtures.check(res, "precipitation box holds the camera target",
		Rect2(origin, Vector2(edge, edge)).has_point(cam.target()), "box %s edge %s target %s" % [origin, edge, cam.target()])
	TestFixtures.check(res, "precipitation stands on the land block level texture",
		bool(pools.param(&"rain", &"has_ground")) == (MapData.block_level_texture() != null)
		and pools.param(&"snow", &"has_ground") == pools.param(&"rain", &"has_ground"))
	TestFixtures.check(res, "clouds hold a fixed height after a move",
		float(pools.param(&"clouds", &"base_y")) == MapWeatherPools.CLOUD_BASE_Y, str(pools.param(&"clouds", &"base_y")))
	var timed: Array[String] = _wind_times_clock()
	TestFixtures.check(res, "no weather shader line multiplies the wind by the clock", timed.is_empty(), str(timed))
	var rig: MapVehicleRig = view.get_node("VehicleRig") as MapVehicleRig
	atm.set_kind(&"windy")
	var pushed: float = rig.wind().push()
	var strong: bool = rig.wind().wind() >= pushed * (1.0 - MapWind.GUST)
	atm.set_kind(MapAtmosphere.CLEAR)
	TestFixtures.check(res, "windy pushes the wind and clear resets it", pushed == atm.kinds().profile(&"windy")["wind_push"]
		and pushed > 0.0 and strong and rig.wind().push() == 0.0, "push %s" % pushed)
	atm.set_kind(&"thunderstorm")
	GameSettings.set_map_weather(Q.AVERAGE, false)
	light.strike()
	view.visible = false
	TestFixtures.check(res, "hidden map releases the weather and flash tokens and stops strikes",
		not gate.is_held(MapAtmosphere.TOKEN) and not gate.is_held(MapLightning.TOKEN) and not light.is_scheduled())
	view.visible = true
	atm.set_kind(MapAtmosphere.CLEAR)
	GameSettings.set_map_weather(saved, false)
	MapTestFixtures.drop(view)


#Weather shader lines that read the wind and the clock together; drift must come from map_weather_drift or stay bounded.
static func _wind_times_clock() -> Array[String]:
	var out: Array[String] = []
	var wind: RegEx = RegEx.create_from_string("map_wind\\b|map_wind_dir|\\bside\\b")
	var clock: RegEx = RegEx.create_from_string("\\bTIME\\b|\\btime\\b")
	for path: String in ["res://Scripts/Map/Shaders/map_weather_common.gdshaderinc",
			"res://Scripts/Map/Shaders/map_weather_precip.gdshaderinc", "res://Scripts/Map/Shaders/map_cloud.gdshader",
			"res://Scripts/Map/Shaders/map_weather_fog.gdshader"]:
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i: int in lines.size():
			if wind.search(lines[i]) != null and clock.search(lines[i]) != null:
				out.append("%s:%d" % [path.get_file(), i + 1])
	return out
