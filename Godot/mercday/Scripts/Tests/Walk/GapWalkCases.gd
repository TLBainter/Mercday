extends RefCounted

#The onboarding branches the full walk passes by: every No answer and each fx fail jump, played by pointer and key input
#from a slot a donor walk saved at the chapter label, each stopped at the node that proves its branch. A fail no input
#reaches is forced by wrapping the until of its row, which then holds once on that one node.

const WalkCases := preload("res://Scripts/Tests/Walk/WalkCases.gd")
const WalkSlots := preload("res://Scripts/Tests/Walk/WalkSlots.gd")
const ResumeWalkCases := preload("res://Scripts/Tests/Walk/ResumeWalkCases.gd")
const DONOR_CHAPTERS: Array[StringName] = [&"ch_intro", &"ch_name", &"ch_tour", &"ch_pick", &"ch_loan", &"ch_build",
	&"ch_hire", &"ch_contract"]
const NAMES: Array[String] = ["Iron Wolves", "Ash Banner"]
const SECOND_CELLS: Array[Vector2i] = [Vector2i(20, 20), Vector2i(21, 20), Vector2i(22, 21)]
const BAD_SITE: String = "99_99"
const ODDS_LABELS: Array[StringName] = [&"oddsgood", &"oddsmid", &"oddslow"]
const RECAP_SEED: int = WalkCases.SEED_A
#The first row of ch_contract, where the donor stops so that the row of its last chapter is known.
const CONTRACT_ROW: StringName = &"ob_56"


static func run(host: Node, opts: Dictionary = {}) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var given: Dictionary = WalkCases.options() if opts.is_empty() else opts
	if not await WalkCases.apply_mode(res, host, given):
		return TestFixtures.summarize(res, "ONBOARDING GAP WALK")
	given["shots"] = ""
	var shell: CanvasItem = WalkCases.hide_host(host)
	var slots: WalkSlots = WalkSlots.new()
	slots.open()
	await _donor(res, host, given, slots)
	await _case_no_mode(res, host, given)
	await _case_rename(res, host, given, slots)
	await _case_repaint(res, host, given, slots)
	await _case_repick(res, host, given, slots)
	await _case_team_remove(res, host, given, slots)
	await _case_recap_cancel(res, host, given, slots)
	await _case_build_fail(res, host, given, slots)
	await _case_odds_fail(res, host, given, slots)
	await _case_first_sent_fail(res, host, given, slots)
	await _case_second_team_fail(res, host, given, slots)
	await _case_both_sent_fail(res, host, given, slots)
	slots.close()
	if shell != null:
		shell.visible = true
	Onboarding.end()
	return TestFixtures.summarize(res, "ONBOARDING GAP WALK")


static func _path(own: Dictionary = {}) -> Dictionary:
	var out: Dictionary = ResumeWalkCases.DONOR_PATH.duplicate()
	out.merge(own, true)
	return out


static func _route(slots: WalkSlots, label: StringName, stops: Array[StringName], tag: String,
		ran: Dictionary) -> WalkCases.Route:
	var route: WalkCases.Route = WalkCases.Route.new()
	route.slot = slots.slot(label)
	route.stops = stops
	route.opened = slots.open_checks.bind(label, route.slot, tag, ran)
	return route


#A new game walked to the first row of ch_contract under SEED_A with the full mode answers, saving a slot at each chapter label.
static func _donor(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "gap donor"
	var ran: Dictionary = {}
	var route: WalkCases.Route = WalkCases.Route.new()
	route.stops = [CONTRACT_ROW]
	route.setup = func(driver: WalkDriver) -> void: driver.on_label = slots.donor_hooks(ran, DONOR_CHAPTERS)
	route.at_end = func(_res: Dictionary, driver: WalkDriver) -> void:
		slots.note(driver)
		print("WALK SAVE longest frame %d ms" % slots.longest_save_ms)
	await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, _path(), tag, [], [], {}, route)
	slots.check_saves(res, tag, DONOR_CHAPTERS)


#ob_04 Yes then ob_04y No plays the full mode from a new game.
static func _case_no_mode(res: Dictionary, host: Node, opts: Dictionary) -> void:
	var tag: String = "no to skip"
	var seen: Dictionary = {"mode": ""}
	var route: WalkCases.Route = WalkCases.Route.new()
	route.stops = [&"ob_05", &"ch_build"]
	route.at_end = func(_res: Dictionary, driver: WalkDriver) -> void:
		seen["mode"] = driver.flow.mode() if is_instance_valid(driver.flow) else ""
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A,
		_path({&"ob_04": ["Yes"], &"ob_04y": ["No"]}), tag, [], [], {}, route)
	var played: int = driver.labels.find(&"played")
	TestFixtures.check(res, "%s: ob_04y and ob_04n show and ob_04yy does not" % tag, driver.shown.has(&"ob_04y")
		and driver.shown.has(&"ob_04n") and not driver.shown.has(&"ob_04yy"), str(driver.shown))
	TestFixtures.check(res, "%s: label played comes before fresh and skipyes is never reached" % tag, played >= 0
		and driver.labels.find(&"fresh") > played and not driver.labels.has(&"skipyes"), str(driver.labels))
	TestFixtures.check(res, "%s: ob_04y is asked once and the runner plays mode onb" % tag,
		driver.asked(&"ob_04y") == 1 and seen["mode"] == "onb", "asked %d mode '%s'" % [driver.asked(&"ob_04y"),
			seen["mode"]])


#ob_06 No goes back to the name entry, which opens on the first name; the second name is kept.
static func _case_rename(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "rename"
	var ran: Dictionary = {}
	var seen: Dictionary = {"name": ""}
	var visits: Array[int] = [0]
	var route: WalkCases.Route = _route(slots, &"ch_name", [&"ob_07"], tag, ran)
	route.at_end = func(_res: Dictionary, _driver: WalkDriver) -> void:
		seen["name"] = GuildIdentity.guild_name
		ran["at_end"] = true
	var hooks: Dictionary = {&"ob_05": func(driver: WalkDriver) -> void:
		driver.guild_name = NAMES[mini(visits[0], NAMES.size() - 1)]
		visits[0] += 1
		ran["before ob_05"] = true}
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A,
		_path({&"ob_06": ["No", "Yes"]}), tag, [], [], hooks, route)
	TestFixtures.check(res, "%s: ob_05 shows twice under label ch_name twice" % tag, driver.shown.count(&"ob_05") == 2
		and driver.labels.count(&"ch_name") == 2, "%s | %s" % [driver.shown, driver.labels])
	TestFixtures.check(res, "%s: ob_06 is asked twice and the name typed twice" % tag, driver.asked(&"ob_06") == 2
		and _steps(driver, "type") == 2, "asked %d typed %d" % [driver.asked(&"ob_06"), _steps(driver, "type")])
	var second: String = driver.prefill[1] if driver.prefill.size() > 1 else "<none>"
	TestFixtures.check(res, "%s: the entry reopens on '%s' and the guild takes '%s'" % [tag, NAMES[0], NAMES[1]],
		second == NAMES[0] and seen["name"] == NAMES[1], "prefill '%s' guild '%s'" % [second, seen["name"]])
	WalkCases.check_hooks(res, tag, ran, ["opened", "before ob_05", "at_end"])


#ob_08 No opens the painter on the stored logo; a second cell set is painted over it.
static func _case_repaint(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "repaint"
	var ran: Dictionary = {}
	var logos: Array[Array] = []
	var route: WalkCases.Route = _route(slots, &"ch_name", [&"ob_09"], tag, ran)
	route.setup = func(driver: WalkDriver) -> void: driver.cells = [WalkDriver.CELLS, SECOND_CELLS]
	var hooks: Dictionary = {&"ob_08": func(_driver: WalkDriver) -> void:
		logos.append([_holds(WalkDriver.CELLS), _holds(SECOND_CELLS)])
		ran["before ob_08"] = true}
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A,
		_path({&"ob_08": ["No", "Yes"]}), tag, [], [], hooks, route)
	TestFixtures.check(res, "%s: ob_07 shows twice, label logo twice and logook once" % tag,
		driver.shown.count(&"ob_07") == 2 and driver.labels.count(&"logo") == 2 and driver.labels.count(&"logook") == 1,
		"%s | %s" % [driver.shown, driver.labels])
	TestFixtures.check(res, "%s: ob_08 is asked twice, six cells painted and two logos confirmed" % tag,
		driver.asked(&"ob_08") == 2 and _steps(driver, "paint") == 6 and _steps(driver, "logo") == 2,
		"asked %d paint %d logo %d" % [driver.asked(&"ob_08"), _steps(driver, "paint"), _steps(driver, "logo")])
	TestFixtures.check(res, "%s: the logo holds the first cells after visit one and all six after visit two" % tag,
		logos == [[true, false], [true, true]], str(logos))
	WalkCases.check_hooks(res, tag, ran, ["opened", "before ob_08"])


#Whether every cell of list holds the swatch in the stored logo.
static func _holds(list: Array[Vector2i]) -> bool:
	for cell: Vector2i in list:
		var at: int = cell.y * LogoPainter.SIDE + cell.x
		if at >= GuildIdentity.logo.size() or GuildIdentity.logo[at] != WalkDriver.SWATCH:
			return false
	return true


#ob_27 No and ob_25 Yes pick a second site, ob_27 No and ob_25 No pick another nation and its site.
static func _case_repick(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "repick"
	var ran: Dictionary = {}
	var seen: Dictionary = {"nation": -1, "site": "", "left": []}
	var route: WalkCases.Route = _route(slots, &"ch_pick", [&"ch_loan", &"ch_build"], tag, ran)
	route.setup = func(driver: WalkDriver) -> void: driver.nations = [WalkDriver.HOME_NATION, WalkDriver.OTHER_NATION]
	route.at_end = func(_res: Dictionary, driver: WalkDriver) -> void:
		var flow: OnboardingFlow = driver.flow if is_instance_valid(driver.flow) else null
		seen["nation"] = flow.nation if flow != null else -1
		seen["site"] = flow.site_id if flow != null else ""
		var guild: GuildHud = flow.guild_hud() if flow != null else null
		var left: Array[String] = []
		for flag: BuildSiteFlag in (guild.flags() if guild != null else [] as Array[BuildSiteFlag]):
			if is_instance_valid(flag) and flag.site_id.begins_with("%d_" % WalkDriver.HOME_NATION):
				left.append(flag.site_id)
		seen["left"] = left
		ran["at_end"] = true
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A,
		_path({&"ob_27": ["No", "No", "Yes"], &"ob_25": ["Yes", "No"]}), tag, [], [], {}, route)
	TestFixtures.check(res, "%s: ob_25 twice, nationok twice, nationpick twice and site three times" % tag,
		driver.shown.count(&"ob_25") == 2 and driver.labels.count(&"nationok") == 2
		and driver.labels.count(&"nationpick") == 2 and driver.labels.count(&"site") == 3, str(driver.labels))
	TestFixtures.check(res, "%s: ob_27 asked three times, ob_25 twice, two nation picks and three site picks" % tag,
		driver.asked(&"ob_27") == 3 and driver.asked(&"ob_25") == 2 and _steps(driver, "nation") == 2
		and _steps(driver, "site") == 3, "asked %d %d nation %d site %d" % [driver.asked(&"ob_27"),
			driver.asked(&"ob_25"), _steps(driver, "nation"), _steps(driver, "site")])
	var other: int = driver.picked[1] if driver.picked.size() > 1 else WalkDriver.OTHER_NATION
	TestFixtures.check(res, "%s: the first pick is nation %d and the second another legal nation" % [tag,
		WalkDriver.HOME_NATION], not driver.picked.is_empty() and driver.picked[0] == WalkDriver.HOME_NATION
		and other != WalkDriver.HOME_NATION and GuildSites.legal_ids().has(other), str(driver.picked))
	TestFixtures.check(res, "%s: the flow holds the second nation and a site of it, no flag of the first is left" % tag,
		other >= 0 and seen["nation"] == other and String(seen["site"]).begins_with("%d_" % other)
		and not GuildSites.site(String(seen["site"])).is_empty() and (seen["left"] as Array).is_empty(), str(seen))
	WalkCases.check_hooks(res, tag, ran, ["opened", "at_end"])


#A slot remove press on ob_59t1 empties the team; fx team fails back to addmerc.
static func _case_team_remove(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "team remove"
	var ran: Dictionary = {}
	var seen: Dictionary = {"filled": -1}
	var visits: Dictionary = {&"ob_59t1": 0, &"ob_59a5": 0}
	var route: WalkCases.Route = _route(slots, &"ch_contract", [&"dispatchfirst"], tag, ran)
	var hooks: Dictionary = {
		&"ob_59t1": func(driver: WalkDriver) -> void:
			visits[&"ob_59t1"] += 1
			if visits[&"ob_59t1"] == 1:
				var window: DispatchWindow = driver.flow.dispatch_window()
				var remove: Button = _remove_button(window)
				if remove == null:
					driver.record("remove", WalkDriver._verdict(WalkDriver.DEAD, "no slot remove button shows"), 0)
				else:
					driver.record("remove", await driver.press_control(remove, func() -> bool:
						return is_instance_valid(window) and window.filled_count() == 0), 0)
			ran["before ob_59t1"] = true,
		&"ob_59a5": func(driver: WalkDriver) -> void:
			visits[&"ob_59a5"] += 1
			if visits[&"ob_59a5"] == 2:
				var window: DispatchWindow = driver.flow.dispatch_window()
				seen["filled"] = window.filled_count() if window != null else -1
			ran["before ob_59a5"] = true}
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, _path(), tag, [], [], hooks,
		route)
	var first: int = driver.labels.find(&"dispatchfirst")
	var head: Array[StringName] = driver.labels.slice(0, first if first >= 0 else driver.labels.size())
	TestFixtures.check(res, "%s: addmerc twice before dispatchfirst and ob_59a5 shows twice" % tag,
		head.count(&"addmerc") == 2 and driver.shown.count(&"ob_59a5") == 2, "%s | %s" % [driver.labels, driver.shown])
	TestFixtures.check(res, "%s: the team is empty when ob_59a5 shows again" % tag, seen["filled"] == 0, str(seen))
	WalkCases.check_hooks(res, tag, ran, ["opened", "before ob_59t1", "before ob_59a5"])


static func _remove_button(window: DispatchWindow) -> Button:
	if window == null:
		return null
	for i: int in window.slots:
		var slot: TeamSlot = window.slot_at(i)
		if slot != null and slot.remove_button.is_visible_in_tree():
			return slot.remove_button
	return null


#Cancel on the recap while ob_59og shows closes it; fx recap fails back to dispatchfirst.
static func _case_recap_cancel(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "recap cancel"
	var ran: Dictionary = {}
	var seen: Dictionary = {"sent": -1, "odds": 0, "asked": false}
	var visits: Dictionary = {&"ob_59og": 0, &"ob_59a6": 0}
	var route: WalkCases.Route = _route(slots, &"ch_contract", [&"ob_59a8"], tag, ran)
	var ask: Callable = func(_driver: WalkDriver) -> void:
		seen["asked"] = true
		ran["before ask"] = true
	var hooks: Dictionary = {
		&"ob_59og": func(driver: WalkDriver) -> void:
			visits[&"ob_59og"] += 1
			if visits[&"ob_59og"] == 1:
				var window: DispatchWindow = driver.flow.dispatch_window()
				var cancel: Control = window.confirm_dialog.button_row.get_child(0) as Control if window != null else null
				if cancel == null or window.recap_odds() < 0:
					driver.record("cancel", WalkDriver._verdict(WalkDriver.DEAD, "no recap shows on ob_59og"), 0)
				else:
					driver.record("cancel", await driver.press_control(cancel, func() -> bool:
						return is_instance_valid(window) and window.recap_odds() < 0), 0)
			ran["before ob_59og"] = true,
		&"ob_59a6": func(driver: WalkDriver) -> void:
			visits[&"ob_59a6"] += 1
			if visits[&"ob_59a6"] == 2:
				seen["sent"] = OnboardingFx.runs_sent()
				seen["odds"] = _recap(driver)
			ran["before ob_59a6"] = true,
		&"ob_59om": ask, &"ob_59ol": ask}
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, RECAP_SEED, _path(), tag, [], [], hooks, route)
	TestFixtures.check(res, "%s: the route shows ob_59og and no ask line" % tag, driver.shown.has(&"ob_59og")
		and not bool(seen["asked"]), str(driver.shown))
	var firsts: Array[int] = _indices(driver.labels, &"dispatchfirst")
	var between: int = driver.labels.slice(firsts[0], firsts[1]).count(&"sendit") if firsts.size() > 1 else -1
	TestFixtures.check(res, "%s: dispatchfirst twice with one sendit between" % tag, firsts.size() == 2
		and between == 1, str(driver.labels))
	TestFixtures.check(res, "%s: nothing is sent and no recap shows when ob_59a6 shows again" % tag,
		seen["sent"] == 0 and int(seen["odds"]) < 0, str(seen))
	WalkCases.check_hooks(res, tag, ran, ["opened", "before ob_59og", "before ob_59a6"])


static func _recap(driver: WalkDriver) -> int:
	var window: DispatchWindow = driver.flow.dispatch_window() if is_instance_valid(driver.flow) else null
	return window.recap_odds() if window != null and is_instance_valid(window) else -1


static func _indices(list: Array[StringName], item: StringName) -> Array[int]:
	var out: Array[int] = []
	for i: int in list.size():
		if list[i] == item:
			out.append(i)
	return out


#The entries of list from at on, none when at is negative.
static func _tail(list: Array[StringName], at: int) -> Array[StringName]:
	var out: Array[StringName] = []
	if at >= 0:
		out = list.slice(at)
	return out


static func _steps(driver: WalkDriver, action: String, node: String = "") -> int:
	var n: int = 0
	for row: Dictionary in driver.steps:
		if row["action"] == action and (node == "" or row["node"] == node):
			n += 1
	return n


#A site id the sites table does not know, set on ob_45 of a slot loaded at ch_build, fails fx startBuild back to the
#site pick (forced state).
static func _case_build_fail(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "build fail (forced state)"
	var ran: Dictionary = {}
	var seen: Dictionary = {"placing": true, "placed": true}
	var visits: Array[int] = [0]
	var route: WalkCases.Route = _route(slots, &"ch_build", [&"ob_26", &"ob_47"], tag, ran)
	route.at_end = func(_res: Dictionary, _driver: WalkDriver) -> void:
		seen["placed"] = GuildHallState.is_placed()
		ran["at_end"] = true
	var hooks: Dictionary = {&"ob_45": func(driver: WalkDriver) -> void:
		visits[0] += 1
		if visits[0] == 1:
			var guild: GuildHud = driver.flow.guild_hud()
			seen["placing"] = guild != null and guild.is_placing()
			driver.flow.site_id = BAD_SITE
		ran["before ob_45"] = true}
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, _path(), tag, [], [], hooks,
		route)
	TestFixtures.check(res, "%s: the HUD is not placing at ob_45 and site %s is unknown" % [tag, BAD_SITE],
		not bool(seen["placing"]) and GuildSites.site(BAD_SITE).is_empty(), str(seen))
	var at: int = driver.shown.find(&"ob_45")
	TestFixtures.check(res, "%s: the labels end ch_build, site and ob_26 follows ob_45 with no ob_47" % tag,
		driver.labels.slice(-2) == [&"ch_build", &"site"] and at >= 0 and driver.shown.find(&"ob_26") > at
		and not driver.shown.has(&"ob_47"), "%s | %s" % [driver.labels, driver.shown])
	TestFixtures.check(res, "%s: no hall is placed" % tag, not bool(seen["placed"]), "")
	WalkCases.check_hooks(res, tag, ran, ["opened", "before ob_45", "at_end"])


#Wraps the until name of runner so that on target it holds on its second call when its first gave false; restore
#puts the original back.
static func _force(runner: DialogueRunner, until: StringName, target: EventNode, restore: Array[Callable]) -> void:
	var original: Callable = runner._untils[until]
	var calls: Array[int] = [0]
	runner.register_until(until, func(node: EventNode) -> bool:
		if calls[0] >= 2 or node != target:
			return bool(original.call(node))
		calls[0] += 1
		if calls[0] == 1:
			var met: bool = bool(original.call(node))
			if met:
				calls[0] = 2
			return met
		return true)
	restore.append(func() -> void: runner.register_until(until, original))


#The pass-th node of the event script with id, null when there is none.
static func _nth(runner: DialogueRunner, id: StringName, nth: int) -> EventNode:
	var seen: int = 0
	for node: EventNode in runner._script.nodes:
		if node != null and node.id == id:
			seen += 1
			if seen == nth:
				return node
	return null


#A route at ch_contract whose setup forces the untils of rows (pass, id, until) and whose at_end restores them.
static func _forced_route(slots: WalkSlots, stops: Array[StringName], tag: String, rows: Array[Array],
		ran: Dictionary, seen: Dictionary) -> WalkCases.Route:
	var route: WalkCases.Route = _route(slots, &"ch_contract", stops, tag, ran)
	var restore: Array[Callable] = []
	route.setup = func(driver: WalkDriver) -> void:
		for row: Array in rows:
			var target: EventNode = _nth(driver.runner, row[1], row[0])
			if target != null:
				_force(driver.runner, row[2], target, restore)
		seen["forced"] = restore.size()
		ran["setup"] = true
	route.at_end = func(_res: Dictionary, driver: WalkDriver) -> void:
		for undo: Callable in restore:
			undo.call()
		seen["sent at stop"] = OnboardingFx.runs_sent()
		seen["filled at stop"] = _filled(driver)
		ran["at_end"] = true
	return route


static func _filled(driver: WalkDriver) -> int:
	var window: DispatchWindow = driver.flow.dispatch_window() if is_instance_valid(driver.flow) else null
	return window.filled_count() if window != null and is_instance_valid(window) else -1


#An on_label hook for the second occurrence of label that keeps runs sent, team size and recap odds in seen.
static func _second(label: StringName, ran: Dictionary, seen: Dictionary) -> Dictionary:
	return {label: {2: func(driver: WalkDriver) -> void:
		seen["sent"] = OnboardingFx.runs_sent()
		seen["filled"] = _filled(driver)
		seen["odds"] = _recap(driver)
		ran["label %s" % label] = true}}


#dispatch_btn held on the first ob_59a6 with nothing pressed: fx odds fails back to dispatchfirst (forced state).
static func _case_odds_fail(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "odds fail (forced state)"
	var ran: Dictionary = {}
	var seen: Dictionary = {"sent": -1, "odds": 0}
	var route: WalkCases.Route = _forced_route(slots, [&"sendit"], tag, [[1, &"ob_59a6", &"dispatch_btn"]], ran, seen)
	var setup: Callable = route.setup
	route.setup = func(driver: WalkDriver) -> void:
		driver.on_label = _second(&"dispatchfirst", ran, seen)
		await setup.call(driver)
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, _path(), tag, [], [], {},
		route)
	var firsts: Array[int] = _indices(driver.labels, &"dispatchfirst")
	var shown: Array[int] = _indices(driver.shown, &"ob_59a6")
	TestFixtures.check(res, "%s: one until is forced and dispatchfirst comes twice in a row" % tag,
		seen.get("forced", 0) == 1 and firsts.size() >= 2 and firsts[1] == firsts[0] + 1, str(driver.labels))
	TestFixtures.check(res, "%s: ob_59a6 shows twice in a row" % tag, shown.size() >= 2 and shown[1] == shown[0] + 1,
		str(driver.shown))
	TestFixtures.check(res, "%s: nothing is sent and no recap shows at the second dispatchfirst" % tag,
		seen["sent"] == 0 and int(seen["odds"]) < 0, str(seen))
	TestFixtures.check(res, "%s: no odds label comes between the two dispatchfirst" % tag, firsts.size() >= 2
		and not _any(driver.labels.slice(firsts[0], firsts[1] + 1), ODDS_LABELS), str(driver.labels))
	WalkCases.check_hooks(res, tag, ran, ["opened", "setup", "at_end", "label dispatchfirst"])


static func _any(list: Array[StringName], items: Array[StringName]) -> bool:
	for item: StringName in items:
		if list.has(item):
			return true
	return false


#dispatch_go on the first ob_59a7 and dispatch_ok on the first ob_59a8 held with nothing pressed: fx firstSent fails
#back to pickfirst, the travel lines show again and the real go and OK presses send the team (forced state).
static func _case_first_sent_fail(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "first sent fail (forced state)"
	var ran: Dictionary = {}
	var seen: Dictionary = {"sent": -1}
	var route: WalkCases.Route = _forced_route(slots, [&"ob_59r1"], tag,
		[[1, &"ob_59a7", &"dispatch_go"], [1, &"ob_59a8", &"dispatch_ok"]], ran, seen)
	var setup: Callable = route.setup
	route.setup = func(driver: WalkDriver) -> void:
		driver.on_label = _second(&"pickfirst", ran, seen)
		await setup.call(driver)
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, _path(), tag, [], [], {},
		route)
	var from: int = driver.shown.find(&"ob_59a7")
	var tail: Array[StringName] = _tail(driver.shown, from)
	var odds_line: StringName = tail[4] if tail.size() > 4 else &""
	TestFixtures.check(res, "%s: two untils are forced and the rows run a7, a8, t1, t2, odds, a7, a8, r1" % tag,
		seen.get("forced", 0) == 2 and tail == [&"ob_59a7", &"ob_59a8", &"ob_59t1", &"ob_59t2", odds_line, &"ob_59a7",
			&"ob_59a8", &"ob_59r1"] and (WalkCases.ODDS_ASKS.has(odds_line) or odds_line == &"ob_59og"), str(tail))
	var sendit: int = driver.labels.find(&"sendit")
	var after: Array[StringName] = _tail(driver.labels, sendit + 1 if sendit >= 0 else -1)
	TestFixtures.check(res, "%s: after the first sendit come pickfirst, addmerc, dispatchfirst, an odds label, sendit" %
		tag, after.size() >= 5 and after.slice(0, 3) == [&"pickfirst", &"addmerc", &"dispatchfirst"]
		and ODDS_LABELS.has(after[3]) and after[4] == &"sendit", str(driver.labels))
	TestFixtures.check(res, "%s: nothing is sent at the second pickfirst, one press on ob_59a7, one run at ob_59r1" %
		tag, seen["sent"] == 0 and _steps(driver, "click", "ob_59a7") == 1 and seen.get("sent at stop", -1) == 1,
		"%s clicks %d" % [seen, _steps(driver, "click", "ob_59a7")])
	WalkCases.check_hooks(res, tag, ran, ["opened", "setup", "at_end", "label pickfirst"])


#assign_merc held on ob_59a11 with no merc placed: fx team fails back to addmerc2 (forced state).
static func _case_second_team_fail(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "second team fail (forced state)"
	var ran: Dictionary = {}
	var seen: Dictionary = {"filled": -1}
	var route: WalkCases.Route = _forced_route(slots, [&"ob_59r2"], tag, [[1, &"ob_59a11", &"assign_merc"]], ran, seen)
	var setup: Callable = route.setup
	route.setup = func(driver: WalkDriver) -> void:
		driver.on_label = _second(&"addmerc2", ran, seen)
		await setup.call(driver)
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, _path(), tag, [], [], {},
		route)
	var labels: Array[int] = _indices(driver.labels, &"addmerc2")
	var shown: Array[int] = _indices(driver.shown, &"ob_59a11")
	TestFixtures.check(res, "%s: one until is forced and addmerc2 comes twice in a row" % tag,
		seen.get("forced", 0) == 1 and labels.size() == 2 and labels[1] == labels[0] + 1, str(driver.labels))
	TestFixtures.check(res, "%s: ob_59a11 shows twice in a row" % tag, shown.size() == 2 and shown[1] == shown[0] + 1,
		str(driver.shown))
	TestFixtures.check(res, "%s: the team is empty at the second addmerc2" % tag, seen["filled"] == 0, str(seen))
	WalkCases.check_hooks(res, tag, ran, ["opened", "setup", "at_end", "label addmerc2"])


#dispatch_go and dispatch_ok held on the second pass with nothing pressed: fx bothSent fails back to acceptsecond and
#the real presses send the second team (forced state).
static func _case_both_sent_fail(res: Dictionary, host: Node, opts: Dictionary, slots: WalkSlots) -> void:
	var tag: String = "both sent fail (forced state)"
	var ran: Dictionary = {}
	var seen: Dictionary = {"sent": -1}
	var route: WalkCases.Route = _forced_route(slots, [&"ob_59r2"], tag,
		[[2, &"ob_59a7", &"dispatch_go"], [2, &"ob_59a8", &"dispatch_ok"]], ran, seen)
	var setup: Callable = route.setup
	route.setup = func(driver: WalkDriver) -> void:
		driver.on_label = _second(&"acceptsecond", ran, seen)
		await setup.call(driver)
	var driver: WalkDriver = await WalkCases.case_walk(res, host, opts, WalkCases.SEED_A, _path(), tag, [], [], {},
		route)
	var from: int = driver.shown.rfind(&"ob_59a11")
	var tail: Array[StringName] = _tail(driver.shown, from + 1 if from >= 0 else -1)
	TestFixtures.check(res, "%s: two untils are forced and the rows run a6, a7, a8, a7, a8, r2" % tag,
		seen.get("forced", 0) == 2 and tail == [&"ob_59a6", &"ob_59a7", &"ob_59a8", &"ob_59a7", &"ob_59a8", &"ob_59r2"],
		str(tail))
	TestFixtures.check(res, "%s: acceptsecond and addmerc2 each come twice" % tag,
		driver.labels.count(&"acceptsecond") == 2 and driver.labels.count(&"addmerc2") == 2, str(driver.labels))
	TestFixtures.check(res, "%s: one run is out at the second acceptsecond and two at ob_59r2" % tag,
		seen["sent"] == 1 and seen.get("sent at stop", -1) == 2, str(seen))
	WalkCases.check_hooks(res, tag, ran, ["opened", "setup", "at_end", "label acceptsecond"])
