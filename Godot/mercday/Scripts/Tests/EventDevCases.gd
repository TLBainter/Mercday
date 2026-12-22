class_name EventDevCases

#The event dev panel: its thirteen Position buttons, the shake slider and Test button, the data string built through
#EventCell and the Copy button. Run from the event card suite.

const PANEL_SCENE: String = "res://Scenes/GUI/Mercdave/EventDevPanel.tscn"
const CARD_SCENE: String = "res://Scenes/GUI/Mercdave/HintCard.tscn"
const SCRIPT_PATH: String = "res://Scripts/GUI/Mercdave/EventDevPanel.gd"
const VIEW: Vector2 = Vector2(1280, 720)
const POSITIONS: Array[StringName] = [&"auto", &"beside", &"time", &"guild",
	&"tl", &"tc", &"tr", &"ml", &"c", &"mr", &"bl", &"bc", &"br"]


static func run(res: Dictionary, host: Node) -> void:
	var panel: EventDevPanel = (load(PANEL_SCENE) as PackedScene).instantiate() as EventDevPanel
	host.add_child(panel)
	await TestFixtures.frames(host)
	var got: Dictionary = {"pos": [], "shake": []}
	panel.pos_picked.connect(func(pos: StringName) -> void: (got["pos"] as Array).append(pos))
	panel.shake_picked.connect(func(level: int) -> void: (got["shake"] as Array).append(level))
	_case_buttons(res, panel, got)
	_case_rows(res, panel)
	_case_shake(res, panel, got)
	_case_data(res, panel)
	_case_copy(res, panel)
	_case_bind(res, host, panel, got)
	_case_fit(res, panel)
	panel.queue_free()
	await TestFixtures.frames(host)


static func _pressed(panel: EventDevPanel) -> Array[StringName]:
	var out: Array[StringName] = []
	for pos: StringName in POSITIONS:
		if (panel.pos_buttons[pos] as BevelButton).button_pressed:
			out.append(pos)
	return out


static func _case_buttons(res: Dictionary, panel: EventDevPanel, got: Dictionary) -> void:
	var found: int = 0
	for pos: StringName in POSITIONS:
		if panel.pos_buttons.get(pos) is BevelButton:
			found += 1
	TestFixtures.check(res, "dev panel has the 13 Position buttons",
		panel.pos_buttons.size() == 13 and found == 13, "%d buttons, %d wanted ids" % [panel.pos_buttons.size(), found])
	(got["pos"] as Array).clear()
	for pos: StringName in POSITIONS:
		(panel.pos_buttons[pos] as BevelButton).pressed.emit()
	TestFixtures.check(res, "a press on each Position button emits its pos", got["pos"] == POSITIONS,
		"%s" % [got["pos"]])
	(panel.pos_buttons[&"mr"] as BevelButton).pressed.emit()
	TestFixtures.check(res, "a press leaves its own button as the only one selected",
		_pressed(panel) == [&"mr"], "%s" % [_pressed(panel)])


static func _case_rows(res: Dictionary, panel: EventDevPanel) -> void:
	panel.show_row(&"intro", {"pos": "tr"})
	TestFixtures.check(res, "show_row selects the Position button of data pos",
		_pressed(panel) == [&"tr"], "%s" % [_pressed(panel)])
	TestFixtures.check(res, "show_row shows the row id",
		panel.title.text == "intro" and panel.row_id == &"intro", panel.title.text)
	panel.show_row(&"next", {})
	TestFixtures.check(res, "an absent pos selects auto", _pressed(panel) == [&"auto"], "%s" % [_pressed(panel)])
	panel.show_row(&"next", {"pos": "nowhere"})
	var text: String = panel.data_field.text
	TestFixtures.check(res, "a pos with no button selects none and stays in the data string",
		_pressed(panel).is_empty() and text == "pos=nowhere", "%s, %s" % [_pressed(panel), text])


static func _case_shake(res: Dictionary, panel: EventDevPanel, got: Dictionary) -> void:
	var slider: PixelSlider = panel.slider
	TestFixtures.check(res, "shake slider runs from 0 to 10", slider.min_value == 0.0 and slider.max_value == 10.0,
		"%s to %s" % [slider.min_value, slider.max_value])
	panel.show_row(&"intro", {"shake": "7"})
	TestFixtures.check(res, "show_row sets the slider to data shake and shows the value",
		slider.value == 7.0 and panel.level_label.text == "7", "%s, %s" % [slider.value, panel.level_label.text])
	panel.show_row(&"intro", {})
	TestFixtures.check(res, "an absent shake sets the slider to 0",
		slider.value == 0.0 and panel.level_label.text == "0", "%s, %s" % [slider.value, panel.level_label.text])
	panel.show_row(&"intro", {"shake": "15"})
	TestFixtures.check(res, "a shake above the range sets the slider to 10", slider.value == 10.0, "%s" % [slider.value])
	(got["shake"] as Array).clear()
	slider.value = 7.0
	panel.test_button.pressed.emit()
	TestFixtures.check(res, "Test emits the slider level", got["shake"] == [7], "%s" % [got["shake"]])


static func _case_data(res: Dictionary, panel: EventDevPanel) -> void:
	var field: LineEdit = panel.data_field
	panel.show_row(&"r", {"pos": "tr", "shake": "4"})
	TestFixtures.check(res, "data string holds both keys", field.text == "pos=tr;shake=4", field.text)
	panel.show_row(&"r", {"pos": "auto", "shake": "0"})
	var empty: bool = field.text == ""
	panel.show_row(&"r", {"pos": "tr", "shake": "0"})
	var only_pos: bool = field.text == "pos=tr"
	panel.show_row(&"r", {"pos": "auto", "shake": "4"})
	TestFixtures.check(res, "keys at their default are left out of the data string",
		empty and only_pos and field.text == "shake=4", "%s, %s, %s" % [empty, only_pos, field.text])
	panel.show_row(&"r", {"time": "run", "pos": "tl", "color": "red"})
	TestFixtures.check(res, "other keys of the row are kept in sheet order",
		field.text == "time=run;pos=tl;color=red", field.text)
	(panel.pos_buttons[&"br"] as BevelButton).pressed.emit()
	TestFixtures.check(res, "a press changes the pos in place", field.text == "time=run;pos=br;color=red", field.text)
	panel.slider.value = 3.0
	panel.slider.value_changed.emit(3.0)
	TestFixtures.check(res, "a slider change adds shake and shows it",
		field.text == "time=run;pos=br;color=red;shake=3" and panel.level_label.text == "3",
		"%s, %s" % [field.text, panel.level_label.text])


static func _case_copy(res: Dictionary, panel: EventDevPanel) -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		TestFixtures.check(res, "Copy sets the clipboard text (skipped: no clipboard on this display server)", true,
			DisplayServer.get_name())
		return
	panel.show_row(&"r", {"pos": "tr", "shake": "7"})
	var saved: String = DisplayServer.clipboard_get()
	panel.copy_button.pressed.emit()
	var copied: String = DisplayServer.clipboard_get()
	DisplayServer.clipboard_set(saved)
	TestFixtures.check(res, "Copy sets the clipboard text to the data string", copied == "pos=tr;shake=7", copied)


static func _case_bind(res: Dictionary, host: Node, panel: EventDevPanel, got: Dictionary) -> void:
	var card: HintCard = (load(CARD_SCENE) as PackedScene).instantiate() as HintCard
	var shake: ScreenShake = ScreenShake.new()
	host.add_child(card)
	host.add_child(shake)
	TestFixtures.check(res, "a new panel holds no card and no shake", panel.card == null and panel.shake == null)
	panel.bind(card, shake)
	TestFixtures.check(res, "bind stores the card and the shake", panel.card == card and panel.shake == shake)
	panel.slider.value = 4.0
	(got["shake"] as Array).clear()
	panel.test_button.pressed.emit()
	TestFixtures.check(res, "Test plays the bound shake at the slider level and emits it",
		shake.reach == 4.0 * ScreenShake.PX_PER_LEVEL and got["shake"] == [4], "reach %s, %s" % [shake.reach, got["shake"]])
	card.queue_free()
	shake.queue_free()


static func _case_fit(res: Dictionary, panel: EventDevPanel) -> void:
	var need: Vector2 = panel.get_combined_minimum_size()
	var rect: Rect2 = Rect2(panel.position, panel.size)
	var inside: bool = need.x <= VIEW.x and need.y <= VIEW.y and Rect2(Vector2.ZERO, VIEW).encloses(rect)
	TestFixtures.check(res, "panel minimum size fits 1280x720 at the top left",
		inside and rect.position.x <= 16.0 and rect.position.y <= 16.0, "min %s, rect %s" % [need, rect])
	var source: String = FileAccess.get_file_as_string(SCRIPT_PATH)
	TestFixtures.check(res, "the panel script names neither DialogueRunner nor MercdaveLayer",
		source != "" and not source.contains("DialogueRunner") and not source.contains("MercdaveLayer"),
		"%d chars" % source.length())
