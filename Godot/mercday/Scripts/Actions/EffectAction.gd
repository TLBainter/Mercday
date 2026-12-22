class_name EffectAction extends ActionData

#A Kind effect row: the parsed Target, Roll, Damage, Inflict and Remove cells run by EffectExecutor.
#A reactive row runs out of turn, so it pays EP and MP only and needs no AP.

@export var target_spec: Dictionary = {}
@export var roll_spec: Dictionary = {}
@export var damage_packets: Array = []
@export var inflicts: Array = []
@export var pushes: Array = []
@export var zones: Array = []
@export var removes: Array = []


func can_execute(merc: Battler, ctx: Dictionary) -> bool:
	if not enabled:
		return false
	if once_per_respite and merc.respite_uses.has(action_name):
		return false
	var state: BattleState = ctx.get("state") as BattleState
	if state == null:
		return false
	if not is_reactive and not state.can_afford(merc, ap_now(merc, state)):
		return false
	var pay_kind: String = "reaction" if is_reactive else "action"
	if not CombatApplicator.can_pay_ep_mp(merc, ep_cost, mp_cost, pay_kind):
		return false
	var picked: Dictionary = plan(merc, ctx)
	if (picked["hits"] as Array).is_empty():
		return false
	if shapeshift and not ShapeshiftSystem.can_shift(merc):
		return false
	if charge:
		var targets: Array = picked["targets"]
		if targets.is_empty():
			return false
		return int(ChargeMover.plan(merc, targets[0] as Battler, state)["paces"]) > 0
	if dive:
		var struck: Battler = struck_target(merc, picked["targets"], picked["hits"], state)
		return struck != null and DiveLanding.cell_for(merc, struck, state) != null
	return true


#The creature a row strikes first: the picked target, else the first opponent the area holds.
static func struck_target(merc: Battler, targets: Array, hits: Array, state: BattleState) -> Battler:
	if not targets.is_empty():
		return targets[0] as Battler
	for b: Variant in hits:
		if b is Battler and state.are_opponents(merc, b as Battler):
			return b as Battler
	return null


#AP the row charges now: the fixed or attack base, escalated by repeat use this turn.
func ap_now(merc: Battler, state: BattleState) -> int:
	return state.get_cost(merc, action_name, base_ap())


func to_decision_dict(merc: Battler, ctx: Dictionary) -> Dictionary:
	var picked: Dictionary = plan(merc, ctx)
	var targets: Array = picked["targets"]
	return {"type": "effect", "action_name": action_name, "effect": self,
		"target": struck_target(merc, targets, picked["hits"], ctx.get("state") as BattleState) if dive 			else (targets[0] if not targets.is_empty() else null), "hits": picked["hits"], "point": picked["point"],
		"aim": picked["aim"], "has_area": picked["has_area"]}


#TargetSpec.resolve for this row, the current target tried first.
func plan(merc: Battler, ctx: Dictionary) -> Dictionary:
	var state: BattleState = ctx.get("state") as BattleState
	return TargetSpec.resolve(merc, target_spec, state, ctx.get("current_target") as Battler)
