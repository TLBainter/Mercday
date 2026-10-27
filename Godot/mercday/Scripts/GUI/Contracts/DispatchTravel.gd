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
	stand_in.completion_hours = contract.completion_hours
	return stand_in


#The tiles the distance allows, in table order; a mode too near for its gate has no tile.
static func shown_keys(entry: BoardEntry) -> Array[String]:
	var out: Array[String] = []
	var km: int = entry.distance_km if entry != null else 0
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var key: String = String(mode["key"])
		if Reachability.distance_ok(key, km):
			out.append(key)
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
	return out


#The venture modes offered now that still reach the posting before its deadline; train only while the nation's
#guild train is home.
static func venture_keys(entry: BoardEntry) -> Array[String]:
	return TrainSlots.gate(Reachability.modes_in_time(entry, CampaignClock.now(), GameState.bank_notes,
		GameState.tele_permit_for(entry)), entry, GameState.active_contracts.values(), GameState.board)


#The return modes offered; the way home is never held to the deadline; train only while the nation's guild train is home.
static func return_keys(entry: BoardEntry) -> Array[String]:
	return TrainSlots.gate(Reachability.offered_modes(entry, GameState.bank_notes, GameState.tele_permit_for(entry)),
		entry, GameState.active_contracts.values(), GameState.board)


#The venture and return fares for a crew of crew_size.
static func leg_costs(contract: ContractView, venture: Dictionary, ret: Dictionary, crew_size: int) -> Vector2i:
	return Vector2i(ContractPreview.leg_cost(contract, venture, crew_size),
		ContractPreview.leg_cost(contract, ret, crew_size))


#Both legs paid from the bank in turn: foot passes at any bank; a paid leg needs its fare in hand.
static func fares_ok(venture: Dictionary, ret: Dictionary, legs: Vector2i, bank: int) -> bool:
	return Reachability.fare_ok(str(venture.get("key", "")), legs.x, bank) \
		and Reachability.fare_ok(str(ret.get("key", "")), legs.y, bank - legs.x)


#The cheapest in-time outbound mode the bank pays for a team this size, as {mode, cost}, or {} when none.
static func outbound_for(contract: ContractView, size: int, keys: Array[String]) -> Dictionary:
	var crew_size: int = maxi(1, size)
	var trip: Dictionary = DispatchLogic.plan_travel(GuiTypes.TRAVEL_MODES, GameState.bank_notes,
		crew_size, contract.merc_min, contract.distance_km, keys, [])
	var venture: Dictionary = trip.get("venture", {})
	if venture.is_empty():
		return {}
	return {"mode": str(venture.get("key", "")),
		"cost": DispatchLogic.travel_cost(venture, crew_size, contract.merc_min, contract.distance_km)}
