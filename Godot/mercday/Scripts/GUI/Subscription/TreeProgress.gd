class_name TreeProgress
extends RefCounted

#Owned tiers, progress and fees of the Customize tree: what each category box and requirement gate
#counts. None of it depends on where the tree draws anything.


#True when the upgrade counts towards this category box, following the metrics alias.
static func in_cat(id: String, cat: String) -> bool:
	if UpgradeDefs.in_category(id, cat):
		return true
	return String(TreeLayout.CAT_ALIAS.get(UpgradeDefs.category_of(id), "")) == cat


#The one category box an upgrade is billed to.
static func bill_cat(id: String) -> String:
	var billed: String = UpgradeDefs.bill_category(id)
	return String(TreeLayout.CAT_ALIAS.get(billed, billed))


static func cat_members(cat: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in UpgradeDefs.ORDER:
		if in_cat(id, cat):
			out.append(id)
	return out


#Owned tiers and total tiers over a list of upgrades.
static func tier_counts(ids: Array[String], tiers: Dictionary) -> Vector2i:
	var have: int = 0
	var total: int = 0
	for id: String in ids:
		var top: int = UpgradeDefs.tier_count(id)
		total += top
		have += mini(top, int(tiers.get(id, 0)))
	return Vector2i(have, total)


#Owned tiers and total tiers of one category box.
static func category_counts(cat: String, tiers: Dictionary) -> Vector2i:
	return tier_counts(cat_members(cat), tiers)


static func category_progress(cat: String, tiers: Dictionary) -> float:
	return _fraction(category_counts(cat, tiers))


static func category_done(cat: String, tiers: Dictionary) -> bool:
	return all_owned(category_counts(cat, tiers))


#True when owned meets total and there is something to own.
static func all_owned(counts: Vector2i) -> bool:
	return counts.y > 0 and counts.x >= counts.y


#The monthly fee of the upgrades billed to one category box.
static func category_fee(cat: String, tiers: Dictionary) -> int:
	var total: int = 0
	for id: String in UpgradeDefs.ORDER:
		if bill_cat(id) == cat:
			total += UpgradeDefs.monthly_of(id, int(tiers.get(id, 0)))
	return total


static func base_counts(tiers: Dictionary) -> Vector2i:
	return tier_counts(UpgradeDefs.ORDER, tiers)


static func base_progress(tiers: Dictionary) -> float:
	return _fraction(base_counts(tiers))


#Owned over total, 0 while there is nothing to own.
static func _fraction(counts: Vector2i) -> float:
	if counts.y <= 0:
		return 0.0
	return float(counts.x) / float(counts.y)


#How full a requirement is, 0 to 1.
static func gate_fraction(id: String, tiers: Dictionary) -> float:
	return need_fraction(UpgradeDefs.requirement_have(id, tiers), UpgradeDefs.requirement_need(id))


#have of need, capped at 1; a requirement that asks for nothing is full.
static func need_fraction(have: int, need: int) -> float:
	if need <= 0:
		return 1.0
	return float(mini(have, need)) / float(need)
