class_name PriceLookupCases

#TraitTests price cases: a team's cost modifiers discount the legs of their category and no other fare.

const TARGETS := 48
const TARGET_KM_STEP := 53
const TARGET_MINUTES_STEP := 90
const CREW := 2
const MERC_MIN := 1
const CARAVAN_KM := 2000.0
const HORSE_KM := 1000.0
const TRAIN_KM := 1500.0
const AIR_KM := 1200.0
const FOOT_DAYS := 4
const CARAVAN_BASE := 140
const HORSE_BASE := 100
const TRAIN_BASE := 750
const AIR_BASE := 840
const FOOT_BASE := 8
const LAND_CUT := "cost:land_travel:-25%"
const AIR_CUT := "cost:air_travel:-20%"
const DEEP_CUT := "cost:land_travel:-90%"
const SEA_CUT := "cost:sea_travel:-25%"
const CARAVAN_CUT := 105
const HORSE_CUT := 75
const AIR_CUT_FARE := 672
const DEEP_FLOOR := 35
const HORSE_DEEP := 25
const SMALL_QUARTER := 10
const SMALL_BASE := 40
const TINY_BASE := 3
const MANY_HEADS := 12
const FEW_HEADS := 5
const FARE_KEYS: Array[String] = ["foot", "caravan", "horse", "train", "airship"]


static func run(res: Dictionary) -> void:
	_case_no_modifier(res)
	_case_other_category(res)
	_case_category_only(res)
	_case_best_single(res)
	_case_clamp(res)
	_case_row(res)


static func _team(dsls: Array[String]) -> Array[MercenaryData]:
	var team: Array[MercenaryData] = []
	for i: int in dsls.size():
		var merc: MercenaryData = TestFixtures.level_merc("Haggler %d" % i, false)
		if dsls[i] != "":
			TraitDSL.apply_dsl_to_merc(merc, dsls[i])
		team.append(merc)
	return team


static func _leg(key: String, km: float, minutes: int = 0) -> Dictionary:
	return {"rate_key": key, "km": km, "minutes": minutes}


static func _mixed_legs() -> Array[Dictionary]:
	var legs: Array[Dictionary] = [_leg("caravan", CARAVAN_KM), _leg("horse", HORSE_KM), _leg("train", TRAIN_KM),
		_leg("airship", AIR_KM), _leg("foot", 0.0, FOOT_DAYS * CampaignClock.MINUTES_PER_DAY)]
	return legs


static func _chain(legs: Array, team: Array) -> int:
	return DispatchLogic.chain_fare(legs, CREW, MERC_MIN, team)


static func _single(key: String, legs: Array, team: Array) -> int:
	var one: Array[Dictionary] = []
	for leg: Dictionary in legs:
		if String(leg["rate_key"]) == key:
			one.append(leg)
	return _chain(one, team)


#Compares the bare fare with the fare for team over every mode and target on the three fare paths; the result holds
#the fares checked, the fares changed and the sum of the bare fares.
static func _sweep(team: Array) -> Vector3i:
	var checked: int = 0
	var changed: int = 0
	var total: int = 0
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		for i: int in TARGETS:
			var km: int = TARGET_KM_STEP * (i + 1)
			var minutes: int = TARGET_MINUTES_STEP * (i + 1)
			var legs: Array[Dictionary] = [_leg(String(mode["key"]), float(km), minutes)]
			var pairs: Array[Vector2i] = [
				Vector2i(DispatchLogic.travel_cost(mode, CREW, MERC_MIN, km, minutes),
					DispatchLogic.travel_cost(mode, CREW, MERC_MIN, km, minutes, team)),
				Vector2i(DispatchLogic.side_fare(mode, [], CREW, MERC_MIN, km, minutes),
					DispatchLogic.side_fare(mode, [], CREW, MERC_MIN, km, minutes, team)),
				Vector2i(DispatchLogic.side_fare(mode, legs, CREW, MERC_MIN, km, minutes),
					DispatchLogic.side_fare(mode, legs, CREW, MERC_MIN, km, minutes, team))]
			for pair: Vector2i in pairs:
				checked += 1
				total += pair.x
				if pair.x != pair.y:
					changed += 1
	return Vector3i(checked, changed, total)


static func _case_no_modifier(res: Dictionary) -> void:
	var sweep: Vector3i = _sweep(_team(["", ""]))
	var want: int = GuiTypes.TRAVEL_MODES.size() * TARGETS * 3
	TestFixtures.check(res, "price: no modifier leaves every fare as billed (all modes, 48 targets)",
		sweep.x == want and sweep.y == 0 and sweep.z > 0, "%d fares checked of %d, %d changed, bare sum %d" % [sweep.x,
		want, sweep.y, sweep.z])


static func _case_other_category(res: Dictionary) -> void:
	var team: Array[MercenaryData] = _team([SEA_CUT, ""])
	var sweep: Vector3i = _sweep(team)
	var legs: Array[Dictionary] = _mixed_legs()
	var same: bool = true
	for key: String in FARE_KEYS:
		same = same and _single(key, legs, team) == _single(key, legs, [])
	TestFixtures.check(res, "price: a modifier no leg's category holds leaves every fare at its bare amount",
		sweep.y == 0 and same and PriceLookup.modifier(team, "sea_travel") == -25.0,
		"%d of %d changed, sea modifier %s" % [sweep.y, sweep.x, str(PriceLookup.modifier(team, "sea_travel"))])


static func _case_category_only(res: Dictionary) -> void:
	var legs: Array[Dictionary] = _mixed_legs()
	var land: Array[MercenaryData] = _team([LAND_CUT, ""])
	var bare: Dictionary = {}
	var cut: Dictionary = {}
	for key: String in FARE_KEYS:
		bare[key] = _single(key, legs, [])
		cut[key] = _single(key, legs, land)
	var bases: bool = bare["caravan"] == CARAVAN_BASE and bare["horse"] == HORSE_BASE and bare["train"] == TRAIN_BASE \
		and bare["airship"] == AIR_BASE and bare["foot"] == FOOT_BASE
	TestFixtures.check(res, "price: the bare fares of the mixed chain are the sheet rates",
		bases, "caravan %d horse %d train %d airship %d foot %d" % [bare["caravan"], bare["horse"], bare["train"],
		bare["airship"], bare["foot"]])
	TestFixtures.check(res, "price: -25% on a category discounts only legs of that category",
		cut["caravan"] == CARAVAN_CUT and cut["horse"] == HORSE_CUT and cut["train"] == TRAIN_BASE
		and cut["airship"] == AIR_BASE and cut["foot"] == FOOT_BASE,
		"caravan %d horse %d train %d airship %d foot %d" % [cut["caravan"], cut["horse"], cut["train"], cut["airship"],
		cut["foot"]])
	var whole: int = CARAVAN_BASE + HORSE_BASE + TRAIN_BASE + AIR_BASE + FOOT_BASE
	var whole_cut: int = CARAVAN_CUT + HORSE_CUT + TRAIN_BASE + AIR_BASE + FOOT_BASE
	var air: Array[MercenaryData] = _team(["", AIR_CUT])
	TestFixtures.check(res, "price: a chain bills each leg group at its own category",
		_chain(legs, []) == whole and _chain(legs, land) == whole_cut
		and _chain(legs, air) == whole - AIR_BASE + AIR_CUT_FARE,
		"bare %d land %d air %d" % [_chain(legs, []), _chain(legs, land), _chain(legs, air)])
	var caravan_mode: Dictionary = GuiTypes.travel_mode("caravan")
	var side: int = DispatchLogic.side_fare(caravan_mode, [], CREW, MERC_MIN, int(CARAVAN_KM), -1, land)
	TestFixtures.check(res, "price: a side without legs takes the discount of its mode",
		side == CARAVAN_CUT, "side %d want %d" % [side, CARAVAN_CUT])


static func _case_best_single(res: Dictionary) -> void:
	var mixed: Array[MercenaryData] = _team(["cost:land_travel:-10%", LAND_CUT, ""])
	var twins: Array[MercenaryData] = _team([LAND_CUT, LAND_CUT])
	var legs: Array[Dictionary] = _mixed_legs()
	var one: int = _single("caravan", legs, mixed)
	var two: int = _single("caravan", legs, twins)
	TestFixtures.check(res, "price: best single modifier, no stacking",
		PriceLookup.modifier(mixed, "land_travel") == -25.0 and PriceLookup.modifier(twins, "land_travel") == -25.0
		and one == CARAVAN_CUT and two == CARAVAN_CUT,
		"mixed %s twins %s fares %d %d" % [str(PriceLookup.modifier(mixed, "land_travel")),
		str(PriceLookup.modifier(twins, "land_travel")), one, two])
	var surcharge: Array[MercenaryData] = _team(["cost:land_travel:10%", ""])
	TestFixtures.check(res, "price: a member with no modifier keeps a surcharge from applying to the team",
		PriceLookup.modifier(surcharge, "land_travel") == 0.0 and PriceLookup.apply(CARAVAN_BASE, surcharge, "land_travel")
		== CARAVAN_BASE, "modifier %s" % str(PriceLookup.modifier(surcharge, "land_travel")))
	var every: Array[MercenaryData] = _team(["cost:land_travel:10%", "cost:land_travel:20%"])
	TestFixtures.check(res, "price: a surcharge held by every member never raises a fare",
		PriceLookup.modifier(every, "land_travel") == 10.0 and PriceLookup.apply(CARAVAN_BASE, every, "land_travel")
		== CARAVAN_BASE and _single("caravan", _mixed_legs(), every) == CARAVAN_BASE,
		"modifier %s fare %d" % [str(PriceLookup.modifier(every, "land_travel")), _single("caravan", _mixed_legs(), every)])
	var none: Array[MercenaryData] = []
	TestFixtures.check(res, "price: an empty team and an empty category carry no modifier",
		PriceLookup.modifier(none, "land_travel") == 0.0 and PriceLookup.modifier(mixed, "") == 0.0
		and PriceLookup.apply(CARAVAN_BASE, none, "land_travel") == CARAVAN_BASE,
		"empty %s" % str(PriceLookup.modifier(none, "land_travel")))


static func _case_clamp(res: Dictionary) -> void:
	var deep: Array[MercenaryData] = _team([DEEP_CUT])
	var floored: int = PriceLookup.apply(CARAVAN_BASE, deep, "land_travel", 1)
	var quarter: int = PriceLookup.apply(SMALL_BASE, deep, "land_travel", 1)
	var by_heads: int = PriceLookup.apply(SMALL_BASE, deep, "land_travel", MANY_HEADS)
	var by_base: int = PriceLookup.apply(TINY_BASE, deep, "land_travel", FEW_HEADS)
	TestFixtures.check(res, "price: clamp floor",
		floored == DEEP_FLOOR and quarter == SMALL_QUARTER and by_heads == MANY_HEADS and by_base == TINY_BASE,
		"quarter of base %d of %d, small base %d, head floor %d, base cap %d" % [floored, CARAVAN_BASE, quarter,
		by_heads, by_base])
	var legs: Array[Dictionary] = _mixed_legs()
	var caravan: int = _single("caravan", legs, deep)
	var horse: int = _single("horse", legs, deep)
	var chain: int = _chain(legs, deep)
	TestFixtures.check(res, "price: the clamp holds on a chained fare",
		caravan == DEEP_FLOOR and horse == HORSE_DEEP and chain == DEEP_FLOOR + HORSE_DEEP + TRAIN_BASE + AIR_BASE + FOOT_BASE,
		"caravan %d horse %d chain %d" % [caravan, horse, chain])


static func _case_row(res: Dictionary) -> void:
	var td: TraitData = DataManager.traits.get("Naval Haggle", null) as TraitData
	if td == null:
		TestFixtures.check(res, "price: Naval Haggle discounts sea travel", false, "Traits.tsv row is not in the library")
		return
	var merc: MercenaryData = TestFixtures.level_merc("Boatman", false)
	TraitDSL.apply_dsl_to_merc(merc, td.effect_dsl)
	var team: Array[MercenaryData] = [merc]
	var sea: float = PriceLookup.modifier(team, "sea_travel")
	TestFixtures.check(res, "price: Naval Haggle discounts sea travel",
		sea == -25.0 and PriceLookup.modifier(team, "land_travel") == 0.0, "sea %s" % str(sea))
	var keys: Dictionary = {}
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		keys[String(mode["key"])] = PriceLookup.category_of(String(mode["key"]))
	TestFixtures.check(res, "price: every paid mode but teleport has a category",
		keys["foot"] == "foot_travel" and keys["caravan"] == "land_travel" and keys["horse"] == "land_travel"
		and keys["train"] == "rail_travel" and keys["airship"] == "air_travel" and keys["teleport"] == "",
		str(keys))
