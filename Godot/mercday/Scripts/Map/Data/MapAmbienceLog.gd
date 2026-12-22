class_name MapAmbienceLog extends RefCounted
#Recorder of ambience voice events for the ambience debug overlay. MapAmbience hands it the score context of each
#score (tick) and MapAmbienceVoices records each start, loop wrap, fade, stop and player take (record). Every write
#lands in packed arrays sized once, a ring of the last CAP events and a row per pool slot, so recording costs a few
#stores whether or not the overlay shows. One voice pool feeds it at a time: the one watched by the overlay, else the
#pool of the ambience shown last; calls from any other pool are dropped.

const START: int = 0
const WRAP: int = 1
const FADE: int = 2
const STOP: int = 3
const GATE: int = 4
const KIND_NAMES: PackedStringArray = ["start", "wrap", "fade", "stop", "gate"]

#Reasons. A start in the last score's top files is TOP, else UNDERLAY (the neutral land loop); a fade while the map
#is hidden is HIDDEN, else LEFT_TOP.
const WHY_TOP: int = 0
const WHY_UNDERLAY: int = 1
const WHY_WRAP_POINT: int = 2
const WHY_LEFT_TOP: int = 3
const WHY_HIDDEN: int = 4
const WHY_LINGER: int = 5
const WHY_WRAP_DONE: int = 6
const WHY_TAKEN: int = 7
const WHY_NIGHT_ON: int = 8
const WHY_NIGHT_OFF: int = 9
const WHY_SNOW_ON: int = 10
const WHY_SNOW_OFF: int = 11
const WHY_NAMES: PackedStringArray = ["entered top", "neutral underlay", "loop seam", "left top", "map hidden",
	"silent past linger", "seam crossfade done", "player taken", "night on", "night off", "snow on", "snow off"]

const CAP: int = 24
const SLOTS: int = 32

#Events ever recorded; the newest sits at (total - 1) % CAP.
static var total: int = 0
#Score context of the last tick.
static var listener: Vector2 = Vector2.ZERO
static var reach: float = 0.0
static var night: float = 0.0
static var cold: bool = false
static var active: bool = false
static var ticks: int = 0
static var top_n: int = 0
static var top_file: PackedInt32Array = PackedInt32Array()
static var top_score: PackedFloat32Array = PackedFloat32Array()
static var top_heard: PackedFloat32Array = PackedFloat32Array()
static var top_at: PackedVector2Array = PackedVector2Array()

#Voice pool the events come from; null takes any.
static var source: Object = null
static var _watched: bool = false
static var _sized: bool = false
static var ev_ms: PackedInt64Array = PackedInt64Array()
static var ev_min: PackedInt32Array = PackedInt32Array()
static var ev_kind: PackedInt32Array = PackedInt32Array()
static var ev_why: PackedInt32Array = PackedInt32Array()
static var ev_file: PackedInt32Array = PackedInt32Array()
static var ev_slot: PackedInt32Array = PackedInt32Array()
static var ev_db: PackedFloat32Array = PackedFloat32Array()
static var ev_score: PackedFloat32Array = PackedFloat32Array()
static var ev_rank: PackedInt32Array = PackedInt32Array()
static var ev_dist: PackedFloat32Array = PackedFloat32Array()
static var ev_night: PackedFloat32Array = PackedFloat32Array()
static var ev_cold: PackedByteArray = PackedByteArray()
static var ev_at: PackedVector2Array = PackedVector2Array()
static var ev_reach: PackedFloat32Array = PackedFloat32Array()
#Per pool slot: the start of the file it holds and its latest fade (fade_ms -1 while wanted).
static var slot_file: PackedInt32Array = PackedInt32Array()
static var slot_ms: PackedInt64Array = PackedInt64Array()
static var slot_min: PackedInt32Array = PackedInt32Array()
static var slot_db: PackedFloat32Array = PackedFloat32Array()
static var slot_score: PackedFloat32Array = PackedFloat32Array()
static var slot_rank: PackedInt32Array = PackedInt32Array()
static var slot_dist: PackedFloat32Array = PackedFloat32Array()
static var slot_why: PackedInt32Array = PackedInt32Array()
static var slot_fade_ms: PackedInt64Array = PackedInt64Array()
static var slot_fade_why: PackedInt32Array = PackedInt32Array()


static func _size() -> void:
	_sized = true
	ev_min.resize(CAP)
	ev_kind.resize(CAP)
	ev_why.resize(CAP)
	ev_file.resize(CAP)
	ev_slot.resize(CAP)
	ev_rank.resize(CAP)
	ev_db.resize(CAP)
	ev_score.resize(CAP)
	ev_dist.resize(CAP)
	ev_night.resize(CAP)
	ev_reach.resize(CAP)
	ev_ms.resize(CAP)
	ev_cold.resize(CAP)
	ev_at.resize(CAP)
	slot_file.resize(SLOTS)
	slot_min.resize(SLOTS)
	slot_rank.resize(SLOTS)
	slot_why.resize(SLOTS)
	slot_fade_why.resize(SLOTS)
	slot_db.resize(SLOTS)
	slot_score.resize(SLOTS)
	slot_dist.resize(SLOTS)
	slot_ms.resize(SLOTS)
	slot_fade_ms.resize(SLOTS)
	slot_file.fill(-1)
	slot_fade_ms.fill(-1)
	top_file.resize(SLOTS)
	top_score.resize(SLOTS)
	top_heard.resize(SLOTS)
	top_at.resize(SLOTS)


#Empties the ring and the slot rows.
static func clear() -> void:
	_size()
	total = 0
	ticks = 0
	top_n = 0
	source = null
	_watched = false
	active = false


#Pins the log to voice pool pool (null unpins and keeps the events); a new pool empties it.
static func watch(pool: Object) -> void:
	if pool == null:
		_watched = false
		return
	if pool != source:
		clear()
	source = pool
	_watched = pool != null


static func _takes(src: Object) -> bool:
	return src == null or source == null or src == source


#Score context: the listener, reach and night share, whether the listener stands on a snowy cell and the n top files
#of emitters. A crossing of night 0.5 or of the snow line records a GATE event.
static func tick(emitters: MapAmbienceEmitters, at: Vector2, r: float, nt: float, snow: bool, n: int,
		src: Object = null) -> void:
	if not _takes(src):
		return
	if not _sized:
		_size()
	var was_night: bool = night >= 0.5
	var was_cold: bool = cold
	listener = at
	reach = r
	night = nt
	cold = snow
	active = true
	top_n = mini(n, SLOTS)
	for i: int in top_n:
		top_file[i] = emitters.top_file[i]
		top_score[i] = emitters.top_score[i]
		top_heard[i] = emitters.top_heard[i]
		top_at[i] = emitters.top_at[i]
	ticks += 1
	if ticks == 1:
		return
	if was_night != (nt >= 0.5):
		record(GATE, -1, WHY_NIGHT_ON if nt >= 0.5 else WHY_NIGHT_OFF, 0.0)
	if was_cold != snow:
		record(GATE, -1, WHY_SNOW_ON if snow else WHY_SNOW_OFF, 0.0)


#Shown state of the ambience owning pool src; a shown ambience takes the log unless the overlay watches another pool.
static func set_active(on: bool, src: Object = null) -> void:
	if on and not _watched and src != null and src != source:
		clear()
		source = src
	if _takes(src):
		active = on


#Records event kind of file (-1 none) for reason at gain_db on pool slot (-1 none) of pool src. A START or WRAP with
#rank -1 takes its rank, score and distance from the last tick's top files.
static func record(kind: int, file: int, reason: int, gain_db: float, score: float = NAN, rank: int = -1,
		slot: int = -1, src: Object = null) -> void:
	if not _takes(src):
		return
	if not _sized:
		_size()
	var dist: float = -1.0
	if rank < 0 and file >= 0:
		for i: int in top_n:
			if top_file[i] == file:
				rank = i
				score = top_score[i]
				dist = top_at[i].distance_to(listener)
				break
	if kind == START and reason == WHY_TOP and rank < 0:
		reason = WHY_UNDERLAY
	elif kind == FADE and not active:
		reason = WHY_HIDDEN
	var k: int = total % CAP
	var ms: int = Time.get_ticks_msec()
	var minute: int = CampaignClock.minutes
	ev_ms[k] = ms
	ev_min[k] = minute
	ev_kind[k] = kind
	ev_why[k] = reason
	ev_file[k] = file
	ev_slot[k] = slot
	ev_db[k] = gain_db
	ev_score[k] = score
	ev_rank[k] = rank
	ev_dist[k] = dist
	ev_night[k] = night
	ev_cold[k] = 1 if cold else 0
	ev_at[k] = listener
	ev_reach[k] = reach
	total += 1
	if slot < 0 or slot >= SLOTS:
		return
	if kind == START or kind == WRAP:
		slot_file[slot] = file
		slot_ms[slot] = ms
		slot_min[slot] = minute
		slot_db[slot] = gain_db
		slot_score[slot] = score
		slot_rank[slot] = rank
		slot_dist[slot] = dist
		slot_why[slot] = reason
		slot_fade_ms[slot] = -1
	elif kind == FADE:
		slot_fade_ms[slot] = ms
		slot_fade_why[slot] = reason
	elif kind == STOP:
		slot_file[slot] = -1


#Events held, at most CAP.
static func held() -> int:
	return mini(total, CAP)


#Ring index of the event back steps before the newest (0 the newest).
static func index_back(back: int) -> int:
	return (total - 1 - back) % CAP
