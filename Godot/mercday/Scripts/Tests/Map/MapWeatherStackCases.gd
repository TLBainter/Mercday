class_name MapWeatherStackCases extends RefCounted
#The weather sound tuning sheet, then lightning from systems and the weather sound layers on a live MapView: a framed
#distant storm lights only its cloud mass and holds its token only during the decay, the storm over the camera keeps
#the screen flash, sound layers follow the look, crossfade a band swap and fade, a locked map stops the flashes and
#ducks the sound, and a hidden map silences both and stops their timers.

const Q := preload("res://Scripts/Autoloads/GameSettings.gd").MapQuality
#Radius px of a charged storm over the camera, wide enough that frame samples fall inside its flash reach.
const OVER_R: float = 400.0


static func run(res: Dictionary, host: Node) -> void:
	_case_sound_table(res)
	_case_sound_tuning(res)
	if not MapTestFixtures.require_baked(res, "terrain/index.tres"):
		return
	var saved: int = GameSettings.map_weather
	GameSettings.set_map_weather(Q.AVERAGE, false)
	var view: MapView = MapTestFixtures.make_view(host)
	await host.get_tree().process_frame
	var weather: MapWeather = view.get_node_or_null("Weather") as MapWeather
	var atm: MapAtmosphere = view.get_node_or_null("Atmosphere") as MapAtmosphere
	var found: Array[Node] = view.find_children("WeatherSound", "MapWeatherSound", true, false)
	var sound: MapWeatherSound = found.front() as MapWeatherSound if not found.is_empty() else null
	var sim: MapWeatherSim = MapWeather.sim()
	if weather == null or atm == null or sound == null or sim == null or weather.cloud_lightning == null:
		TestFixtures.check(res, "MapView has Weather, cloud lightning and WeatherSound", false)
		GameSettings.set_map_weather(saved, false)
		MapTestFixtures.drop(view)
		return
	var keep: Array[Dictionary] = sim.systems.duplicate()
	_case_cloud(res, view, weather, atm, sim)
	await _case_sound(res, view, weather, atm, sound, sim)
	sim.systems.assign(keep)
	atm.release()
	GameSettings.set_map_weather(saved, false)
	MapTestFixtures.drop(view)


static func _case_sound_table(res: Dictionary) -> void:
	var table: MapWeatherSoundTable = MapWeatherSoundTable.load_default()
	var layers: Array = Array(table.layers())
	TestFixtures.check(res, "sound table loads the six weather layers", table.errors.is_empty()
		and layers == ["rain", "wind", "thunder", "sand_wind", "haze", "sea_storm"], "%s %s" % [layers, table.errors])
	var named: Array = Array(table.paths())
	TestFixtures.check(res, "every named sound file exists", not named.is_empty() and named.all(func(p: String) -> bool:
		return ResourceLoader.exists(p)), str(named.filter(func(p: String) -> bool: return not ResourceLoader.exists(p))))
	TestFixtures.check(res, "every named sound file imports as a looping ogg", named.all(func(p: String) -> bool:
		var stream: AudioStreamOggVorbis = load(p) as AudioStreamOggVorbis
		return stream != null and stream.loop), str(named))
	TestFixtures.check(res, "missing lists the layers with no file", table.missing().is_empty(), str(table.missing()))
	var bad: MapWeatherSoundTable = MapWeatherSoundTable.from_rows([{"Layer": "x", "Source": "heat", "Full At": "1",
		"Over": "Any", "_row": 2}, {"Layer": "y", "Source": "rain", "Full At": "0", "Over": "Any", "_row": 3},
		{"Layer": "z", "Source": "rain", "Full At": "1", "Over": "Sky", "_row": 4},
		{"Layer": "w", "Source": "rain", "From": "-1", "Full At": "1", "Over": "Any", "_row": 5}])
	TestFixtures.check(res, "bad Source, From, Full At and Over rows are refused", bad.rows.is_empty()
		and bad.errors.size() == 4, str(bad.errors))
	var row: Dictionary = {"source": "rain", "full": 0.5, "over": MapWeatherSoundTable.OVER_ANY}
	var sea: Dictionary = {"source": "sea", "full": 1.0, "over": MapWeatherSoundTable.OVER_WATER}
	TestFixtures.check(res, "layer weight is the source over Full At, clamped, and Over scales by water",
		is_equal_approx(MapWeatherSoundTable.weight(row, {"rain": 0.25}, 0.0), 0.5)
		and MapWeatherSoundTable.weight(row, {"rain": 2.0}, 0.0) == 1.0 and MapWeatherSoundTable.weight(row, {}, 0.0) == 0.0
		and is_equal_approx(MapWeatherSoundTable.weight(sea, {"sea": 1.0}, 0.25), 0.25)
		and MapWeatherSoundTable.weight(sea, {"sea": 1.0}, 0.0) == 0.0)
	_case_sound_bands(res, table)


static func _case_sound_tuning(res: Dictionary) -> void:
	var rows: Array[Dictionary] = TsvReader.load_header_rows(MapWeatherSoundTuning.TSV_PATH)
	var keys: Array = []
	for d: Dictionary in rows:
		keys.append(str(d.get("Key", "")).strip_edges())
	var t: MapWeatherSoundTuning = MapWeatherSoundTuning.from_rows(rows)
	var absent: Array = MapWeatherSoundTuning.DEFAULTS.keys().filter(func(k: String) -> bool: return not keys.has(k))
	TestFixtures.check(res, "the weather sound tuning sheet loads clean and names every key",
		t.errors.is_empty() and absent.is_empty(), "%s missing %s" % [t.errors, absent])
	var bad: MapWeatherSoundTuning = MapWeatherSoundTuning.from_rows([{"Key": "Frame Share", "Value": "3"},
		{"Key": "Bogus", "Value": "1"}, {"Key": "Fade Sec", "Value": "x"}, {"Key": "Onset Steps", "Value": "3.6"},
		{"Key": "Step Hz", "Value": "10"}])
	TestFixtures.check(res, "bad weather sound tuning rows report errors, values clamp and steps round",
		bad.errors.size() == 2 and bad.frame_share == 1.0 and bad.fade_sec == 6.0 and bad.onset_steps == 4
			and bad.step_hz == 4.0,
		"%s share %s fade %s onset %s hz %s" % [bad.errors, bad.frame_share, bad.fade_sec, bad.onset_steps, bad.step_hz])
	TestFixtures.check(res, "the wrap lead is the switch fade plus one step",
		is_equal_approx(bad.wrap_lead(4.0), bad.switch_fade_sec + 0.25), str(bad.wrap_lead(4.0)))


static func _files(rows: Array[Dictionary]) -> String:
	var out: PackedStringArray = PackedStringArray()
	for r: Dictionary in rows:
		out.append(String(r["path"]).get_file().get_basename().trim_prefix("SFX_"))
	out.sort()
	return ",".join(out)


static func _case_sound_bands(res: Dictionary, table: MapWeatherSoundTable) -> void:
	var got: Array[String] = [_files(table.pick("rain", {"rain": 0.3}, "prairie")),
		_files(table.pick("rain", {"rain": 0.8}, "prairie")), _files(table.pick("rain", {"rain": 0.3}, "forest")),
		_files(table.pick("rain", {}, "prairie"))]
	TestFixtures.check(res, "rain plays Rain-Light under its From, Rain at or over it, a Class row on its class",
		got == ["Rain-Light", "Rain", "Forest-Normal_Rain", ""], str(got))
	var heavy: Array[Dictionary] = table.pick("rain", {"rain": 0.8}, "")
	var held: Array[Dictionary] = table.pick("rain", {"rain": 0.55}, "", int(heavy[0]["group"]))
	TestFixtures.check(res, "the playing band holds HOLD of Full At under its From", _files(held) == "Rain"
		and _files(table.pick("rain", {"rain": 0.55}, "")) == "Rain-Light"
		and _files(table.pick("rain", {"rain": 0.45}, "", int(heavy[0]["group"]))) == "Rain-Light", _files(held))
	got = [_files(table.pick("wind", {"wind_push": 0.2}, "forest")), _files(table.pick("wind", {"wind_push": 0.2}, "snow")),
		_files(table.pick("wind", {"wind_push": 0.2}, "prairie")), _files(table.pick("wind", {"wind_push": 0.4}, "forest")),
		_files(table.pick("wind", {"wind_push": 0.8}, "snow"))]
	TestFixtures.check(res, "wind plays the terrain wind, then Windstorm-Light, then the Windstorm alternates",
		got == ["Forest-Wind-Day", "Snowy-Plain-Wind,Snowy-Plain-Wind_2", "", "Windstorm-Light", "Windstorm,Windstorm2,Windstorm3"],
		str(got))
	var cyf: int = MapAmbienceTable.nation_id("Cyfrolaef")
	got = [_files(table.pick("wind", {"wind_push": 0.4}, "forest", -1, cyf)),
		_files(table.pick("wind", {"wind_push": 0.9}, "snow", -1, cyf)),
		_files(table.pick("wind", {"wind_push": 0.9}, "snow", -1, 0)),
		_files(table.pick("wind", {"wind_push": 0.2}, "forest", -1, cyf))]
	TestFixtures.check(res, "a Nation row beats every blank row over its nation and plays nowhere else",
		got == ["Cyfrolaef-Windstorm", "Cyfrolaef-Windstorm", "Windstorm,Windstorm2,Windstorm3", "Forest-Wind-Day"], str(got))
	got = [_files(table.pick("thunder", {"flash_rate": 1.0, "far_flash": 5.0}, "")),
		_files(table.pick("thunder", {"flash_rate": 5.0}, "")), _files(table.pick("thunder", {"far_flash": 5.0}, ""))]
	TestFixtures.check(res, "a storm over the camera plays Thunderstorm-Light or Thunderstorm, a far one No-Rain",
		got == ["Thunderstorm-Light", "Thunderstorm", "Thunderstorm_No-Rain"], str(got))
	got = [_files(table.pick("sea_storm", {"sea": 0.3}, "sea")), _files(table.pick("sea_storm", {"sea": 0.9}, "sea")),
		_files(table.pick("sea_storm", {"sea": 0.9}, "coast")), _files(table.pick("sand_wind", {"dust": 0.5}, "desert"))]
	TestFixtures.check(res, "sea storm by intensity and coast, sand wind plays Sandstorm",
		got == ["Sea-Storm-Light", "Sea-Storm,Sea-Storm2", "Seaside-Storm", "Sandstorm"], str(got))


static func _case_cloud(res: Dictionary, view: MapView, weather: MapWeather, atm: MapAtmosphere, sim: MapWeatherSim) -> void:
	var gate: MapRenderGate = view.get_node("Gate") as MapRenderGate
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	var cloud: MapCloudLightning = weather.cloud_lightning
	var t: Vector2 = cam.target()
	MapShot._pose(cam, t, MapConst.ZOOM_MIN)
	sim.systems.clear()
	sim.add_system(&"heavy_rain", t, 200.0, 1.0)
	var far: Vector2 = t + Vector2(MapAtmosphere.framed_ground(cam, cam.ground_y(t)).size.x * 0.5 + 300.0, 0.0)
	sim.add_system(&"thunderstorm", far, 160.0, 1.0)
	atm.release()
	weather.snap()
	var ids: Array = atm.lightning.sources().map(func(st: Dictionary) -> int: return int(st.get("system", -1)))
	TestFixtures.check(res,
		"a storm at the frame edge feeds cloud lightning and neither it nor the rain over the camera strikes the ground",
		is_equal_approx(cloud.rate, float(MapAtmosphere.kinds().scaled(&"thunderstorm", 1.0)["flash_rate"]))
		and cloud.is_scheduled() and not ids.has(int(sim.systems[0]["id"])) and not ids.has(int(sim.systems[1]["id"])),
		"rate %s kind %s strikes from %s" % [cloud.rate, atm.kind, ids])
	cloud._finish()
	var idle: bool = not gate.is_held(MapCloudLightning.TOKEN) and not cloud.is_processing()
	var flash0: Vector4 = MapUniforms.last(&"map_flash")
	cloud.strike()
	var bolt: Vector4 = weather.masses.param(&"bolt")
	var during: bool = gate.is_held(MapCloudLightning.TOKEN) and cloud.is_processing()
	during = during and is_equal_approx(bolt.w, MapLightning.ATTACK_FROM)
	var spot: Vector2 = Vector2(bolt.x, bolt.y)
	var placed: bool = spot.distance_to(far) <= 160.0 * MapCloudLightning.SPOT_REACH + 1.0
	cloud._process(MapLightning.DECAY_S * 0.5)
	during = during and gate.is_held(MapCloudLightning.TOKEN) and (weather.masses.param(&"bolt") as Vector4).w < 1.0
	cloud._process(MapLightning.LENGTH_S)
	var after: bool = not gate.is_held(MapCloudLightning.TOKEN) and not cloud.is_processing()
	after = after and (weather.masses.param(&"bolt") as Vector4).w == 0.0
	TestFixtures.check(res, "cloud flash token held only during the decay", idle and during and after,
		"idle %s during %s after %s" % [idle, during, after])
	TestFixtures.check(res, "a cloud flash lights a spot inside the storm and never the screen", placed
		and MapUniforms.last(&"map_flash") == flash0, "spot %s storm %s flash %s" % [spot, far, MapUniforms.last(&"map_flash")])
	var wait: Timer = cloud.get_child(0) as Timer
	cloud.set_sources([{"pos": far, "r": 160.0, "rate": 1.0e-4}])
	var slow: float = wait.time_left
	cloud.set_sources([{"pos": far, "r": 160.0, "rate": 1.0e6}])
	TestFixtures.check(res, "a new cloud flash rate draws the next strike again", slow > 60.0
		and wait.time_left <= MapLightning.MIN_GAP_S + 0.001, "slow %s fast %s" % [slow, wait.time_left])
	sim.systems.clear()
	sim.add_system(&"thunderstorm", t, OVER_R, 1.0)
	sim.systems[0]["charge"] = 1.0
	weather.snap()
	TestFixtures.check(res, "the storm over the camera uses the screen flash, not cloud lightning",
		atm.lightning.is_scheduled() and cloud.rate == 0.0 and not cloud.is_scheduled(), "system %s" % weather.last_sample())
	sim.systems.clear()
	sim.add_system(&"thunderstorm", t + Vector2(1.0e6, 0.0), 160.0, 1.0)
	weather.place_masses(sim, CampaignClock.now())
	TestFixtures.check(res, "a storm outside the frame schedules no cloud flash",
		cloud.rate == 0.0 and not cloud.is_scheduled())
	sim.systems.clear()
	sim.add_system(&"heavy_rain", t, 200.0, 1.0)
	sim.add_system(&"thunderstorm", far, 160.0, 1.0)
	GameSettings.set_map_weather(Q.MINIMAL, false)
	TestFixtures.check(res, "minimal schedules no cloud lightning", not cloud.is_scheduled() and cloud.level() == 0.0)
	GameSettings.set_map_weather(Q.AVERAGE, false)
	weather.snap()
	cloud.strike()
	view.set_locked(true)
	var locked: bool = not cloud.is_scheduled() and not gate.is_held(MapCloudLightning.TOKEN) and cloud.level() == 0.0
	view.set_locked(false)
	TestFixtures.check(res, "a locked map stops cloud lightning at once until unlocked", locked and cloud.is_scheduled())
	sim.systems.clear()
	sim.add_system(&"thunderstorm", t, OVER_R, 1.0)
	sim.systems[0]["charge"] = 1.0
	weather.snap()
	view.set_locked(true)
	var screen_locked: bool = not atm.lightning.is_scheduled() and not gate.is_held(MapLightning.TOKEN)
	view.set_locked(false)
	TestFixtures.check(res, "a locked map stops the screen flash at once until unlocked", screen_locked
		and atm.lightning.is_scheduled())
	view.visible = false
	TestFixtures.check(res, "hidden map: no cloud flash scheduled or held", not cloud.is_scheduled()
		and not gate.is_held(MapCloudLightning.TOKEN))
	view.visible = true


static func _case_sound(res: Dictionary, view: MapView, weather: MapWeather, atm: MapAtmosphere, sound: MapWeatherSound,
		sim: MapWeatherSim) -> void:
	var cam: MapCamera = view.get_node("Container/Viewport/World/Camera") as MapCamera
	var layers: PackedStringArray = sound.layer_names()
	var rain: int = layers.find("rain")
	TestFixtures.check(res, "one Weather bus player per layer with a file", sound.players().size() == layers.size()
		and rain >= 0 and sound.players().all(func(p: AudioStreamPlayer) -> bool: return p.bus == MapAudioBuses.WEATHER),
		"%d players" % sound.players().size())
	if rain < 0:
		return
	var t: Vector2 = cam.target()
	sim.systems.clear()
	weather.snap()
	atm.set_kind(MapAtmosphere.CLEAR)
	for k: int in 20:
		sound.step()
	TestFixtures.check(res, "clear weather leaves every layer silent and stopped", sound.levels()[rain] == 0.0
		and sound.live_count() == 0 and sound.players()[rain].stream == null)
	atm.set_kind(&"heavy_rain")
	var quiet: bool = true
	for k: int in MapWeatherSoundTuning.shared().onset_steps - 1:
		sound.step()
		quiet = quiet and sound.levels()[rain] == 0.0 and not sound.players()[rain].playing
	TestFixtures.check(res, "a layer holds silent until its weather lasts ONSET_STEPS steps", quiet)
	var loaded: bool = await _wait_playing(sound, rain, view)
	var start: float = sound.players()[rain].volume_linear
	var curve: Array[float] = []
	for k: int in 4:
		sound.step()
		curve.append(sound.levels()[rain])
	var row: Dictionary = sound.current_row(rain)
	var goal: float = 0.0
	if not row.is_empty():
		goal = MapWeatherSoundTable.weight(row, atm.current_look(), MapWeather.water_at(t))
	var pace: float = sound.ambience.fade_pace() if sound.ambience != null else 1.0
	var share: float = 1.0 / (MapWeatherSoundTuning.shared().step_hz * MapWeatherSound.fade_for("rain") * pace)
	TestFixtures.check(res, "a rain layer starts at silence and fades in by one paced precipitation fade share per step",
		goal > 0.0 and loaded and is_zero_approx(start) and is_equal_approx(curve[0], minf(share, goal))
		and is_equal_approx(curve[1] - curve[0], minf(share, goal - curve[0])) and curve[3] <= goal,
		"start %s curve %s" % [start, curve])
	TestFixtures.check(res, "heavy rain plays a Rain loop", String(row.get("path", "")).ends_with("Rain.ogg"),
		str(row.get("path", "")))
	for k: int in int(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().fade_sec) + 1:
		sound.step()
	var full: float = sound.levels()[rain]
	TestFixtures.check(res, "the rain layer reaches its weight and plays its loop", is_equal_approx(full, goal)
		and sound.players()[rain].playing, "level %s goal %s" % [full, goal])
	TestFixtures.check(res, "the sound timer runs while the map shows", sound.timer_running())
	view.set_locked(true)
	for k: int in int(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().hide_fade_sec) + 2:
		sound.step()
	var lv: float = sound.levels()[rain]
	var heard: Array[Dictionary] = sound.voices(rain)
	var ducked: bool = heard.size() == 1 and lv > 0.0 and is_equal_approx(float(heard[0]["volume"]),
		MapWeatherSound.heard(lv) * float(heard[0]["gain"]) * sound.lock_floor())
	var cover: float = sound.ambience.cover_gain(MapAudioBuses.WEATHER) if sound.ambience != null else 1.0
	var agree: bool = is_equal_approx(sound.lock_floor(), cover) or (cover >= 1.0
		and is_equal_approx(sound.lock_floor(), MapAmbienceTuning.shared().cover_gain))
	var muffled: float = MapAudioBuses.cutoff(MapAudioBuses.WEATHER)
	TestFixtures.check(res, "a locked map keeps the layers playing at the ambience cover gain and cover cutoff", ducked
		and agree and sound.players()[rain].playing and is_equal_approx(muffled, MapAmbienceTuning.shared().cover_hz),
		"%s level %s floor %s cover %s cut %s" % [heard, lv, sound.lock_floor(), cover, muffled])
	view.set_locked(false)
	for k: int in int(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().hide_fade_sec) + 2:
		sound.step()
	heard = sound.voices(rain)
	TestFixtures.check(res, "unlocking restores full volume and opens the Weather bus", heard.size() == 1
		and is_equal_approx(float(heard[0]["volume"]),
			MapWeatherSound.heard(sound.levels()[rain]) * float(heard[0]["gain"]))
		and MapAudioBuses.cutoff(MapAudioBuses.WEATHER) == MapAudioBuses.OPEN_HZ and sound.timer_running(), str(heard))
	view.visible = false
	for k: int in int(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().hide_fade_sec) + 2:
		sound.step()
	TestFixtures.check(res, "a hidden map silences the layers and stops the sound timer", sound.levels()[rain] == 0.0
		and sound.live_count() == 0 and not sound.timer_running())
	view.visible = true
	atm.set_kind(MapAtmosphere.CLEAR)
	for k: int in int(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().fade_sec) + 1:
		sound.step()
	(sound.get_child(0) as Timer).stop()
	await _case_switch(res, sound, view)
	await _case_wrap(res, sound, view)
	await _case_pace(res, sound, view)
	await _case_vanish(res, sound, view)
	await _case_fader(res, sound, view, atm)
	for k: int in 3:
		sound.step_look({}, "", 0.0, 0, MapWeatherSoundTuning.shared().fade_sec)
	sound.refresh()
	_case_far(res, sim, t)


#Steps the sound with look until layer i plays one voice at its row weight; at most two seconds of frames.
static func _settle(sound: MapWeatherSound, i: int, look: Dictionary, view: Node) -> bool:
	var until: int = Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < until:
		sound.step_look(look, "", 0.0, 0, 1.0)
		var row: Dictionary = sound.current_row(i)
		if sound.voices(i).size() == 1 and not row.is_empty() and is_equal_approx(sound.levels()[i],
				MapWeatherSoundTable.weight(row, look, 0.0)):
			return true
		await view.get_tree().process_frame
	return false


#Summed power of the layer's voices with each voice's row gain taken out.
static func _power(sound: MapWeatherSound, i: int) -> float:
	var out: float = 0.0
	for v: Dictionary in sound.voices(i):
		out += pow(float(v["volume"]) / maxf(float(v["gain"]), 1.0e-6), 2.0)
	return out


static func _case_switch(res: Dictionary, sound: MapWeatherSound, view: Node) -> void:
	var rain: int = sound.layer_names().find("rain")
	var ready: bool = await _settle(sound, rain, {"rain": 0.59}, view)
	var before: float = _power(sound, rain)
	var low: float = before
	var both: bool = false
	var dt: float = 1.0 / MapWeatherSoundTuning.shared().step_hz
	for k: int in ceili(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().switch_fade_sec) + 2:
		sound.step_look({"rain": 0.61}, "", 0.0, 0, dt)
		both = both or sound.voices(rain).size() == 2
		low = minf(low, _power(sound, rain))
	var paths: Array = sound.voices(rain).map(func(v: Dictionary) -> String: return String(v["path"]).get_file())
	TestFixtures.check(res, "a rain band swap crossfades on two players and never drops below -3 dB", ready and both
		and before > 0.0 and low >= before * 0.5 and paths == ["SFX_Rain.ogg"],
		"ready %s both %s before %s low %s paths %s" % [ready, both, before, low, paths])


#Rain past the wrap point of its listed file starts again at its head on the idle player once and crossfades with
#summed power within -3 dB.
static func _case_wrap(res: Dictionary, sound: MapWeatherSound, view: Node) -> void:
	var rain: int = sound.layer_names().find("rain")
	var look: Dictionary = {"rain": 0.59}
	var ready: bool = await _settle(sound, rain, look, view)
	var before: float = _power(sound, rain)
	var path: String = sound.paths()[rain] if ready else ""
	var p: AudioStreamPlayer = sound.players()[rain]
	var length: float = p.stream.get_length() if ready and p.stream != null else 0.0
	var wt: MapWeatherSoundTuning = MapWeatherSoundTuning.shared()
	var at: float = MapLoopSeams.wrap_at(path, length, wt.wrap_lead(wt.step_hz))
	var fired: int = 1 if ready and at >= 0.0 and sound.check_wrap(rain, at + 0.01) else 0
	var both: bool = sound.voices(rain).size() == 2
	var low: float = before
	var dt: float = 1.0 / MapWeatherSoundTuning.shared().step_hz
	for k: int in ceili(MapWeatherSoundTuning.shared().step_hz * MapWeatherSoundTuning.shared().switch_fade_sec) + 2:
		fired += 1 if sound.check_wrap(rain, MapLoopSeams.head(path)) else 0
		sound.step_look(look, "", 0.0, 0, dt)
		low = minf(low, _power(sound, rain))
	TestFixtures.check(res, "a listed rain loop past its wrap point crossfades into its head once, never below -3 dB",
		ready and MapLoopSeams.listed(path) and fired == 1 and both and before > 0.0 and low >= before * 0.5,
		"ready %s path %s fired %d both %s before %s low %s" % [ready, path.get_file(), fired, both, before, low])


#At the fast pan pace a rain band swap brings the new file in at the slow pace while the old one leaves at the fixed
#SWITCH_FADE_S.
static func _case_pace(res: Dictionary, sound: MapWeatherSound, view: Node) -> void:
	var rain: int = sound.layer_names().find("rain")
	var ready: bool = sound.ambience != null and await _settle(sound, rain, {"rain": 0.3}, view)
	if not ready:
		TestFixtures.check(res, "the weather sound has an ambience and settles rain", false)
		return
	var dt: float = 1.0 / MapWeatherSoundTuning.shared().step_hz
	sound.ambience.set_fade_pace(MapAmbienceTuning.shared().pace_fast)
	sound.step_look({"rain": 0.61}, "", 0.0, 0, dt)
	sound.step_look({"rain": 0.61}, "", 0.0, 0, dt)
	var x: Vector2 = sound.crossfade(rain)
	sound.ambience.set_fade_pace(1.0)
	var swap_sec: float = MapWeatherSoundTuning.shared().switch_fade_sec
	var want_in: float = 2.0 * dt / (swap_sec * MapAmbienceTuning.shared().pace_fast)
	var want_out: float = 2.0 * dt / swap_sec
	TestFixtures.check(res, "at the fast pan pace a rain swap rises slowly and falls at the fixed time",
		is_equal_approx(x.x, want_in) and is_equal_approx(x.y, want_out), "progress %s want %s %s" % [x, want_in, want_out])
	for k: int in ceili(MapWeatherSoundTuning.shared().step_hz * swap_sec * MapAmbienceTuning.shared().pace_fast) + 2:
		sound.step_look({"rain": 0.61}, "", 0.0, 0, dt)


static func _case_vanish(res: Dictionary, sound: MapWeatherSound, view: Node) -> void:
	var wind: int = sound.layer_names().find("wind")
	var ready: bool = false
	if wind >= 0:
		ready = await _settle(sound, wind, {"wind_push": 0.5}, view)
	if not ready:
		TestFixtures.check(res, "the wind layer plays Windstorm-Light at wind push 0.5", false)
		return
	var was: float = sound.levels()[wind]
	var path: String = sound.paths()[wind]
	var dt: float = 1.0 / MapWeatherSoundTuning.shared().step_hz
	sound.step_look({}, "", 0.0, 0, dt)
	var drop: float = was - sound.levels()[wind]
	TestFixtures.check(res, "a vanished wind row keeps its file and fades over FADE_S, not SWITCH_FADE_S",
		is_equal_approx(drop, dt / MapWeatherSoundTuning.shared().fade_sec) and sound.paths()[wind] == path
		and sound.players()[wind].playing, "drop %s path %s" % [drop, sound.paths()[wind]])


#Steps of the sound leave the atmosphere's look as it was, steps that move the volumes add at most one tween to the
#tree, the timer runs at Step Hz, and one step later every heard player sits at the volume it was sent toward.
static func _case_fader(res: Dictionary, sound: MapWeatherSound, view: Node, atm: MapAtmosphere) -> void:
	var hz: float = MapWeatherSoundTuning.shared().step_hz
	var look: Dictionary = atm.current_look().duplicate()
	for k: int in 3:
		sound.step()
	var same: bool = atm.current_look() == look
	var rain: int = sound.layer_names().find("rain")
	var tweens: int = view.get_tree().get_processed_tweens().size()
	for k: int in 8:
		sound.step_look({"rain": 0.3 + 0.05 * k}, "", 0.0, 0, 1.0 / hz)
	var added: int = view.get_tree().get_processed_tweens().size() - tweens
	var until: int = Time.get_ticks_msec() + roundi(1000.0 / hz) + 150
	while Time.get_ticks_msec() < until:
		await view.get_tree().process_frame
	var off: float = 0.0
	for k: int in sound._pool.size():
		var p: AudioStreamPlayer = sound._pool[k]
		if p.playing:
			off = maxf(off, absf(p.volume_linear - float(sound._vols[k])))
	TestFixtures.check(res, "weather sound steps keep the look, ease on one tween at Step Hz and land on their volumes",
		same and rain >= 0 and added <= 1 and is_equal_approx(sound._timer.wait_time, 1.0 / hz) and off < 0.001,
		"same %s tweens +%d wait %s off %s" % [same, added, sound._timer.wait_time, off])


static func _case_far(res: Dictionary, sim: MapWeatherSim, t: Vector2) -> void:
	sim.systems.clear()
	var now: int = CampaignClock.now()
	var sys: Dictionary = sim.add_system(&"thunderstorm", t, 200.0, 1.0)
	var c: Vector2 = sim.centre_at(sys, now)
	var edge: float = 200.0 * MapWeatherSim.profile_reach(MapWeatherSim.SYSTEM_WINS)
	var inside_at: Vector2 = c + Vector2(edge - 0.5, 0.0)
	var over: Dictionary = sim.weather_at(inside_at, now)
	var inside: float = float(MapAtmosphere.kinds().scaled(&"thunderstorm", float(over["strength"])).get("flash_rate", 0.0))
	var outside: float = MapWeatherSound.far_flash(sim, c + Vector2(edge + 0.5, 0.0), now)
	var mid: float = MapWeatherSound.far_flash(sim, c + Vector2(400.0, 0.0), now)
	var gone: float = MapWeatherSound.far_flash(sim, c + Vector2(200.0 * MapWeatherSoundTuning.shared().far_reach + 1.0, 0.0), now)
	TestFixtures.check(res, "far thunder continues the inside flash at the edge and fades to 0 at FAR_REACH",
		int(over["system"]) == int(sys["id"]) and inside > 0.0 and absf(outside - inside) < 0.1 * inside
		and mid > 0.0 and mid < outside and gone == 0.0,
		"inside %s outside %s mid %s gone %s" % [inside, outside, mid, gone])
	var at: Vector2 = c + Vector2(400.0, 0.0)
	var seen: float = MapWeatherSound.far_flash(sim, at, now, Rect2(c - Vector2(50.0, 50.0), Vector2(100.0, 100.0)))
	var hidden: float = MapWeatherSound.far_flash(sim, at, now, Rect2(c + Vector2(5000.0, 5000.0), Vector2(100.0, 100.0)))
	TestFixtures.check(res, "far thunder from a storm outside the framed ground plays at UNFRAMED_FAR",
		is_equal_approx(seen, mid) and is_equal_approx(hidden, mid * MapWeatherSoundTuning.shared().unframed_far),
		"seen %s hidden %s mid %s" % [seen, hidden, mid])
	sim.systems.clear()


#True once the layer's threaded load lands and it plays; steps the sound each frame for up to two seconds.
static func _wait_playing(sound: MapWeatherSound, i: int, view: Node) -> bool:
	var until: int = Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < until:
		if sound.players()[i].playing:
			return true
		await view.get_tree().process_frame
		sound.step(0.0)
	return sound.players()[i].playing
