class_name MenuToggleButton extends SettingsButton

const TIP_HIDE: String = "Hide Main Menu"
const TIP_SHOW: String = "Show Main Menu"

@export var toggle_path: NodePath
@export var dim_path: NodePath
@export var tooltip_path: NodePath

var _dim: CanvasItem = null
var _tip: HudTooltip = null


func _init() -> void:
	super()
	custom_minimum_size = Vector2(56.0, 56.0)
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	disabled_solid = true
	var glyph: IconRect = IconRect.new()
	glyph.name = "Icon"
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.pixel_scale = 2
	glyph.icon = load("res://Art/Map/Atlases/addon_map_ICONS.png") as Texture2D
	add_child(glyph)


func _ready() -> void:
	super()
	var toggle: MainMenuToggle = get_node_or_null(toggle_path) as MainMenuToggle
	_dim = get_node_or_null(dim_path) as CanvasItem
	_tip = get_node_or_null(tooltip_path) as HudTooltip
	if _tip != null: _tip.attach(self, TIP_HIDE)
	if toggle != null:
		toggle.toggled.connect(_on_menu)
		_on_menu(toggle.is_menu_visible())
		toggled.connect(toggle.set_menu_visible)
	GuiFrameStack.add_changed_hook(_sync_enabled)
	tree_exiting.connect(GuiFrameStack.remove_changed_hook.bind(_sync_enabled))
	mouse_entered.connect(_sync_enabled)
	_sync_enabled()


func _gui_input(event: InputEvent) -> void:
	var press: InputEventMouseButton = event as InputEventMouseButton
	if press != null and press.pressed:
		_sync_enabled()


func _on_menu(menu_visible: bool) -> void:
	set_open(menu_visible)
	if _dim != null: _dim.visible = menu_visible
	if _tip != null: _tip.retext(self, TIP_HIDE if menu_visible else TIP_SHOW)


func _sync_enabled() -> void:
	disabled = GuiFrameStack.depth() > 0
