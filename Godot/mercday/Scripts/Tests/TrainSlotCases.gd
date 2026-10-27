class_name TrainSlotCases
#The one-train-per-nation slot rule (TrainSlots), its dispatch gate, reason text, sim keys and train pool.

const STATIONS_PATH: String = "res://Resources/Map/Baked/station_list.json"
const SIERRA: Vector2 = Vector2(2854, 1547)


static func run(res: Dictionary) -> void:
	LocationPointCases.reset_all()
	var rows: Array[Dictionary] = _stations()
	_station_nations(res, rows)
	_slot_rule(res, rows)
	_train_pool(res, rows)


static func _stations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(STATIONS_PATH))
	var list: Array = (data as Dictionary).get("stations", []) if data is Dictionary else []
	for row: Dictionary in list:
		out.append({"name": str(row.get("name", "")), "px": Vector2(float(row.get("x", 0)), float(row.get("z", 0))),
				"nation": int(row.get("nation", 0))})
	return out


static func _entry(id: int, px: Vector2) -> BoardEntry:
	var e: BoardEntry = BoardEntry.new()
	e.id = id
	e.resolved_location = ResolvedLocation.new()
	e.resolved_location.img_px = px
	e.mode_minutes = {"train": 100}
	return e


static func _run(entry_id: int, travel: String, back: String) -> ActiveRun:
	var r: ActiveRun = ActiveRun.new()
	r.entry_id = entry_id
	r.travel_mode = travel
	r.return_mode = back
	return r


static func _station_nations(res: Dictionary, rows: Array[Dictionary]) -> void:
	var bad: Array[String] = []
	for row: Dictionary in rows:
		var short: String = MapNations.short_name_of(RouteMeasure.train_nation(row["px"]))
		if not TrainSlots.NATIONS.has(short):
			bad.append("%s %s" % [row["name"], short])
	LocationPointCases.check(res, "every station (16) arrives in one of the six train nations",
			rows.size() == 16 and bad.is_empty(), "rows %d outside %s" % [rows.size(), str(bad)])


#The slot rule and gate on a board of Sierra, a same-nation and an other-nation station; _dispatch_gate reuses its board and blocker.
static func _slot_rule(res: Dictionary, rows: Array[Dictionary]) -> void:
	var nation: String = MapNations.short_name_of(RouteMeasure.train_nation(SIERRA))
	var same: Vector2 = Vector2(-1, -1)
	var other: Vector2 = Vector2(-1, -1)
	for row: Dictionary in rows:
		var px: Vector2 = row["px"]
		var short: String = MapNations.short_name_of(RouteMeasure.train_nation(px))
		same = px if same.x < 0.0 and short == nation and px != SIERRA else same
		other = px if other.x < 0.0 and short != nation and TrainSlots.NATIONS.has(short) else other
	var a: BoardEntry = _entry(1, SIERRA)
	var b: BoardEntry = _entry(2, SIERRA)
	var c: BoardEntry = _entry(3, same)
	var board: ContractBoard = ContractBoard.new()
	board.entries.assign([a, b, c, _entry(4, other)])
	var want: String = ""
	for row: Dictionary in rows:
		want = MapNations.short_name_of(int(row["nation"])) if row["px"] == SIERRA else want
	var buern: BoardEntry = BoardEntry.new()
	buern.contract = ContractData.new()
	buern.contract.location_a = "Buern"
	var got: Array[String] = [TrainSlots.nation_of(a), TrainSlots.nation_of(buern), TrainSlots.nation_of(null)]
	LocationPointCases.check(res, "nation_of: a station point gives its nation, Buern and a null entry give none",
			got == [want, "", ""] and TrainSlots.NATIONS.has(want), "%s want %s" % [str(got), want])
	LocationPointCases.check(res, "open with no runs is true for a station entry in a train nation",
			TrainSlots.open(a, [], board), TrainSlots.nation_of(a))
	var blocker: ActiveRun = _run(1, "train", "foot")
	LocationPointCases.check(res, "a train run to the same nation blocks another station and the same station",
			same.x >= 0.0 and not TrainSlots.open(c, [blocker], board) and not TrainSlots.open(b, [blocker], board),
			"nation %s same %s" % [nation, str(same)])
	var caravan: ActiveRun = _run(1, "caravan", "foot")
	var free: Array = [caravan, _run(4, "train", "train"), _run(2, "train", "train")]
	LocationPointCases.check(res, "a caravan run, a train to another nation and the entry's own run do not block",
			other.x >= 0.0 and TrainSlots.open(b, free, board), "other %s" % str(other))
	LocationPointCases.check(res, "a caravan out with a train home holds the slot",
			not TrainSlots.open(b, [_run(1, "caravan", "train")], board), nation)
	var keys: Array[String] = ["foot", "caravan", "train", "airship"]
	var shut: Array[String] = TrainSlots.gate(keys, b, [blocker], board)
	var kept: Array[String] = TrainSlots.gate(keys, b, [caravan], board)
	LocationPointCases.check(res, "gate drops only train when the slot is taken, keeps keys when open",
			shut == ["foot", "caravan", "airship"] and kept == keys and keys.size() == 4, "%s %s" % [shut, kept])
	_dispatch_gate(res, board, b, blocker)


static func _dispatch_gate(res: Dictionary, board: ContractBoard, b: BoardEntry, blocker: ActiveRun) -> void:
	var saved_runs: Dictionary = GameState.active_contracts
	var saved_board: ContractBoard = GameState.board
	var saved_bank: int = GameState.bank_notes
	GameState.board = board
	GameState.bank_notes = maxi(saved_bank, 0)
	GameState.active_contracts = {1: blocker}
	var mine: ActiveRun = _run(2, "train", "foot")
	var refused: bool = not GameState._dispatch_allowed(b, mine, CampaignClock.now())
	var bars: Array[Dictionary] = [DispatchTravel.bars(b), DispatchTravel.bars(board.entry(4))]
	var sim: Array = [SimPolicy.gated_keys(b, ["foot", "train"]), SimPolicy.gated_keys(board.entry(4), ["foot", "train"])]
	GameState.active_contracts = {}
	var accepted: bool = GameState._dispatch_allowed(b, mine, CampaignClock.now())
	GameState.active_contracts = saved_runs
	GameState.board = saved_board
	GameState.bank_notes = saved_bank
	LocationPointCases.check(res, "dispatch refuses a train while the nation's train is out and accepts it once home",
			refused and accepted, "refused %s accepted %s" % [str(refused), str(accepted)])
	LocationPointCases.check(res, "a slot-held train reads Guild train to <nation> is out; another nation's is clear",
			bars[0].get("train") == "Guild train to %s is out" % TrainSlots.nation_of(b) and "train" not in bars[1], str(bars))
	LocationPointCases.check(res, "SimPolicy keys drop train while a guild train is out to that nation, keep it elsewhere",
			sim == [["foot"], ["foot", "train"]], str(sim))


static func _train_pool(res: Dictionary, rows: Array[Dictionary]) -> void:
	LocationPointCases.reset_all()
	var home: Vector2 = MapPartyLinks.home_img()
	var links: Array[Dictionary] = []
	var seen: Array[String] = []
	for row: Dictionary in rows:
		var short: String = MapNations.short_name_of(RouteMeasure.train_nation(row["px"]))
		if links.size() >= 6 or seen.has(short) or not bool(RouteMeasure.measure(home, row["px"], "train")["ok"]):
			continue
		seen.append(short)
		var r: ActiveRun = _run(100 + links.size(), "train", "train")
		r.depart_minute = 0
		r.hours = 100.0
		links.append({"entry_id": r.entry_id, "run": r, "target_img": row["px"], "mode": "train",
				"return_mode": "train", "placed": true, "travel_min": 1000})
	var mv: MapMercVehicles = MapMercVehicles.new()
	mv.rebuild(links)
	var drawn: Dictionary = {}  #pool id -> ever drawn as a train; road legs ride a coach
	var shared: int = 0
	for m: int in range(10, 1000, 10):
		for p: Dictionary in mv.pose_at(m):
			drawn[int(p["id"])] = bool(drawn.get(int(p["id"]), false)) or StringName(p["kind"]) == &"train"
			shared = maxi(shared, int(p["shared"]))
	var ids: Array[int] = Array(drawn.keys(), TYPE_INT, &"", null)
	ids.sort()
	var base: int = MapVehicleConst.MERC_COACH_CAP
	var cap: int = MapVehicleConst.MERC_TRAIN_CAP
	LocationPointCases.check(res, "six trains to six nations draw six train vehicles after the coach ids, none shared",
			links.size() == 6 and drawn.values().count(true) == 6 and shared == 0 and ids == range(base, base + 6) and cap == 6,
			"%s ids %s shared %d cap %d%s" % [seen, ids, shared, cap, "" if cap == 6 else " (MERC_TRAIN_CAP is not 6)"])
