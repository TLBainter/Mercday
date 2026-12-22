class_name MishapTally extends RefCounted

#The campaign's global mishap chance: a low base that climbs with the team and with every clean contract
#and that Luck buys down; a fired mishap zeroes it.

const SAVE_SKIP: Array[StringName] = [&"last_line"]

static var accrued: float = 0.0
static var clean_streak: int = 0
static var last_line: String = ""


static func reset() -> void:
	accrued = 0.0
	clean_streak = 0
	last_line = ""


static func chance(team: Array[MercenaryData]) -> float:
	return chance_of(PartyStats.member_count(team), PartyStats.average_stat(team, "luck"))


static func chance_of(mercs: int, avg_luck: float) -> float:
	var config: ContractConfig = ContractLibrary.config()
	var pct: float = config.mishap_base + config.mishap_per_merc * float(mercs) \
		- config.mishap_luck_weight * avg_luck + accrued
	return clampf(pct, 0.0, config.mishap_chance_cap)


#A fired mishap zeroes the tally, a clean success grows it, a clean failure leaves it.
static func settle(fired: bool, success: bool, team: Array[MercenaryData]) -> String:
	var config: ContractConfig = ContractLibrary.config()
	var outcome: String = "failed"
	if fired:
		outcome = "fired"
		accrued = 0.0
		clean_streak = 0
	elif success:
		outcome = "clean"
		clean_streak += 1
		var growth: float = config.mishap_growth_step + config.mishap_growth_streak * float(clean_streak) \
			- config.mishap_growth_luck * PartyStats.average_stat(team, "luck")
		accrued += maxf(0.0, growth)
	last_line = "MISHAP TALLY: %s -> accrued %.1f, streak %d" % [outcome, accrued, clean_streak]
	return last_line
