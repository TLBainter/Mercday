class_name TrainSlots extends RefCounted
#One guild merc train out per train nation at a time; the arrival station names the nation.

const TRAIN: String = "train"
const NATIONS: Array[String] = ["Miliim", "Aldurstein", "Suorr", "Kathaya", "Copari", "Aerdis"]


#The train nation of the posting's arrival station, else of its location's country; "" outside the six.
static func nation_of(entry: BoardEntry) -> String:
	if entry == null:
		return ""
	var short: String = ""
	if entry.resolved_location != null:
		short = MapNations.short_name_of(RouteMeasure.train_nation(entry.resolved_location.img_px))
	elif entry.contract != null:
		short = GenLocation.country_of(entry.contract.location_a)
	return short if NATIONS.has(short) else ""


#True when no other run in runs holds the train slot of the entry's nation; either leg by train holds it.
static func open(entry: BoardEntry, runs: Array, board: ContractBoard) -> bool:
	var nation: String = nation_of(entry)
	if nation.is_empty():
		return false
	return board == null or not nation_held(nation, runs, board, entry.id)


#True when a run in runs other than skip_id takes either leg by train to nation.
static func nation_held(nation: String, runs: Array, board: ContractBoard, skip_id: int = -1) -> bool:
	for item: Variant in runs:
		var run: ActiveRun = item as ActiveRun
		if run == null or run.entry_id == skip_id or not (TRAIN in [run.travel_mode, run.return_mode]):
			continue
		if nation_of(board.entry(run.entry_id)) == nation:
			return true
	return false


#keys without the train when the entry's train slot is taken; the rest keep their order.
static func gate(keys: Array[String], entry: BoardEntry, runs: Array, board: ContractBoard) -> Array[String]:
	var out: Array[String] = keys.duplicate()
	if out.has(TRAIN) and not open(entry, runs, board):
		out.erase(TRAIN)
	return out
