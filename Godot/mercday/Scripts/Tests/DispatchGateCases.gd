class_name DispatchGateCases
#The per-merc dispatch gate: the dispatch:min_odds trait rule, its exemptions, the optimizer skip and the refused send.

const RULE_PERCENT: int = 81
const RULE_TOKEN: String = "dispatch:min_odds:81"
const TRAIT_NAME: String = "Gate Test Trait"
const LOW_UID: int = 1
const HIGH_UID: int = 2
const LOW_P: float = 0.6
const HIGH_P: float = 0.8


static func run(res: Dictionary) -> void:
	_case_threshold(res)
	_case_no_trait(res)
	_case_local(res)
	_case_optimizer(res)


static func _merc(uid: int, dsl: String) -> MercenaryData:
	var merc: MercenaryData = MercenaryData.new()
	merc.merc_uid = uid
	merc.merc_name = "Gate Merc %d" % uid
	TraitDSL.apply_dsl_to_merc(merc, dsl, TRAIT_NAME)
	return merc


static func _contract(local: bool) -> ContractData:
	var contract: ContractData = ContractData.new()
	contract.local = local
	return contract


static func _case_threshold(res: Dictionary) -> void:
	var merc: MercenaryData = _merc(HIGH_UID, RULE_TOKEN)
	var team: Array = [merc]
	var contract: ContractData = _contract(false)
	var under: Array[Dictionary] = DispatchGate.for_odds(contract, RULE_PERCENT - 1, team)
	var at: Array[Dictionary] = DispatchGate.for_odds(contract, RULE_PERCENT, team)
	var want: String = "%s refuses: odds under %d%%" % [merc.merc_name, RULE_PERCENT]
	TestFixtures.check(res, "gate: 80% refuses, 81% sends",
		under.size() == 1 and int(under[0]["uid"]) == HIGH_UID and String(under[0]["reason"]) == want and at.is_empty(),
		"under %s at %s" % [str(under), str(at)])


static func _case_no_trait(res: Dictionary) -> void:
	var merc: MercenaryData = _merc(LOW_UID, "")
	var team: Array = [merc]
	var found: Array[Dictionary] = DispatchGate.for_odds(_contract(false), 1, team)
	TestFixtures.check(res, "gate: no trait, no refusal", merc.dispatch_min_odds == 0 and found.is_empty(),
		"rule %d refusals %s" % [merc.dispatch_min_odds, str(found)])


static func _case_local(res: Dictionary) -> void:
	var team: Array = [_merc(HIGH_UID, RULE_TOKEN)]
	var local: Array[Dictionary] = DispatchGate.for_odds(_contract(true), 1, team)
	var far: Array[Dictionary] = DispatchGate.for_odds(_contract(false), 1, team)
	TestFixtures.check(res, "gate: Local contracts are exempt", local.is_empty() and far.size() == 1,
		"local %s far %s" % [str(local), str(far)])


#Two candidates for one slot: the stronger one carries the rule and the team odds fall under it, so the optimizer
#returns the weaker one; with the rule lifted it returns the stronger one.
static func _case_optimizer(res: Dictionary) -> void:
	var mercs: Dictionary = {LOW_UID: _merc(LOW_UID, ""), HIGH_UID: _merc(HIGH_UID, RULE_TOKEN)}
	var contract: ContractData = _contract(false)
	var refused: Dictionary = DispatchLogic.optimize_plan(_request(contract, mercs))
	(mercs[HIGH_UID] as MercenaryData).dispatch_min_odds = 0
	var free: Dictionary = DispatchLogic.optimize_plan(_request(contract, mercs))
	var picked: Array[int] = refused.get("team", [] as Array[int])
	var open: Array[int] = free.get("team", [] as Array[int])
	TestFixtures.check(res, "gate: the optimizer returns no team with a refusing member",
		picked.size() == 1 and picked[0] == LOW_UID and open.size() == 1 and open[0] == HIGH_UID,
		"refused %s free %s" % [str(picked), str(open)])


static func _request(contract: ContractData, mercs: Dictionary) -> Dictionary:
	var uids: Array[int] = [LOW_UID, HIGH_UID]
	var chance_fn: Callable = func(members: Array[int], _leader_uid: int) -> float:
		return HIGH_P if members.has(HIGH_UID) else LOW_P
	var odds_fn: Callable = func(members: Array[int], leader_uid: int) -> int:
		return roundi(float(chance_fn.call(members, leader_uid)) * 100.0)
	var merc_of: Callable = func(uid: int) -> MercenaryData:
		return mercs.get(uid) as MercenaryData
	return {
		"uids": uids,
		"lo": 1,
		"cap": 1,
		"seed": 0,
		"chance_fn": chance_fn,
		"mode_fn": func(_members: Array[int]) -> Dictionary:
			return {"mode": Reachability.FOOT, "cost": 0},
		"features_fn": func(_uid: int) -> int:
			return 0,
		"solo_fn": func(_uid: int) -> float:
			return 0.0,
		"name_fn": func(uid: int) -> String:
			return str(uid),
		"refuse_fn": DispatchLogic.refuse_fn(contract, odds_fn, merc_of),
	}


#A posting off the Local list: a team whose merc carries the rule is refused under it with no money moved and no merc
#taken, and sent at it.
static func run_state(res: Dictionary, state: Variant, entry: BoardEntry, uids: Array[int], cost: int) -> void:
	entry.contract = entry.contract.duplicate() as ContractData
	entry.contract.local = false
	var merc: MercenaryData = state.merc_by_uid(uids[0])
	TraitDSL.apply_dsl_to_merc(merc, RULE_TOKEN, TRAIT_NAME)
	var low: ActiveRun = _run(uids, cost, RULE_PERCENT - 1)
	var before: int = int(state.bank_notes)
	var refused: bool = not state.dispatch(entry.id, low)
	var busy: Array[int] = state.busy_uids()
	TestFixtures.check(res, "gate: a refusal moves no money",
		refused and int(state.bank_notes) == before and entry.is_open() and not busy.has(uids[0])
		and not (state.active_contracts as Dictionary).has(entry.id),
		"refused %s bank %d was %d open %s busy %s onboarding %s" % [refused, int(state.bank_notes), before,
		entry.is_open(), str(busy), Onboarding.active()])
	var sent: bool = state.dispatch(entry.id, _run(uids, cost, RULE_PERCENT))
	TestFixtures.check(res, "gate: a team at the rule's odds is sent", sent, "sent %s" % sent)
	merc.dispatch_min_odds = 0


static func _run(uids: Array[int], cost: int, odds: int) -> ActiveRun:
	var out: ActiveRun = ActiveRun.new()
	out.travel_mode = Reachability.FOOT
	out.travel_cost = cost
	out.odds = odds
	for uid: int in uids:
		var member: TeamMember = TeamMember.new()
		member.merc_uid = uid
		out.team.append(member)
	return out
