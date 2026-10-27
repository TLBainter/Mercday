class_name ContractFixtures
extends RefCounted

#Parties, contract runs and small readers the contract event suites and the event batches share.


#Empties the records and the flee state a fresh party starts from.
static func reset_party_state() -> void:
	CampaignKnowledge.clear()
	MercPool.clear()
	FleeSystem.reset()


#count roster mercs, registered as both the Beau roster and the guild roster.
static func roster_team(count: int) -> Array[MercenaryData]:
	var team: Array[MercenaryData] = []
	for i: int in range(count):
		team.append(HarnessRoster.roster_merc(i))
	BeauSystem.set_roster(team)
	GuildRoster.set_roster(team)
	return team


#Generated mercs of one level, registered as the guild roster.
static func generated_team(size: int, level: int) -> Array[MercenaryData]:
	var team: Array[MercenaryData] = TestFixtures.generated_team(size, level)
	GuildRoster.set_roster(team)
	return team


#A run on contract at location; team is copied into the run, so deaths in the run leave the caller's array whole.
static func contract_run(contract: ContractData, team: Array[MercenaryData], site: LocationData = null,
		line_fn: Callable = Callable()) -> ContractRun:
	var run := ContractRun.new()
	run.contract = contract
	run.team.assign(team)
	run.location = site
	run.line_fn = line_fn
	return run


#A run on an empty contract with this difficulty and unsavory percent (0..100); team is copied into the run.
static func bare_run(team: Array[MercenaryData], difficulty: float = 0.0, unsavory: int = 0) -> ContractRun:
	var contract := ContractData.new()
	contract.difficulty = difficulty
	contract.unsavory = unsavory
	return contract_run(contract, team)


#Settles a finished board entry inside a clock step, the way process_until does.
static func settle_entry(entry: BoardEntry) -> void:
	GameState._clock_depth += 1
	GameState._settle(entry)
	GameState._clock_depth -= 1


#The loaded location of that name, or null.
static func location(location_name: String) -> LocationData:
	return DataManager.locations.get(location_name, null) as LocationData


#A run at the loaded location of that name whose team is the given array itself.
static func run_at(team: Array[MercenaryData], location_name: String) -> ContractRun:
	var run := ContractRun.new()
	run.location = location(location_name)
	run.team = team
	return run


#The contract's own place when it has a terrain, else a wilderness place: a random one or the first.
static func contract_location(contract: ContractData, places: Array[LocationData], pick_random: bool) -> LocationData:
	var loc: LocationData = location(contract.location_a)
	if loc != null and ContractTerrain.has_terrain(loc):
		return loc
	if places.is_empty():
		return loc
	return places[randi() % places.size()] if pick_random else places[0]


#The DailyContractRound context of an empty guild: no mercs, a full bank and every place; rows on request.
static func round_ctx(roster_max: int, with_rows: bool) -> Dictionary:
	var rows_by_type: Dictionary = {}
	if with_rows:
		for type_name: String in ContractLibrary.contract_type_names():
			rows_by_type[type_name] = ContractLibrary.contracts_for_type(type_name)
	var none: Array[MercenaryData] = []
	return {"roster_max": roster_max, "living": none, "available": none, "resting": none, "level_centre": 10.0,
		"diff_centre": 2.5, "bank": 100000, "campaigns": [] as Array[Dictionary],
		"rates": {"overall": 0.5, "recent": 0.5, "blended": 0.5}, "rows_by_type": rows_by_type,
		"places": GenLocation.places(func(_p: String) -> bool: return true, func(_p: String) -> bool: return false),
		"tele_fn": func(_e: BoardEntry) -> bool: return false}


#Index of the first line at or after from that starts with prefix, or -1.
static func index_of_prefix(lines: Array[String], prefix: String, from: int = 0) -> int:
	for i: int in range(from, lines.size()):
		if lines[i].begins_with(prefix):
			return i
	return -1


#The first sheet row whose name is row_name, or {} when no row carries it.
static func row_named(rows: Array[Dictionary], row_name: String) -> Dictionary:
	for row: Dictionary in rows:
		if ContractResourceBuilder.row_name(row) == row_name:
			return row
	return {}


#value as an Array[String], or an empty one when value is no Array.
static func strings(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		out.assign(value)
	return out


static func utility(utility_name: String) -> UtilityTraitData:
	var u := UtilityTraitData.new()
	u.utility_name = utility_name
	return u


static func trad_name(merc: MercenaryData) -> String:
	if merc == null or merc.tradition == null:
		return "null"
	return merc.tradition.tradition_name


static func event_name(event: EventData) -> String:
	return "null" if event == null else event.event_name


#First line that starts with prefix, or "".
static func first_with_prefix(lines: Array[String], prefix: String) -> String:
	var i: int = index_of_prefix(lines, prefix)
	return lines[i] if i >= 0 else ""


#The Events.tsv row whose Event Name is name, or {}.
static func event_row(name: String) -> Dictionary:
	for row: Dictionary in DataManager.event_rows:
		if String(row.get("Event Name", "")).strip_edges() == name:
			return row
	return {}


static func merc_name(merc: MercenaryData) -> String:
	return "null" if merc == null else merc.merc_name


#A run of entry_id that departs now with one TeamMember per uid.
static func active_run(entry_id: int, uids: Array[int], hours: float = 50.0) -> ActiveRun:
	var run := ActiveRun.new()
	run.entry_id = entry_id
	run.hours = hours
	run.depart_minute = CampaignClock.now()
	for uid: int in uids:
		var member := TeamMember.new()
		member.merc_uid = uid
		run.team.append(member)
	return run


#A Style timeline contract built in code: level 5, difficulty 2.0, the cell as its Completion.
static func timeline_contract(cell: String) -> ContractData:
	var contract := ContractData.new()
	contract.contract_name = "OT timeline"
	contract.style = "timeline"
	contract.completion = cell
	contract.assigned_primary_event = "timeline:OT timeline"
	contract.contract_level = 5
	contract.difficulty = 2.0
	contract.status = "Draft"
	return contract


static func fit_contract(type_name: String, primary: String) -> ContractData:
	var contract: ContractData = ContractLibrary.contract_type(type_name)
	if contract == null:
		return null
	contract.assigned_primary_event = primary
	contract.rolled_mishaps.clear()
	contract.contract_level = 5
	contract.difficulty = 2.0
	contract.max_mercs = 3
	contract.reward_notes = 100
	contract.status = "Draft"
	return contract


#A board entry holding data.
static func entry_for(data: ContractData) -> BoardEntry:
	var entry := BoardEntry.new()
	entry.contract = data
	return entry
