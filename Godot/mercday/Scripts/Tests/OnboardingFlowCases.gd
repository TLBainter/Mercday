extends RefCounted

#Cases for the walkthrough flow: the script resource against the sheet, the camera keys, tile dimming, full driven runs
#of the No, decline and skip branches, resumed chapters, the window finders and the end handler.

const SHEET_DATA_KINDS: Array[String] = ["sys", "nation", ""]
const SHEET: String = "res://TSVs/Onboarding.tsv"
const HUD_SCENE: String = "res://Scenes/GUI/HUD/GameHUD.tscn"
const JUMP_FIELDS: Array[StringName] = [&"go", &"to", &"scold", &"resume", &"good", &"mid", &"low", &"ok", &"fail"]
const GUILD_NAME: String = "Test Guild"
const DRIVE_CAP: int = 20000
const DISPATCH_SCENE: String = "res://Scenes/GUI/Contracts/DispatchWindow.tscn"
const TARGETS_PATH: String = "res://Resources/Mercdave/Events/targets.tres"
const RESULT_ID: int = 900000
const RESUME_BANK: int = 500
const MORNING: int = 8 * 60
const WAIT_S: float = OnboardingFx.CHROME_FADE_S + 0.4
const STALL_FRAMES: int = 60
const STUCK_FRAMES: int = 900
const STUCK_MS: int = 15000
const TALLY_MS: int = 12000
const SETTLE_MS: int = int(HintFocus.EVENT_DURATION * 1000.0) + 500
const STILL_FRAMES: int = 3
const STILL_CAP: int = 600
const LIT_URGENT: int = 12
#Clicks on the card Ok before a recap case gives up: one finishes the typing, the next steps on.
const STEP_CLICKS: int = 3
const SIZE_SLACK: float = 0.5
const CARD_MAX_H: float = 160.0
#The longest name the entry takes, in its widest letter.
const LONG_NAME: String = "WWWWWWWWWWWWWWWWWWWWWWWW"
const PICK_STEPS: Array[String] = ["ob_07/fx", "ob_24/fx", "ob_26/fx"]
const FREE_FX: Array[String] = ["ob_10/fx", "ob_52/fx", "ob_55b/fx", "ob_62/fx", "ob_71/fx"]
#Swatches the paint audit picks through the pointer, a hue while the line types and a grey after; neither is the start
#black nor the canvas white.
const TYPING_SWATCH: int = 5
const LATER_SWATCH: int = 27
const WIDE: Vector2i = Vector2i(3840, 2160)
#Click targets the walk presses with a pushed press and release at the window pixel of the control.
const PUSHED_CLICKS: Array[StringName] = [&"contract_accept", &"assign_merc", &"dispatch_btn", &"dispatch_go",
	&"dispatch_ok"]
#The odds lines the real recap picks one of per walk; the odds case reaches each of them.
const ODDS_LINES: Array[StringName] = [&"ob_59og", &"ob_59om", &"ob_59ol"]
#Script nodes the full path walk cannot show, each with the reason.
const UNREACHABLE: Dictionary = {
	&"ob_04y": "the full path answers No at ob_04; the decline and skip cases show it",
	&"ob_04yy": "the full path answers No at ob_04; the skip case shows it",
	&"ob_63dF": "the full path contract succeeds; the decline case fails its contract",
	&"ob_63fF": "the full path contract succeeds; the decline case fails its contract",
}
#Rows no jump of the script leads to, each with the reason.
const UNLINKED: Dictionary = {
	&"ob_25": "Confirm on the nation card goes straight to the site pick",
}
#Click rows whose until already holds when the full path reaches them, so the runner skips them, each with the reason.
const MET_AT_ENTRY: Dictionary = {
	&"ob_63h": "the contracts window is already closed",
}
const ODDS_EDGES: Array[int] = [24, 25, 49, 50]
const ODDS_PICKS: Array[StringName] = [&"low", &"mid", &"mid", &"good"]
#An array answer is played in order, its last entry for every later showing.
const WALK_ANSWERS: Dictionary = {&"ob_04": "No", &"ob_59om": ["Go Back", "Send Them"],
	&"ob_59ol": ["Go Back", "Proceed Anyway"]}
#The answer an odds line takes when a case names none, so a drive sends its team on the first recap.
const SEND_ANSWERS: Dictionary = {&"ob_59om": "Send Them", &"ob_59ol": "Proceed Anyway"}
const SHOT_STEPS: Array[int] = [1, 7, 24, 26, 35, 43, 54, 59, 63, 72]
const RESTORED_AT: Array[StringName] = [&"ch_pick", &"ch_loan", &"ch_build", &"ch_hire", &"ch_contract", &"ch_return"]
const RESTORED_FIRST: Array[StringName] = [&"ob_22", &"ob_29", &"ob_45", &"ob_53", &"ob_56", &"ob_60"]
const SHEET_VARS: Dictionary = {&"guild_name": GUILD_NAME, &"nation": "Copari", &"settlement_name": "Tern",
	&"hired_merc_firstName": "Ada"}
const OTHER_LENDER: String = "Vell Bank"
const LOGO_LINES: Array[StringName] = [&"ob_08", &"ob_09", &"ob_10"]
const CYCLE_OPS: Array[String] = ["next", "left", "left", "right", "next"]

static var shots_dir: String = ""
static var _refusal: String = ""
static var _signed: Dictionary = {}
static var _steps: Dictionary = {}
static var _shot: Dictionary = {}
static var _flags_at: Dictionary = {}


static func run(res: Dictionary, host: Node, shots: String = "") -> void:
	shots_dir = shots
	var script: EventScript = load(OnboardingFlow.SCRIPT_PATH) as EventScript
	_case_script(res, script)
	_case_spelling(res)
	_case_tour(res)
	_case_ids(res)
	_case_outcome(res)
	_case_sent_gates(res)
	await _case_tag(res, host)
	await _case_odds(res, host, script)
	#Event ids resolve to the first visible tagged control, so the host HUD hides while each case boots its own.
	var shell: CanvasItem = host.get_node_or_null(^"Root") as CanvasItem if host is GameHUD else null
	var shown: bool = shell != null and shell.visible
	if shown:
		shell.visible = false
	var ticking: bool = TestFixtures.hold_clock()
	_case_start(res)
	await _case_dev(res, host)
	var visited: Dictionary = {}
	var states: Dictionary = await _case_walk(res, host, visited)
	var full: Dictionary = visited.duplicate()
	await _case_decline(res, host, visited)
	var skipped: Dictionary = await _case_skip(res, host, visited)
	_case_nodes(res, script, full, visited)
	_case_steps(res, visited)
	if shots_dir != "":
		TestFixtures.check(res, "shots: one PNG saved at each shot step", _shot.size() == SHOT_STEPS.size(),
			"saved %s" % [_shot.keys()])
	await _case_long_name(res, host, _base_size())
	await _case_long_name(res, host, WIDE)
	await _case_route_new(res, host)
	await _case_stop(res, host)
	await _case_resume(res, host, states)
	await _case_skip_resume(res, host, skipped)
	await _case_recap_cancel(res, host, states, _base_size())
	await _case_recap_cancel(res, host, states, WIDE)
	await _case_odds_go_back(res, host, states)
	await _case_team_guard(res, host, states, _base_size())
	await _case_team_guard(res, host, states, WIDE)
	await _case_dispatch_walk(res, host, states, _base_size())
	await _case_dispatch_walk(res, host, states, WIDE)
	await _case_load(res, host, states)
	await _case_quit(res, host)
	await _case_camera(res, host)
	await _case_tiles(res, host)
	await _case_finders(res, host)
	await _case_restore_chapters(res, host)
	await _case_sheet_rows(res, host)
	await _case_scold_hold(res, host)
	await _case_build_fail(res, host)
	await _case_nation_switch(res, host)
	await _case_row_keys(res, host)
	await _case_pick_hints(res, host)
	await _case_lit_scroll(res, host, _base_size())
	await _case_lit_scroll(res, host, WIDE)
	await _case_offer_ring(res, host, _base_size())
	await _case_offer_ring(res, host, WIDE)
	await _case_end(res, host)
	TestFixtures.release_clock(ticking)
	if shown:
		shell.visible = true


static func _base_size() -> Vector2i:
	return Vector2i(int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")))


static func _rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f: FileAccess = FileAccess.open(SHEET, FileAccess.READ)
	if f == null:
		return out
	var head: PackedStringArray = f.get_line().split("\t")
	while not f.eof_reached():
		var cells: PackedStringArray = f.get_line().split("\t")
		if cells.size() < head.size():
			continue
		var row: Dictionary = {}
		for i in head.size():
			row[head[i]] = cells[i]
		out.append(row)
	return out


static func _case_script(res: Dictionary, script: EventScript) -> void:
	TestFixtures.check(res, "script: onboarding.tres loads", script != null, OnboardingFlow.SCRIPT_PATH)
	if script == null:
		return
	var ids: Dictionary = {}
	var labels: Dictionary = {}
	var jumps: Array[StringName] = []
	for node: EventNode in script.nodes:
		if node.id != &"":
			ids[node.id] = true
		if node.label != &"":
			labels[node.label] = labels.get(node.label, 0) + 1
		for field: StringName in JUMP_FIELDS:
			if StringName(node.get(field)) != &"":
				jumps.append(StringName(node.get(field)))
		for to: Variant in node.branches.values():
			jumps.append(StringName(String(to)))
	var steps: Array[StringName] = []
	for row: Dictionary in _rows():
		if String(row.get("step", "")) != "":
			steps.append(StringName(String(row["id"])))
	var missing: Array[StringName] = steps.filter(func(id: StringName) -> bool: return not ids.has(id))
	TestFixtures.check(res, "script: every step row of the sheet is a node of the script",
		not steps.is_empty() and missing.is_empty(), "steps %d missing %s" % [steps.size(), missing])
	var sheet: Dictionary = {}
	for row: Dictionary in _rows():
		sheet[StringName(String(row["id"]))] = String(row.get("step", "")) != ""
	var step_ids: Dictionary = {}
	var counts: Dictionary = {"fx": 0, "other": 0, "repeat": 0, "stray": []}
	for node: EventNode in script.nodes:
		if node.id == &"":
			counts["fx"] += 1
		elif not sheet.has(node.id):
			(counts["stray"] as Array).append(node.id)
		elif not bool(sheet[node.id]):
			counts["other"] += 1
		elif step_ids.has(node.id):
			counts["repeat"] += 1
		else:
			step_ids[node.id] = true
	TestFixtures.check(res, "script: the step node count equals the step row count and every line node is a sheet row",
		step_ids.size() == steps.size() and (counts["stray"] as Array).is_empty(),
		"nodes %d: step %d of %d rows, stepless rows %d, repeats %d, fx %d, stray %s" % [script.nodes.size(),
		step_ids.size(), steps.size(), counts["other"], counts["repeat"], counts["fx"], counts["stray"]])
	var dup: Array = labels.keys().filter(func(l: Variant) -> bool: return int(labels[l]) > 1)
	var lost: Array[StringName] = jumps.filter(func(j: StringName) -> bool: return not labels.has(j))
	TestFixtures.check(res, "script: labels are unique and every jump names a label", dup.is_empty() and lost.is_empty(),
		"dup %s lost %s" % [dup, lost])
	var chapters: int = labels.keys().filter(func(l: Variant) -> bool:
		return String(l).begins_with(OnboardingFlow.CHAPTER_PREFIX)).size()
	TestFixtures.check(res, "script: the first node is the intro chapter and chapters mark the script",
		script.nodes[0].label == &"ch_intro" and chapters >= 8, "chapters %d" % chapters)


static func _case_spelling(res: Dictionary) -> void:
	var bad: Array[String] = []
	var named: int = 0
	for row: Dictionary in _rows():
		var text: String = String(row.get("text", ""))
		if text.contains("Mercday"):
			bad.append(String(row["id"]))
		if text.contains("MercDay"):
			named += 1
	TestFixtures.check(res, "sheet: every row naming the game reads MercDay", named > 0 and bad.is_empty(),
		"named %d bad %s" % [named, bad])


static func _case_tour(res: Dictionary) -> void:
	var seen: Array[int] = []
	seen.append_array(OnboardingFx.TOUR)
	for id: Variant in OnboardingFx.TOUR_SKIPPED:
		seen.append(int(id))
	seen.sort()
	var all: Array[int] = []
	for i in MapNations.COUNT:
		all.append(i + 1)
	TestFixtures.check(res, "tour: TOUR plus TOUR_SKIPPED covers every nation id once", seen == all, "%s" % [seen])
	var unknown: Array = OnboardingFx.HELD_FX.filter(func(n: StringName) -> bool:
		return not (OnboardingFx.FX_NAMES + OnboardingFx.KIND_NAMES).has(n))
	TestFixtures.check(res, "tour: every held fx name is an fx or kind name", unknown.is_empty(), "%s" % [unknown])


#A HUD on route new: the flow makes the one new-game call, then the HUD wires and the flow plays.
static func _boot(host: Node, pending: Dictionary = {}, staffed: bool = false, flags: Dictionary = {},
		prep: Callable = Callable()) -> Array:
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	hud.autostart = false
	var flow: OnboardingFlow = OnboardingFlow.new()
	hud._flow = flow
	hud.add_child(flow)
	if pending.is_empty():
		flow.start_game()
	else:
		GameState.start_new_game(OnboardingFlow.NEW_GAME_OPTS)
		GameState.bank_notes = RESUME_BANK
		Onboarding.begin(true)
		for key: Variant in flags:
			Onboarding.set_flag(StringName(key), flags[key])
		if staffed:
			OnboardingFx._skip_hires()
		OnboardingFlow.pending_runner = pending
	if prep.is_valid():
		prep.call()
	host.add_child(hud)
	var layer: MercdaveLayer = hud.get_node(^"Root/MercdaveLayer") as MercdaveLayer
	if flow.runner != null:
		flow.runner.echo = false
	return [hud, flow, layer]


#Readies a booted flow for a full drive: no tour stops and a short target wait.
static func _ready_drive(boot: Array) -> void:
	var flow: OnboardingFlow = boot[1]
	flow.tour_step_s = 0.0
	flow.runner.wait_limit_s = WAIT_S


#Fails the case when the booted flow has no runner.
static func _no_runner(res: Dictionary, flow: OnboardingFlow, case_name: String) -> bool:
	if flow.runner != null:
		return false
	TestFixtures.check(res, "%s: route new starts the flow on the HUD runner" % case_name, false, "")
	return true


static func _drop(host: Node, boot: Array) -> void:
	var flow: OnboardingFlow = boot[1] if is_instance_valid(boot[1]) else null
	if flow != null and flow.runner != null:
		flow.runner.stop()
		flow.runner.echo = true
	Onboarding.end()
	OnboardingFlow.pending_runner = {}
	Mercdave.reset_for_tests()
	for key: Variant in GameState.results.keys():
		if int(key) >= RESULT_ID:
			GameState.results.erase(key)
	(boot[0] as Node).queue_free()
	await TestFixtures.frames(host, 2)


static func _ctx(answers: Dictionary, failed: bool = false, scold: bool = true) -> Dictionary:
	return {"answers": answers, "failed": failed, "scold": scold, "warned": [], "flags": {}, "scolded": {}, "modes": {},
		"labels": [], "states": {}, "marks": 0, "held": {}, "played": {},
		"bank53": -1, "price": -1, "hidden": false, "dismiss_held": true, "real": {}, "braces": [], "stalled": [],
		"stuck": &"", "last": null, "meta": {}, "audit": [], "audited": {}, "passed": {}, "free_fx": {}, "free_click": {},
		"typed_press": 0, "name": GUILD_NAME, "settle_card": false, "card_sizes": {},
		"card_hidden": {}, "card_brief": {}, "probe": {"menu": []}, "cycle": [], "prev": &"", "stop": -1, "at60": [],
		"tally_frames": false, "tally": {}}


#A settled probe two frames after a logo line shows, since the drive can answer a line inside an audit's wait.
static func _probe_later(host: Node, flow: OnboardingFlow, id: StringName, ctx: Dictionary) -> void:
	await TestFixtures.frames(host, 2)
	if is_instance_valid(flow):
		_probe(flow, id, ctx, true)


#Answers each line as a player would until the line until_id or one of until_any shows or the script ends; returns the
#ids shown in order.
static func _drive(host: Node, flow: OnboardingFlow, layer: MercdaveLayer, ctx: Dictionary,
		until_id: StringName = &"", until_any: Array[StringName] = []) -> Array[StringName]:
	var runner: DialogueRunner = flow.runner
	var shown: Array[StringName] = []
	var note: Callable = func(id: StringName) -> void:
		_probe(flow, id, ctx)
		if LOGO_LINES.has(id):
			_probe_later(host, flow, id, ctx)
		ctx["stop"] = flow.last_stop
		shown.append(id)
	var mark: Callable = func(label: StringName) -> void:
		if String(label).begins_with(OnboardingFlow.CHAPTER_PREFIX):
			(ctx["labels"] as Array).append(label)
			if SaveGame._marked.has(OnboardingFlow.SAVE_ID):
				ctx["marks"] = int(ctx["marks"]) + 1
				SaveGame._marked.erase(OnboardingFlow.SAVE_ID)
			(ctx["states"] as Dictionary)[label] = (OnboardingFlow._write(null)["runner"] as Dictionary).duplicate(true)
			(ctx["flags"] as Dictionary)[label] = (Onboarding.to_dict()["flags"] as Dictionary).duplicate(true)
			(ctx["held"] as Dictionary)[label] = flow.view != null and flow.view.is_locked()
	runner.line_shown.connect(note)
	runner.label_reached.connect(mark)
	var watch: Callable = func(id: StringName) -> void: _read_card(host, layer, shown, ctx, id)
	if bool(ctx["settle_card"]):
		runner.line_shown.connect(watch)
	var acted: int = -1
	var waited: int = 0
	var acted_ms: int = Time.get_ticks_msec()
	var seen: int = runner.warnings.size()
	var was: int = 0
	for i in DRIVE_CAP:
		await host.get_tree().process_frame
		for text: String in runner.warnings.slice(seen):
			(ctx["warned"] as Array).append([text] + shown.slice(maxi(was - 1, 0)))
		seen = runner.warnings.size()
		was = shown.size()
		if not is_instance_valid(flow) or not flow.alive():
			break
		if not shown.is_empty() and (shown.back() == until_id or until_any.has(shown.back())):
			break
		if not shown.is_empty() and acted != shown.size() and bool(ctx["settle_card"]):
			await TestFixtures.frames(host, 2)
		var at: StringName = shown.back() if not shown.is_empty() else &""
		_probe(flow, at, ctx, true)
		waited = waited + 1 if acted == shown.size() else 0
		if waited == 0:
			acted_ms = Time.get_ticks_msec()
		if waited > STUCK_FRAMES and Time.get_ticks_msec() - acted_ms > STUCK_MS:
			ctx["stuck"] = at
			break
		if acted != shown.size():
			(ctx["modes"] as Dictionary)[at] = flow.mode()
			var vars: Dictionary = runner.save_state()["vars"] as Dictionary
			if EventBook.parse_line(EventBook.text(at), vars).plain().contains("{"):
				(ctx["braces"] as Array).append(at)
			if at == &"ob_45" and int(ctx["price"]) < 0:
				ctx["price"] = int(GuildBuild.can_upgrade(GuildBuild.PART_MAIN)["cost"])
			if at == &"ob_53" and int(ctx["bank53"]) < 0:
				ctx["bank53"] = GameState.bank_notes
				var founded: Dictionary = CampaignParts.meta_row()
				(ctx["meta"] as Dictionary)["nation"] = founded["nation"]
				(ctx["meta"] as Dictionary)["settlement"] = founded["settlement"]
			if at == &"ob_07":
				var named: Dictionary = CampaignParts.meta_row()
				(ctx["meta"] as Dictionary)["named"] = named["guild_name"]
				(ctx["meta"] as Dictionary)["unfounded"] = named["nation"]
			if at == &"ob_60" and (ctx["at60"] as Array).is_empty():
				var dialogs: int = _open_count(host, "ConfirmDialog")
				ctx["at60"] = [OnboardingFx.runs_sent(), dialogs, _open_count(host, "ContractViewer")]
			await _shoot(host, at, layer)
		await _audit(host, flow, layer, runner, at, ctx)
		match runner._wait:
			&"say":
				layer.card.advanced.emit()
			&"ask":
				layer.card.choice.emit(_answer_of(ctx, at))
			&"type":
				if runner.entry != null and runner.entry.visible:
					runner.entry._text = String(ctx["name"])
					runner.entry.press_confirm()
			&"click":
				if acted != shown.size():
					_click(flow, at, ctx)
				elif waited % 10 == 0 and waited < STALL_FRAMES:
					_click(flow, at, ctx, true)
				elif waited == STALL_FRAMES:
					(ctx["stalled"] as Array).append(at)
					_refusal = _hire_refusal()
			&"fx":
				_fx(flow, layer, at, ctx)
		acted = shown.size()
	runner.line_shown.disconnect(note)
	runner.label_reached.disconnect(mark)
	if runner.line_shown.is_connected(watch):
		runner.line_shown.disconnect(watch)
	return shown


#The answer a drive gives at line at; an array answer steps on each time the line shows.
static func _answer_of(ctx: Dictionary, at: StringName) -> String:
	var answer: Variant = (ctx["answers"] as Dictionary).get(at, SEND_ANSWERS.get(at, "Yes"))
	if not (answer is Array):
		return String(answer)
	var played: Dictionary = ctx["played"] as Dictionary
	var turn: int = int(played.get(at, 0))
	played[at] = turn + 1
	return String((answer as Array)[mini(turn, (answer as Array).size() - 1)])


#Two frames after a line shows: the card size of the line, kept at its largest, or the line marked hidden when the card
#is; a line the runner leaves within those two frames is marked brief.
static func _read_card(host: Node, layer: MercdaveLayer, shown: Array[StringName], ctx: Dictionary, id: StringName) -> void:
	var count: int = shown.size()
	await TestFixtures.frames(host, 2)
	if not is_instance_valid(layer):
		return
	var sizes: Dictionary = ctx["card_sizes"]
	if shown.size() != count:
		(ctx["card_brief"] as Dictionary)[id] = true
	elif layer.card.visible:
		sizes[id] = (sizes.get(id, Vector2.ZERO) as Vector2).max(layer.card.size)
	else:
		(ctx["card_hidden"] as Dictionary)[id] = true


#Once per input step: the card keeps off the lit control (an entry panel always, else whenever a side has room), the
#pointer reaches it through the shield, the open dialog sits centred above the bottom bar (a taller one from the top),
#the painter and the nation card lie inside the view and the card keeps its size. A paint or pick step takes its
#controls from the flow, so one that opens no hole over them is a fault; on the paint step a press paints a cell.
static func _audit(host: Node, flow: OnboardingFlow, layer: MercdaveLayer, runner: DialogueRunner, at: StringName,
		ctx: Dictionary) -> void:
	if _click_of(at) == &"results_done":
		if bool(ctx["tally_frames"]):
			await _await_tally(host, flow, ctx)
		else:
			_watch_tally(flow)
	var wait: StringName = runner._wait
	var key: String = "%s/%s" % [at, wait]
	var passed: Dictionary = ctx["passed"]
	if not [&"type", &"click", &"fx"].has(wait) or (ctx["audited"] as Dictionary).has(key) or passed.has(key):
		return
	if wait == &"type" and not (runner.entry != null and runner.entry.visible):
		return
	var expected: Array[Control] = _fx_controls(flow) if wait == &"fx" else ([] as Array[Control])
	var target: Rect2 = Rect2()
	var until: int = Time.get_ticks_msec() + int((WAIT_S + 0.2) * 1000.0) if wait == &"click" else 0
	var tries: int = 0
	while tries < 30 or Time.get_ticks_msec() < until:
		target = runner.entry.panel_rect() if wait == &"type" else runner._target_rect
		if target.has_area():
			break
		tries += 1
		await host.get_tree().process_frame
	if not target.has_area() and expected.is_empty():
		passed[key] = true
		if wait == &"fx":
			(ctx["free_fx"] as Dictionary)[key] = true
		elif wait == &"click":
			(ctx["free_click"] as Dictionary)[key] = true
		return
	(ctx["audited"] as Dictionary)[key] = true
	var bad: Array = ctx["audit"]
	var paints: bool = flow.painter != null and expected.has(flow.painter)
	var frozen: bool = paints and layer.card.is_typing()
	var card_mode: Node.ProcessMode = layer.card.process_mode
	if frozen:
		layer.card.process_mode = Node.PROCESS_MODE_DISABLED
	var settle_end: int = Time.get_ticks_msec() + SETTLE_MS
	while layer.focus.level < 1.0 and Time.get_ticks_msec() < settle_end:
		await host.get_tree().process_frame
	await host.get_tree().process_frame
	if target.has_area() and layer.focus.level < 1.0:
		bad.append("%s focus level %.2f after %d ms" % [key, layer.focus.level, SETTLE_MS])
	await _still(host, expected)
	if frozen:
		layer.card.process_mode = card_mode
		await _audit_typing_press(host, flow, layer, key, ctx)
	target = runner.entry.panel_rect() if wait == &"type" else runner._target_rect
	var view: Rect2 = layer.get_viewport_rect()
	var card: Rect2 = layer.card.get_global_rect()
	if layer.card.visible and target.has_area():
		var room: bool = CardPlacement.roomiest(target, Vector2(CardPlacement.DOCK_W, card.size.y), view).has_area()
		var strict: bool = room or wait == &"type"
		if (strict and card.intersects(target)) or (not strict and card.has_point(target.get_center())):
			bad.append("%s card %s over target %s" % [key, card, target])
		var ring: Rect2 = layer.focus.ring_rect()
		if strict and layer.focus.visible and ring.has_area() and card.intersects(ring):
			bad.append("%s card %s over focus ring %s" % [key, card, ring])
	if layer.card.visible and (card.size.x < CardPlacement.DOCK_W - SIZE_SLACK or card.size.x > HintCard.EVENT_W + SIZE_SLACK
			or card.size.y > CARD_MAX_H):
		bad.append("%s card size %s" % [key, card.size])
	if paints and layer.card.visible and card.intersects(flow.painter.get_global_rect()):
		bad.append("%s card %s over painter %s" % [key, card, flow.painter.get_global_rect()])
	var aims: Array[Control] = expected
	var spots: Array[Rect2] = []
	for c: Control in expected:
		spots.append(c.get_global_rect())
	if expected.is_empty() and wait == &"click" and not runner._ready_targets.is_empty():
		for c: Control in runner._ready_targets:
			spots.append(c.get_global_rect())
	elif expected.is_empty():
		spots = runner._extra_holes.duplicate() if wait == &"fx" else ([target] as Array[Rect2])
	for i: int in spots.size():
		var spot: Rect2 = spots[i]
		if not aims.is_empty() and not runner._extra_holes.any(func(hole: Rect2) -> bool: return hole.encloses(spot)):
			bad.append("%s no hole over %s" % [key, spot])
		var hit: Control = await EventShieldTests.hover(host, spot.get_center())
		var reached: bool = hit != null and hit != layer.shield and hit != layer.card and not layer.card.is_ancestor_of(hit)
		if not aims.is_empty():
			reached = hit != null and (hit == aims[i] or aims[i].is_ancestor_of(hit))
		if not reached:
			bad.append("%s pointer at %s reaches %s" % [key, spot.get_center(), hit])
	for c: Control in expected:
		var flag: BuildSiteFlag = c as BuildSiteFlag
		if flag == null:
			continue
		var chip: Rect2 = (flag.get_node(flag.label_path) as Control).get_global_rect()
		if layer.card.visible and card.intersects(chip):
			bad.append("%s card %s over site chip %s" % [key, card, chip])
		if not runner._extra_holes.any(func(hole: Rect2) -> bool: return hole.grow(SIZE_SLACK).encloses(chip)):
			bad.append("%s no hole over site chip %s in %s" % [key, chip, runner._extra_holes])
	if paints:
		await _audit_paint(host, flow, layer, key, bad)
	if flow.view != null and expected.has(flow.view) and flow.popup != null:
		await _audit_popup(host, flow, key, bad)
	var top: Control = GuiFrameStack.top()
	if top is GuiModal and top.is_visible_in_tree():
		var panel: Rect2 = (top as GuiModal).panel_rect()
		var band: Rect2 = CardPlacement.band(view.size)
		var fits: bool = panel.size.y <= band.size.y
		var level: bool = absf(panel.get_center().y - band.get_center().y) <= 8.0 if fits else panel.position.y <= 8.0
		if not view.encloses(panel) or absf(panel.get_center().x - view.get_center().x) > 8.0 or not level:
			bad.append("%s dialog %s off centre in %s" % [key, panel, band])
	if flow.painter != null and flow.painter.is_visible_in_tree():
		var frame: Rect2 = flow.painter.get_global_rect()
		if not view.encloses(frame) or frame.get_center().distance_to(view.get_center()) > 1.0:
			bad.append("%s painter %s off centre in %s" % [key, frame, view])
	var lit: Array[Rect2] = spots.duplicate()
	if target.has_area() and not lit.has(target) and layer.focus.ring_rects().size() <= 1:
		lit.append(target)
	for part: Rect2 in layer.focus.shade_rects() if layer.focus.visible else ([] as Array[Rect2]):
		var shade: Rect2 = layer.focus.get_global_transform() * part
		for rect: Rect2 in lit:
			if shade.intersects(rect):
				bad.append("%s shade %s over lit %s" % [key, shade, rect])
	var spared: Array[Node] = [layer.card]
	spared.append_array(expected)
	if wait == &"type":
		spared.append(runner.entry)
	var row: EventTargetRow = runner.targets.row(_click_of(at)) if wait == &"click" and runner.targets != null else null
	var aimed: Control = runner._find(row) if row != null else null
	if aimed != null:
		spared.append(aimed)
	_audit_layer_paint(layer, lit, spared, key, bad)
	if paints:
		await _audit_confirm(host, flow.painter, key, bad)


#Every visible item of the layer outside the card, the focus node and the lit controls that meets a lit rect paints
#nothing inside its rect; the focus outline keeps a clear interior and a border.
static func _audit_layer_paint(layer: MercdaveLayer, lit: Array[Rect2], spared: Array[Node], key: String,
		bad: Array) -> void:
	var outline: StyleBoxFlat = layer.outline.get_theme_stylebox(&"panel") as StyleBoxFlat
	if outline == null or not _clear_box(outline) or mini(mini(outline.border_width_left, outline.border_width_right),
			mini(outline.border_width_top, outline.border_width_bottom)) <= 0:
		var looks: String = "missing" if outline == null else "fill %s draw_center %s borders %d %d %d %d" % [
			outline.bg_color, outline.draw_center, outline.border_width_left, outline.border_width_top,
			outline.border_width_right, outline.border_width_bottom]
		bad.append("%s focus outline fills its interior or has no border: %s" % [key, looks])
	for node: Node in layer.find_children("*", "CanvasItem", true, false):
		var item: CanvasItem = node as CanvasItem
		if item == layer.focus or not item.is_visible_in_tree() or not _paints_interior(item):
			continue
		if spared.any(func(s: Node) -> bool: return s != null and (s == item or s.is_ancestor_of(item))):
			continue
		var rect: Rect2 = (item as Control).get_global_rect() if item is Control \
			else item.get_global_transform() * (item as Sprite2D).get_rect()
		for spot: Rect2 in lit:
			if rect.intersects(spot):
				bad.append("%s %s paints %s over lit %s" % [key, layer.get_path_to(item), rect, spot])


static func _paints_interior(item: CanvasItem) -> bool:
	if item is ColorRect:
		return (item as ColorRect).color.a > 0.0
	if item is TextureRect:
		return (item as TextureRect).texture != null
	if item is NinePatchRect:
		return (item as NinePatchRect).texture != null
	if item is Sprite2D:
		return (item as Sprite2D).texture != null
	if item is Panel or item is PanelContainer:
		return not _clear_box((item as Control).get_theme_stylebox(&"panel"))
	return false


static func _clear_box(box: StyleBox) -> bool:
	var flat: StyleBoxFlat = box as StyleBoxFlat
	return box == null or box is StyleBoxEmpty or (flat != null and (flat.bg_color.a <= 0.0 or not flat.draw_center))


#Waits until the controls, and the chips of the guild flags among them, keep their rects for STILL_FRAMES frames in a row
#(a flag follows the map camera every frame), at most STILL_CAP frames.
static func _still(host: Node, controls: Array[Control]) -> void:
	var watched: Array[Control] = []
	watched.append_array(controls)
	for c: Control in controls:
		var flag: BuildSiteFlag = c as BuildSiteFlag
		if flag != null:
			watched.append(flag.get_node(flag.label_path) as Control)
	if watched.is_empty():
		return
	var last: Array[Rect2] = []
	var steady: int = 0
	for _i: int in STILL_CAP:
		var now: Array[Rect2] = []
		for c: Control in watched:
			now.append(c.get_global_rect() if is_instance_valid(c) else Rect2())
		steady = steady + 1 if now == last else 0
		if steady >= STILL_FRAMES:
			return
		last = now
		await host.get_tree().process_frame


#The controls an fx step waits on, read from the flow: the open painter, the map in a nation pick, the guild flags in
#a site pick; empty for an fx that takes no input.
static func _fx_controls(flow: OnboardingFlow) -> Array[Control]:
	var out: Array[Control] = []
	var guild: GuildHud = flow.guild_hud()
	if flow.painter != null and flow.painter.is_visible_in_tree():
		out.append(flow.painter)
	elif flow.view != null and flow.view.nation_pick and flow.nation < 0:
		out.append(flow.view)
	elif flow.site_id == "" and guild != null and not guild.flags().is_empty():
		out.assign(guild.flags())
	return out


#A press and release pushed through the viewport on the middle cell of the canvas paints it in the chosen swatch once the
#card has finished typing.
static func _audit_paint(host: Node, flow: OnboardingFlow, layer: MercdaveLayer, key: String, bad: Array) -> void:
	var painter: LogoPainter = flow.painter
	var canvas: Control = painter.get_node(painter.canvas_path) as Control
	for i: int in 240:
		if not layer.card.is_typing():
			break
		await host.get_tree().process_frame
	await _paint_cell(host, painter, canvas, Vector2i(LogoPainter.SIDE / 2, LogoPainter.SIDE / 2), key, bad)
	await _press_swatch(host, painter, LATER_SWATCH, key, bad)
	await _press_tool(host, painter, painter.fill_path, LogoPainter.Brush.FILL, key, bad)
	await _press_tool(host, painter, painter.erase_path, LogoPainter.Brush.ERASE, key, bad)
	await _press_tool(host, painter, painter.paint_path, LogoPainter.Brush.PAINT, key, bad)
	await EventShieldTests.press_at(host, (painter.get_node(painter.clear_path) as Control).get_global_rect().get_center())
	if painter.pixels().count(LogoPainter.WHITE_INDEX) != painter.pixels().size():
		bad.append("%s press on Clear left %d painted cells" % [key,
			painter.pixels().size() - painter.pixels().count(LogoPainter.WHITE_INDEX)])
	var row: int = LogoPainter.SIDE / 8
	var stops: Array[Vector2] = []
	for x: int in [2, 7, 12]:
		stops.append(canvas.get_global_transform() * ((Vector2(x, row) + Vector2(0.5, 0.5)) * LogoPainter.CELL_PX))
	await EventShieldTests.drag_at(host, stops)
	var missed: Array[int] = []
	for x: int in range(2, 13):
		if painter.pixels()[row * LogoPainter.SIDE + x] != painter.swatch:
			missed.append(x)
	if not missed.is_empty():
		bad.append("%s drag along row %d left cells %s unpainted" % [key, row, missed])


#A press on a paint tool pushed through the viewport sets the brush and leaves that tool alone pressed in its group.
static func _press_tool(host: Node, painter: LogoPainter, path: NodePath, brush: LogoPainter.Brush, key: String,
		bad: Array) -> void:
	var button: BevelButton = painter.get_node(path)
	await EventShieldTests.press_at(host, button.get_global_rect().get_center())
	var lit: Array[bool] = []
	for other: NodePath in [painter.paint_path, painter.fill_path, painter.erase_path]:
		lit.append((painter.get_node(other) as BaseButton).button_pressed == (other == path))
	if painter.brush != brush or lit.has(false):
		bad.append("%s press on %s left brush %d group %s" % [key, button.name, painter.brush, lit])


#A press on Confirm pushed through the viewport sends the canvas pixels once.
static func _audit_confirm(host: Node, painter: LogoPainter, key: String, bad: Array) -> void:
	var want: PackedByteArray = painter.pixels()
	var got: Array[PackedByteArray] = []
	var hear: Callable = func(pixels: PackedByteArray) -> void: got.append(pixels)
	painter.confirmed.connect(hear)
	await EventShieldTests.press_at(host, (painter.get_node(painter.confirm_path) as Control).get_global_rect().get_center())
	if is_instance_valid(painter) and painter.confirmed.is_connected(hear):
		painter.confirmed.disconnect(hear)
	if got.size() != 1 or got[0] != want:
		bad.append("%s press on Confirm sent %d pixel sets, the first equals the canvas %s" % [key, got.size(),
			not got.is_empty() and got[0] == want])


#The card is frozen while the audit settles, so the line the runner started still types: a press on a quarter cell of
#the canvas finishes the typing and paints the cell; with the line shown again a press on a swatch finishes it and picks it.
static func _audit_typing_press(host: Node, flow: OnboardingFlow, layer: MercdaveLayer, key: String,
		ctx: Dictionary) -> void:
	var painter: LogoPainter = flow.painter
	var canvas: Control = painter.get_node(painter.canvas_path) as Control
	var bad: Array = ctx["audit"]
	var quarter: int = LogoPainter.SIDE / 4
	var typing: bool = layer.card.is_typing()
	if not typing:
		bad.append("%s the line finished before the canvas press" % key)
	await _paint_cell(host, painter, canvas, Vector2i(quarter, quarter), "%s while the card types" % key, bad)
	if typing:
		ctx["typed_press"] = int(ctx["typed_press"]) + 1
	if layer.card.is_typing():
		bad.append("%s the line still types after a press on the canvas" % key)
	layer.card.show_line(layer.card._line, flow.runner._step, layer.card.wait_label.text)
	if not layer.card.is_typing():
		bad.append("%s the line shown again does not type" % key)
	await _press_swatch(host, painter, TYPING_SWATCH, "%s while the card types" % key, bad)
	if layer.card.is_typing():
		bad.append("%s the line still types after a press on a swatch" % key)
	for pick: Array in [[painter.fill_path, LogoPainter.Brush.FILL], [painter.erase_path, LogoPainter.Brush.ERASE],
			[painter.paint_path, LogoPainter.Brush.PAINT]]:
		layer.card.show_line(layer.card._line, flow.runner._step, layer.card.wait_label.text)
		await _press_tool(host, painter, pick[0], pick[1], "%s while the card types" % key, bad)
		if layer.card.is_typing():
			bad.append("%s the line still types after a press on a tool" % key)


static func _paint_cell(host: Node, painter: LogoPainter, canvas: Control, cell: Vector2i, key: String, bad: Array) -> void:
	var slot: int = cell.y * LogoPainter.SIDE + cell.x
	var before: int = painter.pixels()[slot]
	var point: Vector2 = canvas.get_global_transform() * ((Vector2(cell) + Vector2(0.5, 0.5)) * LogoPainter.CELL_PX)
	await EventShieldTests.press_at(host, point)
	var after: int = painter.pixels()[slot]
	if after == before or after != painter.swatch:
		bad.append("%s press at %s left cell %s at %d (swatch %d)" % [key, point, cell, after, painter.swatch])


#A pointer move then a press pushed through the viewport on a swatch: the wheel hovers it, picks it and the painter
#paints with it.
static func _press_swatch(host: Node, painter: LogoPainter, index: int, key: String, bad: Array) -> void:
	var wheel: PaletteWheel = painter.get_node(painter.wheel_path) as PaletteWheel
	var point: Vector2 = wheel.get_global_transform() * wheel.swatch_centre(index)
	var hit: Control = await EventShieldTests.hover(host, point)
	var hovered: int = wheel.hovered
	await EventShieldTests.press_at(host, point)
	if hit != wheel or hovered != index or wheel.selected != index or painter.swatch != index:
		bad.append("%s swatch %d at %s reaches %s, hovered %d picked %d painter %d" % [key, index, point, hit, hovered,
			wheel.selected, painter.swatch])


#The nation card opened at the bottom right corner stays inside the view and takes the pointer through its hole.
static func _audit_popup(host: Node, flow: OnboardingFlow, key: String, bad: Array) -> void:
	var view: Rect2 = host.get_viewport().get_visible_rect()
	flow.popup.open_for(int(GuildSites.legal_ids()[0]), view.end - Vector2(4, 4))
	await TestFixtures.frames(host, 3)
	var rect: Rect2 = flow.popup.get_global_rect()
	var hit: Control = await EventShieldTests.hover(host, rect.get_center())
	if not view.encloses(rect) or hit == null or not (hit == flow.popup or flow.popup.is_ancestor_of(hit)):
		bad.append("%s nation card %s in %s reaches %s" % [key, rect, view, hit])
	flow.popup.close()
	await host.get_tree().process_frame


#Presses the control the runner finds for the row when it is ready, as a player would.
static func _click(flow: OnboardingFlow, at: StringName, ctx: Dictionary, retry: bool = false) -> void:
	var runner: DialogueRunner = flow.runner
	var target: StringName = EventBook.parse_line(EventBook.text(at), {}).click
	if OnboardingFx.SPEED_OF.has(target):
		if bool(ctx["scold"]) and runner._scold_node != null and not (ctx["scolded"] as Dictionary).has(at):
			(ctx["scolded"] as Dictionary)[at] = true
			GameState.set_speed(ClockRunner.Speed.PLAY)
			runner._on_ticked(0, DialogueRunner.SCOLD_MINUTES)
		elif not (ctx["real"] as Dictionary).has(at):
			var speeds: Control = runner._find(runner.targets.row(target)) if runner.targets != null else null
			var mode: int = int(OnboardingFx.SPEED_OF[target])
			var pool: Array[Node] = []
			if speeds is SpeedButton:
				pool.append(speeds)
			elif speeds != null:
				pool = speeds.get_children()
			for button: Node in pool:
				var fits: bool = button is SpeedButton and (button as SpeedButton).speed_mode == mode
				if fits and EventTargets.is_ready(button as Control) and _press(button as Control):
					(ctx["real"] as Dictionary)[at] = true
		return
	var row: EventTargetRow = runner.targets.row(target) if runner.targets != null else null
	var control: Control = runner._find(row) if row != null else null
	var real: Dictionary = ctx["real"] as Dictionary
	if retry and real.has(at):
		if control == null or control == ctx["last"]:
			control = _confirm_button(flow.hud)
		if control != null and control != ctx["last"] and EventTargets.is_ready(control) and _push(flow, target, control):
			ctx["last"] = control
		return
	if control != null and EventTargets.is_ready(control) and _push(flow, target, control):
		real[at] = true
		ctx["last"] = control


#The results tally runs to its end, as it does while a player reads the lines over it, so Continue can take the press.
static func _watch_tally(flow: OnboardingFlow) -> void:
	for found: Node in flow.get_tree().root.find_children("*", "ContractResults", true, false):
		var panel: ContractResults = found as ContractResults
		if panel != null and not panel.is_finished():
			panel.skip_to_end()


#Waits frame by frame up to TALLY_MS for the results tally to finish on its own clock; the first panel seen records
#{frames, from, to, finished} in ctx["tally"], from and to the panel clock before and after.
static func _await_tally(host: Node, flow: OnboardingFlow, ctx: Dictionary) -> void:
	if not (ctx["tally"] as Dictionary).is_empty():
		return
	var panel: ContractResults = null
	for found: Node in flow.get_tree().root.find_children("*", "ContractResults", true, false):
		panel = found as ContractResults
	if panel == null:
		return
	var from: float = panel.time()
	var frames: int = 0
	var until: int = Time.get_ticks_msec() + TALLY_MS
	while is_instance_valid(panel) and not panel.is_finished() and Time.get_ticks_msec() < until:
		await host.get_tree().process_frame
		frames += 1
	var done: bool = is_instance_valid(panel) and panel.is_finished()
	ctx["tally"] = {"frames": frames, "from": from, "to": panel.time() if done else -1.0, "finished": done}


#A pushed press at the window pixel of the control for the dispatch rows, once the shield is open over it, as a player
#presses a lit control; the other rows press through _press.
static func _push(flow: OnboardingFlow, target: StringName, control: Control) -> bool:
	if not PUSHED_CLICKS.has(target):
		return _press(control)
	var shield: HintShield = flow.runner.mercdave_layer().shield
	var lit: bool = shield.pass_all or shield.in_hole(control.get_global_rect().get_center())
	if shield.visible and shield.event_mode and not lit:
		return false
	window_click(flow, control)
	return true


static func _press(control: Control) -> bool:
	if control is NotificationItem:
		window_click(control, control)
		return true
	var button: BaseButton = control as BaseButton
	if button == null:
		var inner: Array[Node] = control.find_children("*", "BaseButton", true, false)
		button = inner[0] as BaseButton if not inner.is_empty() else null
	if button != null and button.disabled:
		return false
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = control.size / 2.0
	control.gui_input.emit(click)
	if button != null:
		if button.toggle_mode:
			button.button_pressed = not button.button_pressed
		button.pressed.emit()
	return true


#A left press and release at the window pixel over the middle of control, pushed through its viewport.
static func window_click(host: Node, control: Control) -> void:
	var vp: Viewport = host.get_viewport()
	var at: Vector2 = vp.get_final_transform() * control.get_global_rect().get_center()
	for down: bool in [true, false]:
		vp.push_input(mouse_button(at, down))


#A left button event at window position, held down or let go.
static func mouse_button(at: Vector2, down: bool) -> InputEventMouseButton:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	if down:
		click.button_mask = MOUSE_BUTTON_MASK_LEFT
	click.position = at
	click.global_position = at
	return click


#Visible nodes of type_name anywhere in the tree.
static func _open_count(host: Node, type_name: String) -> int:
	var count: int = 0
	for found: Node in host.get_tree().root.find_children("*", type_name, true, false):
		if found is CanvasItem and (found as CanvasItem).is_visible_in_tree():
			count += 1
	return count


static func window_key(host: Node, keycode: Key) -> void:
	host.get_viewport().push_input(TestFixtures.key_event(keycode))
	host.get_viewport().push_input(TestFixtures.key_event(keycode, false))


#Each frame of a drive: the logo on the logo lines and gone on the first continent line, the map uncovered and live on
#that line, no card outside the nation pick, nation titles only during it, and the menu closed once a close-the-menu
#line is left. A settled call comes a frame after its line shows, once the card is placed.
static func _probe(flow: OnboardingFlow, at: StringName, ctx: Dictionary, settled: bool = false) -> void:
	var probe: Dictionary = ctx["probe"]
	var view: MapView = flow.view
	if settled and LOGO_LINES.has(at) and not probe.has(at):
		probe[at] = _logo_state(flow)
	if at == &"ob_13" and not probe.has("live"):
		probe["live"] = [not flow.is_covered(), view != null and view.scene_live()]
		probe["logo_gone"] = flow.logo_frame != null and not flow.logo_frame.is_visible_in_tree()
		probe["fit"] = _fit_state(view)
	var prev: StringName = ctx["prev"]
	if prev != at and _click_of(prev) == &"menu_close":
		(probe["menu"] as Array).append([prev, OnboardingFx._menu_is(null, flow, false)])
	ctx["prev"] = at
	if view == null:
		return
	if flow.popup != null and flow.popup.is_open() and not view.nation_pick:
		probe["stray_card"] = at
	if view.nation_pick:
		probe["picked_in"] = true
		if view.labels() == null or not view.labels().nations_only or not view.labels().is_visible_in_tree():
			probe["pick_labels"] = at


#The shown logo: [shown, centred within 2 px, clear of the card, name centred between the logo and the frame edge, the
#image drawn from the guild logo].
static func _logo_state(flow: OnboardingFlow) -> Array:
	var frame: MarginContainer = flow.logo_frame
	if frame == null or not frame.is_visible_in_tree() or frame.modulate.a < 0.99:
		return [false]
	var box: Rect2 = frame.get_global_rect()
	var mid: Vector2 = flow.get_viewport().get_visible_rect().get_center()
	var layer: MercdaveLayer = MercdaveLayer.live()
	var card: Rect2 = layer.card.get_global_rect() if layer != null and layer.card.is_visible_in_tree() else Rect2()
	var outer: Rect2 = (flow.logo.get_node(flow.logo.outer_path) as Control).get_global_rect()
	var label: Rect2 = (flow.logo.get_node(flow.logo.name_path) as Control).get_global_rect()
	var gaps: Vector2 = Vector2(label.position.x - outer.end.x, box.end.x - label.end.x)
	var shown: Texture2D = (flow.logo.get_node(flow.logo.logo_path) as TextureRect).texture
	var want: ImageTexture = GuildIdentity.texture_of(GuildIdentity.logo, LogoReveal.LOGO_SCALE)
	var same: bool = shown != null and want != null and shown.get_image().get_data() == want.get_image().get_data()
	return [true, box.get_center().distance_to(mid) <= 2.0, card.has_area() and not card.intersects(box),
		absf(gaps.x - gaps.y) <= 2.0 and gaps.y >= 8.0, same]


#The camera on the continent line: [settled, aimed at the centre of PLAY_RECT, the whole of it in view or at least zoom].
static func _fit_state(view: MapView) -> Array:
	var cam: MapCamera = view.camera() if view != null else null
	if cam == null:
		return [false]
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	var aim: Vector2 = MapCamera.clamp_img(play.get_center())
	return [cam.is_settled(), cam.target().distance_to(aim) <= 2.0,
		cam.view_rect_img().encloses(play) or cam.zoom() <= MapConst.ZOOM_MIN + 0.001]


#Why no applicant can be hired, or "" when one can.
static func _hire_refusal() -> String:
	if PromotionsManager.applicants.is_empty():
		return "no applicants"
	for applicant: ApplicantData in PromotionsManager.applicants:
		var reason: String = String(PromotionsManager.can_hire(applicant.id, applicant.ask).get("reason", ""))
		if reason == "":
			return ""
	return String(PromotionsManager.can_hire(PromotionsManager.applicants[0].id,
		PromotionsManager.applicants[0].ask).get("reason", ""))


#The Confirm button of a loan request or accept confirm opened by the row's first press, which a player presses next.
static func _confirm_button(hud: GameHUD) -> Control:
	for type_name: StringName in [&"LoanRequestConfirm", &"LoanAcceptConfirm"]:
		for found: Node in hud.find_children("*", type_name, true, false):
			if (found as Control).is_visible_in_tree():
				return found.find_child("Confirm", true, false) as Control
	return null


static func _fx(flow: OnboardingFlow, layer: MercdaveLayer, at: StringName, ctx: Dictionary) -> void:
	var guild: GuildHud = flow.guild_hud()
	if flow.painter != null and flow.painter.visible:
		flow.painter.confirmed.emit(PackedByteArray())
	elif flow.view != null and flow.view.nation_pick and flow.nation < 0:
		_cycle(flow, ctx)
	elif flow.site_id == "" and guild != null and not guild.flags().is_empty():
		guild.flags()[0].pressed.emit()
	elif GuildBuild.is_busy(GuildBuild.PART_MAIN):
		GuildBuild.finish_job(GuildBuild.PART_MAIN)
	elif at == &"ob_62" and GameState.results.is_empty():
		GameState.publish_result(_walk_result(bool(ctx["failed"])))
	elif at == &"ob_71" and not layer.card.visible:
		ctx["hidden"] = true
		var menu: TimeMenu = flow.hud.bottom_bar.time_menu()
		var locked: int = 0
		for mode: int in 5:
			locked += 1 if menu.speed_button(mode).disabled else 0
		ctx["dismiss_held"] = bool(ctx["dismiss_held"]) and GameState.is_time_held() and locked == 5


#The settled first run the fast forward stands for, crewed by the first merc, so the bell rings as a return rings it.
static func _walk_result(failed: bool) -> ContractResultData:
	var result: ContractResultData = ContractResultData.new()
	result.entry_id = RESULT_ID
	result.failed = failed
	var view: MercView = GameState.view_for_merc(GameState.mercs[0]) if not GameState.mercs.is_empty() else null
	if view != null:
		var member: ResultMemberData = ResultMemberData.new()
		member.uid = view.uid
		member.name = view.name
		member.role = ContractResultData.ROLE_LEADER
		member.hp = Vector2i(view.hp_max, view.hp_max)
		member.ep = Vector2i(view.ep_max, view.ep_max)
		member.mp = Vector2i(view.mp_max, view.mp_max)
		member.xp_need = ExperienceSystem.XP_PER_LEVEL
		member.level_before = view.level
		member.level_after = view.level
		result.members.append(member)
	return result


#The nation pick as a player cycles it: Right opens a card, then each frame records the card's nation and plays the next of
#CYCLE_OPS; once they are done the card is confirmed, or stepped on while it shows a nation with no Confirm.
static func _cycle(flow: OnboardingFlow, ctx: Dictionary) -> void:
	if not flow.popup.is_open():
		window_key(flow, KEY_RIGHT)
		return
	var seen: Array = ctx["cycle"]
	seen.append(flow.popup.nation())
	var op: String = CYCLE_OPS[seen.size() - 1] if seen.size() <= CYCLE_OPS.size() else ""
	if op == "left" or op == "right":
		window_key(flow, KEY_LEFT if op == "left" else KEY_RIGHT)
	elif op == "next" or not flow.popup.confirm_button().is_visible_in_tree():
		window_click(flow, flow.popup.step_button(1))
	else:
		window_click(flow, flow.popup.confirm_button())


#Every runner warning of a drive.
static func _warnings(ctx: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for entry: Array in ctx["warned"]:
		out.append(String(entry[0]))
	return out


static func _click_of(id: StringName) -> StringName:
	return EventBook.parse_line(EventBook.text(id), {}).click


#Click lines of a drive that took no real press, outside lines the scold timer moved on.
static func _unpressed(shown: Array[StringName], ctx: Dictionary) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in shown:
		var target: StringName = EventBook.parse_line(EventBook.text(id), {}).click
		var moved: bool = (ctx["scolded"] as Dictionary).has(id) or (ctx["real"] as Dictionary).has(id)
		if target != &"" and not moved:
			out.append(id)
	return out


static func _loaned() -> int:
	var total: int = 0
	for loan: LoanData in FinanceManager.loans:
		total += loan.principal
	return total


static func _loan_terms() -> Dictionary:
	if FinanceManager.loans.is_empty():
		return {}
	var loan: LoanData = FinanceManager.loans[0]
	return {"rate": loan.rate, "months": loan.months, "first_due": loan.first_due}


#Lets the shown line draw and type out, then saves the viewport as a PNG in shots_dir at the first line of each shot step.
static func _shoot(host: Node, at: StringName, layer: MercdaveLayer) -> void:
	if shots_dir == "":
		return
	if _steps.is_empty():
		for row: Dictionary in _rows():
			_steps[StringName(String(row["id"]))] = String(row.get("step", "")).to_int()
	var step: int = int(_steps.get(at, 0))
	if not SHOT_STEPS.has(step) or _shot.has(step):
		return
	await TestFixtures.frames(host, 2)
	layer.card.finish_typing()
	await TestFixtures.frames(host, 2)
	await RenderingServer.frame_post_draw
	var image: Image = host.get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(shots_dir)
	if image.save_png(shots_dir.path_join("step_%02d.png" % step)) == OK:
		_shot[step] = true


static func _visit(visited: Dictionary, shown: Array[StringName]) -> void:
	for id: StringName in shown:
		visited[id] = true


static func _case_walk(res: Dictionary, host: Node, visited: Dictionary) -> Dictionary:
	var boot: Array = _boot(host)
	var hud: GameHUD = boot[0]
	var flow: OnboardingFlow = boot[1]
	TestFixtures.check(res, "walk: route new starts the flow on the HUD runner", flow.runner != null and flow.alive(),
		"")
	if flow.runner == null:
		await _drop(host, boot)
		return {}
	var runner: DialogueRunner = flow.runner
	var ended: Array[bool] = [false]
	runner.finished.connect(func() -> void: ended[0] = true)
	var clock_ok: bool = GameState.clock != null and GameState.clock.speed == ClockRunner.Speed.PAUSE
	TestFixtures.check(res, "walk: the clock is paused at 08:00 of day one at the first line",
		clock_ok and CampaignClock.now() % (24 * CampaignClock.MINUTES_PER_HOUR) == MORNING,
		"now %d" % CampaignClock.now())
	TestFixtures.check(res, "walk: the top row and the tile grid are hidden before uxIn and the bottom bar shows",
		hud.bottom_bar.is_visible_in_tree() and not hud.top_right.visible and not hud.menu_grid.visible, "")
	_ready_drive(boot)
	var ctx: Dictionary = _ctx(WALK_ANSWERS)
	var shown: Array[StringName] = await _held_drive(host, boot, ctx)
	_visit(visited, shown)
	_flags_at = ctx["flags"]
	TestFixtures.check(res, "walk: the No branch plays name, logo, tour, pick, loan, build, hire, contracts and end",
		shown.has(&"ob_04n") and int(ctx["stop"]) == OnboardingFx.TOUR.back() and shown.has(&"ob_43f") and shown.has(&"ob_55a8")
		and shown.has(&"ob_59r1") and shown.has(&"ob_63d") and not shown.has(&"ob_04y"), "last %s" % [shown.slice(-3)])
	var odds_shown: Array[StringName] = ODDS_LINES.filter(func(id: StringName) -> bool: return shown.has(id))
	var played: Dictionary = ctx["played"] as Dictionary
	var backs: int = int(played.get(&"ob_59om", 0)) + int(played.get(&"ob_59ol", 0))
	TestFixtures.check(res, "walk: each dispatch shows the recap odds line, a Go Back returns to Accept and two runs go out",
		not odds_shown.is_empty() and (backs == 0 or shown.count(&"ob_59a3") >= 2) and shown.has(&"ob_59r2")
		and OnboardingFx.runs_sent() >= 2, "odds %s backs %d runs sent %d" % [odds_shown, backs, OnboardingFx.runs_sent()])
	TestFixtures.check(res, "walk: two runs are out at ob_60 with no dialog open and the contracts window closed",
		ctx["at60"] == [2, 0, 0], "runs, dialogs, viewers %s" % [ctx["at60"]])
	TestFixtures.check(res, "walk: each real press meets its row and no line sticks",
		(ctx["stalled"] as Array).is_empty() and ctx["stuck"] == &"", "stalled %s stuck %s" % [ctx["stalled"], ctx["stuck"]])
	_check_walk(res, "walk", ctx, shown, ended[0])
	var unpressed: Array[StringName] = _unpressed(shown, ctx)
	TestFixtures.check(res, "walk: every click row found its ready control and took a real press",
		unpressed.is_empty() and not (ctx["real"] as Dictionary).is_empty(), "unpressed %s pressed %d" % [unpressed,
		(ctx["real"] as Dictionary).size()])
	TestFixtures.check(res, "walk: a wrong speed held at a speed step brings the scold", not (ctx["scolded"] as Dictionary)
		.is_empty(), "")
	var meta: Dictionary = ctx["meta"] as Dictionary
	TestFixtures.check(res, "walk: the save meta row shows the guild name after the name, the nation and place once founded",
		meta.get("named", "") == GUILD_NAME and String(meta.get("nation", "")) != ""
		and String(meta.get("settlement", "")) != "" and String(meta.get("unfounded", "x")) == "", "%s" % [meta])
	var identity: Dictionary = GuildIdentity.to_dict()
	TestFixtures.check(res, "walk: the guild identity holds no nation or settlement key",
		identity.has("guild_name") and not identity.has("nation") and not identity.has("settlement"), "%s" % [identity.keys()])
	TestFixtures.check(res, "walk: every shown line fills its braces", (ctx["braces"] as Array).is_empty(),
		"%s" % [ctx["braces"]])
	TestFixtures.check(res, "walk: mode is onb on the No branch", String((ctx["modes"] as Dictionary).get(&"ob_05", ""))
		== "onb", "%s" % [(ctx["modes"] as Dictionary).get(&"ob_05", "")])
	TestFixtures.check(res, "walk: the typed name reaches the guild identity", GuildIdentity.guild_name == GUILD_NAME,
		GuildIdentity.guild_name)
	var left: int = OnboardingFx.loan_amount() - int(ctx["price"])
	TestFixtures.check(res, "walk: the loan less the hall price is left once the hall is built",
		int(ctx["price"]) >= 0 and int(ctx["bank53"]) == left, "bank %d price %d" % [int(ctx["bank53"]), int(ctx["price"])])
	TestFixtures.check(res, "walk: two mercs hired and a 500 loan taken", GameState.mercs.size() == 2 and _loaned() == 500,
		"mercs %d loaned %d bank %d refusal %s" % [GameState.mercs.size(), _loaned(), GameState.bank_notes, _refusal])
	_signed = _loan_terms()
	TestFixtures.check(res, "walk: the signed loan has a rate, a term and the fair first due",
		not _signed.is_empty() and int(_signed["months"]) > 0 and float(_signed["rate"]) > 0.0
		and int(_signed["first_due"]) == LoanLogic.FIRST_DUE_FAIR, "%s" % [_signed])
	var dim: int = 0
	for i in GameHUD.GRID_ENTRIES.size():
		dim += 1 if hud.menu_grid.button(i).dimmed else 0
	TestFixtures.check(res, "walk: the end shows the chrome, lights every tile, clears the flags and ends onboarding",
		hud.bottom_bar.visible and dim == 0 and (Onboarding.to_dict()["flags"] as Dictionary).is_empty()
		and not Onboarding.active() and not Mercdave.hints_suppressed, "dim %d active %s" % [dim, Onboarding.active()])
	TestFixtures.check(res, "walk: dismiss hides the card while it waits", bool(ctx["hidden"]), "")
	TestFixtures.check(res, "walk: the clock stays held with the speed bar locked through dismiss and is free at the end",
		bool(ctx["hidden"]) and bool(ctx["dismiss_held"]) and not GameState.is_time_held(),
		"held at end %s" % GameState.is_time_held())
	var chapters: Array[StringName] = []
	for node: EventNode in (load(OnboardingFlow.SCRIPT_PATH) as EventScript).nodes:
		if String(node.label).begins_with(OnboardingFlow.CHAPTER_PREFIX) and node.label != &"ch_intro":
			chapters.append(node.label)
	var lost: Array[StringName] = chapters.filter(func(l: StringName) -> bool: return not (ctx["labels"] as Array).has(l))
	var labels: Array = ctx["labels"] as Array
	TestFixtures.check(res, "walk: the flow marks one onboarding save at each chapter label reached",
		lost.is_empty() and int(ctx["marks"]) == labels.size(), "lost %s marks %d labels %d" % [lost, int(ctx["marks"]),
		labels.size()])
	var held: Dictionary = ctx["held"] as Dictionary
	TestFixtures.check(res, "walk: the map stays locked from the intro through the tour up to the nation pick",
		bool(held.get(&"ch_tour", false)) and bool(held.get(&"ch_pick", false)), "%s" % [held])
	var saved: Dictionary = ctx["states"].get(&"ch_pick", {}) as Dictionary
	TestFixtures.check(res, "walk: the save section runner holds the chapter label", String(saved.get("label", ""))
		== "ch_pick" and saved.has("nation") and saved.has("site_id"), "%s" % [saved.keys()])
	TestFixtures.check(res, "walk: no runner warning during the drive", _warnings(ctx).is_empty(), "%s" % [_warnings(ctx)])
	await _drop(host, boot)
	return ctx["states"] as Dictionary


#Drives a readied flow with saves marked but held, so no pass writes a slot.
static func _held_drive(host: Node, boot: Array, ctx: Dictionary) -> Array[StringName]:
	var hud: GameHUD = boot[0]
	SaveGame.hold(hud)
	SaveGame.enabled = true
	var shown: Array[StringName] = await _drive(host, boot[1], boot[2], ctx)
	SaveGame.enabled = false
	SaveGame._drop_if_disabled()
	SaveGame.release(hud)
	return shown


#The checks of a whole No branch drive that depend on the window size and the name typed.
static func _check_walk(res: Dictionary, tag: String, ctx: Dictionary, shown: Array[StringName], ended: bool) -> void:
	TestFixtures.check(res, "%s: the runner finishes on ob_72" % tag, ended and not shown.is_empty()
		and shown.back() == &"ob_72", "ended %s last %s" % [ended, shown.slice(-3)])
	var audited: Dictionary = ctx["audited"]
	var picks: Array = (PICK_STEPS + ["ob_05/type"]).filter(func(step: String) -> bool: return not audited.has(step))
	TestFixtures.check(res, "%s: every input step leaves its control clear of the card and open to the pointer" % tag,
		(ctx["audit"] as Array).is_empty() and audited.size() >= 10 and picks.is_empty() and int(ctx["typed_press"]) >= 1,
		"audited %d missing %s presses while typing %d faults %d %s" % [audited.size(), picks, int(ctx["typed_press"]),
		(ctx["audit"] as Array).size(), (ctx["audit"] as Array).slice(0, 8)])
	var free: Array[String] = []
	free.assign((ctx["free_fx"] as Dictionary).keys())
	free.sort()
	TestFixtures.check(res, "%s: the fx steps with no target to aim at are exactly the ones that take no input" % tag,
		free == FREE_FX, "free %s expected %s" % [free, FREE_FX])
	var blind: Array[String] = []
	blind.assign((ctx["free_click"] as Dictionary).keys())
	blind.sort()
	TestFixtures.check(res, "%s: every click step finds a target rect" % tag,
		blind.is_empty(), "blind %s" % [blind])
	_check_probe(res, tag, ctx)


static func _check_probe(res: Dictionary, tag: String, ctx: Dictionary) -> void:
	var probe: Dictionary = ctx["probe"]
	var logo: Array = LOGO_LINES.map(func(id: StringName) -> Variant: return probe.get(id, []))
	TestFixtures.check(res,
		"%s: the guild logo shows centred and clear of the card on ob_08 to ob_10, its name centred" % tag,
		logo.all(func(state: Variant) -> bool: return state == [true, true, true, true, true]), str(logo))
	TestFixtures.check(res, "%s: the camera rests on the whole continent when the continent line shows" % tag,
		probe.get("fit", []) == [true, true, true], str(probe.get("fit")))
	TestFixtures.check(res, "%s: the logo is gone when the continent line shows" % tag, probe.get("logo_gone", false) == true,
		str(probe.get("logo_gone")))
	TestFixtures.check(res, "%s: the continent line shows with the map uncovered and its weather and ambience live" % tag,
		probe.get("live", []) == [true, true], str(probe.get("live")))
	TestFixtures.check(res, "%s: no nation card opens outside the nation pick" % tag, not probe.has("stray_card"),
		str(probe.get("stray_card")))
	TestFixtures.check(res, "%s: the nation pick shows nation titles only" % tag,
		probe.has("picked_in") and not probe.has("pick_labels"), str(probe.get("pick_labels")))
	var seen: Array = ctx["cycle"]
	var first: int = OnboardingFx.TOUR[0]
	var want: Array = [first, NationCycle.next_of(first, 1), first, OnboardingFx.TOUR.back(), first,
		NationCycle.next_of(first, 1)]
	TestFixtures.check(res, "%s: Right opens the first tour nation; Next, Left, Left, Right and Next step and wrap" % tag,
		seen.slice(0, want.size()) == want, "seen %s want %s" % [seen, want])
	var menu: Array = probe["menu"]
	TestFixtures.check(res, "%s: a close-the-menu line ends only with the menu closed" % tag,
		not menu.is_empty() and menu.all(func(m: Array) -> bool: return bool(m[1])), str(menu))


#Each shown line two frames after it shows: the card stays between the dock and event widths and under the height limit
#at its largest, and every shown line has a size unless the card was hidden on it or the line was brief; the line of every
#audited input step always has a size.
static func _check_card_sizes(res: Dictionary, tag: String, ctx: Dictionary, shown: Array[StringName]) -> void:
	var sizes: Dictionary = ctx["card_sizes"]
	var hidden: Dictionary = ctx["card_hidden"]
	var brief: Dictionary = ctx["card_brief"]
	var off: Array[String] = []
	var tallest: Vector2 = Vector2.ZERO
	for id: StringName in sizes:
		var seen: Vector2 = sizes[id]
		tallest = seen if seen.y > tallest.y else tallest
		if seen.x < CardPlacement.DOCK_W - SIZE_SLACK or seen.x > HintCard.EVENT_W + SIZE_SLACK or seen.y > CARD_MAX_H:
			off.append("%s %s" % [id, seen])
	var lines: Dictionary = {}
	for id: StringName in shown:
		lines[id] = true
	var read: Dictionary = sizes.merged(hidden).merged(brief)
	var unread: Array = lines.keys().filter(func(id: StringName) -> bool: return not read.has(id))
	var inputs: Dictionary = {}
	for key: Variant in ctx["audited"]:
		inputs[StringName(String(key).get_slice("/", 0))] = true
	var unsized: Array = inputs.keys().filter(func(id: StringName) -> bool: return not sizes.has(id))
	TestFixtures.check(res, "%s: the card keeps its width and height limits on every shown line" % tag,
		off.is_empty() and read.size() == lines.size() and not inputs.is_empty() and unsized.is_empty(),
		"lines %d sized %d hidden %d brief %d unread %s input lines %d unsized %s tallest %s off %s"
		% [lines.size(), sizes.size(), hidden.size(), brief.size(), unread.slice(0, 6), inputs.size(), unsized.slice(0, 6),
		tallest, off.slice(0, 6)])


#The whole No branch with the longest name in the widest letter, at a window size whose content scale follows from it.
static func _case_long_name(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	await TestFixtures.frames(host, 2)
	var scale: float = window.get_final_transform().x.x
	var tag: String = "long name %dx%d" % [screen.x, screen.y]
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, tag):
		await _drop(host, boot)
		window.size = kept
		await TestFixtures.frames(host, 2)
		return
	var ended: Array[bool] = [false]
	flow.runner.finished.connect(func() -> void: ended[0] = true)
	_ready_drive(boot)
	var ctx: Dictionary = _ctx(WALK_ANSWERS)
	ctx["name"] = LONG_NAME
	ctx["settle_card"] = true
	ctx["tally_frames"] = true
	var start_ms: int = Time.get_ticks_msec()
	var shown: Array[StringName] = await _held_drive(host, boot, ctx)
	await TestFixtures.frames(host, 2)
	var want: float = float(screen.x) / float(_base_size().x)
	TestFixtures.check(res, "%s: the window runs at content scale %s and the name reaches the guild" % [tag, want],
		is_equal_approx(scale, want)
		and GuildIdentity.guild_name == LONG_NAME, "scale %s name %s audited %d in %d ms" % [scale,
		GuildIdentity.guild_name, (ctx["audited"] as Dictionary).size(), Time.get_ticks_msec() - start_ms])
	_check_walk(res, tag, ctx, shown, ended[0])
	var tally: Dictionary = ctx["tally"]
	TestFixtures.check(res, "%s: the results tally runs to its end by frames before the Continue press" % tag,
		bool(tally.get("finished", false)) and int(tally.get("frames", 0)) > 1
		and float(tally.get("to", 0.0)) > float(tally.get("from", 0.0)), "%s" % [tally])
	_check_card_sizes(res, tag, ctx, shown)
	await _drop(host, boot)
	window.size = kept
	await TestFixtures.frames(host, 2)


static func _case_decline(res: Dictionary, host: Node, visited: Dictionary) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "decline"):
		await _drop(host, boot)
		return
	_ready_drive(boot)
	var ctx: Dictionary = _ctx({&"ob_04": "Yes", &"ob_04y": "No"}, true, false)
	var shown: Array[StringName] = await _drive(host, flow, boot[2], ctx)
	_visit(visited, shown)
	var unpressed: Array[StringName] = _unpressed(shown, ctx)
	TestFixtures.check(res, "decline: with no scold every click line, the speed lines too, took a real press",
		unpressed.is_empty() and (ctx["scolded"] as Dictionary).is_empty() and _warnings(ctx).is_empty(),
		"unpressed %s warnings %s" % [unpressed, _warnings(ctx)])
	TestFixtures.check(res, "decline: Yes then No plays the walkthrough in onb mode and a failed run takes the fail lines",
		shown.has(&"ob_04y") and shown.has(&"ob_04n") and not shown.has(&"ob_04yy") and shown.has(&"ob_63dF")
		and not shown.has(&"ob_63d") and shown.back() == &"ob_72"
		and String((ctx["modes"] as Dictionary).get(&"ob_05", "")) == "onb", "last %s" % [shown.slice(-3)])
	await _drop(host, boot)


static func _case_skip(res: Dictionary, host: Node, visited: Dictionary) -> Dictionary:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "skip"):
		await _drop(host, boot)
		return {}
	_ready_drive(boot)
	var ctx: Dictionary = _ctx({&"ob_04": "Yes", &"ob_04y": "Yes"})
	var shown: Array[StringName] = await _drive(host, flow, boot[2], ctx)
	_visit(visited, shown)
	TestFixtures.check(res, "skip: Yes then Yes sets mode skip and passes over the tour and the clicks",
		shown.has(&"ob_04yy") and String((ctx["modes"] as Dictionary).get(&"ob_05", "")) == "skip"
		and not shown.has(&"ob_13") and int(ctx["stop"]) < 0 and not shown.has(&"ob_35") and shown.back() == &"ob_72",
		"last %s" % [shown.slice(-3)])
	TestFixtures.check(res, "skip: the skip ends with the hall built, the loan less the hall price, a 500 loan and two mercs",
		GuildBuild.level(GuildBuild.PART_MAIN) >= 1 and int(ctx["price"]) >= 0
		and GameState.bank_notes == OnboardingFx.loan_amount() - int(ctx["price"]) and _loaned() == 500
		and GameState.mercs.size() == 2, "hall %d bank %d loaned %d mercs %d" % [GuildBuild.level(GuildBuild.PART_MAIN),
		GameState.bank_notes, _loaned(), GameState.mercs.size()])
	var terms: Dictionary = _loan_terms()
	var loan: LoanData = FinanceManager.loans[0] if FinanceManager.loans.size() == 1 else null
	TestFixtures.check(res, "skip: the granted loan has a rate, a term, the fair first due and bills as a running loan",
		loan != null and loan.rate > 0.0 and loan.months > 0 and loan.first_due == LoanLogic.FIRST_DUE_FAIR
		and FinanceManager.payment_rows(loan.id).size() == loan.months and FinanceManager.next_due_minute(loan.id) > 0
		and FinanceLedger.loans_total() == FinanceManager.loan_payment(loan)
		and FinanceManager.payoff_amount(loan.id) == loan.principal,
		"loans %d %s ledger %d" % [FinanceManager.loans.size(), terms, FinanceLedger.loans_total()])
	TestFixtures.check(res, "skip: the granted loan has the rate, term and first due of the signed loan",
		not _signed.is_empty() and not terms.is_empty() and is_equal_approx(float(terms["rate"]), float(_signed["rate"]))
		and int(terms["months"]) == int(_signed["months"]) and int(terms["first_due"]) == int(_signed["first_due"]),
		"skip %s signed %s" % [terms, _signed])
	await _drop(host, boot)
	return ctx["states"] as Dictionary


static func _case_resume(res: Dictionary, host: Node, states: Dictionary) -> void:
	for label: StringName in [&"ch_pick", &"ch_loan", &"ch_build"]:
		var pending: Dictionary = states.get(label, {}) as Dictionary
		if pending.is_empty():
			TestFixtures.check(res, "resume: the walk saved a runner at %s" % label, false, "")
			continue
		var boot: Array = _boot(host, pending, false, _flags_at.get(label, {}) as Dictionary)
		var flow: OnboardingFlow = boot[1]
		if _no_runner(res, flow, "resume"):
			await _drop(host, boot)
			continue
		_ready_drive(boot)
		var restored: bool = flow.chapter == label and flow.nation == int(pending.get("nation", -1))
		var toggle: MainMenuToggle = (boot[0] as GameHUD).get_node_or_null(^"Root/MainMenuToggle") as MainMenuToggle
		var chrome: bool = not bool(Onboarding.flag(&"hide_chrome", false))
		TestFixtures.check(res, "resume: a runner saved at %s opens with the grid closed and ESC %s" % [label,
			"on" if chrome else "off"], toggle != null and not toggle.is_menu_visible() and toggle.is_enabled() == chrome,
			"chrome %s toggle %s" % [chrome, toggle != null and toggle.is_enabled()])
		var shown: Array[StringName] = await _drive(host, flow, boot[2], _ctx({}), &"ob_53")
		TestFixtures.check(res, "resume: a runner saved at %s restores the pick and reaches the hiring chapter" % label,
			restored and not shown.is_empty() and shown.back() == &"ob_53" and flow.mode() == "onb",
			"restored %s last %s" % [restored, shown.slice(-2)])
		await _drop(host, boot)


#A pushed Cancel on the recap while the good odds line shows sends nobody, and stepping on from the line takes the flow
#back to the Dispatch row with no runner warning. The odds fx reads the good line for any shown recap, and the card
#with that line stays clear of the recap box.
static func _case_recap_cancel(res: Dictionary, host: Node, states: Dictionary, screen: Vector2i) -> void:
	var pending: Dictionary = states.get(&"ch_contract", {}) as Dictionary
	var tag: String = "recap cancel %dx%d" % [screen.x, screen.y]
	if pending.is_empty():
		TestFixtures.check(res, "%s: the walk saved a runner at ch_contract" % tag, false, "")
		return
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	root.size = screen
	await TestFixtures.frames(host, 2)
	var boot: Array = _boot(host, pending, true, _flags_at.get(&"ch_contract", {}) as Dictionary, _staff_roster)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, tag):
		await _drop(host, boot)
		root.size = kept
		await TestFixtures.frames(host, 2)
		return
	_ready_drive(boot)
	flow.runner.register_fx(&"odds", func(_node: EventNode) -> StringName:
		var shown_odds: DispatchWindow = flow.dispatch_window()
		return &"good" if shown_odds != null and shown_odds.recap_odds() >= 0 else &"fail")
	var layer: MercdaveLayer = boot[2]
	var ctx: Dictionary = _ctx(SEND_ANSWERS)
	var shown: Array[StringName] = await _drive(host, flow, layer, ctx, &"ob_59og")
	var window: DispatchWindow = flow.dispatch_window()
	var at: StringName = shown.back() if not shown.is_empty() else &""
	var open: bool = at == &"ob_59og" and window != null and window.recap_odds() >= 0
	var box: Control = window.confirm_dialog.get_node(^"Box") as Control if open else null
	var card_rect: Rect2 = layer.card.get_global_rect() if open else Rect2()
	var box_rect: Rect2 = box.get_global_rect() if box != null else Rect2()
	TestFixtures.check(res, "%s: the odds line card stays clear of the recap box" % tag,
		open and layer.card.is_visible_in_tree() and box != null and box.is_visible_in_tree()
		and not card_rect.intersects(box_rect),
		"card %s recap %s" % [card_rect, box_rect])
	var later: Array[StringName] = []
	var seen: int = flow.runner.warnings.size()
	flow.runner.line_shown.connect(func(id: StringName) -> void: later.append(id))
	if open:
		window_click(host, window.confirm_dialog.button_row.get_child(0) as Control)
		await TestFixtures.frames(host, 2)
	var closed: bool = window != null and is_instance_valid(window) and window.recap_odds() < 0 and not window.sent()
	var step_on: BevelButton = layer.card.ok if open and layer.card.ok.is_visible_in_tree() else null
	var clicks: int = 0
	while step_on != null and later.is_empty() and clicks < STEP_CLICKS:
		window_click(host, step_on)
		clicks += 1
		await TestFixtures.frames(host, 2)
	for _i: int in STILL_CAP:
		if not later.is_empty():
			break
		await host.get_tree().process_frame
	TestFixtures.check(res, "%s: a pushed Cancel on the recap at the good odds line sends nobody" % tag,
		open and closed and GameState.active_contracts.is_empty(), "at %s open %s closed %s runs %d stuck %s" % [at, open,
		closed, GameState.active_contracts.size(), ctx["stuck"]])
	TestFixtures.check(res, "%s: stepping on from the odds line goes back to the Dispatch row with no warning" % tag,
		later.slice(0, 1) == [&"ob_59a6"] and flow.runner.warnings.size() == seen,
		"next %s warnings %s button %s clicks %d" % [later.slice(0, 2), flow.runner.warnings.slice(seen),
		step_on.name if step_on != null else "none", clicks])
	await _drop(host, boot)
	root.size = kept
	await TestFixtures.frames(host, 2)


#With the recap open on the mid or the low odds line, Go Back closes the recap, sends nobody and shows the Accept row.
static func _case_odds_go_back(res: Dictionary, host: Node, states: Dictionary) -> void:
	var pending: Dictionary = states.get(&"ch_contract", {}) as Dictionary
	if pending.is_empty():
		TestFixtures.check(res, "odds go back: the walk saved a runner at ch_contract", false, "")
		return
	for grade: StringName in [&"mid", &"low"]:
		var line: StringName = &"ob_59om" if grade == &"mid" else &"ob_59ol"
		var boot: Array = _boot(host, pending, true, _flags_at.get(&"ch_contract", {}) as Dictionary, _staff_roster)
		var flow: OnboardingFlow = boot[1]
		if _no_runner(res, flow, "odds go back %s" % grade):
			await _drop(host, boot)
			continue
		_ready_drive(boot)
		flow.runner.register_fx(&"odds", func(_node: EventNode) -> StringName:
			var shown_odds: DispatchWindow = flow.dispatch_window()
			return grade if shown_odds != null and shown_odds.recap_odds() >= 0 else &"fail")
		var layer: MercdaveLayer = boot[2]
		var shown: Array[StringName] = await _drive(host, flow, layer, _ctx(SEND_ANSWERS), line)
		var window: DispatchWindow = flow.dispatch_window()
		var open: bool = not shown.is_empty() and shown.back() == line and window != null and window.recap_odds() >= 0
		var later: Array[StringName] = []
		flow.runner.line_shown.connect(func(id: StringName) -> void: later.append(id))
		if open:
			layer.card.choice.emit("Go Back")
		for _i: int in STILL_CAP:
			if not later.is_empty():
				break
			await host.get_tree().process_frame
		await TestFixtures.frames(host, 2)
		var recap_closed: bool = not is_instance_valid(window) or window.recap_odds() < 0
		var accept: Control = EventTargets.find(&"contract_accept") as Control
		TestFixtures.check(res, "odds go back %s: Go Back closes the recap, sends nobody and shows the Accept row" % grade,
			open and recap_closed and OnboardingFx.runs_sent() == 0 and later.slice(0, 1) == [&"ob_59a3"]
			and accept != null and accept.is_visible_in_tree(),
			"open %s closed %s runs %d next %s accept %s" % [open, recap_closed, OnboardingFx.runs_sent(),
			later.slice(0, 2), accept != null and accept.is_visible_in_tree()])
		await _drop(host, boot)


#From the saved contract chapter, pushed presses on Accept, the roster row, Dispatch, the recap Go and the receipt OK
#each end their row on its until; two runs are out at ob_60 with no dialog open, the viewer closed and no warning.
static func _case_dispatch_walk(res: Dictionary, host: Node, states: Dictionary, screen: Vector2i) -> void:
	var pending: Dictionary = states.get(&"ch_contract", {}) as Dictionary
	var tag: String = "dispatch walk %dx%d" % [screen.x, screen.y]
	if pending.is_empty():
		TestFixtures.check(res, "%s: the walk saved a runner at ch_contract" % tag, false, "")
		return
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	root.size = screen
	await TestFixtures.frames(host, 2)
	var boot: Array = _boot(host, pending, true, _flags_at.get(&"ch_contract", {}) as Dictionary, _staff_roster)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, tag):
		await _drop(host, boot)
		root.size = kept
		await TestFixtures.frames(host, 2)
		return
	_ready_drive(boot)
	var ctx: Dictionary = _ctx(SEND_ANSWERS)
	var shown: Array[StringName] = await _drive(host, flow, boot[2], ctx, &"ob_60")
	await TestFixtures.frames(host, 2)
	var at60: Array[int] = [OnboardingFx.runs_sent(), _open_count(host, "ConfirmDialog"),
		_open_count(host, "ContractViewer")]
	var rows: Array[StringName] = shown.filter(func(id: StringName) -> bool: return PUSHED_CLICKS.has(_click_of(id)))
	var missed: Array[StringName] = rows.filter(func(id: StringName) -> bool:
		return not (ctx["real"] as Dictionary).has(id))
	var pushed: Array[StringName] = []
	for id: StringName in rows:
		if not pushed.has(_click_of(id)):
			pushed.append(_click_of(id))
	TestFixtures.check(res, "%s: every dispatch row ends on its until after a pushed press, two runs out at ob_60" % tag,
		not shown.is_empty() and shown.back() == &"ob_60" and pushed.size() == PUSHED_CLICKS.size() and missed.is_empty()
		and (ctx["stalled"] as Array).is_empty() and ctx["stuck"] == &"" and at60 == [2, 0, 0]
		and (ctx["warned"] as Array).is_empty(),
		"last %s, pushed %s, missed %s, stalled %s, stuck %s, runs/dialogs/viewers %s, warned %s" % [shown.slice(-2),
		pushed, missed, ctx["stalled"], ctx["stuck"], at60, ctx["warned"]])
	await _drop(host, boot)
	root.size = kept
	await TestFixtures.frames(host, 2)


#The hired mercs make up the script roster of a resumed contract chapter.
static func _staff_roster() -> void:
	var uids: Array = []
	for merc: MercenaryData in GameState.mercs:
		uids.append(merc.merc_uid)
	Onboarding.set_flag(&"roster", uids)


#The merc placed on the add-merc row is removed by a pushed click on the first travel line; Ok on the second travel
#line with no merc placed then goes back to the add-merc row, and Dispatch never shows with an empty team.
static func _case_team_guard(res: Dictionary, host: Node, states: Dictionary, screen: Vector2i) -> void:
	var pending: Dictionary = states.get(&"ch_contract", {}) as Dictionary
	var tag: String = "team guard %dx%d" % [screen.x, screen.y]
	if pending.is_empty():
		TestFixtures.check(res, "%s: the walk saved a runner at ch_contract" % tag, false, "")
		return
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	root.size = screen
	await TestFixtures.frames(host, 2)
	var boot: Array = _boot(host, pending, true, _flags_at.get(&"ch_contract", {}) as Dictionary, _staff_roster)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, tag):
		await _drop(host, boot)
		root.size = kept
		await TestFixtures.frames(host, 2)
		return
	_ready_drive(boot)
	var layer: MercdaveLayer = boot[2]
	var ctx: Dictionary = _ctx(SEND_ANSWERS)
	var shown: Array[StringName] = await _drive(host, flow, layer, ctx, &"ob_59t1")
	var window: DispatchWindow = flow.dispatch_window()
	var remove: Button = null
	for i: int in (window.slots if window != null else 0):
		var slot: TeamSlot = window.slot_at(i)
		if slot != null and slot.remove_button.is_visible_in_tree():
			remove = slot.remove_button
	var placed: bool = shown.slice(-1) == [&"ob_59t1"] and remove != null and window.filled_count() == 1
	var later: Array[StringName] = []
	flow.runner.line_shown.connect(func(id: StringName) -> void: later.append(id))
	if placed:
		window_click(host, remove)
		await TestFixtures.frames(host, 2)
	var emptied: bool = placed and is_instance_valid(window) and window.filled_count() == 0
	for _i: int in STEP_CLICKS:
		if not emptied or later.has(&"ob_59a5") or later.has(&"ob_59a6"):
			break
		await _card_press(host, layer.card)
		await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "%s: a pushed click on a slot remove button on the first travel line empties the team" % tag,
		placed and emptied, "at %s placed %s emptied %s" % [shown.slice(-1), placed, emptied])
	TestFixtures.check(res, "%s: Ok on the second travel line with no merc placed goes back to the add-merc row" % tag,
		later.slice(0, 2) == [&"ob_59t2", &"ob_59a5"] and not later.has(&"ob_59a6"), "next %s" % [later.slice(0, 3)])
	await _drop(host, boot)
	root.size = kept
	await TestFixtures.frames(host, 2)


#A skip run saved at the build chapter keeps the two mercs hired before the save.
static func _case_skip_resume(res: Dictionary, host: Node, skipped: Dictionary) -> void:
	var pending: Dictionary = skipped.get(&"ch_build", {}) as Dictionary
	if pending.is_empty():
		TestFixtures.check(res, "skip resume: the skip saved a runner at ch_build", false, "%s" % [skipped.keys()])
		return
	var boot: Array = _boot(host, pending, true)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "skip resume"):
		await _drop(host, boot)
		return
	_ready_drive(boot)
	var shown: Array[StringName] = await _drive(host, flow, boot[2], _ctx({}))
	TestFixtures.check(res, "skip resume: a skip run resumed at ch_build ends with two mercs",
		not shown.is_empty() and shown.back() == &"ob_72" and GameState.mercs.size() == OnboardingFx.SKIP_HIRES,
		"mercs %d last %s" % [GameState.mercs.size(), shown.slice(-2)])
	await _drop(host, boot)


#A walkthrough saved to a slot loads back through the HUD load path into a flow on the same chapter.
static func _case_load(res: Dictionary, host: Node, states: Dictionary) -> void:
	var pending: Dictionary = states.get(&"ch_loan", {}) as Dictionary
	if pending.is_empty():
		TestFixtures.check(res, "load: the walk saved a runner at ch_loan", false, "")
		return
	var boot: Array = _boot(host, pending)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "load"):
		await _drop(host, boot)
		return
	await TestFixtures.frames(host, 2)
	var flags: Dictionary = (Onboarding.to_dict()["flags"] as Dictionary).duplicate(true)
	var want: Array = [flow.chapter, flow.nation, flow.site_id]
	SaveKit.scratch_root()
	SaveGame._on_game_started()
	SaveGame.enabled = true
	var slot: String = SaveGame.save_manual("")
	var section: Dictionary = _section(SaveGame.read_slot(slot)) if slot != "" else {}
	TestFixtures.check(res, "load: the slot holds the onboarding section with its flags and runner",
		section.has("active") and section.has("walkthrough") and section.has("flags") and section.has("runner"),
		"slot %s keys %s" % [slot, section.keys()])
	await _drop(host, boot)
	if slot == "":
		SaveGame.enabled = false
		SaveKit.clear_scratch()
		return
	GameSession.request_load(slot)
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	hud.autostart = false
	OnboardingFlow.register_parts()
	var loaded: bool = hud._load_session(slot)
	host.add_child(hud)
	var again: OnboardingFlow = hud._flow
	if again != null and again.runner != null:
		again.runner.echo = false
	var got: Array = [again.chapter, again.nation, again.site_id] if again != null else []
	TestFixtures.check(res, "load: the HUD load path builds a flow on the saved chapter, pick and flags",
		loaded and got == want and (Onboarding.to_dict()["flags"] as Dictionary) == flags,
		"loaded %s got %s want %s" % [loaded, got, want])
	await _drop(host, [hud, again])
	SaveGame.enabled = false
	SaveKit.clear_scratch()


static func _section(read: Dictionary) -> Dictionary:
	var part: Dictionary = (read.get("parts", {}) as Dictionary).get(OnboardingFlow.SAVE_ID, {}) as Dictionary
	if part.has("runner"):
		return part
	return part.get(OnboardingFlow.SAVE_ID, part.get(String(OnboardingFlow.SAVE_ID), {})) as Dictionary


#Quitting to the title stops the runner before the HUD leaves the tree; the hints come back on.
static func _case_quit(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var hud: GameHUD = boot[0]
	await TestFixtures.frames(host, 3)
	var held: bool = Mercdave.hints_suppressed
	hud._stop_event_runner()
	hud.free()
	TestFixtures.check(res, "quit: hints are suppressed while the script plays and back on after the quit",
		held and not Mercdave.hints_suppressed, "held %s now %s" % [held, Mercdave.hints_suppressed])
	Onboarding.end()
	OnboardingFlow.pending_runner = {}
	Mercdave.reset_for_tests()
	await TestFixtures.frames(host, 2)


#The HUD session branch on route new adds the flow and makes the one new-game call, then the wired HUD plays it.
static func _case_route_new(res: Dictionary, host: Node) -> void:
	var starts: Array[int] = [0]
	var count: Callable = func() -> void: starts[0] += 1
	GameState.game_started.connect(count)
	GameSession.request_new()
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	SaveGame.hold(hud)
	hud.autostart = false
	hud.session = GameSession.take()
	var started: bool = hud._start_session()
	GameState.game_started.disconnect(count)
	host.add_child(hud)
	var flow: OnboardingFlow = hud._flow
	if flow != null and flow.runner != null:
		flow.runner.echo = false
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "route new: the HUD session branch makes exactly one start_new_game call and plays the flow",
		started and starts[0] == 1 and flow != null and flow.alive() and Onboarding.active() and SaveGame.enabled,
		"starts %d flow %s" % [starts[0], flow != null])
	SaveGame.enabled = false
	SaveGame._drop_if_disabled()
	SaveGame.release(hud)
	await _drop(host, [hud, flow])


#Stopping the runner while a tour stop waits ends the fx without its effect and emits no finished.
static func _case_stop(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "stop"):
		await _drop(host, boot)
		return
	var holds: Array[StringName] = flow.runner._fx_holds
	TestFixtures.check(res, "stop: mapIn, tour, pick and dismiss are the fx that hold the clock", holds.size() == 4
		and holds.has(&"mapIn") and holds.has(&"tour") and holds.has(&"pick") and holds.has(&"dismiss"), "%s" % [holds])
	_ready_drive(boot)
	flow.tour_step_s = 30.0
	var ends: Array[int] = [0]
	flow.runner.finished.connect(func() -> void: ends[0] += 1)
	var shown: Array[StringName] = await _drive(host, flow, boot[2], _ctx({&"ob_04": "No"}), &"ob_14")
	await _card_press(host, (boot[2] as MercdaveLayer).card)
	for i in STILL_CAP:
		if flow.runner._wait == &"fx":
			break
		await host.get_tree().process_frame
	await TestFixtures.frames(host, 2)
	var waiting: bool = not shown.is_empty() and shown.back() == &"ob_14" and flow.runner._wait == &"fx" and flow.last_stop < 0
	var tour_held: bool = flow.runner._held and (GameState.clock == null or GameState.is_time_held())
	flow.runner.stop()
	await TestFixtures.frames(host, 3)
	var stop_free: bool = not flow.runner._held and (GameState.clock == null or not GameState.is_time_held())
	TestFixtures.check(res, "stop: the tour holds the clock while it waits and stop lets the hold go",
		waiting and tour_held and stop_free, "waiting %s held %s free %s" % [waiting, tour_held, stop_free])
	TestFixtures.check(res, "stop: runner.stop() during a waiting fx emits no finished and the fx ends without its effect",
		waiting and ends[0] == 0 and not flow.runner.is_running() and flow.last_stop < 0 and is_instance_valid(flow),
		"waiting %s ends %d last stop %d" % [waiting, ends[0], flow.last_stop])
	await _drop(host, boot)


static func _case_outcome(res: Dictionary) -> void:
	var kept: Dictionary = GameState.results
	var said: Array[StringName] = []
	for order: Array in [[false, true], [true, false]]:
		var flow: OnboardingFlow = OnboardingFlow.new()
		var first: ContractResultData = ContractResultData.new()
		first.entry_id = 2
		first.failed = bool(order[0])
		GameState.results = {first.entry_id: first}
		OnboardingFx.keep_first(flow)
		var second: ContractResultData = ContractResultData.new()
		second.entry_id = 1
		second.failed = bool(order[1])
		GameState.results = {second.entry_id: second, first.entry_id: first}
		OnboardingFx.keep_first(flow)
		said.append(OnboardingFx.fx_outcome(null, flow))
		flow.free()
	GameState.results = kept
	TestFixtures.check(res, "outcome: the first run back decides; ok then fail says ok, fail then ok says fail",
		said == [&"ok", &"fail"], "said %s" % [said])


#The sent gates count runs sent, a run already back with its result among them.
static func _case_sent_gates(res: Dictionary) -> void:
	var kept_runs: Dictionary = GameState.active_contracts
	var kept_results: Dictionary = GameState.results
	var kept_views: Array[ContractView] = GameState.contracts
	var solo: Array[ContractView] = [ContractView.new()]
	GameState.contracts = solo
	var first: Array[StringName] = []
	var gone: OnboardingFlow = OnboardingFlow.new()
	for split: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		_set_runs(split)
		first.append(OnboardingFx.fx_firstSent(null, gone))
	gone.free()
	var both: Array[StringName] = []
	for split: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(0, 2)]:
		_set_runs(split)
		both.append(OnboardingFx.fx_bothSent(null, null))
	GameState.active_contracts = kept_runs
	GameState.results = kept_results
	GameState.contracts = kept_views
	TestFixtures.check(res, "sent gates: the first gate passes one run out or already back and fails with none",
		first == [&"fail", &"ok", &"ok"], "none, out, back: %s" % [first])
	TestFixtures.check(res, "sent gates: the both gate passes two runs out or back and fails with one",
		both == [&"fail", &"ok", &"ok", &"ok"], "one, two out, one back, two back: %s" % [both])


#split.x runs out and split.y results back.
static func _set_runs(split: Vector2i) -> void:
	GameState.active_contracts = {}
	GameState.results = {}
	for i: int in split.x:
		GameState.active_contracts[RESULT_ID + i] = true
	for i: int in split.y:
		GameState.results[RESULT_ID + i] = ContractResultData.new()


#The full path walk shows every node but the unreachable ones, and only the decline and skip runs show those.
static func _case_nodes(res: Dictionary, script: EventScript, full: Dictionary, visited: Dictionary) -> void:
	if script == null:
		return
	var lost: Array[StringName] = []
	for node: EventNode in script.nodes:
		var known: bool = (UNREACHABLE.has(node.id) or MET_AT_ENTRY.has(node.id) or UNLINKED.has(node.id)
			or ODDS_LINES.has(node.id) or lost.has(node.id))
		if node.id != &"" and not full.has(node.id) and not known:
			lost.append(node.id)
	TestFixtures.check(res, "nodes: the full path walk shows every node outside the unreachable list",
		lost.is_empty(), "unvisited %s" % [lost])
	var stale: Array[StringName] = []
	for id: StringName in UNREACHABLE:
		if full.has(id) or not visited.has(id):
			stale.append(id)
	TestFixtures.check(res, "nodes: each unreachable node is off the full path and shown by the decline or skip run",
		stale.is_empty(), "stale %s" % [stale])


#The odds fx reads the recap: each edge value picks its line, no recap jumps back to Dispatch, and the odds node
#sends good, mid and low to the three odds lines.
static func _case_odds(res: Dictionary, host: Node, script: EventScript) -> void:
	var picked: Array[StringName] = []
	for value: int in ODDS_EDGES:
		picked.append(OnboardingFx.odds_result(value))
	TestFixtures.check(res, "odds: 24, 25, 49 and 50 give low, mid, mid and good",
		picked == ODDS_PICKS, "%s" % [picked])
	var flow: OnboardingFlow = OnboardingFlow.new()
	host.add_child(flow)
	var bare: StringName = OnboardingFx.fx_odds(null, flow)
	flow.queue_free()
	var lines: Array[StringName] = []
	var back: StringName = &""
	for node: EventNode in script.nodes if script != null else []:
		if node.fx != &"odds":
			continue
		back = node.fail
		for result: StringName in [&"good", &"mid", &"low"]:
			var at: int = script.index_of(node.get(result))
			lines.append(script.nodes[at].id if at >= 0 else &"")
	var dispatch_at: int = script.index_of(back) if script != null else -1
	TestFixtures.check(res, "odds: with no recap the fx fails back to the Dispatch row and each result reaches its line",
		bare == &"fail" and lines == ODDS_LINES and dispatch_at >= 0 and script.nodes[dispatch_at].id == &"ob_59a6",
		"bare %s lines %s back %s" % [bare, lines, back])
	await TestFixtures.frames(host, 1)


static func _case_tag(res: Dictionary, host: Node) -> void:
	var button: Button = Button.new()
	EventTargets.tag(button, &"tag_probe")
	var loose: bool = EventTargets.find(&"tag_probe") == null
	host.add_child(button)
	var found: bool = EventTargets.find(&"tag_probe") == button
	button.visible = false
	var hidden: bool = EventTargets.find(&"tag_probe") == null
	button.visible = true
	var shown: bool = EventTargets.find(&"tag_probe") == button
	button.queue_free()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "tag: find returns a tagged control in the tree while visible, null once hidden or freed",
		loose and found and hidden and shown and EventTargets.find(&"tag_probe") == null,
		"loose %s found %s hidden %s shown %s" % [loose, found, hidden, shown])


static func _case_steps(res: Dictionary, visited: Dictionary) -> void:
	var missing: Array[StringName] = []
	for row: Dictionary in _rows():
		var id: StringName = StringName(String(row["id"]))
		var skipped: bool = MET_AT_ENTRY.has(id) or UNLINKED.has(id) or ODDS_LINES.has(id)
		if String(row.get("step", "")) != "" and not visited.has(id) and not skipped:
			missing.append(StringName(String(row["id"])))
	TestFixtures.check(res, "steps: the driven runs show every step row of the sheet", missing.is_empty(),
		"missing %s" % [missing])


static func _case_dev(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	hud.autostart = false
	host.add_child(hud)
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "dev: a HUD off route new runs no flow",
		hud.find_children("*", "OnboardingFlow", true, false).is_empty() and not Onboarding.active(), "")
	hud.queue_free()
	await TestFixtures.frames(host, 2)


static func _case_start(res: Dictionary) -> void:
	GameState.set_speed(ClockRunner.Speed.FAST)
	var flow: OnboardingFlow = OnboardingFlow.new()
	flow.start_game()
	TestFixtures.check(res, "start: start_game leaves a clock paused after a game left at fast",
		GameState.clock != null and GameState.clock.speed == ClockRunner.Speed.PAUSE and Onboarding.active(), "")
	TestFixtures.check(res, "start: both event resources load after start_game",
		load(OnboardingFlow.SCRIPT_PATH) is EventScript and ResourceLoader.exists(TARGETS_PATH), "")
	Onboarding.end()
	flow.free()


static func _case_ids(res: Dictionary) -> void:
	var ids: Dictionary = {}
	var clicks: Dictionary = {}
	for row: Dictionary in _rows():
		ids[StringName(String(row["id"]))] = true
		var line: EventLine = EventBook.parse_line(String(row.get("text", "")), {})
		if line.click != &"":
			clicks[line.click] = true
	var rows: Array[StringName] = [OnboardingFlow.SKIP_ROW, &"ob_55a5", &"ob_53", &"ob_62", &"ob_71", &"ob_72"]
	rows.append_array(OnboardingFlow.TILE_OF.keys())
	var targets: Array[StringName] = []
	for table: Dictionary in [OnboardingFx.OPEN_OF, OnboardingFx.CLOSED_OF]:
		targets.append_array(table.keys())
	targets.append_array([&"pending_tab", &"hire_confirm", &"dispatch_go", &"dispatch_ok"])
	var lost: Array[StringName] = rows.filter(func(id: StringName) -> bool: return not ids.has(id))
	lost.append_array(targets.filter(func(id: StringName) -> bool: return not clicks.has(id)))
	TestFixtures.check(res, "ids: every row id and click target named in the flow code is on the sheet", lost.is_empty(),
		"%s" % [lost])


static func _case_finders(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var hud: GameHUD = boot[0]
	var flow: OnboardingFlow = boot[1]
	var gone_before: bool = OnboardingFx._gone(null, flow, &"FinanceViewer")
	hud.open_viewer(&"finance")
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "finders: shown and gone see a window opened under the HUD",
		gone_before and not OnboardingFx._gone(null, flow, &"FinanceViewer")
		and OnboardingFx._shown(null, flow, &"FinanceViewer") and not OnboardingFx._shown(null, flow, &"LoanOfferDialog"),
		"gone before %s" % gone_before)
	var stuck: EventNode = EventNode.new()
	stuck.fx = &"stuck_probe"
	stuck.good = &"stuck_good"
	var landing: EventNode = EventNode.new()
	landing.label = &"stuck_good"
	landing.id = &"stuck_line"
	var stuck_script: EventScript = EventScript.new()
	stuck_script.nodes = [stuck, landing] as Array[EventNode]
	var reached: Array[StringName] = []
	flow.runner.line_shown.connect(func(id: StringName) -> void: reached.append(id))
	flow.runner.register_fx(&"stuck_probe", func(_node: EventNode) -> Variant: return null)
	var warned: int = flow.runner.warnings.size()
	flow.runner.play(stuck_script)
	await TestFixtures.frames(host, 3)
	var alive: bool = is_instance_valid(flow) and flow.runner != null
	TestFixtures.check(res, "finders: an fx with result jumps that returns none warns and stops the flow",
		alive and not flow.runner.is_running() and reached.is_empty() and flow.runner.warnings.size() == warned + 1,
		"alive %s reached %s" % [alive, reached])
	await _drop(host, boot)


static func _case_camera(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	var cam: MapCamera = flow.view.camera() if flow.view != null else null
	if cam == null or not MapNations.rect_of(3).has_area():
		TestFixtures.check(res, "camera: the HUD map has a camera and nation rects", false, "")
		await _drop(host, boot)
		return
	flow._on_camera(&"nation:3", &"slow")
	var swept: bool = cam.is_sweeping()
	flow._on_camera(&"nation:6", &"")
	var cancelled: bool = not cam.is_sweeping()
	flow._on_camera(&"overview", &"")
	TestFixtures.check(res, "camera: pan slow sweeps, a new key cancels the sweep and frames, overview frames",
		swept and cancelled and not cam.is_sweeping(), "swept %s cancelled %s" % [swept, cancelled])
	await _drop(host, boot)


static func _case_tiles(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var hud: GameHUD = boot[0]
	var flow: OnboardingFlow = boot[1]
	var locks: Array[bool] = []
	for i in GameHUD.GRID_ENTRIES.size():
		locks.append(hud.menu_grid.button(i).locked)
	flow._light(&"finance")
	var lit: Array[StringName] = []
	for i in GameHUD.GRID_ENTRIES.size():
		if not hud.menu_grid.button(i).dimmed:
			lit.append(StringName(GameHUD.GRID_ENTRIES[i]["key"]))
	TestFixtures.check(res, "tiles: one lit tile per click step", lit == [&"finance"], "%s" % [lit])
	var tile: GridMenuButton = hud.menu_grid.button(GameHUD.GRID_ENTRIES.size() - 1)
	var opened: Array[int] = [0]
	tile.opened.connect(func(_s: PackedScene) -> void: opened[0] += 1)
	tile.locked_pressed.connect(func() -> void: opened[0] += 1)
	tile.press()
	TestFixtures.check(res, "tiles: a dimmed tile refuses the press", tile.dimmed and opened[0] == 0, "")
	if not _no_runner(res, flow, "tiles"):
		var dims: Callable = func() -> int:
			var n: int = 0
			for i in GameHUD.GRID_ENTRIES.size():
				n += 1 if hud.menu_grid.button(i).dimmed else 0
			return n
		var all_dim: int = GameHUD.GRID_ENTRIES.size()
		flow._on_line(&"ob_55b")
		TestFixtures.check(res, "tiles: closing My Finance dims every tile",
			dims.call() == all_dim and Onboarding.flag(&"lit_tile") == OnboardingFlow.NO_TILE,
			"dim %d flag %s" % [dims.call(), Onboarding.flag(&"lit_tile")])
		flow._light(&"finance")
		flow._on_line(&"ob_56")
		TestFixtures.check(res, "tiles: the line after My Finance closes dims every tile",
			dims.call() == all_dim and Onboarding.flag(&"lit_tile") == OnboardingFlow.NO_TILE,
			"dim %d flag %s" % [dims.call(), Onboarding.flag(&"lit_tile")])
		var keys: Array[StringName] = []
		for entry: Dictionary in GameHUD.GRID_ENTRIES:
			keys.append(StringName(entry["key"]))
		TestFixtures.check(res, "tiles: the no-tile value is no tile key", not keys.has(OnboardingFlow.NO_TILE), "%s" % [keys])
	hud.menu_grid.set_lit([])
	var after: Array[bool] = []
	var dim: int = 0
	for i in GameHUD.GRID_ENTRIES.size():
		after.append(hud.menu_grid.button(i).locked)
		dim += 1 if hud.menu_grid.button(i).dimmed else 0
	TestFixtures.check(res, "tiles: set_lit([]) lights every tile and keeps the plan locks", dim == 0 and after == locks,
		"dim %d" % dim)
	await _drop(host, boot)


static func _case_end(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var hud: GameHUD = boot[0]
	var flow: OnboardingFlow = boot[1]
	flow._light(&"contracts")
	flow.release_flags()
	var released: bool = not bool(Onboarding.flag(&"foot_only", true)) and Onboarding.active()
	if flow.runner != null:
		flow.runner.stop()
	flow._on_finished()
	var dim: int = 0
	for i in GameHUD.GRID_ENTRIES.size():
		dim += 1 if hud.menu_grid.button(i).dimmed else 0
	TestFixtures.check(res, "end: free clears the flags but active, the end handler ends onboarding and lights the HUD",
		released and not Onboarding.active() and dim == 0 and hud.bottom_bar.visible and not Mercdave.hints_suppressed,
		"released %s dim %d" % [released, dim])
	await _drop(host, boot)


#A save at the tour restores at the first chapter whose goal is still open; each pass meets one goal more.
static func _case_restore_chapters(res: Dictionary, host: Node) -> void:
	var kept: Dictionary = GuildBuild._levels.duplicate()
	var nation: int = GuildSites.legal_ids()[0]
	for met: int in RESTORED_AT.size():
		var pending: Dictionary = {"script": OnboardingFlow.SCRIPT_PATH, "label": "ch_tour", "nation": nation,
			"vars": {"mode": "onb", "guild_name": GUILD_NAME}}
		var built: Callable = func() -> void:
			if GuildBuild.level(GuildBuild.PART_MAIN) < 1:
				GuildBuild._levels[GuildBuild.PART_MAIN] = 1
		var prep: Callable = func() -> void:
			if met >= 1:
				OnboardingFlow.pending_runner["site_id"] = String(GuildSites.sites(nation)[0]["id"])
			if met >= 2:
				TestFixtures.add_loan(String(Onboarding.LENDER_ROW["name"]), 500, 0.1, 12)
			if met >= 3:
				GuildBuild.changed_hooks.append(built)
				built.call()
			if met >= 5:
				var result: ContractResultData = ContractResultData.new()
				result.entry_id = RESULT_ID
				GameState.results[RESULT_ID] = result
		var boot: Array = _boot(host, pending, met >= 4, {}, prep)
		GuildBuild.changed_hooks.erase(built)
		var flow: OnboardingFlow = boot[1]
		if _no_runner(res, flow, "restore"):
			await _drop(host, boot)
			continue
		var shown: Array[StringName] = []
		flow.runner.line_shown.connect(func(id: StringName) -> void: shown.append(id))
		for i in STILL_CAP:
			if not shown.is_empty():
				break
			await host.get_tree().process_frame
		TestFixtures.check(res, "restore: a tour save with %d goals met opens at %s on %s" % [met + 1, RESTORED_AT[met],
			RESTORED_FIRST[met]], flow.chapter == RESTORED_AT[met] and not shown.is_empty()
			and shown[0] == RESTORED_FIRST[met], "chapter %s first %s" % [flow.chapter, shown.slice(0, 1)])
		await _drop(host, boot)
		FinanceManager.loans.clear()
		GuildBuild._levels = kept.duplicate()


#Takes the flow handlers off its runner, so rows played on it alone leave the flow as it is.
static func _unhook_flow(flow: OnboardingFlow) -> void:
	var runner: DialogueRunner = flow.runner
	var pairs: Array = [[runner.finished, flow._on_finished], [runner.label_reached, flow._on_label],
		[runner.line_shown, flow._on_line], [runner.camera_wanted, flow._on_camera]]
	for pair: Array in pairs:
		if (pair[0] as Signal).is_connected(pair[1]):
			(pair[0] as Signal).disconnect(pair[1])


#Every sheet row played alone on the real runner: each spoken row shows with its braces filled and no pipe, and no data
#row (system text or nation record) ever shows.
static func _case_sheet_rows(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	var layer: MercdaveLayer = boot[2]
	if _no_runner(res, flow, "sheet"):
		await _drop(host, boot)
		return
	var runner: DialogueRunner = flow.runner
	runner.stop()
	_unhook_flow(flow)
	runner._fx_targets.clear()
	for fx_name: StringName in DialogueRunner.FX_KINDS:
		runner.register_fx(fx_name, func(_node: EventNode) -> StringName: return &"ok")
	for row: EventTargetRow in runner.targets.rows:
		if row.until != &"":
			runner.register_until(row.until, func(_node: EventNode) -> bool: return false)
	var shown: Array[StringName] = []
	var bad: Array[String] = []
	var read: Callable = func(id: StringName) -> void:
		shown.append(id)
		var text: String = layer.card.event_text.text + " " + layer.card.wait_label.text
		if text.contains("|") or text.contains("{") or text.contains("}"):
			bad.append("%s: %s" % [id, text])
	runner.line_shown.connect(read)
	var data_rows: Array[StringName] = []
	var spoken: Array[StringName] = []
	for row: Dictionary in _rows():
		var id: StringName = StringName(String(row["id"]))
		if SHEET_DATA_KINDS.has(String(row["kind"])):
			data_rows.append(id)
		else:
			spoken.append(id)
		var node: EventNode = EventNode.new()
		node.id = id
		var nodes: Array[EventNode] = [node]
		var script: EventScript = EventScript.new()
		script.nodes = nodes
		for key: StringName in SHEET_VARS:
			runner.set_var(key, String(SHEET_VARS[key]))
		var count: int = shown.size()
		runner.play(script)
		for i in STILL_CAP:
			if shown.size() > count or not runner.is_running():
				break
			await host.get_tree().process_frame
		runner.stop()
	runner.line_shown.disconnect(read)
	var missing: Array[StringName] = spoken.filter(func(id: StringName) -> bool: return not shown.has(id))
	var leaked: Array[StringName] = data_rows.filter(func(id: StringName) -> bool: return shown.has(id))
	TestFixtures.check(res, "sheet: every spoken row shows on the real runner and no system or nation row ever shows",
		not spoken.is_empty() and not data_rows.is_empty() and missing.is_empty() and leaked.is_empty(),
		"spoken %d data %d missing %s leaked %s" % [spoken.size(), data_rows.size(), missing, leaked])
	TestFixtures.check(res, "sheet: no shown card text or wait label holds a pipe or a brace", bad.is_empty(), "%s" % [bad])
	await _drop(host, boot)


#A scold row met at the fastest speed while the card and the runner hold the clock drops time to Play and lets it run
#while the row waits.
static func _case_scold_hold(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	var layer: MercdaveLayer = boot[2]
	if _no_runner(res, flow, "scold hold"):
		await _drop(host, boot)
		return
	var runner: DialogueRunner = flow.runner
	runner.stop()
	_unhook_flow(flow)
	var say: EventNode = EventNode.new()
	say.id = &"ob_49"
	var row: EventNode = EventNode.new()
	row.id = &"ob_53a"
	row.label = &"pause53"
	row.scold = &"scold53"
	var scold: EventNode = EventNode.new()
	scold.id = &"ob_53x"
	scold.label = &"scold53"
	scold.resume = &"pause53"
	var nodes: Array[EventNode] = [say, row, scold]
	var script: EventScript = EventScript.new()
	script.nodes = nodes
	var shown: Array[StringName] = []
	runner.line_shown.connect(func(id: StringName) -> void: shown.append(id))
	GameState.set_speed(ClockRunner.Speed.VERY_FAST)
	runner.play(script)
	for i in STILL_CAP:
		if shown.has(&"ob_49") and runner._wait == &"say":
			break
		await host.get_tree().process_frame
	var held: bool = GameState.is_time_held()
	await _card_press(host, layer.card)
	for i in STILL_CAP:
		if shown.has(&"ob_53a") and runner._wait == &"click":
			break
		await host.get_tree().process_frame
	await TestFixtures.frames(host, 2)
	var waiting: bool = not shown.is_empty() and shown.back() == &"ob_53a" and runner._wait == &"click"
	TestFixtures.check(res, "scold hold: ob_53a met at the fastest speed under a card and runner hold waits at Play, unheld",
		held and waiting and GameState.clock.speed == ClockRunner.Speed.PLAY and not GameState.is_time_held(),
		"held before %s waiting %s speed %d held %s" % [held, waiting, GameState.clock.speed, GameState.is_time_held()])
	runner.stop()
	await TestFixtures.frames(host, 2)
	GameState.set_speed(ClockRunner.Speed.PLAY)
	await _drop(host, boot)


#Answers the ask on the card and waits for the line id to show.
static func _answer(host: Node, flow: OnboardingFlow, layer: MercdaveLayer, answer: String, id: StringName) -> bool:
	var seen: Array[StringName] = []
	var note: Callable = func(shown_id: StringName) -> void: seen.append(shown_id)
	flow.runner.line_shown.connect(note)
	await _card_press(host, layer.card, answer)
	for i in STILL_CAP:
		if seen.has(id) or not flow.alive():
			break
		await host.get_tree().process_frame
	flow.runner.line_shown.disconnect(note)
	return seen.has(id)


#A start-build row on a site that cannot be built goes back to the site label instead of on to the next row.
static func _case_build_fail(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "build fail"):
		await _drop(host, boot)
		return
	var runner: DialogueRunner = flow.runner
	runner.stop()
	_unhook_flow(flow)
	var build: EventNode = EventNode.new()
	build.fx = &"startBuild"
	build.fail = &"site"
	var after: EventNode = EventNode.new()
	after.id = &"ob_49"
	var site: EventNode = EventNode.new()
	site.id = &"ob_26"
	site.label = &"site"
	var nodes: Array[EventNode] = [build, after, site]
	var script: EventScript = EventScript.new()
	script.nodes = nodes
	var shown: Array[StringName] = []
	runner.line_shown.connect(func(id: StringName) -> void: shown.append(id))
	flow.site_id = "0_0"
	runner.play(script)
	for i in STILL_CAP:
		if not shown.is_empty() or not runner.is_running():
			break
		await host.get_tree().process_frame
	TestFixtures.check(res, "build fail: a site that cannot be built returns to the site pick row",
		not shown.is_empty() and shown[0] == &"ob_26" and GuildBuild.level(GuildBuild.PART_MAIN) < 1, "shown %s" % [shown])
	runner.stop()
	await _drop(host, boot)


#Clicks the card at its window pixel until it answers: the choice button named label, or the card itself for a say line.
static func _card_press(host: Node, card: HintCard, label: String = "") -> bool:
	var done: Array[bool] = [false]
	var note: Callable = func() -> void: done[0] = true
	var hook: Callable = note.unbind(1) if label != "" else note
	var answered: Signal = card.choice if label != "" else card.advanced
	answered.connect(hook)
	for i in STILL_CAP:
		if done[0]:
			break
		var target: Control = card if label == "" else null
		for button: Node in card.choices.get_children():
			if button is BaseButton and (button as BaseButton).text == label and (button as Control).is_visible_in_tree():
				target = button as Control
		if target != null and target.is_visible_in_tree():
			window_click(host, target)
		await host.get_tree().process_frame
	answered.disconnect(hook)
	return done[0]


#Backing out of the site pick to a second nation clears the first nation's flags and placement; the camera roams the
#whole continent during the pick and keeps to the second nation once its flags show.
static func _case_nation_switch(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	var layer: MercdaveLayer = boot[2]
	if _no_runner(res, flow, "switch"):
		await _drop(host, boot)
		return
	_ready_drive(boot)
	var shown: Array[StringName] = await _drive(host, flow, layer, _ctx({&"ob_04": "No"}), &"ob_27")
	var first: int = flow.nation
	var guild: GuildHud = flow.guild_hud()
	var had: int = guild.flags().size() if guild != null else 0
	var back: bool = not shown.is_empty() and shown.back() == &"ob_27"
	back = back and await _answer(host, flow, layer, "No", &"ob_25")
	back = back and await _answer(host, flow, layer, "No", &"ob_24")
	await TestFixtures.frames(host, 3)
	var cam: MapCamera = flow.view.camera() if flow.view != null else null
	var cleared: bool = guild != null and guild.flags().is_empty() and not guild.is_placing()
	var roams: bool = cam != null and cam._bounds == MapConst.PLAY_RECT
	var second: int = -1
	for id: int in GuildSites.legal_ids():
		if id != first and not GuildSites.sites(id).is_empty():
			second = id
			break
	flow.nation = second
	shown = await _drive(host, flow, layer, _ctx({}), &"ob_26")
	await TestFixtures.frames(host, 2)
	var ids: Array = guild.flags().map(func(f: BuildSiteFlag) -> String: return f.site_id) if guild != null else []
	var want: Array = GuildSites.sites(second).map(func(site: Dictionary) -> String: return String(site["id"]))
	var area: Rect2i = Rect2i(MapNations.rect_of(second)).intersection(MapConst.PLAY_RECT)
	var bounds: Rect2i = area if area.has_area() else MapConst.PLAY_RECT
	TestFixtures.check(res, "switch: backing out of the site pick clears the flags and placement and frees the camera",
		first >= 0 and had > 0 and back and cleared and roams, "first %d had %d back %s cleared %s roams %s" % [first, had,
		back, cleared, roams])
	TestFixtures.check(res, "switch: the second nation shows only its own flags and the camera keeps to it",
		second >= 0 and not shown.is_empty() and shown.back() == &"ob_26" and not ids.is_empty() and ids == want
		and cam != null and cam._bounds == bounds, "second %d ids %s want %s bounds %s" % [second, ids, want,
		cam._bounds if cam != null else Rect2i()])
	await _drop(host, boot)


#Grid, blank colour, loan amount and lender, and the skip flag come from the row data; a stand-in row moves each one.
static func _case_row_keys(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "row keys"):
		await _drop(host, boot)
		return
	var ids: Array[StringName] = [&"ob_07", OnboardingFx.LOAN_ROW, OnboardingFlow.SKIP_ROW, &"ob_04n"]
	var kept: Dictionary = {}
	for id: StringName in ids:
		kept[id] = EventBook._rows.get(id, {})
	var painter: LogoPainter = flow.painter
	const AREA: int = GuildIdentity.SIDE * GuildIdentity.SIDE
	var paint: EventNode = EventNode.new()
	paint.id = &"ob_07"
	var sheet_paint: Array = []
	var stood_paint: Array = []
	if painter != null:
		OnboardingFx.fx_paint(paint, flow)
		sheet_paint = [painter.side, painter.blank, painter.pixels().size()]
		flow.painted = true
		await TestFixtures.frames(host, 2)
		_stand_row(&"ob_07", {"grid": "16", "start": "#" + GuildIdentity.PALETTE[3].to_html(false)})
		OnboardingFx.fx_paint(paint, flow)
		stood_paint = [painter.side, painter.blank, painter.pixels().size(), painter.pixels().count(3)]
		flow.painted = true
		await TestFixtures.frames(host, 2)
	TestFixtures.check(res,
		"row keys: the paint row sets the blank colour; a stand-in grid off the logo side falls back to that side",
		sheet_paint == [GuildIdentity.SIDE, LogoPainter.WHITE_INDEX, AREA] and stood_paint == [GuildIdentity.SIDE, 3, AREA, AREA],
		"sheet %s stand-in %s" % [sheet_paint, stood_paint])
	var lender: String = String(Onboarding.LENDER_ROW["name"])
	var sheet_loan: Array = [OnboardingFx.loan_amount(), OnboardingFx.loan_lender()]
	var other: Dictionary = Onboarding.LENDER_ROW.duplicate(true)
	other["name"] = OTHER_LENDER
	Onboarding.set_flag(&"lenders", [Onboarding.LENDER_ROW.duplicate(true), other])
	_stand_row(OnboardingFx.LOAN_ROW, {"amount": "700", "lender": OTHER_LENDER})
	var stood_loan: Array = [OnboardingFx.loan_amount(), OnboardingFx.loan_lender()]
	_stand_row(OnboardingFx.LOAN_ROW, {"lender": "Nobody"})
	var unknown: String = OnboardingFx.loan_lender()
	TestFixtures.check(res,
		"row keys: the loan row sets amount and lender; a stand-in moves both, an unknown lender falls back",
		sheet_loan == [500, lender] and stood_loan == [700, OTHER_LENDER] and unknown == lender,
		"sheet %s stand-in %s unknown %s" % [sheet_loan, stood_loan, unknown])
	var modes: Array[String] = []
	flow.runner.set_var(&"mode", "onb")
	_stand_row(&"ob_04n", {"flag": String(OnboardingFlow.SKIP_FLAG)})
	flow._on_line(&"ob_04n")
	modes.append("%s/%s" % [flow.runner._vars.get(&"mode", ""), Onboarding.flag(OnboardingFlow.SKIP_FLAG, false)])
	flow.runner.set_var(&"mode", "onb")
	_stand_row(OnboardingFlow.SKIP_ROW, {"flag": "other_flag"})
	flow._on_line(OnboardingFlow.SKIP_ROW)
	modes.append(String(flow.runner._vars.get(&"mode", "")))
	_stand_row(OnboardingFlow.SKIP_ROW, {})
	flow._on_line(OnboardingFlow.SKIP_ROW)
	modes.append(String(flow.runner._vars.get(&"mode", "")))
	TestFixtures.check(res, "row keys: a row flag sets that flag; the skip flag or a bare skip row sets only the skip mode",
		modes == ["skip/false", "onb", "skip"], "%s" % [modes])
	for id: StringName in ids:
		if (kept[id] as Dictionary).is_empty():
			EventBook._rows.erase(id)
		else:
			EventBook._rows[id] = kept[id]
	await _drop(host, boot)


#The nation pick row shows the drag hint, a drag through the window turns it to the zoom hint and a wheel notch
#clears it; Confirm on the nation card clears a shown hint.
static func _case_pick_hints(res: Dictionary, host: Node) -> void:
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, "pick hints"):
		await _drop(host, boot)
		return
	var runner: DialogueRunner = flow.runner
	runner.stop()
	runner.play(load(OnboardingFlow.SCRIPT_PATH) as EventScript, &"nationpick")
	var banner: NoticeBanner = flow.hints.get_node(flow.hints.banner_path) as NoticeBanner
	for i in STILL_CAP:
		if banner.showing() or not runner.is_running():
			break
		await host.get_tree().process_frame
	TestFixtures.check(res, "pick hints: the nation pick holds the clock while it waits",
		runner._held and runner._wait == &"fx", "held %s wait %s" % [runner._held, runner._wait])
	var phases: Array[String] = [banner.text() if banner.showing() else ""]
	var vp: Viewport = host.get_viewport()
	var at: Vector2 = vp.get_final_transform() * vp.get_visible_rect().get_center()
	var drag: InputEventMouseMotion = InputEventMouseMotion.new()
	drag.position = at + Vector2(12.0, 0.0)
	drag.relative = Vector2(12.0, 0.0)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	vp.push_input(drag)
	await TestFixtures.frames(host, 2)
	phases.append(banner.text() if banner.showing() else "")
	for down: bool in [true, false]:
		var wheel: InputEventMouseButton = InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.position = at
		wheel.pressed = down
		vp.push_input(wheel)
	await TestFixtures.frames(host, 2)
	phases.append(banner.text() if banner.showing() else "")
	var want: Array[String] = [EventBook.text(&"sys_hint_drag"), EventBook.text(&"sys_hint_zoom"), ""]
	TestFixtures.check(res, "pick hints: drag hint, then zoom hint after a drag, then none after a wheel notch",
		phases == want, "%s" % [phases])
	flow.hints.show_hint(MapHints.DRAG, MapHints.ZOOM)
	flow.popup.open_for(int(GuildSites.legal_ids()[0]), vp.get_visible_rect().get_center())
	await TestFixtures.frames(host, 2)
	window_click(host, flow.popup.confirm_button())
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "pick hints: Confirm on the nation card ends the pick and clears the hint strip",
		flow.nation >= 0 and flow.hints.hint() == &"" and not banner.showing(), "nation %d hint %s" % [flow.nation,
		flow.hints.hint()])
	runner.stop()
	await _drop(host, boot)


#With urgent cards above it in the bell list, the completed contract card that the result row lights scrolls into
#the list and the screen.
static func _case_lit_scroll(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	await TestFixtures.frames(host, 2)
	var tag: String = "lit scroll %dx%d" % [screen.x, screen.y]
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, tag):
		await _drop(host, boot)
		window.size = kept
		await TestFixtures.frames(host, 2)
		return
	var runner: DialogueRunner = flow.runner
	runner.stop()
	Onboarding.set_flag(&"hide_chrome", false)
	flow.hud.set_chrome_shown(true)
	NotificationCenter.reset()
	for i in LIT_URGENT:
		NotificationCenter.push(NotificationData.TYPE_LOAN_OFFER, i + 1, {}, NotificationData.Urgency.URGENT)
	var done: NotificationData = NotificationCenter.push(NotificationData.TYPE_CONTRACT_COMPLETED, RESULT_ID)
	var bell: NotificationBell = flow.hud.bell()
	bell.open_panel()
	await TestFixtures.frames(host, 3)
	var panel: NotificationPanel = bell.panel()
	var card: NotificationItem = panel.card_for(done.id)
	var view: Rect2 = host.get_viewport().get_visible_rect()
	var hidden: bool = card != null and not panel.scroll().get_global_rect().encloses(card.get_global_rect())
	var row: EventNode = EventNode.new()
	row.id = &"ob_63c"
	var nodes: Array[EventNode] = [row]
	var script: EventScript = EventScript.new()
	script.nodes = nodes
	runner.play(script)
	var focus: HintFocus = (boot[2] as MercdaveLayer).focus
	for i in 120:
		await host.get_tree().process_frame
		if i >= 12 and focus.level >= 1.0:
			break
	card = panel.card_for(done.id)
	var own: Rect2 = card.get_global_rect() if card != null else Rect2()
	var ring: Rect2 = focus.ring_rect()
	var lit: bool = ring.encloses(own) and ring.get_center().distance_to(own.get_center()) < 1.0
	TestFixtures.check(res, "%s: the lit result card scrolls inside the bell list and the screen" % tag,
		hidden and lit and panel.scroll().get_global_rect().encloses(own) and view.encloses(own),
		"hidden first %s ring %s card %s list %s" % [hidden, ring, own, panel.scroll().get_global_rect()])
	runner.stop()
	NotificationCenter.reset()
	await _drop(host, boot)
	window.size = kept
	await TestFixtures.frames(host, 2)


#At the Offer step each ready Offer button gets its own box and hole; Reject, View and the card bodies stay outside, a
#faded first Offer keeps its hole but cannot end the step, and the card bodies shade with the rest of the window.
static func _case_offer_ring(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	await TestFixtures.frames(host, 2)
	var tag: String = "offer ring %dx%d" % [screen.x, screen.y]
	var boot: Array = _boot(host)
	var flow: OnboardingFlow = boot[1]
	if _no_runner(res, flow, tag):
		await _drop(host, boot)
		window.size = kept
		await TestFixtures.frames(host, 2)
		return
	var runner: DialogueRunner = flow.runner
	var layer: MercdaveLayer = boot[2]
	var focus: HintFocus = layer.focus
	runner.stop()
	Onboarding.set_flag(&"hide_chrome", false)
	flow.hud.set_chrome_shown(true)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	while PromotionsManager.applicants.size() < 3:
		PromotionsManager.land_applicant(null)
	var viewer: FinanceViewer = flow.hud.open_viewer(&"finance") as FinanceViewer
	viewer.open_tab(FinanceViewer.HIRING_KEY)
	var page: HiringTab = viewer.page(FinanceViewer.HIRING_KEY) as HiringTab
	for a: ApplicantData in PromotionsManager.applicants:
		PromotionsManager.mark_applicant_seen(a.id)
	await TestFixtures.frames(host, 3)
	var row: EventNode = EventNode.new()
	row.id = &"ob_55a2"
	var script: EventScript = EventScript.new()
	script.nodes = [row] as Array[EventNode]
	runner.play(script)
	await _settle_offers(host, runner, 3)
	var ids: Array[int] = page.card_ids()
	var offers: Array[Control] = _offers(page, ids)
	var ready: bool = ids.size() == 3 and PromotionsManager.applicants.size() == 3 and PromotionsManager.free_slots() > 0
	for c: Control in offers:
		ready = ready and EventTargets.is_ready(c)
	TestFixtures.check(res, "%s: three applicants with free slots show three ready Offers" % tag, ready,
		"cards %d applicants %d free %d" % [ids.size(), PromotionsManager.applicants.size(), PromotionsManager.free_slots()])
	TestFixtures.check(res, "%s: the ready targets are the three Offer buttons" % tag,
		runner._ready_targets == offers and EventTargets.find_all(&"hire_offer") == offers,
		"targets %s offers %s" % [runner._ready_targets, offers])
	var holes: Array[Rect2] = runner._extra_holes
	var bodies: Array[Rect2] = []
	var on_offers: bool = holes.size() >= 3
	for i: int in ids.size():
		bodies.append(page.card_of(ids[i]).get_global_rect())
		on_offers = on_offers and i < holes.size() and holes[i].is_equal_approx(offers[i].get_global_rect())
	var wide_hole: int = 0
	for hole: Rect2 in holes:
		for body: Rect2 in bodies:
			wide_hole += int(hole.encloses(body))
	TestFixtures.check(res, "%s: one hole over each Offer and none over a whole card" % tag,
		on_offers and wide_hole == 0, "holes %s cards %s" % [holes, bodies])
	var boxes: Array[Rect2] = focus.ring_rects()
	var fit: bool = boxes.size() == 3
	for i: int in mini(boxes.size(), offers.size()):
		fit = fit and EventShieldTests.rect_near(boxes[i],
			offers[i].get_global_rect().grow(float(HintFocus.EVENT_PAD_PX)), 1.0)
	var others: Array[Vector2] = []
	for id: int in ids:
		others.append(page.card_of(id).reject_button().get_global_rect().get_center())
		others.append(page.card_of(id).view_button().get_global_rect().get_center())
	var boxed: int = 0
	for box: Rect2 in boxes:
		for at: Vector2 in others:
			boxed += int(box.has_point(at))
	TestFixtures.check(res, "%s: one box on each Offer and none on Reject or View" % tag, fit and boxed == 0,
		"boxes %s offers %s boxed %d" % [boxes, offers.map(func(c: Control) -> Rect2: return c.get_global_rect()), boxed])
	var second: ApplicantCard = page.card_of(ids[1])
	var shut: bool = not layer.shield.in_hole(second.reject_button().get_global_rect().get_center()) \
		and not layer.shield.in_hole(second.view_button().get_global_rect().get_center())
	var open: bool = true
	for c: Control in offers:
		open = open and layer.shield.in_hole(c.get_global_rect().get_center())
	TestFixtures.check(res, "%s: the shield opens over the Offers only" % tag, shut and open,
		"reject and view shut %s offers open %s" % [shut, open])
	window_click(host, second.reject_button())
	await TestFixtures.frames(host, 3)
	var confirm: ConfirmDialog = page.confirm_dialog()
	TestFixtures.check(res, "%s: a press on Reject is refused and the step waits" % tag,
		runner._wait == &"click" and (confirm == null or not confirm.visible)
		and PromotionsManager.applicants.size() == 3, "wait %s confirm %s applicants %d" % [runner._wait,
			confirm != null and confirm.visible, PromotionsManager.applicants.size()])
	var card_box: Rect2 = layer._event_rect
	var covered: Array[Rect2] = []
	for id: int in ids:
		var body: Rect2 = page.card_of(id).get_global_rect()
		if card_box.intersects(body):
			covered.append(body)
	TestFixtures.check(res, "%s: the MercDave card stays off the applicant cards" % tag, covered.is_empty(),
		"card %s over %s" % [card_box, covered])
	var first: int = ids[0]
	PromotionsManager.applicant_of(first).status = ApplicantData.STATUS_COUNTERED
	page.refresh()
	await _settle_offers(host, runner, 2)
	var faded: Control = page.card_of(first).offer_button()
	var rest: Array[Control] = _offers(page, [ids[1], ids[2]] as Array[int])
	var kept_box: Array[Rect2] = focus.ring_rects()
	var two: bool = kept_box.size() == 2
	for i: int in mini(kept_box.size(), 2):
		two = two and EventShieldTests.rect_near(kept_box[i],
			rest[i].get_global_rect().grow(float(HintFocus.EVENT_PAD_PX)), 1.0)
	var allowed: bool = layer.shield.in_hole(faded.get_global_rect().get_center())
	var first_found: bool = EventTargets.find(&"hire_offer") == faded
	window_click(host, faded)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "%s: a faded first Offer keeps its hole, leaves the boxes and cannot end the step" % tag,
		first_found and runner._ready_targets == rest and two and allowed and runner._wait == &"click"
		and not page.offer_dialog().is_open(), "first %s targets %s boxes %s hole %s wait %s dialog %s" % [first_found,
			runner._ready_targets, kept_box, allowed, runner._wait, page.offer_dialog().is_open()])
	for _i: int in 120:
		if focus.level >= 1.0 and focus._counting():
			break
		await host.get_tree().process_frame
	var counting: bool = focus.level >= 1.0 and focus._counting()
	EventShieldTests._step(focus, 10.0)
	var shade: float = focus.window_alpha()
	var body_at: Vector2 = page.card_of(first).get_global_rect().get_center()
	var outside: bool = true
	for box: Rect2 in focus.ring_rects():
		outside = outside and not box.has_point(body_at)
	focus.rearm()
	TestFixtures.check(res, "%s: after 10 s of waiting the card bodies shade with the window" % tag,
		counting and is_equal_approx(shade, HintFocus.WINDOW_IDLE_ALPHA) and outside and focus._window.has_point(body_at),
		"counting %s shade %.3f body %s window %s" % [counting, shade, body_at, focus._window])
	window_click(host, page.card_of(ids[1]).offer_button())
	for _i: int in 60:
		if runner._wait != &"click":
			break
		await host.get_tree().process_frame
	var dialog: HireOfferDialog = page.offer_dialog()
	TestFixtures.check(res, "%s: a press on a ready Offer ends the step and opens its offer" % tag,
		runner._wait != &"click" and dialog.is_open() and dialog.applicant_id() == ids[1],
		"wait %s open %s applicant %d" % [runner._wait, dialog.is_open(), dialog.applicant_id()])
	runner.stop()
	await _drop(host, boot)
	window.size = kept
	await TestFixtures.frames(host, 2)


#Waits until the box has entered and the click wait holds count ready targets, with the pulse at rest.
static func _settle_offers(host: Node, runner: DialogueRunner, count: int) -> void:
	var focus: HintFocus = (runner.get_parent() as MercdaveLayer).focus
	for _round: int in 2:
		for i: int in 120:
			await host.get_tree().process_frame
			if i >= 12 and focus.level >= 1.0 and runner._ready_targets.size() == count:
				break
		if focus.pulse() <= 0.0:
			return
		focus.rearm()


static func _offers(page: HiringTab, ids: Array[int]) -> Array[Control]:
	var out: Array[Control] = []
	for id: int in ids:
		out.append(page.card_of(id).offer_button())
	return out


#Replaces the data of the sheet row id with data for a stand-in of that row.
static func _stand_row(id: StringName, data: Dictionary) -> void:
	var row: Dictionary = EventBook.row(id)
	row["data"] = data
	EventBook._rows[id] = row
