extends Node
#Player settings kept in a ConfigFile. Water quality picks the water shader tier, map quality the map render resolution,
#lighting quality the night lights and water flecks, particle amount the smoke puff rate, view distance how far
#past the camera view the map keeps chunks loaded, weather the map weather tier. The quality settings and weather share
#the MapQuality tiers. Ambience and music volumes are linear 0..1 and drive the Ambience and Music buses.
#Every row of SettingDefs reads through value(key) and writes through set_value(key); the eight vars below hold their
#rows and the other stored rows live in one keyed table. A volume row sets its bus over the bus layout dB.
#Lighting MINIMAL: no light pools (glow none), no lit windows, no vehicle lamps, water flecks lit by one noise slope.
#Lighting LOW: minimal glow pools, lit windows and lamps, fire and camp splats, flecks lit by the full slope.
#Lighting AVERAGE: adds the water fresnel sky mix.
#Lighting ULTRA: adds the water sun slope shading.
#Weather MINIMAL: the grade term and the weather sound layer only. LOW: adds the cloud layer and fog sheets.
#Weather AVERAGE: adds the haze post quad and the heat shimmer quad.
#Weather ULTRA: adds the vignette, flash lit clouds and the largest counts.
#HIGH takes the AVERAGE features with counts and strengths halfway between AVERAGE and ULTRA.

signal map_water_quality_changed(q: int)
signal map_quality_changed(q: int)
signal map_light_quality_changed(q: int)
signal map_particles_changed(q: int)
signal map_view_distance_changed(v: int)
signal map_weather_changed(q: int)
signal ambience_volume_changed(v: float)
signal music_volume_changed(v: float)
signal setting_changed(key: StringName, value: Variant)

enum MapQuality { MINIMAL, LOW, AVERAGE, HIGH, ULTRA }

const QUALITY_NAMES: PackedStringArray = ["minimal", "low", "average", "high", "ultra"]
#Render scale against the band per quality; a value s of 0.0 or less runs 1.0 + s of the way from 1.0 to native window
#pixels, so 0.0 is native.
const QUALITY_SCALE: PackedFloat32Array = [0.5, 0.7, 1.0, -0.5, 0.0]
#The map section holds TIER_FORMAT_KEY = TIER_FORMAT. A file without it stores the tier names of LEGACY_NAMES, read once
#onto the tiers of LEGACY_TIERS and written back with the marker.
const TIER_FORMAT_KEY: String = "tier_format"
const TIER_FORMAT: int = 2
const LEGACY_NAMES: PackedStringArray = ["low", "medium", "high", "max"]
const LEGACY_TIERS: PackedInt32Array = [MapQuality.MINIMAL, MapQuality.LOW, MapQuality.AVERAGE, MapQuality.ULTRA]
const MAP_SECTION: String = "map"
const WATER_QUALITY_KEY: String = "water_quality"
const QUALITY_KEY: String = "quality"
const LIGHT_QUALITY_KEY: String = "lighting"
const PARTICLES_KEY: String = "particles"
const WATER_QUALITY_DEFAULT: int = MapQuality.AVERAGE
const QUALITY_DEFAULT: int = MapQuality.AVERAGE
const LIGHT_QUALITY_DEFAULT: int = MapQuality.LOW
const PARTICLES_DEFAULT: int = MapQuality.LOW
const VIEW_DISTANCE_KEY: String = "view_distance"
#Index is the level into MapConst.VIEW_DIST_CHUNKS and VIEW_DIST_PX.
const VIEW_DISTANCE_NAMES: PackedStringArray = ["low", "medium", "high", "maximum"]
const VIEW_DISTANCE_DEFAULT: int = MapConst.VIEW_DIST_DEFAULT
const WEATHER_KEY: String = "weather"
const WEATHER_DEFAULT: int = MapQuality.LOW
const AUDIO_SECTION: String = "audio"
const AMBIENCE_VOLUME_KEY: String = "ambience_volume"
const MUSIC_VOLUME_KEY: String = "music_volume"
const VOLUME_DEFAULT: float = 1.0
const AMBIENCE_BUS: StringName = &"Ambience"
const MUSIC_BUS: StringName = &"Music"
#The rows the eight vars hold.
const VAR_KEYS: Array[StringName] = [&"terrain", &"water", &"light_q", &"par_a", &"view_distance", &"atm_q", &"mapa",
	&"music"]
const DISPLAY_KEYS: Array[StringName] = [&"monitor", &"resolution", &"display_mode", &"vsync"]

#Read only from outside; each changes through its set_map_* setter.
var map_water_quality: int = WATER_QUALITY_DEFAULT
var map_quality: int = QUALITY_DEFAULT
var map_light_quality: int = LIGHT_QUALITY_DEFAULT
var map_particles: int = PARTICLES_DEFAULT
var map_view_distance: int = VIEW_DISTANCE_DEFAULT
var map_weather: int = WEATHER_DEFAULT
var ambience_volume: float = VOLUME_DEFAULT
var music_volume: float = VOLUME_DEFAULT
#Tests point it at a scratch file before load_settings().
var cfg_path: String = "user://settings.cfg"
#Every stored row outside VAR_KEYS, by key.
var _values: Dictionary = {}
var _ambience_scale: float = 1.0
#True while restore_defaults runs, so the display is applied once after it.
var _hold_display: bool = false
#The bus layout dB of each bus apply_bus_volume sets, taken on its first set.
static var _base_db: Dictionary = {}


func _ready() -> void:
	if not Engine.is_editor_hint():
		load_settings()
		_apply_display()


#An unknown or missing name reads as that setting's default. With no file the volumes take their row defaults.
func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var loaded: bool = cfg.load(cfg_path) == OK
	var legacy: bool = loaded and cfg.get_value(MAP_SECTION, TIER_FORMAT_KEY, 0) != TIER_FORMAT
	set_map_water_quality(_read_tier(cfg, loaded, legacy, WATER_QUALITY_KEY, WATER_QUALITY_DEFAULT), false)
	set_map_quality(_read_tier(cfg, loaded, legacy, QUALITY_KEY, QUALITY_DEFAULT), false)
	set_map_light_quality(_read_tier(cfg, loaded, legacy, LIGHT_QUALITY_KEY, LIGHT_QUALITY_DEFAULT), false)
	set_map_particles(_read_tier(cfg, loaded, legacy, PARTICLES_KEY, PARTICLES_DEFAULT), false)
	set_map_view_distance(_read(cfg, loaded, VIEW_DISTANCE_KEY, VIEW_DISTANCE_NAMES, VIEW_DISTANCE_DEFAULT), false)
	set_map_weather(_read_tier(cfg, loaded, legacy, WEATHER_KEY, WEATHER_DEFAULT), false)
	set_ambience_volume(_read_volume(cfg, loaded, AMBIENCE_VOLUME_KEY, SettingDefs.row(&"mapa").default), false)
	set_music_volume(_read_volume(cfg, loaded, MUSIC_VOLUME_KEY, SettingDefs.row(&"music").default), false)
	for def: Dictionary in SettingDefs.ROWS:
		if def.backed and not VAR_KEYS.has(def.key):
			_values[def.key] = _read_row(cfg, loaded, def)
	#The map zoom buses take their player volume on the next MapZoomVolume.apply.
	for def: Dictionary in SettingDefs.ROWS:
		if def.kind == &"volume" and _values.has(def.key) and not MapZoomVolume.BUSES.has(def.bus):
			apply_bus_volume(def.bus, _values[def.key])
	if legacy:
		save_settings()


func _read(cfg: ConfigFile, loaded: bool, key: String, names: PackedStringArray, fallback: int) -> int:
	if not loaded:
		return fallback
	var i: int = names.find(str(cfg.get_value(MAP_SECTION, key, "")))
	return i if i >= 0 else fallback


func _read_tier(cfg: ConfigFile, loaded: bool, legacy: bool, key: String, fallback: int) -> int:
	if not legacy:
		return _read(cfg, loaded, key, QUALITY_NAMES, fallback)
	var i: int = LEGACY_NAMES.find(str(cfg.get_value(MAP_SECTION, key, "")))
	return LEGACY_TIERS[i] if i >= 0 else fallback


#With no file the value is fresh; a missing or non-numeric value in a file reads as VOLUME_DEFAULT.
func _read_volume(cfg: ConfigFile, loaded: bool, key: String, fresh: float) -> float:
	if not loaded:
		return fresh
	var v: Variant = cfg.get_value(AUDIO_SECTION, key, VOLUME_DEFAULT)
	return float(v) if v is float or v is int else VOLUME_DEFAULT


#With no file the row default; a missing or unusable value in a file reads VOLUME_DEFAULT for a volume, else the default.
func _read_row(cfg: ConfigFile, loaded: bool, def: Dictionary) -> Variant:
	if not loaded:
		return def.default
	var fallback: Variant = VOLUME_DEFAULT if def.kind == &"volume" else def.default
	var v: Variant = cfg.get_value(def.section, def.cfg_key, fallback)
	return _normal(def, v) if accepts(def, v) else fallback


func value(key: StringName) -> Variant:
	var def: Dictionary = SettingDefs.row(key)
	if def.is_empty():
		return null
	match key:
		&"terrain":
			return _tier_key(map_quality)
		&"water":
			return _tier_key(map_water_quality)
		&"light_q":
			return _tier_key(map_light_quality)
		&"par_a":
			return _tier_key(map_particles)
		&"atm_q":
			return _tier_key(map_weather)
		&"view_distance":
			return StringName(VIEW_DISTANCE_NAMES[map_view_distance])
		&"mapa":
			return ambience_volume
		&"music":
			return music_volume
	if def.kind == &"level" and not SettingDefs.children(key).is_empty():
		return parent_value(key)
	return _values.get(key, def.default)


#A level parent writes every backed level leaf below it. An unbacked row or a value that is not an enabled option is
#ignored.
func set_value(key: StringName, v: Variant, persist: bool = true) -> void:
	var def: Dictionary = SettingDefs.row(key)
	if def.is_empty():
		return
	var changed: bool = false
	if def.kind == &"level" and not SettingDefs.children(key).is_empty():
		for leaf: Dictionary in _level_leaves(key):
			changed = _store(leaf, v) or changed
	elif def.backed:
		changed = _store(def, v)
	if changed and persist:
		save_settings()


#The common value of the backed level leaves below key, &"custom" when they differ, the row default when none is backed.
func parent_value(key: StringName) -> Variant:
	var leaves: Array[Dictionary] = _level_leaves(key)
	if leaves.is_empty():
		return SettingDefs.row(key).get("default")
	var first: Variant = value(leaves[0].key)
	for leaf: Dictionary in leaves:
		if value(leaf.key) != first:
			return &"custom"
	return first


#Every backed row of tab, or of every tab when tab is empty, back to its default with one save.
func restore_defaults(tab: StringName = &"") -> void:
	var changed: bool = false
	var display: bool = false
	_hold_display = true
	for def: Dictionary in SettingDefs.ROWS:
		if def.backed and (tab == &"" or def.tab == tab):
			var moved: bool = _store(def, def.default)
			changed = moved or changed
			display = display or (moved and DISPLAY_KEYS.has(def.key))
	_hold_display = false
	if display:
		_apply_display()
	if changed:
		save_settings()


#The volume a row plays at: its own value times every volume row above it.
func effective_volume(key: StringName) -> float:
	var def: Dictionary = SettingDefs.row(key)
	var out: float = 1.0
	while not def.is_empty() and def.kind == &"volume":
		out *= float(value(def.key))
		def = SettingDefs.row(def.parent)
	return out


#The player volume of the row bound to bus; 1.0 when no backed row is.
func bus_gain(bus: StringName) -> float:
	var def: Dictionary = SettingDefs.row_for_bus(bus)
	if def.is_empty() or not def.backed:
		return 1.0
	match def.key:
		&"mapa":
			return ambience_volume
		&"music":
			return music_volume
	return float(_values.get(def.key, def.default))


#A multiplier on the Ambience bus over the ambience volume; never stored.
func set_ambience_scale(scale: float) -> void:
	_ambience_scale = maxf(scale, 0.0)
	apply_bus_volume(AMBIENCE_BUS, ambience_volume * _ambience_scale)


#True when v is a value def can hold: a number for a volume, a bool for a check, an enabled option key otherwise.
static func accepts(def: Dictionary, v: Variant) -> bool:
	match def.kind:
		&"volume":
			return v is float or v is int
		&"check":
			return v is bool
	match def.key:
		&"monitor":
			return v is int and int(v) >= 0
		&"resolution":
			return v is Vector2i
	if not (v is String or v is StringName):
		return false
	for option: Dictionary in def.options:
		if option.key == StringName(v):
			return not option.get("disabled", false)
	return false


static func _normal(def: Dictionary, v: Variant) -> Variant:
	if def.kind == &"volume":
		return clampf(float(v), 0.0, 1.0)
	return StringName(v) if v is String else v


func _store(def: Dictionary, v: Variant) -> bool:
	if not accepts(def, v):
		return false
	var before: Variant = value(def.key)
	var next: Variant = _normal(def, v)
	match def.key:
		&"terrain":
			set_map_quality(_tier_index(next), false)
		&"water":
			set_map_water_quality(_tier_index(next), false)
		&"light_q":
			set_map_light_quality(_tier_index(next), false)
		&"par_a":
			set_map_particles(_tier_index(next), false)
		&"atm_q":
			set_map_weather(_tier_index(next), false)
		&"view_distance":
			set_map_view_distance(VIEW_DISTANCE_NAMES.find(str(next)), false)
		&"mapa":
			set_ambience_volume(next, false)
		&"music":
			set_music_volume(next, false)
		_:
			if before == next:
				return false
			_values[def.key] = next
			if def.kind == &"volume":
				_apply_volume(def)
			elif DISPLAY_KEYS.has(def.key) and not _hold_display:
				_apply_display()
			setting_changed.emit(def.key, next)
	return value(def.key) != before


func _level_leaves(key: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for leaf: Dictionary in SettingDefs.leaves(key):
		if leaf.backed and leaf.kind == &"level":
			out.append(leaf)
	return out


func _tier_key(i: int) -> StringName:
	return SettingDefs.TIER_OPTIONS[i].key


func _tier_index(key: StringName) -> int:
	for i: int in SettingDefs.TIER_OPTIONS.size():
		if SettingDefs.TIER_OPTIONS[i].key == key:
			return i
	return QUALITY_DEFAULT


#A bus the map zoom volume writes takes the value through MapZoomVolume.apply; any other bus is set here.
func _apply_volume(def: Dictionary) -> void:
	if MapZoomVolume.BUSES.has(def.bus):
		MapZoomVolume.apply(MapZoomVolume.last_gain)
	else:
		apply_bus_volume(def.bus, float(value(def.key)))


#Suites, previews and shot runs keep their window.
func _apply_display() -> void:
	if HarnessHook.has_user_flags():
		return
	DisplayConfig.apply(value(&"monitor"), value(&"resolution"), value(&"display_mode"), value(&"vsync"))


func set_map_water_quality(q: int, persist: bool = true) -> void:
	var next: int = clampi(q, MapQuality.MINIMAL, MapQuality.ULTRA)
	if next == map_water_quality:
		return
	map_water_quality = next
	map_water_quality_changed.emit(next)
	setting_changed.emit(&"water", value(&"water"))
	if persist:
		save_settings()


#Render scale only; the water tier is map_water_quality.
func set_map_quality(q: int, persist: bool = true) -> void:
	var next: int = clampi(q, MapQuality.MINIMAL, MapQuality.ULTRA)
	if next == map_quality:
		return
	map_quality = next
	map_quality_changed.emit(next)
	setting_changed.emit(&"terrain", value(&"terrain"))
	if persist:
		save_settings()


func set_map_light_quality(q: int, persist: bool = true) -> void:
	var next: int = clampi(q, MapQuality.MINIMAL, MapQuality.ULTRA)
	if next == map_light_quality:
		return
	map_light_quality = next
	map_light_quality_changed.emit(next)
	setting_changed.emit(&"light_q", value(&"light_q"))
	if persist:
		save_settings()


func set_map_particles(q: int, persist: bool = true) -> void:
	var next: int = clampi(q, MapQuality.MINIMAL, MapQuality.ULTRA)
	if next == map_particles:
		return
	map_particles = next
	map_particles_changed.emit(next)
	setting_changed.emit(&"par_a", value(&"par_a"))
	if persist:
		save_settings()


func set_map_view_distance(v: int, persist: bool = true) -> void:
	var next: int = clampi(v, 0, VIEW_DISTANCE_NAMES.size() - 1)
	if next == map_view_distance:
		return
	map_view_distance = next
	map_view_distance_changed.emit(next)
	setting_changed.emit(&"view_distance", value(&"view_distance"))
	if persist:
		save_settings()


func set_map_weather(q: int, persist: bool = true) -> void:
	var next: int = clampi(q, MapQuality.MINIMAL, MapQuality.ULTRA)
	if next == map_weather:
		return
	map_weather = next
	map_weather_changed.emit(next)
	setting_changed.emit(&"atm_q", value(&"atm_q"))
	if persist:
		save_settings()


#The bus is set on every call so a load applies the saved level even when it matches the default.
func set_ambience_volume(v: float, persist: bool = true) -> void:
	var next: float = clampf(v, 0.0, 1.0)
	apply_bus_volume(AMBIENCE_BUS, next * _ambience_scale)
	if is_equal_approx(next, ambience_volume):
		return
	ambience_volume = next
	ambience_volume_changed.emit(next)
	setting_changed.emit(&"mapa", next)
	if persist:
		save_settings()


func set_music_volume(v: float, persist: bool = true) -> void:
	var next: float = clampf(v, 0.0, 1.0)
	apply_bus_volume(MUSIC_BUS, next)
	if is_equal_approx(next, music_volume):
		return
	music_volume = next
	music_volume_changed.emit(next)
	setting_changed.emit(&"music", next)
	if persist:
		save_settings()


#Linear 0..1 onto the bus gain over its layout dB; 0 mutes the bus. A missing bus is skipped.
static func apply_bus_volume(bus: StringName, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		return
	var base: float = _base_db.get_or_add(bus, AudioServer.get_bus_volume_db(index))
	AudioServer.set_bus_mute(index, linear <= 0.0)
	AudioServer.set_bus_volume_db(index, base + linear_to_db(linear) if linear > 0.0 else -80.0)


#Other sections and keys already in the file are kept.
func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(cfg_path)
	cfg.set_value(MAP_SECTION, TIER_FORMAT_KEY, TIER_FORMAT)
	cfg.set_value(MAP_SECTION, WATER_QUALITY_KEY, QUALITY_NAMES[map_water_quality])
	cfg.set_value(MAP_SECTION, QUALITY_KEY, QUALITY_NAMES[map_quality])
	cfg.set_value(MAP_SECTION, LIGHT_QUALITY_KEY, QUALITY_NAMES[map_light_quality])
	cfg.set_value(MAP_SECTION, PARTICLES_KEY, QUALITY_NAMES[map_particles])
	cfg.set_value(MAP_SECTION, VIEW_DISTANCE_KEY, VIEW_DISTANCE_NAMES[map_view_distance])
	cfg.set_value(MAP_SECTION, WEATHER_KEY, QUALITY_NAMES[map_weather])
	cfg.set_value(AUDIO_SECTION, AMBIENCE_VOLUME_KEY, ambience_volume)
	cfg.set_value(AUDIO_SECTION, MUSIC_VOLUME_KEY, music_volume)
	for key: StringName in _values:
		var def: Dictionary = SettingDefs.row(key)
		var v: Variant = _values[key]
		cfg.set_value(def.section, def.cfg_key, str(v) if v is StringName else v)
	var err: Error = cfg.save(cfg_path)
	if err != OK:
		push_warning("GameSettings: could not save %s (error %d)" % [cfg_path, err])
