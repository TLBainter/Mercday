class_name PartyPace

#Whether a party crosses off-path ground at the climb pace: every living member climbs or flies,
#or each member who cannot rides one capable carrier whose spare weight holds it.


static func capable(merc: Battler) -> bool:
	if merc == null:
		return false
	return int(merc.stats.get("climb", 0)) > 0 or int(merc.stats.get("fly", 0)) > 0


#A rider weighs its Size plus its carried gear.
static func burden(rider: Battler) -> int:
	return int(rider.stats.get("size", 1)) + Encumbrance.carried_weight(rider)


#What a carrier takes on top of its own gear.
static func spare(carrier: Battler) -> int:
	return maxi(0, Encumbrance.weight_limit(carrier) - Encumbrance.carried_weight(carrier))


#{exempt, limiting_uid, pairs}. limiting_uid is -1 when exempt, else the heaviest rider (lowest uid on a tie).
#pairs holds [carrier_uid, rider_uid] per carried rider of an exempt party, in rider uid order.
#Null and dead members are skipped; an empty party is not exempt.
static func exempt(party: Array) -> Dictionary:
	var riders: Array[Battler] = []
	var carriers: Array[Battler] = []
	for member: Variant in party:
		if not (member is Battler):
			continue
		var merc: Battler = member
		if merc.is_dead:
			continue
		if capable(merc):
			carriers.append(merc)
		else:
			riders.append(merc)
	var out: Dictionary = {"exempt": false, "limiting_uid": -1, "pairs": []}
	if riders.is_empty():
		out["exempt"] = not carriers.is_empty()
		return out
	riders.sort_custom(_uid_less)
	carriers.sort_custom(_uid_less)
	var burdens: Array[int] = []
	var heaviest: int = 0
	for i: int in riders.size():
		burdens.append(burden(riders[i]))
		if burdens[i] > burdens[heaviest]:
			heaviest = i
	var left: Array[int] = []
	for carrier: Battler in carriers:
		left.append(spare(carrier))
	var assign: Array[int] = []
	assign.resize(riders.size())
	if not _fits(burdens, left) or not _place(0, burdens, left, assign):
		out["limiting_uid"] = riders[heaviest].campaign_uid()
		return out
	var pairs: Array = []
	for i: int in riders.size():
		pairs.append([carriers[assign[i]].campaign_uid(), riders[i].campaign_uid()])
	out["exempt"] = true
	out["pairs"] = pairs
	return out


static func _uid_less(a: Battler, b: Battler) -> bool:
	return a.campaign_uid() < b.campaign_uid()


static func _fits(burdens: Array[int], spares: Array[int]) -> bool:
	if spares.is_empty():
		return false
	var total_burden: int = 0
	var total_spare: int = 0
	for b: int in burdens:
		total_burden += b
	for s: int in spares:
		total_spare += s
	return burdens.max() <= spares.max() and total_burden <= total_spare


#Depth first: rider i tries each carrier in uid order against what that carrier has left.
static func _place(i: int, burdens: Array[int], left: Array[int], assign: Array[int]) -> bool:
	if i == burdens.size():
		return true
	for c: int in left.size():
		if burdens[i] > left[c]:
			continue
		left[c] -= burdens[i]
		assign[i] = c
		if _place(i + 1, burdens, left, assign):
			return true
		left[c] += burdens[i]
	return false
