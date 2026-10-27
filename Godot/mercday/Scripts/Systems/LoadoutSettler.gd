class_name LoadoutSettler


static func _drop_candidate(merc: MercenaryData, c: Dictionary) -> void:
	var slot: String = str(c["slot"])
	if slot == "equipped":
		merc.equipped_weapon = null
		merc.weapon_drawn = false
		merc.ammo_loaded = 0
		merc.ammo_loaded_type = ""
		if merc.offhand_weapon != null:
			merc.equipped_weapon = merc.offhand_weapon
			merc.offhand_weapon = null
			merc.weapon_drawn = true
		elif DataManager.fight_weapon != null:
			merc.equipped_weapon = DataManager.fight_weapon
			merc.weapon_drawn = true
		return
	if slot == "offhand":
		merc.offhand_weapon = null
		return
	if slot == "inventory":
		var target: WeaponData = c["weapon"] as WeaponData
		for entry: Dictionary in merc.inventory:
			if entry.get("type") == "weapon" and entry.get("data") == target:
				merc.inventory.erase(entry)
				return
		return
	var ammo_name: String = str(c["ammo"])
	var data: AmmoData = DataManager.ammo.get(ammo_name, null) as AmmoData
	var reserve: int = int(merc.ammo_inventory.get(ammo_name, 0))
	var per_bundle: int = maxi(1, data.amount) if data != null else 1
	var left: int = reserve - mini(per_bundle, reserve)
	if left <= 0:
		merc.ammo_inventory.erase(ammo_name)
	else:
		merc.ammo_inventory[ammo_name] = left


#Drops what costs more burden than it is worth until the merc is back under its Weight Limit.
static func settle(merc: MercenaryData) -> Array[String]:
	var lines: Array[String] = []
	if merc == null or merc.is_dead or not merc.stats.has("weight_limit"):
		return lines
	var dropped: bool = false
	while true:
		var over: int = Encumbrance.over_by(merc)
		if over < 0:
			break
		var pick: Dictionary = LoadoutDecision.next_drop(merc, over)
		if pick.is_empty():
			break
		_drop_candidate(merc, pick)
		StatCalculator.refresh(merc)
		dropped = true
		lines.append(LoadoutDecision.drop_line(merc, pick))
	if dropped or Encumbrance.over_by(merc) >= 0:
		lines.append(Encumbrance.line(merc))
	return lines
