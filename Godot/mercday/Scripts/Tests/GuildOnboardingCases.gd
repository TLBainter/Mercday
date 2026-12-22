class_name GuildOnboardingCases

#Onboarding holder: flag state, step order and finishing, the new-game script flags, new-game start options and the
#guild identity the script writes.


static func run(res: Dictionary) -> void:
	var was: bool = Onboarding.enabled()
	_case_flag(res)
	_case_steps(res)
	_case_known_flag(res)
	_case_script_flags(res)
	_case_hooks(res)
	_case_dict(res)
	_case_identity(res)
	_case_start_opts(res)
	_case_reset_ends(res)
	_case_hire_money(res)
	Onboarding.set_enabled(was)
	Onboarding.end()
	GameState.start_new_game()


static func _case_flag(res: Dictionary) -> void:
	Onboarding.set_enabled(false)
	TestFixtures.check(res, "onboarding off reports no step", not Onboarding.enabled() and Onboarding.step() == &"",
		"step %s" % Onboarding.step())
	TestFixtures.check(res, "finish is refused while onboarding is off", not Onboarding.finish(Onboarding.STEP_PLACE_HALL),
		"")
	TestFixtures.check(res, "complete is false while onboarding is off", not Onboarding.complete(), "")
	Onboarding.set_enabled(true)
	TestFixtures.check(res, "onboarding on starts at the first step",
		Onboarding.enabled() and Onboarding.step() == Onboarding.STEPS[0], "step %s" % Onboarding.step())
	TestFixtures.check(res, "the first step places the hall", Onboarding.STEPS[0] == &"place_hall", "")


static func _case_steps(res: Dictionary) -> void:
	Onboarding.set_enabled(true)
	TestFixtures.check(res, "finishing a step other than the current one is refused", not Onboarding.finish(&"nothing"),
		"step %s" % Onboarding.step())
	TestFixtures.check(res, "step holds after a refused finish", Onboarding.step() == Onboarding.STEPS[0], "")
	for name: StringName in Onboarding.STEPS:
		TestFixtures.check(res, "finish %s is accepted in order" % name, Onboarding.finish(name), "")
	TestFixtures.check(res, "every step finished leaves no step and reports complete",
		Onboarding.step() == &"" and Onboarding.complete(), "step %s" % Onboarding.step())
	TestFixtures.check(res, "finish after completion is refused", not Onboarding.finish(Onboarding.STEP_PLACE_HALL), "")
	Onboarding.set_enabled(true)
	TestFixtures.check(res, "set_enabled starts the steps over", Onboarding.step() == Onboarding.STEPS[0], "")


static func _case_known_flag(res: Dictionary) -> void:
	TestFixtures.check(res, "the onboarding flag opens the GUI instead of the harness",
		HarnessHook.GUI_FLAGS.has(Onboarding.FLAG), "")
	var host_less: Array[String] = []
	for flag: String in ["--guildhall-tests", "--gui-guild-tests"]:
		var found: bool = false
		for row: Array in HarnessEntry._suite_flags(null):
			if str(row[0]) == flag:
				found = true
		if not found:
			host_less.append(flag)
	TestFixtures.check(res, "both guild suite flags are registered", host_less.is_empty(), "%s" % [host_less])
	TestFixtures.check(res, "the shots folder flag is a known harness flag", HarnessEntry.EXTRA_FLAGS.has("--shots-dir"), "")


static func _case_script_flags(res: Dictionary) -> void:
	Onboarding.end()
	TestFixtures.check(res, "an inactive script answers every flag with the fallback",
		not Onboarding.active() and Onboarding.flag(&"foot_only", 7) == 7, "")
	Onboarding.begin(true)
	TestFixtures.check(res, "begin fills the default flags",
		Onboarding.active() and Onboarding.walkthrough() and Onboarding.flag(&"loan_amount") == 500
		and Onboarding.flag(&"hall_minutes") == 1440 and (Onboarding.flag(&"lenders") as Array).size() == 1, "")
	Onboarding.set_flag(&"lit_tile", &"loans")
	Onboarding.set_enabled(true)
	Onboarding.set_enabled(false)
	TestFixtures.check(res, "set_enabled keeps the script flags", Onboarding.flag(&"lit_tile") == &"loans", "")
	Onboarding.begin(false)
	TestFixtures.check(res, "begin without the walkthrough fills the same flags",
		not Onboarding.walkthrough() and Onboarding.to_dict()["flags"] == Onboarding.default_flags(), "")
	Onboarding.end()
	TestFixtures.check(res, "end clears the flags and leaves the script",
		not Onboarding.active() and not Onboarding.walkthrough() and (Onboarding.to_dict()["flags"] as Dictionary).is_empty(),
		"")


static func _case_hooks(res: Dictionary) -> void:
	var calls: Array[int] = [0]
	var hook: Callable = func() -> void:
		calls[0] += 1
		Onboarding.set_flag(&"foot_only", Onboarding.flag(&"foot_only", false))
	Onboarding.begin(true)
	Onboarding.changed_hooks.append(hook)
	Onboarding.set_flag(&"foot_only", false)
	Onboarding.set_flag(&"foot_only", false)
	Onboarding.set_flag(&"loan_amount", 300)
	TestFixtures.check(res, "hooks run once per changed value and a same value write is quiet", calls[0] == 2,
		"calls %d" % calls[0])
	Onboarding.end()
	TestFixtures.check(res, "end runs the hooks", calls[0] == 3, "calls %d" % calls[0])
	Onboarding.changed_hooks.erase(hook)


static func _case_dict(res: Dictionary) -> void:
	Onboarding.begin(true)
	Onboarding.set_flag(&"roster", [4, 9])
	Onboarding.set_flag(&"sure_contract", &"c12")
	var saved: Dictionary = Onboarding.to_dict()
	Onboarding.end()
	var calls: Array[int] = [0]
	var hook: Callable = func() -> void: calls[0] += 1
	Onboarding.changed_hooks.append(hook)
	Onboarding.from_dict(saved)
	Onboarding.changed_hooks.erase(hook)
	TestFixtures.check(res, "a dict round trip restores every flag and calls the hooks once",
		Onboarding.to_dict() == saved and calls[0] == 1, "calls %d" % calls[0])
	Onboarding.end()


static func _case_identity(res: Dictionary) -> void:
	var pixels: PackedByteArray = PackedByteArray()
	pixels.resize(GuildIdentity.SIDE * GuildIdentity.SIDE)
	pixels.fill(3)
	GuildIdentity.set_guild_name("Iron Lot")
	GuildIdentity.set_logo(pixels)
	var stored: Dictionary = GuildIdentity.to_dict()
	var tex: ImageTexture = GuildIdentity.texture(1)
	TestFixtures.check(res, "the guild name and logo reach the identity dict",
		stored["guild_name"] == "Iron Lot" and stored["logo"] == pixels, "")
	TestFixtures.check(res, "the logo texture is 32 by 32", tex != null and tex.get_size() == Vector2(32, 32), "")
	TestFixtures.check(res, "the logo palette holds 32 colours", GuildIdentity.PALETTE.size() == 32, "")
	GuildIdentity.reset()


static func _case_start_opts(res: Dictionary) -> void:
	GameState.start_new_game({"mercs": 0, "bank": 0, "found_hall": false, "board": false})
	TestFixtures.check(res, "the walkthrough start has no notes, mercs, hall or postings",
		GameState.bank_notes == 0 and GameState.mercs.is_empty() and not GuildHallState.is_placed()
		and GameState.board.entries.is_empty(), "bank %d mercs %d postings %d" % [GameState.bank_notes,
		GameState.mercs.size(), GameState.board.entries.size()])
	GameState.start_new_game({"mercs": 0, "bank": 0, "found_hall": false, "board": true})
	TestFixtures.check(res, "the skip start has no notes or mercs and fills the board",
		GameState.bank_notes == 0 and GameState.mercs.is_empty() and not GameState.board.entries.is_empty(), "")
	GameState.start_new_game({})
	TestFixtures.check(res, "empty start options give the default start",
		GameState.bank_notes == GameState.START_BANK and GameState.mercs.size() == GameState.START_MERCS
		and not GameState.board.entries.is_empty(), "bank %d mercs %d" % [GameState.bank_notes, GameState.mercs.size()])


static func _case_reset_ends(res: Dictionary) -> void:
	Onboarding.begin(true)
	GameState.reset_campaign_state()
	TestFixtures.check(res, "the campaign reset ends the script", not Onboarding.active(), "")
	Onboarding.begin(true)
	var save_was: bool = SaveGame.enabled
	GameState.restore_campaign({})
	SaveGame.enabled = save_was
	TestFixtures.check(res, "a load without the onboarding section leaves the script finished", not Onboarding.active(),
		"")
	Onboarding.begin(true)
	Onboarding.set_flag(&"lit_tile", &"hiring")
	GameState.start_new_game()
	TestFixtures.check(res, "a new game after a running script keeps no flag",
		not Onboarding.active() and Onboarding.flag(&"lit_tile", &"none") == &"none", "")


static func _case_hire_money(res: Dictionary) -> void:
	GameState.start_new_game({"mercs": 0, "bank": 0, "found_hall": false, "board": false})
	GameState.bank_notes = 400
	var rows: Array[Array] = []
	for applicant: ApplicantData in PromotionsManager.applicants:
		var charge: int = PromotionsManager.hire_charge_for(applicant.ask)
		rows.append([charge, applicant.id, applicant.ask, applicant.level])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var table: PackedStringArray = []
	for row: Array in rows:
		table.append("ask %d level %d charge %d" % [row[2], row[3], row[0]])
	var listing: String = "; ".join(table)
	TestFixtures.check(res, "the walkthrough start pool holds the start applicants", rows.size() == HirePool.POOL_START,
		listing)
	if rows.size() < 2:
		return
	var both: bool = bool(PromotionsManager.can_hire(int(rows[0][1]), int(rows[0][2]))["ok"]) \
		and bool(PromotionsManager.can_hire(int(rows[1][1]), int(rows[1][2]))["ok"])
	TestFixtures.check(res, "the two cheapest start applicants fit 400 notes and both may be hired",
		int(rows[0][0]) + int(rows[1][0]) <= 400 and both, listing)
