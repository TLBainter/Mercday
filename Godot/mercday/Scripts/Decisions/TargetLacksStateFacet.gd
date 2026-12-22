class_name TargetLacksStateFacet extends DecisionFacet

#Share of the creatures the row would pick that hold none of the states; 0.0 with no target.
#An effect row fills target_spec from its Target cell, so the facet judges the creatures the row hits.
#Without a target_spec it judges the current or best weapon target.

@export var states: PackedStringArray = PackedStringArray()
var target_spec: Dictionary = {}


func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state") as BattleState
	if state == null:
		return 0.0
	var picked: Array[Battler] = _picked(merc, ctx, state)
	if picked.is_empty():
		return 0.0
	var clean: int = 0
	for target: Battler in picked:
		if not _holds_any(target):
			clean += 1
	return float(clean) / float(picked.size())


#The creatures picked by the row's Target cell, or for an area its enemies; else the weapon target.
func _picked(merc: Battler, ctx: Dictionary, state: BattleState) -> Array[Battler]:
	var out: Array[Battler] = []
	if target_spec.is_empty():
		var target: Battler = TargetSelector.current_or_best(merc, ctx, state)
		if target != null:
			out.append(target)
		return out
	var plan: Dictionary = TargetSpec.resolve(merc, target_spec, state, ctx.get("current_target") as Battler)
	out.assign(plan["targets"])
	if out.is_empty():
		for b: Battler in plan["hits"]:
			if state.are_opponents(merc, b):
				out.append(b)
	return out


func _holds_any(target: Battler) -> bool:
	for state_name: String in states:
		if ConstStates.has_state(target, state_name):
			return true
	return false
