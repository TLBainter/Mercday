class_name CheckEventResolver
extends RefCounted

#Resolves a "check:" primary event from its Checks.tsv row: roller, boosts, rival, retries, consequences and Time.


static func resolve(event: EventData, contract_run: ContractRun, role: String = "") -> Dictionary:
	var out: Dictionary = EventRunner.outcome(event)
	var bare: String = CheckStore.bare_name(event.event_name)
	var consequences: Array[String] = []
	out["check"] = bare
	out["roller"] = -1
	out["successes"] = 0
	out["needed"] = 0
	out["attempts"] = 0
	out["rival_successes"] = -1
	out["critical"] = false
	out["opposed"] = false
	out["consequences"] = consequences
	out["minutes"] = 0
	out["carry"] = 0
	var parsed: Dictionary = CheckStore.parse(CheckStore.find(event.event_name))
	if parsed.is_empty():
		contract_run.emit("CHECK MISSING: %s" % bare)
		return out
	var team: Array[MercenaryData] = contract_run.living_team()
	if team.is_empty():
		contract_run.emit("CHECK: no merc can attempt %s" % bare)
		contract_run.add_event_mark(bare)
		return out
	var multiplier: float = float(parsed["multiplier"])
	var minutes: int = int(parsed["minutes"])
	var points: float = CheckMath.difficulty_points(contract_run.contract)
	var area: Array[String] = ContractTerrain.area_knowledges(contract_run.location)
	var def: Dictionary = CheckMath.check_def(parsed, points, area)
	var carry: int = contract_run.carry_bonus()
	def["enhancements"] = maxi(carry, 0)
	def["flaws"] = maxi(-carry, 0)
	contract_run.consume_next()
	out["carry"] = carry
	if carry != 0:
		contract_run.emit("CARRIED DICE: %+d" % carry)
	var leader: MercenaryData = contract_run.leader()
	var roller: MercenaryData = _pick_roller(contract_run, team, role, bare, parsed, leader, points, area)
	contract_run.emit("CHECK: %s roller %s (attributes %s, multiplier %.1f, time %d min)" % [
		bare, roller.merc_name, ", ".join(PackedStringArray(parsed["attributes"])), multiplier, minutes])
	var stars: float = contract_run.contract.difficulty if contract_run.contract != null else 0.0
	contract_run.emit("CHECK DIFFICULTY: %.1f stars %+.1f points" % [stars, points])
	if not area.is_empty():
		contract_run.emit("CHECK AREA KNOWLEDGES: %s" % ", ".join(PackedStringArray(area)))
	var unsavory: int = CheckStore.effective_unsavory(parsed, contract_run.contract, contract_run.step_unsavory)
	if unsavory > 0:
		contract_run.emit("CHECK UNSAVORY: %d%%" % unsavory)

	var info: Dictionary = OverallSuccess.for_merc(contract_run.contract, team, roller, event, leader, area)
	var base0: float = float(info["base"])
	var delta_a: float = float(info["delta"])
	OverallSuccess.apply_delta(roller, delta_a)
	contract_run.emit(OverallSuccess.describe(roller, info))
	var record: Dictionary = ContractModifiers.apply_check_boosts(roller, parsed, base0, delta_a)
	contract_run.emit_all(record["lines"])

	var needed: int = _roll_rival(contract_run, team, parsed, area, roller, multiplier, out)
	var contract_cell: String = ""
	if contract_run.contract != null and contract_run.contract.style != "timeline":
		contract_cell = contract_run.contract.consequence
	var contract_cc: Dictionary = CheckSheet.parse_consequence(contract_cell)
	var row_cc: Dictionary = parsed["consequence"]
	var retries: int = absi(int(row_cc.get("retry", 0))) + absi(int(contract_cc.get("retry", 0)))
	var rolled: Dictionary = _roll_with_retries(contract_run, roller, def, needed, retries)
	var roll: Dictionary = rolled["roll"]
	var attempts: int = int(rolled["attempts"])
	var passed: bool = bool(rolled["passed"])

	contract_run.emit_all(ContractModifiers.revert_check_boosts(record))
	OverallSuccess.revert_event_delta({roller: delta_a})

	if not passed:
		fire_consequences(contract_run, roller, row_cc, "CHECK CONSEQUENCE:", consequences,
			parsed.get("consequence_scopes", {}))
		fire_consequences(contract_run, roller, contract_cc, "CONTRACT CONSEQUENCE:", consequences,
			CheckSheet.parse_consequence_scopes(contract_cell))

	out["success"] = passed
	out["winner"] = roller.merc_uid
	out["roller"] = roller.merc_uid
	out["successes"] = int(roll["successes"])
	out["needed"] = needed
	out["critical"] = bool(roll.get("critical", false))
	out["opposed"] = int(out["rival_successes"]) >= 0
	out["attempts"] = attempts
	out["rounds"] = attempts
	out["minutes"] = minutes * attempts
	contract_run.add_event_mark(bare)
	contract_run.emit("CHECK RESULT: %s %s after %d attempt(s), %d minutes" % [
		bare, "SUCCESS" if passed else "FAILED", attempts, minutes * attempts])
	return out


#The best suited of the living role holders; with none the leader rolls, else the best suited of the team.
static func _pick_roller(contract_run: ContractRun, team: Array[MercenaryData], role: String, bare: String,
		parsed: Dictionary, leader: MercenaryData, points: float, area: Array[String]) -> MercenaryData:
	var pool: Array[MercenaryData] = team
	if role != "":
		var held: Array[MercenaryData] = contract_run.holders(role)
		if not held.is_empty():
			pool = held
		elif leader != null:
			var head: Array[MercenaryData] = [leader]
			pool = head
			contract_run.emit("CHECK: no living %s for %s, leader rolls" % [role, bare])
		else:
			contract_run.emit("CHECK: no living %s for %s, best suited rolls" % [role, bare])
	return CheckMath.rank_roller(pool, parsed, leader, points, area)


#The successes the roller needs; an opposed row with a rival scales the rival's roll instead of the base count.
static func _roll_rival(contract_run: ContractRun, team: Array[MercenaryData], parsed: Dictionary,
		area: Array[String], roller: MercenaryData, multiplier: float, out: Dictionary) -> int:
	var needed: int = CheckMath.needed(multiplier)
	if not bool(parsed["opposed"]):
		return needed
	var rival: MercenaryData = CheckMath.make_rival(team, contract_run.contract)
	if rival == null:
		contract_run.emit("CHECK RIVAL: none")
		return needed
	contract_run.emit("CHECK RIVAL DEF: %s" % CheckStore.rival_name(parsed))
	var rival_roll: Dictionary = CheckSystem.make_check(rival, CheckMath.rival_def(parsed, area))
	var rival_successes: int = int(rival_roll["successes"])
	out["rival_successes"] = rival_successes
	needed = CheckMath.opposed_needed(rival_successes, multiplier)
	contract_run.emit("CHECK RIVAL: %s rolls %d successes; %s needs %d" % [
		rival.merc_name, rival_successes, roller.merc_name, needed])
	return needed


#The first roll, then up to retries rolls on the half def until one passes; returns {roll, attempts, passed}.
static func _roll_with_retries(contract_run: ContractRun, roller: MercenaryData, def: Dictionary, needed: int,
		retries: int) -> Dictionary:
	var raw: float = CheckSystem.threshold_for(roller, def)
	var first: Dictionary = CheckSystem.make_check(roller, def)
	var roll: Dictionary = first
	var attempts: int = 1
	var passed: bool = _passes(roll, needed)
	contract_run.emit("CHECK ROLL 1: %s %s %s" % [roller.merc_name, roll["stat_used"], _roll_text(roll, needed, passed)])
	if not passed and retries > 0:
		var half: Dictionary = CheckMath.half_def(def, raw, float(first["threshold"]))
		var i: int = 0
		while not passed and i < retries:
			i += 1
			roll = CheckSystem.make_check(roller, half)
			attempts += 1
			passed = _passes(roll, needed)
			contract_run.emit("CHECK RETRY %d/%d: %s %s" % [i, retries, roller.merc_name,
				_roll_text(roll, needed, passed)])
	return {"roll": roll, "attempts": attempts, "passed": passed}


#A critical auto-passes whatever the count.
static func _passes(roll: Dictionary, needed: int) -> bool:
	return int(roll["successes"]) >= needed or bool(roll.get("critical", false))


static func _roll_text(roll: Dictionary, needed: int, passed: bool) -> String:
	return "%d/%d successes, threshold %.1f%s -> %s" % [int(roll["successes"]), needed, float(roll["threshold"]),
		" CRITICAL" if bool(roll.get("critical", false)) else "", "PASS" if passed else "FAIL"]


#One consequence set in CONSEQUENCE_KINDS order; retry is spent by the caller. An hp, ep or mp kind scoped "all" in
#scopes drains every living merc, else the roller; a null roller skips the unscoped ones.
static func fire_consequences(contract_run: ContractRun, roller: MercenaryData, values: Dictionary, prefix: String,
		into: Array[String], scopes: Dictionary = {}) -> void:
	for kind: String in CheckSheet.CONSEQUENCE_KINDS:
		var n: int = int(values.get(kind, 0))
		if kind == "retry" or n == 0:
			continue
		var to_all: bool = String(scopes.get(kind, "")) == "all" and MercenaryData.POOL_KEYS.has(kind)
		if roller == null and not to_all and kind != "guild" and kind != "flaws":
			continue
		var lines: Array[String] = []
		if kind == "flaws":
			contract_run.add_carry("forward", -n)
			lines.append("%s +%d flaws going forward" % [prefix, n])
		elif kind == "guild":
			var living: Array[MercenaryData] = contract_run.living_team()
			lines.append("%s guild opinion %d for %d mercs" % [prefix, n, living.size()])
			for merc: MercenaryData in living:
				var old: int = merc.guild_opinion
				var now: int = SalarySystem.adjust_opinion(merc, n)
				lines.append("%s %s guild opinion %d -> %d" % [prefix, merc.merc_name, old, now])
		elif to_all:
			lines.append("%s %s %d all mercs" % [prefix, kind, n])
			for merc: MercenaryData in contract_run.living_team():
				lines.append("%s %s" % [prefix, _drain(merc, kind, n)])
		elif MercenaryData.POOL_KEYS.has(kind):
			lines.append("%s %s" % [prefix, _drain(roller, kind, n)])
		for line: String in lines:
			contract_run.emit(line)
			into.append(line)


#Takes a tenth of the maximum per point (at least 1); HP stops at 1, EP and MP at 0. kind is one of POOL_KEYS.
static func _drain(merc: MercenaryData, kind: String, n: int) -> String:
	var label: String = kind.to_upper()
	var p: int = MercenaryData.POOL_KEYS.find(kind)
	var maximum: int = int(merc.stats.get(MercenaryData.POOL_MAX_STATS[p], 0))
	if maximum <= 0:
		return "%s %s none (no maximum)" % [merc.merc_name, label]
	var loss: int = maxi(1, ceili(maximum * absi(n) / 10.0))
	var floor_value: int = 1 if kind == "hp" else 0
	var old: int = int(merc.pools()[p])
	var now: int = maxi(mini(floor_value, old), old - loss)
	match kind:
		"hp":
			merc.current_hp = now
		"ep":
			merc.current_ep = now
		"mp":
			merc.current_mp = now
	return "%s loses %d %s (%d -> %d)" % [merc.merc_name, loss, label, old, now]
