class_name SettingsDialogCases extends RefCounted
#The settings window: tab row, row tree, picks, captions, Restore defaults, Esc order, the display rows and the Game
#Menu tab. Runs on a scratch settings file through SettingsTests.

const DIALOG: String = "res://Scenes/GUI/Shared/SettingsDialog.tscn"
const ACCESSORS: Array[Array] = [["water_quality_dropdown", &"water"], ["quality_dropdown", &"terrain"],
	["light_quality_dropdown", &"light_q"], ["particles_dropdown", &"par_a"], ["view_distance_dropdown", &"view_distance"],
	["weather_dropdown", &"atm_q"], ["ambience_volume_slider", &"mapa"], ["music_volume_slider", &"music"]]
const SCREEN: Vector2 = Vector2(1280, 720)


static func run(res: Dictionary, host: Node) -> void:
	SettingsTests._use("dialog")
	var dialog: SettingsDialog = (load(DIALOG) as PackedScene).instantiate() as SettingsDialog
	host.add_child(dialog)
	await host.get_tree().process_frame
	dialog.open_on(&"graphics", false)
	await host.get_tree().process_frame
	_tabs(res, dialog)
	_tree(res, dialog)
	_picks(res, dialog)
	_volumes(res, dialog)
	_restore(res, dialog)
	_esc(res, dialog)
	_display(res, dialog)
	dialog.open_on(&"game_menu", true)
	await host.get_tree().process_frame
	_game_menu(res, dialog)
	_sources(res)
	dialog.close()
	dialog.queue_free()
	await host.get_tree().process_frame


static func _tabs(res: Dictionary, dialog: SettingsDialog) -> void:
	var strip: TabStrip = dialog.strip
	TestFixtures.check(res, "dialog title and the main menu note",
		dialog.title_text() == "Customize MercDay" and dialog._place.text == "Main menu", dialog.title_text())
	TestFixtures.check(res, "tab row is one TabStrip with three keys out of game",
		strip != null and strip.keys == SettingsDialog.TABS and strip.buttons().size() == 3, str(strip.keys))
	TestFixtures.check(res, "game_menu is null out of game", dialog.game_menu() == null)
	var picks: Array[String] = [Icons.pick("monitor", ""), Icons.pick("speaker", ""), Icons.pick("customize", "")]
	var icons_ok: bool = dialog.tab_button(&"graphics").icon_id == picks[0] \
		and dialog.tab_button(&"audio").icon_id == picks[1] \
		and dialog.tab_button(&"configuration").icon_id == picks[2] \
		and strip.label_always == picks.has("")
	TestFixtures.check(res, "tab icons go through Icons.pick with labels shown while an icon is missing", icons_ok,
		str([dialog.tab_button(&"graphics").icon_id, dialog.tab_button(&"audio").icon_id,
		dialog.tab_button(&"configuration").icon_id, picks, strip.label_always]))
	dialog.show_tab(&"audio")
	var shown: Array[StringName] = []
	for tab: StringName in SettingsDialog.TABS:
		if dialog.page(tab).visible:
			shown.append(tab)
	TestFixtures.check(res, "a tab switch shows one page", shown == [&"audio"] and dialog.active_tab() == &"audio",
		str(shown))
	dialog.show_tab(&"graphics")
	var box: Control = dialog.box
	TestFixtures.check(res, "panel is 920 wide and fits 1280x720",
		box.size.x <= SCREEN.x and box.size.y <= SCREEN.y and is_equal_approx(dialog.box_width, 920.0)
			and is_equal_approx(box.custom_minimum_size.y, SettingsDialog.BOX_HEIGHT), str(box.size))


static func _tree(res: Dictionary, dialog: SettingsDialog) -> void:
	var missing: Array[String] = []
	var indent_off: Array[String] = []
	for def: Dictionary in SettingDefs.ROWS:
		var r: SettingRow = dialog.row(def.key)
		if r == null or not dialog.page(def.tab).is_ancestor_of(r):
			missing.append(String(def.key))
		elif not is_equal_approx(r._indent.custom_minimum_size.x, SettingRow.indent_width(SettingsDialog._depth(def))):
			indent_off.append(String(def.key))
	TestFixtures.check(res, "one row per SettingDefs row on its tab", missing.is_empty(), str(missing))
	TestFixtures.check(res, "rows indent 8 + 28 per depth", indent_off.is_empty(), str(indent_off))
	TestFixtures.check(res, "terrain sits two levels deep",
		is_equal_approx(dialog.row(&"terrain")._indent.custom_minimum_size.x, 64.0))
	var map: SettingRow = dialog.row(&"map")
	map.set_expanded(false, true)
	var hidden: bool = not dialog.row(&"terrain").visible and not dialog.row(&"water").visible
	map.set_expanded(true, true)
	TestFixtures.check(res, "a closed caret hides the rows below it and opens them again",
		map.has_caret() and hidden and dialog.row(&"terrain").visible, "hidden %s" % hidden)
	var off: Array[String] = []
	for key: StringName in SettingsTests.UNBACKED:
		var r: SettingRow = dialog.row(key)
		var tip: String = r.control().tooltip_text if r.control() != null else SettingRow.UNBACKED_TIP
		if r.enabled or r.tooltip_text != SettingRow.UNBACKED_TIP or tip != SettingRow.UNBACKED_TIP:
			off.append(String(key))
	TestFixtures.check(res, "unbacked rows are disabled with the not-available tooltip", off.is_empty(), str(off))
	TestFixtures.check(res, "a parent with backed leaves stays enabled",
		dialog.row(&"quality").enabled and dialog.row(&"map").enabled and not dialog.row(&"foliage").enabled)


static func _picks(res: Dictionary, dialog: SettingsDialog) -> void:
	var low: StringName = SettingDefs.TIER_OPTIONS[0].key
	var top: StringName = SettingDefs.TIER_OPTIONS[SettingDefs.TIER_OPTIONS.size() - 1].key
	dialog.water_quality_dropdown().select(low, true)
	TestFixtures.check(res, "a water pick changes map_water_quality",
		GameSettings.map_water_quality == GameSettings.QUALITY_NAMES.find(String(low)), str(GameSettings.map_water_quality))
	dialog.row(&"map").dropdown.select(top, true)
	TestFixtures.check(res, "a parent pick sets every backed leaf and shows the common value",
		GameSettings.value(&"terrain") == top and GameSettings.value(&"water") == top
			and dialog.row(&"map").dropdown.selected == top, str([GameSettings.value(&"terrain"), GameSettings.value(&"water")]))
	dialog.water_quality_dropdown().select(low, true)
	var map: SettingRow = dialog.row(&"map")
	TestFixtures.check(res, "mixed leaves show Custom in amber",
		map.value_text() == SettingRow.CUSTOM_TEXT
			and map.dropdown.toggle.get_theme_color(&"font_color") == SettingRow.CUSTOM_COLOR, map.value_text())
	var lang: OptionDropdown = dialog.row(&"language").dropdown
	var emitted: Array[StringName] = []
	var count: Callable = func(key: StringName) -> void: emitted.append(key)
	lang.option_selected.connect(count)
	lang.select(&"de", true)
	lang._on_row_pressed(&"de")
	lang.option_selected.disconnect(count)
	var particles: int = GameSettings.map_particles
	var amount: OptionDropdown = dialog.particles_dropdown()
	amount.select(&"none", true)
	TestFixtures.check(res, "a disabled option press changes nothing",
		emitted.is_empty() and GameSettings.value(&"language") == &"en" and lang.selected == &"en"
			and GameSettings.map_particles == particles and amount.selected != &"none",
		str([emitted, GameSettings.value(&"language"), lang.selected]))
	lang.open_popup()
	var de_row: Button = lang.row_for(&"de")
	TestFixtures.check(res, "a disabled option is off and draws greyed",
		not OptionDropdown.option_enabled({disabled = true}) and de_row != null
			and de_row.get_theme_stylebox(&"normal") == OptionDropdown._invalid_style(), str(de_row))
	lang.close_popup()
	var wrong: Array[String] = []
	for pair: Array in ACCESSORS:
		var c: Variant = dialog.call(pair[0])
		var r: SettingRow = dialog.row(pair[1])
		if c == null or r == null or r.control() != c or not (c is OptionDropdown or c is PixelSlider):
			wrong.append(pair[0])
	TestFixtures.check(res, "the eight accessors return the controls of their rows", wrong.is_empty(), str(wrong))


static func _volumes(res: Dictionary, dialog: SettingsDialog) -> void:
	dialog.show_tab(&"audio")
	dialog.music_volume_slider()._apply(40.0)
	var bg: SettingRow = dialog.row(&"mus_bg")
	var want: int = roundi(GameSettings.effective_volume(&"mus_bg") * 100.0)
	TestFixtures.check(res, "a music slider move sets the bus value",
		is_equal_approx(GameSettings.music_volume, 0.4) and is_equal_approx(GameSettings.bus_gain(&"Music"), 0.4),
		str(GameSettings.music_volume))
	TestFixtures.check(res, "the leaf caption follows the slider",
		bg.caption_text() == "Plays at %d%%" % want and want == roundi(float(GameSettings.value(&"master")) * 0.4
			* float(GameSettings.value(&"mus_bg")) * 100.0), bg.caption_text())
	TestFixtures.check(res, "the group caption plays at master x group",
		dialog.row(&"music").caption_text() == "Plays at %d%%" % roundi(float(GameSettings.value(&"master")) * 40.0)
			and dialog.row(&"master").caption_text() == "", dialog.row(&"music").caption_text())


static func _restore(res: Dictionary, dialog: SettingsDialog) -> void:
	var water_default: StringName = SettingDefs.row(&"water").default
	GameSettings.set_value(&"master", 0.3)
	dialog.show_tab(&"graphics")
	dialog.restore_button.pressed.emit()
	TestFixtures.check(res, "Restore defaults resets only the open tab",
		GameSettings.value(&"water") == water_default and is_equal_approx(float(GameSettings.value(&"master")), 0.3),
		str([GameSettings.value(&"water"), GameSettings.value(&"master")]))
	var row_node: HBoxContainer = dialog.button_row
	TestFixtures.check(res, "Restore defaults sits left and Done right",
		dialog.restore_button.get_index() < dialog.confirm_button.get_index() and dialog.confirm_button.text == "Done"
			and dialog.restore_button.get_parent() == row_node, str([dialog.restore_button.get_index(),
			dialog.confirm_button.get_index()]))


static func _esc(res: Dictionary, dialog: SettingsDialog) -> void:
	var drop: OptionDropdown = dialog.water_quality_dropdown()
	drop.open_popup()
	var was_open: bool = drop.popup_open()
	dialog.press_close()
	TestFixtures.check(res, "Esc closes an open drop-down first",
		was_open and not drop.popup_open() and dialog.is_open(), "was %s" % was_open)
	dialog.entry.open("Custom size", "", 16)
	dialog.press_close()
	TestFixtures.check(res, "Esc closes the size entry next", not dialog.entry.is_open() and dialog.is_open())
	dialog.press_close()
	TestFixtures.check(res, "Esc then closes the window", not dialog.is_open())
	dialog.open_on(&"configuration", false)


static func _display(res: Dictionary, dialog: SettingsDialog) -> void:
	var monitor: OptionDropdown = dialog.row(&"monitor").dropdown
	var first: StringName = monitor.options[0].key if not monitor.options.is_empty() else &""
	monitor.select(first, true)
	TestFixtures.check(res, "a monitor pick flashes the moved line",
		dialog.banner.text() == SettingsDialog.MOVED_TEXT % (int(GameSettings.value(&"monitor")) + 1), dialog.banner.text())
	var res_drop: OptionDropdown = dialog.row(&"resolution").dropdown
	var keys: Array = res_drop.options.map(func(o: Dictionary) -> StringName: return o.key)
	TestFixtures.check(res, "resolution lists Maximum first and Custom last",
		keys.size() >= 2 and keys[0] == &"maximum" and keys[keys.size() - 1] == &"custom", str(keys))
	var before: Vector2i = GameSettings.value(&"resolution")
	res_drop.select(&"custom", true)
	TestFixtures.check(res, "a Custom pick opens the text entry", dialog.entry.is_open())
	dialog.entry.press_cancel()
	TestFixtures.check(res, "cancel keeps the stored size", GameSettings.value(&"resolution") == before)
	var parsed: Array = ["1600x900", "1600X900", "1600,900", "1600 900"].map(
		func(t: String) -> Vector2i: return DisplayConfig.parse_size(t))
	TestFixtures.check(res, "parse_size reads the x, X, comma and space forms",
		parsed.all(func(v: Vector2i) -> bool: return v == Vector2i(1600, 900)), str(parsed))
	TestFixtures.check(res, "parse_size reads other text as 640x360",
		DisplayConfig.parse_size("wide") == Vector2i(640, 360) and DisplayConfig.parse_size("") == Vector2i(640, 360))
	dialog._on_custom_size("1600x900")
	TestFixtures.check(res, "a custom size inside the monitor is stored as typed",
		GameSettings.value(&"resolution") == Vector2i(1600, 900) and dialog.row(&"resolution").value_text() == "1600x900",
		str(GameSettings.value(&"resolution")))
	var cap: int = 1 << 20
	dialog._on_custom_size("%dx%d" % [cap * 2, cap * 2])
	var size: Vector2i = GameSettings.value(&"resolution")
	TestFixtures.check(res, "an oversize custom size is clamped and the note shows",
		size == DisplayConfig.clamp_size(Vector2i(cap * 2, cap * 2), int(GameSettings.value(&"monitor")))
			and dialog.banner.text() == SettingsDialog.CLAMPED_TEXT % [size.x, size.y,
			int(GameSettings.value(&"monitor")) + 1], "%s %s" % [size, dialog.banner.text()])
	GameSettings.set_value(&"resolution", before)


static func _game_menu(res: Dictionary, dialog: SettingsDialog) -> void:
	var menu: GameMenuTab = dialog.game_menu()
	TestFixtures.check(res, "in game the strip holds four keys and the Game Menu page",
		dialog.strip.buttons().size() == 4 and menu != null and menu.visible and dialog._place.text == "Opened in game",
		str(dialog.strip.keys))
	if menu == null:
		return
	TestFixtures.check(res, "Restore defaults hides on the Game Menu tab", not dialog.restore_button.visible)
	var kinds: Array = []
	var sized: bool = true
	for entry: Dictionary in GameMenuTab.ENTRIES:
		var b: BevelButton = menu.button(entry.key)
		kinds.append(b.kind if b != null else &"")
		sized = sized and b != null and b.custom_minimum_size == GameMenuTab.BUTTON_SIZE and b.text == entry.label
	TestFixtures.check(res, "Game Menu shows four 240x40 buttons in green, blue, orange and red",
		sized and kinds == [&"go", &"blue", &"orange", &"danger"], str(kinds))
	TestFixtures.check(res, "Game Menu descriptions sit under each button",
		menu.description(&"save") == "Save to a new file or overwrite an old one."
			and menu.description(&"quit_desktop") == "Close MercDay. Unsaved progress is lost.")
	TestFixtures.check(res, "Save and Load are off with the save-files tooltip, quits are on",
		menu.button(&"save").disabled and menu.button(&"load").disabled
			and menu.button(&"save").tooltip_text == GameMenuTab.SAVE_OFF_TIP
			and not menu.button(&"quit_menu").disabled and not menu.button(&"quit_desktop").disabled)
	var old_source: Callable = SaveIndex.source
	SaveIndex.source = Callable()
	var none: String = GameMenuTab.last_save_text()
	var unix: int = int(Time.get_unix_time_from_system()) - 120
	SaveIndex.source = func() -> Array: return [{"slot": "slot_1", "kind": "Manual", "created_unix": unix}]
	var some: String = GameMenuTab.last_save_text()
	menu.refresh()
	var shown: String = menu.last_save_label().text
	SaveIndex.source = old_source
	menu.refresh()
	TestFixtures.check(res, "last_save_text reads No save yet without a source", none == "No save yet", none)
	TestFixtures.check(res, "last_save_text reads the injected save and the tab shows it",
		some.begins_with("Last save: Manual") and shown == some, "%s | %s" % [some, shown])
	var hits := TestFixtures.count_signal(menu.quit_menu_requested)
	menu.button(&"quit_menu").pressed.emit()
	hits.stop()
	TestFixtures.check(res, "Quit to main menu only emits its request", hits.count == 1 and dialog.is_open())


static func _sources(res: Dictionary) -> void:
	var named: Array[String] = []
	for path: String in ["res://Scripts/GUI/Shared/SettingsDialog.gd", "res://Scripts/GUI/Shared/GameMenuTab.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		if text.contains("ConfirmDialog") or text.contains("change_scene"):
			named.append(path.get_file())
	TestFixtures.check(res, "the window and the tab never ask or change scene", named.is_empty(), str(named))
