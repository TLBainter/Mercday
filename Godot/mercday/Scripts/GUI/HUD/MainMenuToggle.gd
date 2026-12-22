class_name MainMenuToggle extends Node
#Owns main menu visibility: ESC with no frame open toggles the grid; MenuToggleButton drives set_menu_visible.
#While the menu is switched off ESC does nothing and the map widgets stay shut. The open menu hides the nodes of
#under_paths that are shown and the HUD tooltip; closing it shows again only the nodes it hid.

signal toggled(menu_visible: bool)
signal enabled_changed(on: bool)

@export var menu_grid_path: NodePath
@export var description_path: NodePath
@export var map_view_path: NodePath
@export var under_paths: Array[NodePath] = []
@export var tooltip_path: NodePath

var _menu_visible: bool = true
var _enabled: bool = true
var _grid: Control = null
var _description: Control = null
var _map_view: MapView = null
var _hidden: Array[CanvasItem] = []


func _ready() -> void:
	_grid = get_node_or_null(menu_grid_path) as Control
	_description = get_node_or_null(description_path) as Control
	_map_view = get_node_or_null(map_view_path) as MapView
	if _map_view != null:
		_map_view.set_menu_open(true)
	_hide_under()


func _unhandled_input(event: InputEvent) -> void:
	if not _enabled or event.is_echo() or not event.is_action_pressed("ui_cancel"):
		return
	if GuiFrameStack.depth() > 0:
		return
	set_menu_visible(not _menu_visible)
	get_viewport().set_input_as_handled()


func set_menu_visible(v: bool) -> void:
	if _menu_visible == v:
		return
	_menu_visible = v
	if _grid != null:
		_grid.visible = v
	if _description != null:
		_description.visible = v
	if _map_view != null:
		_map_view.set_menu_open(v)
	if v:
		_hide_under()
	else:
		_show_under()
	toggled.emit(v)


func _hide_under() -> void:
	for path: NodePath in under_paths:
		var item: CanvasItem = get_node_or_null(path) as CanvasItem
		if item != null and item.visible:
			item.visible = false
			_hidden.append(item)
	var tip: HudTooltip = get_node_or_null(tooltip_path) as HudTooltip
	if tip != null:
		tip.hide_tip()


func _show_under() -> void:
	for item: Variant in _hidden:
		if is_instance_valid(item):
			(item as CanvasItem).visible = true
	_hidden.clear()


func is_menu_visible() -> bool:
	return _menu_visible


func set_enabled(v: bool) -> void:
	if _enabled == v:
		return
	_enabled = v
	enabled_changed.emit(v)


func is_enabled() -> bool:
	return _enabled
