extends RefCounted

#Pictures of the file select window over sample save rows: file_list, file_selected, file_auto and
#file_delete. The rows live here only and SaveIndex.source is cleared before the call returns.

const WINDOW_SCENE: String = "res://Scenes/GUI/Shared/SubWindow.tscn"
const FILE_SCENE: String = "res://Scenes/GUI/Menu/FileSelect.tscn"
const SHOTS: Array[String] = ["file_list", "file_selected", "file_auto", "file_delete"]
const WIDTH: float = 1200.0
const HEIGHT: float = 648.0
const SETTLE_FRAMES: int = 8


static func run(host: Node, shot: String, out_dir: String) -> bool:
	if not SHOTS.has(shot) or out_dir == "":
		push_error("FileShot: unknown shot '%s' or no output folder" % shot)
		return false
	var rows: Array[Dictionary] = sample_rows()
	SaveIndex.source = func() -> Array[Dictionary]: return rows
	var window: SubWindow = (load(WINDOW_SCENE) as PackedScene).instantiate()
	window.frame_h = HEIGHT
	host.add_child(window)
	var fs: FileSelect = window.open(load(FILE_SCENE) as PackedScene,
		func(node: Node) -> void: (node as FileSelect).open(&"load"), WIDTH)
	var bars: Array[SaveBar] = fs.bars()
	match shot:
		"file_selected":
			fs.press_bar(bars[1])
		"file_auto":
			fs.press_bar(bars[0])
		"file_delete":
			fs.press_bar(bars[1])
			fs.ask_delete(bars[1].slot())
	for _i: int in SETTLE_FRAMES:
		await host.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = host.get_viewport().get_texture().get_image()
	SaveIndex.source = Callable()
	window.close()
	window.queue_free()
	if image == null:
		push_error("FileShot: the viewport gave no image")
		return false
	DirAccess.make_dir_recursive_absolute(out_dir)
	return image.save_png(out_dir.path_join(shot + ".png")) == OK


static func sample_rows() -> Array[Dictionary]:
	var now: int = int(Time.get_unix_time_from_system())
	return [
		{"slot": "auto", "auto": true, "guild_name": "The Iron Wolves", "plan": "pro", "minute": 41 * 1440 + 900,
			"kind": "Auto-save", "beaten": false, "playtime_s": 53 * 3600, "created_unix": now - 300,
			"bytes": 2516582, "nation": "Aisling", "difficulty": 3, "onboarding": true, "notes": 12450, "debt": 0,
			"mercs": 7, "contracts_done": 12},
		{"slot": "slot02", "auto": false, "guild_name": "The Iron Wolves", "plan": "pro", "minute": 39 * 1440 + 600,
			"kind": "Manual save", "beaten": false, "playtime_s": 49 * 3600, "created_unix": now - 7200,
			"bytes": 2411724, "nation": "Aisling", "difficulty": 3, "onboarding": true, "notes": 9800, "debt": 1500,
			"mercs": 6, "contracts_done": 10},
		{"slot": "slot01", "auto": false, "guild_name": "Ashen Banner", "plan": "enterprise",
			"minute": 210 * 1440 + 1200, "kind": "Manual save", "beaten": true, "playtime_s": 140 * 3600,
			"created_unix": now - 3 * 86400, "bytes": 4089446, "nation": "Cyfrolaef", "difficulty": 5,
			"onboarding": false, "notes": 88200, "debt": 0, "mercs": 14, "contracts_done": 61},
		{"slot": "slot03", "auto": false, "guild_name": "Greenhollow Company", "plan": "free", "minute": 6 * 1440 + 480,
			"kind": "Manual save", "beaten": false, "playtime_s": 6 * 3600, "created_unix": now - 9 * 86400,
			"bytes": 1258291, "nation": "Aisling", "difficulty": 1, "onboarding": true, "notes": 900, "debt": 0,
			"mercs": 3, "contracts_done": 2},
	]
