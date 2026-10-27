class_name MvpScore

#The contract MVP: each merc's share of the check credit and fight tallies of everyone who took part, the two shares
#mixed by how many check units and fights the contract held. Only the living are eligible.

const FIGHT_UNITS := 3
const FIGHT_WEIGHTS: Dictionary = {"damage": 0.4, "battle_xp": 0.3, "kills": 0.2, "inflicted": 0.1}


#The best scored living member; all-zero scores fall to the living leader, else the first; -1 when nobody lives.
static func pick(run: ContractRun) -> int:
	var living: Array[MercenaryData] = run.living_team()
	if living.is_empty():
		return -1
	var credit: Dictionary = {}
	var units: int = 0
	var fights: int = 0
	for outcome: Dictionary in run.outcomes:
		#Only a battle that ran writes foes_abandoned; a Competition counts its War bouts.
		if outcome.has("foes_abandoned"):
			fights += 1
		fights += int(outcome.get("war_bouts", 0))
		var champions: Array = outcome.get("champions", [])
		for entry: Dictionary in champions:
			units += 1
			if bool(entry["won"]):
				_add(credit, int(entry["uid"]),
					check_credit(int(entry["needed"]), int(entry["successes"]), bool(entry["critical"]), true))
		var roller: int = int(outcome.get("roller", -1))
		if roller <= 0:
			continue
		units += 1
		if bool(outcome.get("success", false)):
			_add(credit, roller, check_credit(int(outcome.get("needed", 0)), int(outcome.get("successes", 0)),
				bool(outcome.get("critical", false)), bool(outcome.get("opposed", false))))
	var team_credit: float = 0.0
	var totals: Dictionary = {}
	for key: String in FIGHT_WEIGHTS:
		totals[key] = 0.0
	for merc: MercenaryData in run.took_part():
		team_credit += float(credit.get(merc.merc_uid, 0.0))
		for key: String in FIGHT_WEIGHTS:
			totals[key] = float(totals[key]) + _fight_value(merc, key)
	var all_units: int = units + FIGHT_UNITS * fights
	var check_w: float = float(units) / float(all_units) if all_units > 0 else 0.0
	var fight_w: float = float(FIGHT_UNITS * fights) / float(all_units) if all_units > 0 else 0.0
	var head: MercenaryData = run.leader()
	var best: MercenaryData = null
	var best_keys: Array[float] = []
	for merc: MercenaryData in living:
		var raw: float = float(credit.get(merc.merc_uid, 0.0))
		var check_share: float = raw / team_credit if team_credit > 0.0 else 0.0
		var score: float = check_w * check_share + fight_w * _fight_share(merc, totals)
		var keys: Array[float] = [score, raw, _fight_value(merc, "damage"), _fight_value(merc, "kills"),
			1.0 if merc == head else 0.0]
		if best == null or _ranks_above(keys, best_keys):
			best = merc
			best_keys = keys
	if best_keys[0] <= 0.0:
		return head.merc_uid if head != null else living[0].merc_uid
	return best.merc_uid


#A passed check's credit; a failed check earns none.
static func check_credit(needed: int, successes: int, critical: bool, opposed: bool) -> float:
	var out: float = needed + 0.5 * maxi(0, successes - needed)
	if critical:
		out += 1.0
	if opposed:
		out += 0.5 * needed
	return out


static func _add(credit: Dictionary, uid: int, amount: float) -> void:
	credit[uid] = float(credit.get(uid, 0.0)) + amount


static func _fight_value(merc: MercenaryData, key: String) -> float:
	match key:
		"damage":
			return float(LifepathTally.damage_dealt_total(merc))
		"battle_xp":
			return float(LifepathTally.battle_xp(merc))
		"kills":
			return float(LifepathTally.kill_count(merc))
	return float(LifepathTally.inflicted_total(merc))


#The weighted shares of the team totals; a share whose team total is 0 drops out and its weight with it.
static func _fight_share(merc: MercenaryData, totals: Dictionary) -> float:
	var weight: float = 0.0
	var share: float = 0.0
	for key: String in FIGHT_WEIGHTS:
		var total: float = float(totals[key])
		if total <= 0.0:
			continue
		weight += float(FIGHT_WEIGHTS[key])
		share += float(FIGHT_WEIGHTS[key]) * _fight_value(merc, key) / total
	return share / weight if weight > 0.0 else 0.0


static func _ranks_above(a: Array[float], b: Array[float]) -> bool:
	for i: int in range(a.size()):
		if not is_equal_approx(a[i], b[i]):
			return a[i] > b[i]
	return false
