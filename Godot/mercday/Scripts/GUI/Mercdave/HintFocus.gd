class_name HintFocus extends Control

#The focus of an open MercDave card or of an event step: dims everything outside the gold box around the shown rect. The
#box starts at a multiple of the rect about its centre and eases onto it while the dim fades in. The event style dims
#harder, starts larger, pads the box and fades the dim in over a soft edge outside it. While an event step waits, the
#box breathes and glows after an idle spell, and the window that holds the target stays clear until a longer idle.
#A focus given several rects draws one box per rect; they enter, breathe and glow together.

const DIM_ALPHA: float = 0.35
const START_SCALE: float = 1.5
const DURATION: float = 0.5
const RING_PX: int = MercdaveLayer.OUTLINE_PX

const EVENT_DIM_ALPHA: float = 0.6
const EVENT_START_SCALE: float = 2.6
const EVENT_DURATION: float = 0.45
const EVENT_PAD_PX: int = 6
const EVENT_SOFT_PX: float = 22.0

const PULSE_IDLE_S: float = 2.5
const PULSE_PERIOD_S: float = HintMarkers.PULSE_PERIOD
const PULSE_RAMP_S: float = 0.6
const PULSE_GROW_PX: float = 8.0
const GLOW_STEP_PX: float = 3.0
const CALM_S: float = 0.15
const WINDOW_IDLE_S: float = 6.0
const WINDOW_FADE_S: float = 4.0
const WINDOW_IDLE_ALPHA: float = 0.24

#Eased progress 0..1.
var level: float = 0.0
#Shade alpha of a blank event focus; below 0 keeps the event dim.
var blank_dim: float = -1.0:
	set(value):
		blank_dim = value
		queue_redraw()

var _id: StringName = &""
var _t: float = 0.0
var _ring_from: Array[Rect2] = []
var _ring_to: Array[Rect2] = []
var _copies: Array[Panel] = []
var _target: Rect2 = Rect2()
var _fixed: bool = false
var _blank: bool = false
var _event_style: bool = false
var _dim: float = 0.0
var _alpha: float = DIM_ALPHA
var _start_scale: float = START_SCALE
var _seconds: float = DURATION
var _pad: float = float(RING_PX)
var _soft: float = 0.0
var _idle: float = 0.0
var _waiting: bool = false
var _calm: bool = false
var _calm_t: float = CALM_S
var _calm_from: float = 0.0
var _pulse: float = 0.0
var _window: Rect2 = Rect2()

@onready var outline: Panel = $Outline


func _ready() -> void:
	set_process(false)


#Follows target for the hint id. A new id, or a follow after focus(), restarts the box and the dim in the hint style.
func follow(target: Rect2, id: StringName, on: bool) -> void:
	if not on:
		visible = false
		outline.visible = false
		for copy: Panel in _copies:
			copy.visible = false
		_id = &""
		_fixed = false
		_blank = false
		level = 0.0
		_dim = 0.0
		_window = Rect2()
		_waiting = false
		_idle = 0.0
		_pulse = 0.0
		set_process(false)
		queue_redraw()
		return
	_target = target
	_ring_to = [target]
	if id != _id or _fixed:
		_id = id
		_fixed = false
		_blank = false
		_dim = 0.0
		_use_style(false)
		_restart()
	_apply()


#Focuses the fixed global rect instead of a followed target; rects, when given, get one box each inside rect. An empty
#rect in the event style dims the whole screen and draws no box. The boxes restart when the focus is new or a rect or
#the style changes; the dim keeps its level.
func focus(rect: Rect2, event_style: bool = false, rects: Array[Rect2] = []) -> void:
	var blank: bool = event_style and not rect.has_area()
	var rings: Array[Rect2] = _rings_of(rect, rects)
	var fresh: bool = not visible or not _fixed or event_style != _event_style
	if not fresh and rect == _target and rings == _ring_to and blank == _blank:
		return
	if fresh:
		_use_style(event_style)
		_dim = 0.0
	_id = &""
	_fixed = true
	_blank = blank
	_target = rect
	_ring_to = rings
	_restart()
	_apply()


#Moves a fixed focus onto rect and rects without restarting the boxes, which keep their progress; an empty rect, a
#blank focus or a changed box count goes through focus() instead.
func move(rect: Rect2, rects: Array[Rect2] = []) -> void:
	var rings: Array[Rect2] = _rings_of(rect, rects)
	if not _fixed or _blank or not rect.has_area() or rings.size() != _ring_to.size():
		focus(rect, _event_style, rings)
		return
	if rect == _target and rings == _ring_to:
		return
	for i: int in mini(rings.size(), _ring_from.size()):
		var from: Rect2 = _ring_from[i]
		_ring_from[i] = Rect2(from.position + rings[i].get_center() - _ring_to[i].get_center(), from.size)
	_target = rect
	_ring_to = rings
	_apply()


static func _rings_of(rect: Rect2, rects: Array[Rect2]) -> Array[Rect2]:
	if rects.is_empty():
		return [rect]
	return rects.duplicate()


#Restarts the idle count and the box entry on the same rect, so a new step on an unchanged target replays the box.
func rearm() -> void:
	_idle = 0.0
	_calm = false
	_calm_t = CALM_S
	_pulse = 0.0
	if visible and _fixed and not _blank:
		_t = 0.0
		_ring_from = _starts()
	set_process(visible)
	_apply()


#Counts idle time toward the pulse and the window shade only while on.
func set_waiting(on: bool) -> void:
	if on == _waiting:
		return
	_waiting = on
	if on and visible:
		set_process(true)


#Stops the pulse and eases the box back to rest.
func calm() -> void:
	if _calm:
		return
	_calm = true
	_calm_t = 0.0
	_calm_from = _pulse
	set_process(visible)


#The global rect of the window that holds the target; it is shaded only by the idle window alpha. Rect2() for none.
func set_window(rect: Rect2) -> void:
	if rect == _window:
		return
	_window = rect
	queue_redraw()


func _process(delta: float) -> void:
	_t = minf(_t + delta, _seconds)
	if _counting():
		_idle += delta
	if _calm and _calm_t < CALM_S:
		_calm_t = minf(_calm_t + delta, CALM_S)
	_pulse = _pulse_now()
	_apply()
	if _t >= _seconds and not _counting() and (not _calm or _calm_t >= CALM_S):
		set_process(false)


func _counting() -> bool:
	return _event_style and _fixed and _waiting and not _calm and visible


func _pulse_now() -> float:
	if _calm:
		return _calm_from * (1.0 - _calm_t / CALM_S)
	if not _event_style or _blank or _idle < PULSE_IDLE_S:
		return 0.0
	var amp: float = clampf((_idle - PULSE_IDLE_S) / PULSE_RAMP_S, 0.0, 1.0)
	return smoothstep(0.0, 1.0, 1.0 - HintMarkers.glow_at(_idle - PULSE_IDLE_S, PULSE_PERIOD_S)) * amp


#Shade alpha inside the target window: clear until WINDOW_IDLE_S of waiting, then up to WINDOW_IDLE_ALPHA.
func window_alpha() -> float:
	return WINDOW_IDLE_ALPHA * clampf((_idle - WINDOW_IDLE_S) / WINDOW_FADE_S, 0.0, 1.0) * _dim


#0 at rest, 1 at the widest breath of the pulse.
func pulse() -> float:
	return _pulse


func _use_style(event_style: bool) -> void:
	_event_style = event_style
	_alpha = EVENT_DIM_ALPHA if event_style else DIM_ALPHA
	_start_scale = EVENT_START_SCALE if event_style else START_SCALE
	_seconds = EVENT_DURATION if event_style else DURATION
	_pad = float(EVENT_PAD_PX if event_style else RING_PX)
	_soft = EVENT_SOFT_PX if event_style else 0.0


func _restart() -> void:
	_t = 0.0
	_ring_from = _starts()
	visible = true
	outline.visible = not _blank
	set_process(true)


#Each box starts at its own rect scaled by the start scale about its own centre.
func _starts() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for to: Rect2 in _ring_to:
		var grown: Vector2 = to.size * _start_scale
		out.append(Rect2(to.get_center() - grown / 2.0, grown))
	return out


func _apply() -> void:
	var u: float = _t / _seconds
	level = 1.0 - pow(1.0 - u, 3.0)
	_dim = maxf(_dim, level)
	var shown: int = 0 if _blank else _ring_to.size()
	var room: Rect2 = get_global_rect()
	var rects: Array[Rect2] = []
	for i: int in shown:
		var to: Rect2 = _ring_to[i]
		var from: Rect2 = _ring_from[i] if i < _ring_from.size() else to
		rects.append(Rect2(from.position.lerp(to.position, level), from.size.lerp(to.size, level)))
	var rings: Array[Rect2] = share_strokes(rects, _pad + PULSE_GROW_PX * _pulse, float(RING_PX))
	for i: int in shown:
		var ring: Rect2 = rings[i]
		if room.has_area() and room.intersects(ring):
			ring = ring.intersection(room)
		var panel: Panel = _panel(i)
		panel.global_position = ring.position
		panel.size = ring.size
	if _blank:
		outline.size = Vector2.ZERO
	for i: int in _copies.size():
		_copies[i].visible = outline.visible and i + 1 < shown
	queue_redraw()


#Each rect grown by grow, except that two rects side by side whose grown boxes would cross meet on one stroke of width
#stroke centred in the gap between them.
static func share_strokes(rects: Array[Rect2], grow: float, stroke: float) -> Array[Rect2]:
	var rings: Array[Rect2] = []
	for rect: Rect2 in rects:
		rings.append(rect.grow(grow))
	var half: float = stroke / 2.0
	for i: int in rects.size():
		for j: int in rects.size():
			var a: Rect2 = rects[i]
			var b: Rect2 = rects[j]
			var rows: bool = a.position.y < b.end.y and b.position.y < a.end.y
			var cols: bool = a.position.x < b.end.x and b.position.x < a.end.x
			var first: Rect2 = rings[i]
			var second: Rect2 = rings[j]
			if rows and not cols and a.end.x <= b.position.x:
				var mid_x: float = (a.end.x + b.position.x) / 2.0
				first.end.x = minf(first.end.x, mid_x + half)
				second = second.grow_side(SIDE_LEFT, minf(0.0, second.position.x - (mid_x - half)))
			elif cols and not rows and a.end.y <= b.position.y:
				var mid_y: float = (a.end.y + b.position.y) / 2.0
				first.end.y = minf(first.end.y, mid_y + half)
				second = second.grow_side(SIDE_TOP, minf(0.0, second.position.y - (mid_y - half)))
			rings[i] = first
			rings[j] = second
	return rings


#The panel of box i: the scene outline first, then copies of it made on demand.
func _panel(i: int) -> Panel:
	if i == 0:
		return outline
	while _copies.size() < i:
		var copy: Panel = outline.duplicate() as Panel
		add_child(copy)
		_copies.append(copy)
	return _copies[i - 1]


func _draw() -> void:
	var shade: Color = Color(0, 0, 0, dim_alpha())
	var whole: Rect2 = Rect2(Vector2.ZERO, size)
	var window: Rect2 = _local_window()
	var inner: Color = Color(0, 0, 0, window_alpha()) if window.has_area() else shade
	if window.has_area():
		for part: Rect2 in frame_parts(whole, window):
			draw_rect(part, shade)
	var room: Rect2 = window if window.has_area() else whole
	if _blank:
		draw_rect(room, inner)
		return
	var soft: float = soft_width()
	for part: Rect2 in cut_parts(room, _soft_holes(soft)):
		draw_rect(part, inner)
	var clear: Color = Color(0, 0, 0, 0)
	var fade: PackedColorArray = PackedColorArray([inner, inner, clear, clear])
	for band: PackedVector2Array in fade_bands():
		draw_polygon(band, fade)
	for i: int in HintHalo.ALPHAS.size():
		var glow: Color = Color(GuiColors.AMBER, HintHalo.ALPHAS[i] * _pulse)
		for part: Rect2 in glow_parts(i):
			draw_rect(part, glow)


#The soft edge quads of every box in local space; a side that would reach into another box is left out.
func fade_bands() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var soft: float = soft_width()
	var holes: Array[Rect2] = _holes()
	for i: int in holes.size():
		for band: PackedVector2Array in edge_bands(holes[i], soft):
			var reach: Rect2 = Rect2(band[0], Vector2.ZERO).expand(band[1]).expand(band[2]).expand(band[3])
			if not _meets_other(reach, holes, i):
				out.append(band)
	return out


#The filled strips of glow ring i around every box in local space, cut where they cross another box.
func glow_parts(i: int) -> Array[Rect2]:
	var parts: Array[Rect2] = []
	var holes: Array[Rect2] = _holes()
	var half: float = GLOW_STEP_PX / 2.0
	for h: int in holes.size():
		var ring: Rect2 = _glow_base(holes[h])
		if not ring.has_area():
			continue
		ring = ring.grow(GLOW_STEP_PX * (i + 1))
		var others: Array[Rect2] = holes.duplicate()
		others.remove_at(h)
		for side: Rect2 in [Rect2(ring.position.x - half, ring.position.y - half, ring.size.x + GLOW_STEP_PX, GLOW_STEP_PX),
				Rect2(ring.position.x - half, ring.end.y - half, ring.size.x + GLOW_STEP_PX, GLOW_STEP_PX),
				Rect2(ring.position.x - half, ring.position.y + half, GLOW_STEP_PX, ring.size.y - GLOW_STEP_PX),
				Rect2(ring.end.x - half, ring.position.y + half, GLOW_STEP_PX, ring.size.y - GLOW_STEP_PX)]:
			parts.append_array(cut_parts(side, others))
	return parts


static func _meets_other(area: Rect2, holes: Array[Rect2], own: int) -> bool:
	for k: int in holes.size():
		if k != own and holes[k].intersects(area):
			return true
	return false


#The glow rings of the pulse in local space, box by box and inner first, each a GLOW_STEP_PX stroke centred on its
#rect. A box near an edge moves the rings inward on that side, so every ring keeps its width on all four sides inside
#the control.
func glow_rects() -> Array[Rect2]:
	var rings: Array[Rect2] = []
	for hole: Rect2 in _holes():
		var base: Rect2 = _glow_base(hole)
		if not base.has_area():
			continue
		for i: int in HintHalo.ALPHAS.size():
			rings.append(base.grow(GLOW_STEP_PX * (i + 1)))
	return rings


func _glow_base(hole: Rect2) -> Rect2:
	if _pulse <= 0.0 or _blank:
		return Rect2()
	var reach: float = GLOW_STEP_PX * (HintHalo.ALPHAS.size() + 0.5)
	return hole.intersection(Rect2(Vector2.ZERO, size).grow(-reach))


#Scrolls each scroll container that holds control until the control lies inside it; a control already inside its
#scroll container leaves that scroll where it is.
static func reveal(control: Control) -> void:
	var node: Node = control.get_parent()
	while node != null:
		var scroll: ScrollContainer = node as ScrollContainer
		if scroll != null and not scroll.get_global_rect().encloses(control.get_global_rect()):
			scroll.ensure_control_visible(control)
		node = node.get_parent()


#The solid shade in local space: the whole control when blank, else the parts around the boxes grown by the soft edge.
func shade_rects() -> Array[Rect2]:
	if _blank:
		return [Rect2(Vector2.ZERO, size)]
	return cut_parts(Rect2(Vector2.ZERO, size), _soft_holes(soft_width()))


func _soft_holes(soft: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for hole: Rect2 in _holes():
		out.append(hole.grow(soft))
	return out


#The parts of outer that no inner covers, each inner clipped to outer: frame_parts for one inner, else bands cut at
#the inner top and bottom edges, each split into the spans that no inner of that band covers.
static func cut_parts(outer: Rect2, inners: Array[Rect2]) -> Array[Rect2]:
	if inners.size() == 1:
		return frame_parts(outer, inners[0])
	var parts: Array[Rect2] = []
	if not outer.has_area():
		return parts
	var solids: Array[Rect2] = []
	var ys: Array[float] = [outer.position.y, outer.end.y]
	for inner: Rect2 in inners:
		var solid: Rect2 = outer.intersection(inner)
		if solid.has_area():
			solids.append(solid)
			ys.append(solid.position.y)
			ys.append(solid.end.y)
	ys.sort()
	for i: int in ys.size() - 1:
		var top: float = ys[i]
		var bottom: float = ys[i + 1]
		if bottom <= top:
			continue
		var spans: Array[Vector2] = []
		for solid: Rect2 in solids:
			if solid.position.y < bottom and solid.end.y > top:
				spans.append(Vector2(solid.position.x, solid.end.x))
		spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var x: float = outer.position.x
		for span: Vector2 in spans:
			if span.x > x:
				parts.append(Rect2(x, top, span.x - x, bottom - top))
			x = maxf(x, span.y)
		if outer.end.x > x:
			parts.append(Rect2(x, top, outer.end.x - x, bottom - top))
	return parts


#The parts of outer around inner, with inner clipped to outer; empty parts are left out.
static func frame_parts(outer: Rect2, inner: Rect2) -> Array[Rect2]:
	var parts: Array[Rect2] = []
	var solid: Rect2 = outer.intersection(inner)
	if not solid.has_area():
		if outer.has_area():
			parts.append(outer)
		return parts
	for part: Rect2 in [Rect2(outer.position.x, outer.position.y, outer.size.x, solid.position.y - outer.position.y),
			Rect2(outer.position.x, solid.end.y, outer.size.x, outer.end.y - solid.end.y),
			Rect2(outer.position.x, solid.position.y, solid.position.x - outer.position.x, solid.size.y),
			Rect2(solid.end.x, solid.position.y, outer.end.x - solid.end.x, solid.size.y)]:
		if part.size.x > 0.0 and part.size.y > 0.0:
			parts.append(part)
	return parts


func _local_window() -> Rect2:
	if not _window.has_area():
		return Rect2()
	return Rect2(_window.position - global_position, _window.size).intersection(Rect2(Vector2.ZERO, size))


func _hole() -> Rect2:
	return Rect2(outline.global_position - global_position, outline.size)


func _holes() -> Array[Rect2]:
	var out: Array[Rect2] = [_hole()]
	for copy: Panel in _copies:
		if copy.visible:
			out.append(Rect2(copy.global_position - global_position, copy.size))
	return out


#The four quads of the soft edge around hole, each as its two outer corners then the two inner corners it fades to.
static func edge_bands(hole: Rect2, soft: float) -> Array[PackedVector2Array]:
	var bands: Array[PackedVector2Array] = []
	if soft <= 0.0:
		return bands
	var outer: Rect2 = hole.grow(soft)
	var o_tl: Vector2 = outer.position
	var o_tr: Vector2 = Vector2(outer.end.x, outer.position.y)
	var o_br: Vector2 = outer.end
	var o_bl: Vector2 = Vector2(outer.position.x, outer.end.y)
	var i_tl: Vector2 = hole.position
	var i_tr: Vector2 = Vector2(hole.end.x, hole.position.y)
	var i_br: Vector2 = hole.end
	var i_bl: Vector2 = Vector2(hole.position.x, hole.end.y)
	bands.append(PackedVector2Array([o_tl, o_tr, i_tr, i_tl]))
	bands.append(PackedVector2Array([o_bl, o_tl, i_tl, i_bl]))
	bands.append(PackedVector2Array([o_br, o_bl, i_bl, i_br]))
	bands.append(PackedVector2Array([o_tr, o_br, i_br, i_tr]))
	return bands


#The merged global rect of the shown boxes.
func ring_rect() -> Rect2:
	var rect: Rect2 = outline.get_global_rect()
	for copy: Panel in _copies:
		if copy.visible:
			rect = rect.merge(copy.get_global_rect())
	return rect


#The global rect of each shown box, the scene outline first; none while no box shows.
func ring_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not outline.visible:
		return out
	out.append(outline.get_global_rect())
	for copy: Panel in _copies:
		if copy.visible:
			out.append(copy.get_global_rect())
	return out


func dim_alpha() -> float:
	if not visible:
		return 0.0
	if _blank and blank_dim >= 0.0:
		return blank_dim * _dim
	return _alpha * _dim


#Width of the soft edge outside the box in pixels; 0 in the hint style.
func soft_edge() -> float:
	return _soft


#The soft edge as drawn: soft_edge() narrowed to the smallest gap between any box and the control edges, so the fade
#has one width on all sides of every box.
func soft_width() -> float:
	var gap: float = INF
	for hole: Rect2 in _holes():
		gap = minf(gap, minf(minf(hole.position.x, hole.position.y), minf(size.x - hole.end.x, size.y - hole.end.y)))
	return clampf(gap, 0.0, _soft)
