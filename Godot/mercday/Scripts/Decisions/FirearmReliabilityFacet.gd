class_name FirearmReliabilityFacet extends DecisionFacet

const _AIM_ACTION_ROW := "Attack Range Aimed"

static var _aim_config: Dictionary = {}


#A firearm that is the merc's only attack on a target in range scores full, so the merc shoots instead of holding.
func evaluate(merc: Battler, ctx: Dictionary) -> float:
	var reliability := compute(merc)
	if reliability < 1.0 and lone_shot(merc, ctx):
		return 1.0
	return reliability


#True when a target is in range of the drawn firearm and no other carried weapon offers an attack.
static func lone_shot(merc: Battler, ctx: Dictionary) -> bool:
	var weapon := merc.equipped_weapon
	if weapon == null or not weapon.is_ranged or (ctx.get("valid_targets", []) as Array).is_empty():
		return false
	var state: BattleState = ctx.get("state") as BattleState
	if state == null:
		return false
	for w: WeaponData in merc.inventory_weapons():
		if w == weapon or w.is_virtual:
			continue
		if w.is_throwable or (w.is_ranged and w.misfire <= 0):
			return false
		if w.is_ranged:
			continue
		var reach := WeaponEvaluator.melee_reach_for(merc, w)
		for e: Variant in ctx.get("enemies", []) as Array:
			var foe := e as Battler
			if foe != null and foe.current_hp > 0 and state.distance_to(merc, foe) <= reach:
				return false
	return true


static func compute(merc: Battler) -> float:
	var weapon := merc.equipped_weapon
	if weapon == null or not weapon.is_ranged or weapon.misfire <= 0:
		return 1.0
	var p := clampf(float(merc.stats.get("ranged_accuracy", 0.0)) / 100.0, 0.0, 1.0)
	var dex := maxf(0.0, float(merc.stats.get("dexterity", 0)))
	var vig := maxf(0.0, float(merc.stats.get("vigor", 0)))
	var num_dice := int(maxf(1.0, maxf(dex, vig)))
	var k := int(weapon.misfire)
	if num_dice < k:
		return 0.0
	return prob_at_least_k(num_dice, k, p)


#Reliability weight, aim boost weight and threshold of the aimed attack, read once from its action.
static func _aim_settings() -> Dictionary:
	if _aim_config.is_empty():
		var aimed: ActionData = ActionSheet.action(_AIM_ACTION_ROW)
		var decision: DecisionData = aimed.decision
		var reliability_weight := 0.0
		var boost_weight := 0.0
		for f: DecisionFacet in decision.facets:
			if f is FirearmReliabilityFacet:
				reliability_weight = f.weight
			elif f is AimActiveFacet:
				boost_weight = f.weight
		_aim_config = {"reliability": reliability_weight, "boost": boost_weight,
			"threshold": decision.threshold}
	return _aim_config


static func aimed_score(reliability: float) -> float:
	var cfg := _aim_settings()
	var rel_w: float = cfg["reliability"]
	var boost_w: float = cfg["boost"]
	return (reliability * rel_w + boost_w) / (rel_w + boost_w)


static func aimed_viable_at(reliability: float) -> bool:
	return aimed_score(reliability) >= float(_aim_settings()["threshold"])


static func unaimed_viable_at(reliability: float) -> bool:
	var cfg := _aim_settings()
	var rel_w: float = cfg["reliability"]
	return (reliability * rel_w) / (rel_w + float(cfg["boost"])) >= float(cfg["threshold"])


static func aimed_viable(merc: Battler) -> bool:
	return aimed_viable_at(compute(merc))


static func prob_at_least_k(n: int, k: int, p: float) -> float:
	if k <= 0:
		return 1.0
	if p <= 0.0:
		return 0.0
	if p >= 1.0:
		return 1.0
	var prob := 0.0
	for i: int in range(k, n + 1):
		prob += _binomial_coef(n, i) * pow(p, i) * pow(1.0 - p, n - i)
	return clampf(prob, 0.0, 1.0)


static func _binomial_coef(n: int, k: int) -> float:
	if k < 0 or k > n:
		return 0.0
	if k == 0 or k == n:
		return 1.0
	var k2 := mini(k, n - k)
	var result := 1.0
	for i: int in range(k2):
		result *= float(n - i) / float(i + 1)
	return result
