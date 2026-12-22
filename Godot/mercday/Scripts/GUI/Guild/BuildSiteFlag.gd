class_name BuildSiteFlag
extends Button

#A flag planted on a map point: the pole foot stands on the point as the camera moves, the pennant lifts while
#hovered and a press emits chosen with the site id. The chip under the pole shows the text set by set_label. A held flag
#stays hidden.

signal chosen(site_id: String)

const FOOT: Vector2 = Vector2(6.0, 48.0)
const POLE_TOP: float = 4.0
const PENNANT_SIZE: Vector2 = Vector2(24.0, 16.0)
const HOVER_LIFT: float = 2.0
const POLE_WIDTH: float = 2.0

@export var site_id: String = ""
@export var label_path: NodePath
@export var pole_color: Color = GuiColors.CREAM
@export var pennant_color: Color = GuiColors.ORANGE
@export var pennant_hover_color: Color = GuiColors.ORANGE_HI

var held: bool = false:
	set(v):
		held = v
		_place()
var _view: MapView = null
var _img: Vector2 = Vector2.ZERO


func _ready() -> void:
	pressed.connect(func() -> void: chosen.emit(site_id))
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	item_rect_changed.connect(_fit_chip)
	(get_node(label_path) as Control).resized.connect(_fit_chip)


func set_label(text_value: String) -> void:
	(get_node(label_path) as Label).text = text_value


func label_text() -> String:
	return (get_node(label_path) as Label).text


#Keeps the pole foot on image px img of view.
func follow(view: MapView, img: Vector2) -> void:
	_view = view
	_img = img
	_place()


func _process(_delta: float) -> void:
	_place()


func _place() -> void:
	var cam: MapCamera = _view.camera() if _view != null else null
	if held:
		visible = false
		return
	if cam == null:
		return
	var at: Variant = MapCurve.screen_point(cam, MapSpace.img_to_world(_img, cam.ground_y(_img)))
	visible = at != null
	if at == null:
		return
	var screen: Vector2 = _view.get_global_transform() * ((at as Vector2) * _view.render_scale)
	global_position = screen - FOOT


#Centres the chip under the pole and shifts it sideways so it stays inside the viewport.
func _fit_chip() -> void:
	var chip: Control = get_node(label_path) as Control
	var left: float = (size.x - chip.size.x) * 0.5
	var screen_left: float = global_position.x + left
	var width: float = get_viewport_rect().size.x
	chip.position.x = left + clampf(screen_left, 0.0, maxf(width - chip.size.x, 0.0)) - screen_left


func _draw() -> void:
	var lift: float = HOVER_LIFT if is_hovered() else 0.0
	draw_line(Vector2(FOOT.x, POLE_TOP), FOOT, pole_color, POLE_WIDTH)
	var top: Vector2 = Vector2(FOOT.x + POLE_WIDTH * 0.5, POLE_TOP - lift)
	var tip: Vector2 = top + Vector2(PENNANT_SIZE.x, PENNANT_SIZE.y * 0.5)
	draw_colored_polygon(PackedVector2Array([top, tip, top + Vector2(0.0, PENNANT_SIZE.y)]),
		pennant_hover_color if is_hovered() else pennant_color)
