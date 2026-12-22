class_name PriceLookup

#Price modifiers a team earns per fare category. A merc's cost_modifiers hold a percent per category, negative for a
#discount. A leg bills the best single modifier in the team; the modifiers of different mercs never add up.

#Category of each travel rate key; a key that is not listed has no category and bills in full.
const CATEGORY_OF: Dictionary = {
	"foot": "foot_travel",
	"caravan": "land_travel",
	"horse": "land_travel",
	"train": "rail_travel",
	"airship": "air_travel",
}
#A discounted amount never drops below this share of its base.
const FLOOR_SHARE: float = 0.25


static func category_of(rate_key: String) -> String:
	return String(CATEGORY_OF.get(rate_key, ""))


#The lowest percent any merc of team holds for category; a merc without an entry holds 0, an empty team 0.
static func modifier(team: Array, category: String) -> float:
	if category == "":
		return 0.0
	var best: float = INF
	for merc: MercenaryData in team:
		if merc == null:
			continue
		best = minf(best, float(merc.cost_modifiers.get(category, 0.0)))
	return 0.0 if is_inf(best) else best


#amount cut by the team's modifier for category. A modifier above zero leaves the amount as it is. A discount never takes
#the amount below a quarter of it or below one note per billed head (heads, the team size when -1).
static func apply(amount: int, team: Array, category: String, heads: int = -1) -> int:
	if amount <= 0:
		return amount
	var percent: float = modifier(team, category)
	if percent >= 0.0:
		return amount
	var priced: int = roundi(float(amount) * (100.0 + percent) / 100.0)
	var billed: int = heads if heads >= 0 else team.size()
	return mini(amount, maxi(priced, maxi(ceili(float(amount) * FLOOR_SHARE), billed)))
