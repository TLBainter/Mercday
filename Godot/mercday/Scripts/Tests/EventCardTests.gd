class_name EventCardTests

#The MercDave card in event mode: anchored and rect placement, typing, glitch bursts, the advance input, the press
#that reaches a lit control, the typing cue, choice and wait rows and the face override, then the dev panel cases of
#EventDevCases. Run with the event-card-tests flag.

const CARD_SCENE: String = "res://Scenes/GUI/Mercdave/HintCard.tscn"
const VIEW: Vector2 = Vector2(1280, 720)
const CARD: Vector2 = Vector2(520, 160)
const LONG: String = "Welcome to the guild hall. Mind the ledgers, the mercs and the bell; every one of them bites."


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	Mercdave.reset_for_tests()
	_case_anchors(res)
	_case_rects(res)
	_case_avoid(res)
	await _case_refit(res, host)
	var card: HintCard = (load(CARD_SCENE) as PackedScene).instantiate() as HintCard
	host.add_child(card)
	await TestFixtures.frames(host)
	var got: Dictionary = {"advanced": 0, "choice": [], "cue": 0}
	card.advanced.connect(func() -> void: got["advanced"] += 1)
	card.choice.connect(func(label: String) -> void: (got["choice"] as Array).append(label))
	card.type_cue = func() -> void: got["cue"] += 1
	await _case_mode(res, host, card)
	await _case_typing(res, host, card, got)
	_case_advance(res, card, got)
	_case_pass_through(res, card)
	_case_cue(res, card, got)
	await _case_inputs(res, host, card, got)
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160)]:
		await _case_click_sound(res, host, card, got, screen)
	_case_glitch(res, card)
	_case_face(res, card)
	_case_line_cue(res, card)
	_case_hover_face(res, card)
	_case_warp(res, card)
	await EventDevCases.run(res, host)
	card.queue_free()
	await TestFixtures.frames(host)
	Mercdave.reset_for_tests()
	return TestFixtures.summarize(res, "EVENT CARD")


#A fresh card whose first line shows a wait hint settles back to its minimum height.
static func _case_refit(res: Dictionary, host: Node) -> void:
	var card: HintCard = (load(CARD_SCENE) as PackedScene).instantiate() as HintCard
	host.add_child(card)
	await TestFixtures.frames(host)
	var line: EventLine = _line("Type a name for the guild.")
	line.click = &"name"
	card.show_line(line, 1, "Click the name field")
	card.finish_typing()
	await TestFixtures.frames(host)
	TestFixtures.check(res, "card with a fresh wait hint shrinks to its minimum height",
		is_equal_approx(card.size.y, card.get_combined_minimum_size().y) and card.wait_label.visible,
		"size %s min %s" % [card.size, card.get_combined_minimum_size()])
	card.queue_free()
	await TestFixtures.frames(host)


static func _line(text: String, choices: PackedStringArray = PackedStringArray()) -> EventLine:
	var line := EventLine.new()
	line.segments.append({"text": text, "glitch": &""})
	line.choices = choices
	return line


static func _area() -> Rect2:
	return CardPlacement.band(VIEW)


static func _place(pos: StringName, pos_rect: Rect2 = Rect2(), marks: Array[Rect2] = [], current: int = -1) -> Rect2:
	return CardPlacement.place(CARD.y, Rect2(), marks, current, [], _area(), pos, pos_rect, CARD.x)


static func _near(a: float, b: float) -> bool:
	return absf(a - b) <= 1.0


static func _case_anchors(res: Dictionary) -> void:
	var area: Rect2 = _area()
	var xs: Dictionary = {"l": 16.0, "c": (VIEW.x - CARD.x) * 0.5, "r": VIEW.x - 16.0 - CARD.x}
	var ys: Dictionary = {"t": 16.0, "m": (area.size.y - CARD.y) * 0.5, "b": area.end.y - 8.0 - CARD.y}
	for pos: String in ["tl", "tc", "tr", "ml", "c", "mr", "bl", "bc", "br"]:
		var row: String = "m" if pos == "c" else pos.substr(0, 1)
		var col: String = "c" if pos == "c" else pos.substr(1, 1)
		var rect: Rect2 = _place(StringName(pos))
		TestFixtures.check(res, "anchor %s sits at its rule at 1280x720" % pos, _near(rect.position.x, xs[col])
			and _near(rect.position.y, ys[row]) and rect.size == CARD, "%s, band %s" % [rect, area])


#Cards beside a top left target with a panel to its right, over a menu grid, and beside a target inside its panel
#with a side panel shown; then a list whose last rect covers the band, which is let go while the panel stays avoided.
static func _case_avoid(res: Dictionary) -> void:
	var area: Rect2 = _area()
	var view: Rect2 = Rect2(Vector2.ZERO, VIEW)
	var side: Rect2 = Rect2(398, 12, 484, 231)
	var grid: Rect2 = Rect2(382, 90, 516, 516)
	var held: Rect2 = Rect2(190, 151, 900, 341)
	var left: Rect2 = Rect2(14, 14, 320, 616)
	var cases: Array[Array] = [
		["beside panel", Rect2(20, 20, 56, 56), [side] as Array[Rect2]],
		["menu grid", Rect2(), [grid] as Array[Rect2]],
		["holding panel", Rect2(966, 430, 102, 40), [held, left] as Array[Rect2]],
	]
	for setup: Array in cases:
		var target: Rect2 = setup[1]
		var avoid: Array[Rect2] = setup[2]
		var marks: Array[Rect2] = []
		if target.has_area():
			marks.append(target)
		var rect: Rect2 = CardPlacement.place(105.0, Rect2(), marks, marks.size() - 1, [], area, &"", Rect2(),
			HintCard.EVENT_W, avoid, view)
		var clear: bool = not rect.intersects(target) and avoid.all(func(r: Rect2) -> bool: return not rect.intersects(r))
		TestFixtures.check(res, "the %s card clears its target and every avoid rect" % setup[0],
			clear and rect.has_area() and view.encloses(rect), "%s" % rect)
	var crowded: Array[Rect2] = [side, area]
	var marks: Array[Rect2] = [Rect2(20, 20, 56, 56)]
	var rect: Rect2 = CardPlacement.place(105.0, Rect2(), marks, 0, [], area, &"", Rect2(), HintCard.EVENT_W, crowded,
		view)
	TestFixtures.check(res, "an avoid rect no card can clear is let go while the panel before it stays clear",
		not rect.intersects(side) and not rect.intersects(marks[0]), "%s" % rect)


static func _case_rects(res: Dictionary) -> void:
	var area: Rect2 = _area()
	var time_in: Rect2 = Rect2(1000, 300, 200, 40)
	var rect: Rect2 = _place(&"time", time_in)
	TestFixtures.check(res, "time rect in the band places the card off it and inside the area",
		not rect.intersects(time_in) and area.encloses(rect), "%s" % rect)
	var time_bar: Rect2 = Rect2(1060, area.end.y + 4.0, 200, 40)
	rect = _place(&"time", time_bar)
	TestFixtures.check(res, "time rect on the bottom bar places the card above it inside the area",
		not rect.intersects(time_bar) and area.encloses(rect), "%s" % rect)
	var guild: Rect2 = Rect2(100, 100, 200, 60)
	rect = _place(&"guild", guild)
	TestFixtures.check(res, "guild rect places the card off it and inside the area",
		not rect.intersects(guild) and area.encloses(rect), "%s" % rect)
	var marks: Array[Rect2] = [Rect2(600, 300, 80, 30)]
	TestFixtures.check(res, "time with an empty rect equals auto", _place(&"time", Rect2(), marks, 0)
		== _place(&"auto", Rect2(), marks, 0), "%s" % _place(&"time", Rect2(), marks, 0))
	TestFixtures.check(res, "an unknown pos equals bc", _place(&"zz") == CardPlacement.anchor(&"bc", CARD, area),
		"%s" % _place(&"zz"))
	var box: Rect2 = Rect2(300, 120, 400, 300)
	var same: bool = true
	for setup: Array in [[Rect2(), marks, 0], [box, marks, 0], [Rect2(), [] as Array[Rect2], -1]]:
		var case_marks: Array[Rect2] = setup[1]
		var six: Rect2 = CardPlacement.place(CARD.y, setup[0], case_marks, setup[2], [], area)
		var nine: Rect2 = CardPlacement.place(CARD.y, setup[0], case_marks, setup[2], [], area, &"", Rect2(), 0.0)
		same = same and six == nine
	TestFixtures.check(res, "the six argument call equals the nine argument call with defaults", same)
	rect = _place(&"auto", Rect2(), marks, 0)
	TestFixtures.check(res, "width 520 gives a 520 wide rect", is_equal_approx(rect.size.x, 520.0), "%s" % rect)


static func _case_mode(res: Dictionary, host: Node, card: HintCard) -> void:
	var ids: Array[StringName] = MercdaveScopeCases.fresh_ids(2)
	var row: Dictionary = HintBook.row(ids[0])
	var had: bool = row.has("more")
	var kept: Variant = row.get("more", "")
	row["more"] = "more text"
	Mercdave.current = ids[0]
	Mercdave.marks = ids
	Mercdave._next = 1
	Mercdave.showing_more = false
	card.fill()
	var hint_title: String = card.title.text
	TestFixtures.check(res, "the hint shows Tell Me More and Next Hint before event mode", card.tell_more.visible
		and card.next_hint.visible)
	card.set_event_mode(true)
	await TestFixtures.frames(host)
	TestFixtures.check(res, "event mode keeps the hint title", card.title.text == hint_title, card.title.text)
	TestFixtures.check(res, "event mode sets the minimum width to 520", card.custom_minimum_size.x == HintCard.EVENT_W,
		"%.0f" % card.custom_minimum_size.x)
	TestFixtures.check(res, "event mode hides Text and shows EventText", not card.body.visible and card.event_text.visible)
	TestFixtures.check(res, "event mode hides Tell Me More and Next Hint", not card.tell_more.visible
		and not card.next_hint.visible)
	card.show_line(_line("Step label line."), 3)
	TestFixtures.check(res, "the title row carries Step 3", card.step.visible and card.step.text == "Step 3",
		card.step.text)
	card.set_event_mode(false)
	await TestFixtures.frames(host)
	TestFixtures.check(res, "hint mode restores the minimum width of 384", card.custom_minimum_size.x == 384.0,
		"%.0f" % card.custom_minimum_size.x)
	TestFixtures.check(res, "hint mode shows Text and hides EventText", card.body.visible and not card.event_text.visible)
	TestFixtures.check(res, "hint mode restores Tell Me More and Next Hint", card.tell_more.visible
		and card.next_hint.visible)
	if had:
		row["more"] = kept
	else:
		row.erase("more")
	Mercdave.reset_for_tests()
	card.fill()
	TestFixtures.check(res, "hint mode drops the line", not card.is_typing() and card.event_text.text.is_empty()
		and card.ok.visible)


static func _case_typing(res: Dictionary, host: Node, card: HintCard, got: Dictionary) -> void:
	card.show_line(_line(LONG), 1)
	var start: int = card.event_text.visible_characters
	card._process(HintCard.TYPE_TICK_S)
	var one: int = card.event_text.visible_characters
	card._process(HintCard.TYPE_TICK_S)
	TestFixtures.check(res, "each typing tick shows 2 more characters", start == 0 and one == 2
		and card.event_text.visible_characters == 4, "%d %d %d" % [start, one, card.event_text.visible_characters])
	var was_typing: bool = card.is_typing()
	got["advanced"] = 0
	card.ok.pressed.emit()
	TestFixtures.check(res, "is_typing is true while typing and false after", was_typing and not card.is_typing())
	TestFixtures.check(res, "Ok while typing shows every character and emits nothing",
		card.event_text.visible_characters == -1 and got["advanced"] == 0, "advanced %d" % got["advanced"])
	card.ok.pressed.emit()
	TestFixtures.check(res, "Ok after typing emits advanced once", got["advanced"] == 1, "%d" % got["advanced"])
	card.show_line(_line(LONG), 2)
	card.finish_typing()
	TestFixtures.check(res, "finish_typing shows the whole line", card.event_text.visible_characters == -1
		and not card.is_typing())
	got["advanced"] = 0
	await TestFixtures.push_key(host, TestFixtures.key_event(KEY_ENTER))
	TestFixtures.check(res, "Enter after typing acts as Ok", got["advanced"] == 1, "%d" % got["advanced"])
	card.show_line(_line(LONG), 3)
	await TestFixtures.frames(host)
	var typing_h: float = card.size.y
	card.finish_typing()
	await TestFixtures.frames(host)
	TestFixtures.check(res, "the card height is the same while typing and after", is_equal_approx(typing_h, card.size.y),
		"%.1f then %.1f" % [typing_h, card.size.y])


static func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	return event


static func _mouse_at(at: Vector2) -> InputEventMouseButton:
	var event: InputEventMouseButton = _mouse(MOUSE_BUTTON_LEFT)
	event.position = at
	return event


static func _waiting(text: String) -> EventLine:
	var line: EventLine = _line(text)
	line.click = &"name"
	return line


static func _body(card: HintCard) -> Vector2:
	return card.get_global_rect().position + Vector2(6, 6)


static func _case_advance(res: Dictionary, card: HintCard, got: Dictionary) -> void:
	card.show_line(_line(LONG), 1)
	var took: bool = card.take_press(_mouse_at(_body(card)))
	TestFixtures.check(res, "a press on the card body while typing finishes typing and is handled",
		took and not card.is_typing())
	got["advanced"] = 0
	took = card.take_press(TestFixtures.key_event(KEY_SPACE))
	TestFixtures.check(res, "Space after typing on an Ok line emits advanced once and is handled",
		took and got["advanced"] == 1, "advanced %d" % got["advanced"])
	card.show_line(_line(LONG), 2)
	card.finish_typing()
	got["advanced"] = 0
	for keycode: Key in [KEY_ESCAPE, KEY_ALT, KEY_A, KEY_TAB]:
		took = card.take_press(TestFixtures.key_event(keycode))
		TestFixtures.check(res, "key %s on an Ok line passes and does not advance" % OS.get_keycode_string(keycode),
			not took and got["advanced"] == 0, "took %s advanced %d" % [took, got["advanced"]])
	var alt_enter: InputEventKey = TestFixtures.key_event(KEY_ENTER)
	alt_enter.alt_pressed = true
	took = card.take_press(alt_enter)
	TestFixtures.check(res, "Alt+Enter on an Ok line passes and does not advance", not took and got["advanced"] == 0)
	took = card.take_press(_mouse_at(Vector2(1200, 700)))
	TestFixtures.check(res, "a press outside the card on an Ok line passes and does not advance",
		not took and got["advanced"] == 0)
	took = card.take_press(TestFixtures.key_event(KEY_ENTER))
	TestFixtures.check(res, "Enter on an Ok line advances", took and got["advanced"] == 1)
	card.show_line(_line("Pick one.", PackedStringArray(["Yes", "No"])), 3)
	card.finish_typing()
	got["advanced"] = 0
	(got["choice"] as Array).clear()
	took = card.take_press(TestFixtures.key_event(KEY_SPACE))
	TestFixtures.check(res, "Space on a choice line after typing passes and emits nothing", not took
		and got["advanced"] == 0 and (got["choice"] as Array).is_empty())
	card.show_line(_line(LONG), 4)
	var echo: InputEventKey = TestFixtures.key_event(KEY_SPACE)
	echo.echo = true
	took = card.take_press(echo)
	TestFixtures.check(res, "a key echo does nothing", not took and card.is_typing())
	took = card.take_press(_mouse(MOUSE_BUTTON_WHEEL_DOWN))
	TestFixtures.check(res, "a wheel press does nothing", not took and card.is_typing())
	card.finish_typing()


static func _case_pass_through(res: Dictionary, card: HintCard) -> void:
	var elsewhere: Vector2 = Vector2(1200, 700)
	card.show_line(_waiting(LONG), 1)
	var took: bool = card.take_press(_mouse_at(elsewhere))
	TestFixtures.check(res, "a press outside the card while a waiting line types finishes typing and passes",
		not took and not card.is_typing(), "took %s" % took)
	card.show_line(_line(LONG), 2)
	took = card.take_press(_mouse_at(elsewhere))
	TestFixtures.check(res, "a press outside the card while an Ok line types passes and leaves the typing",
		not took and card.is_typing(), "took %s" % took)
	card.finish_typing()
	took = card.take_press(_mouse_at(card.ok.get_global_rect().get_center()))
	TestFixtures.check(res, "a press on Ok is left to the button", not took, "took %s" % took)
	card.clear_line()
	took = card.take_press(_mouse_at(_body(card)))
	var key_took: bool = card.take_press(TestFixtures.key_event(KEY_SPACE))
	TestFixtures.check(res, "a cleared line takes no press and no key and hides Ok", not took and not key_took
		and not card.ok.visible, "took %s key %s" % [took, key_took])
	var order: Array[String] = []
	for labels: PackedStringArray in [PackedStringArray(["Send Them", "Go Back"]),
			PackedStringArray(["Go Back", "Send Them"]), PackedStringArray(["Yes", "No"])]:
		card.show_line(_line("Pick one.", labels), 3)
		var shown: PackedStringArray = PackedStringArray()
		for button: Node in card.choices.get_children():
			shown.append((button as BevelButton).text)
		order.append(" ".join(shown))
	TestFixtures.check(res, "negative choices sit left in either sheet order",
		order == ["Go Back Send Them", "Go Back Send Them", "No Yes"], "%s" % [order])
	card.show_line(_line(LONG), 7)
	card.finish_typing()


static func _case_cue(res: Dictionary, card: HintCard, got: Dictionary) -> void:
	var library: SoundLibrary = GameSfx.config.mercdave_type if GameSfx.config != null else null
	var wav: AudioStreamWAV = library.sounds[0] as AudioStreamWAV if library != null and not library.sounds.is_empty() \
		else null
	TestFixtures.check(res, "mercdave_type is a library of a 44.1 kHz AudioStreamWAV", wav != null
		and wav.mix_rate == 44100, "%s" % wav)
	card.show_line(_line(LONG), 1)
	got["cue"] = 0
	for _i: int in 3:
		card._process(HintCard.TYPE_TICK_S)
	card._process(HintCard.TYPE_TICK_S * 0.5)
	TestFixtures.check(res, "the typing cue plays once per tick that adds characters", got["cue"] == 3,
		"%d cues" % got["cue"])
	card.finish_typing()
	for _i: int in 3:
		card._process(HintCard.TYPE_TICK_S)
	TestFixtures.check(res, "no typing cue after finish_typing", got["cue"] == 3, "%d cues" % got["cue"])


#Real presses on Ok and on a choice go through the button path, so the MercDave click plays on each.
static func _case_click_sound(res: Dictionary, host: Node, card: HintCard, got: Dictionary, screen: Vector2i) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	var heard: SoundTests.PlayLog = SoundTests.PlayLog.new()
	var click: SoundLibrary = UiSfx.config.mercdave_click
	card.show_line(_line(LONG), 1)
	await TestFixtures.frames(host, 4)
	AudioManager.played.connect(heard.record)
	got["advanced"] = 0
	await EventShieldTests.press_at(host, card.ok.get_global_rect().get_center())
	var first: int = heard.hits(click)
	var typing_press: bool = not card.is_typing() and got["advanced"] == 0 and first == 1
	await EventShieldTests.press_at(host, card.ok.get_global_rect().get_center())
	var ok_press: bool = got["advanced"] == 1 and heard.hits(click) == 2
	card.show_line(_line(LONG, PackedStringArray(["Yes", "No"])), 2)
	await TestFixtures.frames(host, 2)
	(got["choice"] as Array).clear()
	var yes: Control = null
	for button: Node in card.choices.get_children():
		if (button as BevelButton).text == "Yes":
			yes = button as Control
	if yes != null:
		await EventShieldTests.press_at(host, yes.get_global_rect().get_center())
	var choice_typing: bool = not card.is_typing() and (got["choice"] as Array).is_empty()
	if yes != null:
		await EventShieldTests.press_at(host, yes.get_global_rect().get_center())
	var picked: Array = (got["choice"] as Array).duplicate()
	AudioManager.played.disconnect(heard.record)
	window.size = kept
	await TestFixtures.frames(host, 2)
	var at: String = "%dx%d" % [screen.x, screen.y]
	TestFixtures.check(res, "a real press on Ok clicks, finishes the typing, then clicks and advances once at %s" % at,
		typing_press and ok_press, "typing %s ok %s advanced %d clicks %d then %d" % [typing_press, ok_press,
			got["advanced"], first, heard.hits(click)])
	TestFixtures.check(res, "a real press on a choice finishes the typing, the next one picks it with a click at %s" % at,
		choice_typing and picked == ["Yes"] and heard.hits(click) == 4, "typing %s picked %s clicks %d" % [choice_typing,
			picked, heard.hits(click)])


static func _case_inputs(res: Dictionary, host: Node, card: HintCard, got: Dictionary) -> void:
	card.show_line(_line(LONG, PackedStringArray(["Yes", "No"])), 1)
	var buttons: Array[Node] = card.choices.get_children()
	var enabled: bool = buttons.size() == 2
	for button: Node in buttons:
		enabled = enabled and not (button as BevelButton).disabled
	TestFixtures.check(res, "choice buttons are enabled while the line types", enabled and card.is_typing())
	card.finish_typing()
	await TestFixtures.frames(host)
	var first: BevelButton = null
	var second: BevelButton = null
	for button: Node in card.choices.get_children():
		if (button as BevelButton).text == "Yes":
			first = button as BevelButton
		elif (button as BevelButton).text == "No":
			second = button as BevelButton
	TestFixtures.check(res, "two choices give two buttons with the first option on the right", first != null
		and second != null and first.global_position.x > second.global_position.x and not card.ok.visible)
	(got["choice"] as Array).clear()
	if first != null:
		first.pressed.emit()
	TestFixtures.check(res, "a choice button emits its label", got["choice"] == ["Yes"], str(got["choice"]))
	var click: EventLine = _line("Open the menu.")
	click.click = &"menu_open"
	card.show_line(click, 2, "Press the menu button")
	TestFixtures.check(res, "a click line shows no Ok and shows the wait hint", not card.ok.visible
		and card.wait_label.visible and card.wait_label.text == "Press the menu button" and not card.choices.visible)
	var typed: EventLine = _line("Name the guild.")
	typed.type_var = &"guild"
	card.show_line(typed, 3)
	TestFixtures.check(res, "a type line shows no Ok", not card.ok.visible and not card.choices.visible)


static func _case_glitch(res: Dictionary, card: HintCard) -> void:
	var line: EventLine = _line("Hello ")
	line.segments.append({"text": "wild text", "glitch": &"brief"})
	card.show_line(line, 1)
	card.finish_typing()
	card._process(0.01)
	var burst: String = card.event_text.text
	TestFixtures.check(res, "a brief glitch segment scrambles once typed and keeps its length and spaces",
		burst != line.plain() and burst.length() == line.plain().length() and burst.begins_with("Hello ")
		and burst[10] == " ", burst)
	card._process(HintCard.GLITCH_S + 0.05)
	var after: String = card.event_text.text
	card._process(HintCard.GLITCH_EVERY_S)
	TestFixtures.check(res, "a brief glitch burst ends and does not repeat", after == line.plain()
		and card.event_text.text == line.plain(), "%s / %s" % [after, card.event_text.text])
	var steady: EventLine = _line("Again ")
	steady.segments.append({"text": "and again", "glitch": &"continuous"})
	card.show_line(steady, 2)
	card.finish_typing()
	card._process(0.01)
	card._process(HintCard.GLITCH_S + 0.05)
	var calm: String = card.event_text.text
	card._process(HintCard.GLITCH_EVERY_S)
	TestFixtures.check(res, "a continuous glitch segment bursts again a second later", calm == steady.plain()
		and card.event_text.text != steady.plain(), "%s / %s" % [calm, card.event_text.text])


static func _case_face(res: Dictionary, card: HintCard) -> void:
	var line: EventLine = _line("Faces.")
	line.face = -3
	card.show_line(line, 1)
	TestFixtures.check(res, "a line face overrides the shown level", card.face.level() == -3, "%d" % card.face.level())
	card.face.set_level_override(MercdaveFace.LEVEL_CLEAR)
	TestFixtures.check(res, "level 99 clears the face override", card.face.level() == Mercdave.face_level(),
		"%d" % card.face.level())
	line.face = 4
	card.show_line(line, 2)
	card.set_event_mode(false)
	TestFixtures.check(res, "event mode off clears the face override", card.face.level() == Mercdave.face_level(),
		"%d" % card.face.level())


#Each event line plays the line cue once, and a step name shows in place of the step number.
static func _case_line_cue(res: Dictionary, card: HintCard) -> void:
	var kept: Callable = card.line_cue
	var cues: Array[int] = [0]
	card.line_cue = func() -> void: cues[0] += 1
	card.show_line(_line("One."), 7)
	var numbered: String = card.step.text
	card.show_line(_line("Two."), 7, "", "42")
	TestFixtures.check(res, "line cue: one cue per event line", cues[0] == 2, "%d" % cues[0])
	TestFixtures.check(res, "step: a step name replaces the step number", numbered == "Step 7"
		and card.step.text == "Step 42", "%s / %s" % [numbered, card.step.text])
	card.line_cue = kept


#Hover lifts a positive line face to the hover face; a scold or a negative face keeps the line face.
static func _case_hover_face(res: Dictionary, card: HintCard) -> void:
	var line: EventLine = _line("Hover.")
	line.face = 2
	card.show_line(line, 1)
	card.face.hovered = true
	var lifted: int = card.face.level()
	card.face.scolding = true
	var scold: int = card.face.level()
	card.face.scolding = false
	card.face.hovered = false
	TestFixtures.check(res, "face: hover shows the hover face, a scold keeps the line face",
		lifted == MercdaveFace.HOVER_FACE and scold == 2, "hover %d scold %d" % [lifted, scold])


#In event mode the pointer warps once per line; a card that moves under the same line does not warp again.
static func _case_warp(res: Dictionary, card: HintCard) -> void:
	card.show_line(_line("Warp."), 1)
	card._aim_now()
	var first: int = card.aim_count
	var kept: Vector2 = card.global_position
	card.global_position = kept + Vector2(3, 2)
	card._aim_now()
	var moved: int = card.aim_count
	card.global_position = kept
	card.show_line(_line("Warp again."), 2)
	card._aim_now()
	TestFixtures.check(res, "warp: a moved card keeps the aim and a new line aims once more",
		moved == first and card.aim_count == first + 1, "first %d moved %d next %d" % [first, moved, card.aim_count])
