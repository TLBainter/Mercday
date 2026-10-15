class_name MoneyFly extends Control

#The sprites show the amount (coins 1, bills 5, stacks 10, bundles 25, gems 50), shuffled, paced 0.5 s to 2 s, never past 3 s.
#Each sprite takes its own start, arc, bow and pace; every sprite still lands exactly on the counter point.
#Display only: the counter value itself always follows GameState.money_changed.
#A positive amount flies into the counter, a negative one flies out of it.

signal finished(amount: int)

const MAX_SPRITES: int = 48
const TIER_COIN: int = 0
const TIER_BILL: int = 1
const TIER_STACK: int = 2
const TIER_BUNDLE: int = 3
const TIER_GEM: int = 4
const TIER_COUNT: int = 5
const COIN_VALUE: int = 1
const BILL_VALUE: int = 5
const STACK_VALUE: int = 10
const BUNDLE_VALUE: int = 25
const GEM_VALUE: int = 50
const STACK_MIN: int = 11
const BILL_MIN: int = 26
const BUNDLE_MIN: int = 125
const GEM_MIN: int = 125
const TIER_VALUES: Array[int] = [COIN_VALUE, BILL_VALUE, STACK_VALUE, BUNDLE_VALUE, GEM_VALUE]
const TIER_MINS: Array[int] = [0, BILL_MIN, STACK_MIN, BUNDLE_MIN, GEM_MIN]
const COIN_CELLS: int = 4
const STACK_CELL: int = 4
const BILL_CELL_FIRST: int = 5
const BILL_CELLS: int = 2
const BUNDLE_CELL: int = 7
const DURATION: float = 3.0
const FLY_MIN: float = 0.5
const FLY_MAX: float = 2.0
const NOTE_SPAN: float = 0.65
const NOTE_STAGGER: float = 0.045
const ARC_HEIGHT: float = 90.0
const NOTE_SIZE := Vector2(16.0, 16.0)
const START_ORIGIN := Vector2(800.0, 230.0)
const START_STEP := Vector2(24.0, 18.0)
const START_JITTER: float = 40.0
const ARC_MIN: float = 0.4
const ARC_MAX: float = 1.6
const DIP_CHANCE: float = 0.25
const BOW_MAX: float = 40.0
const SPAN_MIN: float = 0.75
const SPAN_MAX: float = 1.3
const STAGGER_JITTER: float = 0.03
const EASE_MIN: float = 0.7
const EASE_MAX: float = 1.4
const START_COLUMNS: int = 4
const COUNTER_POINT := Vector2(64.0, 660.0)
const SPRITES: Texture2D = preload("res://Art/GUI/Money/money_sprites.png")
const SPRITE_CELL: int = 32
const GEM_SPRITES: Texture2D = preload("res://Art/GUI/Money/gem_sprites.png")
const GEM_CELLS: int = 13

var _amount: int = 0
var _count: int = 0
var _duration: float = FLY_MIN
var _time: float = 0.0
var _running: bool = false
var _counter: MoneyMenu = null
var _tiers: PackedInt32Array = PackedInt32Array()
var _cells: PackedInt32Array = PackedInt32Array()
var _values: PackedInt32Array = PackedInt32Array()
var _starts: PackedVector2Array = PackedVector2Array()
var _heights: PackedFloat32Array = PackedFloat32Array()
var _bows: PackedFloat32Array = PackedFloat32Array()
var _spans: PackedFloat32Array = PackedFloat32Array()
var _launches: PackedFloat32Array = PackedFloat32Array()
var _eases: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)
	visible = false


#Returns [gems, bundles, stacks, bills, coins]; tiers open on the whole amount, then split greedily from the top.
static func split(amount: int) -> PackedInt32Array:
	var total: int = absi(amount)
	var rest: int = total
	var out := PackedInt32Array()
	out.resize(TIER_COUNT)
	for k in TIER_COUNT:
		var tier: int = TIER_COUNT - 1 - k
		if total >= TIER_MINS[tier]:
			out[k] = rest / TIER_VALUES[tier]
			rest -= out[k] * TIER_VALUES[tier]
	return out


static func _sum(counts: PackedInt32Array) -> int:
	var n: int = 0
	for c: int in counts:
		n += c
	return n


#Scales a split down to MAX_SPRITES while every tier that was present keeps a sprite.
static func capped(counts: PackedInt32Array) -> PackedInt32Array:
	var n: int = _sum(counts)
	if n <= MAX_SPRITES:
		return counts
	var ratio: float = float(MAX_SPRITES) / float(n)
	var out := PackedInt32Array()
	out.resize(TIER_COUNT)
	for k in TIER_COUNT:
		out[k] = floori(float(counts[k]) * ratio)
		if counts[k] > 0:
			out[k] = maxi(out[k], 1)
	while _sum(out) > MAX_SPRITES:
		var big: int = 0
		for k in range(1, TIER_COUNT):
			if out[k] > out[big]:
				big = k
		out[big] -= 1
	return out


static func sprite_count(amount: int) -> int:
	return _sum(capped(split(amount)))


static func fly_duration(count: int) -> float:
	var share: float = sqrt(float(maxi(count - 1, 0)) / float(MAX_SPRITES - 1))
	return clampf(FLY_MIN + (FLY_MAX - FLY_MIN) * share, FLY_MIN, minf(FLY_MAX, DURATION))


#Starts a fly; a zero amount is ignored so a settle with no change draws nothing.
func play(p_amount: int) -> void:
	if p_amount == 0:
		return
	var counts: PackedInt32Array = capped(split(p_amount))
	var n: int = _sum(counts)
	if n == 0:
		return
	_amount = p_amount
	_count = n
	_time = 0.0
	_duration = fly_duration(n)
	var tiers: Array[int] = []
	for k in TIER_COUNT:
		for _j in counts[k]:
			tiers.append(TIER_COUNT - 1 - k)
	tiers.shuffle()
	var nominal: int = 0
	for tier: int in tiers:
		nominal += _tier_value(tier)
	var leftover: int = absi(p_amount) - nominal
	_tiers.resize(n)
	_cells.resize(n)
	_values.resize(n)
	_starts.resize(n)
	_heights.resize(n)
	_bows.resize(n)
	_spans.resize(n)
	_launches.resize(n)
	_eases.resize(n)
	var window: float = maxf(0.0, _duration - NOTE_SPAN * SPAN_MAX)
	for i in n:
		_tiers[i] = tiers[i]
		_values[i] = _tier_value(tiers[i]) + leftover / n + (1 if i < leftover % n else 0)
		_cells[i] = _pick_cell(tiers[i])
		_starts[i] = _grid_point(i) + Vector2(randf_range(-START_JITTER, START_JITTER),
			randf_range(-START_JITTER, START_JITTER))
		var height: float = ARC_HEIGHT * randf_range(ARC_MIN, ARC_MAX)
		_heights[i] = -height if randf() < DIP_CHANCE else height
		_bows[i] = randf_range(-BOW_MAX, BOW_MAX)
		var span: float = minf(NOTE_SPAN * randf_range(SPAN_MIN, SPAN_MAX), _duration)
		_spans[i] = span
		_launches[i] = clampf(window * float(i) / float(maxi(1, n - 1)) + randf_range(-STAGGER_JITTER, STAGGER_JITTER),
			0.0, _duration - span)
		_eases[i] = randf_range(EASE_MIN, EASE_MAX)
	_running = true
	visible = true
	set_process(true)
	queue_redraw()
	if _counter != null:
		_counter.follow_fly(self)


static func _tier_value(tier: int) -> int:
	return TIER_VALUES[tier]


static func _pick_cell(tier: int) -> int:
	match tier:
		TIER_GEM:
			return randi_range(0, GEM_CELLS - 1)
		TIER_BUNDLE:
			return BUNDLE_CELL
		TIER_STACK:
			return STACK_CELL
		TIER_BILL:
			return BILL_CELL_FIRST + randi_range(0, BILL_CELLS - 1)
	return randi_range(0, COIN_CELLS - 1)


func is_flying() -> bool:
	return _running


func amount() -> int:
	return _amount


func count() -> int:
	return _count


func duration() -> float:
	return _duration


func time() -> float:
	return _time


#Test seam: places the fly at one point in its run without waiting on frames.
func set_time(value: float) -> void:
	_time = clampf(value, 0.0, DURATION)
	queue_redraw()


func finish_now() -> void:
	if not _running:
		return
	_time = _duration
	_stop()


func set_counter(menu: MoneyMenu) -> void:
	_counter = menu


func counter() -> MoneyMenu:
	return _counter


#The counter centre in local space, or the design constant before the bar is laid out.
func counter_point() -> Vector2:
	if _counter != null and _counter.is_inside_tree():
		var point: Vector2 = _counter.counter_point()
		if point != Vector2.ZERO:
			return point - global_position
	return COUNTER_POINT


func _grid_point(index: int) -> Vector2:
	var col: float = float(index % START_COLUMNS)
	var row: float = floorf(float(index) / float(START_COLUMNS))
	return START_ORIGIN + Vector2(col * START_STEP.x, row * START_STEP.y)


func note_tier(index: int) -> int:
	if index >= _tiers.size():
		return TIER_COIN
	return _tiers[index]


func note_cell(index: int) -> int:
	if index >= _cells.size():
		return 0
	return _cells[index]


func note_value(index: int) -> int:
	if index >= _values.size():
		return 0
	return _values[index]


func note_values() -> PackedInt32Array:
	return _values


func note_start(index: int) -> Vector2:
	if index >= _starts.size():
		return _grid_point(index)
	return _starts[index]


func note_launch(index: int) -> float:
	if index >= _launches.size():
		return float(index) * NOTE_STAGGER
	return _launches[index]


func note_span(index: int) -> float:
	if index >= _spans.size():
		return NOTE_SPAN
	return _spans[index]


func note_land(index: int) -> float:
	return note_launch(index) + note_span(index)


func note_height(index: int) -> float:
	if index >= _heights.size():
		return ARC_HEIGHT
	return _heights[index]


func note_bow(index: int) -> float:
	if index >= _bows.size():
		return 0.0
	return _bows[index]


func note_ease(index: int) -> float:
	if index >= _eases.size():
		return 1.0
	return _eases[index]


#An income counts at each sprite's landing, a spend at its launch; same order as note_values.
func tick_times() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in count():
		out.append(note_launch(i) if _amount < 0 else note_land(i))
	return out


func note_progress(index: int) -> float:
	return clampf((_time - note_launch(index)) / note_span(index), 0.0, 1.0)


func note_position(index: int) -> Vector2:
	var p: float = pow(note_progress(index), note_ease(index))
	var from: Vector2 = note_start(index)
	var to: Vector2 = counter_point()
	if _amount < 0:
		var swap: Vector2 = from
		from = to
		to = swap
	var point: Vector2 = NoteIcon.arc_point(from, to, p, note_height(index))
	var direction: Vector2 = (to - from).normalized()
	if direction == Vector2.ZERO:
		return point
	return point + direction.rotated(PI / 2.0) * note_bow(index) * sin(PI * p)


func note_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in count():
		out.append(note_position(i))
	return out


#A note shows only while it is travelling, so the pile never sits at either end.
func note_opacity(index: int) -> float:
	var p: float = note_progress(index)
	if p <= 0.0 or p >= 1.0:
		return 0.0
	return 1.0


func _process(delta: float) -> void:
	if not _running:
		return
	_time += delta
	if _time >= _duration:
		_time = _duration
		_stop()
		return
	queue_redraw()


func _stop() -> void:
	_running = false
	set_process(false)
	visible = false
	queue_redraw()
	finished.emit(_amount)


func _draw() -> void:
	if not _running:
		return
	for i in count():
		if note_opacity(i) <= 0.0:
			continue
		var texture: Texture2D = GEM_SPRITES if note_tier(i) == TIER_GEM else SPRITES
		var source := Rect2(float(note_cell(i) * SPRITE_CELL), 0.0, float(SPRITE_CELL), float(SPRITE_CELL))
		draw_texture_rect_region(texture, Rect2(note_position(i) - NOTE_SIZE * 0.5, NOTE_SIZE), source,
			Color(1.0, 1.0, 1.0, note_opacity(i)))
