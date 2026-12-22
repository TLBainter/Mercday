class_name EventShieldTests

#Cases for the event focus, the event shield, the nudge of a refused press, the screen shake and the press that reaches a
#lit target while the card types. The shield, nudge and shake rigs sit in their own viewports, so no other control is
#under the pointer and each input is pushed into its viewport.

const VIEW_SIZE: Vector2i = Vector2i(640, 480)
const PROBE_SIZE: Vector2 = Vector2(100, 40)
const OUT_AT: Vector2 = Vector2(40, 40)
const A_AT: Vector2 = Vector2(240, 40)
const A_OFF_AT: Vector2 = Vector2(240, 100)
const B_AT: Vector2 = Vector2(240, 220)
const OFF_AT: Vector2 = Vector2(40, 300)
const HOLE_A: Rect2 = Rect2(220, 20, 140, 140)
const HOLE_B: Rect2 = Rect2(220, 200, 140, 80)
const CARD_RECT: Rect2 = Rect2(400, 300, 200, 120)
const EMPTY_SPOT: Vector2 = Vector2(500, 100)
const SHAKE_CTL_AT: Vector2 = Vector2(30, 40)
const SHAKE_SPR_AT: Vector2 = Vector2(100, 120)
const EPS: float = 0.001
const RINGS_VIEW: Vector2i = Vector2i(900, 600)


class ShieldRig extends RefCounted:
	var view: SubViewport = null
	var shield: HintShield = null
	var card: Panel = null
	var out: Button = null
	var in_a: Button = null
	var in_a_off: Button = null
	var in_b: Button = null
	var off: Button = null
	var seen: Dictionary = {}

	func probes() -> Array[Button]:
		return [out, in_a, in_a_off, in_b, off]

	func count(key: String) -> int:
		return int(seen.get(key, 0))


class ShakeRig extends RefCounted:
	var view: SubViewport = null
	var shake: ScreenShake = null
	var ctl: Control = null
	var spr: Node2D = null
	var plain: Node = null


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var heard: SoundTests.PlayLog = SoundTests.PlayLog.new()
	AudioManager.played.connect(heard.record)
	await _cases_focus(res, host)
	await _cases_pulse(res, host)
	await _case_window_shade(res, host)
	await _case_rings(res, host)
	await _cases_shield(res, host, heard)
	await _case_scaled_shield(res, host, heard)
	await _cases_reject(res, host, heard)
	await _cases_shake(res, host)
	await _case_fx_target(res, host)
	await _case_press_through(res, host)
	AudioManager.played.disconnect(heard.record)
	Mercdave.reset_for_tests()
	return TestFixtures.summarize(res, "EVENT SHIELD")


static func _cases_focus(res: Dictionary, host: Node) -> void:
	var view: SubViewport = _view(host)
	var focus: HintFocus = _focus_rig(view)
	await TestFixtures.frames(host, 2)
	var rect: Rect2 = Rect2(200, 150, 100, 60)
	var moved: Rect2 = Rect2(350, 250, 80, 50)
	var target: Rect2 = Rect2(120, 100, 90, 50)
	var ring_px: float = float(HintFocus.RING_PX)
	var event_start: Vector2 = Vector2(12, 12)

	focus.focus(rect, true)
	var start_ring: Rect2 = focus.ring_rect()
	var start_want: Vector2 = rect.size * 2.6 + event_start
	TestFixtures.check(res, "focus: event start scale 2.6 about the centre",
		start_ring.size.is_equal_approx(start_want) and start_ring.get_center().is_equal_approx(rect.get_center()),
		"ring %s, want size %s" % [start_ring, start_want])
	focus._process(0.44)
	var running_early: bool = focus.is_processing()
	focus._process(0.02)
	TestFixtures.check(res, "focus: event duration 0.45 s",
		running_early and not focus.is_processing(), "running at 0.44 s %s, running at 0.46 s %s" % [running_early,
				focus.is_processing()])
	TestFixtures.check(res, "focus: event dim alpha 0.6", is_equal_approx(focus.dim_alpha(), 0.6), "dim %s" % focus.dim_alpha())
	TestFixtures.check(res, "focus: event pad 6 px around the rect", focus.ring_rect().is_equal_approx(rect.grow(6.0)),
		"ring %s, want %s" % [focus.ring_rect(), rect.grow(6.0)])
	var hole: Rect2 = focus.ring_rect()
	var bands: Array[PackedVector2Array] = HintFocus.edge_bands(hole, focus.soft_edge())
	TestFixtures.check(res, "focus: event soft edge 22 px outside the hole",
		is_equal_approx(focus.soft_edge(), 22.0) and _bands_ok(bands, hole, 22.0), "soft %s, bands %d" % [focus.soft_edge(),
				bands.size()])

	focus.follow(Rect2(), &"", false)
	focus.focus(Rect2(), true)
	focus._process(0.46)
	TestFixtures.check(res, "focus: empty rect gives full dim and no outline",
		is_equal_approx(focus.dim_alpha(), 0.6) and not focus.outline.visible and not focus.ring_rect().has_area(),
		"dim %s, outline visible %s, ring %s" % [focus.dim_alpha(), focus.outline.visible, focus.ring_rect()])

	var draws: Array[int] = [0]
	focus.draw.connect(func() -> void: draws[0] += 1)
	focus.focus(rect, true)
	focus._process(0.46)
	await TestFixtures.frames(host, 3)
	var before: int = draws[0]
	focus.focus(moved, true)
	var kept_dim: bool = is_equal_approx(focus.dim_alpha(), 0.6)
	var restarted: bool = focus.is_processing() and focus.ring_rect().size.is_equal_approx(moved.size * 2.6 + event_start)
	focus._process(0.46)
	await TestFixtures.frames(host, 3)
	var after_move: int = draws[0]
	focus.focus(moved, true)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "focus: rect change redraws", after_move > before, "draws %d then %d" % [before, after_move])
	TestFixtures.check(res, "focus: rect change restarts the box and keeps the dim", kept_dim and restarted,
		"dim kept %s, box restarted %s" % [kept_dim, restarted])
	TestFixtures.check(res, "focus: the same rect neither redraws nor restarts",
		draws[0] == after_move and not focus.is_processing() and is_equal_approx(focus.level, 1.0),
		"draws %d then %d, processing %s, level %s" % [after_move, draws[0], focus.is_processing(), focus.level])

	focus.follow(target, &"a", true)
	var hint_start: Rect2 = focus.ring_rect()
	var hint_want: Vector2 = target.size * 1.5 + Vector2(ring_px, ring_px) * 2.0
	TestFixtures.check(res, "focus: follow after focus restores the hint style",
		is_zero_approx(focus.soft_edge()) and is_zero_approx(focus.dim_alpha()) and hint_start.size.is_equal_approx(hint_want),
		"soft %s, dim %s, ring %s, want size %s" % [focus.soft_edge(), focus.dim_alpha(), hint_start, hint_want])
	focus._process(0.49)
	var hint_early: bool = focus.is_processing()
	focus._process(0.02)
	TestFixtures.check(res, "focus: hint style numbers hold through follow",
		hint_early and not focus.is_processing() and is_equal_approx(focus.dim_alpha(), 0.35)
			and focus.ring_rect().is_equal_approx(target.grow(ring_px)) and HintFocus.edge_bands(focus.ring_rect(),
					focus.soft_edge()).is_empty(),
		"running at 0.49 s %s, dim %s, ring %s" % [hint_early, focus.dim_alpha(), focus.ring_rect()])
	focus.follow(target, &"a", true)
	TestFixtures.check(res, "focus: follow with the same id does not restart",
			not focus.is_processing() and is_equal_approx(focus.level, 1.0),
		"processing %s, level %s" % [focus.is_processing(), focus.level])
	focus.follow(target, &"b", true)
	TestFixtures.check(res, "focus: follow with a new id restarts the dim",
			focus.is_processing() and is_zero_approx(focus.dim_alpha()),
		"processing %s, dim %s" % [focus.is_processing(), focus.dim_alpha()])
	focus.follow(Rect2(), &"", false)
	TestFixtures.check(res, "focus: follow off hides the dim and the box", not focus.visible and not focus.outline.visible
		and is_zero_approx(focus.dim_alpha()), "visible %s, dim %s" % [focus.visible, focus.dim_alpha()])
	view.queue_free()
	await TestFixtures.frames(host, 2)


static func _cases_shield(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var rig: ShieldRig = await _shield_rig(host)
	_case_press(res, rig, heard)
	_case_close(res, rig, heard)
	await _case_cue(res, host, rig, heard)
	await _case_nudge(res, host, rig, heard)
	await _case_wheel(res, host, rig, heard)
	_case_holes(res, rig, heard)
	_case_plain(res, rig, heard)
	rig.view.queue_free()
	await TestFixtures.frames(host, 2)


static func _case_scaled_shield(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var rig: ShieldRig = await _shield_rig(host, 3)
	var scale: float = rig.view.get_final_transform().x.x
	_arm(rig, heard, true)
	_send_window(rig.view, _mid(rig.in_a) * scale)
	_send_window(rig.view, _mid(rig.out) * scale)
	TestFixtures.check(res, "shield at scale 3: a window-pixel press in a hole reaches the probe and one outside does not",
		is_equal_approx(scale, 3.0) and rig.count("InA.press") == 1 and rig.count("Out.press") == 0,
		"scale %s presses A %d out %d" % [scale, rig.count("InA.press"), rig.count("Out.press")])
	rig.view.queue_free()
	await TestFixtures.frames(host, 2)


static func _case_press(res: Dictionary, rig: ShieldRig, heard: SoundTests.PlayLog) -> void:
	_arm(rig, heard, true)
	_tap(rig.view, _mid(rig.out))
	TestFixtures.check(res, "shield: event press outside the holes does not reach a probe",
		rig.count("Out.press") == 0 and rig.count("Out.pressed") == 0, "presses %d, pressed %d" % [rig.count("Out.press"),
				rig.count("Out.pressed")])
	_tap(rig.view, _mid(rig.in_a))
	TestFixtures.check(res, "shield: event press inside a hole reaches the probe",
		rig.count("InA.press") == 1 and rig.count("InA.pressed") == 1, "presses %d, pressed %d" % [rig.count("InA.press"),
				rig.count("InA.pressed")])


static func _case_close(res: Dictionary, rig: ShieldRig, heard: SoundTests.PlayLog) -> void:
	_arm(rig, heard, true)
	_tap(rig.view, EMPTY_SPOT)
	TestFixtures.check(res, "shield: event outside press closes nothing", Mercdave.card_open, "card_open %s" % Mercdave.card_open)
	TestFixtures.push_cancel(rig.view)
	TestFixtures.check(res, "shield: event ui_cancel is ignored", Mercdave.card_open, "card_open %s" % Mercdave.card_open)


static func _case_cue(res: Dictionary, host: Node, rig: ShieldRig, heard: SoundTests.PlayLog) -> void:
	_arm(rig, heard, true)
	_send(rig.view, EMPTY_SPOT, MOUSE_BUTTON_LEFT, true)
	await TestFixtures.frames(host, 3)
	var after_press: int = _rejects(heard)
	_send(rig.view, EMPTY_SPOT, MOUSE_BUTTON_LEFT, false)
	await TestFixtures.frames(host, 3)
	var after_release: int = _rejects(heard)
	_tap(rig.view, EMPTY_SPOT)
	await TestFixtures.frames(host, 3)
	var after_second: int = _rejects(heard)
	TestFixtures.check(res, "shield: one reject cue per outside press",
			after_press == 1 and after_release == 1 and after_second == 2,
		"cues after press %d, release %d, second press %d" % [after_press, after_release, after_second])
	heard.clear()
	_tap(rig.view, _mid(rig.off))
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "shield: one reject cue per outside press over a disabled probe",
		_rejects(heard) == 1 and rig.count("Off.press") == 0, "cues %d, presses reaching the probe %d" % [_rejects(heard),
				rig.count("Off.press")])
	heard.clear()
	_tap(rig.view, _mid(rig.in_a_off))
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "shield: a press on a disabled probe inside a hole sounds through the probe",
		rig.count("InAOff.press") == 1 and heard.size() >= 1, "presses %d, cues %d" % [rig.count("InAOff.press"), heard.size()])


static func _case_nudge(res: Dictionary, host: Node, rig: ShieldRig, heard: SoundTests.PlayLog) -> void:
	_arm(rig, heard, true)
	var start: Vector2 = rig.out.position
	_send(rig.view, _mid(rig.out), MOUSE_BUTTON_LEFT, true)
	var started: bool = DisabledFx.is_nudging(rig.out)
	await _wait(host, 0.25)
	var settled: bool = not DisabledFx.is_nudging(rig.out) and rig.out.position == start
	_send(rig.view, _mid(rig.out), MOUSE_BUTTON_LEFT, false)
	var quiet: bool = not DisabledFx.is_nudging(rig.out)
	TestFixtures.check(res, "shield: the nudge starts once per outside press", started and settled and quiet,
		"started %s, settled %s, quiet after release %s" % [started, settled, quiet])
	_tap(rig.view, EMPTY_SPOT)
	var moving: bool = DisabledFx.is_nudging(rig.card)
	for probe: Button in rig.probes():
		moving = moving or DisabledFx.is_nudging(probe)
	TestFixtures.check(res, "shield: no nudge when nothing is under the pointer", not moving, "nudging %s" % moving)
	await _wait(host, 0.2)


static func _case_wheel(res: Dictionary, host: Node, rig: ShieldRig, heard: SoundTests.PlayLog) -> void:
	_arm(rig, heard, true)
	_tap(rig.view, _mid(rig.out), MOUSE_BUTTON_WHEEL_UP)
	_tap(rig.view, _mid(rig.in_a), MOUSE_BUTTON_WHEEL_UP)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "shield: event wheel outside the holes is blocked and sounds nothing",
		rig.count("Out.wheel") == 0 and _rejects(heard) == 0, "wheel events %d, cues %d" % [rig.count("Out.wheel"), _rejects(heard)])
	TestFixtures.check(res, "shield: event wheel inside a hole reaches the probe", rig.count("InA.wheel") == 1,
		"wheel events %d" % rig.count("InA.wheel"))
	rig.seen.clear()
	await _move(host, rig.view, _mid(rig.out))
	await _move(host, rig.view, _mid(rig.in_a))
	TestFixtures.check(res, "shield: event motion outside the holes does not hover a probe",
		rig.count("Out.entered") == 0 and rig.count("InA.entered") >= 1,
		"outside hovers %d, hole hovers %d" % [rig.count("Out.entered"), rig.count("InA.entered")])


static func _case_holes(res: Dictionary, rig: ShieldRig, heard: SoundTests.PlayLog) -> void:
	_arm(rig, heard, true)
	_tap(rig.view, _mid(rig.in_a))
	_tap(rig.view, _mid(rig.in_b))
	TestFixtures.check(res, "shield: two holes are both live", rig.count("InA.press") == 1 and rig.count("InB.press") == 1,
		"presses A %d, B %d" % [rig.count("InA.press"), rig.count("InB.press")])
	var none: Array[Rect2] = []
	rig.shield.set_holes(none)
	_tap(rig.view, _mid(rig.in_a))
	_tap(rig.view, _mid(rig.in_b))
	TestFixtures.check(res, "shield: set_holes with no rects blocks everything",
			rig.count("InA.press") == 1 and rig.count("InB.press") == 1,
		"presses A %d, B %d" % [rig.count("InA.press"), rig.count("InB.press")])
	rig.card.visible = false
	var held: bool = rig.shield.visible
	rig.shield.event_mode = false
	var dropped: bool = not rig.shield.visible
	rig.card.visible = true
	TestFixtures.check(res, "shield: event mode keeps the shield up with the card hidden", held and dropped,
		"up in event mode %s, down after %s" % [held, dropped])


static func _case_plain(res: Dictionary, rig: ShieldRig, heard: SoundTests.PlayLog) -> void:
	_arm(rig, heard, false)
	_tap(rig.view, EMPTY_SPOT)
	TestFixtures.check(res, "shield: without event mode an outside press closes the card", not Mercdave.card_open,
			"card_open %s" % Mercdave.card_open)
	_arm(rig, heard, false)
	_tap(rig.view, _mid(rig.in_a))
	TestFixtures.check(res, "shield: without event mode the holes are ignored",
		rig.count("InA.press") == 0 and not Mercdave.card_open and _rejects(heard) == 0,
		"presses %d, card_open %s, cues %d" % [rig.count("InA.press"), Mercdave.card_open, _rejects(heard)])
	_arm(rig, heard, false)
	TestFixtures.push_cancel(rig.view)
	TestFixtures.check(res, "shield: without event mode ui_cancel closes the card", not Mercdave.card_open,
			"card_open %s" % Mercdave.card_open)


static func _cases_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var view: SubViewport = _view(host)
	var panel: Panel = Panel.new()
	panel.position = Vector2(50, 60)
	panel.size = Vector2(80, 30)
	view.add_child(panel)
	await TestFixtures.frames(host, 2)
	var start: Vector2 = panel.position
	var peaks: Array[float] = [0.0, 0.0]
	heard.clear()
	DisabledFx.reject(panel)
	await _run_for(host, 0.2, func() -> void:
		peaks[0] = maxf(peaks[0], absf(panel.position.x - start.x))
		peaks[1] = maxf(peaks[1], absf(panel.position.y - start.y)))
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "reject: control is back at its start position after 0.2 s",
		panel.position == start and not DisabledFx.is_nudging(panel), "position %s, start %s" % [panel.position, start])
	TestFixtures.check(res, "reject: offset never above 2 px and only along x",
			peaks[0] > 0.0 and peaks[0] <= 2.0 + EPS and peaks[1] == 0.0,
		"peak x %s, peak y %s" % [peaks[0], peaks[1]])

	DisabledFx.reject(null)
	var gone: Control = Control.new()
	view.add_child(gone)
	gone.free()
	DisabledFx.reject(gone)
	var plain: Node = Node.new()
	DisabledFx.reject(plain)
	var quiet: bool = not DisabledFx.is_nudging(null) and not DisabledFx.is_nudging(gone) and not DisabledFx.is_nudging(plain)
	plain.free()
	TestFixtures.check(res, "reject: a null, freed or non-control target does nothing", quiet,
			"nudging null, freed or plain %s" % (not quiet))

	DisabledFx.reject(panel)
	await TestFixtures.frames(host, 1)
	var shifted: bool = panel.position != start
	DisabledFx.reject(panel)
	await _wait(host, 0.3)
	TestFixtures.check(res, "reject: a second call restarts from the stored start", shifted and panel.position == start,
		"shifted at the second call %s, position %s, start %s" % [shifted, panel.position, start])
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "reject: DisabledFx by itself requests no cue", heard.size() == 0, "cues %d" % heard.size())
	view.queue_free()
	await TestFixtures.frames(host, 2)


static func _cases_shake(res: Dictionary, host: Node) -> void:
	var rig: ShakeRig = await _shake_rig(host)
	var ctl_start: Vector2 = rig.ctl.position
	var spr_start: Vector2 = rig.spr.position

	rig.shake.shake(0)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "shake: level 0 moves nothing",
		rig.ctl.position == ctl_start and rig.spr.position == spr_start and rig.shake.moving() == 0 and not rig.shake.is_processing(),
		"moving %d, processing %s" % [rig.shake.moving(), rig.shake.is_processing()])

	var peaks: Array[float] = [0.0, 0.0]
	rig.shake.shake(5)
	var moving_at_start: int = rig.shake.moving()
	await _run_for(host, 0.3, func() -> void: EventShieldTests._track(rig, peaks, ctl_start, spr_start))
	TestFixtures.check(res, "shake: level 5 offset at most 8 px",
		is_equal_approx(rig.shake.reach, 8.0) and peaks[0] <= 8.0 + EPS and peaks[1] <= 8.0 + EPS and peaks[0] > 0.0,
		"reach %s, peaks %s and %s" % [rig.shake.reach, peaks[0], peaks[1]])
	TestFixtures.check(res, "shake: a Node2D target moves with a Control target", peaks[1] > 0.0 and moving_at_start == 2,
		"Node2D peak %s, moving targets %d" % [peaks[1], moving_at_start])
	await _wait(host, 0.3)

	peaks = [0.0, 0.0]
	rig.shake.shake(12)
	var clamped: float = rig.shake.reach
	await _run_for(host, 0.3, func() -> void: EventShieldTests._track(rig, peaks, ctl_start, spr_start))
	TestFixtures.check(res, "shake: level 12 clamps to 10", is_equal_approx(clamped,
			16.0) and peaks[0] <= 16.0 + EPS and peaks[1] <= 16.0 + EPS,
		"reach %s, peaks %s and %s" % [clamped, peaks[0], peaks[1]])
	await _wait(host, 0.3)

	rig.shake.shake(5)
	await _wait(host, 0.55)
	TestFixtures.check(res, "shake: start positions are restored after 0.5 s",
		rig.ctl.position == ctl_start and rig.spr.position == spr_start and rig.shake.moving() == 0 and not rig.shake.is_processing(),
		"control %s, node2d %s, moving %d" % [rig.ctl.position, rig.spr.position, rig.shake.moving()])

	rig.shake.shake(4)
	await _wait(host, 0.3)
	rig.shake.shake(4)
	await _wait(host, 0.3)
	var still_going: bool = rig.shake.is_processing() and rig.shake.moving() == 2
	await _wait(host, 0.25)
	TestFixtures.check(res, "shake: a second call restarts and still restores",
		still_going and rig.ctl.position == ctl_start and rig.spr.position == spr_start and not rig.shake.is_processing(),
		"running 0.3 s after the second call %s, control %s, node2d %s" % [still_going, rig.ctl.position, rig.spr.position])

	rig.shake.shake(3)
	var skipped: bool = rig.shake.moving() == 2 and rig.shake.targets.size() == 3
	await _wait(host, 0.55)
	TestFixtures.check(res, "shake: a target that is not a CanvasItem or Node2D is skipped", skipped and rig.shake.moving() == 0,
		"moving targets %d of %d" % [2 if skipped else -1, rig.shake.targets.size()])
	rig.view.queue_free()
	await TestFixtures.frames(host, 2)


#While an fx with a registered target runs, the target is a lit shield hole that takes the pointer.
static func _case_fx_target(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await TestFixtures.frames(host, 2)
	var layer: MercdaveLayer = hud.get_node(^"Root/MercdaveLayer") as MercdaveLayer
	var runner: DialogueRunner = layer.runner()
	runner.echo = false
	var ticking: bool = TestFixtures.hold_clock()
	var target: Button = Button.new()
	target.text = "Target"
	target.position = Vector2(580, 570)
	target.size = Vector2(120, 40)
	layer.get_parent().add_child(target)
	layer.get_parent().move_child(target, layer.get_index())
	var fx: EventRunnerCases.FxProbe = EventRunnerCases.FxProbe.new()
	fx.held = true
	runner.register_fx(&"probe_aim", fx.run)
	runner.register_fx_target(&"probe_aim", func(_node: EventNode) -> Array[Control]: return [target] as Array[Control])
	var node: EventNode = EventNode.new()
	node.fx = &"probe_aim"
	var script: EventScript = EventScript.new()
	script.nodes = [node] as Array[EventNode]
	runner.play(script)
	await TestFixtures.frames(host, 6)
	var rect: Rect2 = target.get_global_rect()
	var holes: Array[Rect2] = layer.shield._holes
	var hit: Control = await hover(host, rect.get_center())
	TestFixtures.check(res, "fx target: the shield opens a hole on the target and the pointer reaches it",
		holes.any(func(hole: Rect2) -> bool: return hole.encloses(rect)) and hit == target,
		"holes %s hit %s" % [holes, hit])
	TestFixtures.check(res, "fx target: the card keeps off the target",
		layer.card.visible and not layer.card.get_global_rect().intersects(rect), "card %s visible %s" % [
			layer.card.get_global_rect(), layer.card.visible])
	fx.go.emit()
	await TestFixtures.frames(host, 2)
	runner.stop()
	runner.echo = true
	TestFixtures.release_clock(ticking)
	Mercdave.reset_for_tests()
	hud.queue_free()
	await TestFixtures.frames(host, 1)


#A press on the lit target of a paint row while its text still types finishes the typing and reaches the target.
static func _case_press_through(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await TestFixtures.frames(host, 2)
	var layer: MercdaveLayer = hud.get_node(^"Root/MercdaveLayer") as MercdaveLayer
	var runner: DialogueRunner = layer.runner()
	runner.echo = false
	var ticking: bool = TestFixtures.hold_clock()
	var presses: Array[int] = [0]
	var target: Button = Button.new()
	target.text = "Target"
	target.position = Vector2(580, 570)
	target.size = Vector2(120, 40)
	target.pressed.connect(func() -> void: presses[0] += 1)
	layer.get_parent().add_child(target)
	layer.get_parent().move_child(target, layer.get_index())
	EventBook.ensure_loaded()
	EventRunnerCases._put("zz_press_paint", "paint", "Mind the ledgers, the mercs and the bell. ".repeat(8))
	var fx: EventRunnerCases.FxProbe = EventRunnerCases.FxProbe.new()
	fx.held = true
	runner.register_fx(&"paint", fx.run)
	runner.register_fx_target(&"paint", func(_node: EventNode) -> Array[Control]: return [target] as Array[Control])
	var node: EventNode = EventNode.new()
	node.id = &"zz_press_paint"
	var script: EventScript = EventScript.new()
	script.nodes = [node] as Array[EventNode]
	runner.play(script)
	await TestFixtures.frames(host, 6)
	var rect: Rect2 = target.get_global_rect()
	var typing: bool = layer.card.is_typing()
	var clear: bool = not layer.card.get_global_rect().intersects(rect)
	await press_at(host, rect.get_center())
	TestFixtures.check(res, "press through: the lit target takes the press while the line types and the typing finishes",
		clear and typing and presses[0] == 1 and not layer.card.is_typing(),
		"card clear of the target %s, typing at the press %s, presses %d, typing after %s" % [clear, typing, presses[0],
				layer.card.is_typing()])
	fx.go.emit()
	await TestFixtures.frames(host, 2)
	runner.stop()
	runner.echo = true
	EventBook._loaded = false
	TestFixtures.release_clock(ticking)
	Mercdave.reset_for_tests()
	hud.queue_free()
	await TestFixtures.frames(host, 1)


static func _cases_pulse(res: Dictionary, host: Node) -> void:
	var view: SubViewport = _view(host)
	var focus: HintFocus = _focus_rig(view)
	await TestFixtures.frames(host, 2)
	var rect: Rect2 = Rect2(200, 150, 100, 60)
	var rest: Rect2 = rect.grow(float(HintFocus.EVENT_PAD_PX))
	focus.focus(rect, true)
	focus.set_waiting(true)
	_step(focus, 2.4)
	var early: Rect2 = focus.ring_rect()
	var still: float = focus.pulse()
	_step(focus, 1.1)
	var grown: float = focus.ring_rect().size.x - rest.size.x
	TestFixtures.check(res, "focus: the box rests until 2.5 s of waiting, then breathes wider",
		early.is_equal_approx(rest) and is_zero_approx(still) and grown > 4.0,
		"ring at 2.4 s %s, rest %s, pulse %.2f, wider by %.2f" % [early, rest, still, grown])
	var low: float = 1.0
	var high: float = 0.0
	for _i: int in 40:
		_step(focus, 0.05)
		low = minf(low, focus.pulse())
		high = maxf(high, focus.pulse())
	TestFixtures.check(res, "focus: the breath returns to rest within each period", low < 0.05 and high > 0.9,
		"low %.2f high %.2f" % [low, high])
	focus.rearm()
	focus._process(HintFocus.EVENT_DURATION)
	var rearmed: bool = focus.ring_rect().is_equal_approx(rest) and is_zero_approx(focus.pulse())
	focus.set_waiting(false)
	_step(focus, 5.0)
	TestFixtures.check(res, "focus: rearm restores the rest box and no count runs while not waiting",
		rearmed and is_zero_approx(focus.pulse()) and focus.ring_rect().is_equal_approx(rest),
		"rearmed %s, pulse %.2f" % [rearmed, focus.pulse()])
	focus.set_waiting(true)
	_step(focus, 3.4)
	var breathing: float = focus.pulse()
	focus.calm()
	_step(focus, 0.2)
	_step(focus, 3.0)
	TestFixtures.check(res, "focus: calm stops the breath within 0.2 s", breathing > 0.0 and is_zero_approx(focus.pulse())
		and focus.ring_rect().is_equal_approx(rest), "before %.2f after %.2f" % [breathing, focus.pulse()])
	focus.follow(rect, &"hint", true)
	focus.rearm()
	focus.set_waiting(true)
	_step(focus, 5.0)
	TestFixtures.check(res, "focus: the hint style never breathes", is_zero_approx(focus.pulse()), "%.2f" % focus.pulse())
	view.queue_free()
	await TestFixtures.frames(host, 2)


static func _case_window_shade(res: Dictionary, host: Node) -> void:
	var view: SubViewport = _view(host)
	var focus: HintFocus = _focus_rig(view)
	await TestFixtures.frames(host, 2)
	var rect: Rect2 = Rect2(200, 150, 100, 60)
	var window: Rect2 = Rect2(120, 100, 300, 200)
	focus.focus(rect, true)
	focus.rearm()
	focus.set_window(window)
	focus.set_waiting(true)
	_step(focus, 1.0)
	var inside: float = focus.window_alpha()
	var outside: float = focus.dim_alpha()
	_step(focus, 6.0)
	var fading: float = focus.window_alpha()
	_step(focus, 10.0)
	var top: float = focus.window_alpha()
	focus.rearm()
	TestFixtures.check(res, "focus: the target window stays clear while the rest keeps the full dim",
		is_zero_approx(inside) and is_equal_approx(outside, HintFocus.EVENT_DIM_ALPHA), "in %.2f out %.2f" % [inside, outside])
	TestFixtures.check(res, "focus: after 6 s the window darkens toward 40% of the dim and rearm clears it",
		fading > 0.0 and fading < top and is_equal_approx(top, HintFocus.EVENT_DIM_ALPHA * 0.4)
		and is_zero_approx(focus.window_alpha()), "at 7 s %.2f, at 17 s %.2f, rearmed %.2f" % [fading, top,
				focus.window_alpha()])
	view.queue_free()
	await TestFixtures.frames(host, 2)


#Three rects give three boxes: each enters from its own rect, a move shifts only its own box, and the shade, the soft
#edge and the glow go around each box.
static func _case_rings(res: Dictionary, host: Node) -> void:
	var view: SubViewport = _view(host)
	view.size = RINGS_VIEW
	var focus: HintFocus = _focus_rig(view)
	focus.size = Vector2(RINGS_VIEW)
	var stroke: StyleBoxFlat = GuiStyle.flat(GuiColors.CLEAR, MercdaveLayer.OUTLINE_PX, GuiColors.AMBER)
	focus.outline.add_theme_stylebox_override(&"panel", stroke)
	await TestFixtures.frames(host, 2)
	var a: Rect2 = Rect2(200, 200, 100, 40)
	var m: Rect2 = Rect2(400, 300, 100, 40)
	var b: Rect2 = Rect2(600, 400, 100, 40)
	var merged: Rect2 = a.merge(m).merge(b)
	TestFixtures.check(res, "rings: the focus holds the three rects with room for the soft edge",
		focus.get_global_rect().encloses(Rect2(100, 150, 700, 350)) and merged.is_equal_approx(Rect2(200, 200, 500, 240)),
		"focus %s merged %s" % [focus.get_global_rect(), merged])
	focus.focus(merged, true, [a, m, b] as Array[Rect2])
	var start: Array[Rect2] = focus.ring_rects()
	var strokes: int = 0
	for child: Node in focus.get_children():
		var panel: Panel = child as Panel
		strokes += int(panel != null and panel.visible and panel.get_theme_stylebox(&"panel") == stroke)
	TestFixtures.check(res, "rings: each box enters from 2.6 times its own rect with the stroke of the outline",
		_near(start, [Rect2(114, 162, 272, 116), Rect2(314, 262, 272, 116), Rect2(514, 362, 272, 116)]) and strokes == 3,
		"boxes %s strokes %d" % [start, strokes])
	focus._process(0.225)
	var mid: Array[Rect2] = [Rect2(184, 190, 132, 60), Rect2(384, 290, 132, 60), Rect2(584, 390, 132, 60)]
	var half: Array[Rect2] = focus.ring_rects()
	TestFixtures.check(res, "rings: the boxes ease in together", absf(focus.level - 0.875) < EPS and _near(half, mid),
		"level %.3f boxes %s" % [focus.level, half])
	focus.move(merged, [a, Rect2(410, 300, 100, 40), b] as Array[Rect2])
	var moved: Array[Rect2] = focus.ring_rects()
	TestFixtures.check(res, "rings: a move of one rect inside an equal merged rect shifts its box only",
		absf(focus.level - 0.875) < EPS and _near(moved, [mid[0], Rect2(394, 290, 132, 60), mid[2]]),
		"level %.3f boxes %s" % [focus.level, moved])
	focus._process(0.225)
	var rest: Array[Rect2] = focus.ring_rects()
	var between: Vector2 = Vector2(350, 320)
	var lit: bool = false
	for box: Rect2 in rest:
		lit = lit or box.has_point(between)
	TestFixtures.check(res, "rings: the boxes rest on their rects and the merged ring holds them",
		is_equal_approx(focus.level, 1.0) and not lit
		and _near(rest, [Rect2(194, 194, 112, 52), Rect2(404, 294, 112, 52), Rect2(594, 394, 112, 52)])
		and _near([focus.ring_rect()], [Rect2(194, 194, 512, 252)]),
		"level %.3f boxes %s ring %s" % [focus.level, rest, focus.ring_rect()])
	var soft: Array[Rect2] = [Rect2(172, 172, 156, 96), Rect2(382, 272, 156, 96), Rect2(572, 372, 156, 96)]
	var meets: int = 0
	var area: float = 0.0
	var holding: int = 0
	for part: Rect2 in focus.shade_rects():
		area += part.get_area()
		holding += int(part.has_point(between))
		for hole: Rect2 in soft:
			meets += int(part.intersects(hole))
	var want: float = float(RINGS_VIEW.x * RINGS_VIEW.y) - 3.0 * 156.0 * 96.0
	TestFixtures.check(res, "rings: the shade leaves each box and its soft edge clear and covers the gaps between them",
		is_equal_approx(focus.soft_width(), HintFocus.EVENT_SOFT_PX) and meets == 0 and absf(area - want) < 1.0
		and holding == 1, "soft %.1f meets %d area %.0f of %.0f between %d" % [focus.soft_width(), meets, area, want,
			holding])
	focus.set_waiting(true)
	_step(focus, 4.0)
	for _i: int in 40:
		if focus.pulse() > 0.0:
			break
		_step(focus, 0.05)
	TestFixtures.check(res, "rings: every box glows while the focus breathes",
		focus.pulse() > 0.0 and focus.glow_rects().size() == 3 * HintHalo.ALPHAS.size(),
		"pulse %.2f glow %d" % [focus.pulse(), focus.glow_rects().size()])
	_case_close_rings(res, focus)
	view.queue_free()
	await TestFixtures.frames(host, 2)


#Two rects 4 px apart: the boxes meet on one shared stroke, and no soft edge or glow ring of one box reaches into the
#other, also while the boxes breathe.
static func _case_close_rings(res: Dictionary, focus: HintFocus) -> void:
	var top: Rect2 = Rect2(200, 100, 200, 56)
	var low: Rect2 = Rect2(200, 160, 200, 56)
	focus.focus(top.merge(low), true, [top, low] as Array[Rect2])
	focus.rearm()
	focus._process(HintFocus.EVENT_DURATION)
	var boxes: Array[Rect2] = focus.ring_rects()
	TestFixtures.check(res, "rings: two rects 4 px apart share one stroke in the gap between them",
		_near(boxes, [Rect2(194, 94, 212, 66), Rect2(194, 156, 212, 66)]), "boxes %s" % [boxes])
	var shift: Vector2 = focus.global_position
	var inside: Array[Rect2] = []
	for box: Rect2 in boxes:
		inside.append(Rect2(box.position - shift, box.size).grow(-0.5))
	var bands: Array[PackedVector2Array] = focus.fade_bands()
	var faded: int = 0
	for band: PackedVector2Array in bands:
		var reach: Rect2 = Rect2(band[0], Vector2.ZERO).expand(band[1]).expand(band[2]).expand(band[3])
		for hole: Rect2 in inside:
			faded += int(hole.intersects(reach))
	TestFixtures.check(res, "rings: the soft edge of a box leaves the box beside it lit",
		bands.size() == 6 and faded == 0, "bands %d over a box %d" % [bands.size(), faded])
	focus.set_waiting(true)
	_step(focus, 4.0)
	for _i: int in 40:
		if focus.pulse() > 0.5:
			break
		_step(focus, 0.05)
	var glowing: int = 0
	var crossed: int = 0
	inside.clear()
	for box: Rect2 in focus.ring_rects():
		inside.append(Rect2(box.position - shift, box.size).grow(-0.5))
	for i: int in HintHalo.ALPHAS.size():
		for part: Rect2 in focus.glow_parts(i):
			glowing += 1
			for hole: Rect2 in inside:
				crossed += int(hole.intersects(part))
	var breathing: Array[Rect2] = focus.ring_rects()
	var shared: bool = breathing.size() == 2 and is_equal_approx(breathing[0].end.y - breathing[1].position.y,
		float(MercdaveLayer.OUTLINE_PX))
	TestFixtures.check(res, "rings: while the boxes breathe they keep one stroke and no glow ring crosses the other box",
		focus.pulse() > 0.5 and shared and glowing > 0 and crossed == 0,
		"pulse %.2f boxes %s glow parts %d crossing %d" % [focus.pulse(), breathing, glowing, crossed])


static func _near(got: Array, want: Array) -> bool:
	if got.size() != want.size():
		return false
	for i: int in got.size():
		if not rect_near(got[i], want[i], 0.5):
			return false
	return true


static func rect_near(got: Rect2, want: Rect2, slack: float) -> bool:
	var gap: Vector2 = (got.position - want.position).abs().max((got.size - want.size).abs())
	return gap.x <= slack and gap.y <= slack


static func _step(focus: HintFocus, seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		focus._process(minf(left, 0.05))
		left -= 0.05


static func _view(host: Node) -> SubViewport:
	var view: SubViewport = SubViewport.new()
	view.size = VIEW_SIZE
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(view)
	return view


static func _focus_rig(view: SubViewport) -> HintFocus:
	var focus: HintFocus = HintFocus.new()
	focus.name = "Focus"
	focus.size = Vector2(VIEW_SIZE)
	focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outline: Panel = Panel.new()
	outline.name = "Outline"
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus.add_child(outline)
	view.add_child(focus)
	return focus


#At scale above 1 the view is that many window pixels per canvas pixel, as a stretched game window is.
static func _shield_rig(host: Node, scale: int = 1) -> ShieldRig:
	var rig: ShieldRig = ShieldRig.new()
	rig.view = _view(host)
	if scale > 1:
		rig.view.size = VIEW_SIZE * scale
		rig.view.size_2d_override = VIEW_SIZE
		rig.view.size_2d_override_stretch = true
	var root: Control = Control.new()
	root.size = Vector2(VIEW_SIZE)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rig.out = _probe(root, "Out", OUT_AT, rig.seen, false)
	rig.in_a = _probe(root, "InA", A_AT, rig.seen, false)
	rig.in_a_off = _probe(root, "InAOff", A_OFF_AT, rig.seen, true)
	rig.in_b = _probe(root, "InB", B_AT, rig.seen, false)
	rig.off = _probe(root, "Off", OFF_AT, rig.seen, true)
	rig.shield = HintShield.new()
	rig.shield.name = "Shield"
	rig.shield.size = Vector2(VIEW_SIZE)
	root.add_child(rig.shield)
	rig.card = Panel.new()
	rig.card.name = "Card"
	rig.card.position = CARD_RECT.position
	rig.card.size = CARD_RECT.size
	root.add_child(rig.card)
	rig.view.add_child(root)
	await TestFixtures.frames(host, 2)
	return rig


static func _shake_rig(host: Node) -> ShakeRig:
	var rig: ShakeRig = ShakeRig.new()
	rig.view = _view(host)
	var root: Node = Node.new()
	rig.ctl = Control.new()
	rig.ctl.name = "Ctl"
	rig.ctl.position = SHAKE_CTL_AT
	rig.spr = Node2D.new()
	rig.spr.name = "Spr"
	rig.spr.position = SHAKE_SPR_AT
	rig.plain = Node.new()
	rig.plain.name = "Plain"
	rig.shake = ScreenShake.new()
	rig.shake.name = "Shake"
	var paths: Array[NodePath] = [^"../Ctl", ^"../Spr", ^"../Plain"]
	rig.shake.targets = paths
	root.add_child(rig.ctl)
	root.add_child(rig.spr)
	root.add_child(rig.plain)
	root.add_child(rig.shake)
	rig.view.add_child(root)
	await TestFixtures.frames(host, 2)
	return rig


static func _probe(parent: Control, label: String, at: Vector2, seen: Dictionary, off: bool) -> Button:
	var button: Button = Button.new()
	button.name = label
	button.position = at
	button.size = PROBE_SIZE
	button.disabled = off
	button.gui_input.connect(func(event: InputEvent) -> void: EventShieldTests._tally(seen, label, event))
	button.pressed.connect(func() -> void: EventShieldTests._bump(seen, label + ".pressed"))
	button.mouse_entered.connect(func() -> void: EventShieldTests._bump(seen, label + ".entered"))
	parent.add_child(button)
	return button


static func _tally(seen: Dictionary, label: String, event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var wheel: bool = click.button_index >= MOUSE_BUTTON_WHEEL_UP and click.button_index <= MOUSE_BUTTON_WHEEL_RIGHT
	_bump(seen, "%s.%s" % [label, "wheel" if wheel else "press"])


static func _bump(seen: Dictionary, key: String) -> void:
	seen[key] = int(seen.get(key, 0)) + 1


static func _arm(rig: ShieldRig, heard: SoundTests.PlayLog, event_mode: bool) -> void:
	Mercdave.reset_for_tests()
	Mercdave.card_open = true
	rig.shield.event_mode = event_mode
	var holes: Array[Rect2] = [HOLE_A, HOLE_B, CARD_RECT]
	rig.shield.set_holes(holes)
	rig.seen.clear()
	heard.clear()


static func _rejects(heard: SoundTests.PlayLog) -> int:
	return heard.hits(UiSfx.config.reject)


static func _mid(control: Control) -> Vector2:
	return control.position + control.size / 2.0


static func _send(view: SubViewport, at: Vector2, button: MouseButton, down: bool) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = button
	click.pressed = down
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	click.position = at
	click.global_position = at
	view.push_input(click, true)


#A left press and release at a window pixel, which the view maps to its canvas through its own stretch.
static func _send_window(view: SubViewport, at: Vector2) -> void:
	for down: bool in [true, false]:
		var click: InputEventMouseButton = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = at
		click.global_position = at
		view.push_input(click, false)


static func _tap(view: SubViewport, at: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_send(view, at, button, true)
	_send(view, at, button, false)


#The control under canvas point after a pointer move pushed through the host viewport.
static func hover(host: Node, point: Vector2) -> Control:
	var vp: Viewport = host.get_viewport()
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = vp.get_final_transform() * point
	move.global_position = move.position
	vp.push_input(move)
	await host.get_tree().process_frame
	return vp.gui_get_hovered_control()


#A left press and release pushed through the host viewport at canvas point, after a pointer move there.
static func press_at(host: Node, point: Vector2) -> void:
	await hover(host, point)
	var vp: Viewport = host.get_viewport()
	for down: bool in [true, false]:
		vp.push_input(left_button(vp.get_final_transform() * point, down))
		await host.get_tree().process_frame


#A left button event at window position, held down or let go.
static func left_button(at: Vector2, down: bool) -> InputEventMouseButton:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	if down:
		click.button_mask = MOUSE_BUTTON_MASK_LEFT
	click.position = at
	click.global_position = at
	return click


#A held left drag pushed through the host viewport: a press at the first canvas point, a move with the button held to
#each next point and a release at the last, one frame after each event.
static func drag_at(host: Node, points: Array[Vector2]) -> void:
	await hover(host, points[0])
	var vp: Viewport = host.get_viewport()
	var from: Vector2 = vp.get_final_transform() * points[0]
	vp.push_input(left_button(from, true))
	await host.get_tree().process_frame
	for i: int in range(1, points.size()):
		var move: InputEventMouseMotion = InputEventMouseMotion.new()
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.position = vp.get_final_transform() * points[i]
		move.global_position = move.position
		move.relative = move.position - from
		from = move.position
		vp.push_input(move)
		await host.get_tree().process_frame
	vp.push_input(left_button(from, false))
	await host.get_tree().process_frame


static func _move(host: Node, view: SubViewport, at: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	view.push_input(motion, true)
	await TestFixtures.frames(host, 2)


static func _wait(host: Node, seconds: float) -> void:
	await host.get_tree().create_timer(seconds).timeout


static func _run_for(host: Node, seconds: float, each: Callable) -> void:
	var end_ms: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end_ms:
		await host.get_tree().process_frame
		each.call()


static func _track(rig: ShakeRig, peaks: Array[float], ctl_start: Vector2, spr_start: Vector2) -> void:
	peaks[0] = maxf(peaks[0], rig.ctl.position.distance_to(ctl_start))
	peaks[1] = maxf(peaks[1], rig.spr.position.distance_to(spr_start))


static func _corners(rect: Rect2) -> Array[Vector2]:
	return [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]


static func _bands_ok(bands: Array[PackedVector2Array], hole: Rect2, soft: float) -> bool:
	if bands.size() != 4:
		return false
	var inner: Array[Vector2] = _corners(hole)
	var outer: Array[Vector2] = _corners(hole.grow(soft))
	for band: PackedVector2Array in bands:
		if band.size() != 4:
			return false
		if not (outer.has(band[0]) and outer.has(band[1]) and inner.has(band[2]) and inner.has(band[3])):
			return false
	return true
