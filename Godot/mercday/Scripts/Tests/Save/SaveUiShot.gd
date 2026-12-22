extends RefCounted

#Pictures of the save screens over four prepared slots in a scratch save root: file_load, file_save and game_menu.
#Run through the harness with a window: godot --path . -- --save-shot=<load|save|menu|all> --save-shot-out=<dir>
#Without an out folder the screens are built and nothing is written.

const TESTS := preload("res://Scripts/Tests/Save/SaveUiTests.gd")
const SETTINGS_SCENE: String = "res://Scenes/GUI/Shared/SettingsDialog.tscn"
const SHOTS: Array[String] = ["load", "save", "menu"]
const ALL: String = "all"
const SETTLE_FRAMES: int = 8
const DAY_MINUTES: int = 1440
const DAY_SECONDS: int = 86400
const THUMB_SIZE: Vector2i = Vector2i(160, 90)


static func run(host: Node, shot: String, out: String) -> bool:
	var error: String = _setup_error(shot, out)
	if error != "":
		print("SAVESHOT FAIL " + error)
		return false
	if out != "":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	TESTS.fresh()
	_prepare()
	var results: Array[bool] = []
	if shot == ALL or shot == "load":
		results.append(await _load_picture(host, out))
	if shot == ALL or shot == "save":
		results.append(await _save_picture(host, out))
	if shot == ALL or shot == "menu":
		results.append(await _menu_picture(host, out))
	SaveIndex.source = Callable()
	SaveKit.clear_scratch()
	print("SAVESHOT DONE %d" % results.count(true))
	return not results.has(false)


static func _setup_error(shot: String, out: String) -> String:
	if shot != ALL and not SHOTS.has(shot):
		return "unknown shot '%s'" % shot
	if out == "":
		return ""
	if DisplayServer.get_name() == "headless":
		return "needs a window; run without --headless"
	if DirAccess.make_dir_recursive_absolute(out) != OK and not DirAccess.dir_exists_absolute(out):
		return "cannot create out dir " + out
	return ""


#An auto row, slot01 with a stored thumbnail, a damaged slot02 and a slot03 made by another version.
static func _prepare() -> void:
	TESTS.write_slot(SaveLayout.AUTO, TESTS.meta_of("The Iron Wolves", 41 * DAY_MINUTES + 900, 300, "Auto-save"))
	TESTS.write_slot("slot01", TESTS.meta_of("Ashen Banner", 210 * DAY_MINUTES + 1200, 3 * DAY_SECONDS),
		{"shot": TESTS.shot_png(THUMB_SIZE.x, THUMB_SIZE.y)})
	TESTS.write_slot("slot02", TESTS.meta_of("Greenhollow Company", 6 * DAY_MINUTES + 480, 9 * DAY_SECONDS))
	TESTS.flip_byte(SaveLayout.manifest_path("slot02", 1))
	TESTS.write_slot("slot03", TESTS.meta_of("Future Guild", 90 * DAY_MINUTES, 7200),
		{"version": TESTS.NEW_VERSION})


static func _load_picture(host: Node, out: String) -> bool:
	var fs: FileSelect = await TESTS.open_list(host, &"load", false)
	fs.press_bar(TESTS.bars_by_slot(fs)["slot01"])
	var ok: bool = await _take(host, out, "file_load")
	await TESTS.close_list(host, fs)
	return ok


static func _save_picture(host: Node, out: String) -> bool:
	var fs: FileSelect = await TESTS.open_list(host, &"save", true)
	fs.hover_bar(TESTS.bars_by_slot(fs)["slot01"], true)
	var ok: bool = await _take(host, out, "file_save")
	await TESTS.close_list(host, fs)
	return ok


static func _menu_picture(host: Node, out: String) -> bool:
	var dialog: SettingsDialog = (load(SETTINGS_SCENE) as PackedScene).instantiate() as SettingsDialog
	host.add_child(dialog)
	await host.get_tree().process_frame
	dialog.open_on(SettingsDialog.GAME_MENU, true)
	var menu: GameMenuTab = dialog.game_menu()
	menu.save_enabled = true
	menu.refresh()
	var ok: bool = await _take(host, out, "game_menu")
	dialog.close()
	dialog.queue_free()
	await host.get_tree().process_frame
	return ok


#Lets the screen settle, then writes the viewport to <out>/<file>.png; nothing is written when out is empty.
static func _take(host: Node, out: String, file: String) -> bool:
	for _i: int in SETTLE_FRAMES:
		await host.get_tree().process_frame
	if out == "":
		return true
	await RenderingServer.frame_post_draw
	var image: Image = host.get_viewport().get_texture().get_image()
	if image == null:
		print("SAVESHOT FAIL no image for " + file)
		return false
	if image.save_png(out.path_join(file + ".png")) != OK:
		print("SAVESHOT FAIL cannot write " + file)
		return false
	return true
