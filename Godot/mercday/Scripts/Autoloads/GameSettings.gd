extends Node
#Player settings kept in a ConfigFile; the map quality picks the map render resolution, the glow level the light pools.

signal map_quality_changed(q: int)
signal map_glow_changed(level: int)

enum MapQuality { LOW, MEDIUM, HIGH, MAX }

const QUALITY_NAMES: PackedStringArray = ["low", "medium", "high", "max"]
#Render scale against the band per quality; 0.0 means native window pixels.
const QUALITY_SCALE: PackedFloat32Array = [0.5, 0.7, 1.0, 0.0]
const MAP_SECTION: String = "map"
const QUALITY_KEY: String = "quality"
const GLOW_KEY: String = "glow"
const GLOW_NAMES: PackedStringArray = ["none", "minimal"]

#Read only from outside; set_map_quality and set_map_glow change them.
var map_quality: int = MapQuality.LOW
var map_glow_level: int = MapConst.GLOW_MINIMAL
#Tests point it at a scratch file before load_settings().
var cfg_path: String = "user://settings.cfg"


func _ready() -> void:
	if not Engine.is_editor_hint():
		load_settings()


#An unknown or missing quality reads as LOW, an unknown or missing glow as minimal.
func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var q: int = MapQuality.LOW
	var g: int = MapConst.GLOW_MINIMAL
	if cfg.load(cfg_path) == OK:
		q = maxi(QUALITY_NAMES.find(str(cfg.get_value(MAP_SECTION, QUALITY_KEY, ""))), MapQuality.LOW)
		var gi: int = GLOW_NAMES.find(str(cfg.get_value(MAP_SECTION, GLOW_KEY, "")))
		g = gi if gi >= 0 else MapConst.GLOW_MINIMAL
	set_map_quality(q, false)
	set_map_glow(g, false)


func set_map_quality(q: int, persist: bool = true) -> void:
	var next: int = clampi(q, MapQuality.LOW, MapQuality.MAX)
	if next == map_quality:
		return
	map_quality = next
	map_quality_changed.emit(next)
	if persist:
		save_settings()


func set_map_glow(level: int, persist: bool = true) -> void:
	var next: int = clampi(level, 0, GLOW_NAMES.size() - 1)
	if next == map_glow_level:
		return
	map_glow_level = next
	map_glow_changed.emit(next)
	if persist:
		save_settings()


#Other sections already in the file are kept.
func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(cfg_path)
	cfg.set_value(MAP_SECTION, QUALITY_KEY, QUALITY_NAMES[map_quality])
	cfg.set_value(MAP_SECTION, GLOW_KEY, GLOW_NAMES[map_glow_level])
	var err: Error = cfg.save(cfg_path)
	if err != OK:
		push_warning("GameSettings: could not save %s (error %d)" % [cfg_path, err])
