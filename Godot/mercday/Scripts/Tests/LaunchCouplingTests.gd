class_name LaunchCouplingTests extends RefCounted

#Guards the launch path: non-test code (comments ignored) must not name test classes; every harness suite row must resolve.
#Run: godot --headless --path . -- --launch-tests

const TESTS_DIR: String = "res://Scripts/Tests"
const SCRIPTS_DIR: String = "res://Scripts"
const SCENES_DIR: String = "res://Scenes"
const SCENES_TESTS_DIR: String = "res://Scenes/Tests"
const HOOK_PATH: String = "res://Scripts/Utils/HarnessHook.gd"
const ENTRY_PATH: String = "res://Scripts/Tests/HarnessEntry.gd"
const TESTING_AREA: String = "res://Scenes/GUI/testingArea.tscn"
const STUB_SCENE: String = "res://Scenes/Tests/KitStub.tscn"
const HOLD_SCENE: String = "res://Scenes/Tests/LoaderStub.tscn"
const LOADER_WAIT_S: float = 20.0
const LOADING_TABLE: String = "res://TSVs/Loading.tsv"
const LOADING_SCRIPT: String = "res://Scripts/GUI/Boot/LoadingScreen.gd"
const SHOWCASE_PATH: String = "res://Scripts/Map/View/MapStormShowcase.gd"
const LOADING_COLUMNS: Array[String] = ["id", "weight", "label", "notes", "live"]
const LOADING_PATHS: Array[String] = ["screen_path", "logo_path", "meter_path", "checker_path", "groove_path",
	"fill_path", "label_path", "percent_path"]
const BUSY_MSEC: float = 30.0
const SETTLE_EPS: float = 0.002
const DRAWN_EPS: float = 0.01
const READOUT_SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(3840, 2160)]
#flagged, mode, direct, opens the title
const ROUTE_TABLE: Array[Array] = [[false, &"dev", false, true], [false, &"new", false, false], [false, &"load", false, false],
	[true, &"dev", true, false], [true, &"new", false, false], [true, &"load", false, false]]


static func run() -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	_case_no_coupling(res)
	_case_hook(res)
	_case_rows(res)
	_case_entry_text(res)
	_case_route(res)
	_case_session(res)
	_case_loading(res)
	await _case_reported_rows(res)
	await _case_pace_order(res)
	await _case_pace_floor(res)
	_case_pace_stop(res)
	_case_pace_inline(res)
	await _case_pace_due(res)
	await _case_pace_timings(res)
	await _case_pace_progress(res)
	_case_pace_work(res)
	await _case_loader_frames(res)
	await _case_loader_readout(res)
	await LoaderRouteCases.title_route(res)
	_case_flags(res)
	_case_gui_flag(res)
	_case_restart(res)
	return TestFixtures.summarize(res, "LAUNCH COUPLING")


#Returns text with every GDScript comment removed; a # inside a quoted string does not start a comment.
static func _code(text: String) -> String:
	var out: PackedStringArray = []
	for line: String in text.split("\n"):
		var quote: String = ""
		var cut: int = line.length()
		var i: int = 0
		while i < line.length():
			var c: String = line[i]
			if quote != "":
				if c == "\\":
					i += 1
				elif c == quote:
					quote = ""
			elif c == "\"" or c == "'":
				quote = c
			elif c == "#":
				cut = i
				break
			i += 1
		out.append(line.substr(0, cut))
	return "\n".join(out)


static func _test_class_names() -> Array[String]:
	var names: Array[String] = []
	var rx: RegEx = RegEx.new()
	rx.compile(r"(?m)^class_name\s+(\w+)")
	for path: String in TestFixtures.files_under(TESTS_DIR, "gd"):
		var m: RegExMatch = rx.search(FileAccess.get_file_as_string(path))
		if m != null:
			names.append(m.get_string(1))
	return names


static func _case_no_coupling(res: Dictionary) -> void:
	var names: Array[String] = _test_class_names()
	TestFixtures.check(res, "test class names were collected", names.size() > 50, "count %d" % names.size())
	var rxs: Array[RegEx] = []
	for n: String in names:
		var rx: RegEx = RegEx.new()
		rx.compile(r"\b%s\b" % n)
		rxs.append(rx)
	var offenders: Array[String] = []
	for path: String in TestFixtures.files_under(SCRIPTS_DIR, "gd", TESTS_DIR):
		var text: String = FileAccess.get_file_as_string(path)
		text = _code(text)
		if path == HOOK_PATH:
			var kept: PackedStringArray = []
			for line: String in text.split("\n"):
				if not line.begins_with("const ENTRY_PATH"):
					kept.append(line)
			text = "\n".join(kept)
		for i: int in names.size():
			if rxs[i].search(text) != null:
				offenders.append("%s names %s" % [path, names[i]])
		if text.contains("res://Scripts/Tests"):
			offenders.append("%s names res://Scripts/Tests" % path)
	TestFixtures.check(res, "no script outside Scripts/Tests names a test class or path",
		offenders.is_empty(), "; ".join(offenders))
	var scene_offenders: Array[String] = []
	for path: String in TestFixtures.files_under(SCENES_DIR, "tscn", SCENES_TESTS_DIR):
		if path != TESTING_AREA and FileAccess.get_file_as_string(path).contains("Scripts/Tests/"):
			scene_offenders.append(path)
	TestFixtures.check(res, "no scene outside Scenes/Tests references Scripts/Tests",
		scene_offenders.is_empty(), "; ".join(scene_offenders))


static func _case_hook(res: Dictionary) -> void:
	TestFixtures.check(res, "wants_harness is true inside a harness run",
		HarnessHook.wants_harness(), "args %s" % [OS.get_cmdline_user_args()])
	TestFixtures.check(res, "has_user_flags is true inside a harness run",
		HarnessHook.has_user_flags(), "args %s" % [OS.get_cmdline_user_args()])
	TestFixtures.check(res, "entry loads the harness script", HarnessHook.entry() != null, "entry null")


static func _case_rows(res: Dictionary) -> void:
	var rows: Array = HarnessEntry._suite_flags(null)
	TestFixtures.check(res, "the suite table has rows", rows.size() > 100, "rows %d" % rows.size())
	var bad: Array[String] = []
	var rx: RegEx = RegEx.new()
	rx.compile(r"static func run\(([^)]*)\)")
	for row: Array in rows:
		var callable: Callable = row[1]
		var bound: Array = callable.get_bound_arguments()
		if bound.size() != 3:
			continue
		var path: String = str(bound[0])
		var takes_host: bool = bool(bound[2])
		if not ResourceLoader.exists(path):
			bad.append("%s missing %s" % [row[0], path])
			continue
		var m: RegExMatch = rx.search(FileAccess.get_file_as_string(path))
		if m == null:
			bad.append("%s has no static func run" % row[0])
			continue
		var has_param: bool = m.get_string(1).strip_edges() != ""
		if has_param != takes_host:
			bad.append("%s takes_host %s but run has param %s" % [row[0], takes_host, has_param])
	TestFixtures.check(res, "every suite row resolves and matches its run signature",
		bad.is_empty(), "; ".join(bad))


static func _case_entry_text(res: Dictionary) -> void:
	var strings: RegEx = RegEx.new()
	strings.compile("\"[^\"\n]*\"")
	var code: PackedStringArray = []
	for line: String in FileAccess.get_file_as_string(ENTRY_PATH).split("\n"):
		code.append(strings.sub(line, "", true))
	var rx: RegEx = RegEx.new()
	rx.compile(r"[A-Z][A-Za-z]+(Tests|Probe)\.run")
	var m: RegExMatch = rx.search("\n".join(code))
	TestFixtures.check(res, "HarnessEntry names no suite or probe class outside strings",
		m == null, m.get_string() if m != null else "")


static func _case_route(res: Dictionary) -> void:
	GameSession.take()
	var title: String = LaunchRoute.scene_for(false, &"dev")
	TestFixtures.check(res, "an unflagged dev launch opens the title scene", title == LaunchRoute.TITLE_SCENE, title)
	var flagged: String = LaunchRoute.scene_for(true, &"dev")
	TestFixtures.check(res, "a flagged launch opens the game scene", flagged == LaunchRoute.GAME_SCENE, flagged)
	var fresh: String = LaunchRoute.scene_for(false, &"new")
	var loaded: String = LaunchRoute.scene_for(false, &"load")
	TestFixtures.check(res, "a new or load request opens the game scene without flags",
		fresh == LaunchRoute.GAME_SCENE and loaded == LaunchRoute.GAME_SCENE, "new %s load %s" % [fresh, loaded])
	var first: String = LaunchRoute.first_scene()
	TestFixtures.check(res, "first_scene is the game scene under this run's flags", first == LaunchRoute.GAME_SCENE, first)
	TestFixtures.check(res, "direct is true for a flagged launch with no request", LaunchRoute.direct(), "direct false")
	var scenes: Array[String] = [LaunchRoute.GAME_SCENE, LaunchRoute.TITLE_SCENE, LaunchRoute.LOADING_SCENE]
	var shaped: bool = true
	for path: String in scenes:
		shaped = shaped and path.begins_with("res://Scenes/") and path.ends_with(".tscn")
	var distinct: bool = scenes[0] != scenes[1] and scenes[1] != scenes[2] and scenes[0] != scenes[2]
	TestFixtures.check(res, "the three launch scenes are distinct scene paths", shaped and distinct, "%s" % [scenes])
	TestFixtures.check(res, "the game scene resolves", ResourceLoader.exists(LaunchRoute.GAME_SCENE), LaunchRoute.GAME_SCENE)
	var route_text: String = _code(FileAccess.get_file_as_string("res://Scripts/Utils/LaunchRoute.gd"))
	TestFixtures.check(res, "LaunchRoute names no path under Scripts/Tests",
		route_text != "" and not route_text.contains("Scripts/Tests"), "text %d chars" % route_text.length())
	var scanned: Array[String] = TestFixtures.files_under(SCRIPTS_DIR, "gd", TESTS_DIR)
	var missing: Array[String] = []
	var scanned_scripts: Array[String] = [
		"res://Scripts/Utils/LaunchRoute.gd", "res://Scripts/Utils/GameSession.gd", "res://Scripts/Save/SaveIndex.gd"]
	for path: String in scanned_scripts:
		if not scanned.has(path):
			missing.append(path)
	TestFixtures.check(res, "the coupling scan reaches the launch scripts", missing.is_empty(), "; ".join(missing))
	GameSession.request_new()
	TestFixtures.check(res, "direct is false while a new request is pending", not LaunchRoute.direct(), "direct true")
	GameSession.take()
	var wrong: Array[String] = []
	for row: Array in ROUTE_TABLE:
		var skips: bool = LaunchRoute.direct_for(row[0], row[1])
		var opens_title: bool = LaunchRoute.scene_for(row[0], row[1]) == LaunchRoute.TITLE_SCENE
		if skips != row[2] or opens_title != row[3]:
			wrong.append("flagged %s mode %s: direct %s title %s" % [row[0], row[1], skips, opens_title])
	TestFixtures.check(res, "direct_for and scene_for match the route table on all six rows", wrong.is_empty(),
		"; ".join(wrong))
	var live: Array[bool] = []
	for request: bool in [false, true]:
		if request:
			GameSession.request_new()
		live.append(LaunchRoute.direct() == LaunchRoute.direct_for(HarnessHook.has_user_flags(), GameSession.peek()["mode"]))
	GameSession.take()
	TestFixtures.check(res, "direct is direct_for of the live flags and request", live == [true, true], str(live))


static func _reads(request: Dictionary, mode: StringName, slot: String) -> bool:
	return request["mode"] == mode and request["slot"] == slot


static func _case_session(res: Dictionary) -> void:
	GameSession.take()
	var idle: Dictionary = GameSession.peek()
	TestFixtures.check(res, "a session starts as dev with no slot", _reads(idle, &"dev", ""), "%s" % [idle])
	GameSession.request_new()
	var first: Dictionary = GameSession.peek()
	var second: Dictionary = GameSession.peek()
	TestFixtures.check(res, "peek keeps a new request in place",
		_reads(first, &"new", "") and _reads(second, &"new", ""), "%s %s" % [first, second])
	var taken: Dictionary = GameSession.take()
	TestFixtures.check(res, "take returns the pending new request", _reads(taken, &"new", ""), "%s" % [taken])
	GameSession.request_load("s1")
	var loading: Dictionary = GameSession.take()
	TestFixtures.check(res, "a load request carries its slot", _reads(loading, &"load", "s1"), "%s" % [loading])
	var after: Dictionary = GameSession.take()
	TestFixtures.check(res, "a second take reads dev with no slot", _reads(after, &"dev", ""), "%s" % [after])
	GameSession.request_load("")
	var ignored: Dictionary = GameSession.peek()
	TestFixtures.check(res, "a load request with no slot leaves dev", _reads(ignored, &"dev", ""), "%s" % [ignored])
	GameSession.request_load("s2")
	GameSession.request_new()
	var replaced: Dictionary = GameSession.take()
	TestFixtures.check(res, "a new request replaces a pending load", _reads(replaced, &"new", ""), "%s" % [replaced])
	GameSession.take()


static func _column(table: Array[Dictionary], key: String) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in table:
		out.append(str(row[key]))
	return out


#The project's main scene as a path, whether the setting holds a path or a uid.
static func _main_scene() -> String:
	var setting: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if setting.begins_with("uid://"):
		return ResourceUID.get_id_path(ResourceUID.text_to_id(setting))
	return setting


static func _case_loading(res: Dictionary) -> void:
	var header: Array[String] = TsvReader.header(TsvReader.load_tsv(LOADING_TABLE))
	TestFixtures.check(res, "the loading table has its five columns", header == LOADING_COLUMNS, "%s" % [header])
	var table: Array[Dictionary] = TsvReader.load_header_rows(LOADING_TABLE)
	var ids: Array[String] = _column(table, "id")
	var unique: Dictionary = {}
	var odd: Array[String] = []
	for id: String in ids:
		unique[id] = true
		if not id.is_valid_ascii_identifier():
			odd.append(id)
	TestFixtures.check(res, "loading row ids are unique ASCII identifiers",
		unique.size() == ids.size() and odd.is_empty(), "odd %s" % [odd])
	var total: int = 0
	var off: Array[String] = []
	for row: Dictionary in table:
		var cell: String = str(row["weight"])
		total += int(cell)
		if not cell.is_valid_int() or int(cell) < 0 or (int(cell) == 0) == (row["live"] == "1"):
			off.append("%s %s" % [row["id"], cell])
	TestFixtures.check(res, "loading weights are whole numbers, positive on live rows and 0 on the rest, summing to 100",
		off.is_empty() and total == 100, "total %d off %s" % [total, off])
	var strays: Array[String] = []
	for cell: String in _column(table, "live"):
		if cell != "0" and cell != "1":
			strays.append(cell)
	TestFixtures.check(res, "every live cell is 0 or 1", strays.is_empty(), "strays %s" % [strays])
	var live: Array[Dictionary] = _live_rows()
	TestFixtures.check(res, "the loading table has live rows", not live.is_empty())
	if live.is_empty():
		return
	var blank: int = 0
	for label: String in _column(live, "label"):
		if label.strip_edges() == "":
			blank += 1
	TestFixtures.check(res, "every live row has a label", blank == 0, "blank %d" % blank)
	var source: String = _code(FileAccess.get_file_as_string(LOADING_SCRIPT))
	TestFixtures.check(res, "the loading screen names neither the hook nor a test path",
		source != "" and not source.contains("HarnessHook") and not source.contains("Scripts/Tests"),
		"text %d chars" % source.length())
	var main: String = _main_scene()
	TestFixtures.check(res, "the project main scene is the loading scene", main == LaunchRoute.LOADING_SCENE, main)
	var scene: PackedScene = load(LaunchRoute.LOADING_SCENE) as PackedScene
	TestFixtures.check(res, "the loading scene loads as a scene", scene != null, LaunchRoute.LOADING_SCENE)
	if scene != null:
		var node: Node = scene.instantiate()
		var lost: Array[String] = []
		for key: String in LOADING_PATHS:
			if node.get_node_or_null(node.get(key) as NodePath) == null:
				lost.append(key)
		node.free()
		TestFixtures.check(res, "every loading scene export names a node", lost.is_empty(), "missing %s" % [lost])
	if ResourceLoader.exists(LaunchRoute.TITLE_SCENE):
		TestFixtures.check(res, "the title scene loads as a scene", load(LaunchRoute.TITLE_SCENE) is PackedScene,
			LaunchRoute.TITLE_SCENE)
	else:
		TestFixtures.skip(res, "the title scene loads as a scene", "no scene file at %s" % LaunchRoute.TITLE_SCENE)


static func _live_rows() -> Array[Dictionary]:
	var live: Array[Dictionary] = []
	for row: Dictionary in TsvReader.load_header_rows(LOADING_TABLE):
		if row["live"] == "1":
			live.append(row)
	return live


#The rows of every step list a launch route can run, by list: the loader's own steps, the HUD's build, the HUD's session
#steps for each mode, and the title menu's build. Nothing in the lists runs.
static func _route_lists() -> Dictionary:
	var lists: Dictionary = {"loader": _rows_of([LoadStep.of(LoadingScreen.ROW_SCENE, Callable()),
		LoadStep.of(LoadingScreen.ROW_READY, Callable())])}
	var hud: GameHUD = (load(LaunchRoute.GAME_SCENE) as PackedScene).instantiate() as GameHUD
	hud.defer_build()
	_tree().root.add_child(hud)
	lists["hud"] = _rows_of(hud.build_steps())
	for mode: StringName in [&"new", &"load"]:
		hud.session = {"mode": mode, "slot": "auto"}
		lists["hud " + mode] = _rows_of(hud._session_steps())
	hud.queue_free()
	var title: TitleMenu = (load(LaunchRoute.TITLE_SCENE) as PackedScene).instantiate() as TitleMenu
	title.defer_build()
	_tree().root.add_child(title)
	lists["title"] = _rows_of(title.build_steps())
	title.queue_free()
	await _tree().process_frame
	await _tree().process_frame
	return lists


static func _route_rows(lists: Dictionary) -> Dictionary:
	var rows: Dictionary = {}
	for list: Dictionary in lists.values():
		rows.merge(list)
	return rows


static func _rows_of(steps: Array) -> Dictionary:
	var rows: Dictionary = {}
	for step: LoadStep in steps:
		rows[String(step.row)] = true
	return rows


#The rows the HUD's map view reports when deferred: its scene is instantiated alone, deferred, added, read and freed.
static func map_rows() -> Dictionary:
	var hud: GameHUD = (load(LaunchRoute.GAME_SCENE) as PackedScene).instantiate() as GameHUD
	var path: String = hud.get_node(hud.map_view_path).scene_file_path
	hud.free()
	var view: MapView = (load(path) as PackedScene).instantiate() as MapView
	view.defer_build()
	_tree().root.add_child(view)
	var rows: Dictionary = _rows_of(view.build_steps())
	_tree().root.remove_child(view)
	view.queue_free()
	return rows


static func _missing(need: Dictionary, have: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	for id: String in need:
		if not have.has(id):
			missing.append(id)
	return missing


#Every live row is reported by some step list of a launch route, and every row a step list reports is in the table. The
#HUD's own build and the title's own build each report every row of the map view.
static func _case_reported_rows(res: Dictionary) -> void:
	var lists: Dictionary = await _route_lists()
	var named: Dictionary = _route_rows(lists)
	var map: Dictionary = map_rows()
	TestFixtures.check(res, "the deferred map view reports rows", not map.is_empty(), str(map.keys()))
	var hud_missing: Array[String] = _missing(map, lists["hud"])
	TestFixtures.check(res, "the HUD's own build reports every map row", not map.is_empty() and hud_missing.is_empty(),
		"missing %s" % [hud_missing])
	var title_missing: Array[String] = _missing(map, lists["title"])
	TestFixtures.check(res, "the title's own build reports every map row", not map.is_empty() and title_missing.is_empty(),
		"missing %s" % [title_missing])
	var ids: Array[String] = _column(TsvReader.load_header_rows(LOADING_TABLE), "id")
	var silent: Array[String] = []
	for row: Dictionary in _live_rows():
		if not named.has(str(row["id"])):
			silent.append(str(row["id"]))
	var unknown: Array[String] = []
	for id: String in named:
		if not ids.has(id):
			unknown.append(id)
	TestFixtures.check(res, "every live loading row is reported by a step list", not named.is_empty() and silent.is_empty(),
		"silent %s" % [silent])
	TestFixtures.check(res, "every row a step list reports is in the loading table", unknown.is_empty(),
		"unknown %s" % [unknown])


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _busy(msec: float) -> void:
	var start: int = Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - start) / 1000.0 < msec:
		pass


#A driven run calls the steps in order and gives one process frame after each step.
static func _case_pace_order(res: Dictionary) -> void:
	var calls: Array = []
	var pace: LoadPace = LoadPace.new(_tree())
	var steps: Array[LoadStep] = []
	for tag: String in ["a", "b", "c"]:
		var note: Callable = func(_p: LoadPace) -> void: calls.append([tag, Engine.get_process_frames()])
		steps.append(LoadStep.of(StringName(tag), note))
	var start: int = Engine.get_process_frames()
	await pace.run(steps)
	var spent: int = Engine.get_process_frames() - start
	var tags: Array = calls.map(func(e: Array) -> String: return e[0])
	TestFixtures.check(res, "a driven pace runs its steps in order", tags == ["a", "b", "c"], str(tags))
	var gaps: Array = []
	for i: int in range(1, calls.size()):
		gaps.append(int(calls[i][1]) - int(calls[i - 1][1]))
	TestFixtures.check(res, "a driven pace gives one frame after each step", gaps == [1, 1] and spent == 3,
		"gaps %s total %d" % [gaps, spent])
	var rows: Array = pace.timings.map(func(t: Dictionary) -> StringName: return t["row"])
	TestFixtures.check(res, "a driven pace times every step", rows == [&"a", &"b", &"c"], str(pace.timings))


#A run whose later steps are expected only after its first ones keeps rising through every step: the floor holds the
#early share small, so the later rows are not left to fill a share the early ones already showed.
static func _case_pace_floor(res: Dictionary) -> void:
	var pace: LoadPace = LoadPace.new(_tree())
	pace.weights = {&"head": 4.0, &"map": 30.0, &"hud": 30.0, &"tail": 4.0}
	pace.floor_total = 68.0
	var none: Callable = func(_p: LoadPace) -> void: pass
	var head: Array[LoadStep] = [LoadStep.of(&"head", none)]
	var tail: Array[LoadStep] = [LoadStep.of(&"tail", none)]
	pace.expect(head)
	pace.expect(tail)
	await pace.run(head)
	var seen: Array[float] = [pace.progress()]
	var later: Array[LoadStep] = [LoadStep.of(&"map", none), LoadStep.of(&"hud", none)]
	pace.expect(later)
	pace.floor_total = 0.0
	for step: LoadStep in later:
		var one: Array[LoadStep] = [step]
		await pace.run(one)
		seen.append(pace.progress())
	await pace.run(tail)
	seen.append(pace.progress())
	var rising: bool = true
	for i: int in range(1, seen.size()):
		rising = rising and seen[i] > seen[i - 1]
	TestFixtures.check(res, "progress rises across every step after a later expect", rising
		and is_equal_approx(seen[-1], 1.0), str(seen))


#stop() ends a driven run that waits on a frame at once: the running step goes on without frames and no later step runs.
static func _case_pace_stop(res: Dictionary) -> void:
	var pace: LoadPace = LoadPace.new(_tree())
	var calls: Array[String] = []
	var looping: Callable = func(p: LoadPace) -> void:
		for i: int in 3:
			calls.append("a%d" % i)
			await p.frame()
	var later: Callable = func(_p: LoadPace) -> void: calls.append("b")
	var steps: Array[LoadStep] = [LoadStep.of(&"a", looping), LoadStep.of(&"b", later)]
	var done: Array[bool] = [false]
	var runner: Callable = func() -> void:
		await pace.run(steps)
		done[0] = true
	runner.call()
	var start: int = Engine.get_process_frames()
	pace.stop()
	TestFixtures.check(res, "stop ends a waiting run at once and skips the later steps", done[0]
		and calls == ["a0", "a1", "a2"] and Engine.get_process_frames() == start, "%s done %s" % [calls, done[0]])


#An inline run gives no frame at all, even to a step that asks for one, and is whole when the call returns.
static func _case_pace_inline(res: Dictionary) -> void:
	var calls: Array = []
	var pace: LoadPace = LoadPace.new()
	var start: int = Engine.get_process_frames()
	var steps: Array[LoadStep] = []
	for tag: String in ["a", "b"]:
		var work: Callable = func(p: LoadPace) -> void:
			calls.append(tag)
			_busy(BUSY_MSEC)
			await p.frame()
			await p.drawn()
			calls.append(tag + "+")
		steps.append(LoadStep.of(StringName(tag), work))
	pace.run_inline(steps)
	TestFixtures.check(res, "an inline pace runs every step whole before it returns", calls == ["a", "a+", "b", "b+"],
		str(calls))
	TestFixtures.check(res, "an inline pace gives no frame", Engine.get_process_frames() == start and not pace.driven,
		"frames %d" % (Engine.get_process_frames() - start))
	TestFixtures.check(res, "an inline pace is never due", not pace.due())


#due() turns true once a driven slice has worked SLICE_MSEC and false again after a frame.
static func _case_pace_due(res: Dictionary) -> void:
	var pace: LoadPace = LoadPace.new(_tree())
	await pace.frame()
	var fresh: bool = pace.due()
	_busy(LoadPace.SLICE_MSEC + 5.0)
	var spent: bool = pace.due()
	await pace.frame()
	TestFixtures.check(res, "a driven pace is due only after a slice's work", not fresh and spent and not pace.due(),
		"fresh %s spent %s after %s" % [fresh, spent, pace.due()])


#A step's time is its longest stretch without a frame: a step that yields when due stays near the slice, one that does not
#holds its whole work.
static func _case_pace_timings(res: Dictionary) -> void:
	var pace: LoadPace = LoadPace.new(_tree())
	var sliced: Callable = func(p: LoadPace) -> void:
		for i: int in 8:
			_busy(BUSY_MSEC / 4.0)
			if p.due():
				await p.frame()
	var whole: Callable = func(_p: LoadPace) -> void: _busy(BUSY_MSEC * 2.0)
	var steps: Array[LoadStep] = [LoadStep.of(&"sliced", sliced), LoadStep.of(&"whole", whole)]
	await pace.run(steps)
	var cut: float = float(pace.timings[0]["msec"]) if pace.timings.size() == 2 else -1.0
	var held: float = float(pace.timings[1]["msec"]) if pace.timings.size() == 2 else -1.0
	TestFixtures.check(res, "a sliced step's time stays under its whole work", cut >= 0.0 and cut < BUSY_MSEC * 1.5,
		"sliced %.1f ms" % cut)
	TestFixtures.check(res, "an unsliced step's time is its whole work", held >= BUSY_MSEC * 2.0, "whole %.1f ms" % held)
	TestFixtures.check(res, "slowest names the unsliced step", pace.slowest().get("row", &"") == &"whole",
		str(pace.slowest()))


#A step's timing names the script file and function of its work, through a gate that wraps it.
static func _case_pace_work(res: Dictionary) -> void:
	var pace: LoadPace = LoadPace.new()
	var gate: Callable = func(p: LoadPace, work: Callable) -> void: work.call(p)
	var steps: Array[LoadStep] = [LoadStep.of(&"w", gate.bind(_named_step))]
	pace.run_inline(steps)
	var work: String = str(pace.timings[0].get("work", "")) if pace.timings.size() == 1 else ""
	TestFixtures.check(res, "a step's timing names the file and function of the work a gate wraps",
		work == "LaunchCouplingTests.gd:_named_step", work)


static func _named_step(_pace: LoadPace) -> void:
	pass


#The loader makes the target the current scene hidden, lets the old scene go a step later and shows the target a step
#after that, so the tree entry, the release and the first draw take separate frames. Keys are steps ended so far.
static func _case_loader_frames(res: Dictionary) -> void:
	var tree: SceneTree = _tree()
	var scene: Node = tree.current_scene
	var old: Control = Control.new()
	tree.root.add_child(old)
	tree.current_scene = old
	var screen: LoadingScreen = LoadingScreen.open(tree, STUB_SCENE)
	var seen: Dictionary = {}
	var old_id: int = old.get_instance_id()
	var watch: LoaderWatch = null
	if screen != null:
		watch = LoaderWatch.attach(screen)
		screen.pace.step_started.connect(func(_i: int, _n: int, _row: StringName) -> void:
			var target: CanvasItem = tree.current_scene as CanvasItem
			var left: Node = instance_from_id(old_id) as Node
			seen[screen.pace.timings.size()] = [target != null and target.get_instance_id() != old_id and not target.visible,
				left != null and left.is_inside_tree()])
	var end_ms: int = Time.get_ticks_msec() + int(LOADER_WAIT_S * 1000.0)
	while LoadingScreen.busy() and Time.get_ticks_msec() < end_ms:
		await tree.process_frame
	var built: CanvasItem = tree.current_scene as CanvasItem
	TestFixtures.check(res, "the old scene stays in the tree for a step after the hidden target becomes current",
		seen.get(3, []) == [true, true], str(seen))
	TestFixtures.check(res, "the target stays hidden for a step after the old scene goes",
		seen.get(4, []) == [true, false], str(seen))
	TestFixtures.check(res, "the built target is shown when the loader ends",
		built != null and built != old and built.visible, str(built))
	if watch != null:
		await watch.wait(LOADER_WAIT_S)
		watch.check_shown(res, "the stub")
	if built != null and built != scene:
		built.queue_free()
	if is_instance_valid(old):
		old.queue_free()
	tree.current_scene = scene
	await tree.process_frame


#The overlay names the running row, shows the eased progress as a percent and a fill, never falls back and ends full.
static func _case_loader_readout(res: Dictionary) -> void:
	var win: Window = _tree().root
	var keep_size: Vector2i = win.size
	var keep_scale: float = win.content_scale_factor
	var rows: Dictionary = {}
	for row: Dictionary in TsvReader.load_header_rows(LOADING_TABLE):
		rows[StringName(str(row["id"]))] = row
	for size: Vector2i in READOUT_SIZES:
		win.size = size
		win.content_scale_factor = 1.0
		await TestFixtures.frames(win, 2)
		await _readout_at(res, rows, "%dx%d" % [size.x, size.y])
	win.size = keep_size
	win.content_scale_factor = keep_scale
	await TestFixtures.frames(win, 2)


static func _readout_at(res: Dictionary, rows: Dictionary, tag: String) -> void:
	var tree: SceneTree = _tree()
	var scene: Node = tree.current_scene
	var old: Control = Control.new()
	tree.root.add_child(old)
	tree.current_scene = old
	var screen: LoadingScreen = LoadingScreen.open(tree, HOLD_SCENE)
	TestFixtures.check(res, "%s: the loader opens on the holding stub" % tag, screen != null)
	if screen == null:
		old.queue_free()
		tree.current_scene = scene
		return
	var label: Label = screen.get_node(screen.label_path) as Label
	var percent: Label = screen.get_node(screen.percent_path) as Label
	var groove: Control = screen.get_node(screen.groove_path) as Control
	var fill: Control = screen.get_node(screen.fill_path) as Control
	var digits: RegEx = RegEx.create_from_string("^[0-9]+%$")
	TestFixtures.check(res, "%s: right after open the label names the boot row" % tag,
		label.text == _label_of(rows, &"ld_boot"), label.text)
	TestFixtures.check(res, "%s: right after open the percent text is digits and a percent sign" % tag,
		digits.search(percent.text) != null, percent.text)
	var total: float = 0.0
	for id: StringName in [&"ld_boot", &"ld_campaign", &"ld_restore", &"ld_ready"]:
		total += _weight_of(rows, id)
	var half: float = LoaderStub.HOLD_FRACTION
	var boot: float = _weight_of(rows, &"ld_boot")
	var campaign: float = _weight_of(rows, &"ld_campaign")
	var aims: Array[float] = [(boot + campaign * half) / total,
		(boot + campaign + _weight_of(rows, &"ld_restore") * half) / total]
	var state: Dictionary = {"held": 0, "end": {}}
	screen.finished.connect(func() -> void: state["end"] = _readout(label, percent, groove, fill))
	var reads: Array[Dictionary] = []
	var falls: Array[String] = []
	var off: Array[String] = []
	var last: Dictionary = _readout(label, percent, groove, fill)
	var stub: LoaderStub = null
	var end_ms: int = Time.get_ticks_msec() + int(LOADER_WAIT_S * 1000.0)
	while (state["end"] as Dictionary).is_empty() and Time.get_ticks_msec() < end_ms:
		await tree.process_frame
		var ended: bool = not (state["end"] as Dictionary).is_empty()
		var now: Dictionary = state["end"] if ended else _readout(label, percent, groove, fill)
		if now["percent"] < last["percent"] or now["fill"] < last["fill"] - 0.001:
			falls.append("%d%% %.2fpx after %d%% %.2fpx" % [now["percent"], now["fill"], last["percent"], last["fill"]])
		last = now
		if ended:
			break
		var shown: float = screen._shown
		if now["text"] != "%d%%" % floori(shown * 100.0) or absf(now["fill"] / maxf(now["groove"], 0.001) - shown) > DRAWN_EPS:
			off.append("%s %.2fpx shown %.4f" % [now["text"], now["fill"], shown])
		if stub == null and tree.current_scene is LoaderStub:
			stub = tree.current_scene as LoaderStub
			stub.held.connect(func(_row: StringName) -> void: state["held"] += 1)
		if stub != null and state["held"] > reads.size() and absf(screen._shown - screen._goal) <= SETTLE_EPS:
			var read: Dictionary = now.duplicate()
			read["shown"] = screen._shown
			read["visible"] = tree.current_scene == stub and stub.visible
			reads.append(read)
			stub.released = reads.size()
	var held_rows: Array[StringName] = LoaderStub.ROWS
	var labels: Array[String] = []
	for i: int in held_rows.size():
		var read: Dictionary = reads[i] if i < reads.size() else {}
		var name: String = "%s: at the %s hold" % [tag, held_rows[i]]
		TestFixtures.check(res, "%s the shown value settles on the goal" % name, not read.is_empty(), "reads %d" % reads.size())
		if read.is_empty():
			continue
		labels.append(read["label"])
		TestFixtures.check(res, "%s the target is the visible current scene" % name, read["visible"])
		var shown_pct: int = floori(float(read["shown"]) * 100.0)
		TestFixtures.check(res, "%s the label names the row" % name, read["label"] == _label_of(rows, held_rows[i]),
			read["label"])
		TestFixtures.check(res, "%s the percent text is the shown value" % name, read["text"] == "%d%%" % shown_pct,
			"%s shown %.4f" % [read["text"], read["shown"]])
		TestFixtures.check(res, "%s the percent is within a point of the table weights" % name,
			absf(float(read["percent"]) - aims[i] * 100.0) <= 1.0, "%d%% table %.2f%%" % [read["percent"], aims[i] * 100.0])
		TestFixtures.check(res, "%s the fill over the groove is the shown value" % name,
			absf(read["fill"] / maxf(read["groove"], 0.001) - float(read["shown"])) <= DRAWN_EPS,
			"fill %.2f groove %.2f shown %.4f" % [read["fill"], read["groove"], read["shown"]])
	if reads.size() == 2:
		TestFixtures.check(res, "%s: the second hold shows a higher percent than the first" % tag,
			reads[1]["percent"] > reads[0]["percent"], "%d%% then %d%%" % [reads[0]["percent"], reads[1]["percent"]])
	TestFixtures.check(res, "%s: the hold labels are never blank and differ" % tag, labels.size() == 2
		and labels[0].strip_edges() != "" and labels[1].strip_edges() != "" and labels[0] != labels[1], str(labels))
	var end: Dictionary = state["end"]
	TestFixtures.check(res, "%s: every frame the percent text and the fill show the eased value" % tag,
		off.is_empty() and not end.is_empty(), "; ".join(off.slice(0, 3)))
	TestFixtures.check(res, "%s: the percent and the fill never fall from one frame to the next" % tag,
		falls.is_empty() and not end.is_empty(), "; ".join(falls))
	TestFixtures.check(res, "%s: at finished the bar reads 100%%, names the ready row and is full" % tag,
		not end.is_empty() and end["text"] == "100%" and end["label"] == _label_of(rows, &"ld_ready")
		and absf(end["fill"] - end["groove"]) <= DRAWN_EPS, str(end))
	if is_instance_valid(screen):
		screen.queue_free()
	var built: Node = tree.current_scene
	if built != null and built != scene and built != old:
		built.queue_free()
	if is_instance_valid(old):
		old.queue_free()
	tree.current_scene = scene
	await tree.process_frame


static func _readout(label: Label, percent: Label, groove: Control, fill: Control) -> Dictionary:
	return {"label": label.text, "text": percent.text, "percent": percent.text.to_int(),
		"fill": fill.get_global_rect().size.x, "groove": groove.get_global_rect().size.x}


static func _label_of(rows: Dictionary, id: StringName) -> String:
	return str((rows.get(id, {}) as Dictionary).get("label", ""))


static func _weight_of(rows: Dictionary, id: StringName) -> float:
	return float((rows.get(id, {}) as Dictionary).get("weight", 0.0))


#progress() weighs each row by its weight, never goes back, stays under 1 while a step is left and is 1 after the last.
static func _case_pace_progress(res: Dictionary) -> void:
	var pace: LoadPace = LoadPace.new(_tree())
	pace.weights = {&"a": 1.0, &"b": 3.0}
	var seen: Array[float] = []
	var note: Callable = func(_f: float) -> void: seen.append(pace.progress())
	pace.progressed.connect(note)
	var half: Callable = func(p: LoadPace) -> void:
		p.report(0.5)
		await p.frame()
	var first: Array[LoadStep] = [LoadStep.of(&"a", half)]
	var second: Array[LoadStep] = [LoadStep.of(&"b", half)]
	var full: Callable = func(p: LoadPace) -> void:
		p.report(1.0)
		seen.append(p.progress())
		await p.frame()
	var third: Array[LoadStep] = [LoadStep.of(&"b", full)]
	pace.expect(first)
	pace.expect(second)
	pace.expect(third)
	var start: float = pace.progress()
	await pace.run(first)
	var after_a: float = pace.progress()
	await pace.run(second)
	var mid: float = pace.progress()
	await pace.run(third)
	pace.progressed.disconnect(note)
	var sorted: Array[float] = seen.duplicate()
	sorted.sort()
	var early: float = -1.0
	for i: int in seen.size() - 1:
		early = maxf(early, seen[i])
	TestFixtures.check(res, "progress starts at 0 and fills by row weight", is_zero_approx(start)
		and is_equal_approx(after_a, 0.25) and is_equal_approx(mid, 0.625), "%.3f %.3f %.3f" % [start, after_a, mid])
	TestFixtures.check(res, "progress never goes back", seen == sorted and seen.size() >= 6, str(seen))
	TestFixtures.check(res, "progress is 1 only after the last step", early >= 0.0 and early < 1.0
		and is_equal_approx(pace.progress(), 1.0), "%.3f then %.3f" % [early, pace.progress()])


static func _case_flags(res: Dictionary) -> void:
	var absent: Array[String] = []
	for flag: String in ["--play", MapStormShowcase.FLAG]:
		if not HarnessHook.GUI_FLAGS.has(flag):
			absent.append(flag)
	TestFixtures.check(res, "--play and the storm showcase flag are GUI flags", absent.is_empty(),
		"absent %s" % [absent])
	TestFixtures.check(res, "the storm showcase is off under this run's flags", not MapStormShowcase.on(),
		"args %s" % [OS.get_cmdline_user_args()])
	var source: String = _code(FileAccess.get_file_as_string(SHOWCASE_PATH))
	TestFixtures.check(res, "the storm showcase does not test for an empty user arg list",
		source != "" and not source.contains("get_cmdline_user_args().is_empty()"), "text %d chars" % source.length())


#A GUI flag counts by its name before "=", so a flag that carries a value still means the GUI.
static func _case_gui_flag(res: Dictionary) -> void:
	TestFixtures.check(res, "--event-dev is a GUI flag", HarnessHook.is_gui_flag("--event-dev"))
	TestFixtures.check(res, "--event-play=event_demo is a GUI flag", HarnessHook.is_gui_flag("--event-play=event_demo"))
	TestFixtures.check(res, "--onboarding is a GUI flag", HarnessHook.is_gui_flag("--onboarding"))
	TestFixtures.check(res, "--event-tests is not a GUI flag", not HarnessHook.is_gui_flag("--event-tests"))


static func _case_restart(res: Dictionary) -> void:
	TestFixtures.new_game()
	var first: Array[int] = [MetricsHistory.days(), MercPool.count(), CampaignKnowledge.relation_count()]
	MetricsHistory.record_day(1)
	MercPool.add(MercenaryData.new())
	CampaignKnowledge.set_relation(1, 2, 1)
	var dirty: Array[int] = [MetricsHistory.days(), MercPool.count(), CampaignKnowledge.relation_count()]
	var want: Array[int] = [first[0] + 1, first[1] + 1, first[2] + 1]
	TestFixtures.check(res, "each store takes one more entry before the restart", dirty == want,
		"%s over %s" % [dirty, first])
	TestFixtures.new_game()
	var second: Array[int] = [MetricsHistory.days(), MercPool.count(), CampaignKnowledge.relation_count()]
	TestFixtures.check(res, "a second new game clears the metrics history", first[0] == second[0],
		"days %d then %d" % [first[0], second[0]])
	TestFixtures.check(res, "a second new game clears the merc pool", first[1] == second[1],
		"mercs %d then %d" % [first[1], second[1]])
	TestFixtures.check(res, "a second new game clears the campaign knowledge", first[2] == second[2],
		"relations %d then %d" % [first[2], second[2]])
