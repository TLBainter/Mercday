class_name OverallSuccess

#Overall Success Chance: the merc's base success chance shifted by contract boosts, event relevance and penalties.

const STAT_KEY := "base_success_chance"


static func base(merc: MercenaryData) -> float:
	if merc == null:
		return 0.0
	return float(merc.stats.get(STAT_KEY, 0.0))


#base shifted by net percent, never below 0.
static func scaled(base_value: float, net: float) -> float:
	return maxf(0.0, base_value * (1.0 + net / 100.0))


#The event's Knowledges plus extra (area) names, stacked by relevance_for.
static func relevance_percent(merc: MercenaryData, event: EventData, extra: Array[String] = []) -> float:
	var knowledges: Array[String] = []
	var tools: Array[String] = []
	if event != null:
		knowledges.assign(event.knowledges)
		tools.assign(event.tools)
	knowledges.append_array(extra)
	return relevance_for(merc, knowledges, tools)


#The bonus once per matched Knowledge, each name counted once; a Tool match adds the bonus once only when no Knowledge
#matched.
static func relevance_for(merc: MercenaryData, knowledges: Array, tools: Array) -> float:
	if merc == null:
		return 0.0
	var seen: Array[String] = []
	var matches: int = 0
	for raw: Variant in knowledges:
		var name: String = str(raw)
		if seen.has(name):
			continue
		seen.append(name)
		if ContractModifiers.knowledge_matches(merc, name):
			matches += 1
	if matches == 0:
		for raw: Variant in tools:
			if ContractModifiers.tool_matches(merc, str(raw)):
				matches = 1
				break
	return ContractLibrary.config().mishap_relevance_bonus_percent * matches


#The leader's shared rows count only while the leader stands in the team passed.
static func _parts(contract: ContractData, team: Array[MercenaryData], merc: MercenaryData, event: EventData,
		leader: MercenaryData, extra: Array[String] = []) -> Dictionary:
	var shared: Array[Dictionary] = []
	if leader != null and not leader.is_dead and team.has(leader):
		shared = MatchScore.leader_rows(contract, leader)
	var boost: float = ContractModifiers.boost_percent(contract, merc, shared)
	var relevance: float = relevance_percent(merc, event, extra)
	var penalty: float = ContractPenalty.percent_for(contract, merc, team.size())
	return {"boost": boost, "relevance": relevance, "penalty": penalty, "net": boost + relevance - penalty}


static func net_percent(contract: ContractData, team: Array[MercenaryData], merc: MercenaryData, event: EventData,
		leader: MercenaryData = null) -> float:
	return float(_parts(contract, team, merc, event, leader)["net"])


#extra: area Knowledge names (ContractTerrain.area_knowledges) that count as relevance beside the event's own.
static func for_merc(contract: ContractData, team: Array[MercenaryData], merc: MercenaryData, event: EventData,
		leader: MercenaryData = null, extra: Array[String] = []) -> Dictionary:
	var base_value: float = base(merc)
	var parts: Dictionary = _parts(contract, team, merc, event, leader, extra)
	var net: float = float(parts["net"])
	var value: float = scaled(base_value, net)
	return {
		"base": base_value,
		"boost_percent": float(parts["boost"]),
		"relevance_percent": float(parts["relevance"]),
		"penalty_percent": float(parts["penalty"]),
		"net_percent": net,
		"value": value,
		"delta": value - base_value,
	}


static func apply_event_delta(contract: ContractData, team: Array[MercenaryData], event: EventData,
		leader: MercenaryData = null) -> Dictionary:
	var record: Dictionary = {}
	for merc: MercenaryData in team:
		if merc == null:
			continue
		var info: Dictionary = for_merc(contract, team, merc, event, leader)
		var delta: float = float(info["delta"])
		record[merc] = delta
		apply_delta(merc, delta)
	return record


static func apply_delta(merc: MercenaryData, delta: float) -> void:
	merc.stats[STAT_KEY] = float(merc.stats.get(STAT_KEY, 0.0)) + delta


#Subtracts the stored delta so stat changes made during the event survive the revert.
static func revert_event_delta(record: Dictionary) -> void:
	for merc: MercenaryData in record:
		if merc == null:
			continue
		merc.stats[STAT_KEY] = float(merc.stats.get(STAT_KEY, 0.0)) - float(record[merc])


static func describe(merc: MercenaryData, info: Dictionary) -> String:
	return "OVERALL SUCCESS: %s base %.1f boosts +%.1f%% relevance +%.1f%% penalties -%.1f%% net %.1f%% -> %.1f (delta %.1f)" % [
		merc.merc_name if merc != null else "?",
		float(info.get("base", 0.0)),
		float(info.get("boost_percent", 0.0)),
		float(info.get("relevance_percent", 0.0)),
		float(info.get("penalty_percent", 0.0)),
		float(info.get("net_percent", 0.0)),
		float(info.get("value", 0.0)),
		float(info.get("delta", 0.0)),
	]
