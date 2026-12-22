class_name MapAmbienceDebug extends Control
#Ambience debug overlay over a map view: a panel of the pool voices, the ended voices and the MapAmbienceLog ring, and
#world markers for the emitter files in view (speaker playing, muted with a tag otherwise), reach rings round the
#listener and the scored point of each top file. Off unless toggled (MapDebugReadout F6), launched with FLAG or asked
#for by a MapShot token; while off it is not in the tree.

const FLAG: String = "--amb-debug"
const NODE_NAME: StringName = &"AmbienceDebug"
const REDRAW_SEC: float = 0.1
const MAX_MARKERS: int = 40
const RING_POINTS: int = 64
const FONT_SIZE: int = 11
const LINE_PX: float = 13.0
const PANEL_TOP: float = 92.0
const PANEL_GAP: float = 12.0
const LEFT_W: float = 640.0
const RIGHT_W: float = 400.0
#Column x of the voice, ended and event rows from the panel's inner left edge.
const VOICE_TABS: PackedFloat32Array = [0.0, 18.0, 74.0, 222.0, 290.0, 372.0, 444.0]
const ENDED_TABS: PackedFloat32Array = [0.0, 74.0, 222.0, 290.0, 372.0]
const EVENT_TABS: PackedFloat32Array = [0.0, 40.0, 84.0, 230.0]
const ENDED_ROWS: int = 6
const PAD: float = 6.0
const BG: Color = Color(0.0, 0.0, 0.0, 0.86)
const INK: Color = Color(0.92, 0.92, 0.92)
const DIM: Color = Color(0.62, 0.62, 0.62)
const HEAD: Color = Color(1.0, 0.85, 0.35)
const MUTED: Color = Color(0.55, 0.55, 0.55)
const CLASS_COLORS: Dictionary = {
	"sea": Color(0.25, 0.5, 1.0), "coast": Color(0.3, 0.85, 0.95), "lake": Color(0.45, 0.75, 1.0),
	"river": Color(0.35, 0.95, 0.85), "forest": Color(0.3, 0.85, 0.3), "marsh": Color(0.6, 0.7, 0.25),
	"swamp": Color(0.6, 0.7, 0.25), "wetland": Color(0.6, 0.7, 0.25), "desert": Color(0.95, 0.75, 0.35),
	"snow": Color(0.9, 0.95, 1.0), "ice": Color(0.8, 0.9, 1.0), "tundra": Color(0.75, 0.85, 0.9),
	"mountain": Color(0.7, 0.6, 0.5), "hills": Color(0.75, 0.65, 0.45), "plains": Color(0.8, 0.9, 0.4),
	"grassland": Color(0.8, 0.9, 0.4), "city": Color(1.0, 0.55, 0.2), "neutral": Color(0.7, 0.7, 0.7)}

static var _flag: int = -1

#Refresh cost of the last refresh in usec.
var last_refresh_usec: int = 0

var _view: MapView = null
var _amb: MapAmbience = null
var _cam: MapCamera = null
var _day: MapDayNight = null
var _box: Control = null
var _t: float = 0.0
var _dirty: bool = true

var _bcols: int = 0
var _brows: int = 0
var _bstart: PackedInt32Array = PackedInt32Array()
var _bitems: PackedInt32Array = PackedInt32Array()
var _seen: PackedInt32Array = PackedInt32Array()
var _stamp: int = 0
#Per file: bit s set when an emitter plays it in state s (0 day open, 1 night open, 2 day cold, 3 night cold).
var _file_mask: PackedByteArray = PackedByteArray()
var _why_cache: Dictionary = {}

var _left: PackedStringArray = PackedStringArray()
var _left_col: PackedColorArray = PackedColorArray()
var _right: PackedStringArray = PackedStringArray()
var _right_col: PackedColorArray = PackedColorArray()
var _left_tabs: Array[PackedFloat32Array] = []
var _font: Font = null
var _right_tabs: Array[PackedFloat32Array] = []
var _legend: PackedStringArray = PackedStringArray()
var _mk_pos: PackedVector2Array = PackedVector2Array()
var _mk_col: PackedColorArray = PackedColorArray()
var _mk_tag: PackedStringArray = PackedStringArray()
var _mk_on: PackedByteArray = PackedByteArray()
var _mk_box: Array[PackedVector2Array] = []
var _rings: Array[PackedVector2Array] = []
var _ring_label: PackedStringArray = PackedStringArray()
var _ring_at: PackedVector2Array = PackedVector2Array()
var _line_from: PackedVector2Array = PackedVector2Array()
var _line_to: PackedVector2Array = PackedVector2Array()
var _line_col: PackedColorArray = PackedColorArray()
var _line_tag: PackedStringArray = PackedStringArray()
var _ear: Variant = null
var _target_px: Variant = null
var _cursor_px: Variant = null


#True when the game was launched with FLAG.
static func launch_flag() -> bool:
	if _flag < 0:
		_flag = 1 if OS.get_cmdline_user_args().has(FLAG) or OS.get_cmdline_args().has(FLAG) else 0
	return _flag == 1


static func find(view: Control) -> MapAmbienceDebug:
	return view.get_node_or_null(NodePath(NODE_NAME)) as MapAmbienceDebug


#Adds the overlay to view when it is missing; returns it.
static func attach(view: MapView) -> MapAmbienceDebug:
	var d: MapAmbienceDebug = find(view)
	if d == null:
		d = MapAmbienceDebug.new()
		d.name = NODE_NAME
		d._view = view
		view.add_child(d)
	return d


static func detach(view: Control) -> void:
	var d: MapAmbienceDebug = find(view)
	if d != null:
		view.remove_child(d)
		d.queue_free()


#Shows or hides the overlay on view; true when it now shows.
static func toggle(view: MapView) -> bool:
	if find(view) != null:
		detach(view)
		return false
	attach(view)
	return true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 10
	if _view == null:
		_view = get_parent() as MapView
	_cam = _view.camera()
	_box = _view.get_node_or_null("Container") as Control
	for c: Node in _view.get_children():
		if c is MapAmbience:
			_amb = c as MapAmbience
		elif c is MapDayNight:
			_day = c as MapDayNight
	if _cam != null:
		_cam.moved.connect(_mark)
	if _amb != null:
		MapAmbienceLog.watch(_amb.voices())
	refresh()


func _exit_tree() -> void:
	MapAmbienceLog.watch(null)


func _mark() -> void:
	_dirty = true


func _process(delta: float) -> void:
	_t += delta
	if _t < REDRAW_SEC and not _dirty:
		return
	_t = 0.0
	_dirty = false
	refresh()


#Gathers the panel text and the projected markers, then redraws.
func refresh() -> void:
	var t0: int = Time.get_ticks_usec()
	_left.clear()
	_left_col.clear()
	_left_tabs.clear()
	_right.clear()
	_right_col.clear()
	_right_tabs.clear()
	_legend.clear()
	_clear_world()
	if _amb == null or _amb.emitters == null or not _amb.emitters.is_ready() or _cam == null:
		_add_left("AMBIENCE DEBUG (F6)  ambience not ready", HEAD)
	else:
		if _bstart.is_empty():
			_build_index()
		_gather_header()
		_gather_voices()
		_gather_ended()
		_gather_events()
		_gather_world()
	queue_redraw()
	last_refresh_usec = Time.get_ticks_usec() - t0


func _clear_world() -> void:
	_mk_pos.clear()
	_mk_col.clear()
	_mk_tag.clear()
	_mk_on.clear()
	_mk_box.clear()
	_rings.clear()
	_ring_label.clear()
	_ring_at.clear()
	_line_from.clear()
	_line_to.clear()
	_line_col.clear()
	_line_tag.clear()
	_ear = null
	_target_px = null
	_cursor_px = null


func _add_left(s: String, c: Color = INK, tabs: PackedFloat32Array = PackedFloat32Array()) -> void:
	_left.append(s)
	_left_col.append(c)
	_left_tabs.append(tabs)


func _add_right(s: String, c: Color = INK, tabs: PackedFloat32Array = PackedFloat32Array()) -> void:
	_right.append(s)
	_right_col.append(c)
	_right_tabs.append(tabs)


#Emitter grid in BUCKET_PX buckets over the emitter rects, and the state mask of each file.
func _build_index() -> void:
	var em: MapAmbienceEmitters = _amb.emitters
	var n: int = em.count()
	var hi: Vector2 = Vector2.ONE
	for e: int in n:
		hi = hi.max(Vector2(em.rects[e * 4 + 2], em.rects[e * 4 + 3]))
	var b: float = MapAmbienceEmitters.BUCKET_PX
	_bcols = int(hi.x / b) + 1
	_brows = int(hi.y / b) + 1
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(_bcols * _brows + 1)
	counts.fill(0)
	for pass_i: int in 2:
		if pass_i == 1:
			_bstart.resize(_bcols * _brows + 1)
			var run: int = 0
			for k: int in _bcols * _brows:
				_bstart[k] = run
				run += counts[k]
				counts[k] = _bstart[k]
			_bstart[_bcols * _brows] = run
			_bitems.resize(run)
		for e: int in n:
			var x0: int = clampi(int(em.rects[e * 4] / b), 0, _bcols - 1)
			var y0: int = clampi(int(em.rects[e * 4 + 1] / b), 0, _brows - 1)
			var x1: int = clampi(int(em.rects[e * 4 + 2] / b), 0, _bcols - 1)
			var y1: int = clampi(int(em.rects[e * 4 + 3] / b), 0, _brows - 1)
			for by: int in range(y0, y1 + 1):
				for bx: int in range(x0, x1 + 1):
					var k: int = by * _bcols + bx
					if pass_i == 0:
						counts[k] += 1
					else:
						_bitems[counts[k]] = e
						counts[k] += 1
	_seen.resize(n)
	_seen.fill(0)
	_file_mask.resize(em.file_path.size())
	_file_mask.fill(0)
	for e: int in n:
		for s: int in MapAmbienceEmitters.STATES:
			var f: int = em.files[e * 4 + s]
			if f >= 0 and f < _file_mask.size():
				_file_mask[f] |= 1 << s


#Emitters whose rects meet r, each once.
func _query(r: Rect2) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var b: float = MapAmbienceEmitters.BUCKET_PX
	var x0: int = clampi(int(r.position.x / b), 0, _bcols - 1)
	var y0: int = clampi(int(r.position.y / b), 0, _brows - 1)
	var x1: int = clampi(int(r.end.x / b), 0, _bcols - 1)
	var y1: int = clampi(int(r.end.y / b), 0, _brows - 1)
	_stamp += 1
	for by: int in range(y0, y1 + 1):
		for bx: int in range(x0, x1 + 1):
			var k: int = by * _bcols + bx
			for j: int in range(_bstart[k], _bstart[k + 1]):
				var e: int = _bitems[j]
				if _seen[e] != _stamp:
					_seen[e] = _stamp
					out.append(e)
	return out


func _short(f: int) -> String:
	if f < 0 or f >= _amb.emitters.file_path.size():
		return "-"
	return _amb.emitters.file_path[f].get_file().get_basename().trim_prefix("SFX_")


func _class(f: int) -> String:
	if f < 0 or f >= _amb.emitters.file_class.size():
		return "-"
	return _amb.emitters.file_class[f]


static func class_color(cls: String) -> Color:
	if CLASS_COLORS.has(cls):
		return CLASS_COLORS[cls]
	for key: String in CLASS_COLORS:
		if cls.begins_with(key):
			return CLASS_COLORS[key]
	return Color.from_hsv(float(hash(cls) % 360) / 360.0, 0.55, 0.95)


static func _db_text(db: float) -> String:
	if is_nan(db):
		return "  -  "
	if db < -99.0:
		return " -inf"
	return "%5.1f" % db


func _ago(ms: int, minute: int) -> String:
	var real: float = (Time.get_ticks_msec() - ms) / 1000.0
	var game: int = CampaignClock.minutes - minute
	return "g%dm r%.0fs" % [game, real] if game > 0 else "r%.1fs" % real


func _gather_header() -> void:
	var t: MapAmbienceTuning = _amb.tuning if _amb.tuning != null else MapAmbienceTuning.shared()
	var minute: int = int(_day.shown_minute()) if _day != null else CampaignClock.minutes
	var mod: int = TrynnCalendar.minute_of_day(minute)
	var game_mod: int = TrynnCalendar.minute_of_day(CampaignClock.minutes)
	var clock: String = "map clock %02d:%02d" % [mod / 60, mod % 60]
	if game_mod != mod:
		clock += " (game %02d:%02d)" % [game_mod / 60, game_mod % 60]
	var nt: float = MapAmbienceLog.night
	var cursor: Vector2 = _view.cursor_img()
	var v: MapAmbienceVoices = _amb.voices()
	var held: int = 0
	for i: int in v.size():
		if v.file_of(i) >= 0:
			held += 1
	_add_left("AMBIENCE DEBUG (F6)   %s   night %.2f -> %s files   snow %s   class %s" % [clock,
		nt, "night" if nt >= 0.5 else "day", "yes (cold files)" if MapAmbienceLog.cold else "no (open files)",
		_amb.current_class() if _amb.current_class() != "" else "-"], HEAD)
	_add_left("voices %d/%d   plays %d  restarts %d  wraps %d   active %s  covered %s   score %d usec" % [held, v.size(),
		v.plays, v.restarts, v.wraps, "yes" if _amb.is_active() else "no", "yes" if _amb.is_covered() else "no",
		_amb.last_score_usec])
	var ear: Vector2 = MapAmbienceLog.listener
	var mix: String = "cam %d%% mouse %d%%" % [roundi((1.0 - t.mouse_weight) * 100.0), roundi(t.mouse_weight * 100.0)]
	if cursor.x < 0.0:
		mix = "cam 100% (mouse off map)"
	_add_left("listener %d,%d   %s   reach %d px   falloff ^%.1f   top %d of %d" % [int(ear.x), int(ear.y), mix,
		int(MapAmbienceLog.reach), t.falloff_power, MapAmbienceLog.top_n, t.top_files])


func _voice_state(v: MapAmbienceVoices, i: int) -> String:
	var level: float = v.level_of(i)
	var goal: float = v.goal_of(i)
	if v.wrapping_out(i):
		return "seam out"
	if goal <= 0.0:
		return "fading" if level > MapAmbienceVoices.FLOOR_LIN else "linger"
	if level < goal * 0.94:
		return "glide in"
	if level > goal * 1.06:
		return "glide dn"
	return "playing"


func _start_why(slot: int) -> String:
	var why: int = MapAmbienceLog.slot_why[slot]
	var s: String = MapAmbienceLog.WHY_NAMES[why]
	if MapAmbienceLog.slot_rank[slot] >= 0:
		s += " #%d s%.2f d%d" % [MapAmbienceLog.slot_rank[slot] + 1, MapAmbienceLog.slot_score[slot],
			int(MapAmbienceLog.slot_dist[slot])]
	return s


func _gather_voices() -> void:
	var v: MapAmbienceVoices = _amb.voices()
	_add_left("")
	_add_left("#\tstate\tfile\tclass\tnow/start dB\tstarted\tstart reason / fade reason", HEAD, VOICE_TABS)
	for i: int in v.size():
		var f: int = v.file_of(i)
		if f < 0:
			continue
		var state: String = _voice_state(v, i)
		var start_db: float = NAN
		var age: String = "-"
		var why: String = "-"
		if i < MapAmbienceLog.SLOTS and MapAmbienceLog.slot_file[i] == f:
			start_db = MapAmbienceLog.slot_db[i]
			age = _ago(MapAmbienceLog.slot_ms[i], MapAmbienceLog.slot_min[i])
			why = _start_why(i)
			if MapAmbienceLog.slot_fade_ms[i] >= 0 and v.goal_of(i) <= 0.0:
				why = "out: " + _fade_why_slot(i, f)
		var c: Color = class_color(_class(f))
		if state == "linger":
			c = c.darkened(0.45)
		var name: String = _short(f)
		var base: int = _amb.emitters.stack_base(f)
		if base >= 0:
			name = "%s (stack of %s)" % [name, _short(base)]
		_add_left("%d\t%s\t%s\t%s\t%s / %s\t%s\t%s" % [i, state, name, _class(f),
			_db_text(linear_to_db(v.level_of(i))).strip_edges(), _db_text(start_db).strip_edges(), age, why], c, VOICE_TABS)


func _gather_ended() -> void:
	_add_left("")
	_add_left("ENDED\tfile\tclass\tended\tend reason", HEAD, ENDED_TABS)
	var shown: int = 0
	for back: int in MapAmbienceLog.held():
		var k: int = MapAmbienceLog.index_back(back)
		if MapAmbienceLog.ev_kind[k] != MapAmbienceLog.STOP:
			continue
		var f: int = MapAmbienceLog.ev_file[k]
		_add_left("\t%s\t%s\t%s ago\t%s" % [_short(f), _class(f), _ago(MapAmbienceLog.ev_ms[k], MapAmbienceLog.ev_min[k]),
			MapAmbienceLog.WHY_NAMES[MapAmbienceLog.ev_why[k]]], class_color(_class(f)).darkened(0.25), ENDED_TABS)
		shown += 1
		if shown >= ENDED_ROWS:
			break
	if shown == 0:
		_add_left("\tnone in the last %d events" % MapAmbienceLog.CAP, DIM, ENDED_TABS)


func _gather_events() -> void:
	_add_right("EVENTS newest first, %d held of %d" % [MapAmbienceLog.held(), MapAmbienceLog.total], HEAD)
	_add_right("ago\tkind\tfile\treason", HEAD, EVENT_TABS)
	for back: int in MapAmbienceLog.held():
		var k: int = MapAmbienceLog.index_back(back)
		var kind: int = MapAmbienceLog.ev_kind[k]
		var f: int = MapAmbienceLog.ev_file[k]
		var age: float = (Time.get_ticks_msec() - MapAmbienceLog.ev_ms[k]) / 1000.0
		var why: String = MapAmbienceLog.WHY_NAMES[MapAmbienceLog.ev_why[k]]
		if kind == MapAmbienceLog.FADE and MapAmbienceLog.ev_why[k] == MapAmbienceLog.WHY_LEFT_TOP:
			why = _fade_why_event(k)
		if MapAmbienceLog.ev_rank[k] >= 0 and kind != MapAmbienceLog.FADE:
			why += " #%d d%d" % [MapAmbienceLog.ev_rank[k] + 1, int(MapAmbienceLog.ev_dist[k])]
		if kind == MapAmbienceLog.START or kind == MapAmbienceLog.WRAP or kind == MapAmbienceLog.FADE:
			why += " %sdB" % _db_text(MapAmbienceLog.ev_db[k]).strip_edges()
		var hour: int = TrynnCalendar.minute_of_day(MapAmbienceLog.ev_min[k]) / 60
		var what: String = "hour %02d" % hour if f < 0 else _short(f)
		_add_right("%.1fs\t%s\t%s\t%s" % [age, MapAmbienceLog.KIND_NAMES[kind], what, why],
			HEAD.darkened(0.2) if kind == MapAmbienceLog.GATE else class_color(_class(f)), EVENT_TABS)


#Why file f left the top files for listener at with reach r, night share nt and snow cold, from the state mask of f
#and the distance to its nearest emitter.
func _fade_reason(f: int, at: Vector2, r: float, nt: float, cold: bool) -> String:
	if f < 0 or f >= _file_mask.size():
		return MapAmbienceLog.WHY_NAMES[MapAmbienceLog.WHY_LEFT_TOP]
	var m: int = _file_mask[f]
	var night_bits: int = 0b1010
	var cold_bits: int = 0b1100
	if nt >= 0.5 and m & night_bits == 0:
		return "night gate"
	if nt < 0.5 and m & ~night_bits & 0xF == 0:
		return "day gate"
	if cold and m & cold_bits == 0:
		return "climate gate (snow)"
	if not cold and m & ~cold_bits & 0xF == 0:
		return "climate gate (open)"
	var best: float = INF
	for e: int in _query(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)):
		var hit: bool = false
		for s: int in MapAmbienceEmitters.STATES:
			if _amb.emitters.files[e * 4 + s] == f:
				hit = true
		if hit:
			best = minf(best, _amb.emitters.rect_dist(e, at))
	if best >= r:
		return "out of reach"
	return "outranked d%d" % int(best)


func _fade_why_event(k: int) -> String:
	var key: int = MapAmbienceLog.ev_ms[k] * 4096 + MapAmbienceLog.ev_file[k]
	if not _why_cache.has(key):
		if _why_cache.size() > 256:
			_why_cache.clear()
		_why_cache[key] = _fade_reason(MapAmbienceLog.ev_file[k], MapAmbienceLog.ev_at[k], MapAmbienceLog.ev_reach[k],
			MapAmbienceLog.ev_night[k], MapAmbienceLog.ev_cold[k] == 1)
	return _why_cache[key]


func _fade_why_slot(slot: int, f: int) -> String:
	if MapAmbienceLog.slot_fade_why[slot] != MapAmbienceLog.WHY_LEFT_TOP:
		return MapAmbienceLog.WHY_NAMES[MapAmbienceLog.slot_fade_why[slot]]
	for back: int in MapAmbienceLog.held():
		var k: int = MapAmbienceLog.index_back(back)
		if MapAmbienceLog.ev_kind[k] == MapAmbienceLog.FADE and MapAmbienceLog.ev_slot[k] == slot \
				and MapAmbienceLog.ev_file[k] == f:
			return _fade_why_event(k)
	var key: int = MapAmbienceLog.slot_fade_ms[slot] * 4096 + f
	if not _why_cache.has(key):
		_why_cache[key] = _fade_reason(f, MapAmbienceLog.listener, MapAmbienceLog.reach, MapAmbienceLog.night,
			MapAmbienceLog.cold)
	return _why_cache[key]


#Band px of image px p, or null behind the camera.
func _px(p: Vector2) -> Variant:
	var s: Variant = MapCurve.screen_point(_cam, MapSpace.img_to_world(p, _cam.ground_y(p)))
	if s == null:
		return null
	var off: Vector2 = _box.position if _box != null else Vector2.ZERO
	return (s as Vector2) * _view.render_scale + off


func _gather_world() -> void:
	var em: MapAmbienceEmitters = _amb.emitters
	var ear: Vector2 = MapAmbienceLog.listener
	var reach: float = MapAmbienceLog.reach
	var nt: bool = MapAmbienceLog.night >= 0.5
	_ear = _px(ear)
	_target_px = _px(_cam.target())
	var cursor: Vector2 = _view.cursor_img()
	if cursor.x >= 0.0:
		_cursor_px = _px(cursor)
	if reach > 0.0:
		var t: MapAmbienceTuning = _amb.tuning if _amb.tuning != null else MapAmbienceTuning.shared()
		var p: float = maxf(t.falloff_power, 0.01)
		_ring(ear, reach, "reach %d px: 0%%" % int(reach))
		_ring(ear, reach * (1.0 - pow(0.5, 1.0 / p)), "50% level")
		_ring(ear, reach * (1.0 - pow(0.1, 1.0 / p)), "10% level")
	var v: MapAmbienceVoices = _amb.voices()
	var level_of: Dictionary = {}
	for i: int in v.size():
		var f: int = v.file_of(i)
		if f >= 0 and not v.wrapping_out(i):
			level_of[f] = v.level_of(i)
	var rank_of: Dictionary = {}
	for i: int in MapAmbienceLog.top_n:
		var f: int = MapAmbienceLog.top_file[i]
		rank_of[f] = i
		var a: Variant = _ear
		var b: Variant = _px(MapAmbienceLog.top_at[i])
		if a != null and b != null:
			_line_from.append(a)
			_line_to.append(b)
			_line_col.append(class_color(_class(f)))
			_line_tag.append("#%d %sdB" % [i + 1, _db_text(linear_to_db(float(level_of.get(f, 0.0)))).strip_edges()])
	var view_r: Rect2 = _cam.view_rect_img()
	var best: Dictionary = {}
	for e: int in _query(view_r.grow(view_r.size.x * 0.05)):
		var rc: Rect2 = em.rect_of(e)
		var centre: Vector2 = ear.clamp(rc.position, rc.end)
		var base: int = e * 4 + (2 if _amb.classifier != null and _amb.classifier.snowy_peek(centre) else 0)
		var f: int = em.files[base + (1 if nt else 0)]
		var gate: String = ""
		if f < 0:
			f = em.files[base + (0 if nt else 1)]
			gate = "nt-gate" if nt else "day-gate"
			if f < 0:
				var other: int = e * 4 + (0 if base % 4 == 2 else 2)
				f = em.files[other + (1 if nt else 0)]
				gate = "cl-gate"
			if f < 0:
				continue
		var d: float = em.rect_dist(e, ear)
		var key: int = f * 2 + (1 if gate != "" else 0)
		if not best.has(key) or float(best[key][1]) > d:
			best[key] = [e, d, gate, f]
	var picks: Array = best.values()
	picks.sort_custom(func(x: Array, y: Array) -> bool: return float(x[1]) < float(y[1]))
	var classes: Dictionary = {}
	for row: Array in picks.slice(0, MAX_MARKERS):
		var e: int = row[0]
		var d: float = row[1]
		var gate: String = row[2]
		var f: int = row[3]
		var r: Rect2 = em.rect_of(e)
		var pos: Variant = _px(r.get_center().clamp(view_r.position, view_r.end))
		if pos == null:
			continue
		var lvl: float = float(level_of.get(f, 0.0))
		var on: bool = gate == "" and lvl > MapAmbienceVoices.FLOOR_LIN
		var tag: String = gate
		if on:
			tag = "%sdB" % _db_text(linear_to_db(lvl)).strip_edges()
		elif gate == "":
			if d >= reach:
				tag = "far"
			elif rank_of.has(f):
				tag = "#%d silent" % (int(rank_of[f]) + 1)
			else:
				tag = "low"
		var cls: String = _class(f)
		classes[cls] = true
		_mk_pos.append(pos)
		_mk_col.append(class_color(cls))
		_mk_tag.append("%s %s" % [_short(f).left(14), tag])
		_mk_on.append(1 if on else 0)
		var corners: PackedVector2Array = PackedVector2Array()
		for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			var q: Variant = _px(c)
			if q != null:
				corners.append(q)
		_mk_box.append(corners)
	for f: int in level_of:
		classes[_class(f)] = true
	var names: Array = classes.keys()
	names.sort()
	for cls: String in names:
		_legend.append(cls)


func _ring(at: Vector2, radius: float, label: String) -> void:
	if radius <= 0.0:
		return
	var pts: PackedVector2Array = PackedVector2Array()
	var label_at: Variant = null
	for i: int in RING_POINTS + 1:
		var a: float = TAU * float(i) / RING_POINTS
		var q: Variant = _px(at + Vector2(cos(a), sin(a)) * radius)
		if q == null:
			if pts.size() > 1:
				_rings.append(pts)
			pts = PackedVector2Array()
			continue
		pts.append(q)
		if i == RING_POINTS * 3 / 4 or (label_at == null and i == RING_POINTS / 4):
			label_at = q
	if pts.size() > 1:
		_rings.append(pts)
	if label_at != null:
		_ring_label.append(label)
		_ring_at.append(label_at)


func _draw() -> void:
	var font: Font = _plain_font()
	var area: Rect2 = Rect2(Vector2.ZERO, size)
	for pts: PackedVector2Array in _rings:
		draw_polyline(pts, Color(1.0, 1.0, 0.6, 0.55), 1.5)
	for i: int in _ring_label.size():
		_text(font, _ring_at[i] + Vector2(4.0, -3.0), _ring_label[i], Color(1.0, 1.0, 0.6))
	for i: int in _line_from.size():
		draw_dashed_line(_line_from[i], _line_to[i], Color(_line_col[i], 0.7), 1.0, 5.0)
	for i: int in _mk_pos.size():
		var c: Color = _mk_col[i]
		var box: PackedVector2Array = _mk_box[i]
		if box.size() == 4:
			var closed: PackedVector2Array = box.duplicate()
			closed.append(box[0])
			draw_polyline(closed, Color(c, 0.35 if _mk_on[i] == 1 else 0.18), 1.0)
		if area.has_point(_mk_pos[i]):
			_speaker(_mk_pos[i], c if _mk_on[i] == 1 else c.lerp(MUTED, 0.5), _mk_on[i] == 1)
			_text(font, _mk_pos[i] + Vector2(11.0, 4.0), _mk_tag[i], c if _mk_on[i] == 1 else c.lerp(MUTED, 0.4))
	for i: int in _line_to.size():
		_text(font, _line_to[i] + Vector2(12.0, 16.0 + 12.0 * float(i % 3)), _line_tag[i], _line_col[i])
	if _target_px != null and _cursor_px != null:
		draw_line(_target_px, _cursor_px, Color(1.0, 1.0, 1.0, 0.35), 1.0)
	if _target_px != null:
		var tp: Vector2 = _target_px
		draw_rect(Rect2(tp - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), Color.WHITE, false, 1.0)
		var cw: float = font.get_string_size("cam", HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
		_text(font, tp + Vector2(-8.0 - cw, 24.0), "cam", Color.WHITE)
	if _cursor_px != null:
		var cp: Vector2 = _cursor_px
		draw_arc(cp, 4.0, 0.0, TAU, 12, Color.WHITE, 1.0)
		_text(font, cp + Vector2(8.0, 26.0), "mouse", Color.WHITE)
	if _ear != null:
		var ep: Vector2 = _ear
		var red: Color = Color(1.0, 0.3, 0.3)
		draw_line(ep - Vector2(9.0, 0.0), ep + Vector2(9.0, 0.0), red, 2.0)
		draw_line(ep - Vector2(0.0, 9.0), ep + Vector2(0.0, 9.0), red, 2.0)
		draw_arc(ep, 5.0, 0.0, TAU, 16, red, 1.5)
		_text(font, ep + Vector2(12.0, -14.0), "listener", red)
	_panel(font, Vector2(PANEL_GAP, PANEL_TOP), LEFT_W, _left, _left_col, _left_tabs, true)
	var rx: float = maxf(size.x - RIGHT_W - PANEL_GAP, PANEL_GAP + LEFT_W + PANEL_GAP)
	if rx + RIGHT_W <= size.x:
		_panel(font, Vector2(rx, PANEL_TOP), RIGHT_W, _right, _right_col, _right_tabs, false)


#Theme font with ligatures off and wider spaces, so "fi" in file names draws as two letters.
func _plain_font() -> Font:
	if _font == null:
		var fv: FontVariation = FontVariation.new()
		fv.base_font = get_theme_default_font()
		fv.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("liga"): 0}
		fv.spacing_space = 4
		fv.spacing_glyph = 1
		_font = fv
	return _font


func _text(font: Font, at: Vector2, s: String, c: Color) -> void:
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, 3, Color(0.0, 0.0, 0.0, 0.85))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, c)


func _panel(font: Font, at: Vector2, w: float, rows: PackedStringArray, cols: PackedColorArray,
		tabs: Array[PackedFloat32Array], legend: bool) -> void:
	var fit: int = maxi(int((size.y - at.y - PANEL_GAP - PAD * 2.0) / LINE_PX) - (2 if legend else 0), 1)
	var n: int = mini(rows.size(), fit)
	var h: float = n * LINE_PX + PAD * 2.0 + (LINE_PX * 1.6 if legend and not _legend.is_empty() else 0.0)
	draw_rect(Rect2(at, Vector2(w, h)), BG)
	for i: int in n:
		var y: float = at.y + PAD + LINE_PX * (i + 1) - 3.0
		var stops: PackedFloat32Array = tabs[i]
		var cells: PackedStringArray = rows[i].split("\t") if not stops.is_empty() else PackedStringArray([rows[i]])
		for j: int in mini(cells.size(), maxi(stops.size(), 1)):
			var x: float = stops[j] if not stops.is_empty() else 0.0
			var room: float = (stops[j + 1] - x - 4.0) if j + 1 < stops.size() and j + 1 < cells.size() else w - PAD * 2.0 - x
			draw_string(font, Vector2(at.x + PAD + x, y), cells[j], HORIZONTAL_ALIGNMENT_LEFT, maxf(room, 1.0), FONT_SIZE,
				cols[i])
	if not legend or _legend.is_empty():
		return
	var x: float = at.x + PAD
	var y: float = at.y + PAD + LINE_PX * n + LINE_PX * 0.4
	for cls: String in _legend:
		var tw: float = font.get_string_size(cls, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
		if x + 14.0 + tw > at.x + w - PAD:
			break
		draw_rect(Rect2(Vector2(x, y), Vector2(9.0, 9.0)), class_color(cls))
		draw_string(font, Vector2(x + 12.0, y + 9.0), cls, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, INK)
		x += 22.0 + tw


#Speaker glyph at p: box and cone, with two sound arcs when on, else a slash through it.
func _speaker(p: Vector2, c: Color, on: bool) -> void:
	var dark: Color = Color(0.0, 0.0, 0.0, 0.8)
	var body: PackedVector2Array = PackedVector2Array([p + Vector2(-7.0, -2.5), p + Vector2(-4.0, -2.5),
		p + Vector2(0.0, -6.0), p + Vector2(0.0, 6.0), p + Vector2(-4.0, 2.5), p + Vector2(-7.0, 2.5)])
	var ring: PackedVector2Array = body.duplicate()
	ring.append(body[0])
	draw_colored_polygon(body, c)
	draw_polyline(ring, dark, 1.0)
	if on:
		draw_arc(p + Vector2(0.0, 0.0), 4.0, -0.9, 0.9, 6, c, 1.5)
		draw_arc(p + Vector2(0.0, 0.0), 7.5, -0.9, 0.9, 8, c, 1.5)
	else:
		draw_line(p + Vector2(-9.0, 7.0), p + Vector2(7.0, -7.0), dark, 3.5)
		draw_line(p + Vector2(-9.0, 7.0), p + Vector2(7.0, -7.0), Color(1.0, 0.35, 0.35), 1.5)
