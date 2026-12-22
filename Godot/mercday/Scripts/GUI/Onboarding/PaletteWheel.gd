class_name PaletteWheel extends Control

#The palette as round swatches on two rings, hues outside and greys inside, each overlapping its neighbours.
#Both rings start at the top and run clockwise; no swatch sits on the centre point.

signal picked(index: int)

const GREYS: int = 8
const SIDE: float = 328.0
const HUE_RADIUS: float = 130.0
const GREY_RADIUS: float = 44.0
const SWATCH: float = 37.0
const OUTLINE_PX: float = 2.0
const PICK_RING_PX: float = 3.0
const SELECTED_SCALE: float = 1.15
const HOVER_SCALE: float = 1.12
const PRESS_SCALE: float = 0.92
const HOVER_LIGHTEN: float = 0.18
const PRESS_DARKEN: float = 0.15
const ARC_POINTS: int = 48

#One painted swatch: its circle, the fill after hover or press, the outline and the pick ring, 0 px when not selected.
class SwatchDraw:
	var index: int
	var centre: Vector2
	var radius: float
	var fill: Color
	var outline_px: float
	var outline_colour: Color
	var ring_px: float
	var ring_colour: Color


var selected: int = -1
var hovered: int = -1
var pressed: int = -1


func _get_minimum_size() -> Vector2:
	return Vector2(SIDE, SIDE)


func swatch_count() -> int:
	return GuildIdentity.PALETTE.size()


func swatch_centre(index: int) -> Vector2:
	var hues: int = swatch_count() - GREYS
	var inner: bool = index >= hues
	var slot: int = index - hues if inner else index
	var angle: float = TAU * float(slot) / float(GREYS if inner else hues)
	return size / 2.0 + Vector2(sin(angle), -cos(angle)) * (GREY_RADIUS if inner else HUE_RADIUS)


#The drawn radius: enlarged when selected, grown a little when hovered (selected or not), sunk when pressed.
func swatch_radius(index: int) -> float:
	var factor: float = SELECTED_SCALE if index == selected else 1.0
	if index == hovered:
		factor *= HOVER_SCALE
	if index == pressed:
		factor *= PRESS_SCALE
	return SWATCH / 2.0 * factor


func swatch_rect(index: int) -> Rect2:
	var radius: float = swatch_radius(index)
	return Rect2(swatch_centre(index) - Vector2(radius, radius), Vector2(radius, radius) * 2.0)


#Back to front: hues, greys, then the hovered swatch, then the selected one.
func draw_order() -> Array[int]:
	var order: Array[int] = []
	for i: int in swatch_count():
		if i != hovered and i != selected:
			order.append(i)
	if hovered >= 0 and hovered < swatch_count() and hovered != selected:
		order.append(hovered)
	if selected >= 0 and selected < swatch_count():
		order.append(selected)
	return order


#The topmost swatch under a point, -1 for none.
func index_at(point: Vector2) -> int:
	var order: Array[int] = draw_order()
	for k: int in range(order.size() - 1, -1, -1):
		var i: int = order[k]
		if point.distance_to(swatch_centre(i)) <= swatch_radius(i):
			return i
	return -1


func select(index: int) -> void:
	selected = index
	queue_redraw()


#What _draw paints, back to front.
func draw_list() -> Array[SwatchDraw]:
	var out: Array[SwatchDraw] = []
	for i: int in draw_order():
		var entry: SwatchDraw = SwatchDraw.new()
		entry.index = i
		entry.centre = swatch_centre(i)
		entry.radius = swatch_radius(i)
		entry.fill = GuildIdentity.PALETTE[i]
		if i == pressed:
			entry.fill = entry.fill.darkened(PRESS_DARKEN)
		elif i == hovered:
			entry.fill = entry.fill.lightened(HOVER_LIGHTEN)
		entry.outline_px = OUTLINE_PX
		entry.outline_colour = GuiColors.BLUE_LO
		entry.ring_px = PICK_RING_PX if i == selected else 0.0
		entry.ring_colour = GuiColors.CREAM
		out.append(entry)
	return out


func _draw() -> void:
	for entry: SwatchDraw in draw_list():
		draw_circle(entry.centre, entry.radius, entry.fill)
		draw_arc(entry.centre, entry.radius - entry.outline_px / 2.0, 0.0, TAU, ARC_POINTS, entry.outline_colour,
			entry.outline_px)
		if entry.ring_px > 0.0:
			draw_arc(entry.centre, entry.radius + entry.ring_px / 2.0, 0.0, TAU, ARC_POINTS, entry.ring_colour, entry.ring_px)


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_hover(index_at(motion.position))
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not click.pressed:
		pressed = -1
		queue_redraw()
		return
	var index: int = index_at(click.position)
	if index >= 0:
		pressed = index
		_hover(index)
		select(index)
		picked.emit(index)
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		pressed = -1
		_hover(-1)
		queue_redraw()


func _hover(index: int) -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if index >= 0 else CURSOR_ARROW
	if index != hovered:
		hovered = index
		queue_redraw()
