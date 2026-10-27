class_name HudContractModule extends Control

#One active contract on the map: the 56 px image and, while the pointer is on it, the panel beside it with the name, the
#phase line and the crew. The panel is not part of the layout, so a list of modules keeps its height.

signal pressed(entry_id: int)

const SIDE_PX: float = 56.0
const OUTLINE_PX: float = 4.0
const RING_IDLE: Color = GuiColors.BLUE_HI
const RING_HOT: Color = GuiColors.ORANGE
const PANEL_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.35)

@onready var _image: ContractImageBox = $Image
@onready var _wrap: Control = $Wrap
@onready var _panel: PanelContainer = $Wrap/Panel
@onready var _name: Label = $Wrap/Panel/Rows/Name
@onready var _phase: Label = $Wrap/Panel/Rows/Phase
@onready var _crew: ActiveCrew = $Wrap/Panel/Rows/Crew

var entry_id: int = -1
var _run: ActiveRun = null


func _ready() -> void:
	var box: StyleBoxFlat = GuiStyle.flat(GuiColors.BOX_BG, 2, GuiColors.EDGE_HI)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 10.0
	box.shadow_size = 8
	box.shadow_color = PANEL_SHADOW
	_panel.add_theme_stylebox_override("panel", box)
	_name.add_theme_color_override("font_color", GuiColors.ORANGE)
	_image.ring_color = RING_IDLE
	mouse_entered.connect(expand.bind(true))
	mouse_exited.connect(_on_exit)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(SIDE_PX, SIDE_PX)).grow(OUTLINE_PX * 0.5), GuiColors.INK, false, OUTLINE_PX)


func bind(run: ActiveRun) -> void:
	_run = run
	entry_id = run.entry_id
	var view: ContractView = GameState.contract_view(entry_id)
	_name.text = view.name if view != null else "Contract"
	if view != null:
		_image.set_image_path(view.image)
	_crew.set_run(run)
	refresh_phase()


func bound_run() -> ActiveRun:
	return _run


func is_expanded() -> bool:
	return _wrap.visible


func expand(on: bool) -> void:
	if on == _wrap.visible:
		return
	_wrap.visible = on
	_image.ring_color = RING_HOT if on else RING_IDLE
	if on:
		refresh_phase()
		_wrap.reset_size()


func refresh_phase() -> void:
	if _run == null:
		return
	var info: Dictionary = PartyTooltip.describe(_run)
	_phase.text = "%s %s" % [info["verb"], info["place"]]
	if String(info["eta"]) != "":
		_phase.text += ", " + String(info["eta"])


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(entry_id)
		accept_event()


func _on_exit() -> void:
	var at: Vector2 = get_global_mouse_position()
	if not get_global_rect().has_point(at) and not (_wrap.visible and _wrap.get_global_rect().has_point(at)):
		expand(false)
