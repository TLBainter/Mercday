class_name TabbedViewer extends Control

#A viewer page with a TabStrip: it owns the open tab, lights it on the strip and hands each opened
#key to _show_tab, which a viewer overrides to swap its body. A page panel, when named, drops its own content margin
#so the page padding alone sets the inset.

@export var tab_strip_path: NodePath
@export var page_panel_path: NodePath
@export var default_tab: StringName = &""

var tab_strip: TabStrip = null
var _tab: StringName = &""


func _ready() -> void:
	tab_strip = get_node_or_null(tab_strip_path) as TabStrip
	assert(tab_strip != null, "TabbedViewer: tab_strip_path does not reach a TabStrip")
	tab_strip.tab_changed.connect(_open_tab)
	_tab = default_tab
	if _tab == &"" and not tab_strip.keys.is_empty():
		_tab = tab_strip.keys[0]
	tab_strip.set_active(_tab)
	var panel: Control = get_node_or_null(page_panel_path) as Control
	if panel != null:
		GuiStyle.pad_panel(panel, -1.0)


func current_tab() -> StringName:
	return _tab


func current_index() -> int:
	return tab_strip.index_of(_tab)


func tab_button(key: StringName) -> TabButton:
	return tab_strip.button(key)


func tab_at(i: int) -> TabButton:
	return tab_strip.button_at(i)


func tabs() -> Array[TabButton]:
	return tab_strip.buttons()


#Presses the tab the way a click does, so the press runs the same path as the mouse.
func press_tab(key: StringName) -> void:
	var tab: TabButton = tab_button(key)
	if tab != null:
		tab.pressed.emit()


func select_tab(i: int) -> void:
	if i >= 0 and i < tab_strip.keys.size():
		_open_tab(tab_strip.keys[i])


func _open_tab(key: StringName) -> void:
	_tab = key
	tab_strip.set_active(key)
	_show_tab(key)


#Swaps the body to the tab of this key.
func _show_tab(_key: StringName) -> void:
	pass
