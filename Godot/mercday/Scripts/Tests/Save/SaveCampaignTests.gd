extends RefCounted

#A started campaign packed, restored and packed again: section campaign, the restore order, the signal order, the
#generator state, a clean second start and a manual slot loaded through SaveGame, inline and driven a frame per step.

const DAY_MINUTES: int = 1440
const SLOT_LIMIT: int = 1048576

static var _heard: Array[String] = []
static var _roster_at_load: int = -1
#One {frame, row, held} entry per step of the last driven run.
static var _steps_seen: Array[Dictionary] = []
static var _failures: Array[String] = []


static func _note_step(_index: int, _count: int, row: StringName) -> void:
	_steps_seen.append({"frame": Engine.get_process_frames(), "row": row, "held": GameState.is_time_held(),
		"armed": FrameSlicer.is_armed()})


static func _note_failure(_slot: String, reason: String) -> void:
	_failures.append(reason)


#Every part file packed, keyed by file in SaveParts order, less the wall-clock play time.
static func _pack_all() -> Dictionary:
	SaveRefs.rebuild()
	var out: Dictionary = {}
	for file: StringName in SaveParts.files():
		var pack: Dictionary = SaveParts.write_file(file, SaveContext.new())
		for section: Variant in pack:
			if pack[section] is Dictionary:
				(pack[section] as Dictionary).erase("played_before_s")
		out[file] = pack
	return out


static func _pack_diff(before: Dictionary, after: Dictionary) -> String:
	if var_to_bytes(before) == var_to_bytes(after):
		return ""
	var diff: PackedStringArray = SaveKit.diff(before, after)
	return "; ".join(diff.slice(0, 5)) if not diff.is_empty() else "same values, other bytes"


#Searches every open posting's trips now, so a pack is not taken between two frames of the trip warmer.
static func _settle_trips() -> void:
	if GameState.trip_warmer == null:
		return
	GameState.trip_warmer.queue_board(GameState.board)
	await GameState.trip_warmer.drain(LoadPace.new())


static func _drive(steps: Array[LoadStep]) -> void:
	_steps_seen.clear()
	var pace := LoadPace.new(Engine.get_main_loop() as SceneTree)
	pace.step_started.connect(_note_step)
	await pace.run(steps)


#The rows, frames and clock holds of the last driven run; empty when every check holds.
static func _step_faults() -> PackedStringArray:
	var out := PackedStringArray()
	for i: int in _steps_seen.size():
		var seen: Dictionary = _steps_seen[i]
		if StringName(seen["row"]) == &"":
			out.append("step %d has no row" % i)
		if i > 0 and int(seen["frame"]) <= int(_steps_seen[i - 1]["frame"]):
			out.append("step %d shares a frame with step %d" % [i, i - 1])
		if i > 0 and not bool(seen["held"]):
			out.append("step %d runs with the clock free" % i)
	return out


#A slot loaded driven, a frame between steps, ends in the state an inline load of the same slot packs to.
static func _case_driven_load(res: Dictionary) -> void:
	SaveGame._on_game_started()
	SaveGame.enabled = true
	var slot: String = SaveGame.save_manual("")
	SaveGame.load_slot(slot)
	await _settle_trips()
	var inline: Dictionary = _pack_all()
	await _drive(SaveGame.load_steps(slot))
	await _settle_trips()
	var faults: PackedStringArray = _step_faults()
	TestFixtures.check(res, "a driven load restores its slot", SaveGame.load_ok and SaveGame.enabled)
	TestFixtures.check(res, "a driven load puts a frame between steps, names a row and holds the clock throughout",
		faults.is_empty() and _steps_seen.size() > 2, "; ".join(faults.slice(0, 4)))
	TestFixtures.check(res, "a driven load lets the clock go once it ends", not GameState.is_time_held())
	TestFixtures.check(res, "a driven load packs to the bytes of an inline load of the same slot",
		_pack_diff(inline, _pack_all()) == "", _pack_diff(inline, _pack_all()))


#A damaged slot fails once in the read, before any restore step, with the inline reason and the campaign untouched.
static func _case_driven_damaged(res: Dictionary) -> void:
	SaveGame._on_game_started()
	SaveGame.enabled = true
	var slot: String = SaveGame.save_manual("")
	for name: String in DirAccess.get_files_at(SaveLayout.slot_dir(slot)):
		if name.begins_with("guild."):
			var f: FileAccess = FileAccess.open(SaveLayout.slot_dir(slot).path_join(name), FileAccess.READ_WRITE)
			f.seek(f.get_length() / 2)
			var byte: int = f.get_8()
			f.seek(f.get_length() / 2)
			f.store_8(byte ^ 0xFF)
			f.close()
	await _settle_trips()
	var before: Dictionary = _pack_all()
	_failures.clear()
	SaveGame.failed.connect(_note_failure)
	var inline_ok: bool = SaveGame.load_slot(slot)
	var inline_failures: Array[String] = _failures.duplicate()
	_failures.clear()
	_heard.clear()
	var on_start := _hear.bind("game_started")
	GameState.game_started.connect(on_start)
	await _drive(SaveGame.load_steps(slot))
	GameState.game_started.disconnect(on_start)
	SaveGame.failed.disconnect(_note_failure)
	TestFixtures.check(res, "a damaged slot fails inline and driven with the same reason, once each",
		not inline_ok and not SaveGame.load_ok and inline_failures.size() == 1 and _failures == inline_failures,
		"inline %s driven %s" % [inline_failures, _failures])
	TestFixtures.check(res, "a damaged slot fails before the restore starts and leaves the campaign as it was",
		_heard.is_empty() and _pack_diff(before, _pack_all()) == "", "%s %s" % [_heard, _pack_diff(before, _pack_all())])
	TestFixtures.check(res, "a damaged slot leaves auto-save on and the clock free",
		SaveGame.enabled and not GameState.is_time_held())


#A slot read_slot already read loads driven from that read, so its files are not read a second time.
static func _case_kept_read(res: Dictionary) -> void:
	SaveGame._on_game_started()
	SaveGame.enabled = true
	var slot: String = SaveGame.save_manual("")
	SaveGame.read_slot(slot)
	var dir: String = SaveLayout.slot_dir(slot)
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	await _drive(SaveGame.load_steps(slot))
	TestFixtures.check(res, "a driven load restores from the read read_slot kept for the same slot", SaveGame.load_ok)


#A driven load started while a sliced settle waits out a frame lets the settle end before the campaign resets, and
#ends in the state an inline load of the same slot packs to.
static func _case_load_during_settle(res: Dictionary) -> void:
	SaveGame._on_game_started()
	SaveGame.enabled = true
	var slot: String = SaveGame.save_manual("")
	SaveGame.load_slot(slot)
	var inline: Dictionary = _pack_all()
	var now: int = CampaignClock.now()
	var board: ContractBoard = GameState.board
	if board.entries.is_empty():
		TestFixtures.check(res, "a driven load waits out a settle in flight", false, "no posting to copy")
		return
	var model: BoardEntry = board.entries[0]
	for i: int in GameStateTests.SLICE_ENTRIES:
		var entry := BoardEntry.new()
		entry.id = board.next_id
		board.next_id += 1
		entry.contract = model.contract
		entry.issuer_id = model.issuer_id
		entry.issuer = model.issuer
		entry.status = BoardEntry.STATUS_ACTIVE
		var busy := GameStateTests.BusyScheduler.new()
		busy.next_minute = now + 1
		entry.scheduler = busy
		board.entries.append(entry)
	var settled: Array[bool] = [false]
	var settle := func() -> void:
		await GameState.process_until(now + 3 * CampaignClock.MINUTES_PER_HOUR)
		settled[0] = true
	settle.call()
	var in_flight: bool = FrameSlicer.is_armed() and not settled[0]
	await _drive(SaveGame.load_steps(slot))
	var armed: Array[int] = []
	for i: int in range(1, _steps_seen.size()):
		if bool(_steps_seen[i]["armed"]):
			armed.append(i)
	TestFixtures.check(res, "a driven load waits out a settle in flight before its second step",
		in_flight and settled[0] and armed.is_empty() and SaveGame.load_ok,
		"in flight %s settled %s armed at steps %s ok %s" % [in_flight, settled[0], armed, SaveGame.load_ok])
	TestFixtures.check(res, "a driven load after a settle packs to the bytes of an inline load of the same slot",
		_pack_diff(inline, _pack_all()) == "", _pack_diff(inline, _pack_all()))


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	SaveKit.clear_scratch()
	SaveKit.scratch_root()
	SaveGame.set_process(false)
	var census: PackedStringArray = SaveWalk.census(GameState.get_script())
	TestFixtures.check(res, "gamestate_census_clean", census.is_empty(), "; ".join(census))
	TestFixtures.new_game()
	TestFixtures.fund_budget(1350)
	await GameState.process_until(CampaignClock.now() + 2 * DAY_MINUTES)
	_case_round_trip(res)
	await _case_strict_failure(res)
	_case_views_at_load(res)
	_case_second_start(res)
	_case_seats_guard(res)
	_case_no_new_game(res)
	await _case_manual_slot(res)
	await _case_driven_load(res)
	await _case_driven_damaged(res)
	await _case_kept_read(res)
	await _case_load_during_settle(res)
	SaveGame._on_game_started()
	SaveGame.enabled = false
	SaveGame.set_process(true)
	SaveKit.clear_scratch()
	return TestFixtures.summarize(res, "SAVE CAMPAIGN")


static func _pack() -> Dictionary:
	SaveRefs.rebuild()
	return SaveParts.write_file(&"guild", SaveContext.new())


static func _hear(name: String) -> void:
	_heard.append(name)


static func _note_roster() -> void:
	_roster_at_load = GameState.roster.size()


static func _merc_reader(_data: Variant, _ctx: SaveContext) -> void:
	GameState.mercs.append(MercGenerator.generate(0))


static func _probe_reader(_data: Variant, ctx: SaveContext) -> void:
	ctx.problems.append("probe section refused")


static func _case_round_trip(res: Dictionary) -> void:
	var before: Dictionary = _pack()
	TestFixtures.check(res, "campaign_section_packed", before.has(&"campaign"), str(before.keys()))
	var rng_state: int = GameState._round_rng.state
	var bank: int = GameState.bank_notes
	_heard.clear()
	var on_start := _hear.bind("game_started")
	var on_load := _hear.bind("game_loaded")
	var on_views := _hear.bind("views_refreshed")
	GameState.game_started.connect(on_start)
	GameState.game_loaded.connect(on_load)
	GameState.views_refreshed.connect(on_views)
	GameState.strict_restore = true
	var ok: bool = GameState.restore_campaign({&"guild": {&"campaign": before[&"campaign"]}})
	GameState.strict_restore = false
	GameState.game_started.disconnect(on_start)
	GameState.game_loaded.disconnect(on_load)
	GameState.views_refreshed.disconnect(on_views)
	TestFixtures.check(res, "restore_returns_true", ok, "; ".join(GameState.load_problems))
	TestFixtures.check(res, "restore_no_problems", GameState.load_problems.is_empty())
	TestFixtures.check(res, "restore_starts_once", _heard.count("game_started") == 1, str(_heard))
	var order: Array[String] = []
	for name: String in _heard:
		if not order.has(name):
			order.append(name)
	TestFixtures.check(res, "restore_signal_order", order == ["game_started", "game_loaded", "views_refreshed"],
		str(_heard))
	TestFixtures.check(res, "restore_marks_started", GameState.started)
	TestFixtures.check(res, "restore_turns_auto_save_on", SaveGame.enabled)
	TestFixtures.check(res, "restore_time_released", not GameState.is_time_held())
	TestFixtures.check(res, "generator_state_equal", GameState._round_rng.state == rng_state)
	TestFixtures.check(res, "bank_notes_equal", GameState.bank_notes == bank, "%d vs %d" % [GameState.bank_notes, bank])
	var diff: PackedStringArray = SaveKit.diff(before, _pack())
	TestFixtures.check(res, "campaign_pack_equal_after_restore", diff.is_empty(), "; ".join(diff.slice(0, 5)))


#A section that puts a merc back: the roster view holds it when game_loaded fires.
static func _case_views_at_load(res: Dictionary) -> void:
	var campaign: Dictionary = _pack()[&"campaign"]
	SaveParts.register(&"save_probe", func(_ctx: SaveContext) -> Dictionary: return {}, _merc_reader)
	_roster_at_load = -1
	GameState.game_loaded.connect(_note_roster)
	var ok: bool = GameState.restore_campaign({&"guild": {&"campaign": campaign}, &"save_probe": {&"save_probe": {}}})
	GameState.game_loaded.disconnect(_note_roster)
	SaveParts._entries.remove_at(SaveParts._find(&"save_probe"))
	TestFixtures.check(res, "views_built_before_game_loaded", ok and _roster_at_load == 1, str(_roster_at_load))


#A section whose reader reports a problem: strict mode refuses the save, leaves auto-save off and time running. Driven,
#the fresh campaign it falls back to announces game_started a handler per slice.
static func _case_strict_failure(res: Dictionary) -> void:
	var campaign: Dictionary = _pack()[&"campaign"]
	SaveParts.register(&"save_probe", func(_ctx: SaveContext) -> Dictionary: return {}, _probe_reader)
	var parts: Dictionary = {&"guild": {&"campaign": campaign}, &"save_probe": {&"save_probe": {}}}
	SaveGame.enabled = true
	GameState.strict_restore = true
	var ok: bool = GameState.restore_campaign(parts)
	GameState.strict_restore = false
	TestFixtures.check(res, "strict_restore_refuses_problems", not ok, "; ".join(GameState.load_problems))
	TestFixtures.check(res, "strict_failure_keeps_problems", GameState.load_problems.has("probe section refused"))
	TestFixtures.check(res, "strict_failure_auto_save_off", not SaveGame.enabled)
	TestFixtures.check(res, "strict_failure_releases_time", not GameState.is_time_held())
	TestFixtures.check(res, "strict_failure_board_fresh", GameState.board.entries.is_empty())
	var loose: bool = GameState.restore_campaign(parts)
	TestFixtures.check(res, "loose_restore_keeps_going", loose and not GameState.load_problems.is_empty())
	var frames: Array[int] = []
	var first := func() -> void: frames.append(Engine.get_process_frames())
	var second := func() -> void: frames.append(Engine.get_process_frames())
	GameState.game_started.connect(first)
	GameState.game_started.connect(second)
	var started_before: bool = GameState.started
	GameState.strict_restore = true
	await _drive(GameState.restore_steps({"parts": parts}))
	GameState.strict_restore = false
	GameState.game_started.disconnect(first)
	GameState.game_started.disconnect(second)
	TestFixtures.check(res, "a driven strict failure announces the fresh campaign a handler per slice",
		not GameState.restored and frames.size() == 4 and frames[3] > frames[2], str(frames))
	TestFixtures.check(res, "a driven strict failure leaves started as an inline one does",
		GameState.started == started_before and not GameState.is_time_held())
	SaveParts._entries.remove_at(SaveParts._find(&"save_probe"))


static func _case_second_start(res: Dictionary) -> void:
	TestFixtures.new_game()
	var stale := MercenaryData.new()
	MercPool._pool.append(stale)
	CampaignKnowledge._known[&"stale"] = {}
	MetricsHistory._rows[&"stale"] = {}
	TestFixtures.new_game()
	TestFixtures.check(res, "second_start_pool_cleared", not MercPool._pool.has(stale))
	TestFixtures.check(res, "second_start_knowledge_cleared", not CampaignKnowledge._known.has(&"stale"))
	TestFixtures.check(res, "second_start_metrics_cleared", not MetricsHistory._rows.has(&"stale"))
	TestFixtures.check(res, "second_start_has_mercs", not GameState.mercs.is_empty())


#A seats value that is not a Dictionary keeps the live seats and names the problem.
static func _case_seats_guard(res: Dictionary) -> void:
	var seats: Dictionary = IssuerOpinion.seats
	var hall: Dictionary = (_pack()[&"hall"] as Dictionary).duplicate()
	hall["seats"] = 5
	var ctx := SaveContext.new()
	SaveParts.read_file(&"guild", {&"hall": hall}, ctx)
	TestFixtures.check(res, "seats_guard_keeps_seats", is_same(IssuerOpinion.seats, seats) and ctx.problems.size() == 1,
		"; ".join(ctx.problems))


#A save whose roster size and board differ from a fresh start loads as saved, so no new game ran on the way.
static func _case_no_new_game(res: Dictionary) -> void:
	TestFixtures.new_game()
	var gone: int = GameState.mercs[0].merc_uid
	GameState.remove_merc(gone, "left")
	GameState.board.entries.clear()
	var uids: Array[int] = _roster_uids()
	SaveGame._on_game_started()
	SaveGame.enabled = true
	var slot: String = SaveGame.save_manual("")
	var loaded: bool = slot != "" and SaveGame.load_slot(slot)
	TestFixtures.check(res, "restore_runs_no_new_game", loaded and uids.size() != GameState.START_MERCS
		and _roster_uids() == uids and not uids.has(gone) and GameState.board != null
		and GameState.board.entries.is_empty(), "%s vs %s" % [_roster_uids(), uids])


static func _roster_uids() -> Array[int]:
	var out: Array[int] = []
	for merc: MercenaryData in GameState.mercs:
		out.append(merc.merc_uid)
	return out


static func _case_manual_slot(res: Dictionary) -> void:
	SaveGame._on_game_started()
	SaveGame.enabled = true
	var t0: int = Time.get_ticks_usec()
	var slot: String = SaveGame.save_manual("")
	var save_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	TestFixtures.check(res, "manual_save_slot", slot != "", slot)
	var size: int = 0
	for name: String in DirAccess.get_files_at(SaveLayout.slot_dir(slot)):
		size += FileAccess.get_file_as_bytes(SaveLayout.slot_dir(slot).path_join(name)).size()
	TestFixtures.check(res, "slot_size_under_limit", size > 0 and size < SLOT_LIMIT, str(size))
	var before: Dictionary = _pack()
	SaveGame.enabled = false
	t0 = Time.get_ticks_usec()
	var loaded: bool = SaveGame.load_slot(slot)
	var load_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	TestFixtures.check(res, "manual_slot_loads", loaded)
	TestFixtures.check(res, "load_turns_auto_save_on", SaveGame.enabled)
	TestFixtures.check(res, "manual_slot_base_cleared", SaveGame._base_gen == -1)
	var diff: PackedStringArray = SaveKit.diff(before, _pack())
	TestFixtures.check(res, "loaded_pack_equal", diff.is_empty(), "; ".join(diff.slice(0, 5)))
	var day: int = GameState.day()
	await GameState.process_until(CampaignClock.now() + DAY_MINUTES)
	TestFixtures.check(res, "loaded_campaign_plays_on", GameState.day() == day + 1, "%d vs %d" % [GameState.day(), day])
	print("SAVE CAMPAIGN slot size %d bytes, manual save %.2f ms, load %.2f ms" % [size, save_ms, load_ms])
