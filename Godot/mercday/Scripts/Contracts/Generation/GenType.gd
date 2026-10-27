class_name GenType
#Type and row pick: repeat types weigh less, and the row's length balances the roster's long share.


#The authored Time when set, else the board's event formula.
static func row_hours(row: ContractData) -> float:
	if row == null:
		return 0.0
	if row.time_minutes > 0:
		return row.time_minutes / float(CampaignClock.MINUTES_PER_HOUR)
	return float(ContractBoard.completion_hours(row))


static func is_long(row: ContractData) -> bool:
	return row_hours(row) >= GenConstants.LONG_HOURS


#Type name -> weight; each open roster or pool contract of a type multiplies its weight by TYPE_REPEAT_FACTOR.
#A reject cooldown adds to that exponent.
static func type_weights(types: Array[String], open_types: Array[String], cooldowns: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {}
	for type_name: String in types:
		out[type_name] = pow(GenConstants.TYPE_REPEAT_FACTOR,
				float(open_types.count(type_name)) + float(cooldowns.get(type_name, 0.0)))
	return out


#"" when no type has weight.
static func pick_type(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var names: Array[String] = []
	var kept: Array[float] = []
	for type_name: String in weights:
		if float(weights[type_name]) > 0.0:
			names.append(type_name)
			kept.append(float(weights[type_name]))
	return names[pick_index(kept, rng)] if not names.is_empty() else ""


#One randf over the summed weights: the first index the roll drops below 0 on, else the last index.
static func pick_index(weights: Array[float], rng: RandomNumberGenerator) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += w
	var roll: float = rng.randf() * total
	for i: int in range(weights.size()):
		roll -= weights[i]
		if roll < 0.0:
			return i
	return weights.size() - 1


#Forced rows replace rows; a long share above BALANCE_SHARE prefers short rows, below it long rows.
static func pick_row(rows: Array[ContractData], long_share: float, forced: Array[ContractData],
		rng: RandomNumberGenerator) -> ContractData:
	var pool: Array[ContractData] = forced if not forced.is_empty() else rows
	if pool.is_empty():
		return null
	var preferred: Array[ContractData] = pool
	if long_share > GenConstants.BALANCE_SHARE:
		preferred = pool.filter(func(r: ContractData) -> bool: return not is_long(r))
	elif long_share < GenConstants.BALANCE_SHARE:
		preferred = pool.filter(func(r: ContractData) -> bool: return is_long(r))
	if preferred.is_empty():
		preferred = pool
	return preferred[rng.randi_range(0, preferred.size() - 1)]
