class_name OpponentFormula

#Opponent level and count formulas: the difficulty scale, the level band draw and the formula evaluator.

const LEVEL_BAND_TOKEN: String = "level_band"
#Difficulty row to [low, peak, high] multipliers on the party average level; half steps interpolate.
const LEVEL_BANDS: Dictionary = {
	1: [0.5, 0.75, 1.25],
	2: [0.5, 1.0, 1.5],
	3: [0.5, 1.25, 1.5],
	4: [0.5, 1.25, 2.0],
	5: [1.0, 1.5, 2.0],
}


#Scale on enemy counts; a contract with no rolled difficulty reads as 1.0.
static func difficulty_factor(difficulty: float) -> float:
	if difficulty <= 0.0:
		return 1.0
	return 0.5 + (difficulty - 1.0) * 0.375


#An unrolled difficulty reads as the row for 2; anything else clamps to 1..5 and lerps between its two rows.
static func level_band_bounds(difficulty: float) -> Array[float]:
	var d: float = 2.0 if difficulty <= 0.0 else clampf(difficulty, 1.0, 5.0)
	var lo: int = int(floorf(d))
	var hi: int = int(ceilf(d))
	var t: float = d - float(lo)
	var row_lo: Array = LEVEL_BANDS[lo]
	var row_hi: Array = LEVEL_BANDS[hi]
	var out: Array[float] = []
	for i: int in range(3):
		out.append(lerpf(float(row_lo[i]), float(row_hi[i]), t))
	return out


#One triangular draw between low and high, skewed towards mode; a flat range spends no roll.
static func triangular(low: float, mode: float, high: float) -> float:
	if high <= low:
		return low
	var f: float = (mode - low) / (high - low)
	var u: float = Rng.rand_float()
	if u < f:
		return low + sqrt(u * (high - low) * (mode - low))
	return high - sqrt((1.0 - u) * (high - low) * (high - mode))


#One triangular draw: the ends are the low and high multipliers, the peak is the skew point.
static func level_band(difficulty: float) -> float:
	var bounds: Array[float] = level_band_bounds(difficulty)
	return triangular(bounds[0], bounds[1], bounds[2])


#A pinned context value covers every token; otherwise each token gets its own draw.
static func _apply_level_band(formula: String, ctx: Dictionary, difficulty: float) -> String:
	if not formula.contains(LEVEL_BAND_TOKEN):
		return formula
	if ctx.has(LEVEL_BAND_TOKEN):
		return formula.replace(LEVEL_BAND_TOKEN, "%.6f" % float(ctx[LEVEL_BAND_TOKEN]))
	var out: String = formula
	var at: int = out.find(LEVEL_BAND_TOKEN)
	while at >= 0:
		var text: String = "%.6f" % level_band(difficulty)
		out = out.substr(0, at) + text + out.substr(at + LEVEL_BAND_TOKEN.length())
		at = out.find(LEVEL_BAND_TOKEN, at + text.length())
	return out


#Null for a blank formula or any parse or execute failure; pushes nothing, so each caller words its own error.
static func eval_formula(formula: String, ctx: Dictionary) -> Variant:
	if formula.strip_edges() == "":
		return null
	var difficulty: float = float(ctx.get("difficulty", 0.0))
	var factor: float = difficulty_factor(difficulty)
	if ctx.has("difficulty_factor"):
		factor = float(ctx["difficulty_factor"])
	var processed: String = _apply_level_band(formula, ctx, difficulty)
	processed = processed.replace("party.merc_count", str(int(ctx.get("merc_count", 0))))
	processed = processed.replace("party.average_level", "%.6f" % float(ctx.get("average_level", 0.0)))
	processed = processed.replace("bad_luck_roll", str(int(ctx.get("bad_luck_roll", 0))))
	processed = processed.replace("difficulty_factor", "%.6f" % factor)
	processed = processed.replace("contract.difficulty", "%.6f" % difficulty)
	processed = processed.replace("npc.level", "%.6f" % float(ctx.get("npc_level", 0.0)))
	var re := RegEx.new()
	re.compile("randf\\(([^,]+),\\s*([^)]+)\\)")
	var matches: Array = re.search_all(processed)
	#Walked in reverse so each splice leaves the earlier match offsets valid.
	for i: int in range(matches.size() - 1, -1, -1):
		var m: RegExMatch = matches[i] as RegExMatch
		var lo: float = _eval_number(m.get_string(1), float(m.get_string(1)))
		var hi: float = _eval_number(m.get_string(2), float(m.get_string(2)))
		var start: int = m.get_start(0)
		var end: int = m.get_end(0)
		processed = processed.substr(0, start) + str(Rng.rand_range_f(lo, hi)) + processed.substr(end)
	var expr := Expression.new()
	if expr.parse(processed) != OK:
		return null
	var result: Variant = expr.execute([], null, false)
	if expr.has_execute_failed():
		return null
	return result


static func _eval_number(text: String, fallback: float) -> float:
	var expr := Expression.new()
	if expr.parse(text.strip_edges()) == OK:
		var result: Variant = expr.execute([])
		if not expr.has_execute_failed():
			return float(result)
	push_warning("OpponentGenerator: failed to evaluate number '%s'" % text)
	return fallback


static func eval_count(formula: String, ctx: Dictionary, tag: String = "") -> int:
	if formula.strip_edges() == "":
		return 1
	var result: Variant = eval_formula(formula, ctx)
	if result == null:
		push_error("OpponentGenerator: bad counter '%s'%s" % [formula, " (%s)" % tag if tag != "" else ""])
		return 1
	return maxi(1, int(floorf(float(result))))


static func eval_level(formula: String, ctx: Dictionary) -> int:
	if formula.strip_edges() == "":
		return 0
	var result: Variant = eval_formula(formula, ctx)
	if result == null:
		push_error("OpponentGenerator: bad level formula '%s'" % formula)
		return 0
	return maxi(0, int(floorf(float(result))))
