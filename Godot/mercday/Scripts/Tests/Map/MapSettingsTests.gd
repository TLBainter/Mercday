class_name MapSettingsTests extends RefCounted
#Weather and audio settings: weather tier round trip, bad names, signal, the Ambience and Music buses, volume round
#trip, bus gain and mute, bad volume values, and the settings dialog weather row and volume sliders.
#Run: godot --headless --path . -- --map-settings-tests

const TEST_CFG: String = "user://test_map_settings.cfg"
const Settings := preload("res://Scripts/Autoloads/GameSettings.gd")


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var saved_path: String = GameSettings.cfg_path
	var saved_w: int = GameSettings.map_weather
	var saved_a: float = GameSettings.ambience_volume
	var saved_m: float = GameSettings.music_volume
	GameSettings.cfg_path = TEST_CFG
	_remove_cfg()
	_case_buses(res)
	_case_weather(res)
	_case_volume(res)
	await _case_dialog(res, host)
	_remove_cfg()
	GameSettings.cfg_path = saved_path
	GameSettings.set_map_weather(saved_w, false)
	GameSettings.set_ambience_volume(saved_a, false)
	GameSettings.set_music_volume(saved_m, false)
	return TestFixtures.summarize(res, "MAP SETTINGS")


static func _remove_cfg() -> void:
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))


static func _bus_send(name: StringName) -> String:
	var index: int = AudioServer.get_bus_index(name)
	return String(AudioServer.get_bus_send(index)) if index >= 0 else "missing"


static func _case_buses(res: Dictionary) -> void:
	TestFixtures.check(res, "the Ambience bus exists and sends to Sound Effects",
		_bus_send(Settings.AMBIENCE_BUS) == "Sound Effects", _bus_send(Settings.AMBIENCE_BUS))
	TestFixtures.check(res, "the Music bus exists and sends to Master",
		_bus_send(Settings.MUSIC_BUS) == "Master", _bus_send(Settings.MUSIC_BUS))


static func _case_weather(res: Dictionary) -> void:
	TestFixtures.check(res, "weather names match the quality names with no off level",
		Settings.QUALITY_NAMES.size() == 5 and Settings.QUALITY_NAMES[0] == "minimal", str(Settings.QUALITY_NAMES))
	GameSettings.load_settings()
	TestFixtures.check(res, "a missing file reads the weather default",
		GameSettings.map_weather == Settings.WEATHER_DEFAULT, "weather %d" % GameSettings.map_weather)
	var heard: Array[int] = []
	var on_change: Callable = func(q: int) -> void: heard.append(q)
	GameSettings.map_weather_changed.connect(on_change)
	GameSettings.set_map_weather(Settings.MapQuality.ULTRA)
	GameSettings.set_map_weather(Settings.MapQuality.ULTRA)
	GameSettings.set_map_weather(99, false)
	GameSettings.map_weather_changed.disconnect(on_change)
	TestFixtures.check(res, "weather setter emits once per change and clamps",
		heard == [Settings.MapQuality.ULTRA] and GameSettings.map_weather == Settings.MapQuality.ULTRA, str(heard))
	var cfg: ConfigFile = ConfigFile.new()
	var stored: String = str(cfg.get_value(Settings.MAP_SECTION, Settings.WEATHER_KEY, "")) \
		if cfg.load(TEST_CFG) == OK else ""
	TestFixtures.check(res, "weather saves by name under [map] weather", stored == "ultra", stored)
	GameSettings.set_map_weather(Settings.MapQuality.MINIMAL, false)
	GameSettings.load_settings()
	TestFixtures.check(res, "weather loads the saved name",
		GameSettings.map_weather == Settings.MapQuality.ULTRA, "weather %d" % GameSettings.map_weather)
	cfg.set_value(Settings.MAP_SECTION, Settings.WEATHER_KEY, "off")
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	TestFixtures.check(res, "an unknown weather name reads as the default",
		GameSettings.map_weather == Settings.WEATHER_DEFAULT, "weather %d" % GameSettings.map_weather)


static func _bus_db(name: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(name))


static func _bus_mute(name: StringName) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(name))


static func _case_volume(res: Dictionary) -> void:
	_remove_cfg()
	GameSettings.load_settings()
	TestFixtures.check(res, "a missing file reads the seeded half volume on both buses",
		is_equal_approx(GameSettings.ambience_volume, 0.5) and is_equal_approx(GameSettings.music_volume, 0.5)
			and is_equal_approx(_bus_db(Settings.AMBIENCE_BUS), linear_to_db(0.5))
			and is_equal_approx(_bus_db(Settings.MUSIC_BUS), linear_to_db(0.5)),
		"ambience %.2f music %.2f" % [GameSettings.ambience_volume, GameSettings.music_volume])
	var heard: Array[float] = []
	var on_change: Callable = func(v: float) -> void: heard.append(v)
	GameSettings.ambience_volume_changed.connect(on_change)
	GameSettings.set_ambience_volume(0.25)
	GameSettings.set_ambience_volume(0.25)
	GameSettings.ambience_volume_changed.disconnect(on_change)
	TestFixtures.check(res, "ambience setter emits once and sets the bus gain",
		heard.size() == 1 and is_equal_approx(_bus_db(Settings.AMBIENCE_BUS), linear_to_db(0.25))
			and not _bus_mute(Settings.AMBIENCE_BUS),
		"heard %s db %.2f" % [heard, _bus_db(Settings.AMBIENCE_BUS)])
	GameSettings.set_music_volume(0.0)
	TestFixtures.check(res, "music at zero mutes the Music bus", _bus_mute(Settings.MUSIC_BUS),
		"db %.2f" % _bus_db(Settings.MUSIC_BUS))
	GameSettings.set_music_volume(2.0, false)
	TestFixtures.check(res, "volume clamps to 1", is_equal_approx(GameSettings.music_volume, 1.0)
		and not _bus_mute(Settings.MUSIC_BUS), "music %.2f" % GameSettings.music_volume)
	GameSettings.load_settings()
	TestFixtures.check(res, "volumes load the saved values onto the buses",
		is_equal_approx(GameSettings.ambience_volume, 0.25) and is_zero_approx(GameSettings.music_volume)
			and _bus_mute(Settings.MUSIC_BUS) and is_equal_approx(_bus_db(Settings.AMBIENCE_BUS), linear_to_db(0.25)),
		"ambience %.2f music %.2f" % [GameSettings.ambience_volume, GameSettings.music_volume])
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(TEST_CFG)
	TestFixtures.check(res, "volumes save under [audio]",
		is_equal_approx(float(cfg.get_value(Settings.AUDIO_SECTION, Settings.AMBIENCE_VOLUME_KEY, -1.0)), 0.25),
		str(cfg.get_value(Settings.AUDIO_SECTION, Settings.AMBIENCE_VOLUME_KEY, "")))
	cfg.set_value(Settings.AUDIO_SECTION, Settings.MUSIC_VOLUME_KEY, "loud")
	cfg.save(TEST_CFG)
	GameSettings.load_settings()
	TestFixtures.check(res, "a non-numeric volume reads as full volume",
		is_equal_approx(GameSettings.music_volume, 1.0) and not _bus_mute(Settings.MUSIC_BUS),
		"music %.2f" % GameSettings.music_volume)


static func _case_dialog(res: Dictionary, host: Node) -> void:
	var dialog: SettingsDialog = (load("res://Scenes/GUI/Shared/SettingsDialog.tscn") as PackedScene).instantiate()
	host.add_child(dialog)
	await host.get_tree().process_frame
	GameSettings.set_map_weather(Settings.MapQuality.AVERAGE, false)
	GameSettings.set_ambience_volume(0.25, false)
	dialog.open_settings()
	var weather: OptionDropdown = dialog.weather_dropdown()
	var amb: PixelSlider = dialog.ambience_volume_slider()
	var music: PixelSlider = dialog.music_volume_slider()
	TestFixtures.check(res, "dialog shows the weather row and both sliders on the saved values",
		weather != null and amb != null and music != null and weather.selected == &"average"
			and is_equal_approx(amb.value, 25.0) and is_equal_approx(music.value, 100.0),
		"weather %s amb %s music %s" % [weather, amb.value if amb != null else -1.0,
			music.value if music != null else -1.0])
	if weather != null:
		weather.select(&"minimal", true)
	TestFixtures.check(res, "dialog weather pick applies",
		GameSettings.map_weather == Settings.MapQuality.MINIMAL, "weather %d" % GameSettings.map_weather)
	if amb != null:
		amb._apply(60.0)
	if music != null:
		music._apply(40.0)
	TestFixtures.check(res, "dialog sliders apply linear volumes to the buses",
		is_equal_approx(GameSettings.ambience_volume, 0.6) and is_equal_approx(GameSettings.music_volume, 0.4)
			and is_equal_approx(_bus_db(Settings.MUSIC_BUS), linear_to_db(0.4)),
		"ambience %.2f music %.2f" % [GameSettings.ambience_volume, GameSettings.music_volume])
	dialog.queue_free()
	await host.get_tree().process_frame
