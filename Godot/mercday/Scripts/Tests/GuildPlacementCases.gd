class_name GuildPlacementCases

#The founding tool and card on the live HUD: build site flags, state machine, status text, stars, founding and the clock
#hold.


static func run(res: Dictionary, host: Node) -> void:
	var root: Control = host.get_node_or_null("Root") as Control
	TestFixtures.check(res, "placement: the host has a Root and a default game shows no placement card",
		root != null and _plain_hud(root), "")
	if root == null:
		return
	var saved: Dictionary = GuildHallState.to_dict()
	var was_placed: bool = GuildHallState.is_placed()
	var live_view: MapView = host.get_node_or_null("Root/MapView") as MapView
	var mode: StringName = GuildHallSetup.begin(root)
	TestFixtures.check(res, "placement: a default game draws the Main Hall on the placed hall and its rail branch",
		live_view != null and mode == GuildHallSetup.MODE_DEFAULT and _drawn(live_view) != null and GuildRailLink.is_built(),
		String(mode))
	if live_view != null:
		_check_hosted_begin(res, root, live_view)
	var site: Dictionary = _find_site()
	TestFixtures.check(res, "placement: a legal nation has a build site", not site.is_empty(), "")
	if site.is_empty():
		return
	Onboarding.set_enabled(true)
	GuildHallState.clear()
	var board_before: int = GameState.board.entries.size() if GameState.board != null else 0
	var hud: GuildHud = GuildHud.attach(root)
	await host.get_tree().process_frame
	TestFixtures.check(res, "placement: the board is empty while the hall is unplaced",
		GameState.board == null or GameState.board.entries.is_empty(), "")
	var view: MapView = host.get_node("Root/MapView") as MapView
	_check_start(res, hud, view)
	_check_flags(res, hud)
	_check_states(res, hud, view, site)
	_check_status_text(res, hud)
	_check_stars(res, hud)
	await _check_found(res, hud, view, site, board_before)
	hud.queue_free()
	Onboarding.set_enabled(false)
	GuildHallState.clear()
	if was_placed:
		GuildHallState.from_dict(saved)


#begin with found_now false on a host with a MapView attaches the clock, the marker and the drawn hall and founds nothing.
static func _check_hosted_begin(res: Dictionary, root: Control, view: MapView) -> void:
	var layer_parent: Node = view.camera().get_parent()
	for node_name: String in [GuildHallMarker.NODE_NAME, GuildHall.NODE_NAME]:
		var old: Node = layer_parent.get_node_or_null(node_name)
		if old != null:
			layer_parent.remove_child(old)
			old.queue_free()
	GuildConstruction.detach()
	var mode: StringName = GuildHallSetup.begin(root, false)
	TestFixtures.check(res, "placement: begin with found_now false on a hosted map attaches the hall layers and founds nothing",
		mode == GuildHallSetup.MODE_PLACEMENT and not GuildHallState.is_placed() and GameState.clock != null
		and GuildConstruction._clock == GameState.clock
		and layer_parent.get_node_or_null(GuildHallMarker.NODE_NAME) is GuildHallMarker
		and layer_parent.get_node_or_null(GuildHall.NODE_NAME) is GuildHall, String(mode))


static func _plain_hud(root: Control) -> bool:
	for child: Node in root.get_children():
		var hud: GuildHud = child as GuildHud
		if hud != null:
			return not hud.is_placing() and hud.card() == null
	return true


static func _find_site() -> Dictionary:
	var first: Dictionary = {}
	for nation: int in GuildSites.legal_ids():
		var list: Array[Dictionary] = GuildSites.sites(nation)
		if list.size() > 1:
			return list[0]
		if first.is_empty() and not list.is_empty():
			first = list[0]
	return first


static func _flag_of(hud: GuildHud, id: String) -> BuildSiteFlag:
	for flag: BuildSiteFlag in hud.flags():
		if is_instance_valid(flag) and flag.site_id == id:
			return flag
	return null


static func _check_start(res: Dictionary, hud: GuildHud, view: MapView) -> void:
	var tool: GuildPlacementTool = hud.tool()
	TestFixtures.check(res, "placement: onboarding with an unplaced hall starts the card and the tool",
		hud.is_placing() and hud.card() != null and tool != null and tool.state() == GuildPlacementTool.STATE_HOVERING, "")
	TestFixtures.check(res, "placement: the map tool slot stays free and the clock is held",
		view.active_tool() == null and GameState.is_time_held(), "")
	TestFixtures.check(res, "placement: no dim is drawn while placing",
		MapUniforms.last(&"map_guild_dim") == null or is_zero_approx(float(MapUniforms.last(&"map_guild_dim"))), "")
	TestFixtures.check(res, "placement: the home button is disabled while placing",
		_home_disabled(hud), "")
	var cost: int = int(GuildBuild.can_upgrade(GuildHallSetup.PART_MAIN)["cost"])
	TestFixtures.check(res, "placement: the card shows the Main Hall sheet price and no site yet",
		hud.card().price_text() == (GuildPlacementCard.FREE_TEXT if cost <= 0 else str(cost))
		and hud.card().status_text() == GuildPlacementCard.TEXT_NONE and hud.card().build_button().disabled,
		hud.card().price_text())


static func _check_flags(res: Dictionary, hud: GuildHud) -> void:
	var want: int = 0
	var bad: Array[String] = []
	for nation: int in GuildSites.legal_ids():
		for site: Dictionary in GuildSites.sites(nation):
			want += 1
			var flag: BuildSiteFlag = _flag_of(hud, String(site["id"]))
			if flag == null or flag.label_text() != String(site["name"]):
				bad.append(String(site["id"]))
	TestFixtures.check(res, "placement: the dev path plants one flag per site of every legal nation",
		want > 0 and hud.flags().size() == want, "%d of %d" % [hud.flags().size(), want])
	TestFixtures.check(res, "placement: each flag chip shows the shown site name",
		bad.is_empty(), TestFixtures.detail(bad, want, "flags"))
	var first: BuildSiteFlag = hud.flags()[0] if not hud.flags().is_empty() else null
	var target: Node = first.get_node_or_null("HelpTarget") if first != null else null
	TestFixtures.check(res, "placement: a flag is a 34x48 button with a site_flag help target",
		first != null and first.size == Vector2(34.0, 48.0) and target != null
		and StringName(target.get(&"event_id")) == &"site_flag", "")
	TestFixtures.check(res, "placement: the card shows while onboarding is not running", hud.card().visible, "")
	if Onboarding.active():
		return
	Onboarding.begin(true)
	Onboarding.set_flag(&"hide_chrome", false)
	TestFixtures.check(res, "placement: the card stays hidden while the new-game script runs with chrome shown",
		not hud.card().visible, "")
	Onboarding.end()
	TestFixtures.check(res, "placement: the card shows again when the new-game script ends", hud.card().visible, "")


static func _box(view: MapView) -> MeshInstance3D:
	var marker: GuildHallMarker = view.camera().get_parent().get_node_or_null(GuildHallMarker.NODE_NAME) as GuildHallMarker
	return marker.box() if marker != null else null


#The drawn hall beside the camera when it shows the Main Hall and the marker box is gone; else null.
static func _drawn(view: MapView) -> GuildHall:
	var hall: GuildHall = view.camera().get_parent().get_node_or_null(GuildHall.NODE_NAME) as GuildHall
	if hall == null or _box(view) != null or not hall.vertex_counts().has(String(GuildBuild.PART_MAIN)):
		return null
	return hall


static func _home_disabled(hud: GuildHud) -> bool:
	var widgets: MapWidgets = hud.get_parent().get_node_or_null("MapWidgets") as MapWidgets
	return widgets != null and widgets.home_button().disabled


static func _check_states(res: Dictionary, hud: GuildHud, view: MapView, site: Dictionary) -> void:
	var tool: GuildPlacementTool = hud.tool()
	var card: GuildPlacementCard = hud.card()
	var id: String = String(site["id"])
	TestFixtures.check(res, "placement: an unknown site id is not planned",
		not tool.choose("0_9") and tool.state() == GuildPlacementTool.STATE_HOVERING and card.build_button().disabled, "")
	TestFixtures.check(res, "placement: choosing a site goes pending and enables the buttons",
		tool.choose(id) and tool.state() == GuildPlacementTool.STATE_PENDING and not card.build_button().disabled
		and not card.move_button().disabled, "")
	TestFixtures.check(res, "placement: the card names the site and its area",
		card.status_text() == GuildPlacementCard.TEXT_SITE % [String(site["name"]), int(site["area"]) + 1]
		and card.status_color() == GuildPlacementCard.DOT_CLEAR, card.status_text())
	TestFixtures.check(res, "placement: the planned site carries its id and origin",
		str(tool.info().get("site_id", "")) == id and tool.info().get("origin") == site["origin"], "")
	TestFixtures.check(res, "placement: no ghost is drawn at a planned site",
		MapUniforms.last(&"map_guild_ghost") == null, str(MapUniforms.last(&"map_guild_ghost")))
	card.move_button().pressed.emit()
	TestFixtures.check(res, "placement: Move returns to hovering with no hall placed",
		tool.state() == GuildPlacementTool.STATE_HOVERING and not GuildHallState.is_placed(), "")
	tool.choose(id)
	TestFixtures.check(res, "placement: a planned site shows the hall box of the map marker",
		_box(view) != null, "")
	TestFixtures.check(res, "placement: Esc returns a planned site to hovering and is used",
		tool.key(KEY_ESCAPE) and tool.state() == GuildPlacementTool.STATE_HOVERING and not GuildHallState.is_placed(), "")
	TestFixtures.check(res, "placement: hovering again takes the hall box away", _box(view) == null, "")
	TestFixtures.check(res, "placement: Enter and Space while hovering build nothing and pass through",
		not tool.key(KEY_ENTER) and not tool.key(KEY_SPACE) and tool.state() == GuildPlacementTool.STATE_HOVERING
		and not GuildHallState.is_placed(), "")
	var other: Dictionary = {}
	for row: Dictionary in GuildSites.sites(int(site["nation"])):
		if row["id"] != site["id"]:
			other = row
	tool.choose(id)
	TestFixtures.check(res, "placement: a second choice replaces the first",
		not other.is_empty() and tool.choose(String(other["id"])) and str(tool.info()["site_id"]) == String(other["id"]), "")
	tool.move()


static func _check_status_text(res: Dictionary, hud: GuildHud) -> void:
	var card: GuildPlacementCard = hud.card()
	var seen: Dictionary = {}
	for code: int in range(GuildSiteCheck.CODE_WATER, GuildSiteCheck.CODE_STEEP + 1):
		card.set_info(GuildPlacementCard.STATE_HOVERING, {"none": false, "valid": false,
			"reason": GuildSiteCheck.REASONS[code], "nation": 0})
		seen[card.status_text()] = true
		if card.status_text() != GuildSiteCheck.REASONS[code]:
			TestFixtures.check(res, "placement: status text for code %d" % code, false, card.status_text())
			return
	TestFixtures.check(res, "placement: every blocked code shows its own reason", seen.size() == 6, str(seen.size()))


static func _check_stars(res: Dictionary, hud: GuildHud) -> void:
	var card: GuildPlacementCard = hud.card()
	var ok: bool = true
	var why: String = ""
	for nation: int in GuildSites.legal_ids():
		card.set_info(GuildPlacementCard.STATE_HOVERING,
			GuildHud.card_info({"none": false, "valid": true, "nation": nation}))
		var want: float = float(GuildSites.difficulty(nation))
		if not is_equal_approx(card.stars_value(), want) or card.nation_text() != MapNations.name_of(nation):
			ok = false
			why = "nation %d" % nation
	TestFixtures.check(res, "placement: stars and nation name follow the nation of the site", ok, why)


static func _check_found(res: Dictionary, hud: GuildHud, view: MapView, site: Dictionary, board_before: int) -> void:
	var tool: GuildPlacementTool = hud.tool()
	var origin: Vector2i = site["origin"]
	var before: int = GuildHallState.revision()
	var flag: BuildSiteFlag = _flag_of(hud, String(site["id"]))
	if flag != null:
		flag.pressed.emit()
	await hud.get_tree().process_frame
	TestFixtures.check(res, "placement: a flag press on the dev path founds the hall at the site origin",
		GuildHallState.is_placed() and GuildHallState.origin() == origin and GuildHallState.revision() > before,
		str(GuildHallState.origin()))
	TestFixtures.check(res, "placement: founding releases the clock and takes the flags away",
		view.active_tool() == null and not GameState.is_time_held() and not tool.is_active() and hud.flags().is_empty(), "")
	TestFixtures.check(res, "placement: the card is gone after founding and the home button works again",
		hud.card() == null and not _home_disabled(hud), "")
	TestFixtures.check(res, "placement: a second build does nothing", not tool.build(), "")
	TestFixtures.check(res, "placement: founding applies the empty onboarding loadout with no paths",
		GuildHallSetup.part_level(GuildHallSetup.PART_MAIN) == 0 and GuildHallSetup.part_level(GuildHallSetup.PART_STABLES) == 0
		and GuildHallSetup.part_level(GuildHallSetup.PART_STATION) == 0
		and GuildHallSetup.part_level(GuildHallSetup.PART_SKYDOCKS) == 0 and not GuildPaths.is_built(), "")
	var specs: Dictionary = GuildHall.specs()
	var gaps: Dictionary = (specs.get(GuildHall.KEY_GROUNDS, {}) as Dictionary).get("gaps", {})
	var closed: bool = not gaps.is_empty()
	for side: Variant in gaps:
		closed = closed and (gaps[side] as Array).is_empty()
	var travel: bool = specs.has(String(GuildHallSetup.PART_STABLES)) or specs.has(String(GuildHallSetup.PART_STATION)) \
		or specs.has(String(GuildHallSetup.PART_SKYDOCKS)) or GuildHall.hall_rects([]).has(Rect2i(7, 6, 10, 1))
	var building: Array[StringName] = GuildResidents.rooms()
	TestFixtures.check(res, "placement: the empty hall draws no travel parts and a closed fence",
		specs.has(String(GuildHallSetup.PART_MAIN)) and closed and not travel, str(specs.keys()))
	var busy: bool = GuildBuild.is_busy(GuildHallSetup.PART_MAIN)
	GuildBuild.finish_job(GuildHallSetup.PART_MAIN)
	var rooms: Array[StringName] = GuildResidents.rooms()
	TestFixtures.check(res, "placement: the Main Hall holds residents once its build job ends",
		busy and not building.has(GuildHallSetup.PART_MAIN) and not rooms.is_empty()
		and not rooms.has(GuildHallSetup.PART_STABLES), "%s %s" % [str(building), str(rooms)])
	var hall: GuildHall = _drawn(view)
	var want: Vector3 = MapSpace.img_to_world(Vector2(origin), 0.0)
	TestFixtures.check(res, "placement: the Main Hall is drawn on the founded hall with no track before the Train Station",
		hall != null and is_equal_approx(hall.position.x, want.x) and is_equal_approx(hall.position.z, want.z)
		and not GuildRailLink.is_built() and GuildRailLink.chunk_meshes().is_empty(), str(hall.position if hall != null else null))
	TestFixtures.check(res, "placement: founding finishes the onboarding step and returns the board",
		Onboarding.complete() and (GameState.board == null or GameState.board.entries.size() == board_before), "")
