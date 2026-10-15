extends Node
#Player settings kept in a ConfigFile; the map quality picks the map render resolution.

signal map_quality_changed(q: int)

enum MapQuality { LOW, MEDIUM, HIGH, MAX }

const QUALITY_NAMES: PackedStringArray = ["low", "medium", "high", "max"]
#Render scale against the band per quality; 0.0 means native window pixels.
const QUALITY_SCALE: PackedFloat32Array = [0.5, 0.7, 1.0, 0.0]
const MAP_SECTION: String = "map"
const QUALITY_KEY: String = "quality"

#Read only from outside; set_map_quality changes it.
var map_quality: int = MapQuality.LOW
#Tests point it at a scratch file before load_settings().
var cfg_path: String = "user://settings.cfg"


func _ready() -> void:
	if not Engine.is_editor_hint():
		load_settings()


#An unknown or missing name reads as LOW.
func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var q: int = MapQuality.LOW
	if cfg.load(cfg_path) == OK:
		q = maxi(QUALITY_NAMES.find(str(cfg.get_value(MAP_SECTION, QUALITY_KEY, ""))), MapQuality.LOW)
	set_map_quality(q, false)


func set_map_quality(q: int, persist: bool = true) -> void:
	var next: int = clampi(q, MapQuality.LOW, MapQuality.MAX)
	if next == map_quality:
		return
	map_quality = next
	map_quality_changed.emit(next)
	if persist:
		save_settings()


#Other sections already in the file are kept.
func save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(cfg_path)
	cfg.set_value(MAP_SECTION, QUALITY_KEY, QUALITY_NAMES[map_quality])
	var err: Error = cfg.save(cfg_path)
	if err != OK:
		push_warning("GameSettings: could not save %s (error %d)" % [cfg_path, err])
