class_name GenAccessCases
#GenAccess offer weights, the weighted draw and the sampled point; runs inside --reach-tests.

const HOME_PLACES: Array[String] = ["Kahfald", "Kathaya", "Open Water"]


static func add_cases(res: Dictionary) -> void:
	_case_table(res)
	_case_draw(res)
	_case_train_slot(res)
	if MapData.routes() == null:
		_check(res, "access cases need routes", false, "MapData.routes() is null")
		return
	_case_points(res)
	_case_round(res)


static func _check(res: Dictionary, label: String, passed: bool, why: String) -> void:
	TestFixtures.check(res, "gen access: " + label, passed, why)


static func _fresh() -> void:
	LocationPoint.reset()
	GenLocation.reset_cache()


static func _access(bank: int, tele: bool = false, train: bool = false) -> Dictionary:
	return GenAccess.today(bank, func(_c: String) -> bool: return tele, func(_c: String) -> bool: return train)


#The start table, the openings at 403 km, in the red, the 20 day cap; case, km, tele, bank, train, want.
static func _case_table(res: Dictionary) -> void:
	var rows: Array[Array] = [["start", 10, false, 100, false, 1.0], ["start", 50, false, 100, false, 1.0],
		["start", 100, false, 100, false, 0.25], ["start", 403, false, 100, false, 0.0154], ["start", 950, false, 100, false, 0.0],
		["openings", 403, true, 100, false, 1.0], ["openings", 403, false, 100, true, 0.475],
		["openings", 403, false, 99, true, 0.0154],
		["in_red", 50, false, -1, false, 0.444], ["day_cap", 950, false, 1000, false, 0.0], ["day_cap", 950, true, 1000, false, 1.0]]
	for row: Array in rows:
		var got: float = GenAccess.weight({}, int(row[1]), "Kathaya", bool(row[2]), _access(int(row[3]), false, bool(row[4])))
		_check(res, "%s %d km tele %s bank %d train %s weighs %s" % row, TestFixtures.near(got, float(row[5]), 0.001),
				"got %s" % got)


#The uniform fallback and the weighted draw.
static func _case_draw(res: Dictionary) -> void:
	var plain: Array[Dictionary] = [{"n": 0}, {"n": 1}, {"n": 2}, {"n": 3}, {"n": 4}]
	var rng: RandomNumberGenerator = TestFixtures.rng(4242)
	var twin: RandomNumberGenerator = TestFixtures.rng(4242)
	var got: Dictionary = GenAccess.draw(plain, rng)
	var want: Dictionary = plain[twin.randi_range(0, plain.size() - 1)]
	_check(res, "a pool without w draws as a uniform pick", got == want and rng.state == twin.state,
		"got %s want %s" % [got, want])
	var pool: Array[Dictionary] = [{"n": 0, "w": 1.0}, {"n": 1, "w": 0.0001}, {"n": 2, "w": 0.0001}]
	var runs: Array = [[], []]
	for run: Array in runs:
		var drawn: RandomNumberGenerator = TestFixtures.rng(777)
		for _i: int in 200:
			run.append(int(GenAccess.draw(pool, drawn)["n"]))
	var heavy: int = (runs[0] as Array).count(0)
	_check(res, "weighted draw favours w 1 and repeats on seed 777", heavy >= 190 and runs[0] == runs[1],
		"index 0 drawn %d of 200" % heavy)


#A train run to Kathaya closes the Kathaya train while Aerdis stays open.
static func _case_train_slot(res: Dictionary) -> void:
	var board := ContractBoard.new()
	var held := BoardEntry.new()
	held.id = 7
	held.contract = ContractData.new()
	held.contract.location_a = "Kathaya"
	board.entries.append(held)
	var run := ActiveRun.new()
	run.entry_id = 7
	run.travel_mode = TrainSlots.TRAIN
	var access: Dictionary = _access(100)
	access["train_free_fn"] = GenAccess.train_free.bind({"runs": [run], "board": board})
	var closed: float = GenAccess.weight({}, 403, "Kathaya", false, access)
	var open: float = GenAccess.weight({}, 403, "Aerdis", false, access)
	var no_board: bool = GenAccess.train_free("Kathaya", {"runs": [run]})
	var home_shut: bool = not GenAccess.train_free(GenConstants.GUILD_HOME, {"runs": [run], "board": board})
	_check(res, "a held train closes its nation and GUILD_HOME only", TestFixtures.near(closed, 0.0154, 0.001)
			and TestFixtures.near(open, 0.475, 0.001)
		and no_board and home_shut, "Kathaya %s Aerdis %s no board %s home shut %s" % [closed, open, no_board, home_shut])


#Stamp and candidates, a fixed point, near points and empty access.
static func _case_points(res: Dictionary) -> void:
	_fresh()
	var start: Dictionary = _access(100)
	var all_ops := func(_p: String) -> bool: return true
	var stamped: Array[Dictionary] = GenAccess.stamp(GenLocation.places(all_ops, func(_p: String) -> bool: return false),
		start)
	var shown: Array[String] = []
	for cand: Dictionary in GenLocation.candidates(null, stamped):
		shown.append(str(cand["name"]))
	var bad: Array[String] = []
	var zero: int = 0
	for place: Dictionary in stamped:
		if float(place["w"]) > 0.0:
			continue
		zero += 1
		var name: String = str(place["name"])
		var held: Array[Dictionary] = GenLocation.places(all_ops, func(p: String) -> bool: return p == name)
		var with_tele: Array[String] = []
		for cand: Dictionary in GenLocation.candidates(null, GenAccess.stamp(held, start)):
			with_tele.append(str(cand["name"]))
		if int(place["km"]) <= 900 or shown.has(name) or not with_tele.has(name):
			bad.append("%s %d km" % [name, int(place["km"])])
	_check(res, "weight 0 places are past 900 km and offered only with a permit (%d)" % zero, bad.is_empty(),
		", ".join(PackedStringArray(bad)))
	_fresh()
	var once: RandomNumberGenerator = TestFixtures.rng(31)
	var once_twin: RandomNumberGenerator = TestFixtures.rng(31)
	var fixed: ResolvedLocation = GenAccess.resolve("Almahr", once, "", start)
	var plain: ResolvedLocation = LocationPoint.resolve("Almahr", once_twin)
	_check(res, "a fixed point resolves as LocationPoint with one sample", fixed != null and plain != null
		and fixed.img_px == plain.img_px and once.state == once_twin.state, "got %s want %s" % [fixed, plain])
	_fresh()
	var weighted: float = 0.0
	var uniform: float = 0.0
	var gaps: Array[float] = []
	for seed_value: int in range(1, 41):
		var near: ResolvedLocation = GenAccess.resolve("Kathaya", TestFixtures.rng(seed_value), "", start)
		var any: ResolvedLocation = LocationPoint.resolve("Kathaya", TestFixtures.rng(seed_value))
		if any != null and not bool(RouteMeasure.measure(LocationPoint.home().img_px, any.img_px, "train")["ok"]):
			var free_w: float = GenAccess._point_weight(any, false, _access(100, false, true))
			gaps.append(absf(free_w - GenAccess._point_weight(any, false, start)))
		weighted += float(GenPosting.measured_km(near)) / 40.0 if near != null else 99999.0
		uniform += float(GenPosting.measured_km(any)) / 40.0 if any != null else 0.0
	print("access km mean weighted %.1f uniform %.1f samples 40" % [weighted, uniform])
	_check(res, "country points weighted nearer than uniform", weighted < uniform,
		"weighted %.1f uniform %.1f" % [weighted, uniform])
	_check(res, "train free: %d Kathaya points with no rail keep the caravan weight" % gaps.size(),
		gaps.all(func(g: float) -> bool: return g <= 0.001), "gaps %s" % [gaps])
	for loc: String in ["Kathaya", "Beldapor"]:
		_fresh()
		var rng: RandomNumberGenerator = TestFixtures.rng(12)
		var twin: RandomNumberGenerator = TestFixtures.rng(12)
		var got: ResolvedLocation = GenAccess.resolve(loc, rng, "", {})
		var want: ResolvedLocation = LocationPoint.resolve(loc, twin)
		_check(res, "empty access resolves %s as LocationPoint" % loc, got != null and want != null
			and got.img_px == want.img_px and rng.state == twin.state, "got %s want %s" % [got, want])


#60 round postings all reachable, primary stream unmoved, and the time cost of sampling.
static func _case_round(res: Dictionary) -> void:
	LegalManager.reset()
	IssuerOpinion.reset(ClientRegistry.market_companies(), ClientRegistry.lender_relationships())
	var ctx: Dictionary = DailyContractRound.context(ContractBoard.new(), 0)
	var plain: Dictionary = ctx.merged({"access": {},
		"places": GenLocation.places(LegalManager.ops_held_at, LegalManager.tele_held_at)}, true)
	var timed: Array[Dictionary] = _sixty([plain, ctx])
	var by_name: Dictionary = {}
	for place: Dictionary in ctx["places"]:
		by_name[str(place["name"])] = place
	var bad: Array[String] = []
	var made: int = 0
	for i: int in 60:
		var got: BoardEntry = (timed[1]["entries"] as Array)[i]
		var base: BoardEntry = (timed[0]["entries"] as Array)[i]
		if got == null or base == null:
			bad.append_array([] if got == base else ["%d null %s vs %s" % [i, got == null, base == null]])
			continue
		made += 1
		if got.issuer_id != base.issuer_id or got.contract.contract_level != base.contract.contract_level \
				or got.contract_type() != base.contract_type():
			bad.append("%d moved" % i)
		var country: String = GenLocation.country_of(got.resolved_location.loc_name)
		var place: Dictionary = by_name.get(country, {})
		var w: float = GenAccess.weight(got.mode_minutes, got.distance_km, country, LegalManager.tele_held_at(country),
			ctx["access"])
		if not HOME_PLACES.has(country) or place.is_empty() or not bool(place["ops"]) or float(place["w"]) <= 0.0 \
				or w <= 0.0:
			bad.append("%d %s %d km w %s" % [i, country, got.distance_km, w])
	var ratio: float = float(timed[1]["usec"]) / maxf(1.0, float(timed[0]["usec"]))
	print("access generate_one 60 plain %d us access %d us ratio %.2f" % [timed[0]["usec"], timed[1]["usec"], ratio])
	_check(res, "60 round postings reachable, primary stream unmoved, access run <= 2x plain run (%d made)" % made,
		made > 0 and bad.is_empty() and ratio <= 2.0, "ratio %.2f %s" % [ratio, ", ".join(PackedStringArray(bad))])


static func _sixty(ctxs: Array) -> Array[Dictionary]:
	var seats: Array[int] = IssuerOpinion.ids()
	var got: Array[Dictionary] = [{"usec": 1 << 62}, {"usec": 1 << 62}]
	for k: int in 6:
		RouteMeasure.reset()
		LocationPoint.reset()
		(ctxs[k % 2]["access"] as Dictionary).erase("rail")
		var rng: RandomNumberGenerator = TestFixtures.rng(5150)
		var t0: int = Time.get_ticks_usec()
		var out: Array = range(60).map(func(i: int) -> BoardEntry: return GenPosting.generate_one(ctxs[k % 2],
			ContractBoard.new(), 0, rng, seats[i % seats.size()]))
		got[k % 2] = {"entries": out, "usec": mini(int(got[k % 2]["usec"]), Time.get_ticks_usec() - t0)}
	return got
