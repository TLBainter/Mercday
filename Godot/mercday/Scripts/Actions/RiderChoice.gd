class_name RiderChoice

#Whether a creature trades half its hit for the row's trade riders against one target.
#A rider that cannot land is never traded for; one that can is traded when its worth covers the halved hit.

const MIN_AMOUNT: int = 2


static func wants(merc: Battler, action: EffectAction, target: Battler, amount: int, state: BattleState) -> bool:
	if not can_trade(merc, action, target, amount, state):
		if action != null and target != null and EffectExecutor.has_trade(action):
			var why: String = "low_amount" if amount < MIN_AMOUNT else ("no_room" if not action.pushes.is_empty() else "immune")
			_log_trade(merc, action, target, 0, 0, 0.0, false, why)
		return false
	var gain: float = CreatureValue.trade_gain(merc, action, target, amount, state)
	var t: Dictionary = CreatureValue.last_trade
	var take: bool = gain >= -CreatureValue.TRADE_EPS
	var reason: String = "gain"
	if not take:
		reason = "no_injury" if bool(t.get("no_injury", false)) else ("kill" if float(t.get("kill_lost", 0.0)) > 0.0 else "gain")
	_log_trade(merc, action, target, int(t.get("full", 0)), int(t.get("half", 0)), gain, take, reason)
	return take


static func _log_trade(merc: Battler, action: EffectAction, target: Battler, full: int, half: int, gain: float,
		take: bool, reason: String) -> void:
	EncounterLogger.log_verbose("DECISION [%s] TRADE %s -> %s: full=%d half=%d gain=%.2f -> %s (%s)" % [merc.merc_name,
		action.action_name, target.merc_name, full, half, gain, "trade" if take else "full", reason])


#The hard gates: amount, a standing target and at least one rider that can land.
static func can_trade(merc: Battler, action: EffectAction, target: Battler, amount: int, state: BattleState) -> bool:
	if action == null or target == null or amount < MIN_AMOUNT or target.is_dead or target.current_hp <= 0:
		return false
	if ConstStates.has_state(target, ConstStates.DYING):
		return false
	for spec: Dictionary in action.inflicts:
		if String(spec.get("on", "")) == "trade" and state_rider_ok(merc, target, String(spec.get("state", ""))):
			return true
	for spec: Dictionary in action.pushes:
		if String(spec.get("on", "")) == "trade" and push_rider_ok(merc, target, spec, state):
			return true
	return false


static func state_rider_ok(merc: Battler, target: Battler, state_name: String) -> bool:
	if state_name == "" or ConstStates.has_state(target, state_name):
		return false
	if CombatApplicator.known_immune(merc, target, state_name, "trade"):
		return false
	return state_name != ConstStates.GRAPPLED or SpecialActionSystem.grapple_size_ok(merc, target)


static func push_rider_ok(merc: Battler, target: Battler, spec: Dictionary, state: BattleState) -> bool:
	var paces: int = push_paces(merc, target, spec)
	if paces < 1:
		return false
	return int(ShoveResolver.preview_push(merc, target, paces, state)["paces"]) >= 1


#Paces a push spec moves the target: the Size difference or the fixed count.
static func push_paces(merc: Battler, target: Battler, spec: Dictionary) -> int:
	if bool(spec.get("size_diff", false)):
		return int(merc.stats.get("size", 1)) - int(target.stats.get("size", 1))
	return int(spec.get("paces", 0))
