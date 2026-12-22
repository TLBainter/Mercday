class_name GuiGuildCases

#The guild build tree on the shared upgrade screen: the page, blocks, hover card, level dialog and confirm on the live
#HUD host.


static func run(res: Dictionary, host: Node) -> void:
	_check_text(res)
	var saved: Dictionary = GuildBuild.to_dict()
	GuildBuild.reset()
	_check_layout(res)
	_check_restack(res)
	var root: Control = host.get_node_or_null("Root") as Control
	if root == null:
		TestFixtures.check(res, "guild screen: the host has a Root", false, "")
		GuildBuild.from_dict(saved)
		return
	await _check_extra(res, host)
	var hud: GuildHud = GuildHud.attach(root)
	var seen: Array[StringName] = []
	hud.highlight_changed.connect(func(id: StringName) -> void: seen.append(id))
	await host.get_tree().process_frame
	hud.open_manage()
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	if not _check_page(res, hud):
		hud.close_manage()
		hud.queue_free()
		GuildBuild.from_dict(saved)
		return
	_check_blocks(res, hud)
	_check_label(res, hud, seen)
	await _check_tooltip(res, host, hud, seen)
	await _check_dialogs(res, host, hud)
	hud.close_manage()
	TestFixtures.check(res, "guild screen: close_manage closes the window and clears the highlight",
		not hud.is_managing() and hud.viewer() == null and seen.back() == &"", str(seen))
	hud.queue_free()
	GuildBuild.from_dict(saved)


static func _check_text(res: Dictionary) -> void:
	TestFixtures.check(res, "text: durations read as days, hours and minutes",
		GuildBuildText.duration(2880) == "2 Days" and GuildBuildText.duration(1440 + 266) == "1 Day, 4 Hours, 26 Minutes"
		and GuildBuildText.duration(60) == "1 Hour", GuildBuildText.duration(1706))
	TestFixtures.check(res, "text: the renovate icon sits behind one constant",
		GuildBuildText.icon_id(GuildBuild.KEY_RENOVATE) == GuildBuildText.RENOVATE_ICON, "")
	GuildBuild.reset()
	TestFixtures.check(res, "text: a first build is titled Build and a renovation names the stage",
		GuildBuildText.confirm_title(&"barracks") == "Build Barracks?"
		and GuildBuildText.confirm_title(GuildBuild.KEY_BEDS).begins_with("Build Bedroom ")
		and GuildBuildText.confirm_title(GuildBuild.KEY_RENOVATE).begins_with("Renovate to "),
		GuildBuildText.confirm_title(GuildBuild.KEY_RENOVATE))


static func _check_layout(res: Dictionary) -> void:
	var pos: Dictionary = GuildTreeConfig.positions()
	var def: UpgradeTreeDef = GuildTreeConfig.build_def()
	TestFixtures.check(res, "layout: every shown part has a block centre",
		pos.size() == GuildBuild.tree_parts().size() and GuildTreeConfig.block_ids().size() == pos.size(),
		"%d of %d" % [pos.size(), GuildBuild.tree_parts().size()])
	TestFixtures.check(res, "layout: the main hall and renovate sit side by side on the top row",
		is_equal_approx((pos[&"main"] as Vector2).y, (pos[&"renovate"] as Vector2).y)
		and (pos[&"renovate"] as Vector2).x > (pos[&"main"] as Vector2).x, str(pos[&"main"]))
	TestFixtures.check(res, "layout: blocks are the shared 92 px tile",
		def.node_rect("main").size == Vector2(TreeMetrics.DEFAULT_BLOCK, TreeMetrics.DEFAULT_BLOCK), str(def.node_rect("main")))
	var view: Vector2 = Vector2(1208.0, 480.0)
	var clamped: Vector2 = def.clamp_pan(Vector2(9999.0, -9999.0), view)
	var margin: float = def.metrics.pan_margin
	TestFixtures.check(res, "layout: the pan clamps at the shared margin",
		clamped == Vector2(margin, view.y - def.world_size.y - margin), str(clamped))
	TestFixtures.check(res, "layout: the travel column stacks without gaps", _travel_tight(), "")
	var model: UpgradeTreeModel = UpgradeTreeModel.new()
	model.set_def(GuildTreeConfig.build_def())
	TestFixtures.check(res, "layout: every connector is one straight segment", _all_segments(TreeRouter.lines(model)), "")
	TestFixtures.check(res, "layout: the guild tree has no lower step", not def.lowers, "")


#The travel parts present, top to bottom, sit one row step apart from the first row.
static func _travel_tight() -> bool:
	var pos: Dictionary = GuildTreeConfig.positions()
	var row: int = 0
	for id: StringName in GuildTreeConfig.TRAVEL_ORDER:
		if not pos.has(id):
			continue
		var want: float = GuildTreeConfig.ROW_Y + GuildTreeConfig.ROW_STEP * float(row)
		if not is_equal_approx((pos[id] as Vector2).y, want):
			return false
		row += 1
	return true


static func _all_segments(lines: Array[Dictionary]) -> bool:
	for line: Dictionary in lines:
		var pts: PackedVector2Array = line["points"]
		if pts.size() != 2 or not (is_equal_approx(pts[0].x, pts[1].x) or is_equal_approx(pts[0].y, pts[1].y)):
			return false
	return true


#A banned Train Station leaves the column, the parts under it close up and its requirement passes through.
static func _check_restack(res: Dictionary) -> void:
	var key: String = "%s:%d" % [GuildBuild.PART_STATION, GuildBuild.nation_of(-1)]
	var had: bool = GuildBuild._bans.has(key)
	var was: bool = bool(GuildBuild._bans.get(key, false))
	GuildBuild._bans[key] = true
	var pos: Dictionary = GuildTreeConfig.positions()
	TestFixtures.check(res, "restack: a banned part has no block and the travel column closes up",
		not pos.has(GuildBuild.PART_STATION) and _travel_tight(), str(pos.keys()))
	var reqs: Dictionary = GuildBuild.effective_requirements(GuildBuild.PART_SKYDOCKS)
	TestFixtures.check(res, "restack: a requirement on the banned part passes through to its own",
		not reqs.has(GuildBuild.PART_STATION), str(reqs))
	if had:
		GuildBuild._bans[key] = was
	else:
		GuildBuild._bans.erase(key)


static func _check_page(res: Dictionary, hud: GuildHud) -> bool:
	var page: UpgradeTreePage = hud.page()
	var ok: bool = hud.is_managing() and page != null and hud.config() != null and hud.tree() != null
	TestFixtures.check(res, "guild screen: the home seam opens the shared upgrade tree page with the guild config", ok, "")
	if not ok:
		return false
	TestFixtures.check(res, "guild screen: the title reads the hall and the note matches the Customize note",
		page.title.text == "Guild Hall" and page.note.text == SubscriptionTreeConfig.NOTE_OPEN, page.note.text)
	var cat: TreeCategoryState = page.model.cat("training")
	TestFixtures.check(res, "guild screen: a category box prints the Customize total run with no level count",
		cat != null and cat.total_cost
		and cat.total_text == SubscriptionTreeConfig.TOTAL_PREFIX + str(GuildTreeConfig.cat_spent("training")),
		"" if cat == null else cat.total_text)
	TestFixtures.check(res, "guild screen: no spend readout and no lock",
		page.get_node_or_null("Pad/Rows/Top/Readout") == null and page.overlay() == null, "")
	var viewer: TabbedViewer = hud.viewer() as TabbedViewer
	var panel: PanelContainer = hud.viewer().get_node(^"Margin/Rows/PagePanel") as PanelContainer
	var box: StyleBox = panel.get_theme_stylebox(&"panel")
	TestFixtures.check(res, "guild screen: the window is the shared tabbed viewer with the padded page panel",
		viewer != null and viewer.current_tab() == &"guild" and box != null and box.content_margin_left < 0.0,
		"" if box == null else str(box.content_margin_left))
	return true


static func _check_blocks(res: Dictionary, hud: GuildHud) -> void:
	var canvas: TreeCanvas = hud.tree().canvas()
	var model: UpgradeTreeModel = hud.page().model
	TestFixtures.check(res, "blocks: one 92 px block per shown part",
		canvas.block_ids().size() == GuildBuild.tree_parts().size()
		and canvas.block("main").size == Vector2(TreeMetrics.DEFAULT_BLOCK, TreeMetrics.DEFAULT_BLOCK),
		str(canvas.block_ids().size()))
	TestFixtures.check(res, "blocks: the main hall is never locked", not canvas.block("main").is_gated(), "")
	var gated: String = _gated_id(model)
	TestFixtures.check(res, "blocks: a part with an unmet requirement is locked and dims", gated != ""
		and canvas.block(gated).is_gated() and not canvas.block(gated).is_usable(), gated)
	if gated != "":
		var why: String = String(GuildBuild.can_upgrade(StringName(gated))["why"])
		TestFixtures.check(res, "blocks: the locked card names the requirement",
			why.begins_with("Requires") and hud.tree().tooltip().req_text(gated) == why, why)
		hud.tree().press_block(gated)
		TestFixtures.check(res, "blocks: a click on a locked part opens no dialog", not hud.tree().dialog().is_open(), "")
	var beds: TreeNodeTile = canvas.block(String(GuildBuild.KEY_BEDS))
	TestFixtures.check(res, "blocks: the bedroom block shows the level tube like every block, no badge", beds != null
		and beds.badge_text() == "" and canvas.block("tavern").badge_text() == "", "" if beds == null else beds.badge_text())
	var tavern: TreeNodeTile = canvas.block("tavern")
	TestFixtures.check(res, "blocks: under-text is the Customize cost run, no caption, and an idle block shows no job bar",
		tavern.caption_text() == "" and tavern.cost_text() == str(GuildTreeConfig.spent("tavern"))
		and tavern.job_progress() < 0.0, "'%s' %s" % [tavern.caption_text(), tavern.cost_text()])
	var tree: UpgradeTree = hud.tree()
	var frame: Rect2 = hud.page().tree_frame.get_global_rect()
	var edge: Vector4 = _frame_margins(hud.page())
	var inner: Rect2 = frame.grow_individual(-edge.x, -edge.y, -edge.z, -edge.w)
	TestFixtures.check(res, "blocks: the tree is seen inside the frame border, so blocks never cover it",
		edge.x > 0.0 and tree.clip_contents and tree.get_global_rect().is_equal_approx(inner),
		"%s in %s" % [tree.get_global_rect(), inner])


static func _frame_margins(page: UpgradeTreePage) -> Vector4:
	var box: StyleBox = page.tree_frame.get_theme_stylebox(&"panel")
	return Vector4(box.get_margin(SIDE_LEFT), box.get_margin(SIDE_TOP), box.get_margin(SIDE_RIGHT),
		box.get_margin(SIDE_BOTTOM))


static func _gated_id(model: UpgradeTreeModel) -> String:
	for id: String in GuildTreeConfig.block_ids():
		if model.node(id).gated:
			return id
	return ""


static func _check_tooltip(res: Dictionary, host: Node, hud: GuildHud, seen: Array[StringName]) -> void:
	var canvas: TreeCanvas = hud.tree().canvas()
	var tip: TreeTooltip = hud.tree().tooltip()
	seen.clear()
	canvas.hover_changed.emit("block", "main")
	await host.get_tree().process_frame
	TestFixtures.check(res, "tooltip: hover shows the shared width card and highlights the part on the map",
		tip.visible and is_equal_approx(tip.get_combined_minimum_size().x, TreeTooltip.WIDTH + TreeTooltip.STYLE.get_minimum_size().x)
		and seen == [&"main"], "%s %s %s" % [tip.visible, tip.get_combined_minimum_size(), seen])
	TestFixtures.check(res, "tooltip: the card names the part and reads its level line",
		tip.name_text() == GuildBuildText.part_label(&"main") and tip.stat_text() == GuildTreeConfig.tip_stat_text("main"),
		tip.stat_text())
	await host.get_tree().process_frame
	TestFixtures.check(res, "tooltip: the card is only as tall as its rows",
		is_equal_approx(tip.size.y, tip.get_combined_minimum_size().y), "%s %s" % [tip.size, tip.get_combined_minimum_size()])
	canvas.hover_changed.emit("", "")
	await host.get_tree().process_frame
	TestFixtures.check(res, "tooltip: leaving hides the card and clears the highlight",
		not tip.visible and seen.back() == &"", str(seen))


static func _check_dialogs(res: Dictionary, host: Node, hud: GuildHud) -> void:
	var tree: UpgradeTree = hud.tree()
	var dlg: TreeLevelDialog = tree.dialog()
	var check: Dictionary = GuildBuild.can_upgrade(&"tavern")
	tree.press_block("tavern")
	await host.get_tree().process_frame
	TestFixtures.check(res, "dialog: a click on an open part opens the level dialog with a row per level",
		dlg.is_open() and dlg.upgrade_id() == "tavern" and dlg.row_count() == GuildBuild.max_level(&"tavern"),
		str(dlg.row_count()))
	var plain: PackedStringArray = dlg.plain_texts()
	TestFixtures.check(res, "dialog: the cost and build time rows read the next level",
		plain.size() == 2 and plain[0] == "Cost: %s" % check["cost_text"]
		and plain[1] == GuildBuildText.time_line(&"tavern", int(check["minutes"])), str(plain))
	TestFixtures.check(res, "dialog: no lower step", not dlg.minus_visible(), "")
	dlg.press_plus()
	await host.get_tree().process_frame
	var confirm: ConfirmDialog = dlg.confirm_dialog()
	TestFixtures.check(res, "confirm: the plus opens a Cancel and Build pair with Cost and Build Time rows",
		confirm != null and confirm.is_open() and confirm.button_labels() == ["Cancel", "Build"]
		and confirm.stat_row_count() == 2 and confirm.button_kind(0) == ConfirmDialog.Kind.NEUTRAL
		and confirm.button_kind(1) == ConfirmDialog.Kind.GO, "" if confirm == null else str(confirm.button_labels()))
	if confirm == null:
		return
	TestFixtures.check(res, "confirm: the title names the part", confirm.title_text() == "Build Tavern?", confirm.title_text())
	confirm.press(0)
	TestFixtures.check(res, "confirm: Cancel closes only the confirm",
		not confirm.is_open() and dlg.is_open() and not GuildBuild.is_busy(&"tavern"), "")
	dlg.press_plus()
	await host.get_tree().process_frame
	confirm.press(1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "confirm: Build starts the job and closes both dialogs",
		GuildBuild.is_busy(&"tavern") and not confirm.is_open() and not dlg.is_open(), "")
	TestFixtures.check(res, "job: one job per part; a second start is refused",
		not GuildBuild.start_upgrade(&"tavern") and not bool(GuildBuild.can_upgrade(&"tavern")["ok"]), "")
	var blk: TreeNodeTile = tree.canvas().block("tavern")
	TestFixtures.check(res, "job: the running part shows its progress bar and the job line in the dialog",
		blk.job_progress() >= 0.0 and GuildTreeConfig.plain_lines("tavern")[0] == GuildBuildText.job_line(&"tavern"),
		str(blk.job_progress()))



static func _check_label(res: Dictionary, hud: GuildHud, seen: Array[StringName]) -> void:
	var label: GuildHallLabel = hud.get_node_or_null("GuildHallLabel") as GuildHallLabel
	TestFixtures.check(res, "map label: the hud owns a guild hall label", label != null, "")
	if label == null:
		return
	var opened: Array[int] = [0]
	label.opened.connect(func() -> void: opened[0] += 1)
	label._on_clicked("other")
	label._on_clicked(GuildHallLabel.KEY)
	TestFixtures.check(res, "map label: a click on the hall label opens, another label does not", opened[0] == 1, str(opened))
	var before: int = seen.size()
	hud._on_label_lit(true)
	TestFixtures.check(res, "map label: hovering the label highlights the main hall",
		seen.size() > before and seen.back() == GuildBuild.PART_MAIN, str(seen))
	hud._on_label_lit(false)
	TestFixtures.check(res, "map label: leaving the label clears the highlight", seen.back() == &"", str(seen))


#set_extra adds one record after the baked ones and moves it in place on a second call; clear_extra drops it and
#restores the baked set. The labels node stays out of the tree, so no projection runs.
static func _check_extra(res: Dictionary, host: Node) -> void:
	var baked: MapLabelSet = MapLabelSet.new()
	for k: String in ["aerdis", "miliim"]:
		baked.keys.append(k)
		baked.texts.append(k.capitalize())
		baked.leads.append("")
		baked.tiers.append(MapLabelSet.Tier.CITY)
		baked.pos.append(Vector3(100.0, 0.0, 100.0))
		baked.groups.append(-1)
		baked.nations.append(1)
		baked.regions.append(-1)
		baked.types.append("city")
		baked.categories.append("")
		baked.bodies.append("")
	var labels: MapLabels = MapLabels.new()
	labels._baked = baked
	labels._set = baked
	var rec: Dictionary = {"key": GuildHallLabel.KEY, "text": GuildHallLabel.NAME_TEXT, "img": Vector2(320.0, 240.0),
		"level": 2, "nation": 3, "type": GuildHallLabel.TYPE_TEXT, "category": MapLabelStyle.GUILD_CATEGORY,
		"body": GuildHallLabel.BODY_TEXT}
	labels.set_extra(rec)
	var s: MapLabelSet = labels.label_set()
	var i: int = labels.record_of(GuildHallLabel.KEY)
	TestFixtures.check(res, "map labels: the guild hall record is named Guild Hall with a yellow ring and a white guild icon",
		s.texts[i] == "Guild Hall" and MapLabelStyle.pin_tint(s, i, 0.0).is_equal_approx(Color("#f2d33d"))
		and MapLabelStyle.icon_id_for(s.types[i], s.categories[i]) == "g_main"
		and MapLabelStyle.icon_tint(s, i, Color("#f2d33d")) == Color.WHITE, "%s" % s.texts[i])
	TestFixtures.check(res, "map labels: set_extra appends one POI record after the baked ones",
		s.count() == 3 and i == 2 and s.texts[i] == "Guild Hall" and s.types[i] == GuildHallLabel.TYPE_TEXT
		and s.bodies[i] == GuildHallLabel.BODY_TEXT and s.tiers[i] == MapLabelSet.Tier.POI and s.nations[i] == 3
		and s.pos[i] == Vector3(320.0, 2.0, 240.0) and baked.count() == 2,
		"count %d index %d baked %d" % [s.count(), i, baked.count()])
	rec["img"] = Vector2(330.0, 250.0)
	labels.set_extra(rec)
	s = labels.label_set()
	i = labels.record_of(GuildHallLabel.KEY)
	TestFixtures.check(res, "map labels: a second set_extra moves the record without adding another",
		s.count() == 3 and i == 2 and s.pos[i] == Vector3(330.0, 2.0, 250.0), "count %d pos %s" % [s.count(), s.pos])
	labels.clear_extra()
	TestFixtures.check(res, "map labels: clear_extra drops the record and restores the baked set",
		labels.record_of(GuildHallLabel.KEY) == -1 and labels.label_set() == baked and labels.record_of("miliim") == 1,
		"count %d" % labels.label_set().count())
	await host.get_tree().process_frame
	labels.free()
