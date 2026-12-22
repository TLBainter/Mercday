class_name GuildPopupCases

#The hall peek and popup over stand-in residents: the card of an empty and a filled room, the popup fields, the bedroom
#name, the maxed and refused footers, the upgrade confirm, close on Esc and outside click, and the hud zoom wiring.

const RESIDENTS: int = 6


static func run(res: Dictionary, host: Node) -> void:
	var root: Control = host.get_node_or_null("Root") as Control
	if root == null:
		TestFixtures.check(res, "hall popup: the host has a Root", false, "")
		return
	var saved: Dictionary = GuildBuild.to_dict()
	GuildBuild.reset()
	var rows: Array[Dictionary] = stand_ins(RESIDENTS)
	var source: Callable = func() -> Array[Dictionary]: return rows
	await _check_peek(res, root, source)
	await _check_popup(res, root, source)
	await _check_hud(res, root)
	GuildBuild.from_dict(saved)


static func stand_ins(n: int) -> Array[Dictionary]:
	var traditions: Array[String] = ["Fighter", "Rogue", "Mage", "Priest"]
	var out: Array[Dictionary] = []
	for i: int in n:
		out.append(GuildResidents.entry(900001 + i, "Stand In %d" % (i + 1), traditions[i % traditions.size()], false))
	return out


#First room key the stand-ins fill right now, and one room that stays empty.
static func _keys(source: Callable) -> Array[String]:
	var residents: Array[Dictionary] = []
	residents.assign(source.call())
	var assignment: Dictionary = GuildResidents.assign(residents, GuildResidents.now_sec())
	var full: String = ""
	for key: Variant in assignment:
		if not (assignment[key] as Array).is_empty() and not str(key).begins_with(GuildHall.BED_PREFIX):
			full = str(key)
			break
	var empty: String = ""
	for id: StringName in GuildResidents.rooms():
		if (assignment.get(String(id), []) as Array).is_empty():
			empty = String(id)
			break
	return [full, empty]


static func _check_peek(res: Dictionary, root: Control, source: Callable) -> void:
	var peek: GuildPeek = GuildHud.PEEK_SCENE.instantiate() as GuildPeek
	peek.source = source
	root.add_child(peek)
	var keys: Array[String] = _keys(source)
	peek.show_for(keys[0], Vector2(200.0, 200.0))
	await root.get_tree().process_frame
	var occ: Array[Dictionary] = GuildHallPopup.occupants_of(keys[0], source)
	var first: String = peek.row_text(0) if peek.row_count() > 0 else ""
	TestFixtures.check(res, "peek: a filled room lists one row per merc with status and minutes left",
		keys[0] != "" and peek.visible and peek.row_count() == occ.size() and not peek.empty_shown()
		and first.contains("|") and first.ends_with(" remaining")
		and first.get_slice("|", 1).begins_with(str(occ[0]["status"]) + " - "), "%s %s" % [keys[0], first])
	TestFixtures.check(res, "peek: the status line takes the status colour",
		peek.row_count() > 0 and peek.row_status_color(0).is_equal_approx(occ[0]["status_color"] as Color), "")
	TestFixtures.check(res, "peek: the card ignores the mouse and sits above the map",
		peek.mouse_filter == Control.MOUSE_FILTER_IGNORE and peek.z_index == GuildPeek.PEEK_Z
		and not peek.z_as_relative, "")
	if keys[1] != "":
		peek.show_for(keys[1], Vector2(200.0, 200.0))
		TestFixtures.check(res, "peek: an empty room says Nobody inside",
			peek.empty_shown() and peek.row_count() == 0 and peek.name_text() == GuildHallPopup.title_of(keys[1]),
			keys[1])
	peek.show_for("bed:2", Vector2(200.0, 200.0))
	TestFixtures.check(res, "peek: a bedroom is named by its number", peek.name_text() == "Bedroom 2", peek.name_text())
	GuildBuild.start_upgrade(GuildBuild.PART_MAIN)
	peek.show_for("main", Vector2(200.0, 200.0))
	TestFixtures.check(res, "peek: a running job shows the shared job line",
		peek.job_text() == GuildBuildText.job_line(GuildBuild.PART_MAIN), peek.job_text())
	GuildBuild.reset()
	peek.show_for("", Vector2.ZERO)
	TestFixtures.check(res, "peek: an empty key hides the card", not peek.visible, "")
	peek.queue_free()


static func _check_popup(res: Dictionary, root: Control, source: Callable) -> void:
	var popup: GuildHallPopup = GuildHud.POPUP_SCENE.instantiate() as GuildHallPopup
	popup.source = source
	root.add_child(popup)
	var keys: Array[String] = _keys(source)
	var part: StringName = StringName(keys[0])
	popup.open_for(keys[0], Vector2(20.0, 10.0))
	await root.get_tree().process_frame
	var p: GuildPartData = GuildBuild.part(part)
	TestFixtures.check(res, "popup: head, level and description match the build tree wording",
		popup.is_open() and popup.name_text() == GuildBuildText.part_label(part)
		and popup.kicker_text() == GuildBuildText.category_name(part)
		and popup.level_text() == GuildBuildText.level_line(part)
		and popup.desc_text() == (p.description if p != null else ""), "%s %s" % [keys[0], popup.level_text()])
	TestFixtures.check(res, "popup: the box stays below the top bar and inside the band",
		popup.global_position.y >= GuildHallPopup.TOP_MIN - 0.5 and popup.global_position.x >= 0.0, str(popup.global_position))
	var occ: Array[Dictionary] = GuildHallPopup.occupants_of(keys[0], source)
	TestFixtures.check(res, "popup: one merc row per occupant with mood, activity and energy",
		popup.row_count() == occ.size() and popup.row_count() > 0 and not popup.empty_shown()
		and (popup.row_node(0).get_node("Line/Text/Activity") as Label).text == str(occ[0]["activity"])
		and (popup.row_node(0).get_node("Line/Text/Energy/Value") as Label).text == "%d%%" % int(occ[0]["energy"]),
		str(popup.row_count()))
	TestFixtures.check(res, "popup: energy bands are green, amber and red",
		GuildHallPopup.energy_color(61) == GuildHallPopup.ENERGY_GOOD
		and GuildHallPopup.energy_color(31) == GuildHallPopup.ENERGY_LOW
		and GuildHallPopup.energy_color(30) == GuildHallPopup.ENERGY_BAD, "")
	var check: Dictionary = GuildBuild.can_upgrade(part)
	TestFixtures.check(res, "popup: the footer names the next level with More Upgrades left of Upgrade",
		popup.next_text() == GuildHallPopup.NEXT_TEXT % int(check["to"]) and popup.upgrade_button().visible
		and popup.more_button().get_index() < popup.upgrade_button().get_index(), popup.next_text())
	if keys[1] != "":
		popup.open_for(keys[1], Vector2(20.0, 10.0))
		TestFixtures.check(res, "popup: an empty room says nobody is in here",
			popup.empty_shown() and popup.row_count() == 0, keys[1])
	popup.open_for(GuildBuild.PART_MAIN, Vector2(20.0, 10.0))
	popup.press_upgrade()
	var ask: ConfirmDialog = popup.confirm_dialog()
	var want: Dictionary = GuildTreeConfig.confirm_for(String(GuildBuild.PART_MAIN))
	TestFixtures.check(res, "popup: Upgrade asks the tree's confirm before the job starts",
		ask != null and popup.is_confirming() and not GuildBuild.is_busy(GuildBuild.PART_MAIN)
		and ask.button_labels() == (want["labels"] as Array[String]), "")
	if ask != null:
		ask.press(1)
	TestFixtures.check(res, "popup: confirming starts the job and the strip shows it",
		GuildBuild.is_busy(GuildBuild.PART_MAIN) and popup.job_line() == GuildBuildText.job_line(GuildBuild.PART_MAIN),
		popup.job_line())
	TestFixtures.check(res, "popup: a refused upgrade shows the reason and disables the button",
		popup.upgrade_button().disabled and popup.why_text() == GuildBuild.WHY_BUSY, popup.why_text())
	GuildBuild.reset()
	GuildBuild.apply_loadout({GuildBuild.PART_MAIN: GuildBuild.max_level(GuildBuild.PART_MAIN)})
	popup.refresh()
	TestFixtures.check(res, "popup: a maxed part reads Fully Upgraded and hides Upgrade",
		popup.next_text() == GuildBuildText.FULLY_UPGRADED and not popup.upgrade_button().visible
		and popup.more_button().visible, popup.next_text())
	GuildBuild.reset()
	popup.open_for("bed:1", Vector2(20.0, 10.0))
	TestFixtures.check(res, "popup: a bedroom raises the bedroom quality",
		popup.name_text() == "Bedroom 1" and popup.part() == GuildBuild.KEY_BED_QUALITY, popup.name_text())
	var esc: InputEventKey = InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	popup._unhandled_input(esc)
	TestFixtures.check(res, "popup: Esc closes it", not popup.is_open(), "")
	popup.open_for(GuildBuild.PART_MAIN, Vector2(20.0, 10.0))
	await root.get_tree().process_frame
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = popup.get_global_rect().end + Vector2(40.0, 40.0)
	popup._input(click)
	TestFixtures.check(res, "popup: a click outside closes it", not popup.is_open(), "")
	var asked: Array[StringName] = []
	popup.manage_requested.connect(func(id: StringName) -> void: asked.append(id))
	popup.open_for("bed:1", Vector2(20.0, 10.0))
	popup.press_more()
	TestFixtures.check(res, "popup: More Upgrades closes it and asks for the build tree at the part",
		not popup.is_open() and asked == [GuildBuild.KEY_BED_QUALITY], str(asked))
	popup.queue_free()


static func _check_hud(res: Dictionary, root: Control) -> void:
	var hud: GuildHud = GuildHud.attach(root)
	await root.get_tree().process_frame
	TestFixtures.check(res, "hud: the peek and popup stand under the hud",
		hud.peek() != null and hud.popup() != null and hud.peek().get_parent() == hud, "")
	var z: GuildZoom = hud.zoom()
	if z != null:
		z.piece_hovered.emit("main")
		var shown: bool = hud.peek().visible and hud.peek().key() == "main"
		z.piece_clicked.emit("main")
		TestFixtures.check(res, "hud: a hovered piece peeks and a clicked one opens the popup",
			shown and not hud.peek().visible and hud.popup().is_open() and hud.popup().key() == "main", "")
		z.piece_hovered.emit("tavern")
		TestFixtures.check(res, "hud: no peek shows while the popup is open", not hud.peek().visible, "")
		hud.popup().close()
	else:
		TestFixtures.check(res, "hud: the zoom pick is wired when the map stands",
			root.get_node_or_null("MapView") == null, "")
	hud.queue_free()
	await root.get_tree().process_frame
