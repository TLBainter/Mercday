class_name CreatureGearTests

#Covers creature gear. Run: godot --headless --path . -- --creature-gear-tests

const DRAWS: int = 400
const ROLLS: int = 100


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "flag is registered with its file",
		HarnessEntry.suite_registered("--creature-gear-tests", "res://Scripts/Tests/CreatureGearTests.gd"), "--creature-gear-tests")
	_case_pressure(res)
	_case_weights(res)
	_case_tiers(res)
	_case_rows(res)
	_case_roll(res)
	_case_generator(res)
	_case_equip(res)
	return TestFixtures.summarize(res, "CREATURE_GEAR")


static func _case_pressure(res: Dictionary) -> void:
	TestFixtures.check(res, "pressure at level 0 and 1 star", is_equal_approx(CreatureGear.pressure(0, 1.0), 0.1),
		str(CreatureGear.pressure(0, 1.0)))
	TestFixtures.check(res, "level and stars weigh equally", is_equal_approx(CreatureGear.pressure(20, 2.5), 0.5),
		str(CreatureGear.pressure(20, 2.5)))
	TestFixtures.check(res, "pressure caps at 1", is_equal_approx(CreatureGear.pressure(120, 5.0), 1.0),
		str(CreatureGear.pressure(120, 5.0)))
	TestFixtures.check(res, "an unrolled difficulty reads as 2 stars",
		is_equal_approx(CreatureGear.pressure(4, 0.0), CreatureGear.pressure(4, 2.0)), str(CreatureGear.pressure(4, 0.0)))


static func _case_weights(res: Dictionary) -> void:
	TestFixtures.check(res, "pressure 0 gives the low anchor row", CreatureGear.tier_weights(0.0) == CreatureGear.LOW_WEIGHTS,
		str(CreatureGear.tier_weights(0.0)))
	TestFixtures.check(res, "pressure 1 gives the high anchor row", CreatureGear.tier_weights(1.0) == CreatureGear.HIGH_WEIGHTS,
		str(CreatureGear.tier_weights(1.0)))
	var mid: Array[float] = CreatureGear.tier_weights(0.5)
	var blended: bool = true
	for i: int in range(CreatureGear.TIERS.size()):
		blended = blended and is_equal_approx(mid[i], (CreatureGear.LOW_WEIGHTS[i] + CreatureGear.HIGH_WEIGHTS[i]) / 2.0)
	TestFixtures.check(res, "pressure 0.5 blends the anchors evenly", blended, str(mid))
	TestFixtures.check(res, "the tiers stop at Uncommon", CreatureGear.TIERS == ["None", "Ordinary", "Common", "Uncommon"])


static func _case_tiers(res: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	Rng.push(rng)
	var drawn: Dictionary = {}
	for i: int in range(DRAWS):
		var tier: int = CreatureGear.draw_tier(CreatureGear.tier_weights(0.0))
		drawn[tier] = int(drawn.get(tier, 0)) + 1
	var none_only: bool = true
	for i: int in range(DRAWS):
		none_only = none_only and CreatureGear.draw_tier([1.0, 0.0, 0.0, 0.0] as Array[float]) == 0
	Rng.pop()
	TestFixtures.check(res, "a zero weight tier is never drawn", not drawn.has(3), str(drawn))
	TestFixtures.check(res, "every weighted tier is drawn", drawn.has(0) and drawn.has(1) and drawn.has(2), str(drawn))
	TestFixtures.check(res, "an all None row draws None", none_only)
	var ordinary := WeaponData.new()
	ordinary.item_rarity = "Ordinary"
	var uncommon := WeaponData.new()
	uncommon.item_rarity = "Uncommon"
	TestFixtures.check(res, "a missing tier falls to the nearest lower held tier",
		CreatureGear.tier_rows([ordinary], 3) == [ordinary])
	TestFixtures.check(res, "a tier with nothing held below it is empty", CreatureGear.tier_rows([uncommon], 2).is_empty())
	TestFixtures.check(res, "the None tier holds nothing", CreatureGear.tier_rows([ordinary, uncommon], 0).is_empty())


#A weapon type with Mundane melee rows and none ranged, and one with Mundane ranged rows.
static func _types() -> Dictionary:
	var melee: Dictionary = {}
	var ranged: Dictionary = {}
	for weapon: Variant in DataManager.weapons.values():
		var w: WeaponData = weapon as WeaponData
		if w == null or w.weapon_class != CreatureGear.WEAPON_CLASS:
			continue
		if w.is_ranged:
			ranged[w.weapon_type] = true
		else:
			melee[w.weapon_type] = true
	var out: Dictionary = {"melee": "", "ranged": ""}
	for type_name: String in melee:
		if not ranged.has(type_name):
			out["melee"] = type_name
			break
	for type_name: String in ranged:
		out["ranged"] = type_name
		break
	return out


static func _def(pool: Array[String]) -> MonsterDef:
	var def := MonsterDef.new()
	def.kind = "Gear Test Brigand"
	def.creature_types.assign(["Hominid"])
	def.stat_weights = {"cognition": 1, "dexterity": 1, "vigor": 2, "wile": 1}
	def.weapon_pool = pool
	return def


static func _case_rows(res: Dictionary) -> void:
	var types: Dictionary = _types()
	var def: MonsterDef = _def([String(types["melee"]), String(types["ranged"])] as Array[String])
	var melee: Array[WeaponData] = CreatureGear.weapon_rows(def, false)
	var ranged: Array[WeaponData] = CreatureGear.weapon_rows(def, true)
	var split: bool = not melee.is_empty() and not ranged.is_empty()
	for w: WeaponData in melee:
		split = split and not w.is_ranged and w.weapon_class == CreatureGear.WEAPON_CLASS
	for w: WeaponData in ranged:
		split = split and w.is_ranged and w.weapon_class == CreatureGear.WEAPON_CLASS
	TestFixtures.check(res, "weapon rows are Mundane rows of the pool types split by reach", split, str(types))
	var weak: Array[ArmorData] = CreatureGear.armor_rows(0)
	var strong: Array[ArmorData] = CreatureGear.armor_rows(40)
	TestFixtures.check(res, "armor rows keep to the rows the Vigor allows", not weak.is_empty()
		and weak.all(func(a: ArmorData) -> bool: return a.vigor_requirement == 0) and strong.size() > weak.size(),
		"%d %d" % [weak.size(), strong.size()])


static func _case_roll(res: Dictionary) -> void:
	var types: Dictionary = _types()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	Rng.push(rng)
	var bare := Monster.new()
	var before: int = rng.state
	CreatureGear.roll(bare, _def([] as Array[String]), 10, 3.0)
	TestFixtures.check(res, "a row with no pool holds no gear and draws nothing", bare.gear_armor == null
		and bare.gear_melee == null and bare.gear_ranged == null and rng.state == before)
	var melee_only: MonsterDef = _def([String(types["melee"])] as Array[String])
	var fallback: bool = true
	var copies: bool = true
	var capped: bool = true
	var armored: bool = false
	for i: int in range(ROLLS):
		var m := Monster.new()
		m.stats = {"vigor": 40.0}
		CreatureGear.roll(m, melee_only, 40, 5.0)
		fallback = fallback and m.gear_ranged == DataManager.fight_weapon and m.gear_melee != null
		if m.gear_melee != DataManager.fight_weapon:
			copies = copies and not DataManager.weapons.values().has(m.gear_melee)
		for item: ItemData in [m.gear_armor, m.gear_melee]:
			capped = capped and (item == null or item == DataManager.fight_weapon
				or CreatureGear.TIERS.slice(1).has(item.item_rarity))
		armored = armored or m.gear_armor != null
	Rng.pop()
	TestFixtures.check(res, "an empty ranged slot takes the Fight weapon", fallback)
	TestFixtures.check(res, "a drawn weapon is a copy of its table row", copies)
	TestFixtures.check(res, "no drawn gear sits above Uncommon", capped)
	TestFixtures.check(res, "armor is drawn at high pressure", armored)
	TestFixtures.check(res, "an armor slot drawing None stays empty",
		CreatureGear.draw_slot(CreatureGear.armor_rows(40), [1.0, 0.0, 0.0, 0.0] as Array[float]) == null)


static func _case_generator(res: Dictionary) -> void:
	var types: Dictionary = _types()
	var def: MonsterDef = _def([String(types["melee"]), String(types["ranged"])] as Array[String])
	def.level_dice_shift = -1
	var m: Monster = MonsterGenerator.generate(def, 12, 4.0)
	TestFixtures.check(res, "the generator rolls gear and holds the melee draw", m.gear_melee != null
		and m.gear_ranged != null and m.equipped_weapon == m.gear_melee and m.weapon_drawn, str(m.gear_melee))
	TestFixtures.check(res, "the generator carries the level dice shift", m.level_dice_shift == -1, str(m.level_dice_shift))
	TestFixtures.check(res, "the generator fills HP after the gear roll",
		m.current_hp == int(m.stats.get("maximum_hit_points", 1)), "%d" % m.current_hp)
	var bare: Monster = MonsterGenerator.generate(_def([] as Array[String]), 12, 4.0)
	TestFixtures.check(res, "a row with no pool keeps the Fight weapon and wears nothing",
		bare.equipped_weapon == DataManager.fight_weapon and bare.equipped_armor == null
		and bare.inventory_weapons().is_empty(), str(bare.equipped_weapon))


#Generated creatures at high pressure, so most slots hold a drawn row.
static func _geared(def: MonsterDef, seed_value: int) -> Array[Monster]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	Rng.push(rng)
	var out: Array[Monster] = []
	for i: int in range(ROLLS):
		out.append(MonsterGenerator.generate(def, 40, 5.0))
	Rng.pop()
	return out


static func _case_equip(res: Dictionary) -> void:
	var types: Dictionary = _types()
	var held: bool = true
	var drawn: Monster = null
	var worn: bool = true
	var armored: Monster = null
	for m: Monster in _geared(_def([String(types["melee"])] as Array[String]), 23):
		held = held and m.equipped_weapon == m.gear_melee and m.weapon_drawn
		worn = worn and m.equipped_armor == m.gear_armor
		if drawn == null and m.gear_melee != DataManager.fight_weapon:
			drawn = m
		if armored == null and m.gear_armor != null:
			armored = m
	TestFixtures.check(res, "a pooled creature holds its melee draw", held and drawn != null
		and drawn.equipped_weapon != DataManager.fight_weapon, str(drawn))
	var tokens: bool = armored != null
	if armored != null:
		for prot: String in armored.gear_armor.protection:
			tokens = tokens and armored.passive_effects.has("protected:" + prot.to_lower())
	TestFixtures.check(res, "rolled armor is worn with its protection tokens", worn and tokens, str(armored))
	if drawn != null:
		var atk: Dictionary = AttackSystem.execute_attack(drawn, 0, 0, null, false, null)
		TestFixtures.check(res, "the creature attack rolls the held weapon dice",
			String(atk.get("dmg_formula", "")) == drawn.gear_melee.damage_formula_1
			and drawn.gear_melee.damage_formula_1 != "", str(atk.get("dmg_formula", "")))
	var keeps_melee: bool = true
	var carried: Monster = null
	for m: Monster in _geared(_def([String(types["ranged"])] as Array[String]), 29):
		keeps_melee = keeps_melee and m.equipped_weapon == DataManager.fight_weapon and m.weapon_drawn
		if carried == null and m.gear_ranged != DataManager.fight_weapon:
			carried = m
	TestFixtures.check(res, "a ranged-only draw keeps bare hands in hand", keeps_melee)
	TestFixtures.check(res, "a ranged draw is carried with its starting ammo", carried != null
		and carried.inventory_weapons().has(carried.gear_ranged)
		and (carried.ammo_loaded > 0 or StartingGear._compatible_ammo(carried.gear_ranged).is_empty()), str(carried))
