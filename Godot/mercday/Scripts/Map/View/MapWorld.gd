@tool
class_name MapWorld extends Node3D

#Root of Scenes/Map/World.tscn, the one map world: hand-owned, never written by a tool.
#The game instances it through MapView.tscn; MapWorld._ready is the only bind_globals caller.
#The Editor Layers toggles only act in the editor; the game always shows every layer.

const LAYER_NODES: Dictionary = {
	"show_water": ["Water"],
	"show_foliage": ["Foliage", "Ground"],
	"show_structures": ["Settlements", "Forts"],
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


func _ready() -> void:
	_apply_layers()
	if not MapData.has_bake():
		push_warning("MapWorld: no baked terrain at " + MapData.TERRAIN_INDEX)
		return
	MapWorldBind.bind_globals()
	if Engine.is_editor_hint() and not ProjectSettings.settings_changed.is_connected(_rebind):
		ProjectSettings.settings_changed.connect(_rebind)


func _rebind() -> void:
	MapWorldBind.bind_globals()


#Layer nodes are shown at their saved state in the file; the toggles are live only.
func _notification(what: int) -> void:
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_show_nodes(true)
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_apply_layers()


func _apply_layers() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	MapUniforms.set_show_relief(show_height_map)
	MapUniforms.set_show_color(show_color_map)
	_show_nodes(false)


func _show_nodes(force: bool) -> void:
	for prop: String in LAYER_NODES:
		for node_name: String in LAYER_NODES[prop]:
			var node: Node3D = get_node_or_null(node_name) as Node3D
			if node != null:
				node.visible = force or bool(get(prop))
