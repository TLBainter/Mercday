class_name TrainSlots extends RefCounted
#One guild merc train out per train nation at a time; the arrival station names the nation.

const TRAIN: String = "train"
const NATIONS: Array[String] = ["Miliim", "Aldurstein", "Suorr", "Kathaya", "Copari", "Aerdis"]


#The train nation of the posting's arrival station, else of its location's country; "" outside the six. A run with a
#rail leg names the nation of that leg's far station: the first rail leg out, else the first rail leg home.
static func nation_of(entry: BoardEntry, run: ActiveRun = null) -> String:
	if entry == null:
		return ""
	var short: String = ""
	var station: Vector2 = _rail_station(run)
	if station.x >= 0.0:
		short = MapNations.short_name_of(RouteMeasure.train_nation(station))
	elif entry.resolved_location != null:
		short = MapNations.short_name_of(RouteMeasure.train_nation(entry.resolved_location.img_px))
	elif entry.contract != null:
		short = GenLocation.country_of(entry.contract.location_a)
	return short if NATIONS.has(short) else ""


#True when either top mode of the run or any of its legs rides the train.
static func rides_train(run: ActiveRun) -> bool:
	if run == null:
		return false
	if TRAIN in [run.travel_mode, run.return_mode]:
		return true
	for leg: Dictionary in run.out_legs + run.back_legs:
		if String(leg.get("rate_key", "")) == TRAIN:
			return true
	return false


#Image px of the far station of the run's rail leg: the arrival of the first out, else the start of the first home;
#(-1, -1) without one.
static func _rail_station(run: ActiveRun) -> Vector2:
	if run == null:
		return Vector2(-1.0, -1.0)
	for leg: Dictionary in run.out_legs:
		if String(leg.get("rate_key", "")) == TRAIN:
			return leg["to_img"] as Vector2
	for leg: Dictionary in run.back_legs:
		if String(leg.get("rate_key", "")) == TRAIN:
			return leg["from_img"] as Vector2
	return Vector2(-1.0, -1.0)


#True when no other run in runs holds the train slot of the nation of the entry, or of run when given.
static func open(entry: BoardEntry, runs: Array, board: ContractBoard, run: ActiveRun = null) -> bool:
	var nation: String = nation_of(entry, run)
	if nation.is_empty():
		return false
	return board == null or not nation_held(nation, runs, board, entry.id)


#True when a run in runs other than skip_id rides the train to nation.
static func nation_held(nation: String, runs: Array, board: ContractBoard, skip_id: int = -1) -> bool:
	for item: Variant in runs:
		var run: ActiveRun = item as ActiveRun
		if run == null or run.entry_id == skip_id or not rides_train(run):
			continue
		if nation_of(board.entry(run.entry_id), run) == nation:
			return true
	return false


#keys without the train when the entry's train slot is taken; the rest keep their order.
static func gate(keys: Array[String], entry: BoardEntry, runs: Array, board: ContractBoard) -> Array[String]:
	var out: Array[String] = keys.duplicate()
	if out.has(TRAIN) and not open(entry, runs, board):
		out.erase(TRAIN)
	return out
