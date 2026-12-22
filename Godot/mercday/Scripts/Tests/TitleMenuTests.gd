class_name TitleMenuTests
extends RefCounted
#The title menu suite. Run with the title-menu-tests harness flag.

const SCENE: String = "res://Scenes/GUI/Menu/TitleMenu.tscn"
const KEYS: Array[StringName] = [&"continue", &"new_game", &"settings", &"quit"]
const BIGS: Array[String] = ["Sign in", "Create account", "Customize MercDay", "Sign out"]
const SUBS: Array[String] = ["Continue", "New game", "Settings", "Quit"]
const SIGNALS: Array[StringName] = [&"continue_requested", &"new_game_requested", &"settings_requested",
	&"quit_requested"]
const AUTO_GUILD: String = "Iron Lanterns"
const AUTO_AGE_S: int = 600
const DB_EPS: float = 0.01
const WAIT_S: float = 3.0
const LOAD_WAIT_S: float = 180.0
const FRAME_LIMIT_MS: float = 100.0


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	TestFixtures.check(res, "suite boots under the host", host != null and host.is_inside_tree(), str(host))
	_case_path(res)
	await _case_rows(host, res)
	await _case_deferred_start(host, res)
	await _case_risen_row(host, res)
	await _case_signals(host, res)
	await _case_new_game(host, res)
	await _case_new_game_loads(host, res)
	await _case_quit(host, res)
	await _case_phases(host, res)
	await _case_backdrop(host, res)
	await _case_dip(host, res)
	await _case_shift(host, res)
	await _case_files(host, res)
	SaveIndex.source = Callable()
	GameSession.take()
	return TestFixtures.summarize(res, "TitleMenu")


static func _make(host: Node, path: MenuCameraPath = null) -> TitleMenu:
	var menu: TitleMenu = (load(SCENE) as PackedScene).instantiate() as TitleMenu
	if path != null:
		menu.camera_path = path
	host.add_child(menu)
	await TestFixtures.frames(host, 2)
	return menu


static func _drop(host: Node, menu: TitleMenu) -> void:
	menu.queue_free()
	await TestFixtures.frames(host, 2)
	SaveIndex.source = Callable()
	GameSession.take()


static func save_rows(auto: bool) -> Callable:
	var rows: Array[Dictionary] = [{"slot": "slot01", "auto": false, "guild_name": "Other", "created_unix": 1000}]
	if auto:
		rows.append({"slot": "auto", "auto": true, "guild_name": AUTO_GUILD,
			"created_unix": int(Time.get_unix_time_from_system()) - AUTO_AGE_S})
	return func() -> Array[Dictionary]: return rows


static func _case_path(res: Dictionary) -> void:
	var path: MenuCameraPath = load("res://Scenes/GUI/Menu/TitleMenuPath.tres") as MenuCameraPath
	TestFixtures.check(res, "title path has four legs at 18 px/s, zoom 2.0",
		path != null and path.legs.size() == 4 and is_equal_approx(path.speed, 18.0) and is_equal_approx(path.zoom, 2.0))
	if path == null:
		return
	var inside: bool = true
	for leg: int in path.legs.size():
		var line: PackedVector2Array = path.legs[leg]
		var span: float = path.length(leg)
		var start_ok: bool = path.point(leg, 0.0).is_equal_approx(line[0])
		var end_ok: bool = path.point(leg, span).is_equal_approx(line[line.size() - 1])
		var mid_ok: bool = path.point(leg, span / 2.0).distance_to(line[0].lerp(line[1], 0.5)) < 0.01
		var span_ok: bool = absf(span - line[0].distance_to(line[1])) < 0.01 and span / path.speed > 17.0
		TestFixtures.check(res, "leg %d length and point at start, middle and end" % leg,
			start_ok and end_ok and mid_ok and span_ok, "length %.1f" % span)
		for p: Vector2 in line:
			inside = inside and Rect2(MapConst.PLAY_RECT).has_point(p)
	TestFixtures.check(res, "every leg point lies inside the play rect", inside)


static func _case_rows(host: Node, res: Dictionary) -> void:
	SaveIndex.source = Callable()
	var menu: TitleMenu = await _make(host)
	var rows: Array[MenuRow] = menu.menu_list().rows()
	var keys: Array[StringName] = []
	var bigs: Array[String] = []
	var subs: Array[String] = []
	for row: MenuRow in rows:
		keys.append(StringName(row.name))
		bigs.append(row.big)
		subs.append(row.sub)
	TestFixtures.check(res, "four rows in order", keys == KEYS, str(keys))
	TestFixtures.check(res, "row big labels", bigs == BIGS, str(bigs))
	TestFixtures.check(res, "row sub labels", subs == SUBS, str(subs))
	TestFixtures.check(res, "rows are 58 high in a 480 wide list",
		rows.size() == 4 and is_equal_approx(rows[0].custom_minimum_size.y, 58.0)
		and is_equal_approx(menu.menu_list().custom_minimum_size.x, 480.0))
	var sign_in: MenuRow = menu.menu_list().row(&"continue")
	TestFixtures.check(res, "Sign in is disabled with no save files", sign_in.disabled)
	TestFixtures.check(res, "Sign in tooltip names the missing saves", sign_in.tooltip_text == TitleMenu.NO_SAVES_TIP,
		sign_in.tooltip_text)
	SaveIndex.source = save_rows(false)
	menu.refresh_rows()
	TestFixtures.check(res, "Sign in is enabled once a save file exists", not sign_in.disabled)
	TestFixtures.check(res, "Sign in tooltip asks for a pick", sign_in.tooltip_text == TitleMenu.SAVES_TIP,
		sign_in.tooltip_text)
	await _drop(host, menu)


#A deferred menu built under a loading screen stays black and still until build_done, then starts its fade and title.
static func _case_deferred_start(host: Node, res: Dictionary) -> void:
	var menu: TitleMenu = (load(SCENE) as PackedScene).instantiate() as TitleMenu
	menu.defer_build()
	host.add_child(menu)
	LoadPace.new().run_inline(menu.build_steps())
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "deferred menu waits for build_done behind a black cover",
		not menu.is_processing() and not menu.is_processing_input() and is_equal_approx(menu.dip_rect().color.a, 1.0)
		and menu.phase() == TitleMenu.PHASE_TITLE, "alpha %.2f" % menu.dip_rect().color.a)
	menu.build_done()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "build_done starts the title clock and input", menu.is_processing()
		and menu.is_processing_input())
	await _drop(host, menu)


static func _case_signals(host: Node, res: Dictionary) -> void:
	var menu: TitleMenu = await _make(host)
	var counts: Dictionary = {}
	for sig: StringName in SIGNALS:
		counts[sig] = 0
		menu.connect(sig, func() -> void: counts[sig] = int(counts[sig]) + 1)
	var has_files: bool = ResourceLoader.exists(TitleMenu.FILE_SELECT_SCENE)
	for key: StringName in KEYS:
		if key == &"continue" and not has_files:
			continue
		menu.menu_list().row(key).pressed.emit()
		await TestFixtures.frames(host, 1)
	var found: Array[Node] = menu.find_children("*", "SettingsDialog", true, false)
	var settings: SettingsDialog = null if found.is_empty() else found[0] as SettingsDialog
	TestFixtures.check(res, "Customize MercDay opens the settings window", settings != null and settings.visible)
	if settings != null:
		settings.close()
	for sig: StringName in SIGNALS:
		if sig == &"continue_requested" and not has_files:
			TestFixtures.skip(res, "%s emits once" % sig, "FileSelect.tscn is absent")
			continue
		TestFixtures.check(res, "%s emits once" % sig, int(counts[sig]) == 1, str(counts[sig]))
	if menu.confirm_dialog() != null:
		menu.confirm_dialog().press_cancel()
	await _drop(host, menu)


static func _case_new_game(host: Node, res: Dictionary) -> void:
	GameSession.take()
	var scene: Node = host.get_tree().current_scene
	var menu: TitleMenu = await _make(host)
	menu.start_new_game()
	TestFixtures.check(res, "New game with no auto-save sets a new request", GameSession.peek()["mode"] == &"new",
		str(GameSession.peek()))
	TestFixtures.check(res, "New game with no auto-save opens no confirm", menu.confirm_dialog() == null)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "New game under a host keeps the current scene", host.get_tree().current_scene == scene)
	GameSession.take()
	TestFixtures.check(res, "take resets the request to dev", GameSession.peek()["mode"] == &"dev")
	SaveIndex.source = save_rows(true)
	menu.start_new_game()
	var dialog: ConfirmDialog = menu.confirm_dialog()
	TestFixtures.check(res, "New game over an auto-save asks first", dialog != null and dialog.is_open())
	if dialog == null:
		await _drop(host, menu)
		return
	TestFixtures.check(res, "new game confirm has Cancel left and Start right",
		dialog.button_labels() == ["Cancel", "Start"], str(dialog.button_labels()))
	var age: String = GuiDates.since_unix_text(int(Time.get_unix_time_from_system()) - AUTO_AGE_S)
	TestFixtures.check(res, "new game confirm names the guild and the age",
		dialog.message.contains(AUTO_GUILD) and dialog.message.contains(age), dialog.message)
	TestFixtures.check(res, "no request before Start", GameSession.peek()["mode"] == &"dev")
	dialog.press_cancel()
	TestFixtures.check(res, "Cancel sets no request", GameSession.peek()["mode"] == &"dev")
	menu.start_new_game()
	dialog.press_confirm()
	TestFixtures.check(res, "Start sets a new request", GameSession.peek()["mode"] == &"new")
	await _drop(host, menu)


#With the menu as the current scene, New game builds the HUD behind a loading screen: some scene is current on every
#frame, the HUD is the current scene and wired when the overlay ends, the run reports the map rows and a rising percent,
#and neither the frame in which the overlay ends, where the HUD hears build_done, nor any frame after it is long.
static func _case_new_game_loads(host: Node, res: Dictionary) -> void:
	GameSession.take()
	SaveIndex.source = save_rows(false)
	SaveKit.scratch_root()
	var tree: SceneTree = host.get_tree()
	var scene: Node = tree.current_scene
	var menu: TitleMenu = (load(SCENE) as PackedScene).instantiate() as TitleMenu
	tree.root.add_child(menu)
	tree.current_scene = menu
	await TestFixtures.frames(host, 2)
	var huds: Array[GameHUD] = []
	var catch: Callable = func(node: Node) -> void:
		if node is GameHUD and huds.is_empty():
			huds.append(node as GameHUD)
			(node as GameHUD).boot_call = func(_hud: Node) -> bool: return false
	tree.node_added.connect(catch)
	var map: Dictionary = LaunchCouplingTests.map_rows()
	var empty: int = 0
	menu.start_new_game()
	if tree.current_scene == null:
		empty += 1
	var started: bool = LoadingScreen.busy()
	var watch: LoaderWatch = LoaderWatch.find(tree)
	if watch != null:
		await watch.wait(LOAD_WAIT_S)
		empty += watch.null_frames()
	else:
		var end_ms: int = Time.get_ticks_msec() + int(LOAD_WAIT_S * 1000.0)
		while LoadingScreen.busy() and Time.get_ticks_msec() < end_ms:
			await tree.process_frame
	tree.node_added.disconnect(catch)
	var hud: GameHUD = null if huds.is_empty() else huds[0]
	TestFixtures.check(res, "New game opens a loading screen", started and watch != null)
	TestFixtures.check(res, "the loading screen ends", not LoadingScreen.busy() and watch != null and watch.done)
	TestFixtures.check(res, "every frame from New game to the HUD has a current scene", empty == 0, "empty %d" % empty)
	TestFixtures.check(res, "the HUD is the current scene and wired when the loading screen ends",
		hud != null and tree.current_scene == hud and hud._wired, str(tree.current_scene))
	var longest: float = -1.0 if watch == null else watch.after_gap_ms()
	TestFixtures.check(res, "no frame from the one in which the loading screen ends on is long",
		watch != null and watch.done and longest < FRAME_LIMIT_MS, "longest %.1f ms" % longest)
	if watch != null:
		watch.check_rows(res, "New game", map)
		watch.check_bar(res, "New game")
	if is_instance_valid(menu):
		menu.queue_free()
	if tree.current_scene != null and tree.current_scene != scene:
		tree.current_scene.queue_free()
	tree.current_scene = scene
	SaveGame.enabled = false
	await TestFixtures.frames(host, 2)
	SaveKit.clear_scratch()
	SaveIndex.source = Callable()
	GameSession.take()


static func _case_quit(host: Node, res: Dictionary) -> void:
	var menu: TitleMenu = await _make(host)
	menu.ask_quit()
	var dialog: ConfirmDialog = menu.confirm_dialog()
	var labels: Array[String] = [] if dialog == null else dialog.button_labels()
	TestFixtures.check(res, "quit confirm has Stay left and Sign out right",
		dialog != null and dialog.is_open() and labels == ["Stay", "Sign out"], str(labels))
	if dialog != null:
		dialog.press_cancel()
	await _drop(host, menu)


static func _case_phases(host: Node, res: Dictionary) -> void:
	var menu: TitleMenu = await _make(host)
	var order: Array[StringName] = [menu.phase()]
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_Z))
	order.append(menu.phase())
	var echo: InputEventKey = TestFixtures.key_event(KEY_Z)
	echo.echo = true
	await TestFixtures.push_key(host, echo)
	TestFixtures.check(res, "an echo key leaves the prompt up", menu.phase() == TitleMenu.PHASE_PROMPT)
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_Z))
	order.append(menu.phase())
	TestFixtures.check(res, "keys step title, prompt, menu", order == [TitleMenu.PHASE_TITLE, TitleMenu.PHASE_PROMPT,
		TitleMenu.PHASE_MENU], str(order))
	TestFixtures.check(res, "the menu list shows in the menu phase", menu.menu_list().visible)
	await _drop(host, menu)
	menu = await _make(host)
	var wheel: InputEventMouseButton = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = menu.size / 2.0
	host.get_viewport().push_input(wheel)
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "a wheel tick leaves the title up", menu.phase() == TitleMenu.PHASE_TITLE)
	order = [menu.phase()]
	for _i: int in 2:
		await _click(host, menu)
		order.append(menu.phase())
	TestFixtures.check(res, "clicks step title, prompt, menu", order == [TitleMenu.PHASE_TITLE, TitleMenu.PHASE_PROMPT,
		TitleMenu.PHASE_MENU], str(order))
	await _drop(host, menu)


static func _click(host: Node, menu: TitleMenu) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = menu.size / 2.0
	host.get_viewport().push_input(click)
	var release: InputEventMouseButton = click.duplicate() as InputEventMouseButton
	release.pressed = false
	host.get_viewport().push_input(release)
	await TestFixtures.frames(host, 1)


static func _case_backdrop(host: Node, res: Dictionary) -> void:
	GameSettings.set_ambience_scale(1.0)
	var bus: int = AudioServer.get_bus_index(GameSettings.AMBIENCE_BUS)
	var stored_db: float = AudioServer.get_bus_volume_db(bus)
	var held_before: bool = GameState.is_time_held()
	GameSettings.set_ambience_scale(0.5)
	var menu: TitleMenu = await _make(host)
	var view: MapView = menu.map_view()
	TestFixtures.check(res, "the map under the title builds its camera", view != null and view.camera() != null)
	TestFixtures.check(res, "the map under the title is menu open and locked",
		view != null and view.is_menu_open() and view.is_locked())
	var zoom_to: float = -1.0 if view == null else view.camera().zoom_target()
	TestFixtures.check(res, "the camera zooms to the path zoom", is_equal_approx(zoom_to, menu.camera_path.zoom),
		str(zoom_to))
	var scaled_db: float = AudioServer.get_bus_volume_db(bus)
	var muted: bool = GameSettings.ambience_volume <= 0.0
	TestFixtures.check(res, "Ambience bus plays at the title scale while the menu shows",
		muted or absf(scaled_db - (stored_db + linear_to_db(TitleMenu.AMBIENCE_SCALE))) < DB_EPS,
		"%.2f dB from %.2f dB" % [scaled_db, stored_db])
	if held_before:
		TestFixtures.skip(res, "the clock is held while the menu shows", "the host already holds the clock")
	else:
		TestFixtures.check(res, "the clock is held while the menu shows", GameState.is_time_held())
	GameSettings.set_ambience_scale(0.5)
	await _drop(host, menu)
	var after_db: float = AudioServer.get_bus_volume_db(bus)
	TestFixtures.check(res, "Ambience bus returns to its stored level after the menu",
		muted or absf(after_db - stored_db) < DB_EPS, "%.2f dB from %.2f dB" % [after_db, stored_db])
	GameSettings.set_ambience_scale(1.0)
	if held_before:
		TestFixtures.skip(res, "the clock hold ends with the menu", "the host already holds the clock")
	else:
		TestFixtures.check(res, "the clock hold ends with the menu", not GameState.is_time_held())


static func _case_dip(host: Node, res: Dictionary) -> void:
	var path: MenuCameraPath = MenuCameraPath.new()
	path.legs = [PackedVector2Array([Vector2(2000, 800), Vector2(2001, 800)]),
		PackedVector2Array([Vector2(2400, 1000), Vector2(2800, 1000)])]
	path.dip_s = 0.3
	var menu: TitleMenu = await _make(host, path)
	TestFixtures.check(res, "the cover starts dark and fades toward the map", menu.dip_rect().color.a > 0.5,
		str(menu.dip_rect().color.a))
	var dark: bool = await _wait_for(host, func() -> bool: return is_equal_approx(menu.dip_target(), 1.0))
	TestFixtures.check(res, "a leg end dips the view to full dark", dark)
	var next_leg: Vector2 = Vector2(2400, 1000)
	var jumped: bool = await _wait_for(host,
		func() -> bool: return menu.map_view().camera().target().distance_to(next_leg) < 20.0)
	TestFixtures.check(res, "after the dip the camera jumps to the next leg", jumped,
		str(menu.map_view().camera().target()))
	var clear: bool = await _wait_for(host, func() -> bool: return is_equal_approx(menu.dip_target(), 0.0))
	TestFixtures.check(res, "the title phase is clear once the dip ends", clear)
	menu.advance()
	menu.advance()
	var fading: float = menu.dip_rect().color.a
	var dialog: SettingsDialog = menu.open_settings()
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "settings opened mid fade keep the menu shade as the cover target",
		dialog.visible and is_equal_approx(menu.dip_target(), TitleMenu.DIP_MENU),
		"alpha %.3f at open, target %.3f" % [fading, menu.dip_target()])
	var shaded: Callable = func() -> bool: return absf(menu.dip_rect().color.a - TitleMenu.DIP_MENU) < 0.02
	await _wait_for(host, shaded)
	var shade: float = menu.dip_rect().color.a
	TestFixtures.check(res, "the cover fades to the light shade under the menu",
		absf(shade - TitleMenu.DIP_MENU) < 0.02, str(shade))
	await _drop(host, menu)


static func _case_risen_row(host: Node, res: Dictionary) -> void:
	var row: MenuRow = MenuRow.new()
	row.size = Vector2(300.0, 40.0)
	row.rise = 24.0
	host.add_child(row)
	await TestFixtures.frames(host, 1)
	var drawn: bool = row._has_point(Vector2(row.size.x / 2.0, row.rise + row.size.y / 2.0))
	var gap: bool = row._has_point(Vector2(row.size.x / 2.0, row.rise / 2.0))
	TestFixtures.check(res, "a risen row takes presses on its drawn area only", drawn and not gap,
		"drawn %s, gap %s" % [drawn, gap])
	row.queue_free()
	await TestFixtures.frames(host, 1)


#Polls cond once per frame until it holds or WAIT_S passes; true when it held.
static func _wait_for(host: Node, cond: Callable) -> bool:
	var end_ms: int = Time.get_ticks_msec() + int(WAIT_S * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end_ms:
			return false
		await host.get_tree().process_frame
	return true


static func _case_shift(host: Node, res: Dictionary) -> void:
	var far: Vector2 = Vector2(-5000, -5000)
	var rows: Array[Dictionary] = [{"slot": "slot01", "auto": false, "guild_name": "Other",
		"created_unix": int(Time.get_unix_time_from_system()), "camera": far}]
	SaveIndex.source = func() -> Array[Dictionary]: return rows
	var menu: TitleMenu = await _make(host)
	var path: MenuCameraPath = menu.camera_path
	var low: Vector2 = path.point(0, 0.0)
	for leg: PackedVector2Array in path.legs:
		for p: Vector2 in leg:
			low = low.min(p)
	var want: Vector2 = path.point(0, 0.0) + Vector2(MapConst.PLAY_RECT.position) - low
	var heading: Vector2 = path.legs[0][1] - path.legs[0][0]
	var at: Vector2 = menu.map_view().camera().target()
	var on_leg: Vector2 = Geometry2D.get_closest_point_to_segment(at, want, want + heading)
	TestFixtures.check(res, "a save camera outside the play area shifts the path onto the play area corner",
		at.distance_to(on_leg) < 0.5 and at.distance_to(want) < path.speed, "%s, want %s" % [at, want])
	await _drop(host, menu)


static func _case_files(host: Node, res: Dictionary) -> void:
	if not ResourceLoader.exists(TitleMenu.FILE_SELECT_SCENE):
		TestFixtures.skip(res, "Sign in opens the file select window", "FileSelect.tscn is absent")
		return
	SaveIndex.source = save_rows(false)
	var menu: TitleMenu = await _make(host)
	var window: SubWindow = menu.open_files()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "Sign in opens the file select window", window != null and window.current() != null)
	if window != null:
		window.close()
	await _drop(host, menu)
