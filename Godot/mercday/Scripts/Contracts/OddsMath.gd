class_name OddsMath extends RefCounted

#Pure probability math for the odds estimate: competition round majorities and check roll pass chances.

const COMPETITION_ROUNDS: Array[int] = [3, 4, 5]


#Chance a strict majority of n rounds is won at w per round; a draw counts as a non-win.
static func majority(w: float, n: int) -> float:
	var total: float = 0.0
	for k: int in range(0, n + 1):
		if 2 * k > n:
			total += _choose(n, k) * pow(w, k) * pow(1.0 - w, n - k)
	return total


#The majority chance averaged over every round count a competition can play.
static func rounds_chance(w: float) -> float:
	var total: float = 0.0
	for n: int in COMPETITION_ROUNDS:
		total += majority(w, n)
	return total / float(COMPETITION_ROUNDS.size())


static func _choose(n: int, k: int) -> float:
	var out: float = 1.0
	for i: int in range(1, k + 1):
		out = out * float(n - k + i) / float(i)
	return out


#Chance one roll of this pool scores k or more; past the dice only a critical passes.
static func check_pass(dist: Dictionary, k: int) -> float:
	var dice: int = int(dist.get("dice", 0))
	if k > dice:
		return float(dist.get("crit", 0.0))
	var pmf: Array = dist.get("pmf", []) as Array
	var total: float = 0.0
	for index: int in range(maxi(k, 0), mini(dice + 1, pmf.size())):
		total += float(pmf[index])
	return total


#The first roll on the full pool, then retries re-rolls on the half pool; opposed, k follows each rival count.
static func check_chance(full: Dictionary, half: Dictionary, retries: int, multiplier: float,
		rival_pmf: Array[float]) -> float:
	if rival_pmf.is_empty():
		return clampf(_retry_pass(full, half, retries, CheckMath.needed(multiplier)), 0.0, 1.0)
	var total: float = 0.0
	for r: int in range(rival_pmf.size()):
		total += rival_pmf[r] * _retry_pass(full, half, retries, CheckMath.opposed_needed(r, multiplier))
	return clampf(total, 0.0, 1.0)


static func _retry_pass(full: Dictionary, half: Dictionary, retries: int, k: int) -> float:
	return 1.0 - (1.0 - check_pass(full, k)) * pow(1.0 - check_pass(half, k), float(maxi(retries, 0)))
