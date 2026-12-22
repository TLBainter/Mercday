class_name MainMenuToggleTests

#Escape toggle of the main menu grid. Run: the headless harness flag main-menu-toggle-tests.

const HUD_SCENE: String = "res://Scenes/GUI/HUD/GameHUD.tscn"
const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(3840, 2160)]


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	await _case_toggle(res, host)
	await _case_frame_open(res, host)
	await _case_signal(res, host)
	await _case_null_paths(res, host)
	await _case_widget_lock(res, host)
	await _case_toggle_button(res, host)
	await _case_chrome(res, host)
	await _case_hold(res, host)
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	for screen: Vector2i in SIZES:
		window.size = screen
		await host.get_tree().process_frame
		var scale: float = window.get_final_transform().get_scale().x
		TestFixtures.check(res, "at %s the canvas_items stretch draws at content scale %d" % [screen, screen.y / 720],
			is_equal_approx(scale, screen.y / 720.0), str(scale))
		await _case_under_menu(res, host, screen)
		await _case_chrome_under(res, host, screen)
		await _case_toggle_live(res, host, screen)
		await _case_window_over_guild(res, host, screen)
		await _case_pin_clip(res, host, screen)
		await _case_chip_fit(res, host, screen)
	window.size = kept
	return TestFixtures.summarize(res, "MAIN MENU TOGGLE")


static func _boot(host: Node) -> GameHUD:
	GuiFrameStack.clear()
	var hud: GameHUD = (load(HUD_SCENE) as PackedScene).instantiate()
	hud.autostart = false
	host.add_child(hud)
	hud.wire()
	await host.get_tree().process_frame
	return hud


static func _esc(toggle: MainMenuToggle) -> void:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = &"ui_cancel"
	ev.pressed = true
	toggle._unhandled_input(ev)


static func _case_toggle(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = await _boot(host)
	var toggle: MainMenuToggle = hud.get_node("Root/MainMenuToggle") as MainMenuToggle
	var grid: Control = hud.get_node("Root/MenuGrid") as Control
	var desc: Control = hud.get_node("Root/Description") as Control
	var map: MapView = hud.get_node("Root/MapView") as MapView
	TestFixtures.check(res, "the toggle node exists", toggle != null, "toggle %s" % toggle)
	TestFixtures.check(res, "the menu starts visible",
		toggle.is_menu_visible() and grid.visible and map.is_menu_open(),
		"state %s grid %s open %s" % [toggle.is_menu_visible(), grid.visible, map.is_menu_open()])
	_esc(toggle)
	TestFixtures.check(res, "ESC at depth 0 hides the grid and the description",
		not grid.visible and not desc.visible and not toggle.is_menu_visible(),
		"grid %s desc %s" % [grid.visible, desc.visible])
	TestFixtures.check(res, "ESC at depth 0 tells the map the menu is closed",
		not map.is_menu_open(), "open %s" % map.is_menu_open())
	if MapData.has_bake():
		TestFixtures.check(res, "the map is unlocked while the menu is hidden",
			not map.is_locked(), "locked %s" % map.is_locked())
	_esc(toggle)
	TestFixtures.check(res, "a second ESC shows the grid and the description",
		grid.visible and desc.visible and toggle.is_menu_visible() and map.is_menu_open(),
		"grid %s desc %s open %s" % [grid.visible, desc.visible, map.is_menu_open()])
	if MapData.has_bake():
		TestFixtures.check(res, "the map is locked while the menu is shown",
			map.is_locked(), "locked %s" % map.is_locked())
		TestFixtures.check(res, "the gate keeps rendering while only the menu is shown",
			not map.gate().is_locked(), "gate locked %s" % map.gate().is_locked())
	hud.queue_free()
	GuiFrameStack.clear()


static func _case_frame_open(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = await _boot(host)
	var toggle: MainMenuToggle = hud.get_node("Root/MainMenuToggle") as MainMenuToggle
	var map: MapView = hud.get_node("Root/MapView") as MapView
	var frame: Control = Control.new()
	host.add_child(frame)
	GuiFrameStack.push(frame)
	if MapData.has_bake():
		TestFixtures.check(res, "a frame locks input and the gate",
			map.is_locked() and map.gate().is_locked(),
			"locked %s gate %s" % [map.is_locked(), map.gate().is_locked()])
	_esc(toggle)
	TestFixtures.check(res, "ESC with a frame open does not toggle",
		toggle.is_menu_visible(), "visible %s" % toggle.is_menu_visible())
	GuiFrameStack.remove(frame)
	if MapData.has_bake():
		TestFixtures.check(res, "removing the frame frees the gate while the menu still locks input",
			not map.gate().is_locked() and map.is_locked(),
			"locked %s gate %s" % [map.is_locked(), map.gate().is_locked()])
	frame.queue_free()
	hud.queue_free()
	GuiFrameStack.clear()


static func _case_signal(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = await _boot(host)
	var toggle: MainMenuToggle = hud.get_node("Root/MainMenuToggle") as MainMenuToggle
	var seen: Array[bool] = []
	toggle.toggled.connect(func(v: bool) -> void: seen.append(v))
	_esc(toggle)
	_esc(toggle)
	toggle.set_menu_visible(true)
	TestFixtures.check(res, "toggled fires with the new value and not on a no-op",
		seen == [false, true], "seen %s" % [seen])
	hud.queue_free()
	GuiFrameStack.clear()


static func _case_null_paths(res: Dictionary, host: Node) -> void:
	var toggle: MainMenuToggle = MainMenuToggle.new()
	host.add_child(toggle)
	await host.get_tree().process_frame
	toggle.set_menu_visible(false)
	toggle.set_menu_visible(true)
	_esc(toggle)
	TestFixtures.check(res, "unset node paths do not crash and the state still flips",
		not toggle.is_menu_visible(), "visible %s" % toggle.is_menu_visible())
	toggle.queue_free()
	GuiFrameStack.clear()


static func _case_widget_lock(res: Dictionary, host: Node) -> void:
	var rig: Node = await GuiHudTests.widgets_rig(host)
	var toggle: MainMenuToggle = rig.get_node("Toggle") as MainMenuToggle
	var widgets: MapWidgets = rig.get_node("Widgets") as MapWidgets
	var home: GuildHomeButton = widgets.home_button()
	var shown: bool = widgets.is_locked() and home.disabled
	toggle.set_menu_visible(false)
	TestFixtures.check(res, "the menu locks the widgets and hiding it frees them", shown and not widgets.is_locked()
		and not home.disabled and home.mouse_filter != Control.MOUSE_FILTER_IGNORE, "shown %s" % shown)
	var frame: Control = Control.new()
	rig.add_child(frame)
	GuiFrameStack.push(frame)
	TestFixtures.check(res, "an open frame locks the widgets", widgets.is_locked() and home.disabled
		and home.mouse_filter == Control.MOUSE_FILTER_IGNORE, "locked %s" % widgets.is_locked())
	GuiFrameStack.remove(frame)
	TestFixtures.check(res, "closing the frame restores the widgets", not widgets.is_locked() and not home.disabled
		and home.mouse_filter != Control.MOUSE_FILTER_IGNORE, "locked %s" % widgets.is_locked())
	toggle.set_enabled(false)
	TestFixtures.check(res, "switching the menu off locks the widgets with the grid hidden", widgets.is_locked()
		and home.disabled and home.mouse_filter == Control.MOUSE_FILTER_IGNORE, "locked %s" % widgets.is_locked())
	toggle.set_enabled(true)
	TestFixtures.check(res, "switching the menu on frees the widgets", not widgets.is_locked() and not home.disabled
		and home.mouse_filter != Control.MOUSE_FILTER_IGNORE, "locked %s" % widgets.is_locked())
	rig.queue_free()


static func _case_toggle_button(res: Dictionary, host: Node) -> void:
	var rig: Node = await GuiHudTests.widgets_rig(host)
	var toggle: MainMenuToggle = rig.get_node("Toggle") as MainMenuToggle
	var tip: HudTooltip = rig.get_node("Tip") as HudTooltip
	var button: MenuToggleButton = MenuToggleButton.new()
	button.toggle_path = NodePath("../Toggle")
	button.tooltip_path = NodePath("../Tip")
	rig.add_child(button)
	TestFixtures.check(res, "the toggle button starts as Hide Main Menu", tip.text_for(button) == "Hide Main Menu",
		"text '%s'" % tip.text_for(button))
	toggle.set_menu_visible(false)
	TestFixtures.check(res, "hiding the menu retexts it Show Main Menu", tip.text_for(button) == "Show Main Menu",
		"text '%s'" % tip.text_for(button))
	var frame: Control = Control.new()
	rig.add_child(frame)
	GuiFrameStack.push(frame)
	var under: bool = button.disabled
	GuiFrameStack.remove(frame)
	TestFixtures.check(res, "the toggle button disables only under a frame", under and not button.disabled,
		"under %s now %s" % [under, button.disabled])
	rig.queue_free()
	GuiFrameStack.clear()


static func _case_chrome(res: Dictionary, host: Node) -> void:
	var hud: GameHUD = await _boot(host)
	var toggle: MainMenuToggle = hud.get_node("Root/MainMenuToggle") as MainMenuToggle
	var grid: Control = hud.get_node("Root/MenuGrid") as Control
	hud.set_chrome_shown(true)
	TestFixtures.check(res, "showing the chrome closes an open grid and leaves ESC on",
		not toggle.is_menu_visible() and not grid.visible and toggle.is_enabled(),
		"visible %s grid %s on %s" % [toggle.is_menu_visible(), grid.visible, toggle.is_enabled()])
	toggle.set_menu_visible(true)
	hud.set_chrome_shown(false)
	TestFixtures.check(res, "hiding the chrome closes an open grid and turns ESC off",
		not toggle.is_menu_visible() and not grid.visible and not toggle.is_enabled(),
		"visible %s grid %s on %s" % [toggle.is_menu_visible(), grid.visible, toggle.is_enabled()])
	_esc(toggle)
	TestFixtures.check(res, "ESC does not open the grid while the chrome is hidden",
		not toggle.is_menu_visible() and not grid.visible, "visible %s grid %s" % [toggle.is_menu_visible(), grid.visible])
	hud.set_chrome_shown(true)
	_esc(toggle)
	TestFixtures.check(res, "ESC opens the grid once the chrome is shown again", toggle.is_menu_visible() and grid.visible,
		"visible %s grid %s" % [toggle.is_menu_visible(), grid.visible])
	hud.queue_free()
	GuiFrameStack.clear()


static func _case_hold(res: Dictionary, host: Node) -> void:
	if not MapData.has_bake():
		return
	var hud: GameHUD = await _boot(host)
	var toggle: MainMenuToggle = hud.get_node("Root/MainMenuToggle") as MainMenuToggle
	var map: MapView = hud.get_node("Root/MapView") as MapView
	var stings: MapStings = map._stings
	toggle.set_menu_visible(false)
	map.set_locked(true)
	var covered: bool = stings != null and stings._covered
	var frame: Control = Control.new()
	host.add_child(frame)
	GuiFrameStack.push(frame)
	GuiFrameStack.remove(frame)
	TestFixtures.check(res, "a held lock outlasts a frame that opens and closes", map.is_locked(),
		"locked %s" % map.is_locked())
	toggle.set_menu_visible(true)
	toggle.set_menu_visible(false)
	TestFixtures.check(res, "a held lock outlasts the menu showing and hiding and keeps the stings covered",
		map.is_locked() and covered and stings._covered, "locked %s covered %s" % [map.is_locked(), covered])
	map.set_locked(false)
	TestFixtures.check(res, "releasing the hold frees a map with no frame or menu and uncovers the stings",
		not map.is_locked() and stings != null and not stings._covered, "locked %s" % map.is_locked())
	toggle.set_menu_visible(true)
	map.set_locked(true)
	map.set_locked(false)
	TestFixtures.check(res, "releasing the hold leaves the map locked while the menu shows", map.is_locked(),
		"locked %s" % map.is_locked())
	frame.queue_free()
	hud.queue_free()
	GuiFrameStack.clear()


static func _centre(item: Control) -> Vector2:
	return item.get_global_rect().get_center()


#Boots a HUD with the guild placement running on the first legal nation and the menu closed by it.
static func _boot_guild(host: Node) -> GameHUD:
	var hud: GameHUD = await _boot(host)
	var legal: PackedInt32Array = GuildSites.legal_ids()
	if hud.guild_hud() != null and not legal.is_empty():
		hud.guild_hud().start(legal[0])
	await TestFixtures.frames(host, 2)
	return hud


static func _retire(host: Node, hud: GameHUD) -> void:
	hud.queue_free()
	GuiFrameStack.clear()
	await host.get_tree().process_frame


static func _shown_flags(hud: GameHUD) -> Array[BuildSiteFlag]:
	var out: Array[BuildSiteFlag] = []
	if hud.guild_hud() == null:
		return out
	for flag: BuildSiteFlag in hud.guild_hud().flags():
		if flag.is_visible_in_tree():
			out.append(flag)
	return out


static func _shown_names(items: Array[CanvasItem]) -> Array[String]:
	var out: Array[String] = []
	for item: CanvasItem in items:
		if item.is_visible_in_tree():
			out.append(String(item.name))
	return out


static func _case_under_menu(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var hud: GameHUD = await _boot_guild(host)
	var toggle: Control = hud.get_node(hud.menu_toggle_path) as Control
	var menu: MainMenuToggle = hud.main_menu()
	var guild: GuildHud = hud.guild_hud()
	var under: Array[CanvasItem] = [hud.top_right, hud.get_node(hud.map_widgets_path) as CanvasItem, hud.map_labels]
	if guild != null and guild.card() != null:
		under.append(guild.card())
	var flags: Array[BuildSiteFlag] = _shown_flags(hud)
	var spots: Array[Vector2] = []
	for flag: BuildSiteFlag in flags:
		spots.append(_centre(flag))
	var before: Array[String] = _shown_names(under)
	hud.hud_tip.show_tip(hud.mail_button.get_global_rect(), "Mail")
	await EventShieldTests.press_at(host, _centre(toggle))
	var left: Array[String] = _shown_names(under)
	var flags_up: int = _shown_flags(hud).size()
	var hovered: Array[String] = []
	for spot: Vector2 in spots:
		var at: Control = await EventShieldTests.hover(host, spot)
		if at is BuildSiteFlag:
			hovered.append(String(at.name))
	TestFixtures.check(res, "at %s a click on the toggle opens the menu and hides the top row, map widgets, map labels, guild "
		% screen + "card, site flags and tooltip while the bottom bar stays",
		menu.is_menu_visible() and before.size() == under.size() and left.is_empty() and not flags.is_empty()
			and flags_up == 0 and not hud.hud_tip.visible and hud.bottom_bar.is_visible_in_tree(),
		"open %s before %s left %s flags %d up %d tip %s bar %s" % [menu.is_menu_visible(), before, left, flags.size(),
			flags_up, hud.hud_tip.visible, hud.bottom_bar.is_visible_in_tree()])
	TestFixtures.check(res, "at %s the pointer over a site flag spot under the open menu never finds the flag" % screen,
		hovered.is_empty(), str(hovered))
	await EventShieldTests.press_at(host, _centre(toggle))
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "at %s a second click closes the menu and brings every hidden node back" % screen,
		not menu.is_menu_visible() and _shown_names(under) == before and _shown_flags(hud).size() == flags.size(),
		"open %s shown %s flags %d of %d" % [menu.is_menu_visible(), _shown_names(under), _shown_flags(hud).size(),
			flags.size()])
	await _retire(host, hud)


static func _case_chrome_under(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var hud: GameHUD = await _boot(host)
	var menu: MainMenuToggle = hud.main_menu()
	var widgets: Control = hud.get_node(hud.map_widgets_path) as Control
	var toggle: Control = hud.get_node(hud.menu_toggle_path) as Control
	menu.set_menu_visible(true)
	hud.set_chrome_shown(false)
	TestFixtures.check(res, "at %s hiding the chrome under the open menu keeps the top row, toggle and map widgets hidden "
		% screen + "after the menu closes and the bottom bar shown",
		not menu.is_menu_visible() and not hud.top_right.visible and not toggle.visible and not widgets.visible
			and hud.bottom_bar.is_visible_in_tree() and is_equal_approx(hud.bottom_bar.modulate.a, 1.0),
		"open %s top %s toggle %s widgets %s bar %s" % [menu.is_menu_visible(), hud.top_right.visible, toggle.visible,
			widgets.visible, hud.bottom_bar.is_visible_in_tree()])
	hud.set_chrome_shown(true)
	await EventShieldTests.press_at(host, _centre(toggle))
	var hidden_up: bool = menu.is_menu_visible() and not hud.top_right.visible and not widgets.visible
	await EventShieldTests.press_at(host, _centre(toggle))
	TestFixtures.check(res, "at %s with the chrome shown the menu hides and restores the top row and the map widgets" % screen,
		hidden_up and hud.top_right.visible and widgets.visible and not menu.is_menu_visible(),
		"up %s top %s widgets %s" % [hidden_up, hud.top_right.visible, widgets.visible])
	await _retire(host, hud)


static func _case_toggle_live(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var hud: GameHUD = await _boot(host)
	var menu: MainMenuToggle = hud.main_menu()
	var toggle: MenuToggleButton = hud.get_node(hud.menu_toggle_path) as MenuToggleButton
	var frame: Control = Control.new()
	hud.root.add_child(frame)
	GuiFrameStack.push(frame)
	await host.get_tree().process_frame
	var under: bool = toggle.disabled
	frame.hide()
	var vp: Viewport = host.get_viewport()
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = vp.get_final_transform() * _centre(toggle)
	move.global_position = move.position
	vp.push_input(move)
	var moved: bool = not toggle.disabled
	await host.get_tree().process_frame
	TestFixtures.check(res, "at %s the pointer over the toggle after a frame hid behind the stack's back finds it enabled"
		% screen, under and moved and not toggle.disabled,
		"under %s moved %s now %s" % [under, moved, toggle.disabled])
	await EventShieldTests.press_at(host, _centre(toggle))
	var after_click: bool = menu.is_menu_visible()
	for down: bool in [true, false]:
		var enter: InputEventKey = InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.physical_keycode = KEY_ENTER
		enter.pressed = down
		host.get_viewport().push_input(enter)
		await host.get_tree().process_frame
	TestFixtures.check(res, "at %s the click on the open toggle closes the menu and a later Enter does not reopen it" % screen,
		not after_click and not menu.is_menu_visible(), "after click %s now %s" % [after_click, menu.is_menu_visible()])
	frame.queue_free()
	await _retire(host, hud)


static func _case_window_over_guild(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var hud: GameHUD = await _boot_guild(host)
	var guild: GuildHud = hud.guild_hud()
	var card: GuildPlacementCard = guild.card() if guild != null else null
	if card == null:
		TestFixtures.check(res, "at %s the guild placement card stands" % screen, false, "no card")
		await _retire(host, hud)
		return
	var moves: Array[int] = [0]
	card.move_pressed.connect(func() -> void: moves[0] += 1)
	var spot: Vector2 = _centre(card)
	hud.open_viewer(hud.entry_key(0))
	await TestFixtures.frames(host, 2)
	var at: Control = await EventShieldTests.hover(host, spot)
	var in_card: bool = at != null and card.is_ancestor_of(at)
	await EventShieldTests.press_at(host, spot)
	TestFixtures.check(res, "at %s with a window open the guild card under the pointer takes no hover or press" % screen,
		hud.popup().is_open() and not in_card and moves[0] == 0,
		"open %s hovered %s moves %d" % [hud.popup().is_open(), at, moves[0]])
	await _retire(host, hud)


static func _case_pin_clip(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var hud: GameHUD = await _boot(host)
	var pins: Control = hud.map_labels.get_node_or_null(^"Pins") as Control
	var strip_top: float = hud.bottom_bar.get_global_rect().position.y
	var own_draw: bool = false
	for method: Dictionary in (hud.map_labels.get_script() as Script).get_script_method_list():
		own_draw = own_draw or method["name"] == "_draw"
	var on_pins: bool = pins != null and pins.draw.is_connected(Callable(hud.map_labels, &"_draw_pins"))
	TestFixtures.check(res, "at %s settlement pins draw only on a clipped layer that ends at the top of the bottom strip"
		% screen, on_pins and not own_draw and pins.clip_contents and hud.map_labels.get_child(0) == pins
			and is_equal_approx(pins.get_global_rect().end.y, strip_top),
		"pins %s strip %s on pins %s own draw %s" % [pins.get_global_rect() if pins != null else Rect2(), strip_top,
			on_pins, own_draw])
	await _retire(host, hud)


static func _case_chip_fit(res: Dictionary, host: Node, screen: Vector2i) -> void:
	var hud: GameHUD = await _boot(host)
	var flag: BuildSiteFlag = GuildHud.FLAG_SCENE.instantiate() as BuildSiteFlag
	hud.root.add_child(flag)
	flag.set_label("Site A (near Alcazar Central Station)")
	var view: Rect2 = flag.get_viewport_rect()
	var out: Array[String] = []
	for x: float in [view.end.x - 8.0, view.position.x - 20.0]:
		flag.global_position = Vector2(x, view.get_center().y)
		await TestFixtures.frames(host, 2)
		var chip: Rect2 = (flag.get_node(flag.label_path) as Control).get_global_rect()
		if chip.position.x < view.position.x - 0.5 or chip.end.x > view.end.x + 0.5:
			out.append("%s at x %s" % [chip, x])
	TestFixtures.check(res, "at %s a site flag at either screen edge keeps its whole chip on screen" % screen,
		out.is_empty(), "view %s off %s" % [view, out])
	flag.queue_free()
	await _retire(host, hud)
