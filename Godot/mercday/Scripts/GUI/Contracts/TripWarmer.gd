class_name TripWarmer
extends RefCounted
#Searches the chained trips of the open postings ahead of a dispatch, one route pass or parked search step per frame,
#then settles each posting in a frame of its own, so the dispatch window and the send read them from the memos.
#The trips of the exempt walk class queue behind every normal job; the preferred posting keeps its exempt jobs first.
#Hall jobs search the walks on the hall side of every trip (RouteMeasure.warm_start) for each class and each set of
#gate bits a trip reads: the normal one first in the queue, the exempt one first among the exempt jobs until prefer
#lifts the exempt jobs of a posting in front of it. They are queued with the board and again after every change of the
#guild hall.

var _queue: Array[Dictionary] = []
var _tree: SceneTree = null
#Board entry -> {routes, home, trips, km, place, minutes, keys}: the settled trips of a posting and what they came from.
var _settled: Dictionary = {}
#The posting whose exempt jobs run before every other job, kept across rebuilds while it stays on the board.
var _preferred: BoardEntry = null
#Pop limit of every route pass and parked search advance (-1: the frame budget alone).
var pops: int = -1
#The weak reference its guild hall change hook is bound to; the hook leaves GuildHallState.changed_hooks when the warmer
#is freed, found by this reference since bound callables of one method compare equal.
var _hall_ref: WeakRef = null


func _init(tree: SceneTree) -> void:
	_tree = tree
	_hall_ref = weakref(self)
	GuildHallState.changed_hooks.append(TripWarmer._hall_changed.bind(_hall_ref))


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	var hooks: Array[Callable] = GuildHallState.changed_hooks
	for i: int in range(hooks.size() - 1, -1, -1):
		var bound: Array = hooks[i].get_bound_arguments()
		if bound.size() == 1 and is_same(bound[0], _hall_ref):
			hooks.remove_at(i)


static func _hall_changed(ref: WeakRef) -> void:
	var warmer: Variant = ref.get_ref()
	if warmer is TripWarmer:
		(warmer as TripWarmer).queue_hall()


#Queues the hall jobs the walk memos do not hold yet, then every chained mode of each open posting that the memo does
#not hold yet, then the same modes in the exempt class, and starts the per-frame search.
func queue_board(board: ContractBoard) -> void:
	_queue.clear()
	if board == null or not MapData.has_bake() or MapData.routes() == null:
		_settled.clear()
		_preferred = null
		return
	var open: Array[BoardEntry] = board.available()
	for entry: BoardEntry in _settled.keys():
		if not open.has(entry):
			_settled.erase(entry)
	if _preferred != null and not open.has(_preferred):
		_preferred = null
	for entry: BoardEntry in open:
		for key: String in DispatchTravel.chained_keys(entry):
			_queue.append({"entry": entry, "key": key, "exempt": false})
		if not _settled_now(entry):
			_queue.append({"entry": entry, "key": "", "exempt": false})
	for entry: BoardEntry in open:
		for key: String in DispatchTravel.chained_keys(entry):
			_queue.append({"entry": entry, "key": key, "exempt": true})
	_lift(_preferred)
	_put_hall_jobs(_hall_jobs(false, true), _hall_jobs(true, true))
	_start()


#Queues the hall jobs of both classes that are not queued yet and starts the per-frame search; the walk memos are
#read when a job runs.
func queue_hall() -> void:
	if not MapData.has_bake() or MapData.routes() == null:
		return
	_put_hall_jobs(_unqueued(_hall_jobs(false, false)), _unqueued(_hall_jobs(true, false)))
	_start()


func _unqueued(jobs: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for job: Dictionary in jobs:
		var held: bool = false
		for queued: Dictionary in _queue:
			held = held or (queued.has("hall") and queued["exempt"] == job["exempt"] and queued["gates"] == job["gates"])
		if not held:
			out.append(job)
	return out


#One hall job per set of gate bits a trip reads (0 and the open wall gates) for the class; with test true, none that
#the walk memos hold already.
func _hall_jobs(exempt: bool, test: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: Vector2 = LocationPoint.home().img_px
	var bits: int = MapWallGates.bits()
	var sets: Array[int] = [0]
	if bits != 0:
		sets.append(bits)
	for gates: int in sets:
		if not test or not RouteMeasure.start_warm(p, exempt, gates):
			out.append({"hall": true, "exempt": exempt, "gates": gates})
	return out


#Puts the normal hall jobs at the front of the queue and the exempt ones in front of the first exempt job.
func _put_hall_jobs(normal: Array[Dictionary], exempt: Array[Dictionary]) -> void:
	var at: int = _queue.size()
	for i: int in _queue.size():
		if bool(_queue[i]["exempt"]):
			at = i
			break
	for i: int in exempt.size():
		_queue.insert(at + i, exempt[i])
	for i: int in normal.size():
		_queue.insert(i, normal[i])


func _start() -> void:
	if not _queue.is_empty() and _tree != null and not _tree.process_frame.is_connected(_step):
		_tree.process_frame.connect(_step)


#Puts the queued exempt jobs of entry in front, in their queued order, and keeps them there on every rebuild while
#entry stays on the board; null clears the preference.
func prefer(entry: BoardEntry) -> void:
	_preferred = entry
	_lift(entry)


func preferred() -> BoardEntry:
	return _preferred


#True when no posting trip waits on a search.
func is_warm() -> bool:
	return _queue.is_empty()


#Searches the hall jobs of both classes and the queued trips of the normal class, a frame apart when driven by a loading
#screen. With all true the exempt trips are searched as well; otherwise they stay queued in their order for the
#per-frame search.
#An undriven drain does not wait for a sliced daily round.
func drain(pace: LoadPace, all: bool = false) -> void:
	while _next_job(all) >= 0:
		if _search_next(pace.driven, all) and pace.driven:
			await pace.frame()
	if _queue.is_empty():
		_stop()


#Runs no search in a frame that a sliced clock settle is spread over.
func _step() -> void:
	if FrameSlicer.is_armed():
		return
	while not _queue.is_empty():
		if _search_next():
			return
	_stop()


#The settled trips of entry (DispatchTravel.settle), from the memo while its route network, home and place still hold.
func settled(entry: BoardEntry) -> Dictionary:
	if entry == null:
		return {}
	if _settled_now(entry):
		return (_settled[entry] as Dictionary)["trips"]
	var trips: Dictionary = DispatchTravel.settle(entry)
	if MapData.routes() != null:
		_settled[entry] = {"routes": MapData.routes(), "home": LocationPoint.home().img_px, "trips": trips,
			"km": entry.distance_km, "place": entry.resolved_location, "minutes": entry.mode_minutes,
			"keys": DispatchTravel.chained_keys(entry)}
	return trips


#True while the memo of entry was settled on the route network, home, place and open chained modes of now.
func _settled_now(entry: BoardEntry) -> bool:
	if not _settled.has(entry):
		return false
	var held: Dictionary = _settled[entry]
	return held["routes"] == MapData.routes() and held["home"] == LocationPoint.home().img_px \
		and held["km"] == entry.distance_km and is_same(held["place"], entry.resolved_location) \
		and is_same(held["minutes"], entry.mode_minutes) and held["keys"] == DispatchTravel.chained_keys(entry)


#One step of the chained trip of key to entry in the class: the advance of a parked walk, else one route pass. True
#while a walk of the trip is still owed; a pass over held memos returns false at the cost of a memo read.
func search(entry: BoardEntry, key: String, exempt: bool) -> bool:
	if entry == null or entry.resolved_location == null:
		return false
	if RouteMeasure.parked():
		RouteMeasure.defer_advance(FrameSlicer.BUDGET_USEC, pops)
		return true
	RouteMeasure.defer_begin(FrameSlicer.BUDGET_USEC, pops)
	GenPosting.chain_trip(entry, key, exempt)
	return RouteMeasure.defer_end()


#Searches the next queued trip the memo misses in a route pass, or settles a posting for an empty key; false when the
#work was already held or the posting closed. A trip whose pass parked or dropped a walk search stays queued, later
#calls continue that search, and its pass repeats until none is left. While a sliced daily round claims the search
#(and yield_to_round), the job waits in its place. With all false the first hall job or job of the normal class is taken.
func _search_next(yield_to_round: bool = true, all: bool = true) -> bool:
	var at: int = _next_job(all)
	if at < 0:
		return false
	var job: Dictionary = _queue[at]
	_queue.remove_at(at)
	if job.has("hall"):
		return _warm_hall(at, job, yield_to_round)
	var entry: BoardEntry = job["entry"]
	if not entry.is_open() or entry.resolved_location == null:
		return false
	if yield_to_round and RouteMeasure.round_claimed():
		_queue.insert(at, job)
		return true
	var key: String = job["key"]
	if key == "":
		if _settled_now(entry):
			return false
		settled(entry)
		return true
	var exempt: bool = bool(job["exempt"])
	if not job.get("again", false) and RouteMeasure.trip_memoized(key,
			LocationPoint.trip_start(entry.resolved_location.img_px, key), entry.resolved_location.img_px, exempt):
		return false
	if search(entry, key, exempt):
		job["again"] = true
		_queue.insert(at, job)
	return true


#One step of a hall job, taken from index at: false when the walk memos hold its walks already. The advance of a parked
#walk, else one pass of RouteMeasure.warm_start; the job goes back in its place while a walk is owed.
func _warm_hall(at: int, job: Dictionary, yield_to_round: bool) -> bool:
	if yield_to_round and RouteMeasure.round_claimed():
		_queue.insert(at, job)
		return true
	var p: Vector2 = LocationPoint.home().img_px
	var exempt: bool = bool(job["exempt"])
	var gates: int = int(job["gates"])
	if not job.get("again", false) and RouteMeasure.start_warm(p, exempt, gates):
		return false
	job["again"] = true
	if RouteMeasure.parked():
		RouteMeasure.defer_advance(FrameSlicer.BUDGET_USEC, pops)
		_queue.insert(at, job)
		return true
	RouteMeasure.defer_begin(FrameSlicer.BUDGET_USEC, pops)
	RouteMeasure.warm_start(p, exempt, gates)
	if RouteMeasure.defer_end():
		_queue.insert(at, job)
	return true


#Index of the next job a search takes: the front, or with all false the first hall job or job of the normal class; -1 for
#none.
func _next_job(all: bool) -> int:
	if all:
		return 0 if not _queue.is_empty() else -1
	for i: int in _queue.size():
		if _queue[i].has("hall") or not bool(_queue[i]["exempt"]):
			return i
	return -1


#Moves the queued exempt jobs of entry to the front, in their queued order.
func _lift(entry: BoardEntry) -> void:
	if entry == null:
		return
	var front: Array[Dictionary] = []
	var rest: Array[Dictionary] = []
	for job: Dictionary in _queue:
		if bool(job["exempt"]) and is_same(job.get("entry"), entry):
			front.append(job)
		else:
			rest.append(job)
	if front.is_empty():
		return
	front.append_array(rest)
	_queue = front


func _stop() -> void:
	if _tree != null and _tree.process_frame.is_connected(_step):
		_tree.process_frame.disconnect(_step)
