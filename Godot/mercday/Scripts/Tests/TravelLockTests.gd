extends RefCounted

#Travel locks in all play: the unbuilt part line per mode, the lock icon on a barred tile, the onboarding foot-only
#bar and the dispatch preselect of a leg's single open mode.

const BUTTON: PackedScene = preload("res://Scenes/GUI/Contracts/TravelButton.tscn")
const LONE_KM: int = 40
const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(3840, 2160)]
#The most room a hover tip may leave between itself and its tile.
const TIP_REACH: float = 12.0


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	GuiFixtures.fresh_game()
	_case_unbuilt(res)
	await _case_lock_icon(res, host)
	_case_foot_only(res)
	await _case_lone_fast_mode(res, host)
	await _case_preselect(res, host)
	await _case_tip_beside(res, host)
	Onboarding.end()
	TestFixtures.new_game()
	return TestFixtures.summarize(res, "TRAVEL LOCK")


static func _case_unbuilt(res: Dictionary) -> void:
	GuildHallSetup.found(GuildHallSetup.default_site(), {})
	var bad: Array[String] = []
	for feature: StringName in GuildBuild.TRAVEL_PARTS:
		var part: StringName = GuildBuild.TRAVEL_PARTS[feature]
		if GuildBuild.is_banned(part):
			continue
		var line: String = GuildBuild.unbuilt_text(feature)
		var lock_text: bool = line.begins_with(GuildBuild.BLOCK_UNBUILT.get_slice("%s", 0))
		var bar_text: bool = GuildGate.mode_bars().get(String(feature), "") == line
		if not lock_text or GuildBuild.blocked(feature) != line or not bar_text:
			bad.append("%s unbuilt reads '%s'" % [feature, GuildBuild.blocked(feature)])
		GuildBuild.apply_loadout({part: 1})
		if GuildBuild.blocked(feature) == line:
			bad.append("%s built still reads the unbuilt line" % feature)
		GuildBuild.reset()
	TestFixtures.check(res, "each travel mode reads the unbuilt line until its part stands", bad.is_empty(),
		"; ".join(bad))


static func _case_lock_icon(res: Dictionary, host: Node) -> void:
	var button: TravelButton = BUTTON.instantiate()
	host.add_child(button)
	await host.get_tree().process_frame
	button.configure(GuiTypes.travel_mode("horse"), 0, 1.0, true, GuildBuild.unbuilt_text(GuildBuild.FEATURE_HORSE))
	var has_lock: bool = Icons.pick(TravelButton.LOCK_ICON, "") != ""
	var barred_ok: bool = (button.icon != null) == has_lock and button.disabled
	button.configure(GuiTypes.travel_mode("horse"), 0, 1.0, true, "")
	TestFixtures.check(res, "a barred tile shows the lock icon when the atlas has it and an open tile shows none",
		barred_ok and button.icon == null and not button.disabled, "lock in atlas %s" % has_lock)
	button.queue_free()


static func _case_foot_only(res: Dictionary) -> void:
	var expected: Array[String] = []
	for feature: StringName in GuildBuild.TRAVEL_PARTS:
		expected.append(String(feature))
	expected.sort()
	Onboarding.begin(true)
	var with_hall: Array = GuildGate.mode_bars().keys()
	GuildHallState.clear()
	var without_hall: Array = GuildGate.mode_bars().keys()
	with_hall.sort()
	without_hall.sort()
	TestFixtures.check(res, "foot only bars every mode but foot with and without a hall",
		with_hall == expected and without_hall == expected and not expected.has("foot"),
		"%s / %s" % [with_hall, without_hall])
	Onboarding.end()
	TestFixtures.check(res, "an ended script bars nothing while no hall stands", GuildGate.mode_bars().is_empty(), "")


static func _case_preselect(res: Dictionary, host: Node) -> void:
	var view: ContractView = null
	for candidate: ContractView in GameState.contracts:
		if GameState.board.entry(candidate.entry_id) != null:
			view = candidate
			break
	if view == null:
		TestFixtures.check(res, "the board holds a posting for the preselect case", false, "none")
		return
	Onboarding.begin(true)
	var window: DispatchWindow = await GuiFixtures.spawn_window(view, host)
	var out_keys: Array[String] = window.venture_keys()
	var back_keys: Array[String] = window.return_keys()
	var out_key: String = str(window.venture_mode.get("key", ""))
	var back_key: String = str(window.return_mode.get("key", ""))
	TestFixtures.check(res, "the single open mode is preselected on both legs",
		out_keys == ["foot"] and back_keys == ["foot"] and out_key == "foot" and back_key == "foot",
		"%s %s picked %s %s" % [out_keys, back_keys, out_key, back_key])
	window.pick_travel(0, "foot")
	window.pick_travel(1, "foot")
	TestFixtures.check(res, "a press on the picked single mode keeps it",
		str(window.venture_mode.get("key", "")) == "foot" and str(window.return_mode.get("key", "")) == "foot", "")
	var horse: TravelButton = window.venture_selector.button_for("horse")
	TestFixtures.check(res, "a barred mode tile is disabled and the pick stays foot", horse != null and horse.disabled
		and str(window.venture_mode.get("key", "")) == "foot", "")
	await _case_lock_gap(res, window, host)
	window.queue_free()
	Onboarding.end()


#At the tile width the dispatch window gives, a barred tile's label area starts the lock gap after the icon, its glyphs
#end inside the tile, and the tile keeps the open tile's size up to the one pixel the row hands out unevenly.
static func _case_lock_gap(res: Dictionary, window: DispatchWindow, host: Node) -> void:
	var open_tile: TravelButton = window.venture_selector.button_for("foot")
	var foot: TravelButton = BUTTON.instantiate()
	host.add_child(foot)
	await host.get_tree().process_frame
	foot.configure(GuiTypes.travel_mode("foot"), 0, 1.0, true, GuildBuild.unbuilt_text(GuildBuild.FEATURE_HORSE))
	foot.size = open_tile.size
	await host.get_tree().process_frame
	var tiles: Array[TravelButton] = [window.venture_selector.button_for("caravan"),
		window.venture_selector.button_for("teleport"), foot]
	var bad: Array[String] = []
	var widths: Array[String] = []
	for tile: TravelButton in tiles:
		if tile.icon == null:
			bad.append("%s has no lock icon" % tile.mode_key())
			continue
		var icon_right: float = tile.get_theme_stylebox(&"normal").get_margin(SIDE_LEFT) + tile.icon.get_size().x
		var label: Label = tile.label_node
		var face: Font = label.get_theme_font(&"font")
		var text_w: float = face.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			label.get_theme_font_size(&"font_size")).x
		var label_x: float = (label.get_global_rect().position - tile.get_global_rect().position).x
		var glyph_left: float = label_x + (label.size.x - text_w) / 2.0
		var gap: float = glyph_left - icon_right
		widths.append("%s tile %.0f text %.0f gap %.1f" % [tile.mode_key(), tile.size.x, text_w, gap])
		var area_left: float = icon_right + TravelButton.LOCK_GAP
		if not is_equal_approx(tile.rows_node.offset_left, area_left) or label_x < area_left - 0.5:
			bad.append("%s label area starts %.1f icon ends %.1f" % [tile.mode_key(), label_x, icon_right])
		if gap < TravelButton.LOCK_GAP - 0.5 or glyph_left + text_w > tile.size.x + 0.5:
			bad.append("%s glyphs %.1f..%.1f icon ends %.1f" % [tile.mode_key(), glyph_left, glyph_left + text_w,
				icon_right])
		if absf(tile.size.x - open_tile.size.x) > 1.0 or tile.size.y != open_tile.size.y:
			bad.append("%s tile %s open %s" % [tile.mode_key(), tile.size, open_tile.size])
	if open_tile.icon != null or not is_zero_approx(open_tile.rows_node.offset_left):
		bad.append("open tile inset %.1f" % open_tile.rows_node.offset_left)
	TestFixtures.check(res, "a barred tile keeps the lock gap before its label at the dispatch tile width",
		bad.is_empty(), "" if bad.is_empty() else "; ".join(PackedStringArray(bad + widths)))
	foot.queue_free()


#A hovered tile at the left and right end of the venture row and of the bottom return row raises its tip inside the
#viewport, clear of the tile and within TIP_REACH of it, once the tip has settled its size.
static func _case_tip_beside(res: Dictionary, host: Node) -> void:
	var view: ContractView = null
	for candidate: ContractView in GameState.contracts:
		if GameState.board.entry(candidate.entry_id) != null:
			view = candidate
			break
	if view == null:
		TestFixtures.check(res, "the board holds a posting for the tip case", false, "none")
		return
	var root: Window = host.get_tree().root
	var kept: Vector2i = root.size
	for screen: Vector2i in SIZES:
		root.size = screen
		await host.get_tree().process_frame
		var window: DispatchWindow = await GuiFixtures.spawn_window(view, host)
		await host.get_tree().process_frame
		var bad: Array[String] = []
		var rects: Array[String] = []
		for selector: TravelSelector in [window.venture_selector, window.return_selector]:
			for tile: TravelButton in _end_tiles(selector):
				tile.mouse_entered.emit()
				await host.get_tree().process_frame
				await host.get_tree().process_frame
				var tip: TravelTip = selector.tip()
				var box := Rect2(tip.global_position, tip.size * tip.scale)
				var cell: Rect2 = tile.get_global_rect()
				var bounds: Rect2 = tip.get_viewport().get_visible_rect().grow(0.5)
				var reach: float = _rect_gap(box, cell)
				rects.append("leg %d %s tile %s tip %s" % [selector.leg, tile.mode_key(), cell, box])
				if not tip.visible or not bounds.encloses(box) or box.intersects(cell) or reach > TIP_REACH:
					bad.append("leg %d %s reach %.1f" % [selector.leg, tile.mode_key(), reach])
				tile.mouse_exited.emit()
		TestFixtures.check(res, "at %s a hovered end tile raises its tip beside it inside the viewport" % screen,
			bad.is_empty() and not rects.is_empty(), "; ".join(PackedStringArray(bad + rects)))
		window.queue_free()
		await host.get_tree().process_frame
	root.size = kept
	await host.get_tree().process_frame


#The first and last shown tile of a selector row.
static func _end_tiles(selector: TravelSelector) -> Array[TravelButton]:
	var shown: Array[TravelButton] = []
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var tile: TravelButton = selector.button_for(String(mode.get("key", "")))
		if tile != null and tile.is_visible_in_tree():
			shown.append(tile)
	if shown.size() <= 1:
		return shown
	return [shown[0], shown[shown.size() - 1]]


#The distance between two rects; 0 when they touch or overlap.
static func _rect_gap(a: Rect2, b: Rect2) -> float:
	var dx: float = maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy: float = maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return Vector2(dx, dy).length()


#With only the stables built and a deadline foot cannot meet, the venture leg's one open mode is a mount.
static func _case_lone_fast_mode(res: Dictionary, host: Node) -> void:
	GuildHallSetup.found(GuildHallSetup.default_site(), {})
	GuildBuild.apply_loadout({GuildBuild.PART_STABLES: 1})
	var view: ContractView = null
	var entry: BoardEntry = null
	var saved: Dictionary = {}
	var lone: String = ""
	for candidate: ContractView in GameState.contracts:
		entry = GameState.board.entry(candidate.entry_id)
		if entry == null:
			continue
		saved = _pin_distance(candidate, entry, LONE_KM)
		lone = _bind_to_fastest(entry)
		if lone != "":
			view = candidate
			break
		_restore_distance(candidate, entry, saved)
	if view == null:
		TestFixtures.check(res, "the board holds a posting a mount alone can reach in time", false, "none")
	else:
		var window: DispatchWindow = await GuiFixtures.spawn_window(view, host)
		var out_key: String = str(window.venture_mode.get("key", ""))
		var back_keys: Array[String] = window.return_keys()
		TestFixtures.check(res, "a venture leg whose one open mode is not foot opens on that mode",
			window.venture_keys() == [lone] and out_key == lone
			and back_keys.size() > 1 and str(window.return_mode.get("key", "")) == "foot",
			"lone %s keys %s picked %s return keys %s" % [lone, window.venture_keys(), out_key, back_keys])
		window.queue_free()
		_restore_distance(view, entry, saved)
	GuildBuild.reset()
	GuildHallState.clear()


#Prices a posting from the km table at the given distance, clearing its measured route; returns the fields it replaced.
static func _pin_distance(view: ContractView, entry: BoardEntry, km: int) -> Dictionary:
	var saved: Dictionary = {
		"view_km": view.distance_km, "foot": view.foot_minutes, "foot_back": view.foot_back_minutes,
		"failed": view.foot_failed, "modes": entry.mode_minutes.duplicate(), "km": entry.distance_km,
		"point": entry.resolved_location, "deadline": entry.deadline_minute}
	view.distance_km = km
	view.foot_minutes = -1
	view.foot_back_minutes = -1
	view.foot_failed = false
	entry.mode_minutes = {}
	entry.distance_km = km
	entry.resolved_location = null
	return saved


static func _restore_distance(view: ContractView, entry: BoardEntry, saved: Dictionary) -> void:
	view.distance_km = int(saved["view_km"])
	view.foot_minutes = int(saved["foot"])
	view.foot_back_minutes = int(saved["foot_back"])
	view.foot_failed = bool(saved["failed"])
	entry.mode_minutes = saved["modes"] as Dictionary
	entry.distance_km = int(saved["km"])
	entry.resolved_location = saved["point"] as ResolvedLocation
	entry.deadline_minute = int(saved["deadline"])


#Sets the deadline to the finish of the fastest open venture mode; that key when it alone then reaches and is not
#foot, else "".
static func _bind_to_fastest(entry: BoardEntry) -> String:
	entry.deadline_minute = 0
	DispatchTravel.settle(entry)
	var depart: int = Reachability.departure_minute(CampaignClock.now())
	var best: String = ""
	var best_finish: int = 0
	for key: String in DispatchTravel.venture_keys(entry):
		var finish: int = Reachability.arrival_minute(depart, Reachability.entry_minutes(entry, key)) \
			+ Reachability.completion_minutes(entry)
		if best == "" or finish < best_finish:
			best = key
			best_finish = finish
	if best == "" or best == Reachability.FOOT:
		return ""
	entry.deadline_minute = best_finish
	return best if DispatchTravel.venture_keys(entry) == [best] else ""

