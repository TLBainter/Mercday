class_name GuiHudTests
extends RefCounted

#Suite for the Game HUD: the 3 x 3 menu grid and its locks and dots, the top-right cluster, the
#bottom bar, the money and time menus, viewer routing and the money fly. Flag --gui-hud-tests.

const HUD_SCENE := "res://Scenes/GUI/HUD/GameHUD.tscn"
const SETTINGS_CFG := "user://test_settings.cfg"

#The nine tiles of the design, row by row; the suite holds them itself so a table edit shows up
#as a failure rather than agreeing with whatever GameHUD lists.
const LABELS: Array[String] = ["My Mercs", "My Contracts", "My Clients", "My Promotions",
	"My Mercday", "My Finance", "My Legal", "My Bazaar", "My Metrics"]
const KEYS: Array[StringName] = [&"mercs", &"contracts", &"clients", &"promotions", &"mercday",
	&"finance", &"legal", &"bazaar", &"metrics"]
const PLAN_TIP := "Locked. Requires Mercday Enterprise."
const PLAN_LINE1 := "This feature of Mercday is not available on your plan!"
const BAZAAR_PLAN_LINE2 := "Upgrade to Mercday Enterprise to use the Bazaar."
const BAZAAR_UP_TIP := "Locked. Requires the Bazaar upgrade (Mercday Enterprise > Customize)."
const BAZAAR_UP_LINE1 := "The Bazaar is locked."
const BAZAAR_UP_LINE2 := "It requires the Bazaar upgrade!"
const PROMO_PLAN_LINE2 := "Upgrade to Mercday Enterprise to use Promotions."
const PROMO_UP_TIP := "Locked. Requires the Promotions upgrade (Mercday Enterprise > Customize)."
const PROMO_UP_LINE1 := "Promotions is locked."
const PROMO_UP_LINE2 := "It requires the Promotions upgrade."


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	await _case_layout(res, host)
	await _case_settings(res, host)
	await _case_save_hold(res, host)
	await _case_entries(res, host)
	await _case_money(res, host)
	await _case_time(res, host)
	await _case_campaign_refresh(res, host)
	await _case_paused_jump(res, host)
	await _case_time_lock(res, host)
	await _case_menus(res, host)
	await _case_locks(res, host)
	await _case_lock_tables(res, host)
	await _case_dots(res, host)
	await _case_posting_dot(res, host)
	await _case_routing(res, host)
	await _case_plan_return(res, host)
	await _case_fly(res, host)
	_case_tick_values(res)
	await _case_tick_sounds(res, host)
	await _case_harness(res, host)
	await _case_tiles_wired(res, host)
	await _case_menu_hide(res, host)
	await _case_hud_tips(res, host)
	await _case_coords(res, host)
	await _case_module_hover(res, host)
	await _case_rail_cover(res, host)
	await _case_walker_tip(res, host)
	await _case_hurt_stamps(res)
	_case_retext(res, host)
	_case_tile_ids(res)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	CampaignClock.reset()
	SubscriptionManager.max_out()
	return TestFixtures.summarize(res, "GUI HUD")


static func _fresh() -> void:
	TestFixtures.new_game()
	SubscriptionManager.max_out()


#A GameHUD that does not start its clock, wired for a test.
static func spawn_hud(host: Node) -> GameHUD:
	var scene: PackedScene = load(HUD_SCENE)
	var hud: GameHUD = scene.instantiate()
	hud.autostart = false
	host.add_child(hud)
	hud.wire()
	return hud


#A fresh game and a test HUD one frame in.
static func _hud_case(host: Node) -> GameHUD:
	_fresh()
	var hud := spawn_hud(host)
	await host.get_tree().process_frame
	return hud


static func _case_layout(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	_layout_tiles(res, hud)
	_layout_bar(res, hud)
	await host.get_tree().process_frame
	_layout_clock(res, hud)
	await _layout_icons(res, host, hud)
	_layout_window(res, host, hud)
	hud.queue_free()


static func _layout_tiles(res: Dictionary, hud: GameHUD) -> void:
	var all_present := true
	for i in 9:
		if hud.button(i) == null:
			all_present = false
	TestFixtures.check(res, "hud layout buttons present", all_present, "9 grid buttons")
	var labels_ok := true
	var icons_ok := true
	for i in 9:
		var tile: GridMenuButton = hud.button(i)
		if tile == null:
			labels_ok = false
			continue
		if tile.label != LABELS[i]:
			labels_ok = false
		if tile.icon_rect.texture == null:
			icons_ok = false
	TestFixtures.check(res, "hud layout reads the nine design labels row by row", labels_ok,
		"%s / %s / %s" % [hud.button(0).label, hud.button(4).label, hud.button(8).label])
	TestFixtures.check(res, "hud layout gives every tile an icon texture", icons_ok, "9 icons")
	TestFixtures.check(res, "hud layout settings button", hud.settings_button != null, "settings button")
	TestFixtures.check(res, "hud layout bottom bar height", hud.bottom_bar.custom_minimum_size.y == 76.0,
		str(hud.bottom_bar.custom_minimum_size.y))


static func _layout_bar(res: Dictionary, hud: GameHUD) -> void:
	var root_children: Array[Node] = hud.root.get_children()
	var overlay: ScanlineOverlay = null
	for child: Node in root_children:
		if child is ScanlineOverlay:
			overlay = child
			break
	var overlay_index: int = root_children.find(overlay)
	var bottom_index: int = root_children.find(hud.bottom_bar)
	var popup_index: int = root_children.find(hud.popup())
	TestFixtures.check(res, "hud scanline overlay sits between the bottom bar and the popup",
		overlay != null and overlay.visible
			and overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and overlay.size.is_equal_approx(hud.root.size)
			and overlay_index > bottom_index and overlay_index < popup_index,
		"overlay %s index %d bottom %d popup %d size %s root %s" % [overlay, overlay_index,
			bottom_index, popup_index, str(overlay.size) if overlay != null else "none", hud.root.size])
	var map_view: Control = hud.root.get_node_or_null("MapView") as Control
	TestFixtures.check(res, "hud map view has a non-empty rect",
		map_view != null and map_view.size.x > 0.0 and map_view.size.y > 0.0,
		"map view %s" % (str(map_view.size) if map_view != null else "none"))
	var bar: BottomBar = hud.bottom_bar
	var inset: PanelContainer = bar.inset()
	var inset_style: StyleBoxFlat = null
	if inset != null:
		inset_style = inset.get_theme_stylebox(&"panel") as StyleBoxFlat
	TestFixtures.check(res, "hud bottom bar inset row fill and frame",
		inset_style != null and inset_style.bg_color.is_equal_approx(Color("#0e1628"))
			and inset_style.border_width_top == 3
			and inset_style.border_color.is_equal_approx(Color("#0a0f1c")),
		"inset %s" % inset)
	var lines: Array[ColorRect] = bar.dividers()
	var lines_ok: bool = lines.size() == 2
	for line: ColorRect in lines:
		if not line.custom_minimum_size.is_equal_approx(Vector2(4, 24)):
			lines_ok = false
		if not line.color.is_equal_approx(Color("#2b4f8a")):
			lines_ok = false
	TestFixtures.check(res, "hud bottom bar carries two 4x24 dividers", lines_ok,
		"%d dividers" % lines.size())


static func _layout_clock(res: Dictionary, hud: GameHUD) -> void:
	var bar: BottomBar = hud.bottom_bar
	var inset: PanelContainer = bar.inset()
	var tm: TimeMenu = bar.time_menu()
	var clock_div: ColorRect = tm.clock_divider()
	TestFixtures.check(res, "hud clock divider is a 4x24 #2b4f8a line",
		clock_div != null and clock_div.custom_minimum_size.is_equal_approx(Vector2(4, 24))
			and clock_div.color.is_equal_approx(Color("#2b4f8a")),
		"clock_div %s" % clock_div)
	var date_rect: Rect2 = tm.date_label().get_global_rect()
	var clock_div_rect: Rect2 = clock_div.get_global_rect()
	var time_rect: Rect2 = tm.time_label().get_global_rect()
	var main_div: ColorRect = tm.get_node("Divider") as ColorRect
	var main_div_rect: Rect2 = main_div.get_global_rect()
	var speed_rect: Rect2 = tm.speed_row.get_global_rect()
	TestFixtures.check(res, "hud clock row reads date, divider, time, divider, speed buttons left to right",
		date_rect.end.x <= clock_div_rect.position.x and clock_div_rect.end.x <= time_rect.position.x
			and time_rect.end.x <= main_div_rect.position.x and main_div_rect.end.x <= speed_rect.position.x,
		"date %s clock_div %s time %s div %s speed %s" % [date_rect, clock_div_rect, time_rect,
			main_div_rect, speed_rect])
	TestFixtures.check(res, "hud date and time share the TitleLabel size",
		tm.date_label().theme_type_variation == &"TitleLabel"
			and tm.time_label().theme_type_variation == &"TitleLabel"
			and tm.date_label().vertical_alignment == VERTICAL_ALIGNMENT_CENTER
			and tm.time_label().vertical_alignment == VERTICAL_ALIGNMENT_CENTER,
		"date variation %s time variation %s" % [tm.date_label().theme_type_variation,
			tm.time_label().theme_type_variation])
	var inset_rect: Rect2 = inset.get_global_rect()
	var inset_mid: float = inset_rect.position.y + inset_rect.size.y * 0.5
	var row_mid_ok := true
	for r: Rect2 in [date_rect, clock_div_rect, time_rect, speed_rect]:
		var mid: float = r.position.y + r.size.y * 0.5
		if absf(mid - inset_mid) > 1.0:
			row_mid_ok = false
	TestFixtures.check(res, "hud clock row centres vertically", row_mid_ok,
		"inset_mid %.2f" % inset_mid)
	var tm_rect: Rect2 = tm.get_global_rect()
	var tab_rect: Rect2 = (bar.get_node(^"Pad/Inset/Row/MercdaveTab") as Control).get_global_rect()
	TestFixtures.check(res, "hud time menu sits just left of the Mercdave tab at the right edge of the inset",
		absf(tab_rect.end.x - inset_rect.end.x) <= 9.0 and absf(tm_rect.end.x - tab_rect.position.x) <= 0.5
			and inset_rect.encloses(tm_rect) and inset_rect.encloses(tab_rect),
		"time_menu %s tab %s inset %s" % [tm_rect, tab_rect, inset_rect])
	var cal: CalendarButton = tm.calendar_button()
	var cal_rect: Rect2 = cal.get_global_rect()
	var art: Vector2 = Vector2(Icons.size("calendar")) * float(cal.pixel_scale)
	TestFixtures.check(res, "hud calendar button is 40x40 and holds its face inside the bevel",
		cal_rect.size.is_equal_approx(Vector2(40, 40)) and art.x <= cal_rect.size.x - 2.0 * cal.edge
			and art.y <= cal_rect.size.y - 2.0 * cal.edge and inset_rect.encloses(cal_rect),
		"button %s art %s edge %.1f inset %s" % [cal_rect, art, cal.edge, inset_rect])


static func _layout_icons(res: Dictionary, host: Node, hud: GameHUD) -> void:
	var grid_btn: GridMenuButton = hud.button(0)
	var grid_icon: IconRect = grid_btn.icon_rect
	var grid_icon_rect: Rect2 = grid_icon.get_global_rect()
	var grid_btn_rect: Rect2 = grid_btn.get_global_rect()
	TestFixtures.check(res, "hud grid icon is centred and 4x",
		grid_icon.stretch_mode == TextureRect.STRETCH_KEEP_CENTERED
			and grid_icon.custom_minimum_size == Vector2(64, 64)
			and grid_icon.size == Vector2(64, 64)
			and grid_icon.icon_id == "mercs" and grid_icon.pixel_scale == 4
			and absf(grid_icon_rect.get_center().x - grid_btn_rect.get_center().x) <= 1.0,
		"stretch %d min %s size %s id %s scale %d" % [grid_icon.stretch_mode,
			grid_icon.custom_minimum_size, grid_icon.size, grid_icon.icon_id,
			grid_icon.pixel_scale])
	var gear_icon: IconRect = hud.settings_button.icon_rect
	TestFixtures.check(res, "hud settings gear draws the 16 x 16 gear cell at 2 px per art pixel",
		gear_icon.stretch_mode == TextureRect.STRETCH_KEEP_CENTERED
			and gear_icon.icon_id == "gear" and gear_icon.pixel_scale == 2
			and gear_icon.custom_minimum_size == Vector2(32, 32),
		"stretch %d id %s scale %d min %s" % [gear_icon.stretch_mode, gear_icon.icon_id,
			gear_icon.pixel_scale, gear_icon.custom_minimum_size])
	hud.settings_button.button_pressed = true
	await host.get_tree().process_frame
	var lit: bool = gear_icon.tint.is_equal_approx(SettingsButton.GLYPH_OPEN)
	lit = lit and gear_icon.modulate.is_equal_approx(SettingsButton.GLYPH_OPEN)
	hud.settings_button.button_pressed = false
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud settings gear tints ink when toggled on and cream when off",
		lit and gear_icon.tint.is_equal_approx(SettingsButton.GLYPH_IDLE)
			and gear_icon.modulate.is_equal_approx(SettingsButton.GLYPH_IDLE),
		"on %s off tint %s" % [lit, gear_icon.tint])


static func _layout_window(res: Dictionary, host: Node, hud: GameHUD) -> void:
	var bar: BottomBar = hud.bottom_bar
	var win: Window = host.get_window()
	var scale_mode: int = win.content_scale_mode
	var scale_aspect: int = win.content_scale_aspect
	var stretch_setting: Variant = ProjectSettings.get_setting("display/window/stretch/mode")
	TestFixtures.check(res, "hud window scales canvas items and keeps the aspect",
		scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
			and scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP
			and stretch_setting == "canvas_items",
		"scale_mode %d scale_aspect %d stretch_setting %s" % [scale_mode, scale_aspect, stretch_setting])
	TestFixtures.check(res, "hud bottom bar menus stay reachable",
		bar.money_menu() != null and bar.time_menu() != null,
		"money %s time %s" % [bar.money_menu(), bar.time_menu()])


static func _case_settings(res: Dictionary, host: Node) -> void:
	_fresh()
	var old_path: String = GameSettings.cfg_path
	var prev: Array[int] = [GameSettings.map_water_quality, GameSettings.map_quality, GameSettings.map_light_quality,
		GameSettings.map_particles, GameSettings.map_view_distance, GameSettings.map_weather]
	GameSettings.cfg_path = SETTINGS_CFG
	var hud := spawn_hud(host)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud settings gear tooltip names the settings",
		hud.hud_tip.text_for(hud.settings_button) == "Settings", hud.hud_tip.text_for(hud.settings_button))
	hud.settings_button.button_pressed = true
	await host.get_tree().process_frame
	var dialog: SettingsDialog = hud.open_settings()
	var pairs: Array = [[dialog.water_quality_dropdown(), &"water"], [dialog.quality_dropdown(), &"terrain"],
		[dialog.light_quality_dropdown(), &"light_q"], [dialog.particles_dropdown(), &"par_a"],
		[dialog.view_distance_dropdown(), &"view_distance"], [dialog.weather_dropdown(), &"atm_q"]]
	var wrong: Array[String] = []
	for pair: Array in pairs:
		var at: SettingRow = dialog.row(pair[1])
		if pair[0] == null or at == null or at.control() != pair[0] or not dialog.rows_of(&"graphics").has(at):
			wrong.append(String(pair[1]))
	TestFixtures.check(res, "hud settings gives the six drop-down accessors their graphics rows",
		wrong.is_empty(), str(wrong))
	await host.get_tree().process_frame
	_settings_fit(res, dialog)
	var drop: OptionDropdown = dialog.quality_dropdown()
	TestFixtures.check(res, "hud settings opens the dialog",
		dialog.is_open() and drop.selected == StringName(GameSettings.QUALITY_NAMES[GameSettings.map_quality]),
		"open %s selected %s quality %d" % [dialog.is_open(), drop.selected, GameSettings.map_quality])
	var first: StringName = SettingDefs.TIER_OPTIONS[0].key
	var top: StringName = SettingDefs.TIER_OPTIONS[SettingDefs.TIER_OPTIONS.size() - 1].key
	drop.select(top, true)
	TestFixtures.check(res, "hud settings pick changes map quality",
		GameSettings.map_quality == GameSettings.QUALITY_NAMES.find(String(top)) and drop.selected == top,
		"quality %d selected %s" % [GameSettings.map_quality, drop.selected])
	var picks: Array = [[dialog.water_quality_dropdown(), first, "map_water_quality"],
		[dialog.light_quality_dropdown(), top, "map_light_quality"], [dialog.particles_dropdown(), first, "map_particles"],
		[dialog.weather_dropdown(), first, "map_weather"]]
	for pick: Array in picks:
		var menu: OptionDropdown = pick[0]
		var was: StringName = StringName(GameSettings.QUALITY_NAMES[int(GameSettings.get(pick[2]))])
		var shown: bool = menu != null and menu.selected == was
		if was == pick[1]:
			pick[1] = top if pick[1] == first else first
		if menu != null:
			menu.select(pick[1], true)
		var level: int = int(GameSettings.get(pick[2]))
		var saved: ConfigFile = ConfigFile.new()
		var stored: String = str(saved.get_value(GameSettings.MAP_SECTION, _key_for(pick[2]), "")) \
			if saved.load(SETTINGS_CFG) == OK else ""
		TestFixtures.check(res, "hud settings %s row shows, applies and saves" % pick[2],
			shown and GameSettings.QUALITY_NAMES[level] == String(pick[1]) and stored == String(pick[1]),
			"shown %s level %d stored %s" % [shown, level, stored])
	var view: OptionDropdown = dialog.view_distance_dropdown()
	TestFixtures.check(res, "hud settings shows the view distance row on the saved level",
		view != null and view.selected == StringName(GameSettings.VIEW_DISTANCE_NAMES[GameSettings.map_view_distance]),
		"selected %s level %d" % [view.selected if view != null else &"", GameSettings.map_view_distance])
	if view != null:
		view.select(&"maximum", true)
	TestFixtures.check(res, "hud settings view distance pick changes the map view distance",
		GameSettings.map_view_distance == 3, "level %d" % GameSettings.map_view_distance)
	await _quit_cases(res, hud)
	dialog.close()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud settings close unpresses the gear",
		not dialog.is_open() and not hud.settings_button.button_pressed,
		"open %s pressed %s" % [dialog.is_open(), hud.settings_button.button_pressed])
	GameSettings.set_map_water_quality(prev[0], false)
	GameSettings.set_map_quality(prev[1], false)
	GameSettings.set_map_light_quality(prev[2], false)
	GameSettings.set_map_particles(prev[3], false)
	GameSettings.set_map_view_distance(prev[4], false)
	GameSettings.set_map_weather(prev[5], false)
	GameSettings.cfg_path = old_path
	if FileAccess.file_exists(SETTINGS_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_CFG))
	hud.queue_free()


#Every graphics row and the longest option of each drop-down fit inside box_width without growing the box.
static func _settings_fit(res: Dictionary, dialog: SettingsDialog) -> void:
	var box: Control = dialog.get_node(^"Box") as Control
	var page: Control = dialog.page(&"graphics")
	var widest: float = 0.0
	var clipped: Array[String] = []
	for at: SettingRow in dialog.rows_of(&"graphics"):
		widest = maxf(widest, at.get_combined_minimum_size().x)
		if at.dropdown == null:
			continue
		var toggle: Button = at.dropdown.toggle
		var shown: String = toggle.text
		toggle.clip_text = false
		for opt: Dictionary in at.dropdown.options:
			toggle.text = String(opt.get("label", ""))
			var w: float = toggle.get_minimum_size().x
			if w > toggle.size.x + 0.5:
				clipped.append("%s %s %.0f>%.0f" % [at.key, toggle.text, w, toggle.size.x])
		toggle.clip_text = true
		toggle.text = shown
	TestFixtures.check(res, "hud settings rows fit box_width %d" % int(dialog.box_width),
		clipped.is_empty() and widest <= page.size.x + 0.5 and box.size.x <= dialog.box_width + 0.5,
		"widest row %.1f page %.1f box %.1f clipped %s" % [widest, page.size.x, box.size.x, clipped])


#The HUD session and both quit paths: one confirm, Stay left and Quit right, the last-save line, Stay leaves the
#scene alone. Quit is never pressed.
static func _quit_cases(res: Dictionary, hud: GameHUD) -> void:
	TestFixtures.check(res, "hud session holds mode and slot",
		hud.session.has("mode") and hud.session.has("slot"), str(hud.session))
	var menu: GameMenuTab = hud.open_settings().game_menu()
	TestFixtures.check(res, "hud settings opens in game with the Game Menu tab", menu != null, str(menu))
	if menu == null:
		return
	var scene: Node = hud.get_tree().current_scene
	var line: String = GuiDates.last_save_line(SaveIndex.last_save())
	var asks: Array = [[menu.quit_menu_requested, "Quit to main menu?"], [menu.quit_desktop_requested, "Quit to desktop?"]]
	for ask: Array in asks:
		(ask[0] as Signal).emit()
		await hud.get_tree().process_frame
		var c: ConfirmDialog = hud.quit_confirm()
		var ok: bool = c != null and c.is_open() and c.title == ask[1] and c.message == line \
			and c.cancel_button.text == "Stay" and c.confirm_button.text == "Quit" \
			and c.cancel_button.get_index() < c.confirm_button.get_index()
		TestFixtures.check(res, "hud %s confirm shows Stay left, Quit right and the last-save line" % ask[1], ok,
			str([c.title, c.message, c.cancel_button.text, c.confirm_button.text] if c != null else []))
		if c != null:
			c.press_cancel()
		await hud.get_tree().process_frame
		TestFixtures.check(res, "hud %s Stay closes the confirm and keeps the scene" % ask[1],
			c != null and not c.is_open() and hud.get_tree().current_scene == scene and hud.is_inside_tree(),
			"open %s" % (c.is_open() if c != null else false))


static func _key_for(setting: String) -> String:
	match setting:
		"map_water_quality":
			return GameSettings.WATER_QUALITY_KEY
		"map_light_quality":
			return GameSettings.LIGHT_QUALITY_KEY
		"map_weather":
			return GameSettings.WEATHER_KEY
	return GameSettings.PARTICLES_KEY


static func _case_save_hold(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	SaveKit.scratch_root()
	var was_on: bool = SaveGame.enabled
	SaveGame.enabled = true
	for close_settings: bool in [false, true]:
		var dialog: SettingsDialog = hud.open_settings()
		var menu: GameMenuTab = dialog.game_menu()
		if menu == null:
			TestFixtures.check(res, "hud save hold finds the Game Menu tab", false, "no menu")
			break
		menu.open_files(&"load")
		SaveGame.mark(&"build")
		SaveGame._process(0.0)
		var held: bool = SaveGame._state == SaveGame.State.WANTED
		if close_settings:
			dialog.close()
		else:
			menu.files_window().close()
		SaveGame._process(0.0)
		var started: bool = SaveGame._state == SaveGame.State.WRITING
		var how: String = "closing the settings dialog" if close_settings else "closing the file window"
		TestFixtures.check(res, "hud open file window holds the auto-save; %s starts it" % how, held and started,
			"held %s state %d" % [held, SaveGame._state])
		SaveGame.flush()
		if dialog.is_open():
			dialog.close()
		await host.get_tree().process_frame
	SaveGame.enabled = was_on
	hud._load_session("Slot 9")
	var load_note: ConfirmDialog = null
	for child: Node in hud.root.get_children():
		if child is ConfirmDialog:
			load_note = child as ConfirmDialog
	TestFixtures.check(res, "hud load failure notice shows its reason",
		load_note != null and load_note.message.length() > 1 and load_note.message.ends_with("."),
		load_note.message if load_note != null else "no notice")
	if load_note != null:
		load_note.free()
	hud._on_save_requested(SaveGame.AUTO_SLOT)
	var save_note: ConfirmDialog = hud.save_notice()
	TestFixtures.check(res, "hud save failure notice shows its reason",
		save_note != null and save_note.message == "The game was not saved: this slot cannot be written.",
		save_note.message if save_note != null else "no notice")
	FrameSlicer.arm()
	hud._on_save_requested("slot01")
	FrameSlicer.disarm()
	save_note = hud.save_notice()
	TestFixtures.check(res, "hud save failure notice carries the reason the save gave",
		save_note != null and save_note.message == "The game was not saved: the campaign is busy.",
		save_note.message if save_note != null else "no notice")
	SaveKit.clear_scratch()
	hud.queue_free()


static func _case_money(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var money := hud.bottom_bar.money_menu()
	TestFixtures.check(res, "hud money start text", money.text().contains("100"), money.text())
	GameState.bank_notes = 90
	GameState.money_changed.emit(90)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud money updated text", money.text().contains("90"), money.text())
	for merc: MercenaryData in GameState.mercs:
		merc.monthly_salary = 0
	GameState.roster_changed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud money expenses line with nothing owed has no sign",
		money.expenses_text() == "0 expenses", money.expenses_text())
	var hired: Array[MercenaryData] = TestFixtures.add_mercs(1)
	hired[0].monthly_salary = 40
	GameState.roster_changed.emit()
	await host.get_tree().process_frame
	var owed: int = GameState.month_expenses()
	TestFixtures.check(res, "hud money expenses line owes with a minus sign",
		owed >= 40 and money.expenses_text() == "- %d expenses" % owed, money.expenses_text())
	TestFixtures.check(res, "the expenses note formats nothing and an amount",
		MoneyMenu.expenses_line(0) == "0 expenses" and MoneyMenu.expenses_line(38) == "- 38 expenses",
		"%s, %s" % [MoneyMenu.expenses_line(0), MoneyMenu.expenses_line(38)])
	hud.queue_free()


static func _case_time(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var time_menu := hud.bottom_bar.time_menu()
	var expected_date := TrynnCalendar.date_text(CampaignClock.now())
	TestFixtures.check(res, "hud time date label", time_menu.date_label().text == expected_date, time_menu.date_label().text)
	var pause_btn := time_menu.speed_button(ClockRunner.Speed.PAUSE)
	var play_btn := time_menu.speed_button(ClockRunner.Speed.PLAY)
	TestFixtures.check(res, "hud time pause pressed", pause_btn.button_pressed, "pause pressed")
	TestFixtures.check(res, "hud time play not pressed", not play_btn.button_pressed, "play not pressed")
	play_btn.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud time play speed set", GameState.clock.speed == ClockRunner.Speed.PLAY, str(GameState.clock.speed))
	TestFixtures.check(res, "hud time play pressed after click", play_btn.button_pressed, "play pressed")
	var first_group: ButtonGroup = time_menu.speed_button(0).button_group
	var groups_ok: bool = first_group != null
	for m in range(5):
		if time_menu.speed_button(m).button_group != first_group:
			groups_ok = false
	TestFixtures.check(res, "hud speed buttons share one ButtonGroup", groups_ok,
		"first_group %s" % first_group)
	var fast_btn := time_menu.speed_button(ClockRunner.Speed.FAST)
	fast_btn.button_pressed = true
	fast_btn.pressed.emit()
	await host.get_tree().process_frame
	var fast_pressed_count := _pressed_speeds(time_menu).size()
	TestFixtures.check(res, "hud fast click presses only fast in the shared group",
		GameState.clock.speed == ClockRunner.Speed.FAST and fast_btn.button_pressed
			and not play_btn.button_pressed and not pause_btn.button_pressed
			and fast_pressed_count == 1 and fast_btn.button_group.get_pressed_button() == fast_btn,
		"speed %s pressed_count %d" % [str(GameState.clock.speed), fast_pressed_count])
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	await host.get_tree().process_frame
	var pause_pressed_count := _pressed_speeds(time_menu).size()
	TestFixtures.check(res, "hud pause resync presses only pause in the shared group",
		pause_pressed_count == 1 and pause_btn.button_pressed, "pause_pressed_count %d" % pause_pressed_count)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	hud.queue_free()


#A campaign started under a bar that shows another bank and clock reads the new campaign at once.
static func _case_campaign_refresh(res: Dictionary, host: Node) -> void:
	_fresh()
	GameState.bank_notes = 777
	CampaignClock.advance(CampaignClock.minutes_of(3, "day"))
	var hud := spawn_hud(host)
	await host.get_tree().process_frame
	var money := hud.bottom_bar.money_menu()
	var time_menu := hud.bottom_bar.time_menu()
	var stale_time: String = time_menu.time_label().text + time_menu.date_label().text
	GameState.start_new_game({"bank": 4321, "mercs": 0, "board": false})
	var minute: int = CampaignClock.now()
	TestFixtures.check(res, "a new campaign shows its bank in the bar at once",
		money.amount_label.text == "4321", "amount %s" % money.amount_label.text)
	TestFixtures.check(res, "a new campaign shows its clock in the bar at once",
		time_menu.time_label().text == TrynnCalendar.time_text(minute)
			and time_menu.date_label().text == TrynnCalendar.date_text(minute)
			and time_menu.time_label().text + time_menu.date_label().text != stale_time,
		"%s %s want %s %s" % [time_menu.date_label().text, time_menu.time_label().text,
			TrynnCalendar.date_text(minute), TrynnCalendar.time_text(minute)])
	hud.queue_free()


#A paused clock jump reaches the labels within one timer period; an unchanged minute writes no text.
static func _case_paused_jump(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var time_menu := hud.bottom_bar.time_menu()
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	var period: float = time_menu.refresh_timer.wait_time + 0.1
	CampaignClock.advance(CampaignClock.minutes_of(1, "hour"))
	var minute: int = CampaignClock.now()
	await host.get_tree().create_timer(period).timeout
	TestFixtures.check(res, "a paused clock jump shows in the bar within one timer period",
		time_menu.time_label().text == TrynnCalendar.time_text(minute),
		"%s want %s" % [time_menu.time_label().text, TrynnCalendar.time_text(minute)])
	time_menu.time_label().text = "held"
	await host.get_tree().create_timer(period).timeout
	TestFixtures.check(res, "the same minute writes no label text",
		time_menu.time_label().text == "held", time_menu.time_label().text)
	hud.queue_free()


#The speed modes whose button passes test.
static func _speeds_where(time_menu: TimeMenu, test: Callable) -> Array[int]:
	var out: Array[int] = []
	for m in range(5):
		if test.call(time_menu.speed_button(m)):
			out.append(m)
	return out


#The speed buttons that are pressed, by speed mode.
static func _pressed_speeds(time_menu: TimeMenu) -> Array[int]:
	return _speeds_where(time_menu, func(b: SpeedButton) -> bool: return b.button_pressed)


#The speed buttons that are disabled, by speed mode.
static func _locked_speeds(time_menu: TimeMenu) -> Array[int]:
	return _speeds_where(time_menu, func(b: SpeedButton) -> bool: return b.disabled)


static func _greyed_speeds(time_menu: TimeMenu) -> Array[int]:
	return _speeds_where(time_menu, func(b: SpeedButton) -> bool: return b.material is ShaderMaterial)


#A time hold locks all five speed buttons with the returning speed pressed; the release unlocks them.
static func _case_time_lock(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var time_menu := hud.bottom_bar.time_menu()
	var ticking: bool = TestFixtures.hold_clock()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud speed buttons start unlocked",
		not GameState.is_time_held() and _locked_speeds(time_menu).is_empty(),
		"locked %s" % str(_locked_speeds(time_menu)))
	var screen := RefCounted.new()
	GameState.hold_time(screen)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud hold disables all five speed buttons",
		_locked_speeds(time_menu) == [0, 1, 2, 3, 4], "locked %s" % str(_locked_speeds(time_menu)))
	TestFixtures.check(res, "hud hold keeps the speed from before pressed",
		_pressed_speeds(time_menu) == [ClockRunner.Speed.PLAY] and GameState.clock.speed == ClockRunner.Speed.PAUSE,
		"pressed %s clock %d" % [str(_pressed_speeds(time_menu)), GameState.clock.speed])
	var late := spawn_hud(host)
	await host.get_tree().process_frame
	var late_menu := late.bottom_bar.time_menu()
	TestFixtures.check(res, "hud opened during a hold starts locked on the speed from before",
		_locked_speeds(late_menu) == [0, 1, 2, 3, 4] and _pressed_speeds(late_menu) == [ClockRunner.Speed.PLAY],
		"locked %s pressed %s" % [str(_locked_speeds(late_menu)), str(_pressed_speeds(late_menu))])
	TestFixtures.check(res, "hud hold greys every speed button",
		_greyed_speeds(time_menu) == [0, 1, 2, 3, 4], "greyed %s" % str(_greyed_speeds(time_menu)))
	GameState.set_speed(ClockRunner.Speed.VERY_FAST)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud speed set during a hold moves the pressed locked button",
		_pressed_speeds(time_menu) == [ClockRunner.Speed.VERY_FAST] and _locked_speeds(time_menu) == [0, 1, 2, 3, 4]
		and GameState.clock.speed == ClockRunner.Speed.PAUSE,
		"pressed %s locked %s clock %d" % [str(_pressed_speeds(time_menu)), str(_locked_speeds(time_menu)),
		GameState.clock.speed])
	var second := RefCounted.new()
	GameState.hold_time(second)
	GameState.release_time(second)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud second holder in and out keeps the bar locked on the returning speed",
		_locked_speeds(time_menu) == [0, 1, 2, 3, 4] and _greyed_speeds(time_menu) == [0, 1, 2, 3, 4]
		and _pressed_speeds(time_menu) == [ClockRunner.Speed.VERY_FAST],
		"locked %s greyed %s pressed %s" % [str(_locked_speeds(time_menu)), str(_greyed_speeds(time_menu)),
		str(_pressed_speeds(time_menu))])
	late.queue_free()
	GameState.release_time(screen)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud release clears the grey",
		_greyed_speeds(time_menu).is_empty(), "greyed %s" % str(_greyed_speeds(time_menu)))
	TestFixtures.check(res, "hud release enables the speed buttons on the speed from before",
		_locked_speeds(time_menu).is_empty() and _pressed_speeds(time_menu) == [ClockRunner.Speed.VERY_FAST]
		and GameState.clock.speed == ClockRunner.Speed.VERY_FAST,
		"locked %s pressed %s" % [str(_locked_speeds(time_menu)), str(_pressed_speeds(time_menu))])
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GameState.hold_time(screen)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud hold taken while paused shows Pause pressed and locked",
		_pressed_speeds(time_menu) == [ClockRunner.Speed.PAUSE] and _locked_speeds(time_menu) == [0, 1, 2, 3, 4],
		"pressed %s locked %s" % [str(_pressed_speeds(time_menu)), str(_locked_speeds(time_menu))])
	GameState.release_time(screen)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud release of a paused hold unlocks on Pause",
		_pressed_speeds(time_menu) == [ClockRunner.Speed.PAUSE] and _locked_speeds(time_menu).is_empty(),
		"pressed %s locked %s" % [str(_pressed_speeds(time_menu)), str(_locked_speeds(time_menu))])
	TestFixtures.release_clock(ticking)
	hud.queue_free()
	await host.get_tree().process_frame


static func _case_menus(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	hud.open_menu(0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud menu opens the mercs viewer", hud.popup().is_open()
		and hud.popup().current() is MercViewer, "popup %s" % hud.popup().current())
	hud.popup().close()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud menu closes", not hud.popup().is_open(), "popup closed")
	hud.open_menu(9)
	hud.open_menu(-1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud menu index out of range is a no-op", not hud.popup().is_open(),
		"popup stays closed")
	hud.queue_free()


static func _case_harness(res: Dictionary, host: Node) -> void:
	_fresh()
	var roster_events := TestFixtures.count_signal(GameState.roster_changed)
	var started_before := GameState.started
	var hud := spawn_hud(host)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud harness no restart", GameState.started == started_before and roster_events.count == 0,
		"started=%s events=%d" % [str(GameState.started), roster_events.count])
	TestFixtures.check(res, "hud harness wants_harness", HarnessHook.wants_harness(), "wants_harness true in suite run")
	roster_events.stop()
	hud.queue_free()


#A blank grid (no caption, no icon) means GameHUD._wire never ran; every tile must carry both.
static func _case_tiles_wired(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var blank: Array[int] = []
	for i: int in GameHUD.GRID_ENTRIES.size():
		var tile: GridMenuButton = hud.button(i)
		if tile == null or tile.label == "" or tile.icon_rect == null or tile.icon_rect.texture == null:
			blank.append(i)
	TestFixtures.check(res, "hud every menu tile has a caption and an icon texture after wiring",
		blank.is_empty(), "blank tiles %s" % str(blank))
	hud.queue_free()


static func _case_menu_hide(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var toggle: MainMenuToggle = hud.get_node_or_null(^"Root/MainMenuToggle") as MainMenuToggle
	var shown_before: bool = hud.menu_grid.visible
	if toggle != null:
		toggle.set_menu_visible(false)
	TestFixtures.check(res, "hud main menu toggle hides the grid node",
		toggle != null and shown_before and not hud.menu_grid.visible and not toggle.is_menu_visible(),
		"toggle %s before %s after %s" % [toggle != null, shown_before, hud.menu_grid.visible])
	hud.queue_free()


static func _case_entries(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var order_ok := true
	var tips_ok := true
	var live_ok := true
	for i in 9:
		var tile: GridMenuButton = hud.button(i)
		if tile == null or hud.entry_key(i) != KEYS[i] or tile.label != LABELS[i]:
			order_ok = false
			continue
		if tile.description == "" or tile.tooltip_text != "":
			tips_ok = false
		if tile.disabled or tile.locked:
			live_ok = false
	TestFixtures.check(res, "hud grid orders the nine viewer keys row by row", order_ok,
		"first %s last %s" % [hud.entry_key(0), hud.entry_key(8)])
	TestFixtures.check(res, "hud grid live tiles leave the description to the label and show no native tooltip", tips_ok,
		"tile 3 tooltip %s" % hud.button(3).tooltip_text)
	TestFixtures.check(res, "hud grid tiles are live while the guild owns everything", live_ok,
		"plan %d" % SubscriptionManager.plan())
	TestFixtures.check(res, "hud grid keeps the 516 x 516 footprint in three columns",
		hud.menu_grid.columns == 3 and hud.menu_grid.size.is_equal_approx(Vector2(516, 516)),
		"columns %d size %s" % [hud.menu_grid.columns, hud.menu_grid.size])
	var tile_zero: GridMenuButton = hud.button(0)
	tile_zero.mouse_entered.emit()
	await TestFixtures.frames(host, 2)
	await host.get_tree().create_timer(0.1).timeout
	TestFixtures.check(res, "hud grid draws over the bottom bar and a hovered tile over its row",
		hud.menu_grid.z_index == 3 and tile_zero.z_index > 0
			and hud.bottom_bar.z_index == 0 and hud.description_label.text == tile_zero.description,
		"grid %d hovered %d bar %d" % [hud.menu_grid.z_index, tile_zero.z_index,
			hud.bottom_bar.z_index])
	tile_zero.mouse_exited.emit()
	var promotions: GridMenuButton = hud.button_of(&"promotions")
	TestFixtures.check(res, "hud promotions tile reads the design description and icon",
		promotions != null and promotions.description == "Run ad campaigns and hire mercs who apply"
			and promotions.icon_rect.texture != null
			and promotions.icon_rect.icon_id == "promotions"
			and promotions.icon_rect.custom_minimum_size == Vector2(64, 64),
		"description %s id %s" % [promotions.description, promotions.icon_rect.icon_id])
	var bazaar: GridMenuButton = hud.button_of(&"bazaar")
	TestFixtures.check(res, "hud bazaar tile reads the design description and icon",
		bazaar != null and bazaar.description == "Buy gear for your mercs and track your orders"
			and bazaar.icon_rect.texture != null
			and bazaar.icon_rect.icon_id == "bazaar"
			and bazaar.icon_rect.custom_minimum_size == Vector2(64, 64),
		"description %s id %s" % [bazaar.description, bazaar.icon_rect.icon_id])
	var note_icon: IconRect = hud.button_of(&"finance").icon_rect
	TestFixtures.check(res, "hud finance tile draws its own finance icon at 4 px per art pixel",
		note_icon.texture != null and note_icon.icon_id == "finance"
			and note_icon.pixel_scale == 4
			and note_icon.custom_minimum_size == Vector2(64, 64),
		"id %s scale %d min %s" % [note_icon.icon_id, note_icon.pixel_scale,
			note_icon.custom_minimum_size])
	var slot_rect: Rect2 = hud.bell_slot.get_global_rect()
	var gear_rect: Rect2 = hud.settings_button.get_global_rect()
	TestFixtures.check(res, "hud top right holds a 56 x 56 bell slot left of the settings gear",
		hud.bell_slot != null and hud.bell_slot.custom_minimum_size == Vector2(56, 56)
			and slot_rect.end.x <= gear_rect.position.x
			and absf(slot_rect.position.y - gear_rect.position.y) <= 1.0
			and hud.bell_slot is NotificationBell and hud.bell() == hud.bell_slot
			and hud.bell_slot.get_node_or_null("HelpTarget") != null,
		"slot %s gear %s" % [slot_rect, gear_rect])
	TestFixtures.check(res, "hud bell is a SettingsButton scene like mail and settings",
		hud.bell_slot is SettingsButton and hud.mail_button is SettingsButton
			and hud.bell_slot.icon_rect.icon_id == "bell" and hud.bell_slot.icon_rect.pixel_scale == 2,
		"id %s scale %d" % [hud.bell_slot.icon_rect.icon_id, hud.bell_slot.icon_rect.pixel_scale])
	hud.queue_free()


#Presses Take Me There on an already-open lock dialog and returns the target it sends GameState.
static func press_take_me_there(dialog: FeatureLockDialog) -> Dictionary:
	if dialog == null:
		return {}
	var seen: Array[Dictionary] = []
	var catcher := func(target: Dictionary) -> void: seen.append(target)
	GameState.go_to_plans_requested.connect(catcher)
	dialog.press_take_me_there()
	GameState.go_to_plans_requested.disconnect(catcher)
	return {} if seen.is_empty() else seen[0]


#The HUD answers that request by opening My Mercday, so the popup is closed again here.
static func _take_me_there(hud: GameHUD) -> Dictionary:
	var target: Dictionary = press_take_me_there(hud.lock_dialog())
	hud.popup().close()
	return target


#The two lines the feature lock dialog prints, empty while it never opened.
static func lock_lines(hud: GameHUD) -> Array[String]:
	var dialog: FeatureLockDialog = hud.lock_dialog()
	if dialog == null:
		return ["", ""]
	return [dialog.lock_panel.line1_label.text, dialog.lock_panel.line2_label.text]


static func _case_locks(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var bazaar: GridMenuButton = hud.button_of(&"bazaar")
	var promotions: GridMenuButton = hud.button_of(&"promotions")
	SubscriptionManager.set_state(SubscriptionManager.Plan.PRO, {})
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud locks the bazaar and promotions tiles below Enterprise",
		bazaar.locked and promotions.locked and bazaar.visible and promotions.visible
			and bazaar.tooltip_text == PLAN_TIP and promotions.tooltip_text == PLAN_TIP,
		"bazaar %s / %s promotions %s / %s" % [bazaar.locked, bazaar.tooltip_text,
			promotions.locked, promotions.tooltip_text])
	TestFixtures.check(res, "hud locked tile greys its icon, dims its label and shows the badge",
		bazaar.icon_rect.tint.is_equal_approx(GridMenuButton.GRAY_TINT)
			and bazaar.caption_color().is_equal_approx(GuiColors.LOCKED_TEXT)
			and bazaar.lock_badge.visible and bazaar.lock_icon.texture != null,
		"tint %s label %s badge %s" % [bazaar.icon_rect.tint, bazaar.caption_color(),
			bazaar.lock_badge.visible])
	bazaar.press()
	await host.get_tree().process_frame
	var plan_lines: Array[String] = lock_lines(hud)
	TestFixtures.check(res, "hud bazaar plan lock names the plan and never opens the window",
		hud.lock_dialog() != null and hud.lock_dialog().visible and not hud.popup().is_open()
			and plan_lines[0] == PLAN_LINE1
			and plan_lines[1] == BAZAAR_PLAN_LINE2,
		"lines %s open %s" % [plan_lines, hud.popup().is_open()])
	var plan_target: Dictionary = _take_me_there(hud)
	TestFixtures.check(res, "hud plan lock take me there asks for the plans page",
		String(plan_target.get("tab", "")) == "plans" and not plan_target.has("upgrade"),
		"target %s" % plan_target)
	promotions.press()
	await host.get_tree().process_frame
	var promo_plan_lines: Array[String] = lock_lines(hud)
	TestFixtures.check(res, "hud promotions plan lock names promotions in its second line",
		promo_plan_lines[0] == PLAN_LINE1
			and promo_plan_lines[1] == PROMO_PLAN_LINE2,
		"lines %s" % [promo_plan_lines])
	hud.lock_dialog().press_close()
	SubscriptionManager.set_state(SubscriptionManager.Plan.ENTERPRISE, {})
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud upgrade lock tooltips point at Enterprise Customize",
		bazaar.locked and promotions.locked
			and bazaar.tooltip_text == BAZAAR_UP_TIP and promotions.tooltip_text == PROMO_UP_TIP,
		"bazaar %s promotions %s" % [bazaar.tooltip_text, promotions.tooltip_text])
	bazaar.press()
	await host.get_tree().process_frame
	var up_lines: Array[String] = lock_lines(hud)
	TestFixtures.check(res, "hud bazaar upgrade lock names the bazaar upgrade",
		not hud.popup().is_open() and up_lines[0] == BAZAAR_UP_LINE1
			and up_lines[1] == BAZAAR_UP_LINE2,
		"lines %s open %s" % [up_lines, hud.popup().is_open()])
	var up_target: Dictionary = _take_me_there(hud)
	TestFixtures.check(res, "hud upgrade lock take me there asks for the bazaar upgrade row",
		String(up_target.get("tab", "")) == "customize"
			and String(up_target.get("upgrade", "")) == "bazaar"
			and int(up_target.get("tier", 0)) == 1,
		"target %s" % up_target)
	promotions.press()
	await host.get_tree().process_frame
	var promo_up_lines: Array[String] = lock_lines(hud)
	TestFixtures.check(res, "hud promotions upgrade lock names the promotions upgrade",
		promo_up_lines[0] == PROMO_UP_LINE1
			and promo_up_lines[1] == PROMO_UP_LINE2,
		"lines %s" % [promo_up_lines])
	var promo_up_target: Dictionary = _take_me_there(hud)
	TestFixtures.check(res, "hud promotions upgrade take me there asks for its own row",
		String(promo_up_target.get("tab", "")) == "customize"
			and String(promo_up_target.get("upgrade", "")) == "promotions"
			and int(promo_up_target.get("tier", 0)) == 1,
		"target %s" % promo_up_target)
	SubscriptionManager.max_out()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud clears both locks once the upgrades are owned",
		not bazaar.locked and not promotions.locked and not bazaar.lock_badge.visible
			and bazaar.tooltip_text == "",
		"bazaar %s promotions %s" % [bazaar.locked, promotions.locked])
	promotions.press()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud unlocked promotions tile opens its window", hud.popup().is_open(),
		"popup %s" % hud.popup().current())
	hud.popup().close()
	hud.queue_free()


#The lock table holds ids only: UpgradeDefs owns every upgrade name and tier count.
static func _case_lock_tables(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var repeated: Array[String] = []
	var mismatch: Array[String] = []
	for key: StringName in GameHUD.LOCK_DEFS:
		var row: Dictionary = GameHUD.LOCK_DEFS[key]
		if row.has("upgrade") or row.has("tiers"):
			repeated.append(String(key))
		var id: String = String(key)
		var props: Dictionary = hud.lock_props(key)
		if String(props.get("upgrade", "")) != UpgradeDefs.name_of(id):
			mismatch.append("%s name %s" % [key, props.get("upgrade", "")])
		if int(props.get("tiers", 0)) != maxi(1, UpgradeDefs.tier_count(id)):
			mismatch.append("%s tiers %s" % [key, props.get("tiers", 0)])
	TestFixtures.check(res, "hud lock rows carry no upgrade name and no tier count of their own",
		repeated.is_empty(), "rows %s" % [repeated])
	TestFixtures.check(res, "hud lock props read the name and the tier count from UpgradeDefs",
		mismatch.is_empty() and GameHUD.LOCK_DEFS.size() == 2,
		"%d rows, %s" % [GameHUD.LOCK_DEFS.size(), mismatch])
	hud.queue_free()


#Every dot source reports nothing unseen, so a dot that stays on is the HUD's own fault.
static func _quiet_managers() -> void:
	FinanceManager.mark_offers_seen()
	PromotionsManager.mark_seen()
	LegalManager.mark_fines_seen()
	LegalManager.mark_captures_seen()
	for id: int in GameState.unclaimed_ids():
		GameState.mark_seen(id)


static func _dots_on(hud: GameHUD) -> Array[StringName]:
	var out: Array[StringName] = []
	for i in 9:
		if hud.button(i).dot_node.on:
			out.append(KEYS[i])
	return out


static func _only_dot(hud: GameHUD, key: StringName) -> bool:
	var on: Array[StringName] = _dots_on(hud)
	return on.size() == 1 and on.has(key)


static func _case_dots(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	_quiet_managers()
	hud.refresh_dots()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud shows no dot while every manager is caught up",
		_dots_on(hud).is_empty(), "on %s" % [_dots_on(hud)])
	var none: Array[int] = []
	LegalManager.add_fine(1, "Trespass", none, -1, 50, 10)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud legal dot follows an unread fine on the manager signal",
		_only_dot(hud, &"legal"), "on %s" % [_dots_on(hud)])
	var legal_dot: NotificationDot = hud.button_of(&"legal").dot_node
	TestFixtures.check(res, "the unlocked tile pins its dot through NotificationDot.pin",
		legal_dot.offset_right == -GridMenuButton.DOT_INSET
			and legal_dot.offset_left
				== -GridMenuButton.DOT_INSET - NotificationDot.FRAME_SIZE.x
			and legal_dot.offset_top == GridMenuButton.DOT_INSET
			and legal_dot.offset_bottom
				== GridMenuButton.DOT_INSET + NotificationDot.FRAME_SIZE.y,
		"left %.1f right %.1f top %.1f bottom %.1f" % [legal_dot.offset_left,
			legal_dot.offset_right, legal_dot.offset_top, legal_dot.offset_bottom])
	LegalManager.mark_fines_seen()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud legal dot clears on the manager signal once the fines are seen",
		_dots_on(hud).is_empty(), "on %s" % [_dots_on(hud)])
	LegalManager.add_capture(-1, 1, "Brawling", -1, 10, 120)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud legal dot follows an unread capture on the manager signal",
		_only_dot(hud, &"legal"), "on %s" % [_dots_on(hud)])
	LegalManager.mark_captures_seen()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud legal dot clears on the manager signal once the captures are seen",
		_dots_on(hud).is_empty(), "on %s" % [_dots_on(hud)])
	FinanceManager.reset()
	LoanFixtures.seed_fixture()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud finance dot follows an unread loan offer",
		_only_dot(hud, &"finance"), "on %s" % [_dots_on(hud)])
	FinanceManager.mark_offers_seen()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud finance dot clears once the offers are seen",
		_dots_on(hud).is_empty(), "on %s" % [_dots_on(hud)])
	PromotionsManager.reset()
	GuiHiringTests.lay_board()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud finance dot also reads unseen applicants",
		PromotionsManager.has_unseen() and _only_dot(hud, &"finance"),
		"unseen %s on %s" % [PromotionsManager.has_unseen(), _dots_on(hud)])
	PromotionsManager.mark_seen()
	await host.get_tree().process_frame
	var seeded: Array[int] = ResultsPreview.seed_results()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud contracts dot follows an unclaimed result",
		seeded.size() == 2 and _only_dot(hud, &"contracts"),
		"seeded %d on %s" % [seeded.size(), _dots_on(hud)])
	for id: int in GameState.unclaimed_ids():
		GameState.mark_seen(id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud contracts dot clears once the results are opened",
		_dots_on(hud).is_empty(), "on %s" % [_dots_on(hud)])
	TestFixtures.check(res, "hud never dots the tiles the design leaves clean",
		not hud.dot_state(&"bazaar") and not hud.dot_state(&"promotions")
			and not hud.dot_state(&"mercs") and not hud.dot_state(&"metrics"),
		"bazaar %s promotions %s" % [hud.dot_state(&"bazaar"), hud.dot_state(&"promotions")])
	LegalManager.reset()
	FinanceManager.mark_offers_seen()
	hud.queue_free()


#The contracts dot for postings the daily round brought in; opening the board views only its selected posting.
static func _case_posting_dot(res: Dictionary, host: Node) -> void:
	_fresh()
	TestFixtures.check(res, "a fresh game starts with no unseen posting",
		GameState.unseen_posting_ids().is_empty(), "unseen %s" % [GameState.unseen_posting_ids()])
	var hud := spawn_hud(host)
	await host.get_tree().process_frame
	await GameState.process_until(TrynnCalendar.START_MINUTE + CampaignClock.MINUTES_PER_DAY)
	_quiet_managers()
	hud.refresh_dots()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud contracts dot follows a posting the daily round brought in",
		not GameState.unseen_posting_ids().is_empty() and GameState.unclaimed_ids().is_empty()
		and _only_dot(hud, &"contracts"),
		"unseen %s unclaimed %s on %s" % [GameState.unseen_posting_ids(), GameState.unclaimed_ids(), _dots_on(hud)])
	hud.open_viewer(&"contracts")
	await host.get_tree().process_frame
	var found: Array[Node] = host.get_tree().root.find_children("*", "ContractViewer", true, false)
	var shown: int = (found[0] as ContractViewer).selected_id if not found.is_empty() else -1
	TestFixtures.check(res, "opening the contract viewer views only its selected posting; the dot follows the rest",
		shown >= 0 and not GameState.unseen_posting_ids().has(shown)
		and hud.dot_state(&"contracts") != GameState.unseen_posting_ids().is_empty(),
		"shown %d unseen %s on %s" % [shown, GameState.unseen_posting_ids(), _dots_on(hud)])
	var count: Dictionary = {"changed": 0, "seen": 0}
	var on_changed: Callable = func() -> void: count["changed"] = int(count["changed"]) + 1
	var on_seen: Callable = func() -> void: count["seen"] = int(count["seen"]) + 1
	GameState.contracts_changed.connect(on_changed)
	GameState.postings_seen.connect(on_seen)
	var source: ContractData = GameState.board.entries[0].contract
	var landed: BoardEntry = GameState.post_campaign_contract(source.duplicate() as ContractData, 0)
	GameState.contracts_changed.disconnect(on_changed)
	GameState.postings_seen.disconnect(on_seen)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a posting landing with the board open rebuilds it once, stays unseen and lights the dot",
		int(count["changed"]) == 1 and int(count["seen"]) == 0
		and GameState.unseen_posting_ids().has(landed.id) and hud.dot_state(&"contracts"),
		"changed %d seen %d unseen %s on %s" % [int(count["changed"]), int(count["seen"]),
			GameState.unseen_posting_ids(), _dots_on(hud)])
	hud.popup().close()
	hud.queue_free()
	await host.get_tree().process_frame


#The line the in-memory placeholder window carries, or "" when the popup holds a real viewer.
static func _placeholder_text(hud: GameHUD) -> String:
	var content: Node = hud.popup().current()
	if content == null:
		return ""
	var line: Label = content.get_node_or_null(^"DescriptionLabel") as Label
	if line == null:
		return ""
	return line.text


#True when the popup holds what this key routes to: the real viewer scene when one exists, or the
#placeholder named after the tile otherwise.
static func _shows(hud: GameHUD, key: StringName) -> bool:
	var content: Node = hud.popup().current()
	if content == null:
		return false
	var want: String = String(GameHUD.VIEWER_SCENES.get(key, ""))
	if want != "" and content.scene_file_path == want:
		return true
	return _placeholder_text(hud) == "%s is not available yet" % hud.label_of(key)


static func _case_routing(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var made: Node = hud.open_viewer(&"nowhere")
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud open_viewer shows a placeholder for a viewer it cannot load",
		made != null and hud.popup().current() == made
			and _placeholder_text(hud) == "nowhere is not available yet",
		"made %s text %s" % [made, _placeholder_text(hud)])
	hud.popup().close()
	hud.open_menu(2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud clients tile routes to the client viewer",
		hud.popup().is_open() and _shows(hud, &"clients"),
		"content %s" % hud.popup().current())
	hud.popup().close()
	var in_tree: Array[bool] = []
	var setup := func(opened: Node) -> void: in_tree.append(opened.is_inside_tree())
	var merc_view: Node = hud.open_viewer(&"mercs", setup)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud open_viewer runs its setup after the viewer joined the tree",
		merc_view is MercViewer and in_tree.size() == 1 and in_tree[0],
		"view %s in_tree %s" % [merc_view, in_tree])
	hud.popup().close()
	SubscriptionManager.set_state(SubscriptionManager.Plan.PRO, {})
	await host.get_tree().process_frame
	var blocked: Node = hud.open_viewer(&"bazaar")
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud open_viewer refuses a locked key and opens the dialog instead",
		blocked == null and not hud.popup().is_open()
			and hud.lock_dialog() != null and hud.lock_dialog().visible,
		"blocked %s open %s" % [blocked, hud.popup().is_open()])
	hud.lock_dialog().press_close()
	SubscriptionManager.max_out()
	await host.get_tree().process_frame
	GameState.go_to_plans({"tab": "plans"})
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud opens My Mercday when a lock asks for the plans page",
		hud.popup().is_open() and _shows(hud, &"mercday"),
		"content %s" % hud.popup().current())
	GameState.open_hiring(1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud swaps to My Finance when a campaign asks for hiring",
		hud.popup().is_open() and _shows(hud, &"finance"),
		"content %s" % hud.popup().current())
	hud.popup().close()
	NotificationCenter.reset()
	var entry_id: int = -1
	if not GameState.contracts.is_empty():
		entry_id = GameState.contracts[0].entry_id
	await _route_once(res, host, hud, NotificationData.TYPE_CONTRACT_COMPLETED, entry_id,
		"hud contract notice opens the contract viewer on its own posting")
	var offer_row: NotificationData = NotificationCenter.push(NotificationData.TYPE_LOAN_OFFER, 1)
	var offer_view: Node = hud.open_notification(offer_row)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud loan notice routes to My Finance and marks itself read",
		offer_view != null and _shows(hud, &"finance") and offer_row.read,
		"content %s read %s" % [hud.popup().current(), offer_row.read])
	hud.popup().close()
	await _route_once(res, host, hud, NotificationData.TYPE_EXPIRY_WARNING, entry_id,
		"hud expiry warning opens the contract viewer on its posting")
	await _route_once(res, host, hud, NotificationData.TYPE_EXPIRED, entry_id,
		"hud expired notice opens the contract viewer on its posting")
	var odd_row: NotificationData = NotificationCenter.push(&"somethingElse", 1)
	var odd_view: Node = hud.open_notification(odd_row)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud reads a notice it has no route for and opens nothing",
		odd_view == null and not hud.popup().is_open() and odd_row.read,
		"view %s open %s read %s" % [odd_view, hud.popup().is_open(), odd_row.read])
	TestFixtures.check(res, "hud open_notification ignores a null notice",
		hud.open_notification(null) == null and not hud.popup().is_open(), "null notice")
	NotificationCenter.reset()
	hud.queue_free()


#Opens a contract notice of that type and checks it lands on its posting, read, then closes the popup.
static func _route_once(res: Dictionary, host: Node, hud: GameHUD, type: StringName, entry_id: int,
		label: String) -> void:
	var row: NotificationData = NotificationCenter.push(type, entry_id)
	var view: Node = hud.open_notification(row)
	await host.get_tree().process_frame
	TestFixtures.check(res, label,
		view is ContractViewer and (view as ContractViewer).selected_id == entry_id and row.read,
		"view %s selected %d entry %d read %s" % [view,
			(view as ContractViewer).selected_id if view is ContractViewer else -2, entry_id, row.read])
	hud.popup().close()


static func _case_fly(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var fly: MoneyFly = hud.money_fly()
	var money: MoneyMenu = hud.bottom_bar.money_menu()
	var launch: Array[int] = await _fly_income(res, host, fly, money)
	_fly_arcs(res, fly)
	_fly_split_cap(res)
	_fly_strips(res, fly, money, launch[0], launch[1])
	var done: Array[int] = await _fly_restart(res, host, fly, money)
	await _fly_spend(res, host, fly, money, done)
	_fly_big(res, fly, money)
	fly.finish_now()
	hud.queue_free()


#Returns the bank before the income fly and the balance the counter showed at launch.
static func _fly_income(res: Dictionary, host: Node, fly: MoneyFly, money: MoneyMenu) -> Array[int]:
	TestFixtures.check(res, "hud money fly waits idle over the HUD and aims at the counter",
		fly != null and not fly.is_flying() and not fly.visible and fly.counter() == money
			and fly.z_index == 200 and fly.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"flying %s visible %s counter %s z %d" % [fly.is_flying(), fly.visible, fly.counter(),
			fly.z_index])
	GameState.fly_money(0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud money fly ignores a zero amount", not fly.is_flying(),
		"flying %s" % fly.is_flying())
	var before: int = GameState.bank_notes
	GameState.fly_money(500)
	var launch_shown: int = money.shown()
	money._process(0.02)
	var first_frame_shown: int = money.shown()
	var land_times: PackedFloat32Array = fly.tick_times()
	var land_clock: float = land_times[0]
	for t: float in land_times:
		land_clock = minf(land_clock, t)
	land_clock += 0.0001
	money._process(land_clock - 0.02)
	var expected_shown: int = before - 500
	for i in land_times.size():
		if land_times[i] <= land_clock:
			expected_shown += fly.note_value(i)
	var landed_shown: int = money.shown()
	TestFixtures.check(res, "the counter holds the old balance until the first sprite lands",
		launch_shown == before - 500 and first_frame_shown == before - 500 and landed_shown == expected_shown
			and landed_shown != launch_shown,
		"launch %d first %d landed %d expected %d before %d" % [launch_shown, first_frame_shown, landed_shown,
			expected_shown, before])
	TestFixtures.check(res, "hud money fly runs an income and tints the counter green",
		fly.is_flying() and fly.amount() == 500 and fly.visible
			and money.tint().is_equal_approx(MoneyMenu.GAIN_COLOR)
			and GameState.bank_notes == before,
		"amount %d tint %s notes %d" % [fly.amount(), money.tint(), GameState.bank_notes])
	return [before, launch_shown]


static func _fly_arcs(res: Dictionary, fly: MoneyFly) -> void:
	fly.set_time(fly.note_launch(0))
	var start_pos: Vector2 = fly.note_position(0)
	fly.set_time(fly.note_launch(0) + fly.note_span(0) * 0.5)
	var mid_pos: Vector2 = fly.note_position(0)
	var mid_alpha: float = fly.note_opacity(0)
	fly.set_time(fly.note_launch(0) + fly.note_span(0))
	var end_pos: Vector2 = fly.note_position(0)
	var mid_p: float = pow(0.5, fly.note_ease(0))
	var mid_line: Vector2 = start_pos.lerp(end_pos, mid_p)
	var mid_arc: Vector2 = NoteIcon.arc_point(start_pos, end_pos, mid_p, fly.note_height(0))
	TestFixtures.check(res, "hud money fly arcs its sprites into the counter",
		start_pos.is_equal_approx(fly.note_start(0))
			and end_pos.is_equal_approx(fly.counter_point())
			and (mid_arc.y < mid_line.y) == (fly.note_height(0) > 0.0)
			and not mid_pos.is_equal_approx(mid_line)
			and fly.note_positions().size() == fly.count()
			and mid_alpha == 1.0 and fly.note_opacity(0) == 0.0,
		"start %s mid %s end %s alpha %.1f" % [start_pos, mid_pos, end_pos, mid_alpha])
	var starts_seen: Dictionary = {}
	var starts_ok: bool = true
	var arc_varies: bool = false
	var bow_varies: bool = false
	var span_varies: bool = false
	var ranges_ok: bool = true
	var lands_ok: bool = true
	for i in fly.count():
		var grid: Vector2 = MoneyFly.START_ORIGIN + Vector2(float(i % MoneyFly.START_COLUMNS) * MoneyFly.START_STEP.x,
			floorf(float(i) / float(MoneyFly.START_COLUMNS)) * MoneyFly.START_STEP.y)
		var offset: Vector2 = fly.note_start(i) - grid
		starts_seen[fly.note_start(i)] = true
		starts_ok = starts_ok and absf(offset.x) <= MoneyFly.START_JITTER + 1.0 \
			and absf(offset.y) <= MoneyFly.START_JITTER + 1.0
		arc_varies = arc_varies or not is_equal_approx(fly.note_height(i), fly.note_height(0))
		bow_varies = bow_varies or not is_equal_approx(fly.note_bow(i), fly.note_bow(0))
		span_varies = span_varies or not is_equal_approx(fly.note_span(i), fly.note_span(0))
		ranges_ok = ranges_ok and fly.note_span(i) >= MoneyFly.NOTE_SPAN * MoneyFly.SPAN_MIN - 0.0001 \
			and fly.note_span(i) <= MoneyFly.NOTE_SPAN * MoneyFly.SPAN_MAX + 0.0001 \
			and absf(fly.note_height(i)) >= MoneyFly.ARC_HEIGHT * MoneyFly.ARC_MIN - 0.001 \
			and absf(fly.note_height(i)) <= MoneyFly.ARC_HEIGHT * MoneyFly.ARC_MAX + 0.001 \
			and fly.note_ease(i) >= MoneyFly.EASE_MIN and fly.note_ease(i) <= MoneyFly.EASE_MAX \
			and fly.note_launch(i) + fly.note_span(i) <= fly.duration() + 0.0001
		fly.set_time(fly.note_launch(i) + fly.note_span(i))
		var landed: Vector2 = fly.note_position(i)
		fly.set_time(fly.note_launch(i))
		var launched: Vector2 = fly.note_position(i)
		lands_ok = lands_ok and landed.distance_to(fly.counter_point()) <= 0.5 \
			and launched.distance_to(fly.note_start(i)) <= 0.5
	fly.set_time(MoneyFly.NOTE_SPAN)
	TestFixtures.check(res, "money fly notes spread their starts", starts_seen.size() >= fly.count() / 2 and starts_ok,
		"distinct %d within jitter %s" % [starts_seen.size(), starts_ok])
	TestFixtures.check(res, "money fly notes vary arc, bow and pace",
		arc_varies and bow_varies and span_varies and ranges_ok,
		"arc %s bow %s span %s ranges %s" % [arc_varies, bow_varies, span_varies, ranges_ok])
	TestFixtures.check(res, "money fly notes all land on the counter", lands_ok, "landed %s" % lands_ok)
	var fresh: MoneyFly = (load("res://Scenes/GUI/HUD/MoneyFly.tscn") as PackedScene).instantiate() as MoneyFly
	var fresh_grid: Vector2 = MoneyFly.START_ORIGIN + Vector2(float(5 % MoneyFly.START_COLUMNS) * MoneyFly.START_STEP.x,
		floorf(5.0 / float(MoneyFly.START_COLUMNS)) * MoneyFly.START_STEP.y)
	TestFixtures.check(res, "money fly reads fixed values before any play",
		fresh.note_start(5).is_equal_approx(fresh_grid) and is_equal_approx(fresh.note_span(5), MoneyFly.NOTE_SPAN)
			and is_equal_approx(fresh.note_launch(5), 5.0 * MoneyFly.NOTE_STAGGER)
			and is_equal_approx(fresh.note_height(5), MoneyFly.ARC_HEIGHT) and fresh.note_bow(5) == 0.0
			and fresh.count() == 0 and fresh.note_value(5) == 0,
		"start %s span %.3f launch %.3f" % [fresh.note_start(5), fresh.note_span(5), fresh.note_launch(5)])
	fresh.free()


static func _fly_split_cap(res: Dictionary) -> void:
	TestFixtures.check(res, "money fly splits the amount into its five tiers",
		MoneyFly.split(137) == PackedInt32Array([2, 1, 1, 0, 2]) and MoneyFly.split(125) == PackedInt32Array([2, 1, 0, 0, 0])
			and MoneyFly.split(30) == PackedInt32Array([0, 0, 3, 0, 0]) and MoneyFly.split(26) == PackedInt32Array([0, 0, 2, 1, 1])
			and MoneyFly.split(25) == PackedInt32Array([0, 0, 2, 0, 5]) and MoneyFly.split(16) == PackedInt32Array([0, 0, 1, 0, 6])
			and MoneyFly.split(10) == PackedInt32Array([0, 0, 0, 0, 10]) and MoneyFly.split(124) == PackedInt32Array([0, 0, 12, 0, 4])
			and MoneyFly.split(0) == PackedInt32Array([0, 0, 0, 0, 0]),
		"137 %s 125 %s 30 %s 26 %s 25 %s 16 %s 10 %s 124 %s 0 %s" % [MoneyFly.split(137), MoneyFly.split(125),
			MoneyFly.split(30), MoneyFly.split(26), MoneyFly.split(25), MoneyFly.split(16), MoneyFly.split(10),
			MoneyFly.split(124), MoneyFly.split(0)])
	var cap_gems: PackedInt32Array = MoneyFly.capped(MoneyFly.split(10000))
	var cap_mixed: PackedInt32Array = MoneyFly.capped(MoneyFly.split(2641))
	var cap_bills: PackedInt32Array = MoneyFly.capped(MoneyFly.split(2609))
	var mixed_present: bool = true
	for c: int in cap_mixed:
		mixed_present = mixed_present and c >= 1
	TestFixtures.check(res, "money fly caps the sprites at 48 and keeps every tier",
		_tier_sum(cap_gems) == MoneyFly.MAX_SPRITES and cap_gems[0] >= 1
			and MoneyFly.split(2641) == PackedInt32Array([52, 1, 1, 1, 1]) and mixed_present
			and _tier_sum(cap_mixed) <= MoneyFly.MAX_SPRITES and MoneyFly.sprite_count(2641) == _tier_sum(cap_mixed)
			and MoneyFly.split(2609) == PackedInt32Array([52, 0, 0, 1, 4]) and cap_bills[3] >= 1 and cap_bills[4] >= 1
			and _tier_sum(cap_bills) <= MoneyFly.MAX_SPRITES and MoneyFly.sprite_count(2609) == _tier_sum(cap_bills)
			and MoneyFly.sprite_count(137) == 6 and MoneyFly.sprite_count(5) == 5 and MoneyFly.sprite_count(0) == 0,
		"10000 %s 2641 %s 2609 %s" % [cap_gems, cap_mixed, cap_bills])
	TestFixtures.check(res, "money fly pacing runs 0.5 s to 2 s",
		is_equal_approx(MoneyFly.fly_duration(1), 0.5) and is_equal_approx(MoneyFly.fly_duration(48), 2.0)
			and MoneyFly.fly_duration(16) > 0.5 and MoneyFly.fly_duration(16) < 2.0
			and MoneyFly.fly_duration(48) <= MoneyFly.DURATION,
		"1 %.3f 16 %.3f 48 %.3f" % [MoneyFly.fly_duration(1), MoneyFly.fly_duration(16), MoneyFly.fly_duration(48)])


static func _fly_strips(res: Dictionary, fly: MoneyFly, money: MoneyMenu, before: int, launch_shown: int) -> void:
	TestFixtures.check(res, "hud counter starts the fly back at the old balance and ticks toward the bank",
		money.is_ticking() and launch_shown == before - 500, "launch %d before %d" % [launch_shown, before])
	var gems_ok: bool = fly.count() == 10
	for i in fly.count():
		gems_ok = gems_ok and fly.note_value(i) == 50 and fly.note_tier(i) == MoneyFly.TIER_GEM
	TestFixtures.check(res, "every sprite has a tier, a cell from its sheet and values that sum to the amount",
		gems_ok and _sprites_valid(fly) and MoneyFly.split(500) == PackedInt32Array([10, 0, 0, 0, 0]),
		"count %d values %s" % [fly.count(), fly.note_values()])
	TestFixtures.check(res, "the money sprite strip loads",
		MoneyFly.SPRITES != null and MoneyFly.SPRITES.get_size() == Vector2(256.0, 32.0),
		"size %s" % [MoneyFly.SPRITES.get_size() if MoneyFly.SPRITES != null else Vector2.ZERO])
	TestFixtures.check(res, "the gem sprite strip loads",
		MoneyFly.GEM_SPRITES != null and MoneyFly.GEM_SPRITES.get_size() == Vector2(416.0, 32.0),
		"size %s" % [MoneyFly.GEM_SPRITES.get_size() if MoneyFly.GEM_SPRITES != null else Vector2.ZERO])


#Returns the amounts the fly reported through finished, filled as later flies end.
static func _fly_restart(res: Dictionary, host: Node, fly: MoneyFly, money: MoneyMenu) -> Array[int]:
	GameState.bank_notes = 777
	GameState.money_changed.emit(777)
	var mid_run: bool = money.is_ticking() and money.shown() < 777
	money.finish_ticks()
	TestFixtures.check(res, "hud counter restarts its run on money_changed mid fly and lands on the bank",
		mid_run and money.text().contains("777") and fly.is_flying(), "text %s" % money.text())
	var done: Array[int] = []
	fly.finished.connect(func(paid: int) -> void: done.append(paid))
	fly.finish_now()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud money fly reports what it carried and clears the tint",
		not fly.is_flying() and not fly.visible and done.size() == 1 and done[0] == 500
			and money.tint().is_equal_approx(MoneyMenu.IDLE_COLOR),
		"done %s tint %s" % [done, money.tint()])
	return done


static func _fly_spend(res: Dictionary, host: Node, fly: MoneyFly, money: MoneyMenu, done: Array[int]) -> void:
	GameState.fly_money(-250)
	fly.set_time(fly.note_launch(0))
	var loss_start: Vector2 = fly.note_position(0)
	fly.set_time(fly.note_launch(0) + fly.note_span(0))
	var loss_end: Vector2 = fly.note_position(0)
	TestFixtures.check(res, "hud money fly runs a spend out of the counter and tints it red",
		fly.is_flying() and fly.amount() == -250
			and money.tint().is_equal_approx(MoneyMenu.LOSS_COLOR)
			and loss_start.is_equal_approx(fly.counter_point())
			and loss_end.is_equal_approx(fly.note_start(0)),
		"amount %d tint %s start %s end %s" % [fly.amount(), money.tint(), loss_start, loss_end])
	var leave_times: PackedFloat32Array = fly.tick_times()
	var launch_ticks: bool = leave_times.size() == fly.count()
	var leave_clock: float = leave_times[0]
	for i in leave_times.size():
		launch_ticks = launch_ticks and leave_times[i] == fly.note_launch(i)
		leave_clock = minf(leave_clock, leave_times[i])
	leave_clock += 0.001
	var leave_expected: int = GameState.bank_notes + 250
	for i in leave_times.size():
		if leave_times[i] <= leave_clock:
			leave_expected -= fly.note_value(i)
	money._process(leave_clock)
	TestFixtures.check(res, "a spend ticks at launch",
		launch_ticks and money.shown() == leave_expected and money.shown() != GameState.bank_notes + 250,
		"ticks at launch %s shown %d expected %d" % [launch_ticks, money.shown(), leave_expected])
	money._process(fly.duration())
	TestFixtures.check(res, "the ticks end as the last sprite leaves",
		not money.is_ticking() and money.shown() == GameState.bank_notes,
		"ticking %s shown %d bank %d" % [money.is_ticking(), money.shown(), GameState.bank_notes])
	fly.set_time(fly.duration() - 0.001)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "hud money fly stops itself at the end of its run and drops the tint",
		not fly.is_flying() and not fly.visible and done.size() == 2 and done[1] == -250
			and money.tint().is_equal_approx(MoneyMenu.IDLE_COLOR),
		"flying %s done %s tint %s" % [fly.is_flying(), done, money.tint()])


static func _fly_big(res: Dictionary, fly: MoneyFly, money: MoneyMenu) -> void:
	GameState.fly_money(2609)
	var big_sum: int = 0
	for v: int in fly.note_values():
		big_sum += v
	#Tick times are stored as 32-bit floats, so the last can sit a hair past the 64-bit duration.
	var big_end: float = fly.duration() + 0.0001
	var big_times: PackedFloat32Array = fly.tick_times()
	var big_times_ok: bool = big_times.size() == fly.count()
	for t: float in big_times:
		big_times_ok = big_times_ok and t <= big_end
	var mixed: bool = false
	for i in fly.count():
		mixed = mixed or fly.note_tier(i) != fly.note_tier(0)
	money._process(big_end)
	TestFixtures.check(res, "a big fly keeps its sprites capped, its values whole and its tiers shuffled",
		fly.count() == MoneyFly.sprite_count(2609) and fly.count() <= MoneyFly.MAX_SPRITES and big_sum == 2609
			and _sprites_valid(fly) and big_times_ok and mixed and money.shown() == GameState.bank_notes,
		"count %d sum %d times %s mixed %s shown %d bank %d" % [fly.count(), big_sum, big_times_ok, mixed,
			money.shown(), GameState.bank_notes])


static func _tier_sum(counts: PackedInt32Array) -> int:
	var n: int = 0
	for c: int in counts:
		n += c
	return n


static func _sprites_valid(fly: MoneyFly) -> bool:
	var total: int = 0
	var ok: bool = fly.count() > 0 and fly.note_values().size() == fly.count()
	for i in fly.count():
		var cell: int = fly.note_cell(i)
		total += fly.note_value(i)
		match fly.note_tier(i):
			MoneyFly.TIER_GEM:
				ok = ok and cell >= 0 and cell < MoneyFly.GEM_CELLS
			MoneyFly.TIER_BUNDLE:
				ok = ok and cell == MoneyFly.BUNDLE_CELL
			MoneyFly.TIER_STACK:
				ok = ok and cell == MoneyFly.STACK_CELL
			MoneyFly.TIER_BILL:
				ok = ok and cell >= MoneyFly.BILL_CELL_FIRST and cell < MoneyFly.BILL_CELL_FIRST + MoneyFly.BILL_CELLS
			MoneyFly.TIER_COIN:
				ok = ok and cell >= 0 and cell < MoneyFly.COIN_CELLS
			_:
				ok = false
	return ok and total == absi(fly.amount())


#A cued fly of N notes plays exactly N money sounds, one per counter step, and no launch cue.
static func _case_tick_sounds(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	await host.get_tree().process_frame
	var money: MoneyMenu = hud.bottom_bar.money_menu()
	var sounds: Array[AudioStream] = GameSfx.config.money.sounds
	var plays: Array[int] = [0]
	var on_play: Callable = func(stream: AudioStream, _bus: String, _pitch: float) -> void:
		if sounds.has(stream):
			plays[0] += 1
	AudioManager.played.connect(on_play)
	await _fly_and_finish(host, money, 10)
	TestFixtures.check(res, "a cued fly of ten coins plays ten money sounds, one per sprite",
		plays[0] == 10 and money.shown() == GameState.bank_notes, "%d plays" % plays[0])
	hud.money_fly().finish_now()
	plays[0] = 0
	await _fly_and_finish(host, money, 137)
	AudioManager.played.disconnect(on_play)
	TestFixtures.check(res, "a cued fly of 137 plays six money sounds, one per sprite",
		plays[0] == 6 and money.shown() == GameState.bank_notes, "%d plays" % plays[0])
	hud.money_fly().finish_now()
	hud.queue_free()
	await host.get_tree().process_frame


#Flies amount, runs this counter to the end, finishes every other counter and waits two frames.
static func _fly_and_finish(host: Node, money: MoneyMenu, amount: int) -> void:
	GameState.fly_money(amount)
	money._process(MoneyFly.DURATION)
	for node: Node in host.get_tree().get_nodes_in_group(MoneyMenu.GROUP):
		if node != money:
			(node as MoneyMenu).finish_ticks()
	await TestFixtures.frames(host)


static func _case_tick_values(res: Dictionary) -> void:
	var up: Array[int] = MoneyMenu.tick_values(100, 350, 16)
	var rising: bool = true
	for i: int in range(1, up.size()):
		rising = rising and up[i] >= up[i - 1]
	TestFixtures.check(res, "sixteen counter ticks from 100 end on 350 and never fall",
		up.size() == 16 and up[-1] == 350 and up[0] >= 100 and rising, str(up))
	var down: Array[int] = MoneyMenu.tick_values(10, 7, 3)
	TestFixtures.check(res, "three counter ticks from 10 end on 7", str(down) == "[9, 8, 7]", str(down))
	var none: Array[int] = MoneyMenu.tick_values(10, 7, 0)
	TestFixtures.check(res, "zero counter ticks give the target alone", str(none) == "[7]", str(none))


#The HUD tip widgets in GameHUD wiring order, each with the text its tip must read.
static func _tip_widgets(hud: GameHUD) -> Array[Array]:
	return [[hud.bottom_bar.time_menu().calendar_button(), CalendarButton.TOOLTIP],
		[hud.mail_button, MailButton.MAIL_TIP], [hud.settings_button, SettingsButton.TOOLTIP],
		[hud.bell_slot, NotificationBell.BELL_TIP],
		[hud.bottom_bar.money_menu().expenses_label, MoneyMenu.EXPENSES_TIP]]


static func _case_hud_tips(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var tip: HudTooltip = hud.hud_tip
	var opened: Array[String] = []
	var bad: int = 0
	var closed: bool = true
	for pair: Array in _tip_widgets(hud):
		var w: Control = pair[0]
		w.mouse_entered.emit()
		var ok: bool = w.tooltip_text == "" and tip.visible and tip.title_label.text == String(pair[1]) \
			and tip.owner_widget() == w and not tip.get_global_rect().intersects(w.get_global_rect())
		bad += 0 if ok else 1
		opened.append("%s %s" % [w.name, ok])
		w.mouse_exited.emit()
		closed = closed and not tip.visible
	TestFixtures.check(res, "each HUD tip widget has no engine tooltip and opens the HUD tip with its text",
		bad == 0, ", ".join(opened))
	TestFixtures.check(res, "leaving a HUD tip widget hides the tip", closed, "all hidden %s" % closed)
	var gear: Control = hud.settings_button
	var anchor: Rect2 = gear.get_global_rect()
	tip.show_tip(anchor, SettingsButton.TOOLTIP)
	var free_box: Rect2 = tip.get_global_rect()
	var crowd: Array[Rect2] = [free_box.grow(2.0)]
	tip.hide_tip()
	tip.avoid_source = func() -> Array[Rect2]: return crowd
	gear.mouse_entered.emit()
	var box: Rect2 = tip.get_global_rect()
	TestFixtures.check(res, "a crowd on the first side moves the box clear of it and of the anchor",
		tip.visible and not box.intersects(crowd[0]) and not box.intersects(anchor),
		"first %s box %s side %s" % [free_box, box, tip.side])
	gear.mouse_exited.emit()
	tip.avoid_source = hud.map_labels.shown_rects
	var view: Rect2 = hud.root.get_viewport_rect()
	var corners: Array[String] = []
	bad = 0
	for corner: Vector2 in [view.position, Vector2(view.end.x, view.position.y), Vector2(view.position.x, view.end.y),
			view.end]:
		var at: Rect2 = Rect2(corner.clamp(view.position, view.end - Vector2(40, 40)), Vector2(40, 40))
		tip.show_tip(at, MoneyMenu.EXPENSES_TIP)
		var inside: bool = view.encloses(tip.get_global_rect())
		bad += 0 if inside else 1
		corners.append("%s %s" % [corner, inside])
	tip.hide_tip()
	TestFixtures.check(res, "the HUD tip box stays inside the viewport at the four window corners",
		bad == 0, ", ".join(corners))
	var labels: MapLabels = hud.map_labels
	var old_visible: PackedInt32Array = labels._visible.duplicate()
	var old_rects: Array[Rect2] = labels._rects.duplicate()
	var stubbed: bool = labels.shown_rects().is_empty()
	if stubbed:
		labels._set_hover(-1)
		labels._rects = [Rect2(40, 40, 60, 20)]
		labels._visible = PackedInt32Array([0])
	var first: int = labels.visible_records()[0]
	var under: Rect2 = labels.shown_rects()[0]
	labels.set_cover(Rect2(under.end + Vector2(4, 4), Vector2(30, 30)))
	var apart: bool = not labels.faded(first)
	labels.set_cover(under.grow(-2.0))
	var dim: bool = labels.faded(first)
	labels.set_cover(Rect2())
	var clear: bool = not labels.faded(first)
	if stubbed:
		labels._visible = old_visible
		labels._rects = old_rects
		labels.set_cover(Rect2())
	TestFixtures.check(res, "set_cover fades the label under the rect only and Rect2() clears it",
		apart and dim and clear, "record %d stub %s apart %s faded %s cleared %s" % [first, stubbed, apart, dim, clear])
	hud.queue_free()


#The nine tiles name their own atlas cell: the row order, the scale and the full 16 x 16 cut.
static func _case_tile_ids(res: Dictionary) -> void:
	var want: Array[String] = ["mercs", "contracts", "clients", "promotions", "mercday",
		"finance", "legal", "bazaar", "metrics"]
	var got: Array[String] = []
	for entry: Dictionary in GameHUD.GRID_ENTRIES:
		got.append(String(entry.get("id", "")))
	TestFixtures.check(res, "the nine tiles name the design ids row by row", got == want,
		"ids %s" % str(got))
	var scales_ok: bool = GameHUD.GRID_ICON_SCALE == 4
	var known_ok: bool = true
	var keys_ok: bool = true
	for entry: Dictionary in GameHUD.GRID_ENTRIES:
		if not Icons.has(String(entry.get("id", ""))):
			known_ok = false
		if entry.has("icon") or entry.has("glyph"):
			keys_ok = false
	TestFixtures.check(res, "every tile row asks for scale 4 and a known atlas id",
		scales_ok and known_ok, "scales %s known %s" % [scales_ok, known_ok])
	TestFixtures.check(res, "no tile row carries a png path or a runtime glyph key",
		keys_ok, "rows %d" % GameHUD.GRID_ENTRIES.size())
	var cell_ok: bool = true
	var bake_ok: bool = true
	for id: String in want:
		if Icons.tex(id).get_size() != Vector2(16, 16):
			cell_ok = false
		if Icons.baked(id, 4, Icons.MODE_PLAIN).get_size() != Vector2(64, 64):
			bake_ok = false
	TestFixtures.check(res, "every tile id cuts the full 16 x 16 cell", cell_ok,
		"first %s" % str(Icons.tex(want[0]).get_size()))
	TestFixtures.check(res, "every tile id bakes to 64 x 64 at 4 px per art pixel", bake_ok,
		"first %s" % str(Icons.baked(want[0], 4, Icons.MODE_PLAIN).get_size()))


#A plans trip taken from a result: closing My Mercday reopens that result on the contract board, and
#only once. A swap to another viewer, an empty hold and a claimed entry all reopen nothing.
static func _case_plan_return(res: Dictionary, host: Node) -> void:
	var hud := await _hud_case(host)
	var seeded: Array[int] = ResultsPreview.seed_results()
	await host.get_tree().process_frame
	if seeded.is_empty():
		TestFixtures.check(res, "the plans return case has a result to trip from", false, "none seeded")
		hud.queue_free()
		return
	var entry_id: int = seeded[0]
	GameState.hold_result_return(entry_id)
	GameState.go_to_plans({"tab": "plans"})
	await host.get_tree().process_frame
	TestFixtures.check(res, "hud keeps the held result while My Mercday is up",
		_shows(hud, &"mercday") and GameState.result_return_id == entry_id,
		"content %s held %d" % [hud.popup().current(), GameState.result_return_id])
	hud.open_viewer(&"mercs")
	await TestFixtures.frames(host)
	TestFixtures.check(res, "leaving My Mercday for another viewer drops the held result",
		_shows(hud, &"mercs") and GameState.result_return_id == -1,
		"content %s held %d" % [hud.popup().current(), GameState.result_return_id])
	hud.popup().close()
	GameState.hold_result_return(entry_id)
	GameState.go_to_plans({"tab": "plans"})
	await host.get_tree().process_frame
	hud.popup().close()
	await TestFixtures.frames(host)
	var board: ContractViewer = hud.popup().current() as ContractViewer
	var replay: ContractResults = null
	if board != null:
		replay = board.results_panel() as ContractResults
	TestFixtures.check(res, "closing My Mercday reopens the held result on the contract board",
		replay != null and replay.result() != null and replay.result().entry_id == entry_id,
		"content %s panel %s" % [hud.popup().current(), replay])
	TestFixtures.check(res, "the reopened result claims itself and clears the hold",
		GameState.result_return_id == -1 and not GameState.is_unclaimed(entry_id),
		"held %d unclaimed %s" % [GameState.result_return_id, GameState.is_unclaimed(entry_id)])
	if board != null:
		board.close_results()
	hud.popup().close()
	await host.get_tree().process_frame
	GameState.go_to_plans({"tab": "plans"})
	await host.get_tree().process_frame
	hud.popup().close()
	await TestFixtures.frames(host)
	TestFixtures.check(res, "a second My Mercday close with nothing held reopens nothing",
		not hud.popup().is_open() and hud.popup().current() == null,
		"open %s content %s" % [hud.popup().is_open(), hud.popup().current()])
	GameState.result_return_id = entry_id
	GameState.go_to_plans({"tab": "plans"})
	await host.get_tree().process_frame
	hud.popup().close()
	await TestFixtures.frames(host)
	TestFixtures.check(res, "a claimed entry held for the return reopens nothing",
		not hud.popup().is_open() and GameState.result_return_id == -1,
		"open %s held %d" % [hud.popup().is_open(), GameState.result_return_id])
	for id: int in GameState.unclaimed_ids():
		GameState.mark_seen(id)
	hud.queue_free()
	await host.get_tree().process_frame
	GameState.set_speed(ClockRunner.Speed.PAUSE)


static func widgets_rig(host: Node) -> Node:
	await host.get_tree().process_frame
	GuiFrameStack.clear()
	var rig: Node = Node.new()
	var toggle: MainMenuToggle = MainMenuToggle.new()
	toggle.name = "Toggle"
	rig.add_child(toggle)
	var tip: HudTooltip = (load("res://Scenes/GUI/HUD/HudTooltip.tscn") as PackedScene).instantiate()
	tip.name = "Tip"
	rig.add_child(tip)
	var widgets: MapWidgets = (load("res://Scenes/GUI/HUD/MapWidgets.tscn") as PackedScene).instantiate()
	widgets.name = "Widgets"
	widgets.menu_toggle_path = NodePath("../Toggle")
	rig.add_child(widgets)
	host.add_child(rig)
	return rig


static func _case_coords(res: Dictionary, host: Node) -> void:
	if not (MapTestFixtures.require_baked(res, "block_nation") and MapTestFixtures.require_baked(res, "region_id")):
		return
	var rig: Node = await widgets_rig(host)
	var coords: MapCoords = (rig.get_node("Widgets") as MapWidgets).coords()
	var home: Vector2 = LocationPoint.home().img_px
	var regions: MapRegion = MapRegion.load_default()
	var nation: String = MapNations.short_name_of(MapData.nation_at_img(home))
	var rid: int = regions.id_at(home) if regions != null else -1
	var region: String = regions.name_of(rid) if rid >= 0 else ""
	var head: String = "%s (%s), " % [nation, region] if region != "" else nation + ", "
	var tail: RegEx = RegEx.create_from_string("^\\d+%s\\d\\d'[NS] \\d+%s\\d\\d'[EW], 0km$" % [char(176), char(176)])
	coords.update_for(home)
	var t: String = coords.text()
	TestFixtures.check(res, "MapCoords reads 'Kathaya[ (Region)], lat lon, 0km' at home", nation == "Kathaya"
		and t.begins_with(head) and tail.search(t.trim_prefix(head)) != null, "%s | home region %d '%s'" % [t, rid, region])
	rig.queue_free()
	GuiFrameStack.clear()


static func _case_module_hover(res: Dictionary, host: Node) -> void:
	var rig: Node = await widgets_rig(host)
	var contracts: ActiveContracts = (rig.get_node("Widgets") as MapWidgets).contracts()
	var active_run: ActiveRun = ActiveRun.new()
	active_run.entry_id = 987001
	GameState.active_contracts[active_run.entry_id] = active_run
	contracts.sync()
	var module: HudContractModule = contracts.module_for(active_run.entry_id)
	TestFixtures.check(res, "an active run gets one contract module", module != null, "module %s" % module)
	if module != null:
		(rig.get_node("Toggle") as MainMenuToggle).set_menu_visible(false)
		module.mouse_entered.emit()
		TestFixtures.check(res, "a module expands on hover", module.is_expanded(), "expanded false")
		(rig.get_node("Toggle") as MainMenuToggle).set_menu_visible(true)
		TestFixtures.check(res, "the menu toggle collapses it", not module.is_expanded(), "expanded true")
	GameState.active_contracts.erase(active_run.entry_id)
	contracts.sync()
	TestFixtures.check(res, "a settled run frees its module", contracts.module_for(active_run.entry_id) == null,
		"count %d" % contracts.module_count())
	rig.queue_free()


#The rail of the widgets rig with a map view and its labels: the cover tracks the rail, the registered labels and the
#module count.
static func _case_rail_cover(res: Dictionary, host: Node) -> void:
	if not MapData.has_bake():
		TestFixtures.skip(res, "the rail covers the labels under it", "needs the terrain bake")
		return
	var rig: Node = await widgets_rig(host)
	var view: MapView = MapTestFixtures.make_view(rig)
	var labels: MapLabels = (load("res://Scenes/Map/MapLabels.tscn") as PackedScene).instantiate() as MapLabels
	labels.map_view_path = NodePath("../" + String(view.name))
	rig.add_child(labels)
	var rail: ActiveContracts = (rig.get_node("Widgets") as MapWidgets).contracts()
	rail.setup(view)
	var active_run: ActiveRun = ActiveRun.new()
	active_run.entry_id = 987002
	GameState.active_contracts[active_run.entry_id] = active_run
	rail.sync()
	await TestFixtures.frames(host, 2)
	var box: Rect2 = rail.get_global_rect()
	var held: Rect2 = labels._covers.get(ActiveContracts.COVER, Rect2())
	var old_visible: PackedInt32Array = labels._visible.duplicate()
	var old_rects: Array[Rect2] = labels._rects.duplicate()
	labels._set_hover(-1)
	labels._rects = [Rect2(box.position - labels.global_position, box.size).grow(-2.0)]
	labels._visible = PackedInt32Array([0])
	labels._fade()
	var alpha: float = float(labels._faded.get(0, 1.0))
	labels._visible = old_visible
	labels._rects = old_rects
	labels._fade()
	TestFixtures.check(res, "the rail covers the labels under it", rail.is_visible_in_tree() and box.has_area()
		and held == box and is_zero_approx(alpha), "visible %s rail %s cover %s alpha %.2f" % [rail.is_visible_in_tree(),
		box, held, alpha])
	var had: bool = labels._covers.has(ActiveContracts.COVER)
	view.set_labels(null)
	var dropped: bool = not labels._covers.has(ActiveContracts.COVER)
	view.set_labels(labels)
	var back: Rect2 = labels._covers.get(ActiveContracts.COVER, Rect2())
	TestFixtures.check(res, "the cover follows the registered labels", had and dropped and back == rail.get_global_rect(),
		"had %s dropped %s back %s" % [had, dropped, back])
	GameState.active_contracts.erase(active_run.entry_id)
	rail.sync()
	TestFixtures.check(res, "a rail without modules clears the cover", not labels._covers.has(ActiveContracts.COVER),
		"cover %s rail %s" % [labels._covers.get(ActiveContracts.COVER, Rect2()), rail.get_global_rect()])
	GameState.active_contracts[active_run.entry_id] = active_run
	rail.sync()
	rig.queue_free()
	await host.get_tree().process_frame
	GameState.active_contracts.erase(active_run.entry_id)


static func _case_retext(res: Dictionary, host: Node) -> void:
	var tip: HudTooltip = (load("res://Scenes/GUI/HUD/HudTooltip.tscn") as PackedScene).instantiate()
	var widget: Control = Control.new()
	host.add_child(tip)
	host.add_child(widget)
	tip.attach(widget, "a")
	tip.retext(widget, "b")
	tip.retext(widget, "c")
	TestFixtures.check(res, "retext swaps the text and connects nothing more",
		tip.text_for(widget) == "c" and widget.mouse_entered.get_connections().size() == 1,
		"text %s links %d" % [tip.text_for(widget), widget.mouse_entered.get_connections().size()])
	tip.queue_free()
	widget.queue_free()


#A test HUD one frame in with the menu shut, its walker card layer (a bare one while the map has none) and the card slot
#of uid.
static func walker_rig(host: Node, uid: int) -> Dictionary:
	var hud: GameHUD = spawn_hud(host)
	await host.get_tree().process_frame
	GuiFrameStack.clear()
	var view: MapView = hud.root.get_node("MapView") as MapView
	var widgets: MapWidgets = hud.root.get_node("MapWidgets") as MapWidgets
	var toggle: MainMenuToggle = widgets.get_node_or_null(widgets.menu_toggle_path) as MainMenuToggle
	if toggle != null:
		toggle.set_menu_visible(false)
	var walkers: MapWalkerHud = widgets.walker_hud()
	var drawn: bool = walkers.layer() != null
	if not drawn:
		var spec: MapCardSpec = MapCardSpec.new()
		spec.group_kind = MapGroupState.Kind.WALKER
		spec.shader = load("res://Scripts/Map/Shaders/map_walker.gdshader") as Shader
		var bare: MapCardLayer = MapCardLayer.new()
		bare.setup(spec, MapCardAtlas.new())
		hud.add_child(bare)
		walkers.cards = bare
	var layer: MapCardLayer = walkers.layer()
	return {"hud": hud, "view": view, "widgets": widgets, "toggle": toggle, "walkers": walkers, "layer": layer,
		"drawn": drawn, "slot": layer.atlas.acquire(uid)}


#A merc card on the map: hover shows the merc tip, the lock and the clock act on it, a hurt merc flashes, a click opens
#the merc viewer.
static func _case_walker_tip(res: Dictionary, host: Node) -> void:
	_fresh()
	if GameState.roster.is_empty():
		TestFixtures.add_mercs(1)
	var target: MercView = GameState.roster.front()
	var rig: Dictionary = await walker_rig(host, target.uid)
	var view: MapView = rig["view"]
	var widgets: MapWidgets = rig["widgets"]
	var walkers: MapWalkerHud = rig["walkers"]
	var layer: MapCardLayer = rig["layer"]
	var toggle: MainMenuToggle = rig["toggle"]
	var slot: int = rig["slot"]
	var tip: HudTooltip = widgets.get_node(widgets.tooltip_path) as HudTooltip
	var kind: int = MapGroupState.Kind.WALKER
	GameState.set_speed(ClockRunner.Speed.PLAY)
	view.hovered.emit(kind, slot + 1)
	TestFixtures.check(res, "walker hover: the merc tip shows by the cursor",
		walkers.uid_at(kind, slot + 1) == target.uid and walkers.is_showing() and tip.visible
		and tip.title_label.text == DispatchRosterItem.merc_tip(target),
		"drawn layer %s slot %d uid %d text '%s'" % [rig["drawn"], slot, walkers.uid_at(kind, slot + 1),
		tip.title_label.text.c_escape()])
	var atlas: MapCardAtlas = layer.atlas
	var rest_cell: Image = atlas.image().get_region(Rect2i(atlas.cell_origin(slot, atlas.frames), atlas.cell_size))
	var walk_cell: Image = atlas.image().get_region(Rect2i(atlas.cell_origin(slot, 0), atlas.cell_size))
	var rest: Image = MercAppearance.rest_frame(target.uid)
	var want: Image = rest.duplicate() as Image if rest != null else Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	want.convert(Image.FORMAT_RGBA8)
	want.resize(atlas.cell_size.x, atlas.cell_size.y, Image.INTERPOLATE_NEAREST)
	TestFixtures.check(res, "walker atlas: the rest cell of the merc slot holds its rest frame and differs from walk frame 0",
		rest != null and slot >= 0 and rest_cell.get_data() == want.get_data() and rest_cell.get_data() != walk_cell.get_data(),
		"rest %s slot %d" % [rest != null, slot])
	view.hovered.emit(kind, 0)
	var off: bool = not walkers.is_showing() and not tip.visible
	view.hovered.emit(kind, slot + 1)
	toggle.set_menu_visible(true)
	var lock_hid: bool = widgets.is_locked() and not walkers.is_showing() and not tip.visible
	view.hovered.emit(kind, slot + 1)
	var lock_kept: bool = not walkers.is_showing() and not tip.visible
	toggle.set_menu_visible(false)
	TestFixtures.check(res, "walker hover: leaving the card or the widget lock hides the tip and a locked hover shows none",
		off and lock_hid and lock_kept, "off %s lock hid %s lock kept %s" % [off, lock_hid, lock_kept])
	var running: bool = layer.clock_running()
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	var paused: bool = layer.clock_running()
	view.hovered.emit(kind, slot + 1)
	var paused_tip: bool = walkers.is_showing()
	GameState.set_speed(ClockRunner.Speed.PLAY)
	TestFixtures.check(res, "walker clock: the cards wobble while the clock runs and rest while paused; the tip still shows",
		running and not paused and paused_tip and layer.clock_running() == MapTrainSound.clock_running(),
		"running %s paused %s tip %s" % [running, paused, paused_tip])
	GameState.merc_hurt.emit(1, target.uid)
	var flashed: float = layer.flash_value(slot)
	GameState.merc_hurt.emit(1, target.uid + 100000)
	TestFixtures.check(res, "merc_hurt flashes the card of that merc alone", is_equal_approx(flashed, 1.0)
		and layer.flash_value(slot + 1) == 0.0, "flash %.2f" % flashed)
	toggle.set_menu_visible(true)
	view.clicked.emit(kind, slot + 1)
	var locked_open: int = _viewers_on(widgets)
	toggle.set_menu_visible(false)
	view.clicked.emit(kind, slot + 1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "walker click: the merc viewer opens on the map widgets, never while they are locked",
		locked_open == 0 and _viewers_on(widgets) == 1 and not walkers.is_showing(),
		"locked %d open %d" % [locked_open, _viewers_on(widgets)])
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GuiFrameStack.clear()
	(rig["hud"] as Node).queue_free()
	await host.get_tree().process_frame


static func _viewers_on(node: Node) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child is ViewerPopup and not child.is_queued_for_deletion():
			count += 1
	return count


#A merc that loses HP in an event is stamped once on the run; GameState reads the stamps out as merc_hurt once per merc.
static func _case_hurt_stamps(res: Dictionary) -> void:
	var a: MercenaryData = MercenaryData.new()
	a.merc_uid = 9101
	a.current_hp = 20
	var b: MercenaryData = MercenaryData.new()
	b.merc_uid = 9102
	b.current_hp = 20
	var team: Array[MercenaryData] = [a, b]
	var hurt: Callable = func(_line: String) -> void: a.current_hp -= 1
	var run: ContractRun = ContractRun.make(null, team, hurt)
	var event: EventData = EventData.new()
	event.event_name = "Walker Probe"
	await ContractManager.run_event(event, run)
	var first: PackedInt32Array = run.hurt_uids.duplicate()
	var lost_b: bool = b.current_hp < 20
	run.line_fn = Callable()
	run.hurt_uids = PackedInt32Array()
	await ContractManager.run_event(null, run)
	var idle: int = run.hurt_uids.size()
	TestFixtures.check(res, "run_event stamps each merc that lost HP once and nothing when no HP is lost",
		a.current_hp < 20 and first.count(a.merc_uid) == 1 and first.count(b.merc_uid) == (1 if lost_b else 0)
		and idle == 0, "stamps %s a hp %d idle %d" % [first, a.current_hp, idle])
	run.hurt_uids = PackedInt32Array([a.merc_uid, b.merc_uid])
	var entry: BoardEntry = BoardEntry.new()
	entry.id = 9100
	entry.scheduler = ContractScheduler.new()
	entry.scheduler.run = run
	var seen: Array[String] = []
	var sink: Callable = func(entry_id: int, uid: int) -> void: seen.append("%d:%d" % [entry_id, uid])
	GameState.merc_hurt.connect(sink)
	GameState.emit_hurt(entry)
	GameState.emit_hurt(entry)
	GameState.emit_hurt(null)
	GameState.merc_hurt.disconnect(sink)
	TestFixtures.check(res, "emit_hurt sends merc_hurt once per stamped merc and clears the stamps",
		seen == ["9100:9101", "9100:9102"] and run.hurt_uids.is_empty(), "%s" % [seen])
