class_name AreaPayoffFacet extends DecisionFacet

#The best area's enemies less the allies it catches, over the living enemy count, clamped to 0..1.
#A sphere centers on an enemy cell in range, or on the actor when from_self is set; cones and blocks take their best aim.
#An actor outside every band of a banded row has no area and scores 1.0, so the row stays open as a single pick.
#An effect row's Target cell fills the exports a Decide token leaves at their defaults.

@export var diameter: float = 0.0
@export var max_range: int = -1
@export var seen: bool = false
@export var allies_hit: bool = true
@export var from_self: bool = false
#Filled from the Target cell only; a Decide token cannot name them.
var areas: Array = []
var area_through: bool = false
var pick: String = "point"
var reach: String = ""
var range_pace: int = 0


func spec() -> Dictionary:
	var out: Dictionary = {"pick": pick, "count": 1, "range": max_range, "range_pace": range_pace, "reach": reach,
		"seen": seen, "area": {"shape": "sphere", "diameter": diameter}, "areas": areas,
		"area_from": "self" if from_self else "", "area_through": area_through, "allies_hit": allies_hit}
	if areas.is_empty():
		out["areas"] = [out["area"]]
	return out


func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var state: BattleState = ctx.get("state") as BattleState
	if state == null:
		return 0.0
	var enemies: int = state.get_enemies(merc).size()
	if enemies == 0:
		return 0.0
	var area: Dictionary = spec()
	var shape: Dictionary = AreaShape.active(merc, area)
	if shape.is_empty():
		return 1.0
	var score: int = 0
	if from_self and String(shape["shape"]) == "sphere":
		var members: Array[Battler] = TargetSpec.area_members(merc, area, state, TargetSpec.body_point(state, merc))
		score = TargetSpec.area_score(merc, members, state)
	else:
		score = int(TargetSpec.best_aim(merc, area, state, ctx.get("current_target") as Battler).get("score", 0))
	return clampf(float(score) / float(enemies), 0.0, 1.0)
