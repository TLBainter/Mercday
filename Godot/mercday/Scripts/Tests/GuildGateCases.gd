class_name GuildGateCases

#Construction gates on the contract screens: the Accept button and banner, the greyed travel modes, the closing
#dialog on the dispatch final step and the airship count.

const VIEWER: PackedScene = preload("res://Scenes/GUI/Contracts/ContractViewer.tscn")


static func run(res: Dictionary, host: Node) -> void:
	await _case_unplaced(res, host)
	await _case_contracts(res, host)
	await _case_modes(res, host)
	await _case_final(res, host)
	_case_airship_runs(res)
	_case_airship_track(res)
	_case_airship_return(res)
	_case_dock_name(res)
	_leave()


static func _leave() -> void:
	GuildHallState.clear()
	GuildBuild.reset()


static func _stand(loadout: Dictionary) -> void:
	_leave()
	GuildHallState.place(GuildHallSetup.default_site())
	GuildBuild.apply_loadout(loadout)


static func _viewer(host: Node, loadout: Dictionary = {}) -> ContractViewer:
	TestFixtures.new_game()
	if loadout.is_empty():
		_leave()
	else:
		_stand(loadout)
	var node: ContractViewer = VIEWER.instantiate()
	host.add_child(node)
	await host.get_tree().process_frame
	return node


static func _first_open(viewer: ContractViewer) -> ContractView:
	for view: ContractView in GameState.contracts:
		if view.status == GuiTypes.ContractStatus.AVAILABLE:
			return view
	return null


static func _window(viewer: ContractViewer, host: Node) -> DispatchWindow:
	viewer.select_entry(_first_open(viewer).entry_id)
	await host.get_tree().process_frame
	viewer.detail().decisions().accept_button.pressed.emit()
	await host.get_tree().process_frame
	return viewer.window().current() as DispatchWindow


static func _case_unplaced(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _viewer(host)
	var view: ContractView = _first_open(viewer)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "with no hall placed Accept is open and no banner shows",
		not viewer.detail().decisions().accept_button.disabled and not viewer.detail().gate_banner.visible, "")
	viewer.queue_free()


static func _case_contracts(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _viewer(host, {GuildBuild.PART_STABLES: 1})
	var view: ContractView = _first_open(viewer)
	viewer.select_entry(view.entry_id)
	await host.get_tree().process_frame
	var detail: ContractDetail = viewer.detail()
	TestFixtures.check(res, "a standing hall leaves Accept open and the banner hidden",
		not detail.decisions().accept_button.disabled and not detail.gate_banner.visible, "")
	GuildBuild.start_upgrade(GuildBuild.PART_MAIN, 0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "Main Hall construction disables Accept and shows the amber banner with the reason",
		detail.decisions().accept_button.disabled and detail.gate_banner.visible
		and detail.gate_banner.text() == GuildBuild.BLOCK_MAIN
		and detail.decisions().accept_button.tooltip_text == GuildBuild.BLOCK_MAIN, detail.gate_banner.text())
	var emitted: Array[int] = []
	detail.accept_requested.connect(func(id: int) -> void: emitted.append(id))
	detail._on_accept()
	TestFixtures.check(res, "a blocked Accept emits nothing", emitted.is_empty(), "")
	GuildBuild.finish_job(GuildBuild.PART_MAIN)
	await host.get_tree().process_frame
	TestFixtures.check(res, "finishing the job reopens Accept and hides the banner",
		not detail.decisions().accept_button.disabled and not detail.gate_banner.visible, "")
	GuildBuild.start_upgrade(&"renovate", 0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a renovation closes Accept with its own reason",
		detail.decisions().accept_button.disabled and detail.gate_banner.text() == GuildBuild.BLOCK_RENOVATE,
		detail.gate_banner.text())
	viewer.queue_free()


static func _case_modes(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _viewer(host, {GuildBuild.PART_STABLES: 1, GuildBuild.PART_STATION: 1})
	var window: DispatchWindow = await _window(viewer, host)
	var bars: Dictionary = DispatchTravel.bars(window._gate_entry())
	TestFixtures.check(res, "unbuilt Sky-docks and Teleport grey their modes with the build reason",
		String(bars.get("airship", "")) == GuildBuild.BLOCK_UNBUILT % GuildBuild.part(GuildBuild.PART_SKYDOCKS).part_name
		and not String(bars.get("teleport", "")).is_empty(), str(bars))
	TestFixtures.check(res, "built Stables and Train Station leave caravan, horse and train out of the guild bars",
		not bars.has("caravan") and not bars.has("horse"), str(bars))
	var tile: TravelButton = window.venture_selector.button_for("airship")
	TestFixtures.check(res, "the airship tile is disabled and its tooltip is the reason",
		tile != null and not tile.is_open() and tile.tooltip_text == String(bars.get("airship", "x")), "")
	TestFixtures.check(res, "closed modes drop out of the offered keys",
		not window.venture_keys().has("airship") and not window.return_keys().has("airship"), "")
	TestFixtures.check(res, "no airships means no count line", window.fleet_label().text == "", "")
	GuildBuild.raise_level(GuildBuild.PART_SKYDOCKS, 1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a built Sky-docks shows one of one airship docked",
		window.fleet_label().visible and window.fleet_label().text == GuildGate.FLEET_TEXT % [1, 1],
		window.fleet_label().text)
	var one_line: float = window.fleet_label().get_minimum_size().y
	GuildBuild.raise_level(GuildBuild.PART_SKYDOCKS, GuildBuild.AIRSHIP_DOUBLE_LEVEL)
	GuildBuild.take_airship(9401)
	await host.get_tree().process_frame
	TestFixtures.check(res, "taking an airship updates the count",
		window.fleet_label().text == GuildGate.FLEET_TEXT % [1, 2], window.fleet_label().text)
	GuildBuild.take_airship(9402)
	await host.get_tree().process_frame
	var empty: Dictionary = DispatchTravel.bars(window._gate_entry())
	TestFixtures.check(res, "an empty dock greys the airship tile with the fleet reason",
		String(empty.get("airship", "")) == GuildBuild.BLOCK_FLEET_MANY % 2, str(empty.get("airship", "")))
	for id: int in [9401, 9402]:
		GuildBuild.set_airship(id, AirshipTimeline.State.HOVER, Vector2(1.0, 1.0), 0, -1)
	await host.get_tree().process_frame
	var rows: PackedStringArray = window.fleet_label().text.split("\n")
	TestFixtures.check(res, "the fleet label shows the count line then one line per hovering airship",
		rows.size() == 3 and rows[0] == GuildGate.FLEET_TEXT % [0, 2]
		and rows[1] == GuildGate.HOVER_TEXT % GuildGate.HOVER_UNNAMED and rows[2] == rows[1]
		and window.fleet_label().get_minimum_size().y > one_line * 2.5,
		"%s %.1f %.1f" % [window.fleet_label().text.c_escape(), one_line, window.fleet_label().get_minimum_size().y])
	GuildBuild.start_upgrade(GuildBuild.PART_STATION, 0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an upgrade under way greys that travel mode",
		not window.venture_selector.button_for("train").is_open(), "")
	viewer.queue_free()


static func _case_airship_runs(res: Dictionary) -> void:
	TestFixtures.new_game()
	_stand({&"skydocks": 1})
	var run: ActiveRun = ActiveRun.new()
	run.travel_mode = "airship"
	run.return_mode = "foot"
	GameState._take_airship(run)
	TestFixtures.check(res, "a run by airship takes the only airship", run.airship_out and GuildBuild.docked() == 0, "")
	var other: ActiveRun = ActiveRun.new()
	other.return_mode = "airship"
	GameState._take_airship(other)
	TestFixtures.check(res, "no airship is taken once the dock is empty", not other.airship_out and GuildBuild.docked() == 0, "")
	GameState._return_airship(run)
	GameState._return_airship(run)
	TestFixtures.check(res, "settling returns the airship once", not run.airship_out and GuildBuild.docked() == 1, "")
	var walk: ActiveRun = ActiveRun.new()
	GameState._take_airship(walk)
	TestFixtures.check(res, "a run on foot leaves the fleet alone", not walk.airship_out and GuildBuild.docked() == 1, "")
	_leave()


#An air leg of minutes from from_img to to_img.
static func _air_leg(from_img: Vector2, to_img: Vector2, minutes: int) -> Dictionary:
	return {"mode": &"air", "rate_key": "airship", "minutes": minutes, "from_img": from_img, "to_img": to_img}


static func _air_run(entry_id: int, out_legs: Array[Dictionary], back_legs: Array[Dictionary]) -> ActiveRun:
	var run: ActiveRun = ActiveRun.new()
	run.entry_id = entry_id
	run.travel_mode = "airship"
	run.return_mode = "airship" if not back_legs.is_empty() else "foot"
	run.dispatched_minute = 1000
	run.depart_minute = 1000
	run.out_minutes = 150
	run.work_minutes = 300
	run.back_minutes = 150 if not back_legs.is_empty() else 0
	run.out_legs = out_legs
	run.back_legs = back_legs
	return run


static func _case_airship_track(res: Dictionary) -> void:
	TestFixtures.new_game()
	_stand({&"skydocks": GuildBuild.AIRSHIP_DOUBLE_LEVEL})
	var hall: Vector2 = Vector2(100.0, 100.0)
	var dock: Vector2 = Vector2(400.0, 300.0)
	var walk: Dictionary = {"mode": &"foot", "minutes": 30, "from_img": dock, "to_img": dock}
	var waits: ActiveRun = _air_run(9101, [_air_leg(hall, dock, 120), walk], [walk, _air_leg(dock, hall, 120)])
	var lone: ActiveRun = _air_run(9102, [_air_leg(hall, dock, 120)], [])
	GameState.active_contracts[waits.entry_id] = waits
	GameState.active_contracts[lone.entry_id] = lone
	GameState._take_airship(waits)
	GameState._take_airship(lone)
	TestFixtures.check(res, "the fleet count shown equals the record count", GuildBuild.fleet_records().size() == 2
		and GuildGate.fleet_text() == GuildGate.FLEET_TEXT % [0, GuildBuild.fleet_records().size()],
		GuildGate.fleet_text())
	var free: int = int(GameState.air_plan(lone, 1100)["free"])
	GameState._tick_airships(1200)
	var lines: PackedStringArray = GuildGate.hover_lines()
	TestFixtures.check(res, "a run with a return keeps its airship hovering at the dock",
		waits.airship_out and waits.air_state == AirshipTimeline.State.HOVER and waits.air_dock == dock
		and waits.air_since == 1120 and lines.size() == 1 and lines[0].begins_with(GuildGate.HOVER_TEXT % "")
		and GuildGate.fleet_line() == GuildGate.FLEET_TEXT % [0, 2] + "\n" + lines[0],
		"%s %s %s" % [waits.air_state, lines, GuildGate.fleet_line().c_escape()])
	TestFixtures.check(res, "a run without a return ferries its airship home",
		lone.airship_out and lone.air_state == AirshipTimeline.State.FERRY and lone.air_free_minute == 1240, "")
	GameState._tick_airships(free - 1)
	var held: bool = lone.airship_out
	GameState._tick_airships(free)
	TestFixtures.check(res, "a run without a return frees its airship at the ferry arrival minute",
		free == 1240 and held and not lone.airship_out and GuildBuild.docked() == 1, "free %d" % free)
	GameState._tick_airships(1479)
	var still: bool = waits.air_state == AirshipTimeline.State.HOVER
	GameState._tick_airships(1480)
	TestFixtures.check(res, "the hover lasts until the return flight leaves", still
		and waits.air_state == AirshipTimeline.State.BACK and GuildGate.hover_lines().is_empty(), "")
	GameState._return_airship(waits)
	TestFixtures.check(res, "no hover line once every airship is home", GuildGate.hover_lines().is_empty()
		and GuildBuild.docked() == 2 and GuildGate.fleet_line() == GuildGate.FLEET_TEXT % [2, 2], GuildGate.fleet_line())
	GameState.active_contracts.erase(waits.entry_id)
	GameState.active_contracts.erase(lone.entry_id)
	GuildBuild.from_dict({"version": 1, "levels": {"skydocks": 1}, "jobs": {}, "airships_out": 1})
	var old: ActiveRun = _air_run(9103, [_air_leg(hall, dock, 120)], [walk, _air_leg(dock, hall, 120)])
	old.airship_out = true
	GameState.active_contracts[old.entry_id] = old
	GameState._tick_airships(1200)
	var rec: Dictionary = GuildBuild.fleet_records()[0]
	TestFixtures.check(res, "the first tick pairs an old save's airship with its run", int(rec["run"]) == old.entry_id
		and int(rec["state"]) == AirshipTimeline.State.HOVER and old.air_state == AirshipTimeline.State.HOVER, str(rec))
	GameState.active_contracts.erase(old.entry_id)
	GuildBuild.from_dict({"version": 1, "levels": {"skydocks": 1}, "jobs": {}, "airships_out": 1})
	GameState._tick_airships(1200)
	TestFixtures.check(res, "an old save's airship no run claims comes home", GuildBuild.docked() == 1, "")
	_leave()


#A run frees only the airship it holds; a call with no run id frees the last one held.
static func _case_airship_return(res: Dictionary) -> void:
	TestFixtures.new_game()
	_stand({&"skydocks": GuildBuild.AIRSHIP_DOUBLE_LEVEL})
	var unnamed: ActiveRun = ActiveRun.new()
	unnamed.travel_mode = "airship"
	var named: ActiveRun = ActiveRun.new()
	named.entry_id = 9201
	named.travel_mode = "airship"
	GameState._take_airship(unnamed)
	GameState._take_airship(named)
	GameState._return_airship(unnamed)
	var recs: Array[Dictionary] = GuildBuild.fleet_records()
	TestFixtures.check(res, "a run with no entry id frees its own airship and not another run's",
		not unnamed.airship_out and named.airship_out and int(recs[1]["run"]) == named.entry_id
		and int(recs[0]["run"]) == -1, str(recs))
	GuildBuild.return_airship(9299)
	TestFixtures.check(res, "a run that holds no airship frees none", GuildBuild.docked() == 1
		and int(GuildBuild.fleet_records()[1]["run"]) == named.entry_id, str(GuildBuild.fleet_records()))
	GuildBuild.return_airship()
	TestFixtures.check(res, "a call with no run id frees the last airship held", GuildBuild.docked() == 2, "")
	_leave()


#The dock name is the city or capital whose footprint holds the dock, else the unnamed text.
static func _case_dock_name(res: Dictionary) -> void:
	var sites: MapSettlements = MapSettlements.load_default()
	var town: Vector2 = Vector2(-1, -1)
	var want: String = ""
	for i: int in (sites.count() if sites != null else 0):
		var rec: Dictionary = sites.record(i)
		var p: Vector2 = Vector2(float(rec.get("x", 0)), float(rec.get("z", 0)))
		if sites.town_at(p) == i and sites.name_of(i) != "":
			town = p
			want = sites.name_of(i)
			break
	TestFixtures.check(res, "a dock inside a town footprint takes the town name",
		town.x >= 0.0 and GuildGate.dock_name(town) == want, "%s %s" % [want, GuildGate.dock_name(town)])
	var open: Vector2 = Vector2(1.0, 1.0)
	TestFixtures.check(res, "a dock in the open is unnamed", sites != null and sites.town_at(open) < 0
		and GuildGate.dock_name(open) == GuildGate.HOVER_UNNAMED, GuildGate.dock_name(open))
	#load_default never returns null, so no map data reaches dock_name as a cached set with no towns.
	var kept: MapSettlements = MapSettlements._cached
	var blank: MapSettlements = MapSettlements.new()
	blank._hit_read = true
	MapSettlements._cached = blank
	var bare: String = GuildGate.dock_name(town)
	MapSettlements._cached = kept
	TestFixtures.check(res, "a dock with no map data is unnamed", bare == GuildGate.HOVER_UNNAMED, bare)


static func _case_final(res: Dictionary, host: Node) -> void:
	var viewer: ContractViewer = await _viewer(host, GuildHallSetup.LOADOUT_DEFAULT)
	var window: DispatchWindow = await _window(viewer, host)
	GuildBuild.start_upgrade(GuildBuild.PART_MAIN, 0)
	window._ask_next_step(100, "")
	await host.get_tree().process_frame
	TestFixtures.check(res, "the final step names the construction when contracts are closed",
		window.confirm().visible and window.confirm().title == GuildGate.TITLE, window.confirm().title)
	TestFixtures.check(res, "a blocked dispatch is refused", not window.commit(), "")
	viewer.queue_free()
