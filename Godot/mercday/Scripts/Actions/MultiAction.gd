class_name MultiAction extends ActionData

#A Kind multi row: one paid action that runs two component rows of the user's action set in sheet order.
#Components are found by rule, so the row carries no Roll, Damage, Inflict or Remove cells.

const COMPONENT_COUNT: int = 2

@export var target_spec: Dictionary = {}


func can_execute(merc: Battler, ctx: Dictionary) -> bool:
	if not enabled:
		return false
	var state: BattleState = ctx.get("state") as BattleState
	if state == null or not state.can_afford(merc, ap_now(merc, state)):
		return false
	if not CombatApplicator.can_pay_ep_mp(merc, ep_cost, mp_cost, "action"):
		return false
	return MultiExecutor.ordered(merc, self, state, ctx.get("current_target") as Battler).size() >= COMPONENT_COUNT


func ap_now(merc: Battler, state: BattleState) -> int:
	return state.get_cost(merc, action_name, base_ap())


func to_decision_dict(merc: Battler, ctx: Dictionary) -> Dictionary:
	var state: BattleState = ctx.get("state") as BattleState
	var target: Battler = ctx.get("current_target") as Battler
	var parts: Array[EffectAction] = MultiExecutor.ordered(merc, self, state, target)
	if not parts.is_empty():
		var targets: Array = TargetSpec.resolve(merc, parts[0].target_spec, state, target)["targets"]
		if not targets.has(target):
			target = targets[0] if not targets.is_empty() else null
	return {"type": "multi", "action_name": action_name, "multi": self, "target": target}
