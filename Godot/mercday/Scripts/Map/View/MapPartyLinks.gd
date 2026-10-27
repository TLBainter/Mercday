class_name MapPartyLinks extends RefCounted
#One map link per active run: where the party heads, by what mode, and whether a vehicle is drawn for it.
#Link: {entry_id, run, target_img, mode, placed, return_mode, travel_min}; kind_of(mode) names the vehicle.
#placed is false for a local run or an unknown target; such a run draws nothing either way.

static var _home_img: Vector2 = Vector2.ZERO
static var _home_set: bool = false
#Capital labels by country, valid for the settlements lookup in _capital_src; a reloaded lookup clears them.
static var _capital_cache: Dictionary = {}
static var _capital_src: MapSettlements = null

#The vehicle a travel mode draws: horse and caravan a coach, train a train; foot, airship and teleport nothing.
static func kind_of(mode_key: String) -> StringName:
	match mode_key:
		"caravan", "horse":
			return &"coach"
		"train":
			return &"train"
	return &""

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

func sync(runs: Array, board: ContractBoard) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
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
		out.append({"entry_id": run.entry_id, "run": run, "target_img": target if target != null else home_img(),
				"mode": mode, "placed": placed,
				"return_mode": run.return_mode, "travel_min": _travel_minutes(entry, mode)})
	return out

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

#One-way minutes the run's scheduler holds, else the entry's route minutes for the mode; -1 when unknown.
func _travel_minutes(entry: BoardEntry, mode: String) -> int:
	if entry == null:
		return -1
	if entry.scheduler != null and int(entry.scheduler.travel_minutes) > 0:
		return int(entry.scheduler.travel_minutes)
	var m: int = Reachability.entry_minutes(entry, mode)
	return m if m > 0 else -1
