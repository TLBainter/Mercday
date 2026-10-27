class_name StartingGear


#The ordinary melee weapons a starting merc can roll; the fallback draws from the same pool.
static func _starting_melee_pool() -> Array:
	return DataManager.weapons_ordinary_melee.filter(
		func(w: WeaponData) -> bool: return w.weapon_class != "Magical")


#The ordinary and common ranged weapons a starting merc can roll.
static func _starting_ranged_pool() -> Array[WeaponData]:
	var pool: Array[WeaponData] = []
	for w: WeaponData in DataManager.weapons_ordinary_ranged:
		if w.weapon_class != "Magical":
			pool.append(w)
	for w: WeaponData in DataManager.weapons_common_ranged:
		if w.weapon_class != "Magical":
			pool.append(w)
	return pool


#The armor a starting merc is strong enough to wear.
static func _starting_armor_pool(merc: MercenaryData) -> Array:
	var merc_vigor: int = int(merc.stats.get("vigor", 0))
	var pool: Array = []
	for a in DataManager.armor_ordinary_common:
		if a.vigor_requirement == 0 or merc_vigor >= a.vigor_requirement:
			pool.append(a)
	return pool


#The starting bundles a weapon can fire.
static func _compatible_ammo(w: WeaponData) -> Array:
	var pool: Array = []
	if w == null:
		return pool
	for a in DataManager.ammo_ordinary_common:
		if a.compatible.has(w.weapon_type):
			pool.append(a)
	return pool


#The lightest bundle a weapon can fire; 0 when it takes no ammo.
static func _lightest_ammo_weight(w: WeaponData) -> int:
	return _lightest_weight(_compatible_ammo(w))


#The lightest Weight in a pool of weapons, armor or ammo; 0 when the pool is empty.
static func _lightest_weight(pool: Array) -> int:
	if pool.is_empty():
		return 0
	var lightest: int = int(pool[0].weight)
	for item in pool:
		lightest = mini(lightest, int(item.weight))
	return lightest


#The lightest ranged weapon plus the lightest bundle it can fire.
static func _lightest_ranged_cost(pool: Array) -> int:
	var lightest: int = -1
	for w: WeaponData in pool:
		var cost: int = w.weight + _lightest_ammo_weight(w)
		if lightest < 0 or cost < lightest:
			lightest = cost
	return maxi(0, lightest)


#The pool entries light enough for the weight left.
static func _items_within(pool: Array, room: int) -> Array:
	var fits: Array = []
	for item in pool:
		if int(item.weight) <= room:
			fits.append(item)
	return fits


static func _has_weighted(pool: Array, weights: Dictionary) -> bool:
	for item: ItemData in pool:
		if float(weights.get(item.item_name, 0.0)) > 0.0:
			return true
	return false


#The pool entries with a positive tradition weight; the whole pool when none has one.
static func _weighted_only(pool: Array, weights: Dictionary) -> Array:
	var kept: Array = []
	for item: ItemData in pool:
		if float(weights.get(item.item_name, 0.0)) > 0.0:
			kept.append(item)
	return pool if kept.is_empty() else kept


#A weighted draw over the fitting items by name; uniform as before when no fitting item has a weight.
static func _weighted_item(fits: Array, weights: Dictionary) -> ItemData:
	if fits.is_empty():
		return null
	var picks: Dictionary = {}
	for item: ItemData in fits:
		var w: float = float(weights.get(item.item_name, 0.0))
		if w > 0.0:
			picks[item.item_name] = w
	if picks.is_empty():
		return fits[Rng.rand_int() % fits.size()] as ItemData
	var rng := RandomNumberGenerator.new()
	rng.seed = Rng.rand_int()
	var picked: String = ResolvedPool.weighted_pick(rng, picks)
	for item: ItemData in fits:
		if item.item_name == picked:
			return item as ItemData
	return fits[0] as ItemData


#The lightest cost of every category still in the draw, summed.
static func _lightest_total(lightest: Dictionary, categories: Array[String]) -> int:
	var total: int = 0
	for category: String in categories:
		total += int(lightest.get(category, 0))
	return total


#Drops a category's weighted reservation to its whole-pool lightest; false when it is already there or absent.
static func _lower_to_floor(lightest: Dictionary, floor_cost: Dictionary, category: String) -> bool:
	if int(lightest.get(category, 0)) <= int(floor_cost.get(category, 0)):
		return false
	lightest[category] = floor_cost[category]
	return true


#Draws armor, melee and ranged in a shuffled order, each fitted to the weight left.
static func step_gear(merc: MercenaryData) -> Array[String]:
	var limit: int = int(merc.stats.get("weight_limit", 0))
	var budget: int = limit - 1
	var gear: Dictionary = AppearanceRules.resolve(merc).gear
	var weapon_weights: Dictionary = gear.get("weapon", {})
	var armor_weights: Dictionary = gear.get("armor", {})
	var melee_pool: Array = _starting_melee_pool()
	var ranged_pool: Array[WeaponData] = _starting_ranged_pool()
	var armor_pool: Array = _starting_armor_pool(merc)
	#Weapon weights that name melee weapons alone keep a ranged weapon from taking the hand.
	if _has_weighted(melee_pool, weapon_weights) and not _has_weighted(ranged_pool, weapon_weights):
		ranged_pool.clear()
	var pools: Dictionary = {"melee": melee_pool, "ranged": ranged_pool, "armor": armor_pool}
	var weights: Dictionary = {"melee": weapon_weights, "ranged": weapon_weights, "armor": armor_weights}
	var lightest: Dictionary = {}
	var categories: Array[String] = _gear_reservations(pools, weights, budget, lightest)
	Rng.shuffle(categories)
	var picks: Dictionary = {}
	var order: Array[String] = []
	var carried: int = 0
	for i: int in range(categories.size()):
		var category: String = categories[i]
		var room: int = budget - carried - _lightest_total(lightest, categories.slice(i + 1))
		var added: int = _draw_category(category, pools[category], weights[category], room, picks)
		if added < 0:
			continue
		carried += added
		order.append(category)
	_equip_gear(merc, picks.get("melee"), picks.get("ranged"), picks.get("ammo"), picks.get("armor"))
	if categories.size() > 1 and Encumbrance.carried_weight(merc) >= limit:
		push_warning("MercGenerator: loadout %d/%d for %s" % [carried, limit, merc.merc_name])
	return order


#The categories with a pool, trimmed until their reservations fit the budget; fills lightest with each reservation.
static func _gear_reservations(pools: Dictionary, weights: Dictionary, budget: int, lightest: Dictionary) -> Array[String]:
	#lightest starts at each category's lightest weighted item; floor_cost holds the lightest of the whole pool.
	var floor_cost: Dictionary = {}
	var categories: Array[String] = []
	for category: String in ["armor", "melee", "ranged"]:
		var pool: Array = pools[category]
		if pool.is_empty():
			continue
		var cost: Callable = _lightest_ranged_cost if category == "ranged" else _lightest_weight
		categories.append(category)
		floor_cost[category] = cost.call(pool)
		lightest[category] = cost.call(_weighted_only(pool, weights[category]))
	#Armor and ranged weights give way before their category is dropped; melee weights give way only after both drop.
	while _lightest_total(lightest, categories) > budget:
		if _lower_to_floor(lightest, floor_cost, "ranged") or _lower_to_floor(lightest, floor_cost, "armor"):
			continue
		if categories.has("ranged"):
			categories.erase("ranged")
		elif categories.has("armor"):
			categories.erase("armor")
		elif not _lower_to_floor(lightest, floor_cost, "melee"):
			break
	return categories


#Draws one category into picks within room, ranged with a bundle of ammo; the weight added, or -1 when nothing fits.
static func _draw_category(category: String, pool: Array, weights: Dictionary, room: int, picks: Dictionary) -> int:
	var fits: Array = []
	if category == "ranged":
		for w: WeaponData in pool:
			if w.weight + _lightest_ammo_weight(w) <= room:
				fits.append(w)
	else:
		fits = _items_within(pool, room)
		if fits.is_empty() and category == "melee":
			fits = _items_within(pool, _lightest_weight(pool))
	if fits.is_empty():
		return -1
	var item: ItemData = _weighted_item(fits, weights)
	picks[category] = item
	if category != "ranged":
		return item.weight
	var ammo_fits: Array = _items_within(_compatible_ammo(item as WeaponData), room - item.weight)
	if ammo_fits.is_empty():
		return item.weight
	var ammo: AmmoData = ammo_fits[Rng.rand_int() % ammo_fits.size()] as AmmoData
	picks["ammo"] = ammo
	return item.weight + ammo.weight


#Puts the drawn gear on the merc; the melee weapon rides in the pack when a ranged one is held.
static func _equip_gear(merc: MercenaryData, melee_w: WeaponData, ranged_w: WeaponData,
		ammo_pick: AmmoData, armor_pick: ArmorData) -> void:
	if ranged_w != null:
		merc.equipped_weapon = ranged_w
		_load_starting_ammo(merc, ammo_pick)
		if melee_w != null:
			merc.inventory.append({"type": "weapon", "data": melee_w})
	elif melee_w != null:
		merc.equipped_weapon = melee_w
	if armor_pick == null:
		return
	wear_armor(merc, armor_pick)


#Puts the suit on and adds protected:<type> for each protection type the merc does not already have.
static func wear_armor(merc: MercenaryData, armor: ArmorData) -> void:
	merc.equipped_armor = armor
	for prot_type: String in armor.protection:
		var eff: String = "protected:" + prot_type.to_lower()
		if not merc.passive_effects.has(eff):
			merc.passive_effects.append(eff)


#Fills the chamber from the chosen bundle and keeps the rest in reserve.
static func _load_starting_ammo(merc: MercenaryData, chosen: AmmoData) -> void:
	var weapon := merc.equipped_weapon
	if weapon == null or chosen == null:
		return
	merc.ammo_loaded_type = chosen.item_name
	merc.ammo_loaded = chosen.amount if weapon.chamber <= 0 else mini(weapon.chamber, chosen.amount)
	var reserve: int = chosen.amount - merc.ammo_loaded
	if reserve > 0:
		merc.ammo_inventory[chosen.item_name] = reserve


#Trims the rounds carried to a cap over loaded plus reserve; a negative cap draws freely.
static func cap_carried_ammo(merc: MercenaryData, cap: int) -> void:
	if merc == null or cap < 0:
		return
	merc.ammo_loaded = mini(merc.ammo_loaded, cap)
	var room: int = cap - merc.ammo_loaded
	for ammo_name: String in merc.ammo_inventory.keys():
		var kept: int = mini(int(merc.ammo_inventory[ammo_name]), room)
		if kept <= 0:
			merc.ammo_inventory.erase(ammo_name)
			continue
		merc.ammo_inventory[ammo_name] = kept
		room -= kept


#Draws a random compatible bundle for the weapon in hand.
static func equip_starting_ammo(merc: MercenaryData) -> void:
	var pool: Array = _compatible_ammo(merc.equipped_weapon)
	if pool.is_empty():
		return
	_load_starting_ammo(merc, pool[Rng.rand_int() % pool.size()] as AmmoData)


#An NPC's armor, then one NPCs.tsv loadout; a ranged weapon put in hand first gets its starting ammo.
static func step_npc_gear(merc: MercenaryData, template: NPCTemplate) -> void:
	_npc_equip_armor(merc, template)

	if template.loadout_pool.is_empty():
		return
	var loadout: String = template.loadout_pool[Rng.rand_int() % template.loadout_pool.size()]
	if loadout == "None":
		return

	var slots: PackedStringArray = loadout.split("|")
	var first_ranged_equipped: bool = false
	for slot: String in slots:
		slot = slot.strip_edges()
		var parts: PackedStringArray = slot.split(" ")
		if parts.size() < 2:
			continue
		var slot_count: int = int(parts[0]) if parts[0].is_valid_int() else 1
		var slot_type: String = parts[1].to_lower()

		match slot_type:
			"melee":
				var candidates: Array[WeaponData] = _filter_weapon_pool(template.weapon_pool, false)
				_equip_from_candidates(merc, candidates, slot_count)
			"ranged":
				var candidates: Array[WeaponData] = _filter_weapon_pool(template.weapon_pool, true)
				if _equip_from_candidates(merc, candidates, slot_count):
					first_ranged_equipped = true

	if first_ranged_equipped:
		equip_starting_ammo(merc)


static func _filter_weapon_pool(weapon_pool: Array[String], want_ranged: bool) -> Array[WeaponData]:
	var result: Array[WeaponData] = []
	for w_name: String in weapon_pool:
		if w_name == "None":
			continue
		var w: WeaponData = DataManager.weapons.get(w_name, null) as WeaponData
		if w and w.is_ranged == want_ranged:
			result.append(w)
	return result


#Shuffles the candidates and takes count of them; true when the first went into an empty hand.
static func _equip_from_candidates(merc: MercenaryData, candidates: Array[WeaponData], count: int) -> bool:
	if candidates.is_empty():
		return false
	Rng.shuffle(candidates)
	var equipped_first: bool = false
	for i: int in range(mini(count, candidates.size())):
		var w: WeaponData = candidates[i]
		if merc.equipped_weapon == null:
			merc.equipped_weapon = w
			equipped_first = true
		else:
			merc.inventory.append({"type": "weapon", "data": w})
	return equipped_first


#One draw over the armor pool with each repeated "None" entry counted once, last.
static func _npc_equip_armor(merc: MercenaryData, template: NPCTemplate) -> void:
	var pool: Array[String] = []
	for a_name: String in template.armor_pool:
		if a_name != "None":
			pool.append(a_name)
	if template.armor_pool.has("None"):
		pool.append("None")
	if pool.is_empty():
		return

	var chosen: String = pool[Rng.rand_int() % pool.size()]
	if chosen == "None":
		return

	var armor: ArmorData = DataManager.armor.get(chosen, null) as ArmorData
	if not armor:
		return
	wear_armor(merc, armor)
