class_name MishapRoller

#Rolls the contract's mishap pool; each success draws one event that has not been picked yet.

#Test hook: the d100 every iteration draws; -1 rolls live.
static var forced_d100: int = -1
#The first iteration's "MISHAP ROLL" line from the last roll; empty when nothing rolled.
static var last_line: String = ""


#pct below 0 reads config.mishap_chance.
static func roll(contract: ContractData, config: ContractConfig, pct: float = -1.0) -> Array[String]:
	var picked: Array[String] = []
	last_line = ""
	if contract == null or config == null:
		return picked
	var percent: float = config.mishap_chance if pct < 0.0 else pct
	for i: int in range(maxi(0, config.max_mishaps)):
		var d100: int = Dice.forced_or_d100(forced_d100)
		#Live draws subtract a fraction so a 2.5% chance fires 2.5%.
		var draw: float = float(d100) if forced_d100 >= 1 else float(d100) - randf()
		if i == 0:
			last_line = "MISHAP ROLL: d100 %d vs %.1f%%" % [d100, percent]
		if draw > percent:
			continue
		var candidates: Array[String] = []
		for name: String in contract.mishap_pool:
			if not picked.has(name):
				candidates.append(name)
		if candidates.is_empty():
			break
		picked.append(candidates[randi() % candidates.size()])
	return picked


#The dispatch roll on the team's global chance: fills rolled_mishaps and returns the MISHAP CHANCE log line.
static func roll_for_team(contract: ContractData, team: Array[MercenaryData]) -> String:
	var config: ContractConfig = ContractLibrary.config()
	var pct: float = MishapTally.chance(team)
	contract.rolled_mishaps.assign(roll(contract, config, pct))
	return "MISHAP CHANCE: %.1f%% (base %.1f, mercs %d, Luck %.1f, accrued %.1f) %s" % [pct, config.mishap_base,
		PartyStats.member_count(team), PartyStats.average_stat(team, "luck"), MishapTally.accrued, last_line]
