class_name UpgradeTreePage extends Control

#A titled page around one upgrade tree: the title row (with a slot for header widgets), a note line, and the
#framed tree. The words, the note colour and the overlay come from the model; the overlay node covers the page
#while the model is locked. Requests and sound cues from the tree pass through.

signal raise_requested(id: String)
signal lower_requested(id: String)
signal link_pressed
signal sound(cue: StringName, control: Control, value: float)
#kind is "block", "cat" or "gate"; an empty kind means the pointer left.
signal hovered(kind: String, key: String)

const TITLE_COLOR: Color = GuiColors.ORANGE
const TITLE_SIZE: int = 13
const TITLE_SPACING: int = 1
const FONT: FontVariation = GuiStyle.SILK_BOLD

#Shown while the model is locked; empty for a page without one.
@export var overlay_path: NodePath
#The panel style of the frame around the tree; null keeps the theme panel.
@export var frame_style: StyleBox:
	set(value):
		frame_style = value
		if is_node_ready():
			_apply_frame()

var model: UpgradeTreeModel = UpgradeTreeModel.new()

@onready var title: Label = $Pad/Rows/Top/Title
@onready var header: HBoxContainer = $Pad/Rows/Top
@onready var note: Label = $Pad/Rows/Note
@onready var tree_frame: Panel = $Pad/Rows/TreeFrame
@onready var tree_host: Control = $Pad/Rows/TreeFrame/TreeHost

var _tree: UpgradeTree = null


func _ready() -> void:
	GuiStyle.paint(title, FONT, TITLE_SIZE, TITLE_COLOR)
	title.add_theme_constant_override(&"font_spacing_glyph", TITLE_SPACING)
	model.changed.connect(refresh)
	_apply_frame()
	_load_tree()
	refresh()


func overlay() -> Control:
	return null if overlay_path.is_empty() else get_node_or_null(overlay_path) as Control


func is_locked() -> bool:
	return model.locked


func note_text() -> String:
	return model.note


func note_color() -> Color:
	return model.note_color


#The hosted tree, or null before the page is ready.
func tree_node() -> UpgradeTree:
	return _tree


func has_tree() -> bool:
	return _tree != null


#Asks the tree to bring one block into view; does nothing before the page is ready.
func focus_upgrade(id: String, level: int) -> bool:
	if _tree == null:
		return false
	_tree.focus_upgrade(id, level)
	return true


#The owner's answer to a refused raise or lower.
func refuse(reason: String, flash: bool = false) -> void:
	if _tree != null:
		_tree.refuse(reason, flash)


func refresh() -> void:
	if not is_node_ready():
		return
	title.text = model.title
	note.text = model.note
	note.add_theme_color_override(&"font_color", model.note_color)
	var cover: Control = overlay()
	if cover != null:
		cover.visible = model.locked


func _apply_frame() -> void:
	if frame_style == null:
		tree_frame.remove_theme_stylebox_override(&"panel")
	else:
		tree_frame.add_theme_stylebox_override(&"panel", frame_style)
	_inset_host()


#The tree sits inside the frame's border, so blocks scrolled to an edge pass under the border instead of over it.
func _inset_host() -> void:
	var box: StyleBox = tree_frame.get_theme_stylebox(&"panel")
	var m: Vector4 = Vector4.ZERO
	if box != null:
		m = Vector4(box.get_margin(SIDE_LEFT), box.get_margin(SIDE_TOP), box.get_margin(SIDE_RIGHT),
			box.get_margin(SIDE_BOTTOM))
	tree_host.offset_left = m.x
	tree_host.offset_top = m.y
	tree_host.offset_right = -m.z
	tree_host.offset_bottom = -m.w


func _load_tree() -> void:
	_tree = UpgradeTree.new()
	_tree.name = "UpgradeTree"
	_tree.model = model
	tree_host.add_child(_tree)
	_tree.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tree.raise_requested.connect(raise_requested.emit)
	_tree.lower_requested.connect(lower_requested.emit)
	_tree.link_pressed.connect(link_pressed.emit)
	_tree.sound.connect(sound.emit)
	_tree.hovered.connect(hovered.emit)
