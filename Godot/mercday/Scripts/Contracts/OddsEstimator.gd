class_name OddsEstimator

#Reads a contract's chance of success without rolling it: the primary event's chance times every
#battle or flagged mishap the crew has to survive first. prepare() caches only what holds for any team;
#chance() works out each member's net for the chosen team and leader.
#It never advances the clock, never makes a check and never leaves a stat changed.

const BETA := 2.0
#Meta key on a monster proxy; its value is the kind's level dice shift.
const MONSTER_MARK: StringName = &"odds_monster_shift"
const MIN_ODDS := 1
const MAX_ODDS := 99
const P_FLOOR := 0.05
const CHASE_SAMPLES := 8
const DICE_SAMPLES := 16
const BAND_EXPONENT := 2.0
const BAND_FLOOR := 0.6
const LEVEL_WEIGHT := 0.02
const POWER_MIN := 0.1
const ENEMY_SAMPLES := 32

static var _unit_cache: Dictionary = {}


#MercenaryData exports nothing, so duplicate() returns a blank merc; the overlay goes on the roster
#itself and every dictionary it can write is snapshotted first and put back verbatim afterwards.
const SAVED_FIELDS: Array[String] = ["stats", "stat_bonuses", "stat_flat_bonuses", "stat_multipliers",
	"stats_baseline", "odds_bonuses", "circumstance_additional_bonus"]


#Per-merc and per-event numbers for one contract and one roster; the campaign mercs are never touched.
#The model's rng is seeded from contract_seed, or from seed_key when non-zero, and carries every draw below it, so
#every prepare of one posting on one roster rolls the same field.
static func prepare(contract: ContractData, mercs: Array[MercenaryData], seed_key: int = 0) -> OddsModel:
	var model := OddsModel.new()
	model.rng = RandomNumberGenerator.new()
	model.rng.seed = seed_key if seed_key != 0 else contract_seed(contract)
	model.contract = contract
	if contract == null:
		return model
	Rng.push(model.rng)
	fill(model, contract, mercs)
	Rng.pop()
	return model


#The same number for one posting in every session and after a reload: it reads only what the posting was rolled with.
static func contract_seed(contract: ContractData) -> int:
	if contract == null:
		return 0
	return hash([contract.contract_type, contract.contract_name, contract.contract_level, contract.difficulty,
		contract.assigned_primary_event, contract.rolled_mishaps, contract.location_a, contract.location_b,
		contract.target_name, contract.requestor_name, contract.reward_notes])


static func fill(model: OddsModel, contract: ContractData, mercs: Array[MercenaryData]) -> void:
	var live: Array[MercenaryData] = []
	for merc: MercenaryData in mercs:
		if merc == null or merc.is_dead:
			continue
		live.append(merc)
		model.uids.append(merc.merc_uid)
		model.levels[merc.merc_uid] = float(ExperienceSystem.current_level(merc))
		model.powers[merc.merc_uid] = battle_power(merc)
		model.lucks[merc.merc_uid] = float(merc.stats.get("luck", 0.0))
	if live.is_empty():
		return
	var cap: int = contract.max_mercs if contract.max_mercs > 0 else live.size()
	model.max_team = maxi(1, mini(cap, live.size()))
	model.band_lo = band_floor(contract)
	var memory: Dictionary = _clear_generation_memory()
	var mods: Array = _apply_mods(contract, live)
	var parts: Dictionary = _merc_parts(model, live)
	for index: int in range(contract.rolled_mishaps.size()):
		model.events.append(_event_entry(model, live, parts, contract.rolled_mishaps[index], false))
	if contract.rolled_mishaps.is_empty():
		for name: String in contract.mishap_pool:
			var pooled: Dictionary = _event_entry(model, live, parts, name, false)
			pooled["pool"] = true
			model.events.append(pooled)
	if contract.style == "timeline":
		model.events.append(_timeline_entry(model, live, parts, contract))
	else:
		model.events.append(_event_entry(model, live, parts, contract.assigned_primary_event, true))
	for name: String in respite_triggers(contract):
		var sprung: Dictionary = _event_entry(model, live, parts, name, false)
		sprung["trigger"] = true
		model.events.append(sprung)
	_undo_mods(live, mods)
	_restore_generation_memory(memory)


#Snapshots team and applies the contract's boosts; _undo_mods with the result reverts them and restores the snapshot.
static func _apply_mods(contract: ContractData, team: Array[MercenaryData]) -> Array:
	var saved: Array[Dictionary] = _snapshot(team)
	return [saved, ContractModifiers.apply(contract, team)]


static func _undo_mods(team: Array[MercenaryData], mods: Array) -> void:
	ContractModifiers.revert(mods[1] as Dictionary)
	_restore(team, mods[0] as Array[Dictionary])


static func _snapshot(team: Array[MercenaryData]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for merc: MercenaryData in team:
		var row: Dictionary = {}
		for field: String in SAVED_FIELDS:
			row[field] = (merc.get(field) as Dictionary).duplicate(true)
		out.append(row)
	return out


static func _restore(team: Array[MercenaryData], saved: Array[Dictionary]) -> void:
	for index: int in range(mini(team.size(), saved.size())):
		var row: Dictionary = saved[index]
		for field: String in SAVED_FIELDS:
			team[index].set(field, (row[field] as Dictionary).duplicate(true))


#The team-independent pieces of each merc's net under the contract boosts: own rows, lendable rows,
#base success chance and the penalty at every team size.
static func _merc_parts(model: OddsModel, live: Array[MercenaryData]) -> Dictionary:
	var out: Dictionary = {}
	for merc: MercenaryData in live:
		out[merc.merc_uid] = _merc_part(model, merc)
	return out


static func _merc_part(model: OddsModel, merc: MercenaryData) -> Dictionary:
	var penalty: Dictionary = {}
	for size: int in range(1, model.max_team + 1):
		penalty[size] = ContractPenalty.percent_for(model.contract, merc, size)
	return {
		"merc": merc,
		"own": ContractModifiers.matched_rows(model.contract, merc),
		"boost": ContractModifiers.boost_percent(model.contract, merc),
		"lend": MatchScore.leader_rows(model.contract, merc),
		"base": OverallSuccess.base(merc),
		"penalty": penalty,
	}


#Adds one merc to a prepared model against the field already rolled; the same uid again replaces its data.
#The field size, band, rivals, enemies and chase targets stay the prepared roster's.
static func extend(model: OddsModel, merc: MercenaryData) -> void:
	if model == null or model.contract == null or merc == null or merc.is_dead:
		return
	var uid: int = merc.merc_uid
	if not model.uids.has(uid):
		model.uids.append(uid)
	model.levels[uid] = float(ExperienceSystem.current_level(merc))
	model.lucks[uid] = float(merc.stats.get("luck", 0.0))
	if model.rng == null:
		model.rng = RandomNumberGenerator.new()
		model.rng.seed = randi()
	Rng.push(model.rng)
	_extend(model, merc)
	Rng.pop()


static func _extend(model: OddsModel, merc: MercenaryData) -> void:
	var uid: int = merc.merc_uid
	model.powers[uid] = battle_power(merc)
	if model.events.is_empty():
		return
	var solo: Array[MercenaryData] = [merc]
	var mods: Array = _apply_mods(model.contract, solo)
	var parts: Dictionary = model.events[0]["parts"] as Dictionary
	parts[uid] = _merc_part(model, merc)
	for entry: Dictionary in model.events:
		_entry_add_merc(model, entry, merc)
		_clear_caches(entry)
	_undo_mods(solo, mods)


#Fills one entry's per-merc numbers for merc; a timeline walks its steps under each step's Event Config.
static func _entry_add_merc(model: OddsModel, entry: Dictionary, merc: MercenaryData) -> void:
	var kind: String = String(entry["kind"])
	if kind == OddsModel.KIND_TIMELINE:
		for sub: Dictionary in entry["steps"]:
			model.step_config = String(sub.get("cfg", ""))
			_entry_add_merc(model, sub, merc)
			model.step_config = ""
		return
	if not entry.has("event"):
		return
	var uid: int = merc.merc_uid
	var event: EventData = entry["event"] as EventData
	var area: Array[String] = []
	if kind == OddsModel.KIND_CHECK:
		area.assign(entry.get("area", []) as Array)
	(entry["relevance"] as Dictionary)[uid] = OverallSuccess.relevance_percent(merc, event, area)
	if kind == OddsModel.KIND_CHECK:
		var parsed: Dictionary = entry["parsed"] as Dictionary
		var record: Dictionary = ContractModifiers.apply_check_boosts(merc, parsed, OverallSuccess.base(merc))
		(entry["expected"] as Dictionary)[uid] = CheckSystem.expected_successes(merc, entry["def"] as Dictionary)
		ContractModifiers.revert_check_boosts(record)
	elif kind == OddsModel.KIND_COMPETITION:
		var defs: Array[Dictionary] = entry["defs"]
		(entry["expected"] as Dictionary)[uid] = _mean_expected(merc, defs)
		var per_def: Array[float] = []
		for check_def: Dictionary in defs:
			per_def.append(OverallSuccess.relevance_for(merc, check_def.get("knowledges", []) as Array,
				check_def.get("tools", []) as Array))
		(entry["def_relevance"] as Dictionary)[uid] = per_def
	elif kind == OddsModel.KIND_FORMULA:
		(entry["eval"] as Dictionary)[uid] = FormulaEventResolver.evaluate(event.success_formula, merc)
	elif kind == OddsModel.KIND_CHASE:
		(entry["speeds"] as Dictionary)[uid] = float(merc.stats.get("speed", 0)) + float(merc.stats.get("pace", 1))


static func _clear_caches(entry: Dictionary) -> void:
	for key: String in ["enemy_by_team", "win_cache", "check_cache", "mean_cache", "timeline_cache"]:
		if entry.has(key):
			(entry[key] as Dictionary).clear()
	for sub: Dictionary in entry.get("steps", []):
		_clear_caches(sub)


#Unrounded chance of success in 0 to 1; leader_uid -1 or a leader outside the team shares no rows.
#roles maps merc_uid to a role name; a timeline step with that role is rolled by its first holder on the team.
static func chance(model: OddsModel, team_uids: Array[int], leader_uid: int = -1, roles: Dictionary = {}) -> float:
	if model == null or model.contract == null or team_uids.is_empty() or model.events.is_empty():
		return 0.0
	var size: int = clampi(team_uids.size(), 1, model.max_team)
	var parts: Dictionary = model.events[0]["parts"] as Dictionary
	var leader: int = leader_uid if team_uids.has(leader_uid) and parts.has(leader_uid) else -1
	var primary: float = 0.0
	var survived: float = 1.0
	var pool: Array[Dictionary] = []
	var sprung: Array[Dictionary] = []
	for entry: Dictionary in model.events:
		if bool(entry.get("pool", false)):
			pool.append(entry)
		elif bool(entry.get("trigger", false)):
			sprung.append(entry)
		elif bool(entry["primary"]):
			primary = _chance(model, entry, team_uids, size, leader, roles)
		else:
			survived *= _survive(model, entry, team_uids, size, leader, roles)
	#An unrolled pool: no mishap at the team's global chance, else one pool event drawn evenly that must be survived.
	if not pool.is_empty():
		var c: float = MishapTally.chance_of(size, _mean_luck(model, team_uids)) / 100.0
		var survive: float = 0.0
		for entry: Dictionary in pool:
			survive += _survive(model, entry, team_uids, size, leader, roles)
		survived *= (1.0 - c) + c * survive / float(pool.size())
	#The respite after the primary: a fired roll springs one trigger event drawn evenly that the crew must come through.
	if not sprung.is_empty():
		var t: float = trigger_chance(_mean_luck(model, team_uids)) / 100.0
		var through: float = 0.0
		for entry: Dictionary in sprung:
			through += _come_through(model, entry, team_uids, size)
		survived *= (1.0 - t) + t * through / float(sprung.size())
	return clampf(primary * survived * band_factor(model, team_uids), 0.0, 1.0)


#The Trigger events a respite on this contract can spring: a run away from home at a wilderness place only.
static func respite_triggers(contract: ContractData) -> Array[String]:
	var out: Array[String] = []
	if contract == null or contract.local:
		return out
	var run := ContractRun.new()
	run.contract = contract
	run.location = DataManager.locations.get(contract.location_a, null) as LocationData
	for row: Dictionary in DataManager.event_rows:
		var name: String = String(row.get("Event Name", ""))
		if name == "" or String(row.get("Trigger", "")).strip_edges() == "":
			continue
		var event: EventData = ContractLibrary.event(name)
		if event != null and EventTrigger.matches(event, RestSystem.KIND_RESPITE, run) \
				and EventTrigger.type_allowed(event, run):
			out.append(name)
	return out


#EventTrigger.chance for a crew of this mean Luck under the current quiet-respite streak.
static func trigger_chance(mean_luck: float) -> float:
	var config: ContractConfig = ContractLibrary.config()
	var pct: float = config.ambush_base_chance - mean_luck * config.ambush_luck_weight
	pct += float(EventTrigger.missed_respites) * config.ambush_escalation
	return clampf(pct, config.ambush_chance_floor, 100.0)


#A sprung battle is fought out; any other trigger takes one merc, which ends a run of one.
static func _come_through(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int) -> float:
	if String(entry["kind"]) == OddsModel.KIND_BATTLE:
		return _battle_chance(model, entry, team_uids, size, -1, false)
	return 1.0 if team_uids.size() > 1 else 0.0


#A mishap the crew comes through: a battle is fought out, a flagged one must pass, any other costs nothing.
static func _survive(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int, leader: int,
		roles: Dictionary) -> float:
	if String(entry["kind"]) == OddsModel.KIND_BATTLE:
		return _battle_chance(model, entry, team_uids, size, -1, false)
	if bool(entry.get("fail_ends", false)):
		return _chance(model, entry, team_uids, size, leader, roles)
	return 1.0


static func _mean_luck(model: OddsModel, team_uids: Array[int]) -> float:
	return _mean_of(model.lucks, team_uids, 0.0)


#The mean of by_uid over the team uids it holds; empty when it holds none.
static func _mean_of(by_uid: Dictionary, team_uids: Array[int], empty: float) -> float:
	var total: float = 0.0
	var count: int = 0
	for uid: int in team_uids:
		if by_uid.has(uid):
			total += float(by_uid[uid])
			count += 1
	return total / float(count) if count > 0 else empty


#1 to 99: the chance rounded and clamped.
static func odds(model: OddsModel, team_uids: Array[int], leader_uid: int = -1, roles: Dictionary = {}) -> int:
	if model == null or model.contract == null or team_uids.is_empty():
		return MIN_ODDS
	return clampi(roundi(chance(model, team_uids, leader_uid, roles) * 100.0), MIN_ODDS, MAX_ODDS)


static func for_contract(contract: ContractData, team: Array[MercenaryData]) -> int:
	var model: OddsModel = prepare(contract, team)
	var uids: Array[int] = []
	for merc: MercenaryData in team:
		if merc != null and not merc.is_dead:
			uids.append(merc.merc_uid)
	return odds(model, uids)


#The recommended band floor of 11.4; 0 when the contract carries no level.
static func band_floor(contract: ContractData) -> float:
	if contract == null or contract.contract_level <= 0:
		return 0.0
	var t: float = clampf((contract.difficulty - 0.5) / 4.5, 0.0, 1.0)
	return float(contract.contract_level) * (0.75 + 0.25 * t)


#1.0 once the team is at the band floor, falling off as the square of how far under it sits, never below BAND_FLOOR.
static func band_factor(model: OddsModel, team_uids: Array[int]) -> float:
	if model == null or model.band_lo <= 0.0 or team_uids.is_empty():
		return 1.0
	var total: float = 0.0
	for uid: int in team_uids:
		total += model.level_of(uid)
	var average: float = total / float(team_uids.size())
	if average >= model.band_lo:
		return 1.0
	return maxf(BAND_FLOOR, pow(average / model.band_lo, BAND_EXPONENT))


#Mean level dice bonus of a monster proxy's hit at hit chance hit; 0 with the level dice off or no monster marker.
static func monster_dice_bonus(merc: MercenaryData, hit: float) -> float:
	if not MonsterDice.enabled or merc == null or not merc.has_meta(MONSTER_MARK):
		return 0.0
	return MonsterDice.expected(int(merc.stats.get("level", 0)), hit * 100.0, int(merc.get_meta(MONSTER_MARK)))


#What one merc brings to a battle: expected damage per swing times what it takes to put them down, level as a light touch.
static func battle_power(merc: MercenaryData) -> float:
	if merc == null or merc.is_dead:
		return 0.0
	var weapon: WeaponData = _best_weapon(merc)
	var hit: float = PerkValuation.hit_chance(merc, null, weapon)
	var offense: float = hit * PerkValuation.raw_damage(merc, weapon)
	if merc.has_meta(MONSTER_MARK):
		offense += hit * monster_dice_bonus(merc, hit)
	var durability: float = float(merc.stats.get("maximum_hit_points", 1.0)) + PerkValuation.expected_defense(merc)
	var level: float = float(ExperienceSystem.current_level(merc))
	return maxf(POWER_MIN, offense * durability) * (1.0 + LEVEL_WEIGHT * level)


#The equipped weapon, else the carried weapon with the most raw damage, else null for unarmed.
static func _best_weapon(merc: MercenaryData) -> WeaponData:
	if merc.equipped_weapon != null:
		return merc.equipped_weapon
	var best: WeaponData = null
	var best_damage: float = -1.0
	for weapon: WeaponData in merc.inventory_weapons():
		var damage: float = PerkValuation.raw_damage(merc, weapon)
		if damage > best_damage:
			best = weapon
			best_damage = damage
	return best


#A merc's net percent on one entry for this team size and leader, as MatchScore.merc_net reads it.
static func _net(parts: Dictionary, uid: int, size: int, leader: int, relevance: float) -> float:
	var mine: Dictionary = parts[uid] as Dictionary
	var net: float = float(mine["boost"]) + relevance - float((mine["penalty"] as Dictionary).get(size, 0.0))
	if leader < 0 or leader == uid:
		return net
	var own: Array[Dictionary] = mine["own"]
	var lend: Array[Dictionary] = (parts[leader] as Dictionary)["lend"]
	for row: Dictionary in lend:
		if not ContractModifiers.has_row(own, row):
			net += float(row["pct"])
	return net


static func _chance(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int, leader: int,
		roles: Dictionary = {}) -> float:
	var kind: String = String(entry["kind"])
	if kind == OddsModel.KIND_BATTLE:
		return _battle_chance(model, entry, team_uids, size, leader, true)
	if kind == OddsModel.KIND_FORMULA:
		return _formula_chance(formula_values(model, entry, team_uids, leader), team_uids)
	if kind == OddsModel.KIND_COMPETITION:
		return _competition_chance(model, entry, team_uids, size, leader)
	if kind == OddsModel.KIND_CHECK:
		return _check_chance(model, entry, team_uids, size, leader)
	if kind == OddsModel.KIND_CHASE:
		return _chase_chance(entry, team_uids)
	if kind == OddsModel.KIND_TIMELINE:
		return _timeline_chance(model, entry, team_uids, size, leader, roles)
	return 0.0


#Each member's power counts as battle_power x (1 + net / 100) when with_net is set; a battle mishap reads raw power.
static func _battle_chance(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int, leader: int,
		with_net: bool) -> float:
	var enemy: float = _enemy_for(model, entry, team_uids, size)
	if enemy <= 0.0:
		return 1.0
	var parts: Dictionary = entry["parts"] as Dictionary
	var relevance: Dictionary = entry["relevance"] as Dictionary
	var power: float = 0.0
	for uid: int in team_uids:
		var base: float = model.power_of(uid)
		if with_net and parts.has(uid):
			base = OverallSuccess.scaled(base, _net(parts, uid, size, leader, float(relevance.get(uid, 0.0))))
		power += base
	if power <= 0.0:
		return P_FLOOR
	var ratio: float = pow(power / enemy, BETA)
	return clampf(ratio / (1.0 + ratio), P_FLOOR, 1.0)


#With a contract level the enemy reads only the team size; without one it reads the team, so it is keyed by it.
static func _enemy_for(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int) -> float:
	var by_size: Dictionary = entry["enemy_power"] as Dictionary
	if by_size.has(size):
		return float(by_size[size])
	var sorted: Array[int] = team_uids.duplicate()
	sorted.sort()
	var key: String = str(sorted)
	var by_team: Dictionary = entry["enemy_by_team"] as Dictionary
	if not by_team.has(key):
		var parts: Dictionary = entry["parts"] as Dictionary
		var party: Array[MercenaryData] = []
		for uid: int in sorted:
			if parts.has(uid):
				party.append((parts[uid] as Dictionary)["merc"] as MercenaryData)
		by_team[key] = _enemy_power(model, party, entry["event"] as EventData)
	return float(by_team[key])


#Each member's raw event value for this team and leader: base x (1 + net / 100) plus the event formula.
static func formula_values(model: OddsModel, entry: Dictionary, team_uids: Array[int], leader: int) -> Dictionary:
	var out: Dictionary = {}
	if model == null or String(entry.get("kind", "")) != OddsModel.KIND_FORMULA:
		return out
	var size: int = clampi(team_uids.size(), 1, model.max_team)
	var parts: Dictionary = entry["parts"] as Dictionary
	var relevance: Dictionary = entry["relevance"] as Dictionary
	var evals: Dictionary = entry["eval"] as Dictionary
	for uid: int in team_uids:
		if not parts.has(uid):
			continue
		var base: float = float((parts[uid] as Dictionary)["base"])
		var net: float = _net(parts, uid, size, leader, float(relevance.get(uid, 0.0)))
		out[uid] = OverallSuccess.scaled(base, net) + float(evals.get(uid, 0.0))
	return out


#One roll against the team mean, as FormulaEventResolver rolls it: per merc values stay raw and
#only the mean is clamped, so a merc above 100 still lifts the team.
static func _formula_chance(by_uid: Dictionary, team_uids: Array[int]) -> float:
	return clampf(_mean_of(by_uid, team_uids, 0.0) / 100.0, 0.0, 1.0)


#The team's best merc for the checks takes the contest carrying its Overall Success delta, as
#CompetitionResolver plays a round; the per-round chance feeds the majority over 3, 4 and 5 rounds.
static func _competition_chance(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int,
		leader: int) -> float:
	var expected: Dictionary = entry["expected"] as Dictionary
	var best: int = -1
	var best_value: float = 0.0
	for uid: int in team_uids:
		if not expected.has(uid):
			continue
		var value: float = float(expected[uid])
		if best < 0 or value > best_value:
			best = uid
			best_value = value
	if best < 0:
		return 0.0
	return OddsMath.rounds_chance(_champion_win(model, entry, best, size, leader))


static func _champion_win(model: OddsModel, entry: Dictionary, champ_uid: int, size: int, leader: int) -> float:
	var rival: MercenaryData = entry["rival"] as MercenaryData
	if rival == null:
		return 1.0
	var key: String = "%d|%d|%d" % [champ_uid, size, leader]
	var cache: Dictionary = entry["win_cache"] as Dictionary
	if cache.has(key):
		return float(cache[key])
	var parts: Dictionary = entry["parts"] as Dictionary
	var mine: Dictionary = parts[champ_uid] as Dictionary
	var champ: MercenaryData = mine["merc"] as MercenaryData
	var defs: Array[Dictionary] = entry["defs"]
	var relevance: Array = (entry["def_relevance"] as Dictionary)[champ_uid]
	var solo: Array[MercenaryData] = [champ]
	var mods: Array = _apply_mods(model.contract, solo)
	var base: float = float(mine["base"])
	var total: float = 0.0
	for index: int in range(defs.size()):
		var net: float = _net(parts, champ_uid, size, leader, float(relevance[index]))
		var delta: float = OverallSuccess.scaled(base, net) - base
		OverallSuccess.apply_delta(champ, delta)
		total += CheckSystem.opposed_win_chance(champ, defs[index], rival, defs[index])
		OverallSuccess.revert_event_delta({champ: delta})
	_undo_mods(solo, mods)
	var w: float = total / float(defs.size()) if not defs.is_empty() else 0.0
	cache[key] = w
	return w


#The team's roller as CheckEventResolver picks one, carrying its Overall Success delta and the row boosts;
#forced, when on the team, rolls instead; bonus is carried timeline dice; means["mean"] gets the roller's mean successes.
static func _check_chance(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int,
		leader: int, forced: int = -1, bonus: int = 0, means: Dictionary = {}) -> float:
	var expected: Dictionary = entry["expected"] as Dictionary
	var best: float = 0.0
	var tied: Array[int] = []
	for uid: int in team_uids:
		if not expected.has(uid):
			continue
		var value: float = float(expected[uid])
		if tied.is_empty() or (value > best and not is_equal_approx(value, best)):
			best = value
			tied.clear()
			tied.append(uid)
		elif is_equal_approx(value, best):
			tied.append(uid)
	if tied.is_empty():
		return 0.0
	var roller: int = leader if leader >= 0 and tied.has(leader) else tied[0]
	if forced >= 0 and team_uids.has(forced) and expected.has(forced):
		roller = forced
	var key: String = "%d|%d|%d" % [roller, size, leader]
	if bonus != 0:
		key += "|%+d" % bonus
	var cache: Dictionary = entry["check_cache"] as Dictionary
	if not entry.has("mean_cache"):
		entry["mean_cache"] = {}
	var mean_cache: Dictionary = entry["mean_cache"] as Dictionary
	if cache.has(key):
		means["mean"] = float(mean_cache.get(key, 0.0))
		return float(cache[key])
	var parts: Dictionary = entry["parts"] as Dictionary
	var mine: Dictionary = parts[roller] as Dictionary
	var champ: MercenaryData = mine["merc"] as MercenaryData
	var relevance: Dictionary = entry["relevance"] as Dictionary
	var parsed: Dictionary = entry["parsed"] as Dictionary
	var def: Dictionary = entry["def"] as Dictionary
	if bonus != 0:
		def = def.duplicate(true)
		def["enhancements"] = maxi(bonus, 0)
		def["flaws"] = maxi(-bonus, 0)
	var solo: Array[MercenaryData] = [champ]
	var mods: Array = _apply_mods(model.contract, solo)
	var base: float = float(mine["base"])
	var net: float = _net(parts, roller, size, leader, float(relevance.get(roller, 0.0)))
	var delta_a: float = OverallSuccess.scaled(base, net) - base
	OverallSuccess.apply_delta(champ, delta_a)
	var boosts: Dictionary = ContractModifiers.apply_check_boosts(champ, parsed, base, delta_a)
	var full: Dictionary = CheckSystem.success_distribution(champ, def)
	var raw: float = CheckSystem.threshold_for(champ, def)
	var half: Dictionary = CheckSystem.success_distribution(champ,
		CheckMath.half_def(def, raw, float(full["threshold"])))
	var rival_pmf: Array[float] = entry["rival_pmf"]
	var p: float = OddsMath.check_chance(full, half, int(entry["retries"]), float(parsed.get("multiplier", 1.0)), rival_pmf)
	var mean: float = CheckSystem.expected_successes(champ, def)
	ContractModifiers.revert_check_boosts(boosts)
	OverallSuccess.revert_event_delta({champ: delta_a})
	_undo_mods(solo, mods)
	cache[key] = p
	mean_cache[key] = mean
	means["mean"] = mean
	return p


#The share of the drawn targets the team's mean speed catches (or escapes when the target chases).
static func _chase_chance(entry: Dictionary, team_uids: Array[int]) -> float:
	var speeds: Dictionary = entry["speeds"] as Dictionary
	if not team_uids.any(func(uid: int) -> bool: return speeds.has(uid)):
		return P_FLOOR
	var targets: Array[float] = entry["target_speeds"]
	if targets.is_empty():
		return 1.0 - P_FLOOR
	var team: float = _mean_of(speeds, team_uids, P_FLOOR)
	var mercs_chase: bool = bool(entry["mercs_chase"])
	var gap: float = float(entry["start_gap"])
	var wanted: String = ChaseResolver.RESULT_CAUGHT if mercs_chase else ChaseResolver.RESULT_ESCAPED
	var wins: int = 0
	for t: float in targets:
		var sim: Dictionary = ChaseResolver.simulate(gap, team if mercs_chase else t, t if mercs_chase else team)
		if String(sim["result"]) == wanted:
			wins += 1
	return clampf(float(wins) / float(targets.size()), P_FLOOR, 1.0 - P_FLOOR)


static func _event_entry(model: OddsModel, copies: Array[MercenaryData], parts: Dictionary, name: String,
		is_primary: bool) -> Dictionary:
	var entry: Dictionary = {"kind": OddsModel.KIND_MISSING, "name": name, "primary": is_primary, "parts": parts}
	var event: EventData = ContractLibrary.event(name) if name != "" else null
	if event == null:
		return entry
	entry["event"] = event
	entry["fail_ends"] = event.fail_ends_contract
	entry["relevance"] = {}
	if CheckStore.is_check_name(name):
		_check_entry(model, copies, entry, name)
	elif event.is_chase():
		_chase_entry(model, copies, entry, event)
	elif event.is_battle():
		entry["kind"] = OddsModel.KIND_BATTLE
		entry["enemy_power"] = _enemy_by_size(model, copies, event)
		entry["enemy_by_team"] = {}
	elif event.is_competition():
		entry["kind"] = OddsModel.KIND_COMPETITION
		var defs: Array[Dictionary] = competition_defs(event)
		entry["defs"] = defs
		entry["rival"] = _rival_champion(model, copies, defs)
		entry["expected"] = {}
		entry["def_relevance"] = {}
		entry["win_cache"] = {}
	else:
		entry["kind"] = OddsModel.KIND_FORMULA
		entry["eval"] = {}
	for merc: MercenaryData in copies:
		_entry_add_merc(model, entry, merc)
	return entry


#A Checks.tsv primary: each merc's expected successes under the row boosts, the rival's pool and the retries.
static func _check_entry(model: OddsModel, copies: Array[MercenaryData], entry: Dictionary, name: String) -> void:
	var parsed: Dictionary = CheckStore.parse(CheckStore.find(name))
	var area: Array[String] = ContractTerrain.area_knowledges(
		DataManager.locations.get(model.contract.location_a, null) as LocationData)
	var def: Dictionary = CheckMath.check_def(parsed, CheckMath.difficulty_points(model.contract), area)
	var rival: MercenaryData = null
	#One rolled rival per prepare; an RNG point like _rival_champion and the chase targets.
	if bool(parsed.get("opposed", false)):
		rival = CheckMath.make_rival(copies, model.contract, model.rng)
	var rival_pmf: Array[float] = []
	if rival != null:
		rival_pmf.assign(CheckSystem.success_distribution(rival, CheckMath.rival_def(parsed, area))["pmf"])
	var row_retry: int = int((parsed.get("consequence", {}) as Dictionary).get("retry", 0))
	var contract_cell: String = "" if model.contract.style == "timeline" else model.contract.consequence
	var contract_retry: int = int(CheckSheet.parse_consequence(contract_cell).get("retry", 0))
	entry["kind"] = OddsModel.KIND_CHECK
	entry["parsed"] = parsed
	entry["area"] = area
	entry["def"] = def
	entry["expected"] = {}
	entry["rival"] = rival
	entry["rival_pmf"] = rival_pmf
	entry["retries"] = absi(row_retry) + absi(contract_retry)
	entry["check_cache"] = {}


#A "Chase" primary: each merc's Speed plus Pace and the target side speeds, drawn once here for every chance().
static func _chase_entry(model: OddsModel, copies: Array[MercenaryData], entry: Dictionary, event: EventData) -> void:
	var contract: ContractData = model.contract
	var cell: String = model.event_config()
	var chasing: String = EventConfig.choice_value(event.event_name, "chasing", cell)
	entry["kind"] = OddsModel.KIND_CHASE
	entry["mode"] = EventConfig.choice_value(event.event_name, "chase", cell)
	entry["mercs_chase"] = chasing != "target"
	entry["speeds"] = {}
	entry["start_gap"] = ChaseResolver.DEFAULT_GAP
	var level: int = -1
	if contract.contract_level >= 1:
		var bounds: Array[float] = OpponentFormula.level_band_bounds(contract.difficulty)
		level = clampi(roundi(float(contract.contract_level) * bounds[1]), 1, OpponentGenerator.LEVEL_CAP)
	var party: Array[MercenaryData] = _slice(copies, model.max_team)
	var target_speeds: Array[float] = []
	for i: int in range(CHASE_SAMPLES):
		var req: OpponentRequest = ContractTarget.request(contract.target, party, contract)
		req.count = mini(req.count, model.max_team)
		if level >= 1 and req.fixed_level < 0 and req.level_min < 0 and req.level_max < 0:
			req.fixed_level = level
		target_speeds.append(ChaseResolver.side_speed(OpponentGenerator.generate(req, model.rng)))
	entry["target_speeds"] = target_speeds


#A timeline primary: one sub-entry per Completion step, priced by _timeline_chance; a broken cell stays missing.
static func _timeline_entry(model: OddsModel, copies: Array[MercenaryData], parts: Dictionary,
		contract: ContractData) -> Dictionary:
	var entry: Dictionary = {"kind": OddsModel.KIND_MISSING, "name": contract.assigned_primary_event,
		"primary": true, "parts": parts, "timeline": [], "steps": [], "timeline_cache": {}}
	if TimelineGrammar.error(contract.completion) != "":
		return entry
	var steps: Array = TimelineGrammar.parse(contract.completion)
	var known: Array[String] = []
	for item: Variant in steps:
		if (item as TimelineGrammar.Step).kind != "check":
			known = ContractLibrary.event_names()
			break
	var subs: Array[Dictionary] = []
	for item: Variant in steps:
		var step: TimelineGrammar.Step = item
		var sub: Dictionary
		if step.kind == "check":
			sub = _event_entry(model, copies, parts, CheckStore.PREFIX + step.name, false)
		elif known.has(step.name):
			model.step_config = step.cfg
			sub = _event_entry(model, copies, parts, step.name, false)
			model.step_config = ""
		else:
			sub = {"kind": OddsModel.KIND_MISSING, "name": step.name, "primary": false, "parts": parts}
		sub["id"] = step.id
		sub["fail"] = step.fail
		sub["if_id"] = step.if_id
		sub["if_outcome"] = step.if_outcome
		sub["role"] = step.role
		sub["chance"] = step.chance
		sub["cfg"] = step.cfg if step.kind != "check" else ""
		subs.append(sub)
	entry["kind"] = OddsModel.KIND_TIMELINE
	entry["timeline"] = steps
	entry["steps"] = subs
	return entry


#Each event step priced as an independent draw under its own Event Config (a mishap step succeeds unless it occurs
#and fails), each check step priced on its path by _walk; cached per team.
static func _timeline_chance(model: OddsModel, entry: Dictionary, team_uids: Array[int], size: int,
		leader: int, roles: Dictionary = {}) -> float:
	var sorted: Array[int] = team_uids.duplicate()
	sorted.sort()
	var forced_by_step: Array[int] = []
	for sub: Dictionary in entry["steps"]:
		forced_by_step.append(_role_roller(String(sub.get("role", "")), team_uids, leader, roles))
	var key: String = "%s|%d|%d|%s" % [str(sorted), size, leader, str(forced_by_step)]
	var cache: Dictionary = entry["timeline_cache"] as Dictionary
	if cache.has(key):
		return float(cache[key])
	var probs: Array[float] = []
	var steps: Array = entry["steps"] as Array
	for i: int in range(steps.size()):
		var sub: Dictionary = steps[i]
		if String(sub["kind"]) == OddsModel.KIND_CHECK:
			probs.append(-1.0)
			continue
		model.step_config = String(sub.get("cfg", ""))
		var p: float = _chance(model, sub, team_uids, size, leader, roles)
		if int(sub.get("chance", 0)) > 0 and String(sub["kind"]) != OddsModel.KIND_MISSING:
			var occurs: float = float(sub["chance"]) / 100.0
			p = (1.0 - occurs) + occurs * clampf(p, 0.0, 1.0)
		model.step_config = ""
		probs.append(clampf(p, 0.0, 1.0))
	var ctx: Dictionary = {"model": model, "subs": steps, "team": team_uids, "size": size, "leader": leader,
		"forced": forced_by_step}
	var result: float = clampf(_walk(entry["timeline"] as Array, probs, 0, {}, ctx), 0.0, 1.0)
	cache[key] = result
	return result


#A check step's chance with the dice its path carries; out["gain"] gets the dice its success adds: one roll's mean
#successes over the pass chance (mean / p, an approximation of the successes given a pass), capped as TimelineRunner
#caps a reward. Gains stay fractional, so a carry between two whole dice counts prices the check between them.
#Memoised in ctx by step and carry.
static func _path_check(ctx: Dictionary, index: int, carried: float, out: Dictionary) -> float:
	var memo: Dictionary = ctx.get_or_add("memo", {})
	var key: String = "%d|%.4f" % [index, carried]
	if not memo.has(key):
		var low: int = floori(carried)
		var frac: float = carried - low
		var lo: PackedFloat64Array = _bonus_check(ctx, index, low)
		var hi: PackedFloat64Array = _bonus_check(ctx, index, low + 1) if frac > 0.0 else lo
		var p: float = lerpf(lo[0], hi[0], frac)
		var mean: float = lerpf(lo[1], hi[1], frac)
		memo[key] = PackedFloat64Array([p, clampf(mean / p, 0.0, TimelineRunner.REWARD_CAP) if p > 0.0 else 0.0])
	var hit: PackedFloat64Array = memo[key]
	out["gain"] = hit[1]
	return hit[0]


#A check step's chance and mean successes with a whole number of carried dice.
static func _bonus_check(ctx: Dictionary, index: int, bonus: int) -> PackedFloat64Array:
	var means: Dictionary = {}
	var forced: Array[int] = ctx["forced"]
	var p: float = clampf(_check_chance(ctx["model"] as OddsModel, (ctx["subs"] as Array)[index] as Dictionary,
		ctx["team"] as Array[int], int(ctx["size"]), int(ctx["leader"]), forced[index], bonus, means), 0.0, 1.0)
	return PackedFloat64Array([p, float(means.get("mean", 0.0))])


#A role step's forced roller: the role's first holder on the team; else the leader; else -1 (best suited).
static func _role_roller(role: String, team_uids: Array[int], leader: int, roles: Dictionary) -> int:
	if role == "":
		return -1
	for uid: int in team_uids:
		if String(roles.get(uid, "")) == role:
			return uid
	return leader if leader >= 0 else -1


#The chance the last step ends in success, summed over every success and failure path the grammar lets run.
#A negative prob marks a check step priced on its path with the carried dice: the next check that runs spends
#carry_next, and a passed rewarding check adds its dice on the success branch only, as TimelineRunner does.
static func _walk(steps: Array, probs: Array[float], index: int, ended: Dictionary, ctx: Dictionary = {},
		carry_next: float = 0.0, carry_forward: float = 0.0) -> float:
	if index >= steps.size():
		var last: TimelineGrammar.Step = steps[TimelineGrammar.last_index(steps)]
		return 1.0 if String(ended.get(last.id, "")) == "success" else 0.0
	if not TimelineGrammar.runs(steps, index, ended):
		return _walk(steps, probs, index + 1, ended, ctx, carry_next, carry_forward)
	var step: TimelineGrammar.Step = steps[index]
	var p: float = probs[index]
	var won_next: float = carry_next
	var won_forward: float = carry_forward
	var lost_next: float = carry_next
	if p < 0.0:
		var out: Dictionary = {}
		p = _path_check(ctx, index, carry_next + carry_forward, out)
		won_next = 0.0
		lost_next = 0.0
		if step.reward == "next":
			won_next = float(out["gain"])
		elif step.reward != "":
			won_forward += float(out["gain"])
	var total: float = 0.0
	if p > 0.0:
		var won: Dictionary = ended.duplicate()
		won[step.id] = "success"
		total += p * _walk(steps, probs, index + 1, won, ctx, won_next, won_forward)
	if p < 1.0:
		var lost: Dictionary = ended.duplicate()
		lost[step.id] = "failure"
		total += (1.0 - p) * _walk(steps, probs, index + 1, lost, ctx, lost_next, carry_forward)
	return total


#With a contract level the count formula reads only the party size, so any party of that size gives the power.
static func _enemy_by_size(model: OddsModel, copies: Array[MercenaryData], event: EventData) -> Dictionary:
	var out: Dictionary = {}
	if model.contract.contract_level < 1:
		return out
	for size: int in range(1, model.max_team + 1):
		out[size] = _enemy_power(model, _slice(copies, size), event)
	return out


#The enemy's total power against this party; the count formula reads the pinned band centre.
static func _enemy_power(model: OddsModel, party: Array[MercenaryData], event: EventData) -> float:
	var contract: ContractData = model.contract
	var centre: float = OpponentFormula.level_band_bounds(contract.difficulty)[1]
	var each: float = enemy_unit_for(model, party, event)
	var req := OpponentRequest.new()
	req.party.assign(party)
	req.difficulty = contract.difficulty
	req.contract_level = contract.contract_level
	var ctx: Dictionary = OpponentGenerator.context(req)
	ctx[OpponentFormula.LEVEL_BAND_TOKEN] = centre
	var factor: float = EventConfig.counter_factor(event.event_name, model.event_config())
	if not is_nan(factor):
		ctx["difficulty_factor"] = factor
	return _count(event.enemy_counter, ctx, model.rng) * each


#One enemy's power is the mean over opponents generated on an rng seeded from the key, so every session agrees.
#Slay the Monster levels follow the party, so its key also holds the party level total and size.
static func enemy_unit_for(model: OddsModel, party: Array[MercenaryData], event: EventData) -> float:
	var contract: ContractData = model.contract
	var key: String = "%s|%s|%d|%.2f" % [event.event_name, model.event_config(), contract.contract_level,
		contract.difficulty]
	if event.event_name == EnemyTeamBuilder.MONSTER_EVENT:
		key += "|%d|%d" % [_level_total(party), party.size()]
	if _unit_cache.has(key):
		return float(_unit_cache[key])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var samples: Array[MercenaryData] = enemy_unit_samples(model, party, event, rng)
	var mean: float
	if samples.is_empty():
		var peak: float = OpponentFormula.level_band_bounds(contract.difficulty)[1]
		var level_hint: int = clampi(roundi(float(contract.contract_level) * peak), 1, OpponentGenerator.LEVEL_CAP)
		mean = pow(float(level_hint) + 1.0, 1.5)
	else:
		var total: float = 0.0
		Rng.push(rng)
		for opponent: MercenaryData in samples:
			total += battle_power(opponent)
		Rng.pop()
		mean = total / float(samples.size())
	_unit_cache[key] = mean
	return mean


#The battle's own request and count per call, levels rolled the battle way, until ENEMY_SAMPLES opponents are in.
static func enemy_unit_samples(model: OddsModel, party: Array[MercenaryData], event: EventData,
		rng: RandomNumberGenerator) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	var saved: Dictionary = _clear_generation_memory()
	for i: int in range(ENEMY_SAMPLES):
		if out.size() >= ENEMY_SAMPLES:
			break
		var req: OpponentRequest = EnemyTeamBuilder.request_for(event, party, model.contract, model.contract.difficulty,
			model.event_config(), 0, DataManager.locations.get(model.contract.location_a, null) as LocationData)
		req.tag = "Odds"
		Rng.push(rng)
		var count: int = OpponentFormula.eval_count(req.count_formula, OpponentGenerator.context(req), req.tag)
		Rng.pop()
		req.count = maxi(1, count)
		var opponents: Array[MercenaryData] = _proxies(req, rng)
		if opponents.is_empty():
			break
		out.append_array(opponents)
	_restore_generation_memory(saved)
	return out


#Merc proxies for the request. When a Monsters.tsv kind matches and the stars set the level, each proxy takes the
#level and the Defend Reduction its monster would have and carries the monster marker with the kind's level dice
#shift, so the odds price the hunted group and its level dice as the battle builds it.
#Pain checks need no change: battle_power has no pain term.
static func _proxies(req: OpponentRequest, rng: RandomNumberGenerator) -> Array[MercenaryData]:
	Rng.push(rng)
	var def: MonsterDef = OpponentGenerator.pick_monster_def(req)
	Rng.pop()
	if def == null or not OpponentGenerator.uses_star_levels(req):
		return OpponentGenerator.generate(req, rng)
	var out: Array[MercenaryData] = []
	var levels: Array[int] = OpponentGenerator.star_levels(req, def, req.count)
	req.count = 1
	for level: int in levels:
		req.fixed_level = level
		for proxy: MercenaryData in OpponentGenerator.generate(req, rng):
			_defend_as_monster(proxy, req.difficulty)
			proxy.set_meta(MONSTER_MARK, def.level_dice_shift)
			out.append(proxy)
	return out


#Shifts a proxy's Defend Reduction from the merc rule to the monster rule at the stars; the monster rule at 5 stars
#equals the merc rule, so the shift is the gap between the two star counts. Dodge dice above the star cap come off.
static func _defend_as_monster(proxy: MercenaryData, difficulty: float) -> void:
	var size: float = float(proxy.max_stats.get("size", 0))
	var cap: int = MonsterStats.defend_reduction(size, difficulty)
	var shift: int = cap - MonsterStats.defend_reduction(size, 5.0)
	if shift != 0:
		StatCalculator.add_flat(proxy, "defend_reduction", float(shift))
		StatCalculator.refresh(proxy)
	var excess: int = int(proxy.stats.get("dodge_reduction", 0)) - cap
	if excess > 0:
		StatCalculator.add_flat(proxy, "dodge_reduction", -float(excess))
		StatCalculator.refresh(proxy)


#Rolled fields start from empty name and rolling penalty memory, so the campaign's history never moves the odds.
static func _clear_generation_memory() -> Dictionary:
	var saved: Dictionary = {"names": NameGenerator.take_recent(), "rolls": RollingPenalties.snapshot()}
	RollingPenalties.clear_all()
	return saved


static func _restore_generation_memory(saved: Dictionary) -> void:
	NameGenerator.put_recent(saved["names"])
	RollingPenalties.restore(saved["rolls"])


static func _level_total(party: Array[MercenaryData]) -> int:
	var total: int = 0
	for merc: MercenaryData in party:
		if merc != null:
			total += int(merc.stats.get("level", 0))
	return total


static func clear_unit_cache() -> void:
	_unit_cache.clear()


#A counter holding a dice term is averaged, so one draw never decides the estimate.
static func _count(formula: String, ctx: Dictionary, rng: RandomNumberGenerator) -> float:
	Rng.push(rng)
	var total: float = 0.0
	var samples: int = DICE_SAMPLES if formula.contains("randf(") else 1
	for i: int in range(samples):
		total += float(OpponentFormula.eval_count(formula, ctx, "Odds"))
	Rng.pop()
	return total / float(samples)


#The checks a competition really plays: the secondary rows, with the primary's knowledges added.
static func competition_defs(event: EventData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind: String in CompetitionResolver.CHECK_KINDS:
		var row: EventData = ContractLibrary.event(CompetitionResolver.ROW_PREFIX + kind)
		if row == null:
			continue
		out.append(CompetitionResolver.check_def_for(row,
			CompetitionResolver.merged_knowledges(event, row)))
	if out.is_empty():
		out.append(CompetitionResolver.check_def_for(event, event.knowledges))
	return out


static func _mean_expected(merc: MercenaryData, defs: Array[Dictionary]) -> float:
	if defs.is_empty():
		return 0.0
	var total: float = 0.0
	for check_def: Dictionary in defs:
		total += CheckSystem.expected_successes(merc, check_def)
	return total / float(defs.size())


#One rolled rival team, kept only for its best merc; one of the estimator's three RNG points.
static func _rival_champion(model: OddsModel, copies: Array[MercenaryData],
		defs: Array[Dictionary]) -> MercenaryData:
	var req: OpponentRequest = CompetitionResolver.rival_request(copies, model.contract.difficulty,
			model.contract.contract_level, "Odds")
	var best: MercenaryData = null
	var best_score: float = -INF
	for rival: MercenaryData in OpponentGenerator.generate(req, model.rng):
		var score: float = _mean_expected(rival, defs)
		if score > best_score:
			best = rival
			best_score = score
	return best


static func _slice(copies: Array[MercenaryData], size: int) -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	for index: int in range(mini(size, copies.size())):
		out.append(copies[index])
	return out
