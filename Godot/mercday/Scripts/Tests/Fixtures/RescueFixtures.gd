class_name RescueFixtures
extends RefCounted

#Rescue parties, the attached rescue battle and the globals the rescue suite and the rescue probe both change.

const CREW := "Bandit Leader, Bandit Melee, Bandit Ranged"


#n generated mercs of this level from generator index start; the forced level is put back after.
static func leveled_party(level: int, n: int, start: int) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	var previous_level: int = MercGenerator.forced_level
	MercGenerator.forced_level = level
	for i: int in range(n):
		var merc: MercenaryData = MercGenerator.generate(start + i)
		if merc != null:
			out.append(merc)
	MercGenerator.forced_level = previous_level
	return out


static func rescue_state(party: Array[MercenaryData], captive: MercenaryData,
		enemies: Array[MercenaryData], field: BattlefieldArea, mode: String, d: float) -> BattleState:
	var side_a: Array[MercenaryData] = []
	side_a.assign(party)
	side_a.append(captive)
	var side_b: Array[MercenaryData] = []
	side_b.assign(enemies)
	var state: BattleState = BattleState.create(side_a, side_b, field)
	RescueSetup.attach(state, captive, mode, d)
	return state


#The globals a rescue run changes, for restore_globals to put back.
static func save_globals() -> Dictionary:
	return {"rescue_mode": ContractLibrary.config().rescue_mode, "forced_level": MercGenerator.forced_level,
		"logs": EncounterLogger.suppressed, "banking": CriticalSuccessSystem.banking,
		"policy": RescueTactics.policy, "withdraw": RescueTactics.withdraw_enabled,
		"melee": RescueTactics.melee_rule, "careful": RescueTactics.careful,
		"caged": RescueTactics.caged_wounded_leave, "shelter": RescueTactics.shelter_los,
		"tune": RescueTune.tune.duplicate()}


static func restore_globals(kept: Dictionary) -> void:
	ContractLibrary.config().rescue_mode = kept["rescue_mode"]
	MercGenerator.forced_level = kept["forced_level"]
	EncounterLogger.suppressed = kept["logs"]
	CriticalSuccessSystem.banking = kept["banking"]
	RescueTactics.policy = kept["policy"]
	RescueTactics.withdraw_enabled = kept["withdraw"]
	RescueTactics.melee_rule = kept["melee"]
	RescueTactics.careful = kept["careful"]
	RescueTactics.caged_wounded_leave = kept["caged"]
	RescueTactics.shelter_los = kept["shelter"]
	RescueTune.tune = kept["tune"]
