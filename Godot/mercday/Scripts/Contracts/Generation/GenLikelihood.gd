class_name GenLikelihood
#How many fresh contracts the round posts: one chance roll, then decaying extra rolls until a miss.
#The ramp (streak, free mercs, client opinion) adds to the chance before the clamp.


#The ramp bonus: success streak, free mercs beyond a base, mean client opinion around 50.
static func ramp(streak: int, free: int, opinion_mean: float) -> float:
	var streak_bonus: float = GenConstants.RAMP_STREAK_STEP * mini(maxi(streak, 0), GenConstants.RAMP_STREAK_CAP)
	var free_bonus: float = minf(GenConstants.RAMP_FREE_STEP * maxi(free - GenConstants.RAMP_FREE_BASE, 0),
		GenConstants.RAMP_FREE_CAP)
	var opinion_bonus: float = GenConstants.RAMP_OPINION * (opinion_mean - 50.0) / 50.0
	return streak_bonus + free_bonus + opinion_bonus


static func chance(blended: float, bonus: float = 0.0) -> float:
	return clampf(GenConstants.LIKELY_BASE + GenConstants.LIKELY_SLOPE * (blended - 0.5) + bonus,
		GenConstants.LIKELY_MIN, GenConstants.LIKELY_MAX)


static func count(blended: float, rng: RandomNumberGenerator, bonus: float = 0.0) -> int:
	var p: float = chance(blended, bonus)
	var hits: int = 0
	while rng.randf() < p * pow(GenConstants.CHAIN_DECAY, hits):
		hits += 1
	return hits
