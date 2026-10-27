class_name MetricsPreviewSeeder

#The deterministic sample history the metrics viewer shows while a campaign has too few recorded days.
#It writes through MetricsHistory.store_preview and never touches the live store.

#Sample history constants, matched to sample_data.json.
const EMPLOYMENT: Array[int] = [14, 3, 27, 8, 19, 1, 11, 6, 22, 4]
const LEVELS: Array[int] = [7, 12, 3, 9, 15, 5, 11, 2, 8, 4]
const SALARIES: Array[int] = [60, 150, 1200, 80, 300, 40, 90, 1500, 70, 120]
const GHOSTS: Array[Array] = [[0, 200], [0, 410], [60, 700]]


#Fills the preview store of history with the deterministic sample history; days is the whole span in in-game
#days. uids renames the ten preview mercs onto real roster uids, so a live viewer reads its own
#keys. The live store is untouched and the reads switch to the preview until clear_preview().
static func fill(history: Node, day_count: int, uids: Array[int] = []) -> void:
	var span: int = maxi(1, day_count)
	var rng := StockRng.new(((17 + int(span / 30.0)) * 2654435761) & 0xFFFFFFFF)
	var hire: Array[int] = []
	for months: int in EMPLOYMENT:
		hire.append(maxi(0, span - months * 30))
	var ghosts: Array[Array] = []
	for ghost: Array in GHOSTS:
		if int(ghost[1]) < span:
			ghosts.append(ghost)
	var guild: Dictionary = {}
	for key: String in ["bank", "exp", "count", "dead", "mop", "cop", "port"]:
		guild[key] = _zeros(span)
	var type_names: Array[String] = ContractLibrary.contract_type_names()
	var type_count: int = maxi(1, type_names.size())
	var types: Array[Dictionary] = []
	for _t: int in type_count:
		var row: Dictionary = {}
		for key: String in ["count", "i1", "i2", "i3", "i4", "wins", "losses",
				"diff", "diff_n", "reward", "reward_n", "expense", "expense_n", "time", "time_n"]:
			row[key] = _zeros(span)
		types.append(row)
	var mercs: Array[Dictionary] = []
	for _m: int in LEVELS.size():
		var row: Dictionary = {}
		for key: String in ["salary", "xp", "level", "wins", "losses", "kills", "op",
				"vac", "sRoll", "sRoll_n", "fRoll", "fRoll_n"]:
			row[key] = _zeros(span)
		mercs.append(row)
	_seed_opinions(mercs, hire, span, rng)
	_seed_salaries(mercs, hire, span)
	var cash: Array[float] = _zeros(span)
	var client_opinion: float = 1.0
	for day: int in span:
		var live: Array[int] = []
		for i: int in hire.size():
			if day >= hire[i]:
				live.append(i)
		var ghost_count: int = 0
		for ghost: Array in ghosts:
			if day >= int(ghost[0]) and day < int(ghost[1]):
				ghost_count += 1
			if int(ghost[1]) == day:
				guild["dead"][day] += 1.0
		guild["count"][day] = float(live.size() + ghost_count)
		for i: int in live:
			mercs[i]["xp"][day] += 2.0 + float(floori(rng.next() * 4.0))
		if guild["count"][day] > 0.0 and rng.next() < minf(0.7, 0.2 + 0.05 * float(guild["count"][day])):
			client_opinion += 0.35 if _seed_contract(types, mercs, guild, cash, live, day, span, rng,
				type_count) else -0.8
		if day % 30 == 29:
			var pay: float = float(ghost_count) * 60.0
			for i: int in live:
				pay += mercs[i]["salary"][day]
			cash[day] -= pay
			guild["exp"][day] += pay
		client_opinion = maxf(-5.0, minf(5.0, client_opinion * 0.99))
		guild["cop"][day] = client_opinion
		if not live.is_empty():
			var sum: float = 0.0
			for i: int in live:
				sum += mercs[i]["op"][day]
			guild["mop"][day] = sum / float(live.size())
	_seed_bank(guild["bank"], cash, span)
	_seed_portfolio(guild["port"], guild["bank"], span, rng)
	_seed_vacations(mercs, hire, span, rng)
	_seed_levels(mercs, hire, span)
	history.store_preview(guild, types, mercs, span, type_names, uids)


static func _zeros(size: int) -> Array[float]:
	var out: Array[float] = []
	out.resize(size)
	return out


#Rounds halves up, not away from zero.
static func _round_half_up(value: float) -> float:
	return float(floori(value + 0.5))


static func _shuffle(source: Array[int], rng: StockRng) -> Array[int]:
	var out: Array[int] = source.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = floori(rng.next() * float(i + 1))
		var held: int = out[i]
		out[i] = out[j]
		out[j] = held
	return out


static func _seed_opinions(mercs: Array[Dictionary], hire: Array[int], span: int, rng: StockRng) -> void:
	for i: int in mercs.size():
		var opinion: int = (i * 4 + 10) % 11 - 5
		var day: int = span - 1
		while day >= hire[i]:
			mercs[i]["op"][day] = float(opinion)
			if rng.next() < 0.035:
				opinion = clampi(opinion + (-1 if rng.next() < 0.5 else 1), -5, 5)
			day -= 1


static func _seed_salaries(mercs: Array[Dictionary], hire: Array[int], span: int) -> void:
	for i: int in mercs.size():
		var served: int = span - hire[i]
		var steps: int = int(served / 180.0)
		for day: int in range(hire[i], span):
			var reached: int = floori(float(day - hire[i]) / float(served) * float(steps + 1))
			mercs[i]["salary"][day] = _round_half_up(float(SALARIES[i]) * (1.0 - 0.12 * float(steps - reached)))


#Rolls one sample contract into the day and reports whether it succeeded.
static func _seed_contract(types: Array[Dictionary], mercs: Array[Dictionary], guild: Dictionary,
		cash: Array[float], live: Array[int], day: int, span: int, rng: StockRng,
		type_count: int) -> bool:
	var difficulty: float = maxf(0.5, minf(5.0,
		_round_half_up((0.5 + rng.next() * 3.0 + float(day) / float(span) * 1.5) * 2.0) / 2.0))
	var reward: float = _round_half_up(difficulty * 150.0 * (0.6 + rng.next() * 0.8))
	var expense: float = _round_half_up(reward * (0.06 + rng.next() * 0.12))
	var won: bool = rng.next() < 0.92 - difficulty * 0.08
	var type: Dictionary = types[floori(rng.next() * float(type_count))]
	type["count"][day] += 1.0
	type["i%d" % (1 + floori(rng.next() * 4.0))][day] += 1.0
	_add_event(type, "diff", day, difficulty)
	_add_event(type, "reward", day, reward)
	_add_event(type, "expense", day, expense)
	_add_event(type, "time", day, (12.0 + difficulty * 20.0 * (0.5 + rng.next())) / 24.0)
	type["wins" if won else "losses"][day] += 1.0
	cash[day] += (reward if won else 0.0) - expense
	guild["exp"][day] += expense
	var team: Array[int] = _shuffle(live, rng)
	team.resize(mini(team.size(), 1 + floori(rng.next() * float(mini(4, live.size())))))
	for i: int in team:
		mercs[i]["xp"][day] += _round_half_up(40.0 + difficulty * 30.0 * (1.0 if won else 0.5))
		mercs[i]["wins" if won else "losses"][day] += 1.0
		_add_event(mercs[i], "sRoll", day, 2.0 + rng.next() * 3.0 + (2.0 if won else 0.0))
		_add_event(mercs[i], "fRoll", day, 1.0 + rng.next() * 2.0 + (0.0 if won else 2.0))
		mercs[i]["kills"][day] += float(floori(rng.next() * difficulty * 2.5))
	return won


static func _seed_bank(bank: Array[float], cash: Array[float], span: int) -> void:
	var balance: float = 500.0
	var lowest: float = INF
	for day: int in span:
		balance += cash[day]
		bank[day] = balance
		lowest = minf(lowest, balance)
	if lowest < 100.0:
		for day: int in span:
			bank[day] += 100.0 - lowest


#A slow walk of the invested value, held between nothing and about five percent of the bank.
static func _seed_portfolio(port: Array[float], bank: Array[float], span: int, rng: StockRng) -> void:
	var value: float = 0.0
	for day: int in span:
		var cap: float = maxf(0.0, bank[day] * 0.05)
		value = clampf(value + (rng.next() - 0.45) * maxf(1.0, cap * 0.06), 0.0, cap)
		port[day] = value


#Two or three holidays of three to six days each, taken after the merc was hired.
static func _seed_vacations(mercs: Array[Dictionary], hire: Array[int], span: int, rng: StockRng) -> void:
	for i: int in mercs.size():
		var served: int = span - hire[i]
		if served <= 7:
			continue
		var runs: int = 2 + floori(rng.next() * 2.0)
		for _run: int in runs:
			var length: int = 3 + floori(rng.next() * 4.0)
			var start: int = hire[i] + floori(rng.next() * float(maxi(1, served - length)))
			for day: int in range(start, mini(span, start + length)):
				mercs[i]["vac"][day] = 1.0


static func _seed_levels(mercs: Array[Dictionary], hire: Array[int], span: int) -> void:
	for i: int in mercs.size():
		var served: int = span - hire[i]
		var start: int = maxi(1, LEVELS[i] - maxi(1, int(served / 90.0)))
		var total: float = 0.0
		for day: int in range(hire[i], span):
			total += mercs[i]["xp"][day]
		var gained: float = 0.0
		for day: int in range(hire[i], span):
			gained += mercs[i]["xp"][day]
			mercs[i]["level"][day] = float(start
				+ floori(float(LEVELS[i] - start) * gained / (total if total != 0.0 else 1.0)))


static func _add_event(row: Dictionary, key: String, day: int, value: float) -> void:
	row[key][day] += value
	row[key + "_n"][day] += 1.0
