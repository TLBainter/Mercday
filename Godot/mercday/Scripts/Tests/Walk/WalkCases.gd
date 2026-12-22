extends RefCounted

#The new-game onboarding played from the first line to the last by pointer and key input on the HUD the launch path
#builds, under seeded dice. Mode 4k sizes the window to 3840x2160 and writes one picture per named line.

const HUD_SCENE: String = "res://Scenes/GUI/HUD/GameHUD.tscn"
const SEED_A: int = 1
const SEED_B: int = 6
const WIDE: Vector2i = Vector2i(3840, 2160)
const WIDE_SCALE: float = 3.0
const DEFAULT_SCALE: float = 4.0
const END_ID: StringName = &"ob_72"
const NO_PATH: Dictionary = {&"ob_04": ["No"], &"ob_59om": ["Go Back", "Send Them"],
	&"ob_59ol": ["Go Back", "Proceed Anyway"]}
const SKIP_PATH: Dictionary = {&"ob_04": ["Yes"], &"ob_04y": ["Yes"]}
const WON_LINE: StringName = &"ob_63d"
const LOST_LINE: StringName = &"ob_63dF"
const ODDS_ASKS: Array[StringName] = [&"ob_59om", &"ob_59ol"]
const HIRED_LINES: Array[StringName] = [&"ob_55a6", &"ob_55a9"]
const SLOW_PROBE_MS: int = 300
const FROZEN_PROBE_MS: int = 2100
#The node key of the wait for the first contract to come home and the longest frame it aims for on an idle machine.
const RETURN_WAIT: String = "ob_62/waitReturn"
const RETURN_WAIT_AIM_MS: int = 100
const BOOT_FRAMES: int = 4
#A line shown while the first run is out.
const ABORT_ROW: StringName = &"ob_62"
#The first line after the run is back.
const NO_TICK_ROW: StringName = &"ob_63r"
const CLOCK_SETTLE_MS: int = 20000
const FIRST_LINE_MS: int = 20000
const FREED_CAPTURE: String = "Lambda capture"

static var _save_enabled: bool = false
static var _held_names: Array[Dictionary] = []
static var _held_pin: Array[String] = []


#A walk that boots slot (a new game when empty), runs setup(driver) after the attach, awaits opened(res, driver) in place
#of the first line probe when set, returns at the first of stops (stops[0] is the expected one) and awaits
#at_end(res, driver) with the game still live.
class Route:
	var slot: String = ""
	var stops: Array[StringName] = []
	var setup: Callable = Callable()
	var opened: Callable = Callable()
	var at_end: Callable = Callable()


static func run(host: Node, opts: Dictionary = {}) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var given: Dictionary = options() if opts.is_empty() else opts
	given.merge({"seed_a": SEED_A, "seed_b": SEED_B})
	print("WALK SEEDS a %d b %d" % [int(given["seed_a"]), int(given["seed_b"])])
	if not await apply_mode(res, host, given):
		return TestFixtures.summarize(res, "ONBOARDING WALK")
	await _case_driver(res, host)
	var shell: CanvasItem = hide_host(host)
	var walks: Array[WalkDriver] = []
	var odds: Array[int] = []
	for spec: Array in [[int(given["seed_a"]), NO_PATH, "no path A"], [int(given["seed_b"]), NO_PATH, "no path B"]]:
		walks.append(await case_walk(res, host, given, spec[0], spec[1], spec[2], [], odds))
	_check_branches(res, walks, odds, int(given["seed_a"]), int(given["seed_b"]))
	await _case_repeat(res, host, given)
	await _case_abort(res, host, given, int(given["seed_b"]))
	if shell != null:
		shell.visible = true
	Onboarding.end()
	return TestFixtures.summarize(res, "ONBOARDING WALK")


#Event ids resolve to the first visible tagged control, so the host HUD hides while each walk boots its own. Returns
#the hidden shell, null when nothing was hidden.
static func hide_host(host: Node) -> CanvasItem:
	var shell: CanvasItem = host.get_node_or_null(^"Root") as CanvasItem if host is GameHUD else null
	if shell == null or not shell.visible:
		return null
	shell.visible = false
	return shell


#{mode, shots, scale, seed_a, seed_b} from --walk-mode, --walk-shots, --walk-scale, --walk-seed-a and --walk-seed-b.
static func options() -> Dictionary:
	var mode: String = HarnessHook.auto_spec("--walk-mode")
	var scale_spec: String = HarnessHook.auto_spec("--walk-scale")
	return {"mode": mode if mode != "" else "headless", "shots": HarnessHook.auto_spec("--walk-shots"),
		"scale": float(scale_spec) if scale_spec.is_valid_float() else DEFAULT_SCALE,
		"seed_a": _seed_option("--walk-seed-a", SEED_A), "seed_b": _seed_option("--walk-seed-b", SEED_B)}


static func _seed_option(flag: String, fallback: int) -> int:
	var spec: String = HarnessHook.auto_spec(flag)
	return int(spec) if spec.is_valid_int() else fallback


#Headless writes no pictures; 4k sizes the window and needs a shots directory outside the project.
static func apply_mode(res: Dictionary, host: Node, opts: Dictionary) -> bool:
	var mode: String = String(opts["mode"])
	if mode != "headless" and mode != "4k":
		TestFixtures.check(res, "--walk-mode is headless or 4k", false, mode)
		return false
	if mode == "headless":
		opts["shots"] = ""
		return true
	var shots: String = String(opts["shots"])
	var project: String = ProjectSettings.globalize_path("res://").simplify_path().to_lower()
	var outside: bool = shots != "" and not shots.simplify_path().to_lower().begins_with(project)
	TestFixtures.check(res, "4k: --walk-shots names a directory outside the project", outside, shots)
	if not outside:
		return false
	opts["scale"] = 1.0
	DirAccess.make_dir_recursive_absolute(shots)
	var win: Window = host.get_window()
	win.mode = Window.MODE_WINDOWED
	win.borderless = true
	win.size = WIDE
	await TestFixtures.frames(host, 12)
	var scaled: float = host.get_viewport().get_final_transform().get_scale().x
	TestFixtures.check(res, "4k: the window is %s at content scale %.0f" % [WIDE, WIDE_SCALE],
		win.size == WIDE and is_equal_approx(scaled, WIDE_SCALE), "size %s scale %.2f" % [win.size, scaled])
	return true


#A bare button press is OK, the same button under a full-rect panel is COVERED, a 300 ms frame is listed without
#failing and a frame over 2 s fails.
static func _case_driver(res: Dictionary, host: Node) -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 120
	host.add_child(layer)
	var button: Button = Button.new()
	button.text = "Probe"
	button.position = Vector2(200, 160)
	button.size = Vector2(160, 48)
	layer.add_child(button)
	await TestFixtures.frames(host, 2)
	var presses: Array[int] = [0]
	button.pressed.connect(func() -> void: presses[0] += 1)
	var driver: WalkDriver = WalkDriver.new(host)
	driver.start()
	var bare: Dictionary = await driver.press_control(button, func() -> bool: return presses[0] > 0)
	TestFixtures.check(res, "driver: a press on a bare button is OK and presses it once",
		bare["verdict"] == WalkDriver.OK and presses[0] == 1, "%s presses %d" % [bare, presses[0]])
	var cover: Panel = Panel.new()
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await TestFixtures.frames(host, 2)
	var covered: Dictionary = await driver.press_control(button, func() -> bool: return presses[0] > 1)
	TestFixtures.check(res, "driver: a press on a button under a full-rect panel is COVERED and never presses it",
		covered["verdict"] == WalkDriver.COVERED and presses[0] == 1, "%s presses %d" % [covered, presses[0]])
	cover.queue_free()
	button.disabled = true
	await TestFixtures.frames(host, 2)
	var refused: Dictionary = await driver.press_control(button, func() -> bool: return presses[0] > 1)
	TestFixtures.check(res, "driver: a press on a disabled button is REFUSED", refused["verdict"] == WalkDriver.REFUSED,
		str(refused))
	await _case_freed_wait(res, host, driver, layer)
	driver._node_key = "probe"
	driver._action = "slow"
	await driver.frame()
	OS.delay_msec(SLOW_PROBE_MS)
	await TestFixtures.frames(host, 2)
	var listed: bool = false
	for row: Dictionary in driver.slow:
		listed = listed or (int(row["ms"]) >= SLOW_PROBE_MS and row["node"] == "probe" and row["action"] == "slow")
	TestFixtures.check(res, "driver: a %d ms frame is listed with its node and action and does not fail" % SLOW_PROBE_MS,
		listed and driver.failure == "", "slow %s failure '%s'" % [driver.slow, driver.failure])
	OS.delay_msec(FROZEN_PROBE_MS)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "driver: a frame over 2 s fails the run and names the node",
		driver.failure.begins_with(String(WalkDriver.STALL)) and driver.failure.contains("probe"), driver.failure)
	driver.stop()
	layer.queue_free()
	await TestFixtures.frames(host, 2)


#A settle on a control freed two frames into the wait ends well inside SETTLE_MS and logs no freed lambda capture.
static func _case_freed_wait(res: Dictionary, host: Node, driver: WalkDriver, layer: CanvasLayer) -> void:
	var gone: Button = Button.new()
	layer.add_child(gone)
	var tap: HarnessPlays.ErrorTap = HarnessPlays.ErrorTap.new()
	OS.add_logger(tap)
	var started: int = Time.get_ticks_msec()
	_free_later(host, gone)
	await driver.settle(gone)
	var ms: int = Time.get_ticks_msec() - started
	OS.remove_logger(tap)
	var freed: Array[String] = freed_captures(tap)
	TestFixtures.check(res, "driver: a wait on a control freed during it ends in %d ms and logs no freed capture" % ms,
		not is_instance_valid(gone) and ms < WalkDriver.SETTLE_MS and freed.is_empty(), "; ".join(freed))


static func _free_later(host: Node, node: Node) -> void:
	await TestFixtures.frames(host, 2)
	node.free()


#The error lines of tap that report a lambda capture freed before the lambda ran.
static func freed_captures(tap: HarnessPlays.ErrorTap) -> Array[String]:
	var out: Array[String] = []
	tap.lock.lock()
	for line: String in tap.seen:
		if line.contains(FREED_CAPTURE):
			out.append(line)
	tap.lock.unlock()
	return out


#The launch path of a new game, or of the load of slot, under seed_i with the full row library: the HUD takes the
#session in _ready and builds inline.
static func boot(host: Node, seed_i: int, slot: String = "") -> GameHUD:
	TestFixtures.reset_generator_rolls()
	seed(seed_i)
	PromotionsManager.fixed_seed = seed_i
	_held_names = NameGenerator.take_recent()
	_held_pin = ContractLibrary.pinned_names.duplicate()
	ContractLibrary.pinned_names.assign(GuiFixtures.shipped_rows())
	_save_enabled = SaveGame.enabled
	if slot != "":
		GameSession.request_load(slot)
	else:
		GameSession.request_new()
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate() as GameHUD
	hud.boot_call = func(_hud: Node) -> bool: return false
	SaveGame.hold(hud)
	host.add_child(hud)
	GameState.seed_round(seed_i)
	if hud._flow != null and hud._flow.runner != null:
		hud._flow.runner.echo = false
	return hud


static func drop(res: Dictionary, host: Node, hud: GameHUD) -> void:
	var flow: OnboardingFlow = hud._flow if is_instance_valid(hud) and is_instance_valid(hud._flow) else null
	if flow != null and flow.runner != null:
		flow.runner.stop()
		flow.runner.echo = true
	_check_settled(res, await settle_clock(host))
	Onboarding.end()
	OnboardingFlow.pending_runner = {}
	Mercdave.reset_for_tests()
	PromotionsManager.fixed_seed = -1
	NameGenerator.put_recent(_held_names)
	ContractLibrary.pinned_names.assign(_held_pin)
	SaveGame.enabled = false
	SaveGame._drop_if_disabled()
	SaveGame.release(hud)
	SaveGame.enabled = _save_enabled
	hud.queue_free()
	await TestFixtures.frames(host, 2)


#Pauses the campaign clock, which outlives the game, and waits out a tick in flight, so a walk that ends during a
#run leaves the clock as a finished walk does and no tick of it lands on the next game. False when the tick is still
#busy after CLOCK_SETTLE_MS.
static func settle_clock(host: Node) -> bool:
	GameState.clock.set_speed(ClockRunner.Speed.PAUSE)
	var end: int = Time.get_ticks_msec() + CLOCK_SETTLE_MS
	while GameState.clock.busy:
		if Time.get_ticks_msec() >= end:
			return false
		await host.get_tree().process_frame
	return true


static func _check_settled(res: Dictionary, settled: bool) -> void:
	if not settled:
		TestFixtures.check(res, "the clock tick in flight ends within %d ms" % CLOCK_SETTLE_MS, false,
			"tick still busy at minute %d" % CampaignClock.now())


#One full walk under seed_i: the first line takes a press while it types (SWALLOWED) and one after (OK), then the
#driver plays on to the end. odds takes the odds the recap showed at the first Dispatch press, -1 for none; hooks
#goes to the driver's before_row. With a route the walk follows it and neither odds nor boards takes an entry.
static func case_walk(res: Dictionary, host: Node, opts: Dictionary, seed_i: int, path: Dictionary,
		tag: String, boards: Array[String] = [], odds: Array[int] = [], hooks: Dictionary = {},
		route: Route = null) -> WalkDriver:
	print("WALK %s seed %d mode %s scale %.1f" % [tag, seed_i, opts["mode"], float(opts["scale"])])
	var slot: String = route.slot if route != null else ""
	var hud: GameHUD = boot(host, seed_i, slot)
	var flow: OnboardingFlow = hud._flow
	var driver: WalkDriver = WalkDriver.new(host)
	driver.answers = path
	driver.before_row = hooks
	driver.scale = float(opts["scale"])
	driver.shots = String(opts["shots"]).path_join(tag.replace(" ", "_")) if String(opts["shots"]) != "" else ""
	if driver.shots != "":
		DirAccess.make_dir_recursive_absolute(driver.shots)
	if flow == null or flow.runner == null:
		TestFixtures.check(res, "%s: the launch path starts the onboarding flow" % tag, false, "")
		if route == null:
			odds.append(-1)
		await drop(res, host, hud)
		return driver
	if slot == "":
		var drawn: Array[String] = ContractLibrary.row_names()
		var sheet: Array[String] = GuiFixtures.sheet_rows()
		TestFixtures.check(res, "%s: the walk draws from the contract rows of a launched game" % tag, drawn == sheet,
			"drawn %s; sheet %s" % [drawn, sheet])
	driver.attach(flow)
	if route != null:
		driver.stop_at = route.stops
		if route.setup.is_valid():
			await route.setup.call(driver)
	await TestFixtures.frames(host, BOOT_FRAMES)
	driver.start()
	var tap: HarnessPlays.ErrorTap = HarnessPlays.ErrorTap.new()
	OS.add_logger(tap)
	var started: int = Time.get_ticks_msec()
	if route != null and route.opened.is_valid():
		await route.opened.call(res, driver)
	else:
		await _probe_first_line(res, driver, tag)
	var press: Dictionary = {"odds": -1, "done": route != null}
	if route == null:
		_watch_press(host, flow, press)
	var ok: bool = await driver.walk()
	press["done"] = true
	var ms: int = Time.get_ticks_msec() - started
	driver.stop()
	OS.remove_logger(tap)
	var freed: Array[String] = freed_captures(tap)
	TestFixtures.check(res, "%s: the walk logs no freed lambda capture" % tag, freed.is_empty(),
		"%d lines, first %s" % [freed.size(), freed[0] if not freed.is_empty() else ""])
	if route == null:
		odds.append(int(press["odds"]))
	print("WALK PRESS %s seed %d odds %d won %s lost %s" % [tag, seed_i, int(press["odds"]),
		driver.shown.has(WON_LINE), driver.shown.has(LOST_LINE)])
	for line: String in driver.table():
		print(line)
	print("WALK RETURN WAIT %s seed %d longest frame %d ms aim %d ms" % [tag, seed_i,
		int(driver.longest.get(RETURN_WAIT, -1)), RETURN_WAIT_AIM_MS])
	if route != null and not route.stops.is_empty():
		TestFixtures.check(res, "%s (seed %d): the walk stops at %s with every verdict OK in %d ms" % [tag, seed_i,
			route.stops[0], ms], driver.failure == "" and driver.stopped == route.stops[0],
			"failure '%s' stopped '%s' last %s" % [driver.failure, driver.stopped,
				driver.shown.back() if not driver.shown.is_empty() else &""])
	else:
		var reached: bool = not driver.shown.is_empty() and driver.shown.back() == END_ID
		TestFixtures.check(res, "%s (seed %d): the walk ends at %s with every verdict OK in %d ms" % [tag, seed_i,
			END_ID, ms], ok and reached and driver.failure == "", "failure '%s' last %s steps %d" % [driver.failure,
				driver.shown.back() if not driver.shown.is_empty() else &"", driver.steps.size()])
	if driver.shots != "":
		var missing: Array[StringName] = []
		for id: StringName in WalkDriver.SHOT_IDS:
			if driver.shown.has(id) and not driver.shot_lines.has(id) and not WalkDriver.UNSHOT.has(id):
				missing.append(id)
		TestFixtures.check(res, "%s: one picture per named line shown" % tag, missing.is_empty(), "missing %s" % [missing])
		var stops: Array[String] = []
		for i: int in OnboardingFx.TOUR.size():
			stops.append(TourCaption.COUNT_TEXT % [i + 1, OnboardingFx.TOUR.size()])
		TestFixtures.check(res, "%s: each tour picture shows its own stop" % tag, driver.tour_lines == stops,
			str(driver.tour_lines))
	if route == null:
		boards.append(draws())
	elif route.at_end.is_valid():
		await route.at_end.call(res, driver)
	await drop(res, host, hud)
	return driver


#One check per hook name that the hook ran to its end: each hook sets its name in ran as its last statement.
static func check_hooks(res: Dictionary, tag: String, ran: Dictionary, names: Array[String]) -> void:
	for hook: String in names:
		TestFixtures.check(res, "%s: hook %s ran to its end" % [tag, hook], ran.has(hook), "")


#Holds in press["odds"] the odds of the first recap the dispatch window shows, until press["done"].
static func _watch_press(host: Node, flow: OnboardingFlow, press: Dictionary) -> void:
	while not bool(press["done"]) and int(press["odds"]) < 0:
		await host.get_tree().process_frame
		var window: DispatchWindow = flow.dispatch_window() if is_instance_valid(flow) else null
		if window != null and window.recap_odds() >= 0:
			press["odds"] = window.recap_odds()


#The contracts on the board and the open applicants, in the order they were drawn.
static func draws() -> String:
	var out: PackedStringArray = PackedStringArray()
	for entry: BoardEntry in GameState.board.entries:
		out.append("contract %d %s %d km" % [entry.id, entry.contract.contract_name if entry.contract != null else "",
			entry.distance_km])
	for applicant: ApplicantData in PromotionsManager.applicants:
		out.append("applicant %s %s %d" % [applicant.name, applicant.tradition, applicant.level])
	return ", ".join(out)


static func _probe_first_line(res: Dictionary, driver: WalkDriver, tag: String) -> void:
	var runner: DialogueRunner = driver.runner
	var card: HintCard = runner.mercdave_layer().card
	var held: WeakRef = weakref(card)
	var typing_now: Callable = func() -> bool:
		var live: HintCard = held.get_ref() as HintCard
		return is_instance_valid(live) and live.is_typing()
	await driver.wait_until(func() -> bool: return driver.runner._wait == &"say" and bool(typing_now.call()), FIRST_LINE_MS)
	var typing: bool = runner._wait == &"say" and card.is_typing()
	var early: Dictionary = await driver.press_card(card)
	await driver.wait_until(func() -> bool: return not bool(typing_now.call()), WalkDriver.EFFECT_MS)
	var late: Dictionary = await driver.press_card(card)
	TestFixtures.check(res, "%s: a press while the first line types is SWALLOWED, one after it is OK" % tag,
		typing and early["verdict"] == WalkDriver.SWALLOWED and late["verdict"] == WalkDriver.OK,
		"typing %s early %s late %s" % [typing, early, late])


#Each seed plays one contract outcome and the walks sign both hires. A walk that shows an odds question answers it Go
#Back and is asked again; a walk pressed at good odds shows none.
static func _check_branches(res: Dictionary, walks: Array[WalkDriver], odds: Array[int], seed_a: int,
		seed_b: int) -> void:
	var seen: Dictionary = {}
	var asked: int = 0
	var backs: int = 0
	var good_asked: Array[String] = []
	var unpriced: Array[int] = []
	for i: int in walks.size():
		var walk: WalkDriver = walks[i]
		var press: int = odds[i] if i < odds.size() else -1
		if press < 0 and (walk.shown.has(WON_LINE) or walk.shown.has(LOST_LINE)):
			unpriced.append(i)
		for id: StringName in walk.shown:
			seen[id] = true
		for id: StringName in ODDS_ASKS:
			if walk.shown.has(id):
				asked += 1
				if press >= OnboardingFx.ODDS_GOOD:
					good_asked.append("%s at odds %d" % [id, press])
			backs += 1 if int(walk._visits.get(id, 0)) > 1 else 0
	var outcomes: int = 0
	for walk: WalkDriver in walks:
		outcomes += 1 if walk.shown.has(WON_LINE) != walk.shown.has(LOST_LINE) else 0
	print("WALK OUTCOMES won %s lost %s" % [seen.has(WON_LINE), seen.has(LOST_LINE)])
	TestFixtures.check(res, "seeds %d and %d play both return lines, won and lost" % [seed_a, seed_b],
		seen.has(WON_LINE) and seen.has(LOST_LINE), "won %s lost %s, %d of %d walks played one return line" % [
			seen.has(WON_LINE), seen.has(LOST_LINE), outcomes, walks.size()])
	TestFixtures.check(res, "the walks sign both hires", seen.has(HIRED_LINES[0]) and seen.has(HIRED_LINES[1]), "")
	TestFixtures.check(res, "an odds question is answered Go Back and asked again, when one is shown",
		asked == 0 or backs > 0, "%d shown, %d asked again" % [asked, backs])
	TestFixtures.check(res, "every walk that plays a return line shows the odds on the recap at its Dispatch press",
		unpriced.is_empty(), "walks %s; press odds %s" % [unpriced, odds])
	TestFixtures.check(res, "no odds question shows when the press is at good odds", unpriced.is_empty()
		and good_asked.is_empty(), "%s; press odds %s" % [", ".join(good_asked), str(odds)])


#Two skip path walks under one seed draw one board and one applicant list and give one step table.
#Each walk ends with one starting loan that has a rate, a term and the fair first due.
static func _case_repeat(res: Dictionary, host: Node, opts: Dictionary) -> void:
	var quiet: Dictionary = opts.duplicate()
	quiet["shots"] = ""
	var seed_i: int = int(opts["seed_a"])
	var boards: Array[String] = []
	var odds: Array[int] = []
	var loan_a: Dictionary = {}
	var loan_b: Dictionary = {}
	var hooks_a: Dictionary = {END_ID: func(_on: WalkDriver) -> void: _read_loan(loan_a)}
	var hooks_b: Dictionary = {END_ID: func(_on: WalkDriver) -> void: _read_loan(loan_b)}
	var first: WalkDriver = await case_walk(res, host, quiet, seed_i, SKIP_PATH, "skip path 1", boards, odds, hooks_a)
	var second: WalkDriver = await case_walk(res, host, quiet, seed_i, SKIP_PATH, "skip path 2", boards, odds, hooks_b)
	TestFixtures.check(res, "two skip path walks under seed %d draw one board and one applicant list" % seed_i,
		boards.size() == 2 and boards[0] != "" and boards[0] == boards[1], " | ".join(boards))
	TestFixtures.check(res, "each skip path walk ends with one starting loan that has a rate, a term and the fair first due",
		_fair_loan(loan_a) and _fair_loan(loan_b), "%s | %s" % [loan_a, loan_b])
	TestFixtures.check(res, "two skip path walks under seed %d give one step table" % seed_i,
		not first.steps.is_empty() and first.shape() == second.shape(),
		"%d and %d steps" % [first.steps.size(), second.steps.size()])


static func _fair_loan(loan: Dictionary) -> bool:
	return loan.has("count") and int(loan["count"]) == 1 and float(loan["rate"]) > 0.0 and int(loan["months"]) > 0 \
		and int(loan["first_due"]) == LoanLogic.FIRST_DUE_FAIR and int(loan["rows"]) == int(loan["months"])


static func _read_loan(into: Dictionary) -> void:
	into["count"] = FinanceManager.loans.size()
	if FinanceManager.loans.is_empty():
		return
	var loan: LoanData = FinanceManager.loans[0]
	into["rate"] = loan.rate
	into["months"] = loan.months
	into["first_due"] = loan.first_due
	into["rows"] = FinanceManager.payment_rows(loan.id).size()


#A walk under seed_i that fails while a clock tick of its first run is in flight leaves the next game under that seed
#with the board and the minute of a fresh boot.
static func _case_abort(res: Dictionary, host: Node, opts: Dictionary, seed_i: int) -> void:
	print("WALK stopped in a tick seed %d" % seed_i)
	var fresh: String = await _boot_state(res, host, seed_i)
	var hud: GameHUD = boot(host, seed_i)
	if hud._flow == null or hud._flow.runner == null:
		TestFixtures.check(res, "stopped in a tick: the launch path starts the onboarding flow", false, "")
		await drop(res, host, hud)
		return
	var driver: WalkDriver = WalkDriver.new(host)
	var state: Dictionary = {"ticking": false}
	driver.answers = NO_PATH
	driver.scale = float(opts["scale"])
	driver.before_row = {ABORT_ROW: func(on: WalkDriver) -> void: _fail_in_tick(on, state)}
	driver.attach(hud._flow)
	await TestFixtures.frames(host, BOOT_FRAMES)
	driver.start()
	await driver.walk()
	driver.stop()
	await drop(res, host, hud)
	var next: String = await _boot_state(res, host, seed_i)
	TestFixtures.check(res, "a walk stopped during a clock tick of its run leaves the next boot as a fresh one",
		bool(state["ticking"]) and next == fresh, "stopped in a tick %s, failure '%s' | %s | %s" % [state["ticking"],
			driver.failure, fresh, next])


#Sets a failure on driver in the first frame a clock tick runs while a contract is out, or at NO_TICK_ROW when no
#such frame came before it.
static func _fail_in_tick(driver: WalkDriver, state: Dictionary) -> void:
	while driver.failure == "" and not driver.finished:
		await driver.frame()
		if GameState.clock.busy and not GameState.active_contracts.is_empty():
			state["ticking"] = true
			driver.failure = "stopped in a tick"
		elif driver.shown.has(NO_TICK_ROW):
			driver.failure = "no clock tick observed while the run was out, up to %s" % NO_TICK_ROW


#The board, the applicants and the minute of a game booted under seed_i, read once any clock tick has landed.
static func _boot_state(res: Dictionary, host: Node, seed_i: int) -> String:
	var hud: GameHUD = boot(host, seed_i)
	_check_settled(res, await settle_clock(host))
	await TestFixtures.frames(host, BOOT_FRAMES)
	var out: String = "%s at minute %d" % [draws(), CampaignClock.now()]
	await drop(res, host, hud)
	return out
