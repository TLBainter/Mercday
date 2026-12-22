class_name EnemyTeamBuilder

#Builds the opposing team for a battle event from the event's Enemy and Enemy Counter cells.

const MONSTER_EVENT := "Slay the Monster"
const DUNGEON_MAP := "Dungeon"
const INTERIOR_MAP_PREFIX := "Interior:"
#Creature types an indoor map never draws.
const INDOOR_EXCLUDE: Array[String] = ["Plant"]


#Monsters.tsv monsters when the request wants them and a kind matches; else the merc-built team.
static func build(event: EventData, run: ContractRun, bad_luck_extra: int) -> Array[Battler]:
	var out: Array[Battler] = []
	if event == null or run == null:
		return out
	var req: OpponentRequest = request_for(event, run.living_team(), run.contract, run.difficulty(),
		run.event_config(), bad_luck_extra, run.here())
	out.assign(OpponentGenerator.generate_battlers(req))
	return out


#The merc members of a built team; monsters drop out.
static func build_mercs(event: EventData, run: ContractRun, bad_luck_extra: int) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for member: Battler in build(event, run, bad_luck_extra):
		if member is MercenaryData:
			out.append(member as MercenaryData)
	return out


#The request a battle event builds; the odds estimate prices the same request. No draw happens here. A null location
#skips the Habitat test.
static func request_for(event: EventData, party: Array[MercenaryData], contract: ContractData, difficulty: float,
		event_config: String, bad_luck_extra: int, location: LocationData = null) -> OpponentRequest:
	var req := OpponentRequest.new()
	req.source = event.enemy
	req.count_formula = event.enemy_counter
	req.party = party
	req.difficulty = difficulty
	if contract != null:
		req.contract_level = contract.contract_level
	req.extra_ctx = {"bad_luck_roll": bad_luck_extra}
	var factor: float = EventConfig.counter_factor(event.event_name, event_config)
	if not is_nan(factor):
		req.extra_ctx["difficulty_factor"] = factor
	req.tag = event.event_name
	var config: ContractConfig = ContractLibrary.config()
	if event.enemy == "Mercs":
		req.traditions.assign([config.enemy_odd_tradition, config.enemy_tradition])
	if indoor_map(event.map_rule):
		req.exclude_types.assign(INDOOR_EXCLUDE)
	req.habitat_names = habitat_names(location, contract)
	if event.event_name == MONSTER_EVENT:
		_aim_at_monster(req, contract)
	return req


static func indoor_map(map_rule: String) -> bool:
	var rule: String = map_rule.strip_edges()
	return rule == DUNGEON_MAP or rule.begins_with(INTERIOR_MAP_PREFIX)


#The location's Environments and the contract's Terrain Odds area names; empty without a location.
static func habitat_names(location: LocationData, contract: ContractData) -> Array[String]:
	var out: Array[String] = []
	if location == null:
		return out
	out.assign(ContractTerrain.terrain_environments(location))
	if contract != null:
		for entry: Dictionary in contract.terrain_odds:
			var name: String = String(entry.get("area", "")).strip_edges()
			if name != "" and not out.has(name):
				out.append(name)
	return out


#A Slay the Monster request draws a Monsters.tsv kind matching the contract's monster target, or any kind when the
#target names none; the difficulty stars set its level. With no kind on the sheet the monster is built as a merc
#and its level comes from the config formula. The empty test is level-free: the pick falls back to the nearest band.
static func _aim_at_monster(req: OpponentRequest, contract: ContractData) -> void:
	req.wants_monster = true
	var spec: Dictionary = ContractTarget.parse(contract.target if contract != null else "")
	if str(spec.get("source", "")) == ContractTarget.SOURCE_MONSTER:
		ContractTarget.aim_monster(req, spec)
	if OpponentGenerator.monster_defs(req).is_empty():
		req.level_formula = ContractLibrary.config().monster_level_formula
