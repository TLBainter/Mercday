class_name GuildParts

#Save section hall: the guild hall, its build jobs, the contract record, the issuer opinion and the guild identity.


static func register() -> void:
	SaveParts.register(&"hall", _write, _read, &"guild")
	for hook: Callable in [GuildIdentity.reset, CampaignProgress.reset]:
		if not GameState.game_started.is_connected(hook):
			GameState.game_started.connect(hook)


static func _write(ctx: SaveContext) -> Dictionary:
	return {
		"hall": GuildHallState.to_dict(),
		"build": GuildBuild.to_dict(),
		"record": SaveWalk.pack(GuildRecord.guild, ctx),
		"seats": SaveWalk.pack(IssuerOpinion.seats, ctx),
		"groups": SaveWalk.pack(IssuerOpinion.group_records, ctx),
		"identity": GuildIdentity.to_dict(),
	}


static func _read(data: Dictionary, ctx: SaveContext) -> void:
	GuildHallState.from_dict(data.get("hall", {}) as Dictionary)
	GuildBuild.from_dict(data.get("build", {}) as Dictionary)
	if GameState.clock != null:
		GuildConstruction.attach(GameState.clock)
	var record: Variant = SaveWalk.restore(data.get("record"), ctx)
	if record is GuildRecord:
		GuildRecord.guild = record
	var seats: Variant = SaveWalk.restore(data.get("seats", {}), ctx)
	if seats is Dictionary:
		IssuerOpinion.seats = seats
	else:
		ctx.problems.append("issuer seats are not a dictionary")
	var groups: Variant = SaveWalk.restore(data.get("groups", {}), ctx)
	if groups is Dictionary:
		IssuerOpinion.group_records = groups
	else:
		ctx.problems.append("issuer group records are not a dictionary")
	GuildIdentity.from_dict(data.get("identity", {}) as Dictionary)
