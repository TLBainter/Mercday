class_name MapPartyLinks extends RefCounted
#One map link per active run: where the party heads, by what mode, and whether a vehicle is drawn for it.
#Link: {entry_id, run, start_img, home_img, target_img, mode, placed, return_mode, travel_min, back_min, back_start,
#foot_exempt, out_legs, back_legs, urgency, reward, odds, synced_min, halts}; kind_of(mode) names the vehicle.
#start_img is where the trip leaves: the start the scheduler stored at dispatch, else LocationPoint.trip_start of the
#target and mode (the home point for a run that is not placed). home_img is where its leg home ends: the stored one,
#else the stored start_img when the scheduler holds only that, else the trip start of the target and return mode.
#out_legs and back_legs are the chain legs of each side, empty when the side is one move by its mode.
#back_start is the minute the scheduler turned for home, -1 before that.
#halts holds the scheduler's night halt lists: {out, back, built}, built the bits of the lists built (1 out, 2 home).
#The route keys of MapMercVehicles.ROUTE_KEYS the scheduler's trip inputs hold are copied onto the link.
#placed is false for a local run or an unknown target; such a run draws nothing either way.

static var _home_img: Vector2 = Vector2.ZERO
static var _home_set: bool = false
#Capital labels by country, valid for the settlements lookup in _capital_src; a reloaded lookup clears them.
static var _capital_cache: Dictionary = {}
static var _capital_src: MapSettlements = null

#The mover a travel mode draws (MapMoverKinds): horse and caravan a coach, train a train, airship an airship, foot a
#foot party; teleport nothing.
static func kind_of(mode_key: String) -> StringName:
	return MapMoverKinds.kind_of(mode_key)

static func home_img() -> Vector2:
	if not _home_set:
		var home: ResolvedLocation = LocationPoint.home()
		_home_img = home.img_px if home != null else Vector2.ZERO
		_home_set = true
	return _home_img

static func reset() -> void:
	_home_set = false
	_capital_cache.clear()
	_capital_src = null

#Each link carries the claim stamps of its run: urgency at the depart minute (else the dispatch minute, else the sync
#minute), reward, odds, and synced_min, the minute of the sync.
func sync(runs: Array, board: ContractBoard) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var now: int = CampaignClock.now()
	for item: Variant in runs:
		var run: ActiveRun = item as ActiveRun
		if run == null:
			continue
		var entry: BoardEntry = board.entry(run.entry_id) if board != null else null
		var target: Variant = _target(entry)
		var mode: String = run.travel_mode
		var local: bool = entry != null and ((entry.contract != null and entry.contract.local)
				or (entry.resolved_location != null and entry.resolved_location.local))
		var placed: bool = target != null and not local
		var start: Vector2 = _start(entry, target, mode, placed)
		out.append({"entry_id": run.entry_id, "run": run, "start_img": start,
				"home_img": _home(entry, target, run.return_mode, placed, start),
				"target_img": target if target != null else home_img(),
				"mode": mode, "placed": placed, "foot_exempt": run.foot_exempt,
				"return_mode": run.return_mode, "out_legs": run.out_legs, "back_legs": run.back_legs,
				"travel_min": _travel_minutes(entry, mode, run.foot_exempt), "back_min": _back_minutes(entry, mode, run.foot_exempt),
				"back_start": entry.scheduler.back_start_minute if entry != null and entry.scheduler != null else -1,
				"urgency": _urgency(entry, run, now), "reward": run.reward, "odds": run.odds, "synced_min": now,
				"halts": entry_halts(entry)})
		if entry != null and entry.scheduler != null:
			var stored: Dictionary = entry.scheduler.trip_in
			for key: String in MapMercVehicles.ROUTE_KEYS:
				if stored.has(key):
					out[out.size() - 1][key] = stored[key]
	return out

#Stored trip start of the entry's scheduler, else the trip start of target and mode; the home point when not placed.
static func _start(entry: BoardEntry, target: Variant, mode: String, placed: bool) -> Vector2:
	if entry != null and entry.scheduler != null and entry.scheduler.trip_in.has("start_img"):
		return entry.scheduler.trip_in["start_img"]
	return LocationPoint.trip_start(target, mode) if placed else home_img()

#Stored home point of the entry's scheduler, else its stored start, else the trip start of target and return_mode;
#start when not placed.
static func _home(entry: BoardEntry, target: Variant, return_mode: String, placed: bool, start: Vector2) -> Vector2:
	var stored: Dictionary = entry.scheduler.trip_in if entry != null and entry.scheduler != null else {}
	if stored.has("home_img"):
		return stored["home_img"]
	if stored.has("start_img") or not placed:
		return start
	return LocationPoint.trip_start(target, return_mode)

#Night halt lists of the entry's scheduler; empty lists and no built bits without one.
static func entry_halts(entry: BoardEntry) -> Dictionary:
	if entry == null or entry.scheduler == null:
		var none: Array[Dictionary] = []
		return {"out": none, "back": none.duplicate(), "built": 0}
	var s: ContractScheduler = entry.scheduler
	return {"out": s.out_halts, "back": s.back_halts, "built": s.halts_built}

static func _urgency(entry: BoardEntry, run: ActiveRun, now: int) -> int:
	if entry == null:
		return 0
	var at: int = run.depart_minute if run.depart_minute >= 0 else run.dispatched_minute
	return entry.urgency(at if at >= 0 else now)

#The resolved point, else the label of the capital of the posting's nation; null when neither is known.
func _target(entry: BoardEntry) -> Variant:
	if entry == null:
		return null
	if entry.resolved_location != null:
		return entry.resolved_location.img_px
	if entry.contract == null:
		return null
	var sites: MapSettlements = MapSettlements.load_default()
	if sites != _capital_src:
		_capital_cache.clear()
		_capital_src = sites
	var country: String = GenLocation.country_of(entry.contract.location_a)
	if _capital_cache.has(country):
		return _capital_cache[country]
	var label: Variant = null
	var capital: String = str(GenLocation.CAPITALS.get(country, ""))
	var idx: int = sites.index_of_key(StringName(capital)) if sites != null and capital != "" else -1
	if idx >= 0:
		var rec: Dictionary = sites.record(idx)
		label = Vector2(float(rec.get("label_x", 0)), float(rec.get("label_z", 0)))
	_capital_cache[country] = label
	return label

#Minutes of the leg out the run's scheduler holds, else the entry's route minutes for the mode and foot class; -1 when unknown.
func _travel_minutes(entry: BoardEntry, mode: String, exempt: bool = false) -> int:
	if entry == null:
		return -1
	if entry.scheduler != null and int(entry.scheduler.travel_out_minutes) > 0:
		return int(entry.scheduler.travel_out_minutes)
	var m: int = Reachability.entry_minutes(entry, mode, exempt)
	return m if m > 0 else -1

#Minutes of the leg home the run's scheduler holds, else the entry's route minutes home for the mode; -1 when unknown.
func _back_minutes(entry: BoardEntry, mode: String, exempt: bool = false) -> int:
	if entry == null:
		return -1
	if entry.scheduler != null and int(entry.scheduler.travel_back_minutes) > 0:
		return int(entry.scheduler.travel_back_minutes)
	var m: int = Reachability.entry_back_minutes(entry, mode, exempt)
	return m if m > 0 else -1
