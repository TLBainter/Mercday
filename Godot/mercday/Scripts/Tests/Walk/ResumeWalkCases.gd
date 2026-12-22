extends RefCounted

#Save and resume of the onboarding by chapter label: a donor walk saves a slot at each chapter label and once after the
#finish, then one leg per slot loads it and walks with real input to the next chapter. The scold lines ride on that
#lineage: one leg leaves ob_53a unpressed, a later leg ob_63a, and the miss count travels through the relay saves.

const WalkCases := preload("res://Scripts/Tests/Walk/WalkCases.gd")
const WalkSlots := preload("res://Scripts/Tests/Walk/WalkSlots.gd")
const DONOR_PATH: Dictionary = {&"ob_04": ["No"], &"ob_59om": ["Send Them"], &"ob_59ol": ["Proceed Anyway"]}
const CHAPTERS: Array[StringName] = [&"ch_intro", &"ch_name", &"ch_tour", &"ch_pick", &"ch_loan", &"ch_build", &"ch_hire",
	&"ch_contract", &"ch_return", &"ch_end"]
const CLOSED_WAIT_MS: int = 3000
const SCOLD_ROW: StringName = &"ob_53a"
const RANT_ROW: StringName = &"ob_63a"
const NO_RELAY: String = "SKIPPED_NO_RELAY"


static func run(host: Node, opts: Dictionary = {}) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var given: Dictionary = WalkCases.options() if opts.is_empty() else opts
	if not await WalkCases.apply_mode(res, host, given):
		return TestFixtures.summarize(res, "ONBOARDING RESUME WALK")
	given["shots"] = ""
	var shell: CanvasItem = WalkCases.hide_host(host)
	var slots: WalkSlots = WalkSlots.new()
	slots.open()
	await _donor(res, host, given, slots)
	for i: int in CHAPTERS.size() - 1:
		await _leg(res, host, given, slots, i)
	await _case_end(res, host, given, slots)
	await _case_done(res, host, slots)
	slots.close()
	if shell != null:
		shell.visible = true
	Onboarding.end()
	return TestFixtures.summarize(res, "ONBOARDING RESUME WALK")


#A new game walked to the finish under SEED_A, saving at each chapter label and once after the flow is freed.
static func _donor(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "resume donor"
	var ran: Dictionary = {}
	var route: WalkCases.Route = WalkCases.Route.new()
	route.setup = func(driver: WalkDriver) -> void: driver.on_label = slots.donor_hooks(ran, CHAPTERS)
	route.at_end = func(res_end: Dictionary, driver: WalkDriver) -> void:
		slots.note(driver)
		await slots.wait_freed(res_end, driver, tag)
		await slots.save(driver, WalkSlots.DONE)
		print("WALK SAVE longest frame %d ms" % slots.longest_save_ms)
		ran["save done"] = true
	await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, DONOR_PATH, tag, [], [], {}, route)
	var saved: Array[StringName] = CHAPTERS.duplicate()
	saved.append(WalkSlots.DONE)
	slots.check_saves(res, tag, saved)
	WalkCases.check_hooks(res, tag, ran, ["save done"])


#Whether the leg from chapter i loads the relay slot the leg before it saved.
static func _relayed_in(i: int) -> bool:
	return CHAPTERS[i] in [&"ch_hire", &"ch_contract", &"ch_return"]


#Whether the leg from chapter i saves a relay slot at its stop.
static func _relays_out(i: int) -> bool:
	return CHAPTERS[i] in [&"ch_build", &"ch_hire", &"ch_contract"]


#The leg from chapter i: loads its slot and walks with real input to the next chapter label.
static func _leg(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots, i: int) -> void:
	var label: StringName = CHAPTERS[i]
	var next: StringName = CHAPTERS[i + 1]
	var tag: String = "resume %s" % label
	var ran: Dictionary = {}
	var loaded: String = slots.relay(label) if _relayed_in(i) else ""
	var missed: bool = _relayed_in(i) and loaded == ""
	if loaded == "":
		loaded = slots.slot(label)
	var seen: Dictionary = {"misses": -1}
	var route: WalkCases.Route = WalkCases.Route.new()
	route.slot = loaded
	route.stops = [next]
	route.opened = slots.open_checks.bind(label, loaded, tag, ran)
	route.setup = func(driver: WalkDriver) -> void:
		if label == &"ch_build":
			driver.unpressed = [SCOLD_ROW]
		elif label == &"ch_return":
			driver.unpressed = [RANT_ROW]
		ran["setup"] = true
	route.at_end = func(_res: Dictionary, driver: WalkDriver) -> void:
		seen["misses"] = driver.runner._misses if driver.runner != null else -1
		if _relays_out(i):
			await slots.save(driver, next, true)
		ran["at_end"] = true
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, DONOR_PATH, tag, [], [], {},
		route)
	var earlier: Array[StringName] = []
	for label_seen: StringName in driver.labels:
		if CHAPTERS.find(label_seen) >= 0 and CHAPTERS.find(label_seen) < i:
			earlier.append(label_seen)
	TestFixtures.check(res, "%s: no earlier chapter label is reached" % tag, earlier.is_empty(), str(earlier))
	if _relays_out(i):
		var relayed: Array[StringName] = [next]
		slots.check_saves(res, tag, relayed, true)
	if label == &"ch_build":
		_check_scold(res, tag, driver, int(seen["misses"]), "")
	elif label == &"ch_return":
		_check_rant(res, tag, driver, int(seen["misses"]), NO_RELAY if missed else "")
	elif _relayed_in(i):
		TestFixtures.check(res, "%s: the leg loads the relay slot of %s" % [tag, label], not missed,
			NO_RELAY if missed else "")
	WalkCases.check_hooks(res, tag, ran, ["opened", "setup", "at_end"])


#ob_53a left unpressed: the scold label, ob_53x, then ob_53, with one miss.
static func _check_scold(res: Dictionary, tag: String, driver: WalkDriver, misses: int, skipped: String) -> void:
	var at: int = driver.shown.find(&"ob_53x")
	TestFixtures.check(res, "%s: ob_53a unpressed reaches label scold53 and row ob_53x, then ob_53" % tag,
		skipped == "" and driver.labels.has(&"scold53") and at >= 0 and driver.shown.find(&"ob_53", at) > at,
		"%s %s | %s" % [skipped, driver.labels, driver.shown])
	TestFixtures.check(res, "%s: the runner counts one miss" % tag, skipped == "" and misses == 1,
		"%s misses %d" % [skipped, misses])


#ob_63a left unpressed after the relayed miss: the rant label, ob_rant01 to ob_rant11 in order, then ob_63b, with two
#misses.
static func _check_rant(res: Dictionary, tag: String, driver: WalkDriver, misses: int, skipped: String) -> void:
	var rant: Array[StringName] = []
	for n: int in range(1, 12):
		rant.append(StringName("ob_rant%02d" % n))
	rant.append(&"ob_63b")
	var from: int = driver.shown.find(rant[0])
	var run_of: Array[StringName] = []
	if from >= 0:
		run_of = driver.shown.slice(from, from + rant.size())
	TestFixtures.check(res, "%s: ob_63a unpressed reaches label rant and rows ob_rant01 to ob_rant11, then ob_63b" % tag,
		skipped == "" and driver.labels.has(&"rant") and run_of == rant,
		"%s %s | %s" % [skipped, driver.labels, run_of])
	TestFixtures.check(res, "%s: the runner counts two misses" % tag, skipped == "" and misses == 2,
		"%s misses %d" % [skipped, misses])


#The slot saved at ch_end resumes there and the walk runs to the finish, which frees the flow.
static func _case_end(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var label: StringName = CHAPTERS.back()
	var tag: String = "resume %s" % label
	var ran: Dictionary = {}
	var seen: Dictionary = {"active": true}
	var route: WalkCases.Route = WalkCases.Route.new()
	route.slot = slots.slot(label)
	route.opened = slots.open_checks.bind(label, route.slot, tag, ran)
	route.at_end = func(res_end: Dictionary, driver: WalkDriver) -> void:
		await slots.wait_freed(res_end, driver, tag)
		seen["active"] = Onboarding.active()
		ran["at_end"] = true
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, DONOR_PATH, tag, [], [], {},
		route)
	TestFixtures.check(res, "%s: label end is reached and the onboarding is inactive" % tag,
		driver.labels.has(&"end") and not bool(seen["active"]), "%s active %s" % [driver.labels, seen["active"]])
	WalkCases.check_hooks(res, tag, ran, ["opened", "at_end"])


#The slot saved after the finish opens a game with no flow, the onboarding closed and no Mercdave card.
static func _case_done(res: Dictionary, host: Node, slots: WalkSlots) -> void:
	var tag: String = "resume done"
	var loaded: String = slots.slot(WalkSlots.DONE)
	print("WALK %s slot %s" % [tag, loaded])
	var hud: GameHUD = WalkCases.boot(host, WalkCases.SEED_A, loaded)
	await TestFixtures.frames(host, WalkCases.BOOT_FRAMES)
	var card: bool = false
	var end: int = Time.get_ticks_msec() + CLOSED_WAIT_MS
	while Time.get_ticks_msec() < end:
		card = card or Mercdave.card_open
		await host.get_tree().process_frame
	TestFixtures.check(res, "%s: the load of slot %s opens with no flow and the onboarding closed" % [tag, loaded],
		loaded != "" and hud._flow == null and not Onboarding.active(), "flow %s active %s" % [hud._flow,
			Onboarding.active()])
	TestFixtures.check(res, "%s: no Mercdave card shows in %d ms" % [tag, CLOSED_WAIT_MS], not card, "")
	await WalkCases.drop(res, host, hud)
