class_name CreatureGear

#Rolls the armor, melee and ranged gear of a creature whose sheet row names a weapon pool. One pressure value from
#the creature level and the contract stars blends two anchor weight rows over TIERS; each slot draws a tier, then a
#uniform pick from that tier. A tier the slot does not hold falls to the nearest lower tier it holds, down to None.

const SCALE: float = 40.0
const TIERS: Array[String] = ["None", "Ordinary", "Common", "Uncommon"]
#Tier weights at pressure 0 and at pressure 1, in TIERS order.
const LOW_WEIGHTS: Array[float] = [40.0, 50.0, 10.0, 0.0]
const HIGH_WEIGHTS: Array[float] = [0.0, 30.0, 40.0, 30.0]
const WEAPON_CLASS: String = "Mundane"


#Level and stars at equal weight, each over SCALE and capped at 1.
static func pressure(level: int, difficulty: float) -> float:
	var stars: float = MonsterLevel.stars_of(difficulty)
	return 0.5 * clampf(level / SCALE, 0.0, 1.0) + 0.5 * clampf(stars * 8.0 / SCALE, 0.0, 1.0)


static func tier_weights(at: float) -> Array[float]:
	var out: Array[float] = []
	for i: int in range(TIERS.size()):
		out.append(lerpf(LOW_WEIGHTS[i], HIGH_WEIGHTS[i], clampf(at, 0.0, 1.0)))
	return out


#Index into TIERS drawn in proportion to weights.
static func draw_tier(weights: Array[float]) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += w
	var drawn: float = Rng.rand_float() * total
	for i: int in range(weights.size()):
		drawn -= weights[i]
		if drawn < 0.0:
			return i
	return weights.size() - 1


#The rows of tier, or of the nearest lower tier holding any; empty when only None remains.
static func tier_rows(rows: Array, tier: int) -> Array:
	for t: int in range(tier, 0, -1):
		var held: Array = rows.filter(func(item: ItemData) -> bool: return item.item_rarity == TIERS[t])
		if not held.is_empty():
			return held
	return []


#Mundane Weapons.tsv rows of the pool's types, melee or ranged.
static func weapon_rows(def: MonsterDef, ranged: bool) -> Array[WeaponData]:
	var out: Array[WeaponData] = []
	for type_name: String in def.weapon_pool:
		for w: WeaponData in MonsterRowParser.weapon_type_rows(type_name):
			if w.weapon_class == WEAPON_CLASS and w.is_ranged == ranged and not out.has(w):
				out.append(w)
	return out


#Armor.tsv rows a creature of this Vigor can wear.
static func armor_rows(vigor: int) -> Array[ArmorData]:
	var out: Array[ArmorData] = []
	for a: Variant in DataManager.armor.values():
		var armor: ArmorData = a as ArmorData
		if armor != null and (armor.vigor_requirement == 0 or vigor >= armor.vigor_requirement):
			out.append(armor)
	return out


#One slot's draw: a tier, then a uniform pick; null when the draw lands on None or no lower tier holds rows.
static func draw_slot(rows: Array, weights: Array[float]) -> ItemData:
	var held: Array = tier_rows(rows, draw_tier(weights))
	if held.is_empty():
		return null
	return held[Rng.rand_range_i(0, held.size() - 1)]


#Writes gear_armor, gear_melee and gear_ranged on m; a row with no pool draws nothing and uses no random draw.
#An empty weapon slot takes the Fight weapon and an empty armor slot stays empty.
static func roll(m: Monster, def: MonsterDef, level: int, difficulty: float) -> void:
	m.gear_armor = null
	m.gear_melee = null
	m.gear_ranged = null
	if def.weapon_pool.is_empty():
		return
	var weights: Array[float] = tier_weights(pressure(level, difficulty))
	m.gear_armor = draw_slot(armor_rows(int(m.stats.get("vigor", 0))), weights) as ArmorData
	m.gear_melee = _weapon(draw_slot(weapon_rows(def, false), weights))
	m.gear_ranged = _weapon(draw_slot(weapon_rows(def, true), weights))


#Puts the rolled gear on m as a merc carries it: the melee weapon drawn in hand, a ranged weapon carried with its
#starting ammo, the armor worn with its protection tokens. Weapon and armor perks stay inert.
static func equip(m: Monster) -> void:
	if m.gear_armor != null:
		StartingGear.wear_armor(m, m.gear_armor)
	if m.gear_melee != null:
		m.equipped_weapon = m.gear_melee
		m.weapon_drawn = true
	if m.gear_ranged == null or m.gear_ranged.is_virtual:
		return
	m.inventory.append({"type": "weapon", "data": m.gear_ranged})
	var held: WeaponData = m.equipped_weapon
	m.equipped_weapon = m.gear_ranged
	StartingGear.equip_starting_ammo(m)
	StartingGear.cap_carried_ammo(m, m.max_ammo)
	m.equipped_weapon = held


static func _weapon(drawn: ItemData) -> WeaponData:
	if drawn == null:
		return DataManager.fight_weapon
	return WeaponData.instance_copy(drawn as WeaponData)
