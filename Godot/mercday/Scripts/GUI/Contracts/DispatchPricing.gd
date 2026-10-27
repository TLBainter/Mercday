class_name DispatchPricing extends RefCounted

#The Dispatch Window's odds: the model a posting is priced on and a lineup's chance, where a lineup holds one
#uid per slot (0 for an empty slot) and roles holds each slot's role.


#A lone live merc is priced on HirePool's solo field so Dispatch and Hire agree; a model with no live merc rolls no
#events, so a merc hired while the window is open is priced afresh.
static func prepared_model(contract: ContractView) -> OddsModel:
	var live: Array[MercenaryData] = []
	for merc: MercenaryData in GameState.mercs:
		if merc != null and not merc.is_dead:
			live.append(merc)
	if live.size() == 1:
		return HirePool.solo_model(contract.contract, live[0])
	return OddsEstimator.prepare(contract.contract, GameState.mercs)


#Re-prices the roster against the prepared field, so the rivals are not redrawn and the odds do not jitter.
static func extend_model(model: OddsModel, contract: ContractView) -> OddsModel:
	if model == null or model.events.is_empty():
		return prepared_model(contract)
	for merc: MercenaryData in GameState.mercs:
		if merc != null and not merc.is_dead:
			OddsEstimator.extend(model, merc)
	return model


static func role_map(lineup: Array[int], roles: Array[String]) -> Dictionary:
	var out: Dictionary = {}
	for i: int in mini(lineup.size(), roles.size()):
		if lineup[i] != 0:
			out[lineup[i]] = roles[i]
	return out


#Slot 0 leads and every member rolls the steps of its slot's role.
static func chance_of(model: OddsModel, lineup: Array[int], roles: Array[String]) -> float:
	var members: Array[int] = []
	for uid: int in lineup:
		if uid != 0:
			members.append(uid)
	if model == null or members.is_empty():
		return 0.0
	return OddsEstimator.chance(model, members, lineup[0] if lineup[0] != 0 else -1, role_map(lineup, roles))


#The team chance with uid moved into slot.
static func chance_in(model: OddsModel, team: Array[int], roles: Array[String], uid: int, slot: int) -> float:
	var lineup: Array[int] = []
	lineup.assign(team)
	for i: int in lineup.size():
		if lineup[i] == uid:
			lineup[i] = 0
	lineup[slot] = uid
	return chance_of(model, lineup, roles)
