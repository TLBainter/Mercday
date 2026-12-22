@tool
class_name MapWorld extends Node3D

#Root of Scenes/Map/World.tscn, the one map world: hand-owned, never written by a tool.
#The game instances it through MapView.tscn; MapWorld._ready and _rebind call bind_globals.
#The Editor Layers toggles only act in the editor; the game always shows every layer.

const PREVIEW_START_MIN: int = 360
const LAYER_NODES: Dictionary = {
	"show_water": ["Water"],
	"show_foliage": ["Foliage", "Ground"],
	"show_structures": ["Settlements", "Forts", "Structures"],
	"show_paths": ["Routes"],
	"show_railroads": ["Rail"],
}

@export_group("Editor Layers")
@export var show_height_map: bool = true:
	set(v):
		show_height_map = v
		_apply_layers()
@export var show_color_map: bool = true:
	set(v):
		show_color_map = v
		_apply_layers()
@export var show_water: bool = true:
	set(v):
		show_water = v
		_apply_layers()
@export var show_foliage: bool = true:
	set(v):
		show_foliage = v
		_apply_layers()
@export var show_structures: bool = true:
	set(v):
		show_structures = v
		_apply_layers()
@export var show_paths: bool = true:
	set(v):
		show_paths = v
		_apply_layers()
@export var show_railroads: bool = true:
	set(v):
		show_railroads = v
		_apply_layers()

#Live in the editor and in the game; the scene sets these on instantiation, before any child _ready.
@export_group("Curvature")
@export var curvature_on: bool = true:
	set(v):
		curvature_on = v
		_apply_curve()
#0 flat, 0.5 a bend radius of MapConst.PLANET_RADIUS, 1 twice that bend.
@export_range(0.0, 1.0, 0.01, "prefer_slider") var curvature: float = 0.5:
	set(v):
		curvature = v
		_apply_curve()

@export_group("Editor Preview")
#Minutes since midnight, 6:00 AM to 6:00 AM the next day. Drives the night and daylight uniforms in the editor only.
@export_range(PREVIEW_START_MIN, PREVIEW_START_MIN + 1440, 1, "prefer_slider") var time_of_day: int = 720:
	set(v):
		time_of_day = clampi(v, PREVIEW_START_MIN, PREVIEW_START_MIN + 1440)
		_apply_time()

#Set before the world enters the tree: _ready skips the global sampler bind and finish_bind() does it later.
var defer_bind: bool = false


func _init() -> void:
	MapCurve.set_amount(curvature_on, curvature)


func _ready() -> void:
	MapCurve.set_amount(curvature_on, curvature)
	set_process(false)
	_apply_layers()
	_apply_time()
	if not MapData.has_bake():
		push_warning("MapWorld: no baked terrain at " + MapData.TERRAIN_INDEX)
		return
	if not defer_bind:
		MapWorldBind.bind_globals()
	if Engine.is_editor_hint() and not ProjectSettings.settings_changed.is_connected(_rebind):
		ProjectSettings.settings_changed.connect(_rebind)


func _rebind() -> void:
	MapWorldBind.bind_globals()


#Binds the global samplers a deferred _ready skipped; does nothing once bound.
func finish_bind() -> void:
	if not defer_bind:
		return
	defer_bind = false
	if MapData.has_bake():
		MapWorldBind.bind_globals()


#Layer nodes are shown at their saved state in the file; the toggles are live only.
func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_show_nodes(true)
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_apply_layers()


func _apply_curve() -> void:
	MapCurve.set_amount(curvature_on, curvature)
	if not is_inside_tree():
		return
	var cam: MapCamera = get_node_or_null(^"Camera") as MapCamera
	if cam != null and cam.is_node_ready():
		cam.curve_changed()


func _apply_layers() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	MapUniforms.set_show_relief(show_height_map)
	MapUniforms.set_show_color(show_color_map)
	_show_nodes(false)


func _apply_time() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	MapUniforms.set_night(MapDayNight.night_at(time_of_day))
	MapUniforms.set_daylight(MapDayNight.daylight_at(time_of_day))
	set_process(true)


#The clock label rebuilds the inspector, which drops an active slider drag; it waits for the mouse release.
func _process(_delta: float) -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	set_process(false)
	notify_property_list_changed()


func _get_property_list() -> Array[Dictionary]:
	return [{"name": "clock_time", "type": TYPE_STRING,
		"usage": PROPERTY_USAGE_EDITOR | PROPERTY_USAGE_READ_ONLY}]


func _get(property: StringName) -> Variant:
	if property == &"clock_time":
		return TrynnCalendar.time_text(time_of_day)
	return null


func _show_nodes(force: bool) -> void:
	for prop: String in LAYER_NODES:
		for node_name: String in LAYER_NODES[prop]:
			var node: Node3D = get_node_or_null(node_name) as Node3D
			if node != null:
				node.visible = force or bool(get(prop))
