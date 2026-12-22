class_name MercParts

#One file per merc (merc_<uid>) and the people section: roster order, the pool and the campaign knowledge.


static func register() -> void:
	SaveParts.register_family(&"merc_", _uids, _write_merc, _read_merc)
	SaveParts.register(&"people", _write_people, _read_people, &"world")


#Every merc with a uid the campaign holds: roster, pool, captives, applicants and the teams of runs out on contract.
static func all_mercs() -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	var held: Array = []
	held.append_array(GameState.mercs)
	held.append_array(MercPool.list())
	for record: Dictionary in MercPool.captives():
		held.append(record.get("merc"))
	held.append_array(PromotionsManager._applicant_mercs.values())
	for id: Variant in GameState.active_contracts:
		var item: BoardEntry = GameState.board.entry(int(id)) if GameState.board != null else null
		if item != null and item.scheduler != null and item.scheduler.run != null:
			held.append_array(item.scheduler.run.team)
	for merc: Variant in held:
		if merc is MercenaryData and (merc as MercenaryData).merc_uid > 0 and not out.has(merc):
			out.append(merc)
	return out


static func _uids() -> Array:
	var out: Array = []
	for merc: MercenaryData in all_mercs():
		out.append(merc.merc_uid)
	return out


static func _write_merc(key: String, ctx: SaveContext) -> Dictionary:
	var merc: MercenaryData = ctx.mercs_by_uid.get(int(key))
	if merc == null:
		ctx.problems.append("merc %s is not listed" % key)
		return {}
	return SaveWalk.pack_fields(merc, ctx)


#The merc is listed before its fields are read, so a reference to itself inside its own graph resolves.
static func _read_merc(key: String, data: Dictionary, ctx: SaveContext) -> void:
	var merc := MercenaryData.new()
	ctx.mercs_by_uid[int(key)] = merc
	SaveWalk.restore_fields(merc, data, ctx)


static func _write_people(ctx: SaveContext) -> Dictionary:
	var roster: Array = []
	for merc: MercenaryData in GameState.mercs:
		roster.append(merc.merc_uid)
	return {
		"roster": roster,
		"pool": SaveWalk.pack_fields(MercPool, ctx),
		"knowledge": SaveWalk.pack_fields(CampaignKnowledge, ctx),
	}


static func _read_people(data: Dictionary, ctx: SaveContext) -> void:
	var roster: Array[MercenaryData] = []
	for uid: Variant in data.get("roster", []):
		var merc: MercenaryData = ctx.mercs_by_uid.get(int(uid))
		if merc == null:
			ctx.problems.append("roster merc %s is missing" % str(uid))
		else:
			roster.append(merc)
	GameState.mercs.assign(roster)
	SaveWalk.restore_fields(MercPool, data.get("pool", {}), ctx)
	SaveWalk.restore_fields(CampaignKnowledge, data.get("knowledge", {}), ctx)
