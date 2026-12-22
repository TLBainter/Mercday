extends RefCounted
class_name SettingsShot
#Renders the settings window on one tab to <out>/<shot>_<w>x<h>.png. Needs a window (not headless). Run through the harness:
#godot --path . -- --menu-shot=<shot> --menu-shot-out=<dir>. The shots are settings_graphics, settings_audio and
#settings_configuration (opened from the main menu) and settings_game_menu (opened in game).

const SHOTS: Dictionary = {
	"settings_graphics": [&"graphics", false],
	"settings_audio": [&"audio", false],
	"settings_configuration": [&"configuration", false],
	"settings_game_menu": [&"game_menu", true],
}
const DIALOG: String = "res://Scenes/GUI/Shared/SettingsDialog.tscn"
const DEFAULT_OUT: String = "user://settingsshot"
const SETTLE_FRAMES: int = 3


static func run(host: Node, shot: String, out_dir: String) -> bool:
	var err: String = await _shoot(host, shot, out_dir if out_dir != "" else DEFAULT_OUT)
	if err != "":
		print("SETTINGSSHOT FAIL " + err)
		return false
	return true


static func _shoot(host: Node, shot: String, out: String) -> String:
	if not SHOTS.has(shot):
		return "unknown shot %s; one of %s" % [shot, ", ".join(SHOTS.keys())]
	var error: String = BuilderShot.frame_error(host, out)
	if error != "":
		return error
	var tree: SceneTree = host.get_tree()
	var dialog: SettingsDialog = (load(DIALOG) as PackedScene).instantiate() as SettingsDialog
	var holder := Control.new()
	var frame: Dictionary = BuilderShot.open_frame(host, holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(dialog)
	await BuilderShot.frames(tree, 1)
	var spec: Array = SHOTS[shot]
	dialog.open_on(spec[0], spec[1])
	await BuilderShot.frames(tree, SETTLE_FRAMES)
	await RenderingServer.frame_post_draw
	error = BuilderShot.save_viewport(host, "%s/%s" % [out, shot], "SETTINGSSHOT")
	await BuilderShot.close_frame(tree, frame)
	return error
