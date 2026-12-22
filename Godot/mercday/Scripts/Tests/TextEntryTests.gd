class_name TextEntryTests

#TextEntryDialog: key layout, charset filter, length rule with its line, and the done text.
#Run with the text-entry-tests flag.

const SCENE: String = "res://Scenes/GUI/Shared/TextEntryDialog.tscn"
const KEY_COUNT: int = 51
const DIGIT_KEY_COUNT: int = 11
const NAME_CHARSET: String = "A-Za-z0-9 _-"
const SYMBOL_ROW: String = ". , ! ? & # @ ( )"
const BOTTOM_ROW: String = "- Space _"


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	GuiFrameTests.reset_frames()
	var dialog: TextEntryDialog = (load(SCENE) as PackedScene).instantiate()
	host.add_child(dialog)
	await TestFixtures.frames(host)
	_case_layout(res, dialog)
	_case_charset_keys(res, dialog)
	await _case_charset_input(res, host, dialog)
	await _case_rule(res, host, dialog)
	await _case_open(res, host, dialog)
	await _case_case(res, host, dialog)
	dialog.queue_free()
	GuiFrameTests.reset_frames()
	await _case_runner_type(res, host)
	GuiFrameTests.reset_frames()
	return TestFixtures.summarize(res, "TEXT ENTRY")


#A type line of an event lights the entry panel, keeps the card off it and opens only the panel to the pointer.
static func _case_runner_type(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await TestFixtures.frames(host, 2)
	var layer: MercdaveLayer = hud.get_node(^"Root/MercdaveLayer") as MercdaveLayer
	var runner: DialogueRunner = layer.runner()
	runner.echo = false
	var ticking: bool = TestFixtures.hold_clock()
	EventBook.ensure_loaded()
	EventBook._rows[&"zz_entry"] = {"id": "zz_entry", "step": "", "kind": "type",
		"text": "Your name? [type]{who}[/type]", "notes": "", "data": {"min": "1", "max": "8"}}
	var node: EventNode = EventNode.new()
	node.id = &"zz_entry"
	var script: EventScript = EventScript.new()
	script.nodes = [node] as Array[EventNode]
	runner.play(script)
	for i: int in range(120):
		if runner.entry != null and runner.entry.is_visible_in_tree():
			break
		layer.card.finish_typing()
		await host.get_tree().process_frame
	await TestFixtures.frames(host, 4)
	var entry: TextEntryDialog = runner.entry
	var panel: Rect2 = entry.panel_rect() if entry != null else Rect2()
	TestFixtures.check(res, "event type: the focus lights the entry panel and the card keeps off it",
		panel.has_area() and layer.focus._target == panel and layer.shield._holes.has(panel)
			and not layer.card.get_global_rect().intersects(panel),
		"panel %s focus %s card %s" % [panel, layer.focus._target, layer.card.get_global_rect()])
	if entry != null:
		var key: Button = entry.keyboard.get_child(0).get_child(0) as Button
		var before: String = entry.text()
		var key_hit: Control = await EventShieldTests.hover(host, key.get_global_rect().get_center())
		await EventShieldTests.press_at(host, key.get_global_rect().get_center())
		var done_hit: Control = await EventShieldTests.hover(host, entry.confirm_button.get_global_rect().get_center())
		var holes: Array[Rect2] = layer.shield._holes
		var wider: bool = holes.any(func(hole: Rect2) -> bool: return hole != panel and hole.encloses(panel))
		TestFixtures.check(res, "event type: the pointer reaches a key and Done, and the panel is the only entry hole",
			key_hit == key and entry.text().length() == before.length() + 1 and done_hit == entry.confirm_button
				and not wider and holes.count(panel) == 1,
			"key %s text '%s' done %s holes %s" % [key_hit, entry.text(), done_hit, holes])
	runner.stop()
	runner.echo = true
	EventBook._loaded = false
	TestFixtures.release_clock(ticking)
	Mercdave.reset_for_tests()
	hud.queue_free()
	await TestFixtures.frames(host, 1)


static func _open(dialog: TextEntryDialog, start: String = "", limit: int = 10, allowed: String = "",
		rule: String = "") -> void:
	if dialog.visible:
		dialog.press_cancel()
	dialog.open("Name", start, limit, allowed, rule)


static func _keys(dialog: TextEntryDialog) -> PackedStringArray:
	var keys: PackedStringArray = []
	for row: Node in dialog.keyboard.get_children():
		for key: Node in row.get_children():
			keys.append((key as Button).text)
	return keys


#One string per keyboard row, the keys joined by a blank.
static func _rows(dialog: TextEntryDialog) -> PackedStringArray:
	var rows: PackedStringArray = []
	for row: Node in dialog.keyboard.get_children():
		var texts: PackedStringArray = []
		for key: Node in row.get_children():
			texts.append((key as Button).text)
		rows.append(" ".join(texts))
	return rows


#The field and the letter keys draw real lower case, and the case light follows the physical Shift and Caps Lock.
static func _case_case(res: Dictionary, host: Node, dialog: TextEntryDialog) -> void:
	_open(dialog, "", 10, NAME_CHARSET)
	await TestFixtures.frames(host, 1)
	var letter: Button = dialog._letter_buttons[0]
	TestFixtures.check(res, "the field text and the letter keys use the font with real lower case",
		dialog.text_label.get_theme_font("font") == GuiStyle.BODY and letter.get_theme_font("font") == GuiStyle.BODY,
		"%s %s" % [dialog.text_label.get_theme_font("font"), letter.get_theme_font("font")])
	var early_down: InputEventKey = TestFixtures.key_event(KEY_SHIFT, true)
	early_down.shift_pressed = true
	await TestFixtures.push_key(host, early_down)
	var early: String = dialog.case_badge.text
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_SHIFT, false))
	TestFixtures.check(res, "before any letter shows Caps Lock, a held Shift gives upper case and its release lower",
		early == "ABC" and dialog.case_badge.text == "abc", "held %s after %s" % [early, dialog.case_badge.text])
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_A, true, 65))
	var chip_on: bool = dialog.caps_chip.visible
	var upper: bool = letter.text == letter.text.to_upper()
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_CAPSLOCK, true))
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_CAPSLOCK, false))
	var chip_off: bool = not dialog.caps_chip.visible
	var lower: bool = letter.text == letter.text.to_lower()
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_A, true, 97))
	TestFixtures.check(res, "an upper letter with no Shift lights CAPS and upper faces; Caps Lock turns both off",
		chip_on and upper and chip_off and lower and dialog.text() == "Aa", "chip %s/%s faces %s/%s text '%s'" % [chip_on,
			chip_off, upper, lower, dialog.text()])
	var shift_down: InputEventKey = TestFixtures.key_event(KEY_SHIFT, true)
	shift_down.shift_pressed = true
	await TestFixtures.push_key(host, shift_down)
	var held: String = dialog.case_badge.text
	var lit: bool = dialog._shift_button.get_theme_stylebox("normal") == TextEntryDialog.KEY_ON_STYLE
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_SHIFT, false))
	TestFixtures.check(res, "a held Shift lights the Shift key and the ABC badge until it is let go",
		held == "ABC" and lit and dialog.case_badge.text == "abc"
		and dialog._shift_button.get_theme_stylebox("normal") != TextEntryDialog.KEY_ON_STYLE,
		"held %s lit %s after %s" % [held, lit, dialog.case_badge.text])
	dialog.caps_chip.visible = true
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	var bad: Array[String] = []
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160)]:
		window.size = screen
		await TestFixtures.frames(host, 2)
		var field: Rect2 = dialog.case_badge.get_parent_control().get_parent_control().get_global_rect()
		var text_rect: Rect2 = dialog.text_label.get_global_rect()
		for light: Control in [dialog.case_badge, dialog.caps_chip]:
			var own: Rect2 = light.get_global_rect()
			if not field.encloses(own) or own.intersects(text_rect):
				bad.append("%s %s field %s text %s at %s" % [light.name, own, field, text_rect, screen])
	window.size = kept
	dialog.caps_chip.visible = false
	TestFixtures.check(res, "the case badge and the CAPS light sit inside the field clear of the text at 1x and 4K",
		bad.is_empty(), "; ".join(bad))


static func _type(dialog: TextEntryDialog, chars: String) -> void:
	for i: int in chars.length():
		dialog.press_key(chars.substr(i, 1))


static func _case_layout(res: Dictionary, dialog: TextEntryDialog) -> void:
	_open(dialog)
	var rows: PackedStringArray = _rows(dialog)
	TestFixtures.check(res, "no charset builds the full key count", _keys(dialog).size() == KEY_COUNT,
		"keys %d" % _keys(dialog).size())
	TestFixtures.check(res, "bottom row reads dash, Space, underscore", rows[-1] == BOTTOM_ROW,
		"row '%s'" % rows[-1])
	TestFixtures.check(res, "the symbol keys sit on row five", rows.size() == 6 and rows[4] == SYMBOL_ROW,
		"rows %s" % str(rows))


static func _case_charset_keys(res: Dictionary, dialog: TextEntryDialog) -> void:
	_open(dialog, "", 10, "0-9")
	var keys: PackedStringArray = _keys(dialog)
	TestFixtures.check(res, "a charset leaves out the keys that do not match",
		keys.size() == DIGIT_KEY_COUNT and not keys.has("Q") and not keys.has("-"), "keys %d" % keys.size())
	TestFixtures.check(res, "a row left without keys is not built", _rows(dialog).size() == 2,
		"rows %s" % str(_rows(dialog)))
	TestFixtures.check(res, "Space key absent when the charset has no space", not keys.has("Space"),
		"keys %d" % keys.size())
	TestFixtures.check(res, "Shift key absent when the charset has no letter", not keys.has("Shift"),
		"keys %d" % keys.size())
	_open(dialog, "", 10, NAME_CHARSET)
	keys = _keys(dialog)
	TestFixtures.check(res, "Space key present when the charset holds a space", keys.has("Space"),
		"keys %d" % keys.size())
	TestFixtures.check(res, "Shift key present when letters have both cases", keys.has("Shift"),
		"keys %d" % keys.size())
	_open(dialog, "", 10, "a-z")
	keys = _keys(dialog)
	TestFixtures.check(res, "a letter key shows the one case the charset allows",
		keys.has("q") and not keys.has("Q"), "keys %d" % keys.size())
	TestFixtures.check(res, "Shift key absent when only one case is allowed", not keys.has("Shift"),
		"keys %d" % keys.size())


static func _case_charset_input(res: Dictionary, host: Node, dialog: TextEntryDialog) -> void:
	_open(dialog, "", 10, "0-9")
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_NONE, true, 65))
	dialog.press_key("A")
	TestFixtures.check(res, "typed key outside the charset is dropped", dialog.text() == "",
		"text '%s'" % dialog.text())
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_NONE, true, 55))
	TestFixtures.check(res, "typed key inside the charset is kept", dialog.text() == "7",
		"text '%s'" % dialog.text())
	dialog.press_key("8")
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_BACKSPACE))
	TestFixtures.check(res, "Backspace works with a charset", dialog.text() == "7", "text '%s'" % dialog.text())
	_open(dialog, "a1-b2 c", 10, "a-z")
	TestFixtures.check(res, "start value characters outside the charset are removed", dialog.text() == "abc",
		"text '%s'" % dialog.text())
	_open(dialog, "", 10, "a-z")
	dialog.press_key("Q")
	TestFixtures.check(res, "a letter key types the one case the charset allows", dialog.text() == "q",
		"text '%s'" % dialog.text())


static func _case_rule(res: Dictionary, host: Node, dialog: TextEntryDialog) -> void:
	var dones := TestFixtures.count_signal(dialog.done)
	_open(dialog, "12", 18, "", "3..18")
	TestFixtures.check(res, "a text under the rule minimum disables confirm", dialog.confirm_button.disabled,
		"disabled %s" % dialog.confirm_button.disabled)
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_ENTER))
	TestFixtures.check(res, "Enter under the rule minimum confirms nothing", dialog.visible and dones.count == 0,
		"visible %s done %d" % [dialog.visible, dones.count])
	dialog.press_key("3")
	TestFixtures.check(res, "a text that reaches the minimum enables confirm", not dialog.confirm_button.disabled,
		"disabled %s" % dialog.confirm_button.disabled)
	_open(dialog, "  1  ", 18, "", "3..18")
	TestFixtures.check(res, "the trimmed length decides the minimum", dialog.confirm_button.disabled,
		"disabled %s" % dialog.confirm_button.disabled)
	_open(dialog, "", 64, "", "3..5")
	_type(dialog, "1234567")
	TestFixtures.check(res, "the rule max caps the length", dialog.text() == "12345"
		and dialog.count_label.text == "5 / 5", "text '%s' count '%s'" % [dialog.text(), dialog.count_label.text])
	_open(dialog, "", 4, "", "3..18")
	_type(dialog, "123456")
	TestFixtures.check(res, "the smaller of max and length_limit wins", dialog.text() == "1234"
		and dialog.count_label.text == "4 / 4", "text '%s' count '%s'" % [dialog.text(), dialog.count_label.text])
	_open(dialog, "", 10, "", "3..18")
	var field: Node = dialog.text_label.get_parent().get_parent()
	TestFixtures.check(res, "the rule shows as one line under the field", dialog.rule_label.visible
		and dialog.rule_label.text == "3 to 18 characters" and dialog.rule_label.get_index() == field.get_index() + 1,
		"visible %s text '%s'" % [dialog.rule_label.visible, dialog.rule_label.text])
	_open(dialog, "", 10)
	TestFixtures.check(res, "an empty rule shows no rule line", not dialog.rule_label.visible,
		"visible %s" % dialog.rule_label.visible)
	_open(dialog, "", 10, "", "0..5")
	TestFixtures.check(res, "a rule minimum below one reads as one", dialog.rule_label.text == "1 to 5 characters"
		and dialog.confirm_button.disabled, "text '%s'" % dialog.rule_label.text)
	dialog.press_cancel()
	dones.stop()


static func _case_open(res: Dictionary, host: Node, dialog: TextEntryDialog) -> void:
	_open(dialog, "", 10, "0-9", "3..18")
	_open(dialog, "x", 5)
	TestFixtures.check(res, "three argument open clears the charset and the rule",
		dialog.charset == "" and dialog.rule == "" and _keys(dialog).size() == KEY_COUNT
			and not dialog.rule_label.visible and dialog.count_label.text == "1 / 5"
			and not dialog.confirm_button.disabled,
		"keys %d count '%s'" % [_keys(dialog).size(), dialog.count_label.text])
	_open(dialog, "abcdefghij", 64, "", "3..5")
	TestFixtures.check(res, "a start value is cut to the rule maximum", dialog.text() == "abcde"
		and dialog.count_label.text == "5 / 5", "text '%s' count '%s'" % [dialog.text(), dialog.count_label.text])
	var texts: Array[String] = []
	dialog.done.connect(func(t: String) -> void: texts.append(t))
	_open(dialog, " ab ", 10)
	dialog.press_confirm()
	TestFixtures.check(res, "done emits the trimmed text", texts == ["ab"] and not dialog.visible,
		"done %s visible %s" % [str(texts), dialog.visible])
	_open(dialog, "ab", 10)
	await TestFixtures.frames(host)
	var cancel_x: float = dialog.cancel_button.global_position.x
	var confirm_x: float = dialog.confirm_button.global_position.x
	TestFixtures.check(res, "confirm sits right of cancel", cancel_x < confirm_x,
		"cancel %.0f confirm %.0f" % [cancel_x, confirm_x])
	dialog.press_cancel()
