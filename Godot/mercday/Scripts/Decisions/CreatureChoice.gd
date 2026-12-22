class_name CreatureChoice

#Picks among a creature's passing rows of one priority by value, sheet order or a fixed ladder.

static var mode: String = "value"
#{"merc", "action", "aim"} of the last area or dive row the value mode chose; AutoBattle takes it when the row runs.
static var chosen_aim: Dictionary = {}

const LADDER: Array[String] = ["Rampage", "Shapeshift", "Dive Bomb", "Breath Weapon (Elemental)",
	"Breath Weapon (Esoteric)", "Noxious Cloud", "Dark Cloud", "Charge", "Multistrike", "Tail Whip", "Bite",
	"Grasp", "Pulverize", "Brute Force", "Slash", "Gnash", "Crush", "Chuck", "Monster Attack"]


#{"action", "target"} for the chosen row, or {} to fall through to the move rows. weigh_advance false keeps a ranged
#pick even when an advance scores higher.
static func pick(merc: Battler, rows: Array, snap: Dictionary, state: BattleState, weigh_advance: bool = true) -> Dictionary:
	CreatureValue.clear_cache()
	chosen_aim = {}
	if rows.is_empty():
		return {}
	var sorted_rows: Array = rows.duplicate()
	sorted_rows.sort_custom(func(a: ActionData, b: ActionData) -> bool: return a.sheet_index < b.sheet_index)
	if mode == "sheet":
		return {"action": sorted_rows[0], "target": null}
	if mode == "ladder":
		for name: String in LADDER:
			for r: ActionData in sorted_rows:
				if r.action_name == name:
					return {"action": r, "target": null}
		return {"action": sorted_rows[0], "target": null}
	var parts: Array[String] = []
	var best: Dictionary = {}
	var best_value: float = 0.0
	var best_cost: float = 0.0
	var best_gain: float = 0.0
	var any_melee: bool = false
	for r: ActionData in sorted_rows:
		var v: Dictionary = CreatureValue.row_value(merc, r, state, snap)
		var value: float = float(v["value"])
		var gain: float = float(v.get("gain", value))
		var cost: float = CreatureValue.pool_cost(merc, r)
		parts.append("%s=%.2f" % [r.action_name, value])
		_log_target(merc, r, v)
		if value <= CreatureValue.MIN_VALUE:
			continue
		if r is MultiAction or r.charge or CreatureValue.is_melee(r):
			any_melee = true
		if best.is_empty() or _beats(value, gain, cost, best_value, best_gain, best_cost):
			best = {"action": r, "target": v["target"], "aim": v["aim"] if v["aim"] is Dictionary else {}}
			best_value = value
			best_cost = cost
			best_gain = gain
	var result: String = "none" if best.is_empty() else String((best["action"] as ActionData).action_name)
	if not best.is_empty() and not any_melee and weigh_advance:
		var adv: float = CreatureValue.advance_value(merc, state, state.spendable_ap(merc))
		if adv > best_value:
			best = {}
			result = "advance"
	if not best.is_empty() and not (best["aim"] as Dictionary).is_empty():
		chosen_aim = {"merc": merc, "action": best["action"], "aim": best["aim"]}
	if rows.size() >= 2 or result == "advance" or result == "none":
		EncounterLogger.log_verbose("DECISION [%s] CHOICE: %s -> %s (mode %s)" % [merc.merc_name,
			" | ".join(parts), result, mode])
	return best


#True when a row beats the best so far: higher value; at a tie on the in-reach floor more raw gain, then less pool cost.
static func _beats(value: float, gain: float, cost: float, best_value: float, best_gain: float, best_cost: float) -> bool:
	var eps: float = CreatureValue.TRADE_EPS
	if absf(value - best_value) > eps:
		return value > best_value
	if absf(value - CreatureValue.IN_REACH_FLOOR) <= eps and absf(gain - best_gain) > eps:
		return gain > best_gain
	return cost < best_cost


static func _log_target(merc: Battler, r: ActionData, v: Dictionary) -> void:
	if v["target"] == null:
		return
	EncounterLogger.log_verbose("DECISION [%s] TARGET %s: %s=%.2f -> %s" % [merc.merc_name, r.action_name,
		(v["target"] as Battler).merc_name, float(v["value"]), (v["target"] as Battler).merc_name])


#The aim chosen for merc's row, or {}; the stored aim is cleared either way.
static func take_aim(merc: Battler, action: ActionData) -> Dictionary:
	var got: Dictionary = chosen_aim
	chosen_aim = {}
	if got.is_empty() or got["merc"] != merc or got["action"] != action:
		return {}
	return got["aim"]


#True when a Monster holds an effect row with a non-empty plan now.
static func has_far_option(merc: Battler, state: BattleState) -> bool:
	if not (merc is Monster) or merc.action_set == null:
		return false
	for a: Variant in merc.action_set.actions:
		if a is EffectAction and not (a as EffectAction).is_reactive:
			var plan: Dictionary = TargetSpec.resolve(merc, (a as EffectAction).target_spec, state)
			if not (plan["hits"] as Array).is_empty():
				return true
	return false


#Best melee row to swing at a mover as an Advantage Attack: {"action", "value"} or {}.
static func pick_reaction(merc: Battler, mover: Battler, state: BattleState) -> Dictionary:
	return ReactionScorer.best(merc, mover, state)
