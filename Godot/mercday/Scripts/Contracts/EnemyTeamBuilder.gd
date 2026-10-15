class_name EnemyTeamBuilder

#Builds the opposing team for a battle event from the event's Enemy and Enemy Counter cells.

const MONSTER_EVENT := "Slay the Monster"


static func build(event: EventData, run: ContractRun, bad_luck_extra: int) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	if event == null or run == null:
		return out
	var req: OpponentRequest = request_for(event, run.living_team(), run.contract, run.difficulty(),
		run.event_config(), bad_luck_extra)
	out.assign(OpponentGenerator.generate(req))
	return out


#The request a battle event builds; the odds estimate prices the same request. No draw happens here.
static func request_for(event: EventData, party: Array[MercenaryData], contract: ContractData, difficulty: float,
		event_config: String, bad_luck_extra: int) -> OpponentRequest:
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
	#The monster is a placeholder merc, so its level comes from the config formula, not the band.
	if event.event_name == MONSTER_EVENT:
		req.level_formula = config.monster_level_formula
	return req
