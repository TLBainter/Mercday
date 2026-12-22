class_name EventRunnerCases

#Cases of the DialogueRunner on the Mercdave layer of a test HUD: flow, answers and vars, fx rows, camera asks, the
#advance input, click waits, the clock hold, the scold, saved state, the hint pos cell and the dev mount.
#Event scripts are built in code over probe sheet rows. EventTests runs them.

const DEMO_PATH: String = "res://Resources/Mercdave/Events/event_demo.tres"
const PROBE_T: StringName = &"probe_t"
const PROBE_A: StringName = &"probe_a"
const PROBE_U: StringName = &"probe_u"
const UNTIL_ID: StringName = &"probe_until"
const PROBE_M: StringName = &"probe_m"
const STATE_KEYS: Array[String] = ["choices", "label", "misses", "once", "script", "vars"]


#Records what a runner emits while a case watches it.
class Watch extends RefCounted:
	var shown: Array[StringName] = []
	var labels: Array[StringName] = []
	var cams: Array[String] = []
	var finished: int = 0

	func on_shown(id: StringName) -> void:
		shown.append(id)

	func on_label(label: StringName) -> void:
		labels.append(label)

	func on_cam(cam: StringName, pan: StringName) -> void:
		cams.append("%s/%s" % [cam, pan])

	func on_finished() -> void:
		finished += 1


#An fx that records its node and, when held, returns only once go is emitted.
class FxProbe extends RefCounted:
	signal go
	var calls: int = 0
	var last: EventNode = null
	var held: bool = false
	var result: Variant = null

	func run(node: EventNode) -> Variant:
		calls += 1
		last = node
		if held:
			await go
		return result


#A click target that decides for itself whether it can take a click.
class ReadyProbe extends Button:
	var answer: bool = true

	func event_ready() -> bool:
		return answer


#A map labels double: record 7 is the guild hall, shown second while shown.
class GuildLabels extends MapLabels:
	var shown_ids: PackedInt32Array = PackedInt32Array([3, 7])

	func record_of(key: String) -> int:
		return 7 if key == GuildHallLabel.KEY else -1

	func visible_records() -> PackedInt32Array:
		return shown_ids

	func shown_rects() -> Array[Rect2]:
		var out: Array[Rect2] = []
		for i: int in shown_ids:
			out.append(Rect2(i * 100, 300, 80, 20))
		return out


static func run(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await TestFixtures.frames(host, 2)
	var layer: MercdaveLayer = hud.get_node(^"Root/MercdaveLayer") as MercdaveLayer
	if layer == null or layer.runner() == null:
		TestFixtures.check(res, "runner: the HUD has a Mercdave layer with a runner", false, "none")
		hud.queue_free()
		return
	var runner: DialogueRunner = layer.runner()
	runner.echo = false
	var ticking: bool = TestFixtures.hold_clock()
	_rows()
	await _case_flow(res, host, runner)
	await _case_ask(res, host, runner)
	await _case_fx(res, host, runner)
	await _case_camera(res, host, runner)
	await _case_input(res, host, runner)
	await _case_click(res, host, runner)
	await _case_many(res, host, runner, hud)
	await _case_fx_clear(res, host, runner)
	await _case_scold_order(res, host, runner)
	await _case_dim(res, host, runner)
	await _case_window_rect(res, host, hud)
	_case_guild_rect(res)
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160)]:
		await _case_speed(res, host, runner, hud, screen)
		await _case_open(res, host, runner, hud, screen)
	await _case_fx_hold(res, host, runner, hud)
	await _case_time(res, host, runner)
	await _case_scold(res, host, runner)
	await _case_state(res, host, runner)
	await _case_hint_pos(res, host, layer)
	await _case_shake(res, host, runner)
	await _case_resume(res, host, runner)
	await _case_exit(res, host)
	_case_dev(res, layer)
	runner.stop()
	runner.echo = true
	EventBook._loaded = false
	TestFixtures.release_clock(ticking)
	Mercdave.reset_for_tests()
	hud.queue_free()
	await TestFixtures.frames(host, 1)


static func _rows() -> void:
	EventBook.ensure_loaded()
	for id: String in ["zz_a", "zz_b", "zz_c", "zz_n", "zz_y", "zz_g", "zz_o", "zz_f", "zz_after", "zz_done",
			"zz_sc1", "zz_sc2", "zz_s1", "zz_s2"]:
		_put(id, "say", "Line %s." % id)
	_put("zz_v", "say", "Hello {who}.")
	_put("zz_q", "ask", "Pick one? [choose]Yes|No[/choose]")
	_put("zz_t", "type", "Your name? [type]{who}[/type]", {"min": "2", "max": "8", "allow": "abc"})
	_put("zz_pick", "pick", "Pick a spot.")
	_put("zz_paint", "paint", "Paint it.")
	_put("zz_cam1", "say", "Cam one.", {"pan": "slow"})
	_put("zz_cam2", "say", "Cam two.", {"cam": "c2"})
	_put("zz_cam3", "say", "Cam three.", {"cam": "c3", "pan": "slow"})
	_put("zz_cam4", "say", "Cam four.", {"cam": "c4", "pan": "fast"})
	_put("zz_cam5", "say", "Cam five.", {"pan": "slow"})
	_put("zz_auto", "say", "Auto.", {"auto": "1", "ms": "400"})
	_put("zz_run", "say", "Time runs.", {"time": "run"})
	_put("zz_shk1", "say", "Shake.", {"shake": "6", "pos": "tl"})
	_put("zz_shk2", "say", "Placed while shaking.", {"pos": "br"})
	_put("zz_click", "click", "Press it. [click]probe_t[/click]")
	_put("zz_clicku", "click", "Press it. [click]probe_u[/click]")
	_put("zz_speed", "click", "Go fastest. [click]speed_faster[/click]")
	_put("zz_many", "click", "Pick one. [click]probe_m[/click]")
	_put("zz_dim0", "say", "No shade.", {"dim": "0"})


static func _put(id: String, kind: String, text: String, data: Dictionary = {}) -> void:
	EventBook._rows[StringName(id)] = {"id": id, "step": "", "kind": kind, "text": text, "notes": "", "data": data}


static func _n(id: String, props: Dictionary = {}) -> EventNode:
	var node: EventNode = EventNode.new()
	node.id = StringName(id)
	for key: String in props:
		node.set(StringName(key), props[key])
	return node


static func _s(nodes: Array[EventNode]) -> EventScript:
	var script: EventScript = EventScript.new()
	script.nodes = nodes
	return script


static func _watch(runner: DialogueRunner) -> Watch:
	var w: Watch = Watch.new()
	runner.line_shown.connect(w.on_shown)
	runner.label_reached.connect(w.on_label)
	runner.camera_wanted.connect(w.on_cam)
	runner.finished.connect(w.on_finished)
	return w


static func _unwatch(runner: DialogueRunner, w: Watch) -> void:
	runner.line_shown.disconnect(w.on_shown)
	runner.label_reached.disconnect(w.on_label)
	runner.camera_wanted.disconnect(w.on_cam)
	runner.finished.disconnect(w.on_finished)


static func _wait(host: Node, done: Callable, frames: int = 120) -> bool:
	for _i: int in frames:
		if bool(done.call()):
			return true
		await host.get_tree().process_frame
	return bool(done.call())


#Answers every say and ask wait until the play ends: a say advances, an ask takes the next of picks.
static func _drive(host: Node, runner: DialogueRunner, picks: Array[String] = [], frames: int = 240) -> void:
	var card: HintCard = (runner.get_parent() as MercdaveLayer).card
	for _i: int in frames:
		if not runner.is_running():
			return
		match runner._wait:
			&"say":
				card.advanced.emit()
			&"ask":
				card.choice.emit(picks.pop_front() if not picks.is_empty() else "")
			&"auto", &"type":
				card.finish_typing()
		await host.get_tree().process_frame


static func _play(host: Node, runner: DialogueRunner, script: EventScript, from: StringName = &"",
		picks: Array[String] = []) -> Watch:
	var w: Watch = _watch(runner)
	runner.play(script, from)
	await _drive(host, runner, picks)
	_unwatch(runner, w)
	return w


static func _case_flow(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var flow: EventScript = _s([_n("zz_a", {"label": &"start"}), _n("zz_b", {"label": &"mid"}), _n("zz_c")])
	var w: Watch = await _play(host, runner, flow)
	TestFixtures.check(res, "flow: play starts at the first node", w.shown.size() > 0 and w.shown[0] == &"zz_a",
		"%s" % [w.shown])
	TestFixtures.check(res, "flow: line_shown ids come in node order", w.shown == ([&"zz_a", &"zz_b", &"zz_c"] as
		Array[StringName]), "%s" % [w.shown])
	w = await _play(host, runner, flow, &"mid")
	TestFixtures.check(res, "flow: play from a label starts at that node", w.shown.size() > 0 and w.shown[0] == &"zz_b",
		"%s" % [w.shown])
	w = await _play(host, runner, flow, &"nope")
	TestFixtures.check(res, "flow: an absent label starts at node 0", w.shown.size() > 0 and w.shown[0] == &"zz_a",
		"%s" % [w.shown])
	w = await _play(host, runner, _s([_n("zz_a", {"go": &"end"}), _n("zz_b"), _n("zz_c", {"label": &"end"})]))
	TestFixtures.check(res, "flow: go jumps to its label", w.shown == ([&"zz_a", &"zz_c"] as Array[StringName]),
		"%s" % [w.shown])
	var fx: FxProbe = FxProbe.new()
	runner.register_fx(&"probe_fx", fx.run)
	w = await _play(host, runner, _s([_n("", {"fx": &"probe_fx", "to": &"t"}), _n("zz_b"), _n("zz_c", {"label": &"t"})]))
	TestFixtures.check(res, "flow: to jumps from an fx node without go", w.shown == ([&"zz_c"] as Array[StringName]),
		"%s" % [w.shown])
	runner.set_var(&"mode", "a")
	w = await _play(host, runner, _s([_n("zz_a", {"only": &"b"}), _n("zz_b", {"only": &"a"})]))
	runner.set_var(&"mode", "")
	TestFixtures.check(res, "flow: only skips a node when mode differs", not w.shown.has(&"zz_a"), "%s" % [w.shown])
	TestFixtures.check(res, "flow: an only node plays when mode matches", w.shown.has(&"zz_b"), "%s" % [w.shown])
	var loop: EventScript = _s([_n("", {"label": &"top"}), _n("zz_a", {"once": true}),
		_n("zz_q", {"branches": {"Yes": &"top"}})])
	w = await _play(host, runner, loop, &"", ["Yes", "No"] as Array[String])
	TestFixtures.check(res, "flow: a once node plays one time", w.shown.count(&"zz_a") == 1 and w.shown.count(&"zz_q") == 2,
		"%s" % [w.shown])
	w = _watch(runner)
	runner.play(flow)
	var inside: int = w.finished
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "flow: finished fires once and never inside play", inside == 0 and w.finished == 1,
		"inside %d after %d" % [inside, w.finished])
	w = _watch(runner)
	runner.play(flow)
	await _wait(host, func() -> bool: return not w.shown.is_empty())
	runner.stop()
	await TestFixtures.frames(host, 2)
	_unwatch(runner, w)
	TestFixtures.check(res, "flow: stop emits nothing", w.finished == 0 and not runner.is_running(),
		"finished %d running %s" % [w.finished, runner.is_running()])
	w = await _play(host, runner, _s([_n("zz_a", {"label": &"a"}), _n("zz_b", {"label": &"b", "only": &"zzz"}),
		_n("zz_c", {"label": &"c"})]), &"a")
	TestFixtures.check(res, "flow: label_reached skips a node only passed over", w.labels == ([&"a", &"c"] as
		Array[StringName]), "%s" % [w.labels])


static func _case_ask(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var ask: EventScript = _s([_n("zz_q", {"branches": {"Yes": &"y"}}), _n("zz_n", {"go": &"end"}),
		_n("zz_y", {"label": &"y"}), _n("", {"label": &"end"})])
	var w: Watch = await _play(host, runner, ask, &"", ["Yes"] as Array[String])
	TestFixtures.check(res, "ask: the choice is recorded", runner._choices == (["Yes"] as Array[String]),
		"%s" % [runner._choices])
	TestFixtures.check(res, "ask: the branch of the choice is taken", w.shown.has(&"zz_y") and not w.shown.has(&"zz_n"),
		"%s" % [w.shown])
	w = await _play(host, runner, ask, &"", ["No"] as Array[String])
	TestFixtures.check(res, "ask: a choice without a branch goes on", w.shown.has(&"zz_n") and not w.shown.has(&"zz_y"),
		"%s" % [w.shown])
	var card: HintCard = (runner.get_parent() as MercdaveLayer).card
	runner.set_var(&"who", "Ann")
	w = _watch(runner)
	runner.play(_s([_n("zz_v")]))
	await _wait(host, func() -> bool: return not w.shown.is_empty())
	var plain: String = card._plain
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "ask: set_var fills {who} in the next line", plain == "Hello Ann.", plain)
	runner.play(_s([_n("zz_t")]))
	await _wait(host, func() -> bool:
		return runner.entry != null and runner._wait == &"type" and runner.entry.charset != "")
	var entry: TextEntryDialog = runner.entry
	var charset: String = entry.charset if entry != null else ""
	var rule: String = entry.rule if entry != null else ""
	if entry != null:
		entry.done.emit("Bob")
	await _drive(host, runner)
	if entry != null:
		entry.hide()
	TestFixtures.check(res, "ask: the typed text is stored in its var", String(runner._vars.get(&"who", "")) == "Bob",
		"%s" % [runner._vars])
	TestFixtures.check(res, "ask: a type row passes charset and rule to the dialog", charset == "abc" and rule == "2..8",
		"charset '%s' rule '%s'" % [charset, rule])


static func _case_fx(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var fx: FxProbe = FxProbe.new()
	runner.register_fx(&"probe_fx", fx.run)
	var node: EventNode = _n("", {"fx": &"probe_fx"})
	await _play(host, runner, _s([node, _n("zz_a")]))
	TestFixtures.check(res, "fx: a registered fx is called with its node", fx.calls == 1 and fx.last == node,
		"calls %d" % fx.calls)
	var before: int = runner.warnings.size()
	var w: Watch = await _play(host, runner, _s([_n("", {"fx": &"probe_missing"}), _n("zz_a")]))
	TestFixtures.check(res, "fx: an unregistered fx warns once and goes on", runner.warnings.size() == before + 1
		and w.shown == ([&"zz_a"] as Array[StringName]),
		"warnings %d shown %s" % [runner.warnings.size() - before, w.shown])
	var jumps: EventScript = _s([_n("", {"fx": &"probe_fx", "good": &"g", "ok": &"o", "fail": &"f"}),
		_n("zz_g", {"label": &"g", "go": &"end"}), _n("zz_o", {"label": &"o", "go": &"end"}),
		_n("zz_f", {"label": &"f", "go": &"end"}), _n("", {"label": &"end"})])
	for pair: Array in [[&"good", &"zz_g"], [&"ok", &"zz_o"], [&"fail", &"zz_f"]]:
		fx.result = pair[0]
		w = await _play(host, runner, jumps)
		TestFixtures.check(res, "fx: result %s jumps to its field" % pair[0], w.shown == ([pair[1]] as Array[StringName]),
			"%s" % [w.shown])
	fx.result = null
	fx.held = true
	w = _watch(runner)
	runner.play(_s([_n("", {"fx": &"probe_fx"}), _n("zz_a")]))
	await TestFixtures.frames(host, 5)
	var held_shown: int = w.shown.size()
	fx.go.emit()
	await _wait(host, func() -> bool: return not w.shown.is_empty())
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "fx: a coroutine fx holds the script until it returns", held_shown == 0
		and w.shown == ([&"zz_a"] as Array[StringName]), "held %d shown %s" % [held_shown, w.shown])
	w = _watch(runner)
	runner.play(_s([_n("", {"fx": &"probe_fx"}), _n("zz_a")]))
	await TestFixtures.frames(host, 3)
	runner.stop()
	fx.go.emit()
	await TestFixtures.frames(host, 3)
	_unwatch(runner, w)
	TestFixtures.check(res, "fx: stop during a waiting fx leaves the runner idle", not runner.is_running()
		and w.shown.is_empty(), "running %s shown %s" % [runner.is_running(), w.shown])
	fx.held = false
	var pick: FxProbe = FxProbe.new()
	runner.register_fx(&"pick", pick.run)
	var pick_node: EventNode = _n("zz_pick")
	await _play(host, runner, _s([pick_node]))
	runner._fx.erase(&"pick")
	TestFixtures.check(res, "fx: a pick row awaits the fx registered as pick", pick.calls == 1 and pick.last == pick_node,
		"calls %d" % pick.calls)
	runner._fx.erase(&"paint")
	before = runner.warnings.size()
	w = await _play(host, runner, _s([_n("zz_paint"), _n("zz_a")]))
	TestFixtures.check(res, "fx: a paint row with no fx warns once and goes on", runner.warnings.size() == before + 1
		and w.shown == ([&"zz_paint", &"zz_a"] as Array[StringName]),
		"warnings %d shown %s" % [runner.warnings.size() - before, w.shown])


static func _case_camera(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var w: Watch = await _play(host, runner, _s([_n("zz_cam1", {"cam": &"c1"}), _n("zz_cam2"), _n("zz_cam3"),
		_n("zz_cam4"), _n("zz_cam5")]))
	TestFixtures.check(res, "camera: a node cam carries its cam and pan", w.cams.has("c1/slow"), "%s" % [w.cams])
	TestFixtures.check(res, "camera: a data cam without a node cam is asked for", w.cams.has("c2/"), "%s" % [w.cams])
	TestFixtures.check(res, "camera: data cam with pan=slow asks for slow", w.cams.has("c3/slow"), "%s" % [w.cams])
	TestFixtures.check(res, "camera: no pan key asks for an empty pan", w.cams.size() > 1 and w.cams[1] == "c2/",
		"%s" % [w.cams])
	TestFixtures.check(res, "camera: any other pan value asks for an empty pan", w.cams.has("c4/"), "%s" % [w.cams])
	TestFixtures.check(res, "camera: pan without cam asks for nothing", w.cams.size() == 4, "%s" % [w.cams])


static func _case_input(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var card: HintCard = (runner.get_parent() as MercdaveLayer).card
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_auto"), _n("zz_a")]))
	await _wait(host, func() -> bool: return runner._wait == &"auto")
	card.finish_typing()
	card.advanced.emit()
	await TestFixtures.frames(host, 3)
	var early: Array[StringName] = w.shown.duplicate()
	await _wait(host, func() -> bool: return w.shown.has(&"zz_a"))
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "input: advance does not end an auto line before its timer",
		early == ([&"zz_auto"] as Array[StringName]) and w.shown.has(&"zz_a"), "early %s" % [early])
	var fx: FxProbe = FxProbe.new()
	fx.held = true
	runner.register_fx(&"probe_fx", fx.run)
	w = _watch(runner)
	runner.play(_s([_n("", {"fx": &"probe_fx"}), _n("zz_a"), _n("zz_b")]))
	await _wait(host, func() -> bool: return runner._wait == &"fx")
	card.advanced.emit()
	fx.go.emit()
	await _wait(host, func() -> bool: return w.shown.has(&"zz_a"))
	await TestFixtures.frames(host, 3)
	var after: Array[StringName] = w.shown.duplicate()
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "input: advance while an fx runs is ignored", after == ([&"zz_a"] as Array[StringName]),
		"%s" % [after])
	w = _watch(runner)
	runner.play(_s([_n("zz_a"), _n("zz_b")]))
	await _wait(host, func() -> bool: return runner._wait == &"say")
	card.finish_typing()
	var alt_enter: InputEventKey = TestFixtures.key_event(KEY_ENTER)
	alt_enter.alt_pressed = true
	for key: InputEventKey in [TestFixtures.key_event(KEY_ALT), alt_enter, TestFixtures.key_event(KEY_A)]:
		host.get_viewport().push_input(key)
		await TestFixtures.frames(host, 2)
	var stayed: bool = not w.shown.has(&"zz_b")
	host.get_viewport().push_input(TestFixtures.key_event(KEY_SPACE))
	host.get_viewport().push_input(TestFixtures.key_event(KEY_SPACE, false))
	var went: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_b"))
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "input: Alt, Alt+Enter and a letter key leave a say line up; Space advances it",
		stayed and went, "stayed %s went %s" % [stayed, went])


static func _probes(host: Node) -> Array[ReadyProbe]:
	var out: Array[ReadyProbe] = []
	for pair: Array in [[PROBE_T, Vector2(200, 200)], [PROBE_A, Vector2(420, 200)]]:
		var b: ReadyProbe = ReadyProbe.new()
		b.set_meta(&"event_id", pair[0])
		b.position = pair[1]
		b.size = Vector2(60, 30)
		b.add_to_group(EventTargets.GROUP)
		host.add_child(b)
		out.append(b)
	return out


static func _target_set() -> EventTargetSet:
	var target_set: EventTargetSet = EventTargetSet.new()
	var press: EventTargetRow = EventTargetRow.new()
	press.id = PROBE_T
	press.find = [PROBE_T] as Array[StringName]
	press.allow = [PROBE_A] as Array[StringName]
	var until: EventTargetRow = EventTargetRow.new()
	until.id = PROBE_U
	until.find = [PROBE_T] as Array[StringName]
	until.until = UNTIL_ID
	target_set.rows = [press, until] as Array[EventTargetRow]
	return target_set


static func _case_click(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var shipped: EventTargetSet = runner.targets
	var limit: float = runner.wait_limit_s
	runner.targets = _target_set()
	var probes: Array[ReadyProbe] = _probes(host)
	var target: ReadyProbe = probes[0]
	await TestFixtures.frames(host, 1)
	var press: EventScript = _s([_n("zz_click"), _n("zz_after")])
	target.answer = false
	runner.wait_limit_s = 30.0
	var w: Watch = _watch(runner)
	runner.play(press)
	await TestFixtures.frames(host, 5)
	TestFixtures.check(res, "click: the line shows at once while the target is not ready and the target stays shut",
		w.shown.has(&"zz_click") and not layer.shield._holes.has(target.get_global_rect())
		and layer.shield._holes.has(probes[1].get_global_rect()), "%s holes %s" % [w.shown, layer.shield._holes])
	target.answer = true
	await TestFixtures.frames(host, 2)
	var holes: Array[Rect2] = layer.shield._holes
	TestFixtures.check(res, "click: holes hold the card, the target and the allow rects once ready",
		holes.has(layer.card.get_global_rect()) and holes.has(target.get_global_rect())
		and holes.has(probes[1].get_global_rect()), "%s" % [holes])
	TestFixtures.check(res, "click: a click row holds the clock", GameState.is_time_held(), _holds(runner))
	TestFixtures.check(res, "click: the focus uses the event style", layer.focus._event_style, "plain style")
	target.disabled = true
	await EventShieldTests.press_at(host, target.get_global_rect().get_center())
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "click: a press on a disabled target does not complete the row",
		not w.shown.has(&"zz_after"), "%s" % [w.shown])
	target.disabled = false
	var cover: Panel = Panel.new()
	cover.position = target.position - Vector2(10, 10)
	cover.size = target.size + Vector2(20, 20)
	host.add_child(cover)
	await TestFixtures.frames(host, 2)
	await EventShieldTests.press_at(host, target.get_global_rect().get_center())
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "click: a press on a covered target does not complete the row",
		not w.shown.has(&"zz_after"), "%s" % [w.shown])
	cover.queue_free()
	await TestFixtures.frames(host, 2)
	await EventShieldTests.press_at(host, target.get_global_rect().get_center())
	var went: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_after"))
	TestFixtures.check(res, "click: a real press on the target completes a row without until", went, "%s" % [w.shown])
	await _drive(host, runner)
	_unwatch(runner, w)
	var seen: Array[EventNode] = []
	var flag: Array[bool] = [false]
	runner.register_until(UNTIL_ID, func(n: EventNode) -> bool:
		if not seen.has(n):
			seen.append(n)
		return flag[0])
	var until_node: EventNode = _n("zz_clicku", {"last": true})
	w = _watch(runner)
	runner.play(_s([until_node, _n("zz_after")]))
	await _wait(host, func() -> bool: return w.shown.has(&"zz_clicku"))
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "click: until is called with the node", seen.size() == 1 and seen[0].last,
		"seen %d" % seen.size())
	await EventShieldTests.press_at(host, target.get_global_rect().get_center())
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "click: a press does not complete a row whose until is unmet", not w.shown.has(&"zz_after"),
		"%s" % [w.shown])
	flag[0] = true
	went = await _wait(host, func() -> bool: return w.shown.has(&"zz_after"))
	TestFixtures.check(res, "click: until returning true completes the row", went, "%s" % [w.shown])
	await _drive(host, runner)
	_unwatch(runner, w)
	w = _watch(runner)
	runner.play(_s([_n("zz_clicku"), _n("zz_after")]))
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "click: a row whose until holds at entry is skipped",
		w.shown.has(&"zz_after") and not w.shown.has(&"zz_clicku"), "%s" % [w.shown])
	await _drive(host, runner)
	_unwatch(runner, w)
	target.answer = false
	runner.wait_limit_s = limit
	var before: int = runner.warnings.size()
	w = _watch(runner)
	runner.play(press)
	await _wait(host, func() -> bool: return w.shown.has(&"zz_click"))
	var start: int = Time.get_ticks_msec()
	while runner.warnings.size() == before and Time.get_ticks_msec() - start < 15000:
		await host.get_tree().process_frame
	var waited_ms: int = Time.get_ticks_msec() - start
	TestFixtures.check(res, "click: the not-ready wait ends within 3 s", runner.warnings.size() > before
		and waited_ms <= 3000, "%d ms" % waited_ms)
	await TestFixtures.frames(host, 2)
	var shut_holes: Array[Rect2] = layer.shield._holes.duplicate()
	var open: bool = layer.shield._holes.has(layer.get_viewport_rect())
	await EventShieldTests.press_at(host, target.get_global_rect().get_center())
	await TestFixtures.frames(host, 2)
	var blocked: bool = not w.shown.has(&"zz_after")
	var warned: int = runner.warnings.size() - before
	target.answer = true
	await TestFixtures.frames(host, 2)
	await EventShieldTests.press_at(host, target.get_global_rect().get_center())
	went = await _wait(host, func() -> bool: return w.shown.has(&"zz_after"))
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "click: past the wait limit the row warns once and keeps the shield shut",
		not open and blocked and warned == 1 and went, "open %s blocked %s warnings %d went %s holes %s card %s" % [open,
			blocked, warned, went, shut_holes, layer.card.get_global_rect()])
	runner.wait_limit_s = limit
	runner.targets = shipped
	for b: ReadyProbe in probes:
		b.queue_free()
	await TestFixtures.frames(host, 1)


#A speed row lights and opens only the named speed button; a press on its neighbour is refused and keeps the row.
static func _case_speed(res: Dictionary, host: Node, runner: DialogueRunner, hud: GameHUD, screen: Vector2i) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	var menu: TimeMenu = hud.bottom_bar.time_menu()
	var fast: Control = menu.speed_button(ClockRunner.Speed.FAST)
	var fastest: Control = menu.speed_button(ClockRunner.Speed.VERY_FAST)
	var heard: SoundTests.PlayLog = SoundTests.PlayLog.new()
	AudioManager.played.connect(heard.record)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_speed"), _n("zz_after")]))
	await _wait(host, func() -> bool: return w.shown.has(&"zz_speed"))
	await host.get_tree().create_timer(HintFocus.EVENT_DURATION + 0.1).timeout
	var ring: Rect2 = layer.focus.ring_rect()
	await EventShieldTests.press_at(host, fast.get_global_rect().get_center())
	await TestFixtures.frames(host, 3)
	var refused: bool = GameState.clock.speed == ClockRunner.Speed.PAUSE and not w.shown.has(&"zz_after")
	var rejects: int = EventShieldTests._rejects(heard)
	await EventShieldTests.press_at(host, fastest.get_global_rect().get_center())
	var went: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_after"))
	var speed: int = GameState.resume_speed()
	var lit: Rect2 = fastest.get_global_rect().grow(float(HintFocus.EVENT_PAD_PX))
	var fits: bool = ring.position.distance_to(lit.position) <= 1.0 and ring.end.distance_to(lit.end) <= 1.0
	await _drive(host, runner)
	_unwatch(runner, w)
	AudioManager.played.disconnect(heard.record)
	GameState.set_speed(ClockRunner.Speed.PLAY)
	window.size = kept
	await TestFixtures.frames(host, 2)
	var at: String = "%dx%d" % [screen.x, screen.y]
	TestFixtures.check(res, "click: a speed row refuses the Fast button with one reject cue at %s" % at,
		refused and rejects == 1, "refused %s rejects %d" % [refused, rejects])
	TestFixtures.check(res, "click: a speed row lights and takes only the Very Fast button at %s" % at,
		fits and went and speed == ClockRunner.Speed.VERY_FAST, "ring %s lit %s went %s speed %d" % [ring, lit, went,
			speed])


#A say line and an fx wait with no targets let a press off the card reach the time controls of the HUD.
static func _case_open(res: Dictionary, host: Node, runner: DialogueRunner, hud: GameHUD, screen: Vector2i) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	var menu: TimeMenu = hud.bottom_bar.time_menu()
	var fast: Vector2 = menu.speed_button(ClockRunner.Speed.FAST).get_global_rect().get_center()
	var slow: Vector2 = menu.speed_button(ClockRunner.Speed.SLOW).get_global_rect().get_center()
	var fx: FxProbe = FxProbe.new()
	fx.held = true
	runner.register_fx(&"probe_open", fx.run)
	GameState.set_speed(ClockRunner.Speed.PLAY)
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_run"), _n("", {"fx": &"probe_open"}), _n("zz_after")]))
	await _wait(host, func() -> bool: return runner._wait == &"say")
	await TestFixtures.frames(host, 3)
	var on_card: bool = layer.card.get_global_rect().has_point(fast) or layer.card.get_global_rect().has_point(slow)
	await EventShieldTests.press_at(host, fast)
	await TestFixtures.frames(host, 3)
	var say_speed: int = _speed()
	var stayed: bool = runner._wait == &"say" and not w.shown.has(&"zz_after")
	layer.card.advanced.emit()
	await _wait(host, func() -> bool: return fx.calls == 1)
	await TestFixtures.frames(host, 3)
	await EventShieldTests.press_at(host, slow)
	await TestFixtures.frames(host, 3)
	var fx_speed: int = _speed()
	var card_up: bool = layer.card.visible
	fx.go.emit()
	await _drive(host, runner)
	_unwatch(runner, w)
	GameState.set_speed(ClockRunner.Speed.PLAY)
	window.size = kept
	await TestFixtures.frames(host, 2)
	var at: String = "%dx%d" % [screen.x, screen.y]
	TestFixtures.check(res, "open: a press off the card on a say line reaches the Fast button at %s" % at,
		not on_card and stayed and say_speed == ClockRunner.Speed.FAST, "on card %s stayed %s speed %d" % [on_card,
			stayed, say_speed])
	TestFixtures.check(res, "open: during an fx wait with no targets a press reaches the Slow button at %s" % at,
		card_up and fx_speed == ClockRunner.Speed.SLOW, "card %s speed %d" % [card_up, fx_speed])


#A flagged fx keeps the runner hold while it waits and drops it at its return; an unflagged fx waits with the clock free.
static func _case_fx_hold(res: Dictionary, host: Node, runner: DialogueRunner, hud: GameHUD) -> void:
	var menu: TimeMenu = hud.bottom_bar.time_menu()
	var finder: Callable = func(_node: EventNode) -> Array[Control]:
		return [menu.speed_button(ClockRunner.Speed.PLAY)] as Array[Control]
	var wanted: String = "held true by runner true"
	GameState.set_speed(ClockRunner.Speed.PLAY)
	var fx: FxProbe = FxProbe.new()
	fx.held = true
	runner.register_fx(&"probe_held", fx.run, true)
	var w: Watch = _watch(runner)
	runner.play(_s([_n("", {"fx": &"probe_held"}), _n("zz_run")]))
	await _wait(host, func() -> bool: return fx.calls == 1)
	await TestFixtures.frames(host, 2)
	var plain: String = _holds(runner)
	var locked: int = 0
	for mode: int in 5:
		if menu.speed_button(mode).disabled:
			locked += 1
	fx.go.emit()
	await _wait(host, func() -> bool: return w.shown.has(&"zz_run") and runner._wait == &"say")
	await TestFixtures.frames(host, 2)
	var after: String = _holds(runner)
	var run_free: bool = not GameState.is_time_held()
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "fx hold: a flagged fx holds the clock and locks the speed bar while it waits",
		plain.begins_with(wanted) and locked == 5, "%s locked %d" % [plain, locked])
	TestFixtures.check(res, "fx hold: the hold of a flagged fx ends at its return before a time=run row",
		run_free and w.shown.has(&"zz_run"), "%s shown %s" % [after, w.shown])
	var free: FxProbe = FxProbe.new()
	free.held = true
	runner.register_fx(&"probe_free", free.run)
	runner.play(_s([_n("", {"fx": &"probe_free"}), _n("zz_a")]))
	await _wait(host, func() -> bool: return free.calls == 1)
	await TestFixtures.frames(host, 2)
	var unflagged: String = _holds(runner)
	free.go.emit()
	await _drive(host, runner)
	TestFixtures.check(res, "fx hold: an unflagged fx waits with the clock free",
		unflagged == "held false by runner false holders 0", unflagged)
	var aimed: FxProbe = FxProbe.new()
	aimed.held = true
	runner.register_fx(&"probe_target", aimed.run, true)
	runner.register_fx_target(&"probe_target", finder)
	runner.play(_s([_n("", {"fx": &"probe_target"}), _n("zz_a")]))
	await _wait(host, func() -> bool: return aimed.calls == 1)
	await TestFixtures.frames(host, 2)
	var targeted: String = _holds(runner)
	aimed.go.emit()
	await _drive(host, runner)
	TestFixtures.check(res, "fx hold: a flagged fx with targets holds the clock while it waits", targeted.begins_with(wanted),
		targeted)
	var pick: FxProbe = FxProbe.new()
	pick.held = true
	runner.register_fx(&"pick", pick.run, true)
	runner.register_fx_target(&"pick", finder)
	runner.play(_s([_n("zz_pick")]))
	await _wait(host, func() -> bool: return pick.calls == 1)
	await TestFixtures.frames(host, 2)
	var picked: String = _holds(runner)
	pick.go.emit()
	await _drive(host, runner)
	TestFixtures.check(res, "fx hold: a flagged pick row holds the clock while its fx waits", picked.begins_with(wanted), picked)
	for fx_name: StringName in [&"probe_held", &"probe_free", &"probe_target", &"pick"]:
		runner._fx.erase(fx_name)
		runner._fx_targets.erase(fx_name)
		runner._fx_holds.erase(fx_name)
	TestFixtures.check(res, "fx hold: every hold ends once the plays are over and the flags are cleared",
		not runner.is_running() and not GameState.is_time_held() and GameState.clock._holders.is_empty()
		and runner._fx_holds.is_empty(), "%s flags %s" % [_holds(runner), runner._fx_holds])


static func _speed() -> int:
	return GameState.resume_speed()


static func _holds(runner: DialogueRunner) -> String:
	return "held %s by runner %s holders %d" % [GameState.is_time_held(),
		GameState.clock._holders.has(runner.get_instance_id()), GameState.clock._holders.size()]


static func _case_time(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var card: HintCard = (runner.get_parent() as MercdaveLayer).card
	GameState.set_speed(ClockRunner.Speed.PLAY)
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_s1"), _n("zz_s2")]))
	await _wait(host, func() -> bool: return runner._wait == &"say")
	var first: String = _holds(runner)
	card.advanced.emit()
	await _wait(host, func() -> bool: return w.shown.has(&"zz_s2") and runner._wait == &"say")
	var second: String = _holds(runner)
	card.advanced.emit()
	await _wait(host, func() -> bool: return not runner.is_running())
	_unwatch(runner, w)
	var wanted: String = "held true by runner true holders 1"
	TestFixtures.check(res, "time: a say line takes one hold", first == wanted, first)
	TestFixtures.check(res, "time: two say lines never stack holds", second == wanted, second)
	TestFixtures.check(res, "time: advancing the last line lets the hold go", not GameState.is_time_held(), _holds(runner))
	TestFixtures.check(res, "time: finished leaves the speed from before play",
		GameState.clock.speed == ClockRunner.Speed.PLAY, "speed %d" % GameState.clock.speed)
	runner.play(_s([_n("zz_run")]))
	await _wait(host, func() -> bool: return runner._wait == &"say")
	await TestFixtures.frames(host, 2)
	var run_free: bool = not GameState.is_time_held()
	var run_hold: String = _holds(runner)
	await _drive(host, runner)
	TestFixtures.check(res, "time: a time=run line takes no hold", run_free, run_hold)
	runner.play(_s([_n("zz_s1")]))
	await _wait(host, func() -> bool: return runner._wait == &"say")
	runner.stop()
	TestFixtures.check(res, "time: stop lets the hold go", not GameState.is_time_held(), _holds(runner))


static func _case_scold(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var shipped: EventTargetSet = runner.targets
	runner.targets = _target_set()
	var probes: Array[ReadyProbe] = _probes(host)
	await TestFixtures.frames(host, 1)
	GameState.set_speed(ClockRunner.Speed.PLAY)
	var script: EventScript = _s([_n("zz_click", {"scold": &"sc"}), _n("zz_done", {"go": &"fin"}),
		_n("zz_sc1", {"label": &"sc", "resume": &"back"}), _n("zz_sc2", {"label": &"sc2", "resume": &"back"}),
		_n("", {"label": &"fin"})])
	var w: Watch = _watch(runner)
	runner.play(script)
	await _wait(host, func() -> bool: return runner._wait == &"click")
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	runner._on_ticked(0, 60)
	var paused: int = runner._scold_minutes
	GameState.set_speed(ClockRunner.Speed.PLAY)
	runner._on_ticked(0, 60)
	TestFixtures.check(res, "scold: ticked minutes add up only while time runs", paused == 0
		and runner._scold_minutes == 60, "paused %d running %d" % [paused, runner._scold_minutes])
	runner._on_ticked(60, 720)
	var face: int = layer.card.face._override
	TestFixtures.check(res, "scold: the face override at half the limit", face == -1, "face %d" % face)
	runner._on_ticked(720, 1440)
	var jumped: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_sc1"))
	TestFixtures.check(res, "scold: a miss at 1440 minutes jumps and pauses", jumped
		and GameState.clock.speed == ClockRunner.Speed.PAUSE, "shown %s speed %d" % [w.shown, GameState.clock.speed])
	layer.card.advanced.emit()
	await _wait(host, func() -> bool: return runner._wait == &"click")
	GameState.set_speed(ClockRunner.Speed.PLAY)
	runner._on_ticked(0, 1440)
	var again: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_sc2"))
	TestFixtures.check(res, "scold: a second miss uses the suffixed label", again, "%s" % [w.shown])
	layer.card.advanced.emit()
	var back: bool = await _wait(host, func() -> bool: return runner._wait == &"click" and w.shown.back() == &"zz_click")
	TestFixtures.check(res, "scold: resume returns to the waiting click", back, "%s" % [w.shown])
	await EventShieldTests.press_at(host, probes[0].get_global_rect().get_center())
	await _drive(host, runner)
	_unwatch(runner, w)
	runner.targets = shipped
	for b: ReadyProbe in probes:
		b.queue_free()
	GameState.set_speed(ClockRunner.Speed.PLAY)
	await TestFixtures.frames(host, 1)


static func _case_state(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var keys: Array[String] = []
	keys.assign(runner.save_state().keys())
	keys.sort()
	TestFixtures.check(res, "state: save_state keys", keys == STATE_KEYS, "%s" % [keys])
	var demo: EventScript = load(DEMO_PATH) as EventScript if ResourceLoader.exists(DEMO_PATH) else null
	var label: StringName = &""
	if demo != null:
		for node: EventNode in demo.nodes:
			if node.label != &"" and EventBook.kind(node.id) == &"say":
				label = node.label
				break
	var saved: Dictionary = {"script": DEMO_PATH, "label": label, "vars": {&"who": "Ann"}, "choices": ["Yes"],
		"once": [&"probe_once"], "misses": 2}
	runner.restore_state(saved)
	await _wait(host, func() -> bool: return runner._label == label)
	var back: Dictionary = runner.save_state()
	runner.stop()
	TestFixtures.check(res, "state: a round trip restores label, vars, choices, once and misses", label != &""
		and back["script"] == DEMO_PATH and back["label"] == label and back["vars"] == saved["vars"]
		and back["choices"] == saved["choices"] and back["once"] == saved["once"] and back["misses"] == 2,
		"%s" % [back])
	var before: int = runner.warnings.size()
	runner.restore_state({"script": "res://Resources/Mercdave/Events/probe_absent.tres"})
	TestFixtures.check(res, "state: a missing script path errors once and stays idle",
		runner.warnings.size() == before + 1 and not runner.is_running(), "warnings %d" % (runner.warnings.size() - before))
	var during: Array[bool] = []
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_a")]))
	await _wait(host, func() -> bool: return not w.shown.is_empty())
	during.append(Mercdave.hints_suppressed)
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "state: hints are suppressed while running and not after", during == ([true] as Array[bool])
		and not Mercdave.hints_suppressed, "during %s after %s" % [during, Mercdave.hints_suppressed])
	Mercdave.hints_suppressed = true
	await _play(host, runner, _s([_n("zz_a")]))
	var kept: bool = Mercdave.hints_suppressed
	Mercdave.hints_suppressed = false
	TestFixtures.check(res, "state: hints suppressed before play stay suppressed after", kept, "cleared")


static func _case_hint_pos(res: Dictionary, host: Node, layer: MercdaveLayer) -> void:
	var ids: Array[StringName] = HintBook.ids()
	var shipped: StringName = ids[0] if not ids.is_empty() else &""
	var area: Rect2 = CardPlacement.band(layer.get_viewport_rect().size)
	if layer.shake.moving() > 0:
		await host.get_tree().create_timer(ScreenShake.SECONDS + 0.1).timeout
	var shown: Rect2 = Rect2()
	var plain: Rect2 = Rect2(-1, -1, 0, 0)
	if shipped != &"":
		Mercdave.show_hint(shipped)
		await TestFixtures.frames(host, 3)
		shown = layer.card.get_global_rect()
		plain = CardPlacement.place(layer.card.size.y, layer._dock, _hint_marks(layer), _hint_at(layer),
			HintScope.control_rects(layer._root if is_instance_valid(layer._root) else layer.get_parent(), layer), area)
		Mercdave.close()
		await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "hint pos: a shipped hint has no pos and keeps its card rect", shipped != &""
		and HintBook.pos(shipped) == &"" and shown.position.is_equal_approx(plain.position)
		and is_equal_approx(shown.size.x, plain.size.x), "%s pos '%s' card %s place %s" % [shipped,
		HintBook.pos(shipped), shown, plain])
	var row: Dictionary = HintBook.row(HintBook.SYS_NONE)
	row["pos"] = "tr"
	Mercdave.show_hint(HintBook.SYS_NONE)
	await TestFixtures.frames(host, 3)
	var card: HintCard = layer.card
	var want: Rect2 = CardPlacement.anchor(&"tr", Vector2(card.size.x, card.size.y), area)
	var at: Vector2 = card.global_position
	var state: String = "visible %s live %s open %s" % [card.visible, layer.is_live(), Mercdave.card_open]
	row.erase("pos")
	Mercdave.close()
	TestFixtures.check(res, "hint pos: a hint row with pos tr puts the card at the tr anchor",
		absf(at.y - want.position.y) <= 2.0 and absf(at.x + card.size.x - want.end.x) <= 2.0,
		"at %s want %s %s" % [at, want, state])


#The mark rects of the hint the layer shows, in the order its placement reads them.
static func _hint_marks(layer: MercdaveLayer) -> Array[Rect2]:
	var marks: Array[Rect2] = []
	for id: StringName in Mercdave.marks:
		var box: Control = layer.control_for(id)
		marks.append(box.get_global_rect() if box != null else Rect2())
	var shown: Control = layer.control_for(Mercdave.current)
	if not Mercdave.marks.has(Mercdave.current) and shown != null:
		marks.append(shown.get_global_rect())
	return marks


static func _hint_at(layer: MercdaveLayer) -> int:
	var at: int = Mercdave.marks.find(Mercdave.current)
	if at < 0 and layer.control_for(Mercdave.current) != null:
		at = Mercdave.marks.size()
	return at


static func _case_shake(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_shk1"), _n("zz_shk2")]))
	await _wait(host, func() -> bool: return runner._wait == &"say")
	var first: Rect2 = layer._event_rect
	var shaking: bool = layer.shake.moving() > 0
	layer.card.advanced.emit()
	await _wait(host, func() -> bool: return w.shown.has(&"zz_shk2") and runner._wait == &"say")
	await host.get_tree().create_timer(ScreenShake.SECONDS + 0.1).timeout
	await TestFixtures.frames(host, 2)
	var at: Vector2 = layer.card.global_position
	var own: Rect2 = layer._event_rect
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "shake: a line placed during a shake ends at its own rect", shaking and own != first
		and at.is_equal_approx(own.position), "shaking %s at %s own %s first %s" % [shaking, at, own, first])


static func _case_resume(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var card: HintCard = (runner.get_parent() as MercdaveLayer).card
	var script: EventScript = _s([_n("zz_a", {"label": &"back"}), _n("zz_done", {"go": &"fin"}),
		_n("zz_sc1", {"label": &"sc", "resume": &"back"}), _n("zz_sc2"), _n("", {"label": &"fin"})])
	var w: Watch = _watch(runner)
	runner.play(script, &"sc")
	await _wait(host, func() -> bool: return w.shown.has(&"zz_sc1") and runner._wait == &"say")
	card.advanced.emit()
	await _wait(host, func() -> bool: return w.shown.size() >= 2)
	await _drive(host, runner)
	_unwatch(runner, w)
	TestFixtures.check(res, "scold: a play from a scold label resumes at its resume label",
		w.shown.size() >= 2 and w.shown[1] == &"zz_a", "%s" % [w.shown])


static func _case_exit(res: Dictionary, host: Node) -> void:
	Mercdave.hints_suppressed = false
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await TestFixtures.frames(host, 2)
	var layer: MercdaveLayer = hud.get_node(^"Root/MercdaveLayer") as MercdaveLayer
	var runner: DialogueRunner = layer.runner() if layer != null else null
	var during: bool = false
	if runner != null:
		runner.echo = false
		runner.play(_s([_n("zz_a"), _n("zz_b")]))
		await _wait(host, func() -> bool: return runner._wait == &"say")
		during = Mercdave.hints_suppressed
	hud.queue_free()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "state: a HUD freed mid play puts hints_suppressed back", during
		and not Mercdave.hints_suppressed, "during %s after %s" % [during, Mercdave.hints_suppressed])


static func _case_dev(res: Dictionary, layer: MercdaveLayer) -> void:
	var before: int = layer.runner().warnings.size()
	var panel: Control = layer.mount_dev()
	if ResourceLoader.exists(MercdaveLayer.DEV_SCENE):
		TestFixtures.check(res, "dev mount: the layer adds the dev panel", panel != null and panel.get_parent() == layer,
			"panel %s" % [panel])
		if panel != null:
			panel.queue_free()
		return
	print("EVENT dev mount: no dev panel scene in this tree; the mount records one warning")
	TestFixtures.check(res, "dev mount: without the panel scene the mount warns once", panel == null
		and layer.runner().warnings.size() == before + 1, "warnings %d" % (layer.runner().warnings.size() - before))


#A many row opens every match. A press on a match that is not ready reaches it inside its window and keeps the row;
#once ready, a press on the second match completes it. scene_<ClassName> finds the shown nodes of that class.
static func _case_many(res: Dictionary, host: Node, runner: DialogueRunner, hud: GameHUD) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var shipped: EventTargetSet = runner.targets
	var row: EventTargetRow = EventTargetRow.new()
	row.id = PROBE_M
	row.find = [PROBE_M] as Array[StringName]
	row.many = true
	runner.targets = EventTargetSet.new()
	runner.targets.rows = [row] as Array[EventTargetRow]
	var win: SubWindow = hud.popup()
	var content: Control = win.open(GuiFrameTests.empty_scene()) as Control
	var picks: Array[ReadyProbe] = []
	for i: int in 3:
		var b: ReadyProbe = ReadyProbe.new()
		b.position = Vector2(40 + i * 90, 40)
		b.size = Vector2(60, 30)
		b.answer = false
		EventTargets.tag(b, PROBE_M)
		content.add_child(b)
		picks.append(b)
	var pressed: Array[int] = [0]
	picks[1].pressed.connect(func() -> void: pressed[0] += 1)
	await TestFixtures.frames(host, 2)
	var by_class: Control = EventTargets.find(&"scene_SubWindow")
	TestFixtures.check(res, "targets: scene_<ClassName> finds the shown node of that class", by_class == win,
		"%s" % by_class)
	TestFixtures.check(res, "targets: find_all lists every shown match", EventTargets.find_all(PROBE_M).size() == 3,
		"%d" % EventTargets.find_all(PROBE_M).size())
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_many"), _n("zz_after")]))
	await _wait(host, func() -> bool: return runner._wait == &"click")
	await TestFixtures.frames(host, 3)
	var second: Vector2 = picks[1].get_global_rect().get_center()
	await EventShieldTests.press_at(host, second)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "many: a press on a match that is not ready reaches it and keeps the row",
		pressed[0] == 1 and not w.shown.has(&"zz_after"), "pressed %d shown %s card %s" % [pressed[0], w.shown,
			layer.card.get_global_rect()])
	for b: ReadyProbe in picks:
		b.answer = true
	await TestFixtures.frames(host, 2)
	for _i: int in 60:
		if layer.focus.level >= 1.0:
			break
		await host.get_tree().process_frame
	var pad: float = float(HintFocus.EVENT_PAD_PX)
	var boxes: Array[Rect2] = layer.focus.ring_rects()
	var each: bool = boxes.size() == 3
	for i: int in mini(boxes.size(), 3):
		each = each and EventShieldTests.rect_near(boxes[i], picks[i].get_global_rect().grow(pad), 1.0)
	TestFixtures.check(res, "many: each ready match gets its own box and the ring merges them",
		each and EventShieldTests.rect_near(layer.focus.ring_rect(), boxes[0].merge(boxes[2]) if each else Rect2(), 1.0),
		"boxes %s ring %s" % [boxes, layer.focus.ring_rect()])
	picks[1].position.x += 10.0
	await TestFixtures.frames(host, 2)
	var shifted: Array[Rect2] = layer.focus.ring_rects()
	TestFixtures.check(res, "many: a match that moves inside the merged rect takes its box along with no restart",
		shifted.size() == 3 and EventShieldTests.rect_near(shifted[1], picks[1].get_global_rect().grow(pad), 1.0)
		and is_equal_approx(layer.focus.level, 1.0), "boxes %s level %.2f" % [shifted, layer.focus.level])
	var open: int = 0
	for b: ReadyProbe in picks:
		open += int(layer.shield._holes.has(b.get_global_rect()))
	await EventShieldTests.press_at(host, second)
	var went: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_after"))
	TestFixtures.check(res, "many: every match gets a hole and a press on the second completes the row",
		open == 3 and went, "holes %d shown %s" % [open, w.shown])
	await _drive(host, runner)
	_unwatch(runner, w)
	win.close()
	runner.targets = shipped
	await TestFixtures.frames(host, 2)


#An fx row with no targets clears the box and the holes the click row before it left.
static func _case_fx_clear(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var shipped: EventTargetSet = runner.targets
	runner.targets = _target_set()
	var probes: Array[ReadyProbe] = _probes(host)
	var fx: FxProbe = FxProbe.new()
	fx.held = true
	runner.register_fx(&"probe_bare", fx.run)
	await TestFixtures.frames(host, 1)
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_click"), _n("", {"fx": &"probe_bare"}), _n("zz_after")]))
	await _wait(host, func() -> bool: return runner._wait == &"click")
	await TestFixtures.frames(host, 3)
	var spot: Rect2 = probes[0].get_global_rect()
	await EventShieldTests.press_at(host, spot.get_center())
	await _wait(host, func() -> bool: return fx.calls == 1)
	await TestFixtures.frames(host, 2)
	var hole: bool = layer.shield._holes.has(spot)
	var box: bool = not layer.focus._blank or layer.focus._target.has_area()
	TestFixtures.check(res, "fx: a wait with no targets shows no hole and no box", fx.calls == 1 and not hole and not box,
		"calls %d hole %s box %s" % [fx.calls, hole, box])
	fx.go.emit()
	await _drive(host, runner)
	_unwatch(runner, w)
	runner.targets = shipped
	for b: ReadyProbe in probes:
		b.queue_free()
	await TestFixtures.frames(host, 1)


#The nth miss of a play goes to the nth distinct scold label of the script.
static func _case_scold_order(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var shipped: EventTargetSet = runner.targets
	runner.targets = _target_set()
	var probes: Array[ReadyProbe] = _probes(host)
	await TestFixtures.frames(host, 1)
	GameState.set_speed(ClockRunner.Speed.PLAY)
	var script: EventScript = _s([_n("zz_click", {"scold": &"sa"}), _n("zz_done", {"go": &"fin"}),
		_n("zz_sc1", {"label": &"sa", "resume": &"back"}), _n("zz_sc2", {"label": &"sb", "resume": &"back"}),
		_n("", {"label": &"fin", "go": &"end"}), _n("", {"label": &"later", "scold": &"sb"}), _n("", {"label": &"end"})])
	var w: Watch = _watch(runner)
	runner.play(script)
	await _wait(host, func() -> bool: return runner._wait == &"click")
	runner._on_ticked(0, DialogueRunner.SCOLD_MINUTES)
	var first: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_sc1"))
	layer.card.advanced.emit()
	await _wait(host, func() -> bool: return runner._wait == &"click")
	GameState.set_speed(ClockRunner.Speed.PLAY)
	runner._on_ticked(0, DialogueRunner.SCOLD_MINUTES)
	var second: bool = await _wait(host, func() -> bool: return w.shown.has(&"zz_sc2"))
	TestFixtures.check(res, "scold: the first miss plays the first scold label and the second miss the next one",
		first and second and w.shown.count(&"zz_sc1") == 1, "%s" % [w.shown])
	layer.card.advanced.emit()
	await _wait(host, func() -> bool: return runner._wait == &"click")
	await EventShieldTests.press_at(host, probes[0].get_global_rect().get_center())
	await _drive(host, runner)
	_unwatch(runner, w)
	runner.targets = shipped
	for b: ReadyProbe in probes:
		b.queue_free()
	GameState.set_speed(ClockRunner.Speed.PLAY)
	await TestFixtures.frames(host, 1)


#Row data dim=0 turns the shade of a row without a box off; a row without dim keeps the event shade.
static func _case_dim(res: Dictionary, host: Node, runner: DialogueRunner) -> void:
	var layer: MercdaveLayer = runner.get_parent() as MercdaveLayer
	var w: Watch = _watch(runner)
	runner.play(_s([_n("zz_dim0"), _n("zz_a")]))
	await _wait(host, func() -> bool: return runner._wait == &"say")
	await TestFixtures.frames(host, 30)
	var off: float = layer.focus.dim_alpha()
	layer.card.advanced.emit()
	await _wait(host, func() -> bool: return w.shown.has(&"zz_a"))
	await TestFixtures.frames(host, 30)
	var on: float = layer.focus.dim_alpha()
	TestFixtures.check(res, "dim: dim=0 gives a blank row no shade and a row without it keeps the shade",
		off == 0.0 and on > 0.0, "off %.2f on %.2f" % [off, on])
	await _drive(host, runner)
	_unwatch(runner, w)


#The window of a target: the panel of its open SubWindow, the grid of a menu tile, none for a bottom bar button.
static func _case_window_rect(res: Dictionary, host: Node, hud: GameHUD) -> void:
	var win: SubWindow = hud.popup()
	var content: Control = win.open(GuiFrameTests.empty_scene()) as Control
	var inside: Button = Button.new()
	inside.size = Vector2(60, 30)
	content.add_child(inside)
	await TestFixtures.frames(host, 2)
	var in_win: Rect2 = HintScope.window_rect(inside)
	var panel: Rect2 = win.panel_rect()
	win.close()
	await TestFixtures.frames(host, 2)
	var tile: Rect2 = HintScope.window_rect(hud.button(0))
	var speed: Control = EventTargets.find(TimeMenu.SPEED_IDS[ClockRunner.Speed.PLAY])
	var bar: Rect2 = HintScope.window_rect(speed)
	TestFixtures.check(res, "window: a SubWindow target gives its panel, a tile its grid and a speed button none",
		in_win == panel and panel.has_area() and tile == hud.menu_grid.get_global_rect() and speed != null
		and bar == Rect2(), "win %s panel %s tile %s speed %s bar %s" % [in_win, panel, tile, speed, bar])


static func _case_guild_rect(res: Dictionary) -> void:
	var labels: GuildLabels = GuildLabels.new()
	var shown: Rect2 = MercdaveLayer.label_rect(labels, GuildHallLabel.KEY)
	labels.shown_ids = PackedInt32Array([3])
	var hidden: Rect2 = MercdaveLayer.label_rect(labels, GuildHallLabel.KEY)
	labels.free()
	TestFixtures.check(res, "guild: the guild pos takes the shown hall label rect and none when it is off screen",
		shown == Rect2(700, 300, 80, 20) and hidden == Rect2(), "shown %s hidden %s" % [shown, hidden])
