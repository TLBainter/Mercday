class_name GenStepTests
#Generation step checks for room, record, likelihood, issuer, type, match, level and difficulty; run from GenTests.

const TRIALS: int = 1000
#Pops of every route pass and parked search advance in the sliced round checks.
const SLICE_POPS: int = 250
#Chain decay of the likely postings in those checks, with the chance held at 1, so each round draws a few postings.
const SLICE_DECAY: float = 0.8


static func add_cases(res: Dictionary) -> void:
	_case_likelihood(res)
	_case_ramp(res)
	_case_record(res)
	_case_match_chance(res)
	_case_level(res)
	_case_issuer(res)
	_case_issuer_name(res)
	_case_issuer_location(res)
	_case_type(res)
	_case_match_rows(res)
	_case_difficulty(res)
	_case_row_clamp(res)
	_case_event_branch(res)
	_case_room(res)
	_case_steer(res)
	_case_sliced_round(res)
	_case_sliced_floor(res)


static func _merc(level: int, knowledge: String = "", tool: String = "", tradition: String = "") -> MercenaryData:
	var m := MercenaryData.new()
	m.stats = {"level": level}
	if knowledge != "":
		var k := UtilityTraitData.new()
		k.utility_name = knowledge
		m.knowledges.append(k)
	if tool != "":
		var t := UtilityTraitData.new()
		t.utility_name = tool
		m.tools.append(t)
	if tradition != "":
		m.tradition = TraditionData.new()
		m.tradition.tradition_name = tradition
	return m


static func _row(hours: int) -> ContractData:
	var row := ContractData.new()
	row.time_minutes = hours * CampaignClock.MINUTES_PER_HOUR
	return row


static func _entry(status: String, campaign_id: int = 0) -> BoardEntry:
	var item := BoardEntry.new()
	item.status = status
	item.campaign_id = campaign_id
	return item


static func _case_likelihood(res: Dictionary) -> void:
	var chances: Array[float] = [GenLikelihood.chance(0.5), GenLikelihood.chance(0.0), GenLikelihood.chance(1.0)]
	var ok: bool = is_equal_approx(chances[0], 0.60) and is_equal_approx(chances[1], 0.45) \
		and is_equal_approx(chances[2], 0.75)
	TestFixtures.check(res, "gen step: likelihood chance", ok, "0.5/0.0/1.0 read %s" % str(chances))
	var rng: RandomNumberGenerator = TestFixtures.rng(11)
	var total: int = 0
	for i: int in range(TRIALS):
		total += GenLikelihood.count(0.5, rng)
	var mean: float = float(total) / TRIALS
	TestFixtures.check(res, "gen step: likelihood mean count", mean >= 0.70 and mean <= 0.90,
		"mean %.3f over %d trials (want 0.70..0.90)" % [mean, TRIALS])


static func _case_ramp(res: Dictionary) -> void:
	_case_ramp_parts(res)
	_case_ramp_count(res)
	_case_ramp_streak(res)
	_case_ramp_opinion(res)
	_case_ramp_context(res)


static func _case_ramp_parts(res: Dictionary) -> void:
	var s: Array[float] = [GenLikelihood.ramp(0, 0, 50.0), GenLikelihood.ramp(3, 0, 50.0), GenLikelihood.ramp(9, 0, 50.0)]
	TestFixtures.check(res, "gen ramp: streak bonus and cap", is_equal_approx(s[0], 0.0) and is_equal_approx(s[1], 0.12)
		and is_equal_approx(s[2], 0.20), "streak 0/3/9 read %s" % str(s))
	var f: Array[float] = [GenLikelihood.ramp(0, 2, 50.0), GenLikelihood.ramp(0, 4, 50.0), GenLikelihood.ramp(0, 12, 50.0)]
	TestFixtures.check(res, "gen ramp: free merc bonus and cap", is_equal_approx(f[0], 0.0) and is_equal_approx(f[1], 0.06)
		and is_equal_approx(f[2], 0.15), "free 2/4/12 read %s" % str(f))
	var o: Array[float] = [GenLikelihood.ramp(0, 0, 100.0), GenLikelihood.ramp(0, 0, 0.0), GenLikelihood.ramp(0, 0, 75.0)]
	TestFixtures.check(res, "gen ramp: opinion bonus", is_equal_approx(o[0], 0.10) and is_equal_approx(o[1], -0.10)
		and is_equal_approx(o[2], 0.05), "opinion 100/0/75 read %s" % str(o))
	var c: Array[float] = [GenLikelihood.chance(0.5, 0.45), GenLikelihood.chance(0.5, -0.5), GenLikelihood.chance(0.5, 0.10)]
	TestFixtures.check(res, "gen ramp: chance bonus inside the clamp", is_equal_approx(c[0], 0.95)
		and is_equal_approx(c[1], 0.30) and is_equal_approx(c[2], 0.70), "bonus 0.45/-0.5/0.10 read %s" % str(c))


static func _case_ramp_count(res: Dictionary) -> void:
	var plain_rng: RandomNumberGenerator = TestFixtures.rng(11)
	var bonus_rng: RandomNumberGenerator = TestFixtures.rng(11)
	var plain: int = 0
	var boosted: int = 0
	for i: int in range(TRIALS):
		plain += GenLikelihood.count(0.5, plain_rng, 0.0)
		boosted += GenLikelihood.count(0.5, bonus_rng, 0.35)
	var plain_mean: float = float(plain) / TRIALS
	var boosted_mean: float = float(boosted) / TRIALS
	TestFixtures.check(res, "gen ramp: zero bonus keeps the mean band", plain_mean >= 0.70 and plain_mean <= 0.90,
		"mean %.3f (want 0.70..0.90)" % plain_mean)
	TestFixtures.check(res, "gen ramp: bonus lifts the mean count", boosted_mean - plain_mean >= 0.30,
		"bonus 0.35 mean %.3f against %.3f" % [boosted_mean, plain_mean])


static func _case_ramp_streak(res: Dictionary) -> void:
	var now: int = TrynnCalendar.month_start_minute(TrynnCalendar.START_YEAR, 2)
	var record := GuildRecord.new()
	var seen: Array[int] = []
	for win: bool in [true, true, true, false, true]:
		record.record(win, now)
		seen.append(record.streak)
	var rated: int = int(GenRecord.rates(record, now)["streak"])
	var want: Array[int] = [1, 2, 3, 0, 1]
	TestFixtures.check(res, "gen ramp: guild streak counts and resets", seen == want and rated == 1,
		"streaks %s, rates streak %d" % [str(seen), rated])


static func _case_ramp_opinion(res: Dictionary) -> void:
	GenTests.clear_issuers()
	var empty: float = IssuerOpinion.mean_satisfaction()
	GenTests.seed_issuers()
	var ids: Array[int] = IssuerOpinion.ids()
	IssuerOpinion.seats[ids[0]]["satisfaction"] = 100
	IssuerOpinion.seats[ids[1]]["satisfaction"] = 80
	var total: int = 0
	for id: int in ids:
		total += IssuerOpinion.satisfaction(id)
	var want: float = float(total) / float(ids.size())
	var got: float = IssuerOpinion.mean_satisfaction()
	TestFixtures.check(res, "gen ramp: mean satisfaction", is_equal_approx(empty, 50.0) and is_equal_approx(got, want)
		and got > 50.0,
		"no seats %.3f; seeded %.3f (want %.3f)" % [empty, got, want])
	GenTests.clear_issuers()


static func _case_ramp_context(res: Dictionary) -> void:
	var saved: Array[MercenaryData] = GameState.mercs.duplicate()
	var mercs: Array[MercenaryData] = []
	for i: int in range(5):
		mercs.append(MercenaryData.new())
	GameState.mercs = mercs
	var now: int = GenTests.ROUND_NOW
	var ctx: Dictionary = DailyContractRound.context(ContractBoard.new(), now)
	var free: int = (ctx["available"] as Array).size()
	var want: float = GenLikelihood.ramp(GuildRecord.guild.streak, free, IssuerOpinion.mean_satisfaction())
	GameState.mercs = saved
	TestFixtures.check(res, "gen ramp: round context carries the ramp", free == 5
		and is_equal_approx(float(ctx.get("ramp", NAN)), want), "free %d, ramp %s (want %.3f)" % [free,
		str(ctx.get("ramp", "missing")), want])


static func _case_record(res: Dictionary) -> void:
	var now: int = TrynnCalendar.month_start_minute(TrynnCalendar.START_YEAR, 2)
	var empty: Dictionary = GenRecord.rates(null, now)
	var empty_ok: bool = is_equal_approx(float(empty["overall"]), 0.5) and is_equal_approx(float(empty["recent"]), 0.5) \
		and is_equal_approx(float(empty["blended"]), 0.5)
	var record := GuildRecord.new()
	for win: bool in [true, true, true, false]:
		record.record(win, now)
	var rates: Dictionary = GenRecord.rates(record, now)
	var ok: bool = empty_ok and is_equal_approx(float(rates["overall"]), 0.75) \
		and is_equal_approx(float(rates["recent"]), 0.5) and is_equal_approx(float(rates["blended"]), 0.625)
	TestFixtures.check(res, "gen step: record rates", ok, "empty %s, 3-1 this month %s" % [str(empty), str(rates)])


static func _case_match_chance(res: Dictionary) -> void:
	var m: Array[float] = [GenMatch.chance(0.5), GenMatch.chance(0.0), GenMatch.chance(1.0)]
	TestFixtures.check(res, "gen step: match chance", is_equal_approx(m[0], 0.50) and is_equal_approx(m[1], 0.70)
		and is_equal_approx(m[2], 0.30), "0.5/0.0/1.0 read %s" % str(m))
	var d: Array[float] = [GenDifficulty.centre(0.5), GenDifficulty.centre(0.0), GenDifficulty.centre(1.0)]
	TestFixtures.check(res, "gen step: difficulty centre", is_equal_approx(d[0], 2.75) and is_equal_approx(d[1], 2.0)
		and is_equal_approx(d[2], 3.5), "0.5/0.0/1.0 read %s" % str(d))


static func _case_level(res: Dictionary) -> void:
	var all_living: Array[MercenaryData] = [_merc(10), _merc(20)]
	var available: Array[MercenaryData] = [_merc(10)]
	var resting: Array[MercenaryData] = [_merc(20)]
	var none: Array[MercenaryData] = []
	var full: float = GenLevel.centre(all_living, available, resting)
	TestFixtures.check(res, "gen step: level centre all groups", is_equal_approx(full, 14.5), "read %.3f (want 14.5)" % full)
	var missing: float = GenLevel.centre(all_living, available, none)
	TestFixtures.check(res, "gen step: level centre missing group", is_equal_approx(missing, 13.125),
		"no resting group read %.3f (want 13.125)" % missing)
	var empty: float = GenLevel.centre(none, none, none)
	TestFixtures.check(res, "gen step: level centre no mercs", is_equal_approx(empty, 1.0), "read %.3f" % empty)
	var rng: RandomNumberGenerator = TestFixtures.rng(23)
	var lo: int = roundi(full * GenConstants.LEVEL_LO)
	var hi: int = roundi(full * GenConstants.LEVEL_HI)
	var inside: bool = true
	var capped: bool = true
	var ones: bool = true
	for i: int in range(TRIALS):
		var level: int = GenLevel.roll(full, rng)
		inside = inside and level >= lo and level <= hi
		var top: int = GenLevel.roll(38.0, rng)
		capped = capped and top >= 1 and top <= GenConstants.LEVEL_CAP
		ones = ones and GenLevel.roll(1.0, rng) == 1
	TestFixtures.check(res, "gen step: level roll bounds", inside and capped,
		"centre 14.5 inside %d..%d: %s; centre 38 inside 1..%d: %s" % [lo, hi, inside, GenConstants.LEVEL_CAP, capped])
	TestFixtures.check(res, "gen step: level centre one rolls one", ones, "centre 1.0 always 1: %s" % ones)


static func _case_issuer_name(res: Dictionary) -> void:
	var cell: String = "Commoner, Noble"
	var first: String = GenIssuer.choose_name(cell, TestFixtures.rng(41))
	var again: String = GenIssuer.choose_name(cell, TestFixtures.rng(41))
	var rng: RandomNumberGenerator = TestFixtures.rng(43)
	var seen: Array[String] = []
	for i: int in range(40):
		var got: String = GenIssuer.choose_name(cell, rng)
		if not seen.has(got):
			seen.append(got)
	seen.sort()
	TestFixtures.check(res, "gen step: issuer name pick seeded", first == again and seen == ["Commoner", "Noble"],
		"'%s' then '%s'; seen %s" % [first, again, ", ".join(seen)])
	var blank: String = GenIssuer.choose_name("", rng)
	var single: String = GenIssuer.choose_name("Noble", null)
	TestFixtures.check(res, "gen step: issuer name blank and single", blank == "" and single == "Noble",
		"'%s' and '%s'" % [blank, single])


#A row whose only Possible Location is Issuer Location posts at the place the posting's issuer names.
static func _case_issuer_location(res: Dictionary) -> void:
	GenTests.seed_issuers()
	var ctx: Dictionary = ContractFixtures.round_ctx(40, true)
	var type_name: String = ContractLibrary.contract_type_names()[0]
	var row: ContractData = (ctx["rows_by_type"][type_name] as Array[ContractData])[0].duplicate()
	var token: Array[String] = [GenConstants.ISSUER_LOCATION]
	row.possible_locations = token
	row.issuer_type = "place"
	row.issuer = "Aerdis, Zukei"
	row.local = false
	var only: Array[ContractData] = [row]
	ctx["rows_by_type"] = {type_name: only}
	ctx["level"] = 5
	var seat: int = IssuerOpinion.ids_in_group(ContractBoard.group_of_word("place"))[0]
	var made: int = 0
	var bad: Array[String] = []
	for seed_value: int in range(1, 21):
		var entry: BoardEntry = GenPosting.generate_one(ctx, ContractBoard.new(), 0, TestFixtures.rng(seed_value),
				seat, [], {}, true)
		if entry == null:
			continue
		made += 1
		var country: String = GenLocation.country_of(entry.contract.location_a)
		if not ["Aerdis", "Zukei"].has(entry.contract.issuer) or entry.contract.issuer != country:
			bad.append("seed %d issuer %s at %s" % [seed_value, entry.contract.issuer, entry.contract.location_a])
	TestFixtures.check(res, "gen step: Issuer Location posts at the issuer's place (%d of 20 made)" % made,
		made > 0 and bad.is_empty(), ", ".join(PackedStringArray(bad)))


#A ctx difficulty sets the posting at that difficulty inside the row's range, and a ctx keep that says no drops the
#built contract as KEPT_OUT.
static func _case_steer(res: Dictionary) -> void:
	GenTests.seed_issuers()
	var ctx: Dictionary = ContractFixtures.round_ctx(40, true)
	var type_name: String = ContractLibrary.contract_type_names()[0]
	var row: ContractData = (ctx["rows_by_type"][type_name] as Array[ContractData])[0].duplicate()
	row.issuer_type = "place"
	var only: Array[ContractData] = [row]
	ctx["rows_by_type"] = {type_name: only}
	ctx["level"] = 5
	ctx["difficulty"] = GenConstants.DIFF_MIN
	var seat: int = IssuerOpinion.ids_in_group(ContractBoard.group_of_word("place"))[0]
	var off: Array[String] = []
	var reasons: Dictionary = {}
	var made: int = 0
	var seen: Array[ContractData] = []
	for seed_value: int in range(1, 21):
		var entry: BoardEntry = GenPosting.generate_one(ctx, ContractBoard.new(), 0, TestFixtures.rng(seed_value), seat,
			[], {}, true)
		if entry == null:
			reasons[GenPosting.null_reason] = int(reasons.get(GenPosting.null_reason, 0)) + 1
			continue
		made += 1
		var low: ContractData = entry.contract.duplicate() as ContractData
		low.difficulty = GenConstants.DIFF_MIN
		ContractGenerator.clamp_to_row(low)
		if not is_equal_approx(entry.contract.difficulty, low.difficulty):
			off.append("seed %d %s d%.1f" % [seed_value, entry.contract.contract_name, entry.contract.difficulty])
	TestFixtures.check(res, "gen step: a ctx difficulty posts at it inside the row's range (%d of 20 made)" % made,
		made > 0 and off.is_empty(), "%s; nulls %s" % [", ".join(PackedStringArray(off)), str(reasons)])
	ctx["keep"] = func(contract: ContractData) -> bool:
		seen.append(contract)
		return false
	var posted: int = 0
	var dropped: int = 0
	for seed_value: int in range(1, 21):
		if GenPosting.generate_one(ctx, ContractBoard.new(), 0, TestFixtures.rng(seed_value), seat, [], {}, true) != null:
			posted += 1
		elif GenPosting.null_reason == GenPosting.KEPT_OUT:
			dropped += 1
	TestFixtures.check(res, "gen step: a keep that says no drops every built contract",
		posted == 0 and dropped > 0 and dropped == seen.size(), "%d posted, %d dropped, %d asked" % [posted, dropped,
			seen.size()])


static func _case_issuer(res: Dictionary) -> void:
	GenTests.seed_issuers()
	var now: int = TrynnCalendar.month_start_minute(TrynnCalendar.START_YEAR, 1)
	var rng: RandomNumberGenerator = TestFixtures.rng(37)
	var excluded: Array[int] = [0, 5, 12]
	var hit_excluded: int = 0
	for i: int in range(TRIALS):
		if excluded.has(GenIssuer.pick(excluded, now, rng)):
			hit_excluded += 1
	TestFixtures.check(res, "gen step: issuer excluded never picked", hit_excluded == 0,
		"%d of %d picks hit an excluded seat" % [hit_excluded, TRIALS])
	var picked: int = GenIssuer.pick(IssuerOpinion.ids(), now, rng)
	TestFixtures.check(res, "gen step: issuer all excluded", picked == -1, "pick read %d" % picked)
	IssuerOpinion.seats[9]["satisfaction"] = 0
	var floor_w: float = GenIssuer.weight(9, now)
	var want: float = GenConstants.ISSUER_MIN_WEIGHT * (GenConstants.ISSUER_GROUP_BASE + 0.5)
	TestFixtures.check(res, "gen step: issuer weight floor", is_equal_approx(floor_w, want),
		"satisfaction 0 weight %.4f (want %.4f)" % [floor_w, want])
	IssuerOpinion.seats[9]["satisfaction"] = 100
	IssuerOpinion.seats[10]["satisfaction"] = 10
	var pair: Array[int] = [9, 10]
	var none: Array[int] = []
	var high: int = 0
	var outside: int = 0
	for i: int in range(TRIALS):
		var id: int = GenIssuer.pick(none, now, rng, pair)
		if id == 9:
			high += 1
		elif id != 10:
			outside += 1
	TestFixtures.check(res, "gen step: issuer satisfaction weighs", high > TRIALS - high,
		"seat at 100 picked %d of %d against seat at 10" % [high, TRIALS])
	TestFixtures.check(res, "gen step: issuer only_ids honoured", outside == 0,
		"%d picks fell outside seats 9 and 10" % outside)
	GenTests.clear_issuers()


static func _case_type(res: Dictionary) -> void:
	var types: Array[String] = ["A", "B", "C"]
	var open_types: Array[String] = ["B", "C", "C"]
	var w: Dictionary = GenType.type_weights(types, open_types)
	var ok: bool = is_equal_approx(float(w["A"]), 1.0) and is_equal_approx(float(w["B"]), 0.25) \
		and is_equal_approx(float(w["C"]), 0.0625)
	TestFixtures.check(res, "gen step: type weights", ok, "0/1/2 open read %s" % str(w))
	var cooled: Dictionary = GenType.type_weights(types, open_types, {"A": 1.0, "C": 0.5})
	var cooled_ok: bool = is_equal_approx(float(cooled["A"]), 0.25) and is_equal_approx(float(cooled["B"]), 0.25) \
		and is_equal_approx(float(cooled["C"]), 0.03125)
	TestFixtures.check(res, "gen step: type weights with cooldown", cooled_ok, "cooled read %s" % str(cooled))
	var rng: RandomNumberGenerator = TestFixtures.rng(41)
	var long_row: ContractData = _row(30)
	var short_row: ContractData = _row(4)
	var forced_row: ContractData = _row(6)
	var rows: Array[ContractData] = [long_row, short_row]
	var forced: Array[ContractData] = [forced_row]
	var no_forced: Array[ContractData] = []
	var shorts: Array[ContractData] = [short_row]
	var forced_ok: bool = true
	var short_ok: bool = true
	var long_ok: bool = true
	var fallback_ok: bool = true
	for i: int in range(100):
		forced_ok = forced_ok and GenType.pick_row(rows, 0.5, forced, rng) == forced_row
		short_ok = short_ok and GenType.pick_row(rows, 0.8, no_forced, rng) == short_row
		long_ok = long_ok and GenType.pick_row(rows, 0.2, no_forced, rng) == long_row
		fallback_ok = fallback_ok and GenType.pick_row(shorts, 0.2, no_forced, rng) == short_row
	TestFixtures.check(res, "gen step: type forced rows win", forced_ok, "forced row always picked: %s" % forced_ok)
	TestFixtures.check(res, "gen step: type length preference", short_ok and long_ok,
		"long share 0.8 picks short: %s; 0.2 picks long: %s" % [short_ok, long_ok])
	TestFixtures.check(res, "gen step: type length fallback", fallback_ok, "no long row falls back: %s" % fallback_ok)
	var evented := ContractData.new()
	evented.assigned_primary_event = "P"
	evented.rolled_mishaps.append("M")
	var want: float = 2.0 + ContractLibrary.config().board_gap_hours
	var hours_ok: bool = is_equal_approx(GenType.row_hours(long_row), 30.0) \
		and is_equal_approx(GenType.row_hours(evented), want) and GenType.is_long(long_row) and not GenType.is_long(short_row)
	TestFixtures.check(res, "gen step: type row hours", hours_ok, "time 30 h read %.1f, two events read %.1f (want %.1f)"
		% [GenType.row_hours(long_row), GenType.row_hours(evented), want])
	var picks: Dictionary = {"A": 0, "B": 0, "C": 0}
	for i: int in range(TRIALS):
		var t: String = GenType.pick_type(w, rng)
		picks[t] = int(picks[t]) + 1
	TestFixtures.check(res, "gen step: type pick follows weights", int(picks["A"]) > int(picks["B"])
		and int(picks["B"]) > int(picks["C"]), "picks %s" % str(picks))


static func _case_match_rows(res: Dictionary) -> void:
	var row := ContractData.new()
	row.knowledge_boosts = {"Diplomacy": 15, "Medicine": 10}
	row.tool_boosts = {"Lockpick": 5}
	row.tradition_boosts = {"Faith": 5}
	var a: MercenaryData = _merc(5, "Diplomacy")
	var b: MercenaryData = _merc(5, "Diplomacy", "Lockpicks")
	var c: MercenaryData = _merc(5, "Medicine", "", "Faith")
	var pair: Array[MercenaryData] = [a, b]
	var trio: Array[MercenaryData] = [a, b, c]
	var two: int = GenMatch.matched_elements(row, pair)
	var four: int = GenMatch.matched_elements(row, trio)
	TestFixtures.check(res, "gen step: match elements count once", two == 2 and four == 4,
		"mercs a,b read %d (want 2), a,b,c read %d (want 4)" % [two, four])
	var bare := ContractData.new()
	var rows: Array[ContractData] = [row, bare]
	var matched: Array[ContractData] = GenMatch.matching_rows(rows, pair)
	TestFixtures.check(res, "gen step: match rows filter", matched.size() == 1 and matched[0] == row,
		"%d of 2 rows matched" % matched.size())


static func _case_difficulty(res: Dictionary) -> void:
	var rng: RandomNumberGenerator = TestFixtures.rng(53)
	var below: bool = true
	var above: bool = true
	var is_snapped: bool = true
	for i: int in range(TRIALS):
		var low: float = GenDifficulty.roll(2.0, 3.0, rng)
		var high: float = GenDifficulty.roll(2.0, 1.0, rng)
		below = below and low <= 2.0 and low >= GenConstants.DIFF_MIN
		above = above and high >= 2.0 and high <= GenConstants.DIFF_MAX
		is_snapped = is_snapped and is_equal_approx(fmod(low, GenConstants.DIFF_SNAP), 0.0) \
			and is_equal_approx(fmod(high, GenConstants.DIFF_SNAP), 0.0)
	TestFixtures.check(res, "gen step: difficulty roll side", below and above,
		"mean above centre stays at or below: %s; mean below stays at or above: %s" % [below, above])
	TestFixtures.check(res, "gen step: difficulty roll snap", is_snapped, "every roll on the 0.5 grid: %s" % is_snapped)
	var authored := ContractData.new()
	authored.difficulty = 4.5
	var kept: float = GenDifficulty.for_row(authored, 2.0, 1.0, rng)
	TestFixtures.check(res, "gen step: difficulty authored kept", is_equal_approx(kept, 4.5), "read %.1f" % kept)


static func _difficulty_text(contract: ContractData) -> String:
	return "null" if contract == null else "%.1f" % contract.difficulty


#Contracts.tsv Difficulty Min and Max hold the drawn, forced and Guild Ads difficulty; blank ends leave it alone.
static func _case_row_clamp(res: Dictionary) -> void:
	var row: ContractData = ContractLibrary.contract("Cat Stuck in Tree!").duplicate(true) as ContractData
	row.difficulty_min = 2.0
	row.difficulty_max = 2.5
	var drawn: ContractData = ContractGenerator.generate_row(row, 3, 5.0, "")
	TestFixtures.check(res, "gen step: row clamp draw", drawn != null and is_equal_approx(drawn.difficulty, 2.5),
		"given 5.0 on a 2.0 to 2.5 row read %s" % _difficulty_text(drawn))
	var previous: float = ContractGenerator.forced_difficulty
	ContractGenerator.forced_difficulty = 5.0
	var forced: ContractData = ContractGenerator.generate_row(row, 3, 0.0, "")
	ContractGenerator.forced_difficulty = previous
	TestFixtures.check(res, "gen step: row clamp forced", forced != null and is_equal_approx(forced.difficulty, 2.5),
		"forced 5.0 on a 2.0 to 2.5 row read %s" % _difficulty_text(forced))
	var open_row: ContractData = row.duplicate(true) as ContractData
	open_row.difficulty_min = 0.0
	open_row.difficulty_max = 0.0
	var kept: ContractData = ContractGenerator.generate_row(open_row, 3, 4.5, "")
	TestFixtures.check(res, "gen step: row clamp blank keeps", kept != null and is_equal_approx(kept.difficulty, 4.5),
		"given 4.5 on a blank row read %s" % _difficulty_text(kept))
	var cat: ContractData = ContractGenerator.generate_named("Cat Stuck in Tree!")
	TestFixtures.check(res, "gen step: row clamp cat", cat != null and is_equal_approx(cat.difficulty, 0.5),
		"cat row read %s" % _difficulty_text(cat))
	var pinned: Array[String] = ContractLibrary.pinned_names.duplicate()
	ContractLibrary.pinned_names = ["Cat Stuck in Tree!"]
	var types: Array[String] = ["Help"]
	var places: Array[String] = []
	var ads: ContractData = ContractGenerator.generate_for(types, places, 3.0, 4.0)
	ContractLibrary.pinned_names = pinned
	TestFixtures.check(res, "gen step: row clamp generate_for", ads != null and is_equal_approx(ads.difficulty, 0.5),
		"caller range 3.0 to 4.0 on the cat row read %s" % _difficulty_text(ads))


static func _case_event_branch(res: Dictionary) -> void:
	var row: ContractData = ContractLibrary.contract("Cat Stuck in Tree!").duplicate(true) as ContractData
	row.style = "event"
	row.completion = "event:Chase"
	row.primary_event_pool.clear()
	var built: ContractData = ContractGenerator.generate_row(row, 3, 2.0, "")
	var primary: String = built.assigned_primary_event if built != null else "null"
	TestFixtures.check(res, "gen step: event branch primary", primary == "Chase", "assigned %s" % primary)


static func _case_room(res: Dictionary) -> void:
	var board := ContractBoard.new()
	for status: String in [BoardEntry.STATUS_DRAFT, BoardEntry.STATUS_DRAFT, BoardEntry.STATUS_ACTIVE,
			BoardEntry.STATUS_SUCCEEDED, BoardEntry.STATUS_FAILED, BoardEntry.STATUS_EXPIRED, BoardEntry.STATUS_REJECTED]:
		board.entries.append(_entry(status))
	board.entries.append(_entry(BoardEntry.STATUS_DRAFT, 4))
	var open: int = GenRoom.open_postings(board)
	TestFixtures.check(res, "gen step: room counts drafts", open == 3, "2 own and 1 campaign draft read %d" % open)
	var room: int = GenRoom.room(board, 5)
	var floor_room: int = GenRoom.room(board, 2)
	TestFixtures.check(res, "gen step: room never below zero", room == 2 and floor_room == 0,
		"cap 5 room %d (want 2), cap 2 room %d (want 0)" % [room, floor_room])


#A round stepped with sliced on, every route pass and advance cut at SLICE_POPS pops, from a cold route state.
static func _sliced_round(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> Array:
	RouteMeasure.reset()
	var steps := DailyContractRound.Steps.new()
	steps.sliced = true
	steps.pops = SLICE_POPS
	steps.start(ctx, board, now, rng)
	var parked: int = 0
	while steps.step():
		parked += 1 if RouteMeasure.parked() else 0
	return [steps.out, parked]


static func _run_round(ctx: Dictionary, board: ContractBoard, now: int, rng: RandomNumberGenerator) -> Dictionary:
	RouteMeasure.reset()
	return DailyContractRound.run_with(ctx, board, now, rng)


static func _board_signs(board: ContractBoard) -> Array:
	var out: Array = []
	for entry: BoardEntry in board.pool.entries:
		out.append(GenTests.posting_sign(entry))
	for entry: BoardEntry in board.available():
		out.append(GenTests.posting_sign(entry))
	return out


#Three seeds of the round: the sliced board, counts and rng state equal those of run_with; then one sliced round on the
#frame budget prints its longest draw, route and posting steps.
static func _case_sliced_round(res: Dictionary) -> void:
	GenTests.seed_issuers()
	GenTune.apply_spec("LIKELY_MIN:1,LIKELY_MAX:1,CHAIN_DECAY:%s" % str(SLICE_DECAY))
	var now: int = GenTests.ROUND_NOW
	var ctx: Dictionary = ContractFixtures.round_ctx(5, true)
	var same: int = 0
	var parked: int = 0
	var posted: int = 0
	var why: String = ""
	for seed_value: int in [41, 42, 43]:
		var sliced_rng: RandomNumberGenerator = GenTests._seeded(seed_value)
		var sliced_board := ContractBoard.new()
		var got: Array = _sliced_round(ctx, sliced_board, now, sliced_rng)
		var whole_rng: RandomNumberGenerator = GenTests._seeded(seed_value)
		var whole_board := ContractBoard.new()
		var want: Dictionary = _run_round(ctx, whole_board, now, whole_rng)
		parked += int(got[1])
		posted += int(want["generated"])
		var equal: bool = got[0] == want and _board_signs(sliced_board) == _board_signs(whole_board) \
			and sliced_rng.state == whole_rng.state
		same += 1 if equal else 0
		if not equal and why.is_empty():
			why = " first miss seed %d: %s against %s" % [seed_value, str(got[0]), str(want)]
	var times: String = _step_times(ctx, now)
	TestFixtures.check(res, "daily round: a sliced round posts the board run_with posts", same == 3 and parked > 0
		and posted > 0, "%d of 3, %d parked steps, %d generated%s; %s" % [same, parked, posted, why, times])
	_case_board_change(res, ctx, now)
	GenTune.reset()
	RouteMeasure.reset()


#A posting turned down on the board between the draw step and the posting step of a sliced round leaves the held
#posting as drawn: route and finish read no board, so the next posting equals the one of the same round left alone.
static func _case_board_change(res: Dictionary, ctx: Dictionary, now: int) -> void:
	var signs: Array = []
	var turned: bool = false
	for change: bool in [false, true]:
		RouteMeasure.reset()
		var board := ContractBoard.new()
		var side_rng: RandomNumberGenerator = GenTests._seeded(9)
		var listed: BoardEntry = board.post_pooled(GenPosting.generate_one(ctx, board, now, side_rng,
			GenIssuer.pick([], now, side_rng)), now)
		var steps := DailyContractRound.Steps.new()
		steps.sliced = true
		steps.pops = SLICE_POPS
		steps.start(ctx, board, now, GenTests._seeded(41))
		while steps._draft.is_empty() and steps.step():
			pass
		var before: int = board.pool.entries.size()
		if change and listed != null:
			turned = board.reject(listed.id) and board.entry(listed.id) == null
		while not steps._draft.is_empty():
			steps.step()
		var posted: Array = []
		for entry: BoardEntry in board.pool.entries.slice(before):
			posted.append(GenTests.posting_sign(entry))
		signs.append(posted)
	TestFixtures.check(res, "daily round: a board change between draw and posting leaves the held posting as drawn",
		turned and not (signs[0] as Array).is_empty() and signs[0] == signs[1],
		"turned down %s, left alone %s, changed %s" % [str(turned), str(signs[0]), str(signs[1])])


#Longest step, and longest advance of a parked walk, of one sliced round on the frame budget, as text.
static func _step_times(ctx: Dictionary, now: int) -> String:
	RouteMeasure.reset()
	var steps := DailyContractRound.Steps.new()
	steps.sliced = true
	steps.start(ctx, ContractBoard.new(), now, GenTests._seeded(41))
	var longest: int = 0
	var advance: int = 0
	var busy: bool = true
	while busy:
		var advancing: bool = not steps._draft.is_empty() and RouteMeasure.parked()
		var t0: int = Time.get_ticks_usec()
		busy = steps.step()
		var spent: int = Time.get_ticks_usec() - t0
		longest = maxi(longest, spent)
		if advancing:
			advance = maxi(advance, spent)
	return "longest step %d usec, longest advance step %d usec" % [longest, advance]


#The floor posting of a sliced round with one free merc and no likely postings equals the run_with one.
static func _case_sliced_floor(res: Dictionary) -> void:
	GenTests.seed_issuers()
	GenTune.apply_spec("LIKELY_MIN:0,LIKELY_MAX:0")
	var now: int = GenTests.ROUND_NOW
	var ctx: Dictionary = ContractFixtures.round_ctx(5, true)
	GenTests._one_merc(ctx)
	var sliced_rng: RandomNumberGenerator = GenTests._seeded(7)
	var sliced_board := ContractBoard.new()
	var got: Array = _sliced_round(ctx, sliced_board, now, sliced_rng)
	var whole_rng: RandomNumberGenerator = GenTests._seeded(7)
	var whole_board := ContractBoard.new()
	var want: Dictionary = _run_round(ctx, whole_board, now, whole_rng)
	GenTune.reset()
	RouteMeasure.reset()
	TestFixtures.check(res, "daily round: the fallback posting of a sliced round equals the synchronous one",
		int(want["fallback"]) == 1 and got[0] == want and _board_signs(sliced_board) == _board_signs(whole_board)
		and sliced_rng.state == whole_rng.state, "sliced %s whole %s, %d parked steps" % [str(got[0]), str(want), got[1]])
