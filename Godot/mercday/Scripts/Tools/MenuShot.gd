class_name MenuShot
extends RefCounted

#Saves one picture of the title menu as <out_dir>/<shot>.png. Shots: title, prompt, menu, and menu_saves, which lists
#two sample saves while it runs. The menu draws on its own top layer over the host.

const SCENE: String = "res://Scenes/GUI/Menu/TitleMenu.tscn"
const SHOTS: Array[String] = ["title", "prompt", "menu", "menu_saves"]
const DEFAULT_OUT: String = "user://menushot"
const LAYER: int = 100
const TITLE_WAIT_S: float = 2.8
const PHASE_WAIT_S: float = 1.2


static func run(host: Node, shot: String, out_dir: String) -> bool:
	if not SHOTS.has(shot):
		print("MENUSHOT FAIL unknown shot '%s', use one of %s" % [shot, ", ".join(SHOTS)])
		return false
	var out: String = out_dir if out_dir != "" else DEFAULT_OUT
	DirAccess.make_dir_recursive_absolute(out)
	var saved: Callable = SaveIndex.source
	if shot == "menu_saves":
		var rows: Array[Dictionary] = _sample_rows()
		SaveIndex.source = func() -> Array[Dictionary]: return rows
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = LAYER
	host.add_child(layer)
	var menu: TitleMenu = (load(SCENE) as PackedScene).instantiate() as TitleMenu
	layer.add_child(menu)
	var tree: SceneTree = host.get_tree()
	if shot == "title":
		await tree.create_timer(TITLE_WAIT_S).timeout
	else:
		menu.advance()
		if shot != "prompt":
			menu.advance()
		await tree.create_timer(PHASE_WAIT_S).timeout
	await RenderingServer.frame_post_draw
	var path: String = out.path_join(shot + ".png")
	var err: Error = host.get_viewport().get_texture().get_image().save_png(path)
	layer.queue_free()
	SaveIndex.source = saved
	if err != OK:
		print("MENUSHOT FAIL could not write %s (%s)" % [path, error_string(err)])
		return false
	return true


static func _sample_rows() -> Array[Dictionary]:
	var now: int = int(Time.get_unix_time_from_system())
	return [
		{"slot": "auto", "auto": true, "guild_name": "Iron Lanterns", "kind": "Auto-save", "created_unix": now - 300},
		{"slot": "slot01", "auto": false, "guild_name": "Iron Lanterns", "kind": "Manual save", "created_unix": now - 7200},
	]
