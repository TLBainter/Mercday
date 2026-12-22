extends RefCounted

#SaveGame passes over fake sections in a scratch save folder: the state machine, partial packs per trigger, the
#manifest rules, interrupted commits, manual slots, holds, failed writes and refused slots.

const FILES: Array[StringName] = [&"guild", &"world", &"finance", &"mercday", &"inbox", &"contracts", &"history",
	&"options", &"progress", &"onboarding"]
const AUTO := SaveLayout.AUTO
const MERC_BYTES: int = 20000
const HUD_SCENE: String = "res://Scenes/GUI/HUD/GameHUD.tscn"
const LOAD_WAIT_MS: int = 180000
#Longest frame gap allowed across the overlay's end and the frames after it.
const AFTER_GAP_MS: float = LoaderWatch.GAP_LIMIT_MS
const AFTER_FRAMES: int = LoaderWatch.AFTER_FRAMES

static var _data: Dictionary = {}
static var _keys: Array[String] = []
static var _got: Dictionary = {}


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	SaveKit.clear_scratch()
	SaveKit.scratch_root()
	_setup()
	_case_state_machine(res)
	_case_triggers(res)
	_case_merge_and_again(res)
	_case_marks(res)
	_case_sweep(res)
	_case_interrupted(res)
	_case_manual(res)
	_case_safe_and_waiters(res)
	_case_damaged_base(res)
	_case_close(res)
	_case_trigger_wiring(res)
	_case_disabled_drops_pass(res)
	_case_failed_write(res)
	_case_refused(res)
	_case_strict_load(res)
	_case_hud(res, host)
	_case_load_keeps_hall(res, host)
	_case_grid_wires_lazily(res, host)
	await _case_loader_load(res, host)
	await _case_loader_resume(res, host)
	_case_frame_time(res)
	_teardown()
	return TestFixtures.summarize(res, "SAVE LOAD")


static func _setup() -> void:
	SaveGame.set_process(false)
	SaveParts.clear()
	SaveParts.ensure()
	_data.clear()
	_got.clear()
	_keys.assign(["m1", "m2"])
	for file: StringName in FILES:
		_data[file] = 1
		SaveParts.register(StringName("t_%s" % file), func(_ctx: SaveContext) -> Dictionary: return {"v": _data[file]},
			func(data: Dictionary, _ctx: SaveContext) -> void: _got[file] = data.get("v"), file)
	_fake_mercs()
	SaveGame._on_game_started()
	SaveGame.enabled = true
	FrameSlicer.disarm()


static func _fake_mercs() -> void:
	SaveParts.register_family(&"merc_", func() -> Array[String]: return _keys,
		func(key: String, _ctx: SaveContext) -> Dictionary: return {"v": _data.get("merc_" + key, 1)},
		func(key: String, data: Dictionary, _ctx: SaveContext) -> void: _got["merc_" + key] = data.get("v"))


static func _teardown() -> void:
	SaveGame.release(SaveGame)
	SaveGame._on_game_started()
	SaveGame._waiters.clear()
	SaveGame.enabled = false
	SaveGame.set_process(true)
	SaveParts.clear()
	SaveParts.ensure()
	FrameSlicer.disarm()
	SaveKit.clear_scratch()


static func _newest(slot: String) -> Dictionary:
	var gens: PackedInt32Array = SaveLayout.manifests(slot)
	return {} if gens.is_empty() else SaveCodec.read(SaveLayout.manifest_path(slot, gens[0]))


static func _packed(manifest: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var files: Dictionary = manifest.get("files", {})
	for file: Variant in files:
		if int(files[file]["gen"]) == int(manifest.get("generation", -1)):
			out.append(str(file))
	out.sort()
	return out


static func _expect(row: Array) -> Array[String]:
	var listed: Array[StringName] = SaveParts.files()
	var out: Array[String] = []
	for file: Variant in row:
		if StringName(file) == SaveGame.MERCS:
			for key: String in _keys:
				if not out.has("merc_" + key):
					out.append("merc_" + key)
		elif listed.has(StringName(file)) and not out.has(str(file)):
			out.append(str(file))
	out.sort()
	return out


static func _all_files() -> Array[String]:
	return _expect(SaveParts.files())


static func _pump(limit: int = 400) -> void:
	for i: int in limit:
		SaveGame._process(0.0)
		if SaveGame.is_idle() and SaveGame._waiters.is_empty():
			return
		OS.delay_msec(2)


static func _case_state_machine(res: Dictionary) -> void:
	TestFixtures.check(res, "starts_idle", SaveGame.is_idle())
	SaveGame.mark(&"build")
	TestFixtures.check(res, "mark_wants", SaveGame._state == SaveGame.State.WANTED)
	SaveGame._process(0.0)
	TestFixtures.check(res, "pass_writes_on_worker", SaveGame._state == SaveGame.State.WRITING)
	_pump()
	TestFixtures.check(res, "write_ends_idle", SaveGame.is_idle())
	var manifest: Dictionary = _newest(AUTO)
	TestFixtures.check(res, "no_base_packs_every_file", _packed(manifest) == _all_files(), str(_packed(manifest)))
	TestFixtures.check(res, "base_gen_kept", SaveGame._base_gen == int(manifest.get("generation", -1)))
	TestFixtures.check(res, "auto_meta_kind", manifest.get("meta", {}).get("kind") == &"auto")


static func _case_triggers(res: Dictionary) -> void:
	var held: Dictionary = {}
	for file: StringName in FILES:
		held[file] = _data[file]
	for trigger: StringName in SaveGame.TRIGGERS:
		var base: Dictionary = _newest(AUTO)
		for file: StringName in FILES:
			_data[file] = int(_data[file]) + 1
		SaveGame.mark(trigger)
		SaveGame.flush()
		var manifest: Dictionary = _newest(AUTO)
		var want: Array[String] = _expect(SaveGame.TRIGGERS[trigger])
		for file: String in want:
			if _data.has(StringName(file)):
				held[StringName(file)] = _data[StringName(file)]
		TestFixtures.check(res, "trigger_%s_packs_its_row" % trigger, _packed(manifest) == want,
			"%s vs %s" % [_packed(manifest), want])
		var kept: bool = manifest.get("files", {}).size() == base.get("files", {}).size()
		for file: Variant in base.get("files", {}):
			if not want.has(str(file)) and manifest["files"].get(file) != base["files"][file]:
				kept = false
		TestFixtures.check(res, "trigger_%s_keeps_base_entries" % trigger, kept)
		TestFixtures.check(res, "trigger_%s_gen_rises" % trigger,
			int(manifest.get("generation", 0)) == int(base.get("generation", 0)) + 1)
	TestFixtures.check(res, "partial_minute_fresh", int(_newest(AUTO).get("minute", -1)) == CampaignClock.now())
	var read: Dictionary = SaveGame.read_slot(AUTO)
	TestFixtures.check(res, "partial_slot_reads", read["reason"] == "", read["reason"])
	_got.clear()
	var ctx := SaveContext.new()
	for file: Variant in read["parts"]:
		SaveParts.read_file(StringName(file), read["parts"][file], ctx)
	SaveGame._marked.clear()
	SaveGame._full = false
	var wrong: Array[String] = []
	for file: StringName in FILES:
		if _got.get(file) != held[file]:
			wrong.append("%s %s/%s" % [file, _got.get(file), held[file]])
	TestFixtures.check(res, "partial_load_equals_packed_state", wrong.is_empty(), str(wrong))


static func _case_merge_and_again(res: Dictionary) -> void:
	var base_gen: int = int(_newest(AUTO)["generation"])
	SaveGame.mark(&"build")
	SaveGame.mark(&"onboarding")
	SaveGame.flush()
	var manifest: Dictionary = _newest(AUTO)
	var want: Array[String] = _expect(SaveGame.TRIGGERS[&"build"] + SaveGame.TRIGGERS[&"onboarding"])
	TestFixtures.check(res, "two_marks_one_pass", int(manifest["generation"]) == base_gen + 1
		and _packed(manifest) == want, str(_packed(manifest)))
	SaveGame.mark(&"build")
	SaveGame._process(0.0)
	SaveGame.mark(&"loan")
	SaveGame.flush()
	manifest = _newest(AUTO)
	TestFixtures.check(res, "mark_while_writing_runs_again", int(manifest["generation"]) == base_gen + 3
		and _packed(manifest) == _expect(SaveGame.TRIGGERS[&"loan"]), str(_packed(manifest)))


static func _case_marks(res: Dictionary) -> void:
	SaveGame.enabled = false
	SaveGame.mark(&"build")
	TestFixtures.check(res, "disabled_mark_ignored", SaveGame.is_idle() and SaveGame._marked.is_empty())
	SaveGame.enabled = true
	SaveGame.mark(&"not_a_trigger")
	SaveGame.flush()
	TestFixtures.check(res, "unknown_mark_packs_every_file", _packed(_newest(AUTO)) == _all_files())
	SaveGame.mark()
	SaveGame.flush()
	TestFixtures.check(res, "day_mark_packs_every_file", _packed(_newest(AUTO)) == _all_files())
	_keys.append("m3")
	SaveGame.mark(&"build")
	SaveGame.flush()
	TestFixtures.check(res, "new_merc_packed_without_merc_token", _packed(_newest(AUTO)).has("merc_m3"))
	_keys.erase("m3")
	SaveGame.mark(&"build")
	SaveGame.flush()
	TestFixtures.check(res, "partial_pass_keeps_merc_entries", (_newest(AUTO)["files"] as Dictionary).has("merc_m3"))


static func _case_sweep(res: Dictionary) -> void:
	var gens: PackedInt32Array = SaveLayout.manifests(AUTO)
	TestFixtures.check(res, "sweep_keeps_two_manifests", gens.size() == 2, str(gens))
	TestFixtures.check(res, "generations_descend_on_disk", gens.size() == 2 and gens[0] > gens[1])
	var named: Dictionary = {}
	for gen: int in gens:
		var files: Dictionary = SaveCodec.read(SaveLayout.manifest_path(AUTO, gen))["files"]
		for file: Variant in files:
			named[SaveLayout.part_path(AUTO, StringName(str(file)), int(files[file]["gen"])).get_file()] = true
	var stray: Array[String] = []
	for name: String in DirAccess.get_files_at(SaveLayout.slot_dir(AUTO)):
		if not name.begins_with("manifest") and not named.has(name):
			stray.append(name)
	TestFixtures.check(res, "sweep_removes_old_parts", stray.is_empty(), str(stray))


static func _case_interrupted(res: Dictionary) -> void:
	var before: Dictionary = SaveGame.read_slot(AUTO)
	_data[&"guild"] = 999
	SaveGame.mark(&"build")
	var job: Dictionary = SaveGame.pack_job(AUTO, &"auto", false)
	SaveGame._state = SaveGame.State.IDLE
	TestFixtures.check(res, "stop_after_parts_written", SaveGame.commit_parts(job))
	var after_parts: Dictionary = SaveGame.read_slot(AUTO)
	TestFixtures.check(res, "stop_after_parts_loads_old", after_parts["reason"] == ""
		and after_parts["gen"] == before["gen"])
	SaveGame.commit_manifest(job)
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(job["manifest_path"])
	var f: FileAccess = FileAccess.open(job["manifest_path"], FileAccess.WRITE)
	f.store_buffer(bytes.slice(0, bytes.size() / 2))
	f.close()
	var half: Dictionary = SaveGame.read_slot(AUTO)
	TestFixtures.check(res, "half_manifest_loads_old", half["reason"] == "" and half["gen"] == before["gen"],
		"%s %s" % [half["gen"], half["reason"]])
	TestFixtures.check(res, "half_manifest_old_content", SaveKit.diff(half["parts"], before["parts"]).is_empty())
	DirAccess.remove_absolute(job["manifest_path"])
	_data[&"guild"] = 1


static func _case_manual(res: Dictionary) -> void:
	var free: String = SaveLayout.free_slot()
	var slot: String = SaveGame.save_manual("")
	TestFixtures.check(res, "manual_blank_picks_free_slot", slot != "" and slot == free, slot)
	var manifest: Dictionary = _newest(slot)
	TestFixtures.check(res, "manual_writes_every_file", _packed(manifest) == _all_files())
	TestFixtures.check(res, "manual_meta_kind", manifest.get("meta", {}).get("kind") == &"manual")
	var now: int = int(Time.get_unix_time_from_system())
	var made: int = int(manifest.get("meta", {}).get("created_unix", 0))
	TestFixtures.check(res, "manual_created_now", absi(now - made) <= 5, "%d vs %d" % [made, now])
	var auto_made: int = int(_newest(AUTO).get("meta", {}).get("created_unix", 0))
	TestFixtures.check(res, "auto_created_now", absi(now - auto_made) <= 5)
	TestFixtures.check(res, "created_never_drops", made >= auto_made)
	TestFixtures.check(res, "manual_files_in_manifest", _files_named(slot, manifest))
	TestFixtures.check(res, "manual_named_slot", SaveGame.save_manual(slot) == slot)
	TestFixtures.check(res, "manual_auto_slot_refused", SaveGame.save_manual(AUTO) == "")
	for name: String in SaveLayout.manual_slots():
		DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(name))
	TestFixtures.check(res, "manual_max_used_returns_blank", SaveGame.save_manual("") == "")


#Every part file in the slot folder is named in the manifest files map.
static func _files_named(slot: String, manifest: Dictionary) -> bool:
	var files: Dictionary = manifest["files"]
	for name: String in DirAccess.get_files_at(SaveLayout.slot_dir(slot)):
		if name.begins_with("manifest"):
			continue
		var found: bool = false
		for file: Variant in files:
			if SaveLayout.part_path(slot, StringName(str(file)), int(files[file]["gen"])).get_file() == name:
				found = true
		if not found:
			return false
	return true


static func _case_safe_and_waiters(res: Dictionary) -> void:
	FrameSlicer.arm()
	TestFixtures.check(res, "unsafe_while_slicer_armed", not SaveGame.safe())
	SaveGame.mark(&"build")
	TestFixtures.check(res, "flush_false_while_unsafe", not SaveGame.flush())
	SaveGame._process(0.0)
	TestFixtures.check(res, "pass_waits_for_safe_point", SaveGame._state == SaveGame.State.WANTED)
	FrameSlicer.disarm()
	var calls: Array[int] = [0]
	var gen_before: int = int(_newest(AUTO)["generation"])
	var wrote_first: Array[bool] = [false]
	SaveGame.finish_then(func() -> void:
		calls[0] += 1
		wrote_first[0] = int(_newest(AUTO)["generation"]) > gen_before)
	_pump()
	_pump()
	TestFixtures.check(res, "finish_then_once_after_write", calls[0] == 1 and wrote_first[0], str(calls[0]))
	TestFixtures.check(res, "flush_true_when_idle", SaveGame.flush())
	SaveGame.hold(SaveGame)
	SaveGame.mark(&"build")
	SaveGame._process(0.0)
	TestFixtures.check(res, "hold_stops_auto_save", SaveGame._state == SaveGame.State.WANTED)
	SaveGame.release(SaveGame)
	SaveGame._process(0.0)
	TestFixtures.check(res, "release_lets_it_run", SaveGame._state == SaveGame.State.WRITING)
	_pump()


#A base whose part file does not match its sha is not a base: the next pass packs every file.
static func _case_damaged_base(res: Dictionary) -> void:
	var base: Dictionary = _newest(AUTO)
	var guild_gen: int = -1
	for file: Variant in base["files"]:
		if str(file) == "guild":
			guild_gen = int(base["files"][file]["gen"])
	var path: String = SaveLayout.part_path(AUTO, &"guild", guild_gen)
	var f: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_8(0)
	f.close()
	SaveGame.mark(&"build")
	SaveGame.flush()
	TestFixtures.check(res, "damaged_base_packs_every_file", _packed(_newest(AUTO)) == _all_files(),
		str(_packed(_newest(AUTO))))


#A window close with nothing marked writes every file at the current minute, then quits; a second close quits at once.
static func _case_close(res: Dictionary) -> void:
	var quits: Array[int] = [0]
	var quit_call: Callable = SaveGame.quit_call
	SaveGame.quit_call = func() -> void: quits[0] += 1
	var started: bool = GameState.started
	GameState.started = true
	SaveGame.flush()
	SaveGame._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	TestFixtures.check(res, "close_marks_every_file", SaveGame._full and SaveGame._state == SaveGame.State.WANTED)
	TestFixtures.check(res, "close_waits_for_write", quits[0] == 0)
	_pump()
	_pump()
	var manifest: Dictionary = _newest(AUTO)
	TestFixtures.check(res, "close_writes_current_minute", int(manifest.get("minute", -1)) == CampaignClock.now())
	TestFixtures.check(res, "close_packs_every_file", _packed(manifest) == _all_files())
	TestFixtures.check(res, "close_quits_after_write", quits[0] == 1, str(quits[0]))
	var gen: int = int(manifest["generation"])
	SaveGame._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	TestFixtures.check(res, "second_close_quits_at_once", quits[0] == 2 and SaveGame.is_idle(), str(quits[0]))
	TestFixtures.check(res, "second_close_writes_nothing", int(_newest(AUTO)["generation"]) == gen)
	SaveGame._closing = false
	var clock: ClockRunner = GameState.clock
	FrameSlicer.arm()
	if clock != null:
		clock.busy = true
		TestFixtures.check(res, "unsafe_while_clock_busy", not SaveGame.safe())
	SaveGame._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	for i: int in 5:
		SaveGame._process(0.0)
	TestFixtures.check(res, "close_in_skip_waits", quits[0] == 2 and int(_newest(AUTO)["generation"]) == gen,
		str(quits[0]))
	FrameSlicer.disarm()
	if clock != null:
		clock.busy = false
	_pump()
	_pump()
	TestFixtures.check(res, "close_after_skip_writes_once_then_quits",
		quits[0] == 3 and int(_newest(AUTO)["generation"]) == gen + 1, "%d %d" % [quits[0], gen])
	SaveGame._closing = false
	SaveGame.quit_call = quit_call
	GameState.started = started


#Every trigger source reaches mark: each SaveGame connection or hook is called and must leave a mark or a full pass.
static func _case_trigger_wiring(res: Dictionary) -> void:
	var sources: Array[Array] = [[GameState, &"roster_changed"], [GameState, &"dispatched"],
		[GameState, &"results_recorded"], [FinanceManager, &"loans_changed"], [BazaarManager, &"order_placed"],
		[BazaarManager, &"order_arrived"], [SubscriptionManager, &"changed"], [GameState.clock, &"day_changed"]]
	for row: Array in sources:
		var source: Object = row[0]
		var name: StringName = row[1]
		var hits: int = 0
		if source != null:
			for link: Dictionary in source.get_signal_connection_list(name):
				var linked: Callable = link["callable"]
				if linked.get_object() == SaveGame:
					hits += 1 if _marks_after(linked, _signal_args(source, name)) else 0
		TestFixtures.check(res, "trigger_wired_%s" % name, hits == 1, str(hits))
	var hooks: Array[Array] = [["build", GuildBuild.changed_hooks], ["hall", GuildHallState.changed_hooks]]
	for row: Array in hooks:
		var hits: int = 0
		for hook: Callable in row[1]:
			if hook.get_object() == SaveGame:
				hits += 1 if _marks_after(hook, []) else 0
		TestFixtures.check(res, "trigger_hook_%s" % row[0], hits == 1, str(hits))


static func _marks_after(hook: Callable, args: Array) -> bool:
	SaveGame.flush()
	hook.callv(args)
	for arg: Variant in args:
		if arg is Node:
			(arg as Node).free()
	var marked: bool = SaveGame._full or not SaveGame._marked.is_empty()
	SaveGame._on_game_started()
	return marked


static func _signal_args(source: Object, name: StringName) -> Array:
	var args: Array = []
	for info: Dictionary in source.get_signal_list():
		if info["name"] == name:
			for arg: Dictionary in info["args"]:
				args.append(_arg_of(arg))
	return args


#A value of the declared argument type: a fresh object of the named class, or the empty value of a basic type.
static func _arg_of(arg: Dictionary) -> Variant:
	var cls: StringName = StringName(arg.get("class_name", ""))
	match int(arg["type"]):
		TYPE_OBJECT:
			if ClassDB.class_exists(cls) and ClassDB.can_instantiate(cls):
				return ClassDB.instantiate(cls)
			for entry: Dictionary in ProjectSettings.get_global_class_list():
				if entry["class"] == cls:
					return (load(str(entry["path"])) as GDScript).new()
			return null
		TYPE_INT:
			return 0
		TYPE_FLOAT:
			return 0.0
		TYPE_BOOL:
			return false
		TYPE_STRING:
			return ""
		TYPE_STRING_NAME:
			return &""
	return null


#A campaign that left drops a pass still waiting, so nothing is packed over the auto slot.
static func _case_disabled_drops_pass(res: Dictionary) -> void:
	var gen: int = int(_newest(AUTO)["generation"])
	SaveGame.mark(&"build")
	SaveGame.enabled = false
	SaveGame._process(0.0)
	TestFixtures.check(res, "disabled_drops_pass", SaveGame.is_idle() and SaveGame._marked.is_empty())
	TestFixtures.check(res, "disabled_writes_nothing", int(_newest(AUTO)["generation"]) == gen)
	SaveGame.enabled = true


static func _case_failed_write(res: Dictionary) -> void:
	var before: Dictionary = SaveGame.read_slot(AUTO)
	var next_gen: int = int(_newest(AUTO)["generation"]) + 1
	var blocker: String = SaveLayout.part_path(AUTO, &"guild", next_gen)
	DirAccess.make_dir_recursive_absolute(blocker)
	var failures: Array[String] = []
	var note := func(slot: String, _why: String) -> void: failures.append(slot)
	SaveGame.failed.connect(note)
	SaveGame.mark(&"build")
	SaveGame.flush()
	SaveGame.failed.disconnect(note)
	TestFixtures.check(res, "failed_write_emits_failed", failures.size() == 1 and failures[0] == AUTO, str(failures))
	var after: Dictionary = SaveGame.read_slot(AUTO)
	TestFixtures.check(res, "failed_write_keeps_old_save", after["gen"] == before["gen"])
	TestFixtures.check(res, "failed_write_keeps_marks", SaveGame._marked.has(&"guild"))
	var spare: String = SaveGame.save_manual(SaveLayout.manual_slots()[1])
	TestFixtures.check(res, "manual_keeps_auto_marks", spare != "" and SaveGame._marked.has(&"guild"))
	DirAccess.remove_absolute(blocker)
	SaveGame.mark(&"build")
	SaveGame.flush()
	TestFixtures.check(res, "retry_after_failure_writes", int(_newest(AUTO)["generation"]) > int(before["gen"]))


static func _case_refused(res: Dictionary) -> void:
	var slot: String = SaveLayout.manual_slots()[0]
	for name: String in DirAccess.get_files_at(SaveLayout.slot_dir(slot)):
		if not name.begins_with("world"):
			continue
		var path: String = SaveLayout.slot_dir(slot).path_join(name)
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		bytes[bytes.size() / 2] = bytes[bytes.size() / 2] ^ 0x01
		var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
	SaveGame.enabled = false
	var started: bool = GameState.started
	TestFixtures.check(res, "damaged_part_load_false", not SaveGame.load_slot(slot))
	TestFixtures.check(res, "damaged_part_campaign_untouched", GameState.started == started and not SaveGame.enabled)
	var bytes: PackedByteArray = SaveCodec.pack(_newest(AUTO))
	bytes.encode_u16(0, SaveCodec.VERSION + 1)
	var newer: String = "slot_newer"
	DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(newer))
	SaveCodec.store(SaveLayout.manifest_path(newer, 1), bytes)
	var read: Dictionary = SaveGame.read_slot(newer)
	TestFixtures.check(res, "newer_version_refused", str(read["reason"]).contains("newer"), read["reason"])
	TestFixtures.check(res, "empty_slot_refused", SaveGame.read_slot("slot_missing")["reason"] != "")
	SaveGame.enabled = true


#A reader that reports a problem, or a save without a contract board, refuses the slot through load_slot, which
#restores strictly, lists the problems and then puts the strict flag back.
static func _case_strict_load(res: Dictionary) -> void:
	SaveParts.register(&"t_probe", func(_ctx: SaveContext) -> Dictionary: return {"v": 1},
		func(_data: Dictionary, ctx: SaveContext) -> void: ctx.problems.append("probe refused"))
	var slot: String = SaveGame.save_manual(SaveLayout.manual_slots()[2])
	GameState.strict_restore = false
	var ok: bool = SaveGame.load_slot(slot)
	SaveParts._entries.remove_at(SaveParts._find(&"t_probe"))
	TestFixtures.check(res, "reader_problem_refuses_slot", slot != "" and not ok, slot)
	TestFixtures.check(res, "reader_problem_keeps_auto_save_off", not SaveGame.enabled)
	TestFixtures.check(res, "load_puts_strict_flag_back", not GameState.strict_restore)
	var board: ContractBoard = GameState.board
	GameState.board = null
	var bare: String = SaveGame.save_manual(SaveLayout.manual_slots()[3])
	var bare_ok: bool = SaveGame.load_slot(bare)
	var problems: String = ", ".join(GameState.load_problems)
	GameState.board = board
	TestFixtures.check(res, "load_without_board_lists_problem",
		bare != "" and not bare_ok and problems.contains("contract board is missing"), problems)
	SaveGame.enabled = true


#The load route wires the HUD over the restored hall: the hall keeps its levels and no build pass waits.
static func _case_load_keeps_hall(res: Dictionary, host: Node) -> void:
	SaveGame.flush()
	GameSession.request_load(AUTO)
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	hud.autostart = false
	if GameState.board == null:
		GameState.board = ContractBoard.new()
	MercParts.register()
	SaveGame.enabled = true
	SaveGame.mark()
	SaveGame.flush()
	var ok: bool = hud._load_session(AUTO)
	_fake_mercs()
	GuildBuild.raise_level(GuildHallSetup.PART_STATION, 3)
	SaveGame.flush()
	host.add_child(hud)
	TestFixtures.check(res, "load_branch_restores", ok and hud.session.get("mode") == &"load",
		", ".join(GameState.load_problems))
	TestFixtures.check(res, "load_wire_keeps_hall_level", GuildHallSetup.part_level(GuildHallSetup.PART_STATION) == 3,
		str(GuildHallSetup.part_level(GuildHallSetup.PART_STATION)))
	TestFixtures.check(res, "load_wire_marks_no_build", SaveGame.is_idle() and SaveGame._marked.is_empty())
	host.remove_child(hud)
	hud.queue_free()


#The Game Menu paths of GameHUD: the load route waits for a safe point, turns auto-save off and builds the game scene
#behind a loading screen; a refused slot opens the load notice and auto-save stays off; a failed manual save opens the
#save notice and leaves no empty folder, a failing auto pass opens none.
static func _case_hud(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	hud.autostart = false
	host.add_child(hud)
	var scenes: Array[String] = []
	hud.scene_call = func(path: String) -> void: scenes.append(path)
	SaveGame.enabled = true
	hud._on_load_requested(AUTO)
	TestFixtures.check(res, "load_route_waits_for_safe_point", scenes.is_empty() and SaveGame.enabled)
	_pump()
	var request: Dictionary = GameSession.peek()
	TestFixtures.check(res, "load_route_builds_game_scene", scenes.size() == 1
		and scenes[0] == LaunchRoute.GAME_SCENE and request["mode"] == &"load" and request["slot"] == AUTO,
		str(scenes))
	TestFixtures.check(res, "load_route_turns_auto_save_off", not SaveGame.enabled)
	var gen: int = int(_newest(AUTO)["generation"])
	SaveGame.mark(&"build")
	_pump()
	TestFixtures.check(res, "mark_after_load_route_writes_nothing",
		SaveGame.is_idle() and int(_newest(AUTO)["generation"]) == gen)
	SaveGame._read = {}
	TestFixtures.check(res, "refused_load_false", not hud._load_session(SaveLayout.manual_slots()[0]))
	TestFixtures.check(res, "refused_load_keeps_auto_save_off", not SaveGame.enabled)
	var notice: ConfirmDialog = _dialog_titled(hud, GameHUD.LOAD_FAILED_TITLE)
	TestFixtures.check(res, "refused_load_shows_reason", notice != null and notice.message.contains("damaged"),
		"" if notice == null else notice.message)
	if notice != null:
		notice.dialog_hidden.emit()
	TestFixtures.check(res, "refused_load_returns_to_title", scenes.back() == LaunchRoute.TITLE_SCENE, str(scenes))
	GameSession.take()
	SaveGame.enabled = true
	var spare: String = SaveLayout.manual_slots()[5]
	var broken: String = SaveLayout.manual_slots()[6]
	DirAccess.remove_absolute(SaveLayout.slot_dir(spare))
	DirAccess.remove_absolute(SaveLayout.slot_dir(broken))
	var blocker: String = SaveLayout.part_path(AUTO, &"guild", int(_newest(AUTO)["generation"]) + 1)
	DirAccess.make_dir_recursive_absolute(blocker)
	SaveGame.mark(&"build")
	hud._on_save_requested(spare)
	DirAccess.remove_absolute(blocker)
	TestFixtures.check(res, "auto_failure_opens_no_save_notice",
		hud.save_notice() == null and not SaveLayout.manifests(spare).is_empty())
	SaveGame.mark(&"build")
	SaveGame.flush()
	hud._on_save_requested(AUTO)
	var shown: ConfirmDialog = hud.save_notice()
	TestFixtures.check(res, "unwritable_slot_opens_save_notice",
		shown != null and shown.title == GameHUD.SAVE_FAILED_TITLE)
	DirAccess.make_dir_recursive_absolute(SaveLayout.part_path(broken, &"guild", 1))
	if shown != null:
		shown.message = ""
	hud._on_save_requested(broken)
	shown = hud.save_notice()
	TestFixtures.check(res, "failed_manual_save_opens_notice",
		shown != null and shown.message.contains("could not write"), "" if shown == null else shown.message)
	TestFixtures.check(res, "failed_manual_save_leaves_no_folder",
		not DirAccess.dir_exists_absolute(SaveLayout.slot_dir(broken)))
	host.remove_child(hud)
	hud.queue_free()


#The grid buttons wire with no viewer scene; a viewer's scene loads when it first opens.
static func _case_grid_wires_lazily(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	hud.autostart = false
	host.add_child(hud)
	var bound: Array[String] = []
	var open_key: StringName = &""
	for i: int in GameHUD.GRID_ENTRIES.size():
		var btn: GridMenuButton = hud.menu_grid.button(i)
		if btn == null:
			continue
		if btn.window_scene != null:
			bound.append(String(btn.key))
		if open_key == &"" and GameHUD.VIEWER_SCENES.has(btn.key) and not hud.is_locked(btn.key):
			open_key = btn.key
	TestFixtures.check(res, "grid_wires_without_viewer_scenes", hud._wired and bound.is_empty() and hud._viewers.is_empty(),
		str(bound))
	var view: Node = null if open_key == &"" else hud.open_viewer(open_key)
	TestFixtures.check(res, "grid_viewer_loads_on_first_open", view != null and view.scene_file_path
		== String(GameHUD.VIEWER_SCENES[open_key]), "%s %s" % [open_key, view])
	host.remove_child(hud)
	hud.queue_free()


#Puts a HUD as the current scene, sends its Game Menu load of slot and a second request at once, and waits for the
#loading screen to end. Returns {started, second_ignored, failures, ended, old_freed, hud, empty_frames, after_gap_ms,
#watch}: empty_frames counts the frames up to the end with no current scene, after_gap_ms is the longest frame gap from
#the last frame before the end through AFTER_FRAMES frames after it, watch is the LoaderWatch record of the run or null.
#The caller frees hud and calls _restore_scene.
static func _load_through_loader(host: Node, slot: String) -> Dictionary:
	var tree: SceneTree = host.get_tree()
	var old: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	old.autostart = false
	tree.root.add_child(old)
	tree.current_scene = old
	var old_id: int = old.get_instance_id()
	var huds: Array[GameHUD] = []
	var catch: Callable = func(node: Node) -> void:
		if node is GameHUD and node.get_instance_id() != old_id and huds.is_empty():
			huds.append(node as GameHUD)
			(node as GameHUD).boot_call = func(_hud: Node) -> bool: return false
	var failures: Array[String] = []
	var note: Callable = func(failed_slot: String, reason: String) -> void: failures.append(failed_slot + ": " + reason)
	tree.node_added.connect(catch)
	SaveGame.failed.connect(note)
	SaveGame.enabled = true
	old._on_load_requested(slot)
	var empty: int = 1 if tree.current_scene == null else 0
	_pump()
	var watch: LoaderWatch = LoaderWatch.find(tree)
	var out: Dictionary = {"started": LoadingScreen.busy()}
	var request: Dictionary = GameSession.peek()
	old._on_load_requested(SaveLayout.manual_slots()[0])
	_pump()
	out["second_ignored"] = GameSession.peek() == request and _overlays(tree) == 1 \
		and LoadingScreen.open(tree, LaunchRoute.GAME_SCENE) == null
	var end_ms: int = Time.get_ticks_msec() + LOAD_WAIT_MS
	var stamp: int = Time.get_ticks_usec()
	while LoadingScreen.busy() and Time.get_ticks_msec() < end_ms:
		if tree.current_scene == null:
			empty += 1
		stamp = Time.get_ticks_usec()
		await tree.process_frame
	var gap_us: int = 0
	for i: int in AFTER_FRAMES + 1:
		var now: int = Time.get_ticks_usec()
		gap_us = maxi(gap_us, now - stamp)
		stamp = now
		if i < AFTER_FRAMES:
			await tree.process_frame
	out["empty_frames"] = empty
	out["after_gap_ms"] = float(gap_us) / 1000.0
	if watch != null:
		await watch.wait(float(LOAD_WAIT_MS) / 1000.0)
	out["watch"] = watch
	tree.node_added.disconnect(catch)
	SaveGame.failed.disconnect(note)
	out["failures"] = failures
	out["ended"] = not LoadingScreen.busy()
	out["old_freed"] = not is_instance_valid(old) or not old.is_inside_tree()
	out["hud"] = null if huds.is_empty() else huds[0]
	return out


static func _check_frames(res: Dictionary, prefix: String, run: Dictionary, map: Dictionary) -> void:
	TestFixtures.check(res, prefix + "_never_leaves_scene_empty", run["empty_frames"] == 0,
		"%d empty frames" % run["empty_frames"])
	TestFixtures.check(res, prefix + "_no_freeze_after_overlay", run["after_gap_ms"] < AFTER_GAP_MS,
		"longest gap %.1f ms" % run["after_gap_ms"])
	var watch: LoaderWatch = run["watch"]
	TestFixtures.check(res, prefix + "_records_the_run", watch != null and watch.done)
	if watch != null:
		watch.check_rows(res, prefix, map)
		watch.check_bar(res, prefix)


static func _overlays(tree: SceneTree) -> int:
	var count: int = 0
	for child: Node in tree.root.get_children():
		if child is LoadingScreen:
			count += 1
	return count


static func _restore_scene(host: Node, scene: Node, hud: Node) -> void:
	var tree: SceneTree = host.get_tree()
	if hud != null and is_instance_valid(hud):
		hud.queue_free()
	tree.current_scene = scene
	SaveGame.enabled = true
	await tree.process_frame
	await tree.process_frame


#The Game Menu load goes through the loading screen: the old HUD leaves, the new HUD is the current scene, restored
#from the slot, wired with every viewer scene kept, and a second request during the load starts nothing.
static func _case_loader_load(res: Dictionary, host: Node) -> void:
	var scene: Node = host.get_tree().current_scene
	MercParts.register()
	SaveGame.mark()
	SaveGame.flush()
	_pump()
	var saved: int = GuildHallSetup.part_level(GuildHallSetup.PART_STATION)
	GuildBuild.raise_level(GuildHallSetup.PART_STATION, saved + 2)
	var map: Dictionary = LaunchCouplingTests.map_rows()
	var run: Dictionary = await _load_through_loader(host, AUTO)
	var hud: GameHUD = run["hud"]
	TestFixtures.check(res, "loader_load_opens_loading_screen", run["started"])
	TestFixtures.check(res, "loader_load_ignores_second_request", run["second_ignored"])
	TestFixtures.check(res, "loader_load_ends", run["ended"])
	TestFixtures.check(res, "loader_load_frees_old_hud", run["old_freed"])
	_check_frames(res, "loader_load", run, map)
	TestFixtures.check(res, "loader_load_hud_is_current", hud != null and host.get_tree().current_scene == hud
		and hud.session.get("mode") == &"load", str(host.get_tree().current_scene))
	TestFixtures.check(res, "loader_load_restores_slot", SaveGame.load_ok
		and GuildHallSetup.part_level(GuildHallSetup.PART_STATION) == saved, "level %d of %d %s" % [
		GuildHallSetup.part_level(GuildHallSetup.PART_STATION), saved, run["failures"]])
	var kept: int = 0
	for key: StringName in GameHUD.VIEWER_SCENES:
		if ResourceLoader.exists(String(GameHUD.VIEWER_SCENES[key])):
			kept += 1
	TestFixtures.check(res, "loader_load_wires_and_keeps_viewers", hud != null and hud._wired
		and hud._viewers.size() == kept, "" if hud == null else "%d of %d" % [hud._viewers.size(), kept])
	await _restore_scene(host, scene, hud)


#A save made mid onboarding resumes the onboarding flow when loaded through the loading screen.
static func _case_loader_resume(res: Dictionary, host: Node) -> void:
	var scene: Node = host.get_tree().current_scene
	SaveParts.register(&"t_resume", func(_ctx: SaveContext) -> Dictionary: return Onboarding.to_dict(),
		func(data: Dictionary, _ctx: SaveContext) -> void: Onboarding.from_dict(data), &"onboarding")
	Onboarding.begin(true)
	SaveGame.mark()
	SaveGame.flush()
	_pump()
	Onboarding.end()
	var map: Dictionary = LaunchCouplingTests.map_rows()
	var run: Dictionary = await _load_through_loader(host, AUTO)
	var hud: GameHUD = run["hud"]
	TestFixtures.check(res, "loader_resume_ends", run["started"] and run["ended"])
	_check_frames(res, "loader_resume", run, map)
	TestFixtures.check(res, "loader_resume_restores_onboarding", Onboarding.active(), str(run["failures"]))
	TestFixtures.check(res, "loader_resume_runs_flow", hud != null and hud._flow != null and hud._flow.is_inside_tree(),
		str(hud))
	Onboarding.end()
	_fake_mercs()
	await _restore_scene(host, scene, hud)


static func _dialog_titled(hud: GameHUD, title: String) -> ConfirmDialog:
	var found: ConfirmDialog = null
	for child: Node in hud.root.get_children():
		if child is ConfirmDialog and (child as ConfirmDialog).title == title:
			found = child as ConfirmDialog
	return found


static func _case_frame_time(res: Dictionary) -> void:
	SaveGame.enabled = true
	var filler: String = "x".repeat(MERC_BYTES)
	_keys.clear()
	for i: int in 40:
		_keys.append("f%d" % i)
		_data["merc_f%d" % i] = filler + str(i)
	SaveGame.mark()
	var t0: int = Time.get_ticks_usec()
	var job: Dictionary = SaveGame.pack_job(AUTO, &"auto", true)
	var full_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	SaveGame._start_write(job)
	_pump()
	SaveGame.mark(&"roster")
	t0 = Time.get_ticks_usec()
	job = SaveGame.pack_job(AUTO, &"auto", false)
	var roster_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	SaveGame._start_write(job)
	_pump()
	var roster_parts: int = _expect(SaveGame.TRIGGERS[&"roster"]).size()
	TestFixtures.check(res, "forty_merc_roster_pass_written", _packed(_newest(AUTO)).size() == roster_parts,
		str(_packed(_newest(AUTO)).size()))
	print("SAVE LOAD frame time: full pack %.2f ms, roster pack %.2f ms over 40 merc files" % [full_ms, roster_ms])
