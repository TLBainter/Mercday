class_name SettingDefs
extends RefCounted
#The settings tree of the settings window, one row per setting. kind is level (a quality tier key of TIER_OPTIONS),
#volume (linear 0..1), choice (an option key) or check (bool). A row with backed false has no system behind it and
#stores nothing. section and cfg_key place a stored row in the settings file; bus names the audio bus a volume row
#drives. A row with none true lists NONE_OPTION first through options(). Level parents store nothing (backed false)
#and read the common value of the backed level leaves below them.

const TIER_OPTIONS: Array[Dictionary] = [
	{key = &"minimal", label = "Minimal"},
	{key = &"low", label = "Low"},
	{key = &"average", label = "Average"},
	{key = &"high", label = "High"},
	{key = &"ultra", label = "Ultra"},
]
const NONE_OPTION: Dictionary = {key = &"none", label = "None", disabled = true}
const VIEW_OPTIONS: Array[Dictionary] = [
	{key = &"low", label = "Low"},
	{key = &"medium", label = "Medium"},
	{key = &"high", label = "High"},
	{key = &"maximum", label = "Maximum"},
]
const LANGUAGE_OPTIONS: Array[Dictionary] = [
	{key = &"en", label = "English"},
	{key = &"de", label = "Deutsch", disabled = true},
	{key = &"zh", label = "Chinese", disabled = true},
	{key = &"ja", label = "Japanese", disabled = true},
]
#Presets between the two come from DisplayConfig.sizes_for at run time; a size value is a Vector2i, ZERO for Maximum.
const RESOLUTION_OPTIONS: Array[Dictionary] = [
	{key = &"maximum", label = "Maximum"},
	{key = &"custom", label = "Custom"},
]
const MODE_OPTIONS: Array[Dictionary] = [
	{key = &"windowed", label = "Windowed"},
	{key = &"borderless", label = "Borderless"},
	{key = &"fullscreen", label = "Fullscreen"},
]
const NO_OPTIONS: Array[Dictionary] = []

const ROWS: Array[Dictionary] = [
	{key = &"quality", tab = &"graphics", parent = &"", kind = &"level", section = "", cfg_key = "", default = &"average",
		options = TIER_OPTIONS, backed = false, bus = &"", label = "Quality",
		desc = "Sets the quality of every graphical feature at once."},
	{key = &"map", tab = &"graphics", parent = &"quality", kind = &"level", section = "", cfg_key = "", default = &"average",
		options = TIER_OPTIONS, backed = false, bus = &"", label = "Map quality",
		desc = "Quality of the map, including water."},
	{key = &"terrain", tab = &"graphics", parent = &"map", kind = &"level", section = "map", cfg_key = "quality",
		default = &"average", options = TIER_OPTIONS, backed = true, bus = &"", label = "Terrain quality",
		desc = "Voxel detail and terrain shading."},
	{key = &"water", tab = &"graphics", parent = &"map", kind = &"level", section = "map", cfg_key = "water_quality",
		default = &"average", options = TIER_OPTIONS, backed = true, bus = &"", label = "Water quality",
		desc = "Waves, rivers and shorelines."},
	{key = &"foliage", tab = &"graphics", parent = &"map", kind = &"level", section = "", cfg_key = "", default = &"average",
		options = TIER_OPTIONS, backed = false, bus = &"", label = "Foliage", desc = "Trees, grass and shrubs."},
	{key = &"fol_q", tab = &"graphics", parent = &"foliage", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, backed = false, bus = &"", label = "Foliage quality",
		desc = "Detail of each plant."},
	{key = &"fol_a", tab = &"graphics", parent = &"foliage", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, backed = false, bus = &"", label = "Foliage amount",
		desc = "How many plants are drawn."},
	{key = &"fol_d", tab = &"graphics", parent = &"foliage", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, backed = false, bus = &"", label = "Foliage distance",
		desc = "How far away plants are still drawn."},
	{key = &"view_distance", tab = &"graphics", parent = &"map", kind = &"choice", section = "map",
		cfg_key = "view_distance", default = &"medium", options = VIEW_OPTIONS, backed = true, bus = &"",
		label = "View distance", desc = "How far past the view the map keeps its chunks loaded."},
	{key = &"particles", tab = &"graphics", parent = &"quality", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, backed = false, bus = &"", label = "Particles",
		desc = "Quality and abundance of particles and particle effects."},
	{key = &"par_q", tab = &"graphics", parent = &"particles", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, backed = false, bus = &"", label = "Particle quality",
		desc = "Detail of smoke, sparks and dust."},
	{key = &"par_a", tab = &"graphics", parent = &"particles", kind = &"level", section = "map", cfg_key = "particles",
		default = &"low", options = TIER_OPTIONS, none = true, backed = true, bus = &"", label = "Particle amount",
		desc = "None disables all particle effects."},
	{key = &"lighting", tab = &"graphics", parent = &"quality", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, backed = false, bus = &"", label = "Lighting",
		desc = "Quality of lighting."},
	{key = &"light_q", tab = &"graphics", parent = &"lighting", kind = &"level", section = "map", cfg_key = "lighting",
		default = &"low", options = TIER_OPTIONS, none = true, backed = true, bus = &"", label = "Lighting quality",
		desc = "Torches, windows and the day-night cycle."},
	{key = &"shadow_q", tab = &"graphics", parent = &"lighting", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, none = true, backed = false, bus = &"", label = "Shadow quality",
		desc = "Sharpness and reach of shadows."},
	{key = &"reflections", tab = &"graphics", parent = &"quality", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, none = true, backed = false, bus = &"", label = "Reflections",
		desc = "Quality of reflections on water and glass."},
	{key = &"atmosphere", tab = &"graphics", parent = &"quality", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, backed = false, bus = &"", label = "Atmosphere",
		desc = "Quality and intensity of atmospheric effects like fog and rain."},
	{key = &"atm_q", tab = &"graphics", parent = &"atmosphere", kind = &"level", section = "map", cfg_key = "weather",
		default = &"low", options = TIER_OPTIONS, backed = true, bus = &"", label = "Atmosphere quality",
		desc = "Detail of fog, rain and snow."},
	{key = &"atm_i", tab = &"graphics", parent = &"atmosphere", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, none = true, backed = false, bus = &"", label = "Atmosphere intensity",
		desc = "None hides weather visuals but keeps their effects."},
	{key = &"post", tab = &"graphics", parent = &"atmosphere", kind = &"level", section = "", cfg_key = "",
		default = &"average", options = TIER_OPTIONS, none = true, backed = false, bus = &"", label = "Post-processing",
		desc = "Color grading, bloom and screen effects."},
	{key = &"master", tab = &"audio", parent = &"", kind = &"volume", section = "audio", cfg_key = "master_volume",
		default = 1.0, options = NO_OPTIONS, backed = true, bus = &"Master", label = "Master", desc = "Master volume."},
	{key = &"ux", tab = &"audio", parent = &"master", kind = &"volume", section = "audio", cfg_key = "ux_volume",
		default = 0.5, options = NO_OPTIONS, backed = true, bus = &"UI", label = "UX", desc = "Interface sounds."},
	{key = &"ux_buttons", tab = &"audio", parent = &"ux", kind = &"volume", section = "", cfg_key = "", default = 1.0,
		options = NO_OPTIONS, backed = false, bus = &"UI Buttons", label = "Buttons", desc = "Clicks and hovers."},
	{key = &"ux_cues", tab = &"audio", parent = &"ux", kind = &"volume", section = "", cfg_key = "", default = 1.0,
		options = NO_OPTIONS, backed = false, bus = &"UI Cues", label = "Cues", desc = "Confirmations and warnings."},
	{key = &"ux_money", tab = &"audio", parent = &"ux", kind = &"volume", section = "", cfg_key = "", default = 1.0,
		options = NO_OPTIONS, backed = false, bus = &"UI Money", label = "Money", desc = "Coins, notes and payouts."},
	{key = &"ux_notifications", tab = &"audio", parent = &"ux", kind = &"volume", section = "", cfg_key = "",
		default = 1.0, options = NO_OPTIONS, backed = false, bus = &"UI Notifications", label = "Notifications",
		desc = "New mail and alerts."},
	{key = &"mapa", tab = &"audio", parent = &"master", kind = &"volume", section = "audio", cfg_key = "ambience_volume",
		default = 0.5, options = NO_OPTIONS, backed = true, bus = &"Ambience", label = "Map",
		desc = "Sounds of the world map."},
	{key = &"map_cities", tab = &"audio", parent = &"mapa", kind = &"volume", section = "audio", cfg_key = "cities_volume",
		default = 1.0, options = NO_OPTIONS, backed = true, bus = &"Point of Interest", label = "Cities",
		desc = "Crowds, markets and bells."},
	{key = &"map_guild", tab = &"audio", parent = &"mapa", kind = &"volume", section = "", cfg_key = "", default = 1.0,
		options = NO_OPTIONS, backed = false, bus = &"Guild", label = "Guild", desc = "Your guild hall."},
	{key = &"map_vehicles", tab = &"audio", parent = &"mapa", kind = &"volume", section = "audio",
		cfg_key = "vehicles_volume", default = 1.0, options = NO_OPTIONS, backed = true, bus = &"Vehicle",
		label = "Vehicles", desc = "Trains, coaches, ships and airships."},
	{key = &"map_weather", tab = &"audio", parent = &"mapa", kind = &"volume", section = "audio",
		cfg_key = "weather_volume", default = 1.0, options = NO_OPTIONS, backed = true, bus = &"Weather",
		label = "Weather", desc = "Rain, wind and thunder."},
	{key = &"map_world", tab = &"audio", parent = &"mapa", kind = &"volume", section = "audio", cfg_key = "world_volume",
		default = 1.0, options = NO_OPTIONS, backed = true, bus = &"Land", label = "World",
		desc = "Birds, water and wildlife."},
	{key = &"music", tab = &"audio", parent = &"master", kind = &"volume", section = "audio", cfg_key = "music_volume",
		default = 0.5, options = NO_OPTIONS, backed = true, bus = &"Music", label = "Music",
		desc = "Score and musical cues."},
	{key = &"mus_stings", tab = &"audio", parent = &"music", kind = &"volume", section = "audio",
		cfg_key = "stings_volume", default = 1.0, options = NO_OPTIONS, backed = true, bus = &"Sting",
		label = "Local stings", desc = "Short cues for local events."},
	{key = &"mus_bg", tab = &"audio", parent = &"music", kind = &"volume", section = "audio",
		cfg_key = "background_volume", default = 1.0, options = NO_OPTIONS, backed = true, bus = &"Background",
		label = "Background", desc = "The main score."},
	{key = &"language", tab = &"configuration", parent = &"", kind = &"choice", section = "general",
		cfg_key = "language", default = &"en", options = LANGUAGE_OPTIONS, backed = true, bus = &"", label = "Language",
		desc = "Text language for menus, MercDave and mail."},
	{key = &"monitor", tab = &"configuration", parent = &"", kind = &"choice", section = "display", cfg_key = "monitor",
		default = 0, options = NO_OPTIONS, backed = true, bus = &"", label = "Default monitor",
		desc = "Detected displays. MercDay launches on this one from now on."},
	{key = &"resolution", tab = &"configuration", parent = &"", kind = &"choice", section = "display",
		cfg_key = "resolution", default = Vector2i.ZERO, options = RESOLUTION_OPTIONS, backed = true, bus = &"",
		label = "Resolution", desc = "Pick a standard size, or Custom to type your own."},
	{key = &"display_mode", tab = &"configuration", parent = &"", kind = &"choice", section = "display",
		cfg_key = "display_mode", default = &"borderless", options = MODE_OPTIONS, backed = true, bus = &"",
		label = "Display mode", desc = "Windowed, borderless window, or exclusive fullscreen."},
	{key = &"vsync", tab = &"configuration", parent = &"", kind = &"check", section = "display", cfg_key = "vsync",
		default = true, options = NO_OPTIONS, backed = true, bus = &"", label = "VSync",
		desc = "Syncs frames to the monitor to stop tearing."},
]


static func row(key: StringName) -> Dictionary:
	for r: Dictionary in ROWS:
		if r.key == key:
			return r
	return {}


#The options of the row of key; a row with none true leads with the disabled NONE_OPTION.
static func options(key: StringName) -> Array[Dictionary]:
	var def: Dictionary = row(key)
	var out: Array[Dictionary] = [NONE_OPTION] if def.get("none", false) else []
	out.append_array(def.get("options", NO_OPTIONS))
	return out


static func children(key: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in ROWS:
		if r.parent == key:
			out.append(r)
	return out


static func leaves(key: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for child: Dictionary in children(key):
		var below: Array[Dictionary] = leaves(child.key)
		if below.is_empty():
			out.append(child)
		else:
			out.append_array(below)
	return out


#The row of bus among the rows of kind volume; {} when none.
static func row_for_bus(bus: StringName) -> Dictionary:
	for r: Dictionary in ROWS:
		if r.kind == &"volume" and r.bus == bus:
			return r
	return {}
