class_name CampaignParts

#Save sections options and progress, and the campaign half of the save list row.


static func register() -> void:
	SaveParts.register(&"options", _write_options, _read, &"options")
	SaveParts.register(&"progress", _write_progress, _read, &"progress")


static func meta_row() -> Dictionary:
	var debt: int = 0
	for loan: LoanData in FinanceManager.loans:
		debt += FinanceManager.payoff_amount(loan.id)
	var options: Dictionary = CampaignProgress.options
	var placed: bool = GuildHallState.is_placed()
	return {
		"guild_name": GuildIdentity.guild_name,
		"logo": GuildIdentity.logo.duplicate(),
		"plan": SubscriptionManager.plan_key(),
		"minute": CampaignClock.now(),
		"beaten": CampaignProgress.beaten,
		"playtime_s": CampaignProgress.playtime_s(),
		"nation": GuildHallState.nation_name() if placed else "",
		"settlement": GuildHallState.place_name() if placed else "",
		"difficulty": int(options.get("difficulty", 0)),
		"onboarding": bool(options.get("onboarding", false)),
		"debt": debt,
		"mercs": GameState.mercs.size(),
		"contracts_done": GameState.results.size(),
		"camera": WorldParts.camera_point(),
		"notes": "",
	}


static func _write_options(_ctx: SaveContext) -> Dictionary:
	return {"options": CampaignProgress.options.duplicate(true)}


static func _write_progress(_ctx: SaveContext) -> Dictionary:
	var out: Dictionary = CampaignProgress.to_dict()
	out.erase("options")
	return out


static func _read(data: Dictionary, _ctx: SaveContext) -> void:
	CampaignProgress.from_dict(data)
