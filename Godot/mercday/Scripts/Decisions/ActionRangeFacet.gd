class_name ActionRangeFacet extends DecisionFacet

#1.0 when the row's pick has a creature (or, for a point, an enemy) inside its reach or range, in sight when seen.
#An effect row's Target cell fills the exports a Decide token leaves at their defaults.

@export var pick: String = "enemy"
@export var max_range: int = -1
@export var min_range: int = 0
@export var reach: String = ""
@export var seen: bool = false


func spec() -> Dictionary:
	return {"pick": pick, "count": 1, "range": max_range, "min_range": min_range, "reach": reach,
		"seen": seen, "area": {}}


func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state") as BattleState
	if state == null:
		return 0.0
	match pick:
		"self":
			return 1.0
		"point":
			var enemy_spec: Dictionary = spec()
			enemy_spec["pick"] = "enemy"
			return 0.0 if TargetSpec.creature_pool(merc, enemy_spec, state).is_empty() else 1.0
	return 0.0 if TargetSpec.creature_pool(merc, spec(), state).is_empty() else 1.0
