class_name DispatchTravel extends RefCounted

#The Dispatch Window's travel gate: which venture and return modes a posting offers, what bars the rest and
#what each leg costs. Static, so the suites read it without a window.


#The posting's board entry; a view off the board stands in as an unbounded posting at its own distance.
static func gate_entry(contract: ContractView, entry: BoardEntry) -> BoardEntry:
	if entry != null or contract == null:
		return entry
	var stand_in: BoardEntry = BoardEntry.new()
	stand_in.id = contract.entry_id
	stand_in.contract = contract.contract
	stand_in.distance_km = contract.distance_km
	if contract.foot_minutes >= 0:
		stand_in.mode_minutes = {Reachability.FOOT: contract.foot_minutes,
			Reachability.FOOT_BACK: contract.foot_back_minutes}
	elif contract.foot_failed:
		stand_in.mode_minutes = {Reachability.FOOT: -1}
	stand_in.completion_hours = contract.completion_hours
	return stand_in


#The tiles the distance allows, in table order; a mode too near for its gate has no tile, and a chained mode the
#entry stores as -1 (no valid chain) has none either.
static func shown_keys(entry: BoardEntry) -> Array[String]:
	var out: Array[String] = []
	var km: int = entry.distance_km if entry != null else 0
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var key: String = String(mode["key"])
		if not Reachability.distance_ok(key, km):
			continue
		if entry != null and TripPlanner.has_mode(key) and int(entry.mode_minutes.get(key, 0)) == -1:
			continue
		out.append(key)
	return out


#The chained modes the distance allows, the guild gate leaves open and the entry does not store as -1, in table order.
static func chained_keys(entry: BoardEntry) -> Array[String]:
	var out: Array[String] = []
	if entry == null or entry.resolved_location == null:
		return out
	var closed: Dictionary = GuildGate.mode_bars()
	for key: String in Reachability.MODES:
		if TripPlanner.has_mode(key) and not closed.has(key) and Reachability.distance_ok(key, entry.distance_km) \
				and int(entry.mode_minutes.get(key, 0)) != -1:
			out.append(key)
	return out


#The exact chained trips of the entry, as mode key -> {out, back}: each chained mode the distance allows and the entry
#does not store as -1 is settled on the entry. A train slower than the caravan is then stored as -1 and dropped. Empty
#without a placed entry or a baked map.
static func settle(entry: BoardEntry) -> Dictionary:
	var trips: Dictionary = {}
	if entry == null or entry.resolved_location == null or not MapData.has_bake() or MapData.routes() == null:
		return trips
	for key: String in chained_keys(entry):
		var trip: Dictionary = GenPosting.settle_trip(entry, key, false)
		if not trip.is_empty():
			trips[key] = trip
	var train: String = TrainSlots.TRAIN
	var road: String = TripPlanner.ROAD_KEY
	if trips.has(train) and trips.has(road) \
			and not GenPosting.train_pays((trips[train] as Dictionary)["out"], (trips[road] as Dictionary)["out"]):
		entry.mode_minutes[train] = -1
		entry.mode_minutes.erase(Reachability.back_key(train))
		trips.erase(train)
	return trips


#One side of a settled trip as {minutes, legs}: the stored minutes and the out legs, or the stored back minutes and
#the back legs when back is true. A way home with no walk bills the out legs. Empty for a key not settled or not ok.
static func side(entry: BoardEntry, trips: Dictionary, key: String, back: bool) -> Dictionary:
	if not trips.has(key):
		return {}
	var trip: Dictionary = trips[key]
	var out: Dictionary = trip.get("out", {})
	if not bool(out.get("ok", false)):
		return {}
	var home: Dictionary = trip.get("back", {})
	var legs: Array = out.get("legs", [])
	if not back:
		return {"minutes": Reachability.entry_minutes(entry, key), "legs": legs}
	if bool(home.get("ok", false)):
		legs = home.get("legs", [])
	return {"minutes": Reachability.entry_back_minutes(entry, key), "legs": legs}


#Mode key -> side of every settled key, the out sides or the back sides.
static func sides(entry: BoardEntry, trips: Dictionary, back: bool) -> Dictionary:
	var out: Dictionary = {}
	for key: String in trips:
		var one: Dictionary = side(entry, trips, key, back)
		if not one.is_empty():
			out[key] = one
	return out


#The legs a run keeps for one side of a settled trip: a copy of the out legs, or of the back legs when back is true;
#none for a key not settled, a trip that is not ok or a way home with no walk.
static func run_legs(trips: Dictionary, key: String, back: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var trip: Dictionary = trips.get(key, {})
	var result: Dictionary = trip.get("back" if back else "out", {})
	if not bool((trip.get("out", {}) as Dictionary).get("ok", false)) or not bool(result.get("ok", false)):
		return out
	for leg: Dictionary in result.get("legs", []):
		out.append(leg.duplicate(true))
	return out


#The bars that come before time and cost: in the red only foot walks; teleport needs the place's permit; the train
#waits while its nation's one guild train is out.
static func bars(entry: BoardEntry) -> Dictionary:
	var out: Dictionary = {}
	var in_red: bool = GameState.bank_notes < 0
	var permit: bool = GameState.tele_permit_for(entry)
	var nation: String = TrainSlots.nation_of(entry)
	var held: bool = nation != "" and not TrainSlots.open(entry, GameState.active_contracts.values(), GameState.board)
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var key: String = String(mode["key"])
		if in_red and key != Reachability.FOOT:
			out[key] = TravelSelector.REASON_RED
		elif key == Reachability.TELEPORT and not permit:
			out[key] = TravelSelector.REASON_PERMIT
		elif key == TrainSlots.TRAIN and held:
			out[key] = "Guild train to %s is out" % nation
	var closed: Dictionary = GuildGate.mode_bars()
	for key: String in closed:
		if not out.has(key):
			out[key] = closed[key]
	return out


#The venture modes offered now that still reach the posting before its deadline; train only while the nation's
#guild train is home.
static func venture_keys(entry: BoardEntry) -> Array[String]:
	return _open(TrainSlots.gate(Reachability.modes_in_time(entry, CampaignClock.now(), GameState.bank_notes,
		GameState.tele_permit_for(entry)), entry, GameState.active_contracts.values(), GameState.board))


#The return modes offered; the way home is never held to the deadline; train only while the nation's guild train is home.
static func return_keys(entry: BoardEntry) -> Array[String]:
	return _open(TrainSlots.gate(Reachability.offered_modes(entry, GameState.bank_notes,
		GameState.tele_permit_for(entry)), entry, GameState.active_contracts.values(), GameState.board))


#The keys left once the hall's closed travel modes are dropped.
static func _open(keys: Array[String]) -> Array[String]:
	var closed: Dictionary = GuildGate.mode_bars()
	var out: Array[String] = []
	for key: String in keys:
		if not closed.has(key):
			out.append(key)
	return out


#The venture and return fares for a crew of crew_size; a foot venture bills foot_out and a foot return foot_back when
#0 or more, else the view's foot minutes out. out_side and back_side are the sides of the picked modes; legs there bill
#by chain_fare. Both fares are the ones the mercs in team bill at.
static func leg_costs(contract: ContractView, venture: Dictionary, ret: Dictionary, crew_size: int, foot_out: int = -1,
		foot_back: int = -1, out_side: Dictionary = {}, back_side: Dictionary = {}, team: Array = []) -> Vector2i:
	return Vector2i(ContractPreview.leg_cost(contract, venture, crew_size, foot_out, out_side, team),
		ContractPreview.leg_cost(contract, ret, crew_size, foot_back, back_side, team))


#Both legs paid from the bank in turn: foot passes at any bank; a paid leg needs its fare in hand.
static func fares_ok(venture: Dictionary, ret: Dictionary, legs: Vector2i, bank: int) -> bool:
	return Reachability.fare_ok(str(venture.get("key", "")), legs.x, bank) \
		and Reachability.fare_ok(str(ret.get("key", "")), legs.y, bank - legs.x)


#The cheapest in-time outbound mode the bank pays for a team this size, as {mode, cost}, or {} when none; foot_out,
#when 0 or more, is the foot minutes of the team's class. out_sides maps a mode key to its out side. The fares rank and
#bill at the price modifiers of the mercs in team.
static func outbound_for(contract: ContractView, size: int, keys: Array[String], foot_out: int = -1,
		out_sides: Dictionary = {}, team: Array = []) -> Dictionary:
	var crew_size: int = maxi(1, size)
	var minutes: int = foot_out if foot_out >= 0 else contract.foot_minutes
	var trip: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, GameState.bank_notes,
		crew_size, contract.merc_min, contract.distance_km, keys, [], minutes, -1, side_legs(out_sides), {},
		side_minutes(out_sides), {}, team)
	var venture: Dictionary = trip.get("venture", {})
	if venture.is_empty():
		return {}
	var key: String = str(venture.get("key", ""))
	return {"mode": key,
		"cost": ContractPreview.leg_cost(contract, venture, crew_size, minutes, out_sides.get(key, {}), team)}


#Mode key -> legs of each side in sides_by_key.
static func side_legs(sides_by_key: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in sides_by_key:
		out[key] = (sides_by_key[key] as Dictionary).get("legs", [])
	return out


#Mode key -> minutes of each side in sides_by_key.
static func side_minutes(sides_by_key: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in sides_by_key:
		out[key] = int((sides_by_key[key] as Dictionary).get("minutes", -1))
	return out
