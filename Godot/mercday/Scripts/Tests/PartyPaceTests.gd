class_name PartyPaceTests

#Party climb or fly pace: the capable reader, rider burden, carrier spare and the exact carry assignment.
#Run: godot --headless --path . -- --pace-tests


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_capable(res)
	_case_trait_pace(res)
	_case_all_capable(res)
	_case_no_carrier(res)
	_case_spare_edge(res)
	_case_assignment(res)
	_case_heavy_rider(res)
	_case_carrier_gear(res)
	_case_burden(res)
	_case_order(res)
	_case_skipped(res)
	return TestFixtures.summarize(res, "PACE")


#A merc with only the stats the rule reads: size, weight limit and the two paces.
static func _merc(uid: int, size: int, limit: int, climb: int = 0, fly: int = 0) -> MercenaryData:
	var m := MercenaryData.new()
	m.merc_uid = uid
	m.merc_name = "M%d" % uid
	m.stats = {"size": size, "weight_limit": limit, "climb": climb, "fly": fly}
	return m


static func _weapon(weight: int) -> WeaponData:
	var w := WeaponData.new()
	w.item_name = "Load%d" % weight
	w.weapon_type = "Sword"
	w.weight = weight
	w.damage_formula_1 = "1d4"
	return w


static func _armor(weight: int) -> ArmorData:
	var a := ArmorData.new()
	a.item_name = "Coat%d" % weight
	a.weight = weight
	return a


static func _riders(burdens: Array, first_uid: int) -> Array:
	var out: Array = []
	for i: int in burdens.size():
		out.append(_merc(first_uid + i, int(burdens[i]), 0))
	return out


static func _carriers(spares: Array, first_uid: int) -> Array:
	var out: Array = []
	for i: int in spares.size():
		out.append(_merc(first_uid + i, 1, int(spares[i]), 1))
	return out


static func _text(got: Dictionary) -> String:
	return "exempt %s limiting %d pairs %s" % [str(got["exempt"]), int(got["limiting_uid"]), str(got["pairs"])]


static func _case_capable(res: Dictionary) -> void:
	TestFixtures.check(res, "a climb pace is capable", PartyPace.capable(_merc(1, 1, 0, 1, 0)))
	TestFixtures.check(res, "a fly pace is capable", PartyPace.capable(_merc(2, 1, 0, 0, 1)))
	TestFixtures.check(res, "climb and fly together are capable", PartyPace.capable(_merc(3, 1, 0, 1, 1)))
	TestFixtures.check(res, "neither pace is not capable", not PartyPace.capable(_merc(4, 1, 0)))
	TestFixtures.check(res, "a null member is not capable", not PartyPace.capable(null))


#Cling grants climbing_pace through the real Traits.tsv row and the stat refresh.
static func _case_trait_pace(res: Dictionary) -> void:
	var cling: TraitData = DataManager.traits.get("Cling", null) as TraitData
	TestFixtures.check(res, "the Cling trait row is loaded", cling != null)
	if cling == null:
		return
	var m := MercenaryData.new()
	m.merc_uid = 7
	m.max_stats = {"max_vigor": 8, "max_dexterity": 8, "max_cognition": 8, "max_wile": 8, "size": 1}
	m.luck_roll = 5.0
	m.stats = {"level": 5}
	m.stats = StatCalculator.calculate_all(m)
	m.stats_baseline = StatCalculator.calculate_all(m)
	var before: bool = PartyPace.capable(m)
	m.perks.append(cling)
	StatCalculator.refresh(m)
	TestFixtures.check(res, "a trait-granted climb pace counts", not before and PartyPace.capable(m),
		"before %s, climb %s" % [str(before), str(m.stats.get("climb"))])


static func _case_all_capable(res: Dictionary) -> void:
	var got: Dictionary = PartyPace.exempt(_carriers([0, 0, 0], 1))
	TestFixtures.check(res, "an all-capable party is exempt with no pairs",
		bool(got["exempt"]) and int(got["limiting_uid"]) == -1 and (got["pairs"] as Array).is_empty(), _text(got))


static func _case_no_carrier(res: Dictionary) -> void:
	var got: Dictionary = PartyPace.exempt(_riders([1], 4))
	TestFixtures.check(res, "one rider and no carrier is not exempt",
		not bool(got["exempt"]) and int(got["limiting_uid"]) == 4 and (got["pairs"] as Array).is_empty(), _text(got))


static func _case_spare_edge(res: Dictionary) -> void:
	var rider := _merc(2, 1, 0)
	rider.equipped_weapon = _weapon(2)
	var got: Dictionary = PartyPace.exempt([_merc(1, 1, 3, 1), rider])
	TestFixtures.check(res, "a spare equal to the burden carries",
		bool(got["exempt"]) and str(got["pairs"]) == str([[1, 2]]), _text(got))
	got = PartyPace.exempt([_merc(1, 1, 2, 1), rider])
	TestFixtures.check(res, "a spare one under the burden does not carry",
		not bool(got["exempt"]) and int(got["limiting_uid"]) == 2, _text(got))


static func _case_assignment(res: Dictionary) -> void:
	var got: Dictionary = PartyPace.exempt(_carriers([4, 3], 1) + _riders([3, 2, 2], 3))
	TestFixtures.check(res, "spares 4 and 3 carry burdens 3, 2 and 2",
		bool(got["exempt"]) and str(got["pairs"]) == str([[2, 3], [1, 4], [1, 5]]), _text(got))
	got = PartyPace.exempt(_carriers([3, 3], 1) + _riders([2, 2, 2], 3))
	TestFixtures.check(res, "spares 3 and 3 cannot carry burdens 2, 2 and 2",
		not bool(got["exempt"]) and int(got["limiting_uid"]) == 3 and (got["pairs"] as Array).is_empty(),
		_text(got))
	got = PartyPace.exempt(_carriers([5], 1) + _riders([2, 3], 2))
	TestFixtures.check(res, "one carrier takes two riders within its spare",
		bool(got["exempt"]) and str(got["pairs"]) == str([[1, 2], [1, 3]]), _text(got))


static func _case_heavy_rider(res: Dictionary) -> void:
	var got: Dictionary = PartyPace.exempt(_carriers([3, 4], 1) + _riders([1, 5], 3))
	TestFixtures.check(res, "a rider heavier than every spare is not carried",
		not bool(got["exempt"]) and int(got["limiting_uid"]) == 4, _text(got))


static func _case_carrier_gear(res: Dictionary) -> void:
	var carrier := _merc(1, 1, 3, 1)
	var party: Array = [carrier, _merc(2, 2, 0)]
	var light: bool = bool(PartyPace.exempt(party)["exempt"])
	carrier.equipped_armor = _armor(2)
	var got: Dictionary = PartyPace.exempt(party)
	TestFixtures.check(res, "gear on the carrier lowers its spare and stops the carry",
		light and PartyPace.spare(carrier) == 1 and not bool(got["exempt"]), "light %s, %s" % [str(light), _text(got)])


static func _case_burden(res: Dictionary) -> void:
	var rider := _merc(1, 2, 0)
	rider.equipped_weapon = _weapon(3)
	TestFixtures.check(res, "the burden counts size and gear", PartyPace.burden(rider) == 5,
		"expected 2 + 3 = 5, got %d" % PartyPace.burden(rider))


static func _permutations(items: Array) -> Array:
	if items.size() <= 1:
		return [items.duplicate()]
	var out: Array = []
	for i: int in items.size():
		var rest: Array = items.duplicate()
		var head: Variant = rest.pop_at(i)
		for tail: Array in _permutations(rest):
			out.append([head] + tail)
	return out


static func _case_order(res: Dictionary) -> void:
	var sets: Array = [
		_carriers([4, 3], 1) + _riders([3, 2, 2], 3),
		_carriers([3, 3], 1) + _riders([2, 2, 2], 3),
		_carriers([4, 4], 1) + _riders([2, 2], 3),
	]
	for party: Array in sets:
		var want: String = _text(PartyPace.exempt(party))
		var same: bool = true
		for order: Array in _permutations(party):
			var got: String = _text(PartyPace.exempt(order))
			if got != want:
				same = false
				want += " / " + got
				break
		TestFixtures.check(res, "every input order gives the same pairs and limiting uid", same, want)


static func _case_skipped(res: Dictionary) -> void:
	var dead_rider := _merc(3, 1, 0)
	dead_rider.is_dead = true
	var got: Dictionary = PartyPace.exempt([_merc(1, 1, 0, 1), null, dead_rider])
	TestFixtures.check(res, "null and dead riders are skipped",
		bool(got["exempt"]) and (got["pairs"] as Array).is_empty(), _text(got))
	var dead_carrier := _merc(1, 1, 9, 1)
	dead_carrier.is_dead = true
	got = PartyPace.exempt([dead_carrier, _merc(2, 1, 0)])
	TestFixtures.check(res, "a dead carrier carries nobody",
		not bool(got["exempt"]) and int(got["limiting_uid"]) == 2, _text(got))
	got = PartyPace.exempt([])
	TestFixtures.check(res, "an empty party is not exempt",
		not bool(got["exempt"]) and int(got["limiting_uid"]) == -1 and (got["pairs"] as Array).is_empty(), _text(got))
	got = PartyPace.exempt([null, dead_rider])
	TestFixtures.check(res, "a party left empty after skipping is not exempt",
		not bool(got["exempt"]) and int(got["limiting_uid"]) == -1 and (got["pairs"] as Array).is_empty(), _text(got))
