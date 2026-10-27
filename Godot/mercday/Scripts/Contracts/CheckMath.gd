class_name CheckMath
extends RefCounted

#Check-def math for Checks.tsv rows: the roll def, difficulty points, needed successes, time, roller and rival.

const BASE_SUCCESSES := 2

#Test hook: make_rival returns forced_rival while set; CheckStore.reset clears it.
static var forced_rival: MercenaryData = null

const _RESOLVER_PATH := "res://Scripts/Contracts/CompetitionResolver.gd"
const _GENERATOR_PATH := "res://Scripts/Systems/OpponentGenerator.gd"


#Empty Attributes give an empty stat_keys list and CheckSystem rolls stat 0; Checks.tsv has no validator.
#bonus is flat per-die threshold points, the contract difficulty points on the merc side.
#area: ContractTerrain.area_knowledges names appended to the row's Knowledges, so a match there earns the +1 die too.
static func check_def(parsed: Dictionary, bonus: float = 0.0, area: Array[String] = []) -> Dictionary:
	var stat_keys: Array = []
	for attribute: String in parsed.get("attributes", []):
		stat_keys.append(ContractModifiers.stat_key(attribute))
	var knowledges: Array = CheckStore.entry_names(parsed.get("knowledges", []))
	for knowledge: String in area:
		if not knowledges.has(knowledge):
			knowledges.append(knowledge)
	return {
		"stat_keys": stat_keys,
		"circumstances": CheckStore.entry_names(parsed.get("circumstances", [])),
		"knowledges": knowledges,
		"tools": CheckStore.entry_names(parsed.get("tools", [])),
		"formula": "0",
		"flat_threshold_bonus": bonus,
	}


#Contract difficulty as per-die threshold points: linear between half steps, clamped to 0.5..5; unset gives 0.
static func difficulty_points(contract: ContractData) -> float:
	if contract == null or contract.difficulty <= 0.0:
		return 0.0
	var table: Array[float] = ContractLibrary.config().difficulty_check_points
	if table.is_empty():
		return 0.0
	var at: float = clampf((contract.difficulty - 0.5) * 2.0, 0.0, float(table.size() - 1))
	var low: int = floori(at)
	var high: int = mini(low + 1, table.size() - 1)
	return lerpf(table[low], table[high], at - float(low))


#The retry def: the flat bonus lands the unclamped sum on half the clamped first-roll threshold.
static func half_def(def: Dictionary, raw: float, threshold: float) -> Dictionary:
	var out: Dictionary = def.duplicate(true)
	out["flat_threshold_bonus"] = float(def.get("flat_threshold_bonus", 0.0)) - (raw - threshold / 2.0)
	return out


static func rival_def(parsed: Dictionary, area: Array[String] = []) -> Dictionary:
	var other: Dictionary = CheckStore.parse(CheckStore.find(String(parsed.get("opposed_check", ""))))
	if not other.is_empty():
		return check_def(other, 0.0, area)
	return check_def(parsed, 0.0, area)


static func needed(multiplier: float, base: int = BASE_SUCCESSES) -> int:
	return maxi(1, ceili(base * multiplier))


static func opposed_needed(rival_successes: int, multiplier: float) -> int:
	return maxi(1, ceili(rival_successes * multiplier))


static func hours(parsed: Dictionary) -> int:
	if parsed.is_empty():
		return 1
	return maxi(1, ceili(float(parsed.get("minutes", CheckSheet.TIME_DEFAULT)) / 60.0))


#The living merc with the most expected successes under the row boosts; ties go to the leader, else the earliest.
#bonus is the difficulty_points the roll itself uses, so the ranking reads the same threshold.
static func rank_roller(team: Array[MercenaryData], parsed: Dictionary, leader: MercenaryData,
		bonus: float = 0.0, area: Array[String] = []) -> MercenaryData:
	var def: Dictionary = check_def(parsed, bonus, area)
	var best: float = 0.0
	var tied: Array[MercenaryData] = []
	for merc: MercenaryData in team:
		if merc == null or merc.is_dead:
			continue
		var record: Dictionary = ContractModifiers.apply_check_boosts(merc, parsed, OverallSuccess.base(merc))
		var expected: float = CheckSystem.expected_successes(merc, def)
		ContractModifiers.revert_check_boosts(record)
		if tied.is_empty() or (expected > best and not is_equal_approx(expected, best)):
			best = expected
			tied.clear()
			tied.append(merc)
		elif is_equal_approx(expected, best):
			tied.append(merc)
	if tied.is_empty():
		return null
	if leader != null and tied.has(leader):
		return leader
	return tied[0]


#Both scripts load at call time: a static reference puts MercGenerator inside DataManager's own load through the
#validator, and its action set preload then comes back as a plain Resource.
static func make_rival(team: Array[MercenaryData], contract: ContractData,
		rng: RandomNumberGenerator = null) -> MercenaryData:
	if forced_rival != null:
		return forced_rival
	if contract == null:
		return null
	var req: OpponentRequest = load(_RESOLVER_PATH).call("rival_request", team, contract.difficulty,
		contract.contract_level, "Check")
	req.count = 1
	req.count_formula = ""
	var rivals: Array = load(_GENERATOR_PATH).call("generate", req, rng)
	return rivals[0] as MercenaryData if not rivals.is_empty() else null
