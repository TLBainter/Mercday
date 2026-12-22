class_name TreeSfx extends RefCounted

#Plays the sound cues of an upgrade tree page or tree through UiSfx and GameSfx, and keeps the level dialog's
#step buttons silent so the step cue speaks for them.


static func bind(target: Node) -> void:
	target.connect(&"sound", play)
	if not target.is_node_ready():
		await target.ready
	var tree: UpgradeTree = target as UpgradeTree
	if tree == null and target.has_method(&"tree_node"):
		tree = target.call(&"tree_node") as UpgradeTree
	if tree == null or tree.dialog() == null:
		return
	for button: Button in tree.dialog().quiet_buttons():
		UiSfx.override_click(button, null)


static func play(cue: StringName, control: Control, value: float) -> void:
	match cue:
		&"summon":
			UiSfx.play_summon()
		&"dismiss":
			UiSfx.play_dismiss()
		&"step":
			UiSfx.play_upgrade(value)
		&"refuse":
			GameSfx.play_reject()
		&"disabled_press":
			UiSfx.play_disabled_press(control)
		&"disabled_hover":
			UiSfx.play_disabled_hover(control)
