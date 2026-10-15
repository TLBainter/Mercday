class_name BadgeBurst extends Control

#The fanfare behind the level badge of the level up dialog: a fan of orange rays and a ring that
#grow and fade across one phase. The phase is handed in by the dialog clock, so the burst keeps no
#clock of its own and one moment always draws the same picture. Its size is fixed, so the layout
#never asks it how wide its rays are.

const SIDE: float = 150.0
const RAYS: int = 12
const INNER: float = 40.0
const OUTER: float = 74.0
#Half the angular width of one ray, and the turn the whole fan takes over the growth.
const SPREAD: float = 0.13
const SPIN: float = 0.26
const RING_PX: float = 3.0
const RING_FROM: float = 46.0
const RING_TO: float = 72.0
const RING_FADE: float = 0.7
const RAY_COLOR: Color = GuiColors.ORANGE
const RING_COLOR: Color = GuiColors.ORANGE_HI

@export var phase: float = 0.0:
	set(value):
		phase = clampf(value, 0.0, 1.0)
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIDE, SIDE)


func _draw() -> void:
	if phase <= 0.0 or phase >= 1.0:
		return
	var grow: float = 1.0 - pow(1.0 - phase, 3.0)
	var fade: float = 1.0 - phase
	var mid: Vector2 = size * 0.5
	var near: float = INNER * grow
	var far: float = lerpf(INNER, OUTER, grow)
	for i: int in RAYS:
		_ray(mid, TAU * float(i) / float(RAYS) + SPIN * grow, near, far, Color(RAY_COLOR, fade))
	draw_arc(mid, lerpf(RING_FROM, RING_TO, grow), 0.0, TAU, RAYS * 4,
			Color(RING_COLOR, fade * RING_FADE), RING_PX)


func _ray(mid: Vector2, angle: float, near: float, far: float, tint: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array([
		mid + Vector2.from_angle(angle) * far,
		mid + Vector2.from_angle(angle - SPREAD) * near,
		mid + Vector2.from_angle(angle + SPREAD) * near,
	])
	draw_colored_polygon(points, tint)
