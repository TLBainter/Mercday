class_name MonsterStats

#Splits a monster's stat points over the four core stats by the kind's share weights.

#Points a weight 0 stat gets per this many points of the total.
const ZERO_WEIGHT_STEP: int = 10


#Stat points a monster of this level spreads over its core stats.
static func points_for(level: int) -> int:
	return 4 + floori(maxi(0, level) / 2.0)


#Defend Reduction dice of a monster of this Size at the difficulty stars: floor(size * (stars - 1) / 4) + 1, so
#1 star rolls one die and 5 stars roll size + 1. An unrolled difficulty reads as 2 stars.
static func defend_reduction(size: float, difficulty: float) -> int:
	return floori(maxf(0.0, size) * (MonsterLevel.stars_of(difficulty) - 1.0) / 4.0) + 1


#Dodge Reduction dice of a monster: the sheet value, capped at the star Defend Reduction dice of its Size.
static func dodge_reduction(sheet_dice: float, size: float, difficulty: float) -> float:
	return minf(sheet_dice, float(defend_reduction(size, difficulty)))


#Core stat key -> points, summing to points_for(level). Each weight 0 stat takes floor(points / 10); the rest is
#shared by weight, floored, and every leftover point goes to a highest weight stat, a random one among ties.
static func distribute(weights: Dictionary, level: int) -> Dictionary:
	var points: int = points_for(level)
	var keys: Array[String] = MonsterDef.WEIGHT_KEYS
	var out: Dictionary = {}
	var weight_total: int = 0
	var zero_share: int = floori(points / float(ZERO_WEIGHT_STEP))
	var left: int = points
	for key: String in keys:
		var weight: int = maxi(0, int(weights.get(key, 0)))
		weight_total += weight
		out[key] = zero_share if weight == 0 else 0
		left -= int(out[key])
	if weight_total > 0:
		var shared: int = left
		for key: String in keys:
			var weight: int = maxi(0, int(weights.get(key, 0)))
			if weight > 0:
				var share: int = floori(shared * weight / float(weight_total))
				out[key] = share
				left -= share
	var top: Array[String] = _highest_weight_keys(weights)
	for i: int in range(left):
		var key: String = String(Rng.pick(top)) if top.size() > 1 else top[0]
		out[key] = int(out[key]) + 1
	return out


static func _highest_weight_keys(weights: Dictionary) -> Array[String]:
	var best: int = -1
	var out: Array[String] = []
	for key: String in MonsterDef.WEIGHT_KEYS:
		var weight: int = maxi(0, int(weights.get(key, 0)))
		if weight > best:
			best = weight
			out.clear()
		if weight == best:
			out.append(key)
	return out
