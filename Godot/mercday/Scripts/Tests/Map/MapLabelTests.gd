class_name MapLabelTests extends RefCounted

#Label data, style, tooltip and overlay cases. Cases that need baked files SKIP when they are absent.

const LABELS_PATH: String = MapData.BAKED_DIR + "labels.tres"
const LABELS_SCENE: String = "res://Scenes/Map/MapLabels.tscn"
const POOL_PATH: String = "Text/Viewport/Pool"
const TIP_SCENE: String = "res://Scenes/Map/LabelTooltip.tscn"
const PLACEHOLDER: String = "Placeholder text."
const IYAAD: Vector2 = Vector2(2976.0, 1191.0)
const TIER_COUNTS: Array[int] = [11, 96, 10, 94, 32, 1]
const HOVER_COLORS: Dictionary = {"Vaernebo": "#4fd35a", "Rossade": "#4fd35a", "Buern": "#4fd35a", "Aerdis": "#2fe0cf",
	"Aldurstein": "#f2b51d", "Copari": "#9b4dff", "Zukei": "#ff2fd6", "Kathaya": "#ff3b30", "Miliim": "#ff8a1f",
	"Suorr": "#6e7480", "Cyfrolaef": "#3a1458"}
const LAND: PackedStringArray = ["mountains", "plains", "forest", "savanna", "wood", "pass", "hills", "desert", "taiga"]
const NATIONS: int = 11

#Sits earlier in the tree than the overlay, so its _input only runs for events the overlay left unhandled.
class Probe extends Node:
	var seen: Array[InputEvent] = []

	func _input(event: InputEvent) -> void:
		seen.append(event)

	func saw(index: MouseButton) -> bool:
		for ev: InputEvent in seen:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == index:
				return true
		return false

static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var data: MapLabelSet = load(LABELS_PATH) as MapLabelSet if ResourceLoader.exists(LABELS_PATH) else null
	var regions: Dictionary = MapTestFixtures.baked_json("regions")
	_records_and_order(res, data, regions)
	_split_and_quantile(res, data)
	_region_lookups(res, data, regions)
	_cull_and_colour(res)
	_tooltip_layout(res, host)
	await _tooltip_first_measure(res, host)
	_fonts_and_keys(res)
	var seas: Array = regions.get("water", [])
	TestFixtures.check(res, "96 regions and 3 water rows",
		(regions.get("regions", []) as Array).size() == 96 and seas.size() == 3)
	await _overlay_cases(res, host, data)
	_pin_icons(res)
	_chip_style(res, host)
	_hover_flat_text(res)
	_halo_shader(res)
	return TestFixtures.summarize(res, "MAP LABEL")

static func _pin_icons(res: Dictionary) -> void:
	var got: PackedStringArray = PackedStringArray([MapLabelStyle.icon_id_for("", "capital"), MapLabelStyle.icon_id_for("", "city"),
		MapLabelStyle.icon_id_for("", "poi"), MapLabelStyle.icon_id_for("station", "poi"), MapLabelStyle.icon_id_for("volcano", "poi"),
		MapLabelStyle.icon_id_for("monument", "")])
	var want: PackedStringArray = PackedStringArray(["map_capital", "map_city", "map_poi", "map_station", "map_poi", "map_poi"])
	var known: bool = true
	for id: String in got:
		known = known and Icons.has(id)
	TestFixtures.check(res, "capital, city, poi and station records resolve to their map icon ids", got == want and known,
		str(got))
	var rect: Rect2 = MapLabels.badge_rect(Vector2(100.0, 100.0))
	TestFixtures.check(res, "the badge rect is 36 wide and BADGE + STEM tall above the anchor", MapLabels.BADGE == 36.0
		and rect.size == Vector2(MapLabels.BADGE, MapLabels.BADGE + MapLabels.STEM) and rect.end.y == 100.0, str(rect))
#Records: 0 nation, 1 sea, 2 wood, 3 river, 4 poi.
static func _fixture() -> MapLabelSet:
	var out: MapLabelSet = MapLabelSet.new()
	out.texts = PackedStringArray(["Aerdis", "Test Sea", "Test Wood", "Test River", "Old Tower"])
	out.leads = PackedStringArray(["Kingdom of", "", "", "", ""])
	out.tiers = PackedByteArray([0, 1, 1, 1, 4])
	out.nations = PackedByteArray([5, 0, 4, 4, 4])
	out.categories = PackedStringArray(["", "sea", "wood", "river", ""])
	out.types = PackedStringArray(["", "", "", "", "monument"])
	out.bodies = PackedStringArray([PLACEHOLDER, PLACEHOLDER, PLACEHOLDER, PLACEHOLDER, PLACEHOLDER])
	return out

static func _records_and_order(res: Dictionary, data: MapLabelSet, regions: Dictionary) -> void:
	if data == null:
		TestFixtures.skip(res, "labels.tres records, tiers and order", "no labels.tres under Baked/")
		return
	var n: int = data.count()
	TestFixtures.check(res, "244 records and equal array sizes",
		n == 244 and data.bodies.size() == n and data.pos.size() == n
		and data.groups.size() == n and data.tiers.size() == n and data.nations.size() == n and data.leads.size() == n, "%d" % n)
	var counts: Array[int] = []
	for t: int in MapLabelSet.Tier.size(): counts.append(data.of_tier(t).size())
	TestFixtures.check(res, "tier counts are 11 96 10 94 32 1", counts == TIER_COUNTS, str(counts))
	var rows: Array = regions.get("regions", [])
	var order: bool = n == 244 and rows.size() == 96
	for i: int in n if order else 0:
		if i < NATIONS:
			var parts: PackedStringArray = BakeLabels.split_lead(MapNations.name_of(i + 1))
			order = order and data.tiers[i] == MapLabelSet.Tier.NATION and data.nations[i] == i + 1
			order = order and data.texts[i] == parts[1].strip_edges() and data.leads[i].strip_edges() == parts[0].strip_edges()
		elif i < NATIONS + 96:
			order = order and data.tiers[i] == MapLabelSet.Tier.REGION and data.texts[i] == String(rows[i - NATIONS]["name"])
		else:
			order = order and data.tiers[i] >= MapLabelSet.Tier.CAPITAL
	TestFixtures.check(res, "order is 11 nations by id, 96 regions in regions.json order, then points", order, "")

static func _split_and_quantile(res: Dictionary, data: MapLabelSet) -> void:
	var kingdom: PackedStringArray = BakeLabels.split_lead("Kingdom of Aerdis")
	TestFixtures.check(res, "split_lead cuts through the first ' of '",
		kingdom == PackedStringArray(["Kingdom of", "Aerdis"]), str(kingdom))
	var twice: PackedStringArray = BakeLabels.split_lead("Free Cities of Suorr of Old")
	TestFixtures.check(res, "split_lead keeps a later ' of ' in the title",
		twice == PackedStringArray(["Free Cities of", "Suorr of Old"]),
		str(twice))

	var mid: float = BakeLabels.quantile_mid(PackedFloat32Array(range(101)))
	TestFixtures.check(res, "quantile_mid of 0..100 is 50 and of an empty list is 0", absf(mid - 50.0) <= 1.0
		and BakeLabels.quantile_mid(PackedFloat32Array()) == 0.0, str(mid))
	var rows: Array = MapTestFixtures.baked_json("settlements").get("settlements", [])
	if data == null or rows.is_empty():
		TestFixtures.skip(res, "settlement labels sit inside their site rect", "no labels.tres or settlements.json")
		return
	var checked: int = 0
	var bad: PackedStringArray = PackedStringArray()
	for i: int in data.count():
		var g: int = data.groups[i]
		if g < 0 or (g >> 8) != MapGroupState.Kind.SETTLEMENT or (g & 255) >= rows.size():
			continue
		var row: Dictionary = rows[g & 255]
		var rect: Array = row["rect"]
		var box: Rect2 = Rect2(float(rect[0]), float(rect[1]), float(rect[2]) - float(rect[0]), float(rect[3]) - float(rect[1]))
		var at: Vector2 = Vector2(data.pos[i].x, data.pos[i].z)
		var lab: Vector2 = Vector2(float(row["label_x"]), float(row["label_z"]))
		var near: bool = data.tiers[i] > MapLabelSet.Tier.CITY or maxf(absf(at.x - lab.x), absf(at.y - lab.y)) <= 0.5
		checked += 1
		var pinned: bool = box.grow(4.0).has_point(at) or String(row["name"]).containsn("junction")
		if not pinned or data.texts[i] != String(row["name"]) or not near:
			bad.append(data.texts[i])
	TestFixtures.check(res, "settlement labels sit in rect, carry the name, city anchors are label_x/z",
		checked >= 100 and bad.is_empty(),
		"%d checked, bad %s" % [checked, bad.slice(0, 5)])

static func _region_lookups(res: Dictionary, data: MapLabelSet, regions: Dictionary) -> void:
	var reg: MapRegion = MapRegion.load_default()
	var rows: Array = regions.get("regions", [])
	if reg == null or rows.is_empty():
		TestFixtures.skip(res, "region_id lookups", "no region_id.res or regions.json")
	else:
		_region_and_water_ids(res, reg, rows)
	var from_json: Vector2 = Vector2.ZERO
	for row: Dictionary in rows:
		from_json = Vector2(float(row["x"]), float(row["z"])) if String(row["name"]).begins_with("Iyaad") else from_json
	TestFixtures.check(res, "regions.json anchors Iyaad's Pass at (2976, 1191)", from_json == IYAAD, str(from_json))
	if data == null:
		TestFixtures.skip(res, "baked Iyaad's Pass label anchor", "no labels.tres under Baked/")
		return
	var pos: Vector3 = data.pos[maxi(data.texts.find("Iyaad's Pass"), 0)]
	TestFixtures.check(res, "baked Iyaad label at (2976, 1191)",
		data.texts.has("Iyaad's Pass") and Vector2(pos.x, pos.z) == IYAAD, str(pos))

static func _region_and_water_ids(res: Dictionary, reg: MapRegion, rows: Array) -> void:
	var bad: PackedStringArray = PackedStringArray()
	var picked: int = 0
	for r: int in rows.size():
		if picked < 5 and r % 3 == 0 and LAND.has(String(rows[r]["category"])):
			picked += 1
			var got: int = reg.id_at(Vector2(float(rows[r]["x"]), float(rows[r]["z"])))
			if got != r or reg.name_of(got) != String(rows[r]["name"]):
				bad.append("%d:%d" % [r, got])
	TestFixtures.check(res, "id_at returns the region at 5 land anchors",
		picked == 5 and bad.is_empty() and reg.count() == 96, str(bad))
	var ok: bool = reg.water_name(Vector2(860.0, 2350.0)) == "Marric Sea" and reg.water_name(Vector2(2750.0, 350.0)) == "Gledd Sea"
	ok = ok and reg.water_name(Vector2(4570.0, 2470.0)) == "Halen Ocean"
	for p: Vector2 in [Vector2(300.0, 300.0), Vector2(3000.0, 2900.0), Vector2(5200.0, 1200.0)]:
		ok = ok and BakeRegionIds.WATER_NAMES.has(reg.water_name(p))
	TestFixtures.check(res, "water_name picks the nearest of the three seas at 6 points", ok)

static func _cull_and_colour(res: Dictionary) -> void:
	var vp: Vector2 = Vector2(1000.0, 500.0)
	var inside: bool = MapLabels.in_ndc(Vector2(500.0, 250.0), vp) and MapLabels.in_ndc(Vector2(500.0, 560.0), vp)
	var outside: bool = not MapLabels.in_ndc(Vector2(500.0, -60.0), vp) and not MapLabels.in_ndc(Vector2(500.0, 600.0), vp)
	TestFixtures.check(res, "in_ndc keeps cy -1.3..1.2 and rejects records above and below the screen", inside and outside
		and not MapLabels.in_ndc(Vector2(1150.0, 250.0), vp))
	var rects: Array[Rect2] = [Rect2(0, 0, 10, 10), Rect2(5, 5, 10, 10), Rect2(30, 0, 10, 10), Rect2(8, 8, 4, 4)]
	var first: PackedInt32Array = MapLabels.cull(rects, PackedInt32Array([1, 0, 2, 3]))
	var flipped: PackedInt32Array = MapLabels.cull(rects, PackedInt32Array([0, 1, 2, 3]))
	TestFixtures.check(res, "cull is first-wins and deterministic",
		first == PackedInt32Array([1, 2]) and flipped == PackedInt32Array([0, 2]),
		"%s %s" % [first, flipped])
	var pair: Array[Rect2] = [Rect2(0, 0, 20, 10), Rect2(10, 0, 20, 10), Rect2(25, 0, 10, 10)]
	var same: Array[PackedInt32Array] = [PackedInt32Array([0, 1])]
	var was_one: PackedInt32Array = MapLabels.cull(pair, MapLabels.stable_order(same, PackedByteArray([0, 1, 0])))
	var was_none: PackedInt32Array = MapLabels.cull(pair, MapLabels.stable_order(same, PackedByteArray([0, 0, 0])))
	var ranked: Array[PackedInt32Array] = [PackedInt32Array([2]), PackedInt32Array([0, 1])]
	var higher: PackedInt32Array = MapLabels.cull(pair, MapLabels.stable_order(ranked, PackedByteArray([0, 1, 0])))
	TestFixtures.check(res, "stable cull keeps last frame's winner and a higher tier still beats it",
		was_one == PackedInt32Array([1])
		and was_none == PackedInt32Array([0]) and higher == PackedInt32Array([2, 0]), "%s %s %s" % [was_one, was_none, higher])
	var t: Dictionary = MapLabelSet.Tier
	var mix: Array[Rect2] = [Rect2(0, 0, 40, 10), Rect2(90, 0, 40, 10), Rect2(30, 5, 40, 10), Rect2(85, 5, 20, 10),
		Rect2(110, 12, 20, 10), Rect2(50, 5, 15, 10)]
	var mix_tiers: PackedByteArray = PackedByteArray([t.REGION, t.CITY, t.POI, t.POI, t.POI, t.WATER])
	var all: PackedInt32Array = PackedInt32Array([0, 1, 2, 3, 4, 5])
	var mixed: PackedInt32Array = MapLabels.cull(mix, all, mix_tiers)
	TestFixtures.check(res,
		"a POI over a region stays, a POI over a city or a POI drops and a later tier still tests POI rects",
		mixed == PackedInt32Array([0, 1, 2, 4]) and MapLabels.cull(mix, all) == PackedInt32Array([0, 1, 4, 5]), str(mixed))
	var hues: PackedStringArray = PackedStringArray()
	for id: int in range(1, NATIONS + 1):
		var short: String = MapNations.short_name_of(id)
		if not HOVER_COLORS.has(short) or not MapNations.label_color(id).is_equal_approx(Color(String(HOVER_COLORS[short]))):
			hues.append(short)
	var tint: Color = MapConst.SETTLEMENT_TINT
	TestFixtures.check(res, "label_color matches the table and an unknown nation gets the settlement tint", hues.is_empty()
		and MapNations.label_color(0).is_equal_approx(tint) and MapNations.label_color(99).is_equal_approx(tint), str(hues))
	var whites: PackedStringArray = PackedStringArray()
	var cold: PackedStringArray = PackedStringArray()
	for id: int in range(1, NATIONS + 1):
		if MapLabelStyle.outline(id, 1.0) == MapLabelStyle.OUTLINE_WHITE:
			whites.append(MapNations.short_name_of(id))
		if MapLabelStyle.outline(id, 0.0) != MapLabelStyle.OUTLINE_COLOR:
			cold.append(MapNations.short_name_of(id))
	whites.sort()
	var want: PackedStringArray = MapNations.WHITE_OUTLINE.duplicate()
	want.sort()
	TestFixtures.check(res, "outline is white at t 1 only for the six white nations and OUTLINE_COLOR at t 0 for all",
		whites == want
		and want.size() == 6 and cold.is_empty() and MapLabelStyle.outline(0, 1.0) == MapLabelStyle.OUTLINE_COLOR,
		"%s %s" % [whites, cold])

static func _tooltip_layout(res: Dictionary, host: Node) -> void:
	var packed: PackedScene = load(TIP_SCENE) as PackedScene
	var tip: LabelTooltip = packed.instantiate() as LabelTooltip if packed != null else null
	TestFixtures.check(res, "LabelTooltip scene instantiates", tip != null, TIP_SCENE)
	if tip == null:
		return
	host.add_child(tip)
	tip.show_record(_fixture(), 4, "Test Region", "", Rect2(100.0, 100.0, 40.0, 12.0), Rect2(0.0, 0.0, 1280.0, 720.0))
	var opened: bool = tip.visible
	var rows: Node = tip.title_label.get_parent()
	var at: int = tip.title_label.get_index()
	var lead: Label = rows.get_child(at + 1) as Label
	var nation: Label = rows.get_child(at + 3) as Label
	TestFixtures.check(res, "title is the name at size 20 and lead the upper case type at size 10",
		tip.title_label.text == "Old Tower"
		and tip.title_label.get_theme_font_size(&"font_size") == 20 and lead.text == "MONUMENT"
		and lead.get_theme_font_size(&"font_size") == 10, tip.title_label.text + " | " + lead.text)
	TestFixtures.check(res, "region row, nation row '-', placeholder body",
		(rows.get_child(at + 2) as Label).text.contains("Test Region")
		and nation.text.ends_with("-") and tip.body_label.text == PLACEHOLDER, nation.text)
	var through: bool = tip.mouse_filter == Control.MOUSE_FILTER_IGNORE and tip.find_children("*", "Control", true, false).all(
		func(c: Node) -> bool: return (c as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var wide: float = tip.get_combined_minimum_size().x
	var bounds: Rect2 = Rect2(0.0, 84.0, 1280.0, 636.0)
	var corners: PackedStringArray = PackedStringArray()
	for corner: Vector2 in [Vector2(0.0, 84.0), Vector2(1220.0, 84.0), Vector2(0.0, 700.0), Vector2(1220.0, 700.0)]:
		var hot: Rect2 = Rect2(corner, Vector2(60.0, 20.0))
		tip.show_record(_fixture(), 4, "", "", hot, bounds)
		var at_box: Rect2 = Rect2(tip.global_position, tip.get_combined_minimum_size())
		if at_box.intersects(hot) or tip.global_position != tip.global_position.round():
			corners.append(str(corner))
	TestFixtures.check(res, "the tooltip never covers its grown anchor at the four bounds corners and sits on whole px",
		corners.is_empty(),
		str(corners))
	var mid: Rect2 = Rect2(600.0, 360.0, 60.0, 20.0)
	var crowd: Array[Rect2] = [Rect2(664.0, 300.0, 400.0, 400.0)]
	tip.show_record(_fixture(), 3, "", "", mid, bounds, crowd)
	var box: Rect2 = Rect2(tip.global_position, tip.get_combined_minimum_size())
	TestFixtures.check(res, "place_clear leaves the right side when a label crowd sits there", tip.side != &"right"
		and not box.intersects(crowd[0]) and not box.intersects(mid), "%s %s" % [tip.side, box])
	tip.hide_tip()
	TestFixtures.check(res, "tooltip is 240 wide, no button, ignores the mouse, shown by show_record, hidden by hide_tip",
		absf(wide - 240.0) <= 0.5 and tip.find_children("*", "BaseButton", true, false).is_empty() and through
		and opened and not tip.visible, "wide %s opened %s hidden %s" % [wide, opened, not tip.visible])
	tip.queue_free()

static func _tooltip_first_measure(res: Dictionary, host: Node) -> void:
	var packed: PackedScene = load(TIP_SCENE) as PackedScene
	if packed == null:
		TestFixtures.skip(res, "first measure of the tooltip", "no " + TIP_SCENE)
		return
	var tip: LabelTooltip = packed.instantiate() as LabelTooltip
	host.add_child(tip)
	tip.show_record(_fixture(), 4, "Test Region", "", Rect2(100.0, 100.0, 40.0, 12.0), Rect2(0.0, 0.0, 1280.0, 720.0))
	var first: Vector2 = tip.get_combined_minimum_size()
	var at: Vector2 = tip.global_position
	await host.get_tree().process_frame
	var later: Vector2 = tip.get_combined_minimum_size()
	TestFixtures.check(res,
		"the first measure after show_record is under 160 tall and matches the size and place one frame later",
		first.y < 160.0 and first == later and at == tip.global_position, "%s then %s, %s then %s" % [first, later, at,
		tip.global_position])
	tip.queue_free()

static func _fonts_and_keys(res: Dictionary) -> void:
	var sites: MapSettlements = MapSettlements.load_default()
	TestFixtures.check(res, "guild_home_key is &\"kahfald\" at index 32 in MapSettlements",
		GameState.guild_home_key == &"kahfald"
		and sites != null and sites.index_of_key(&"kahfald") == 32, String(GameState.guild_home_key) if sites else "no sites")

	var fx: MapLabelSet = _fixture()
	var title: Label = Label.new()
	var lead: Label = Label.new()
	MapLabelStyle.apply(title, fx, 0, 0.0)
	MapLabelStyle.apply_lead(lead, fx, 0, 0.0)
	TestFixtures.check(res, "nation title uses SILK_BOLD and its lead uses SILK",
		title.get_theme_font(&"font") == GuiStyle.SILK_BOLD
		and lead.get_theme_font(&"font") == GuiStyle.SILK)
	var bad: PackedStringArray = PackedStringArray()
	for i: int in [1, 2, 3]:
		var base: int = MapLabelStyle.font_size(MapLabelSet.Tier.REGION, fx.categories[i], false)
		var hot: int = MapLabelStyle.font_size(MapLabelSet.Tier.REGION, fx.categories[i], true)
		MapLabelStyle.apply(title, fx, i, 0.5)
		if hot != base + 4 or title.get_theme_font_size(&"font_size") != roundi(lerpf(base, hot, 0.5)):
			bad.append("%s %d %d" % [fx.categories[i], base, hot])
	TestFixtures.check(res, "region font is 4 larger hovered and t 0.5 gives the rounded midpoint", bad.is_empty(),
		str(bad))
	title.free()
	lead.free()

static func _send(host: Node, ev: InputEventMouse, p: Vector2) -> void:
	ev.position = p
	ev.global_position = p
	host.get_viewport().push_input(ev, true)

#Motion goes twice because gui hover lags one event.
static func _move(host: Node, p: Vector2) -> void:
	for _i: int in 2:
		_send(host, InputEventMouseMotion.new(), p)

static func _press(host: Node, p: Vector2, index: MouseButton, pressed: bool = true) -> void:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = index
	ev.pressed = pressed
	_send(host, ev, p)

static func _label_for(labels: MapLabels, data: MapLabelSet, i: int) -> Label:
	for n: Node in labels.get_node(POOL_PATH).get_children():
		if n is Label and (n as Label).visible and (n as Label).text.to_upper() == data.texts[i].to_upper():
			return n as Label
	return null

static func _label_y(labels: MapLabels, data: MapLabelSet, i: int) -> float:
	var lbl: Label = _label_for(labels, data, i)
	return lbl.global_position.y if lbl != null else INF

static func _overlay_cases(res: Dictionary, host: Node, data: MapLabelSet) -> void:
	var cap: int = -1
	for i: int in data.of_tier(MapLabelSet.Tier.CAPITAL) if data != null else PackedInt32Array():
		cap = i if cap < 0 and data.nations[i] > 0 else cap
	if cap < 0 or not MapData.has_bake() or not ResourceLoader.exists(LABELS_SCENE):
		TestFixtures.skip(res, "label refresh, lift, hover and overlay checks", "needs labels.tres, the terrain bake and the MapLabels scene")
		return
	var probe: Probe = Probe.new()
	host.add_child(probe)
	var view: MapView = MapTestFixtures.make_view(host)
	var labels: MapLabels = (load(LABELS_SCENE) as PackedScene).instantiate() as MapLabels
	labels.map_view_path = NodePath("../" + String(view.name))
	host.add_child(labels)
	var clicks := TestFixtures.count_signal(view.clicked)
	await host.get_tree().process_frame
	for _i: int in 4: view.camera().zoom_step(1)
	view.camera().set_target(Vector2(data.pos[cap].x, data.pos[cap].z))
	view.camera().settle()
	labels.refresh()
	await host.get_tree().process_frame
	var t0: int = Time.get_ticks_usec()
	for _k: int in 100: labels.refresh()
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var seen: PackedInt32Array = labels.visible_records()
	TestFixtures.check(res, "100 refresh calls run under 128 ms and keep the capital within POOL_SIZE",
		ms < 128.0 and seen.has(cap)
		and seen.size() <= MapLabels.POOL_SIZE, "%.1f ms, %d visible" % [ms, seen.size()])
	var y0: float = _label_y(labels, data, cap)
	MapGroupState.set_channel(MapGroupState.Kind.NATION, data.nations[cap], MapGroupState.CH_LIFT, 1.0)
	labels.refresh()
	TestFixtures.check(res, "a label rises with its nation lift", _label_y(labels, data, cap) < y0 - 0.5,
		"flat y %.1f" % y0)
	MapGroupState.set_channel(MapGroupState.Kind.NATION, data.nations[cap], MapGroupState.CH_LIFT, 0.0)
	labels.refresh()
	var tip: LabelTooltip = labels.get_node_or_null("Tooltip") as LabelTooltip
	var lbl: Label = _label_for(labels, data, cap)
	if lbl == null or tip == null:
		TestFixtures.check(res, "hover, press and wheel checks need a pooled capital label and a Tooltip child", false)
	else:
		var hit: Vector2 = lbl.get_global_rect().get_center()
		var away: Vector2 = view.get_global_rect().position + Vector2(2.0, 2.0)
		_move(host, hit)
		var shown: bool = labels.hovered_record() == cap and tip.visible
		_move(host, away)
		TestFixtures.check(res, "hover opens the tooltip and hover exit hides it",
			shown and not tip.visible and labels.hovered_record() == -1)
		var leaked: PackedStringArray = _leak_check(host, labels, view, hit, away,
			func() -> bool: return labels.hovered_record() != -1,
			func() -> bool: return labels.hovered_record() == -1 and not tip.visible)
		TestFixtures.check(res, "a hover is dropped when locked or a menu opens", leaked.is_empty(),
			"leaked: " + str(leaked))
		_move(host, hit)
		probe.seen.clear()
		_press(host, hit, MOUSE_BUTTON_LEFT)
		var on_label: bool = probe.saw(MOUSE_BUTTON_LEFT)
		_press(host, hit, MOUSE_BUTTON_LEFT, false)
		_move(host, away)
		probe.seen.clear()
		_press(host, away, MOUSE_BUTTON_LEFT)
		var off_label: bool = probe.saw(MOUSE_BUTTON_LEFT)
		_press(host, away, MOUSE_BUTTON_LEFT, false)
		TestFixtures.check(res, "a press on a label is handled and a press off labels is not",
			not on_label and off_label and clicks.count == 0,
			"on %s off %s clicks %d" % [on_label, off_label, clicks.count])
		probe.seen.clear()
		_press(host, hit, MOUSE_BUTTON_WHEEL_UP)
		_press(host, hit, MOUSE_BUTTON_WHEEL_DOWN)
		TestFixtures.check(res, "wheel passes through a label",
			probe.saw(MOUSE_BUTTON_WHEEL_UP) and probe.saw(MOUSE_BUTTON_WHEEL_DOWN))
		_pin_cases(res, host, labels, tip, cap, hit, away)
	_slot_case(res, labels)
	_tier_cases(res, labels, view, data)
	_station_cases(res, labels, view, data)
	_chip_cases(res, labels, view, data, cap)
	_stack_cases(res, labels)
	await _record_hover_cases(res, host, labels, view, data, cap)
	await _snap_case(res, host, labels, view)
	await _ease_out_case(res, host, labels, view, data)
	labels.queue_free()
	view.queue_free()
	probe.queue_free()

static func _pin_cases(res: Dictionary, host: Node, labels: MapLabels, tip: LabelTooltip, cap: int, hit: Vector2,
		away: Vector2) -> void:
	_move(host, hit)
	_press(host, hit, MOUSE_BUTTON_LEFT)
	_press(host, hit, MOUSE_BUTTON_LEFT, false)
	var pinned: bool = labels.pinned_record() == cap and tip.visible
	_move(host, tip.get_global_rect().get_center())
	var held: bool = labels.pinned_record() == cap and tip.visible
	_move(host, away)
	TestFixtures.check(res, "a click pins the tooltip, the box holds it and leaving the box closes it", pinned and held
		and not tip.visible and labels.pinned_record() == -1, "pinned %s held %s open %s" % [pinned, held, tip.visible])
	_move(host, hit)
	_press(host, hit, MOUSE_BUTTON_LEFT)
	_press(host, hit, MOUSE_BUTTON_LEFT, false)
	_press_escape(host)
	TestFixtures.check(res, "Escape closes a pinned tooltip", not tip.visible and labels.pinned_record() == -1
		and labels.hovered_record() == -1)
	_move(host, away)

static func _press_escape(host: Node) -> void:
	var esc: InputEventKey = InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	host.get_viewport().push_input(esc, true)

#Hovers at, then locks the map and opens a menu in turn; lists each mode that was never hovered or left a hover behind.
static func _leak_check(host: Node, labels: MapLabels, view: MapView, at: Vector2, away: Vector2, hovered: Callable,
		cleared: Callable) -> PackedStringArray:
	var leaked: PackedStringArray = PackedStringArray()
	for mode: String in ["lock", "menu"]:
		_move(host, at)
		var held: bool = hovered.call()
		if mode == "lock": view.set_locked(true)
		else: view.set_menu_open(true)
		labels.refresh()
		if not held or not cleared.call():
			leaked.append(mode + ("" if held else " never hovered"))
		view.set_locked(false)
		view.set_menu_open(false)
		_move(host, away)
	return leaked

static func _slot_case(res: Dictionary, labels: MapLabels) -> void:
	var shown: PackedInt32Array = labels.visible_records()
	var before: Array[int] = []
	for i: int in shown: before.append(labels.slot_of(i))
	var flipped: PackedInt32Array = shown.duplicate()
	flipped.reverse()
	labels._visible = flipped
	labels._fill_pool()
	var kept: bool = shown.size() > 1
	for k: int in shown.size(): kept = kept and labels.slot_of(shown[k]) == before[k] and before[k] >= 0
	TestFixtures.check(res, "a record keeps its pool slot when the shown order reverses", kept, "%d shown" % shown.size())
	labels.refresh()

#Centres the camera on one record of each tier at zoom 1.0 and 2.0; it must pass the screen test and show unless a
#shown label's text rect covers its own.
static func _tier_cases(res: Dictionary, labels: MapLabels, view: MapView, data: MapLabelSet) -> void:
	var bad: PackedStringArray = PackedStringArray()
	var cam: MapCamera = view.camera()
	for dir: int in [-1, 1]:
		for _i: int in 4: cam.zoom_step(dir)
		for t: int in MapLabelSet.Tier.size():
			var rec: int = -1
			for i: int in data.of_tier(t):
				var at: Vector2 = Vector2(data.pos[i].x, data.pos[i].z)
				rec = i if rec < 0 and MapCamera.clamp_img(at).is_equal_approx(at) else rec
			if rec < 0:
				continue
			cam.set_target(Vector2(data.pos[rec].x, data.pos[rec].z))
			cam.settle()
			labels.refresh()
			var shown: PackedInt32Array = labels.visible_records()
			var covered: bool = _covered(labels, data, shown, rec)
			if not labels.candidate_records().has(rec) or not (shown.has(rec) or covered):
				bad.append("tier %d rec %d zoom %s" % [t, rec, cam.zoom()])
	TestFixtures.check(res, "every tier shows at zoom 1.0 and 2.0", bad.is_empty(), str(bad))
	var y_ok: bool = true
	var vp: Vector2 = cam.get_viewport().get_visible_rect().size
	for i: int in labels.candidate_records():
		var p: Vector3 = data.pos[i]
		var world: Vector3 = MapSpace.img_to_world(Vector2(p.x, p.z), MapSpace.level_to_y(int(p.y)))
		y_ok = y_ok and MapLabels.in_ndc(cam.unproject_position(world), vp)
	TestFixtures.check(res, "no candidate lies above or below the screen band", y_ok
		and labels.visible_records().size() <= MapLabels.POOL_SIZE)

#A shown text rect over rec's own; a POI record counts only POI, capital and city rects, as the cull does.
static func _covered(labels: MapLabels, data: MapLabelSet, shown: PackedInt32Array, rec: int) -> bool:
	var poi: bool = data.tiers[rec] == MapLabelSet.Tier.POI
	for v: int in shown:
		var t: int = data.tiers[v]
		var counts: bool = not poi or t == MapLabelSet.Tier.POI or t == MapLabelSet.Tier.CAPITAL or t == MapLabelSet.Tier.CITY
		if v != rec and counts and labels.text_rect(v).intersects(labels.text_rect(rec)):
			return true
	return false

#Every station and junction record, centred at ZOOM_MIN and ZOOM_MAX, shows unless a POI or settlement text rect covers it.
static func _station_cases(res: Dictionary, labels: MapLabels, view: MapView, data: MapLabelSet) -> void:
	var cam: MapCamera = view.camera()
	var recs: PackedInt32Array = PackedInt32Array()
	for i: int in data.of_tier(MapLabelSet.Tier.POI):
		if data.texts[i].ends_with(" Station") or data.texts[i].ends_with(" Junction"):
			recs.append(i)
	for dir: int in [-1, 1]:
		for _i: int in 4: cam.zoom_step(dir)
		var bad: PackedStringArray = PackedStringArray()
		var shown_n: int = 0
		var covered: PackedStringArray = PackedStringArray()
		for rec: int in recs:
			cam.set_target(Vector2(data.pos[rec].x, data.pos[rec].z))
			cam.settle()
			labels.refresh()
			var shown: PackedInt32Array = labels.visible_records()
			shown_n += 1 if shown.has(rec) else 0
			if not shown.has(rec):
				covered.append(data.texts[rec])
			if not labels.candidate_records().has(rec) or not (shown.has(rec) or _covered(labels, data, shown, rec)):
				bad.append(data.texts[rec])
		TestFixtures.check(res, "all 15 station labels show at zoom %s unless a POI or settlement covers them" % cam.zoom(),
			recs.size() == 15
			and bad.is_empty(), "%d records, %d shown, hidden: %s, covered: %s" % [recs.size(), shown_n, bad, covered])

#Text positions stay fractional while the camera glides or a drag is held, and snap to whole px on their own once it settles.
static func _snap_case(res: Dictionary, host: Node, labels: MapLabels, view: MapView) -> void:
	var cam: MapCamera = view.camera()
	cam.set_target(MapConst.PLAY_RECT.get_center())
	cam.settle()
	cam.fly_to(cam.target() + Vector2(301.3, 157.7))
	cam.step(0.05)
	labels.refresh()
	var moving: bool = not cam.is_settled()
	var fractional: bool = _fractional(labels)
	cam.settle()
	await _settle_frames(host, cam)
	var whole: bool = _whole(labels)
	TestFixtures.check(res,
		"label positions are fractional while the camera glides and snap without a manual refresh once it settles",
		moving and fractional and whole, "moving %s fractional %s whole %s" % [moving, fractional, whole])
	var input: MapCameraInput = view.get_node("Input") as MapCameraInput
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MapCameraInput.DRAG_BUTTON
	press.pressed = true
	press.position = Vector2(MapConst.RENDER_SIZE) * 0.5
	input.handle(press)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(10.3, 4.7)
	motion.position = press.position + motion.relative
	input.handle(motion)
	cam.settle()
	#Holds still past FLING_WINDOW so the stroke sample ages out and the release starts no fling.
	var t0: int = Time.get_ticks_msec()
	for n: int in 600:
		if n >= 6 and Time.get_ticks_msec() - t0 >= 300:
			break
		await host.get_tree().process_frame
	var held: bool = not cam.is_settled() and not view.gate().is_held(MapCamera.TOKEN)
	fractional = _fractional(labels)
	press.pressed = false
	press.position = motion.position
	input.handle(press)
	await _settle_frames(host, cam)
	whole = _whole(labels)
	TestFixtures.check(res,
		"a held drag keeps labels fractional without the gate token; they snap on their own after release", held
		and fractional and whole, "held %s fractional %s whole %s" % [held, fractional, whole])

static func _fractional(labels: MapLabels) -> bool:
	for i: int in labels.visible_records():
		if labels.text_rect(i).position != labels.text_rect(i).position.round():
			return true
	return false

static func _whole(labels: MapLabels) -> bool:
	var whole: bool = not labels.visible_records().is_empty()
	for i: int in labels.visible_records():
		whole = whole and labels.text_rect(i).position == labels.text_rect(i).position.round()
	for n: Node in labels.get_node(POOL_PATH).get_children():
		var l: Label = n as Label
		whole = whole and (l == null or not l.visible or l.position == l.position.round())
	return whole

#Waits out any fling or height ease (120 frame cap), then a few frames so the gate render and the queued refresh both land.
static func _settle_frames(host: Node, cam: MapCamera) -> void:
	for _i: int in 120:
		if cam.is_settled():
			break
		await host.get_tree().process_frame
	for _i: int in 6:
		await host.get_tree().process_frame

#Records: 0 capital, 1 city, 2 monument POI, 3 volcano, 4 station, 5 bay (water tier), 6 nation with a lead line.
static func _pin_fixture() -> MapLabelSet:
	var out: MapLabelSet = MapLabelSet.new()
	var t: Dictionary = MapLabelSet.Tier
	var kathaya: int = 1
	for id: int in range(1, NATIONS + 1):
		kathaya = id if MapNations.short_name_of(id) == "Kathaya" else kathaya
	out.texts = PackedStringArray(["Capital", "City", "Old Tower", "Fire Hill", "North Station", "Test Bay", "Kathaya"])
	out.leads = PackedStringArray(["", "", "", "", "", "", "Empire of"])
	out.tiers = PackedByteArray([t.CAPITAL, t.CITY, t.POI, t.POI, t.POI, t.WATER, t.NATION])
	out.nations = PackedByteArray([kathaya, kathaya, kathaya, kathaya, kathaya, 0, kathaya])
	out.categories = PackedStringArray(["capital", "city", "poi", "poi", "poi", "bay", ""])
	out.types = PackedStringArray(["", "", "monument", "volcano", "station", "", ""])
	out.bodies = PackedStringArray([PLACEHOLDER, PLACEHOLDER, PLACEHOLDER, PLACEHOLDER, PLACEHOLDER, PLACEHOLDER, PLACEHOLDER])
	return out

static func _chip_of(label: Label) -> StyleBoxFlat:
	return label.get_theme_stylebox(&"normal") as StyleBoxFlat if label.has_theme_stylebox_override(&"normal") else null

static func _chip_style(res: Dictionary, host: Node) -> void:
	var fx: MapLabelSet = _pin_fixture()
	var label: Label = Label.new()
	host.add_child(label)
	var box: StyleBoxFlat = MapLabelStyle.new_chip()
	var missing: PackedStringArray = PackedStringArray()
	for i: int in 5:
		MapLabelStyle.apply(label, fx, i, 0.0, box)
		var chip: StyleBoxFlat = _chip_of(label)
		if chip != box or chip.bg_color != MapLabelStyle.CHIP or chip.border_width_left != 2 or chip.content_margin_left != 4.0:
			missing.append(fx.texts[i])
	var bare: PackedStringArray = PackedStringArray()
	var others: Array = [[_fixture(), 0, "nation"], [_fixture(), 1, "region"], [fx, 5, "water"]]
	for c: Array in others:
		MapLabelStyle.apply(label, fx, 2, 0.0, box)
		MapLabelStyle.apply(label, c[0], c[1], 0.0)
		if _chip_of(label) != null:
			bare.append(c[2])
	MapLabelStyle.apply(label, fx, 2, 0.0, box)
	MapLabelStyle.apply_lead(label, fx, 6, 0.0)
	var lead_bare: bool = _chip_of(label) == null
	TestFixtures.check(res,
		"capital, city and POI labels carry the chip box; a slot reused for nation, region or water drops it",
		missing.is_empty() and bare.is_empty(), "%s %s" % [missing, bare])
	TestFixtures.check(res, "a slot reused from a POI to a nation lead line loses the chip", lead_bare)
	MapLabelStyle.apply(label, fx, 2, 0.0, box)
	var with_chip: Vector2 = label.get_minimum_size()
	label.remove_theme_stylebox_override(&"normal")
	var text_only: Vector2 = label.get_minimum_size()
	TestFixtures.check(res, "the chip adds 8 px width and 6 px height to the measured text",
		with_chip - text_only == Vector2(8.0, 6.0),
		"%s vs %s" % [with_chip, text_only])
	var wrong: PackedStringArray = PackedStringArray()
	var want: Array[Color] = [MapLabelStyle.ICON_COLOR["capital"], MapLabelStyle.ICON_COLOR["city"], MapLabelStyle.ICON_COLOR["poi"],
		MapLabelStyle.ICON_COLOR["volcano"], MapLabelStyle.ICON_COLOR["poi"]]
	for i: int in 5:
		MapLabelStyle.apply(label, fx, i, 0.0, box)
		var rest: Color = box.border_color
		MapLabelStyle.apply(label, fx, i, 1.0, box)
		if not rest.is_equal_approx(want[i]) or not box.border_color.is_equal_approx(MapLabelStyle.ORANGE):
			wrong.append("%s %s %s" % [fx.texts[i], rest.to_html(), box.border_color.to_html()])
	TestFixtures.check(res, "chip border is the type colour at rest (volcano its own) and ORANGE at t 1", wrong.is_empty(),
		str(wrong))
	label.free()

static func _hover_flat_text(res: Dictionary) -> void:
	var fx: MapLabelSet = _pin_fixture()
	var regions: MapLabelSet = _fixture()
	var label: Label = Label.new()
	var bad: PackedStringArray = PackedStringArray()
	var shadow: PackedStringArray = PackedStringArray()
	var cases: Array = [[fx, 0], [fx, 1], [fx, 2], [fx, 3], [fx, 4], [fx, 5], [regions, 1], [regions, 2], [regions, 3]]
	for c: Array in cases:
		var set: MapLabelSet = c[0]
		var i: int = c[1]
		MapLabelStyle.apply(label, set, i, 0.0)
		var cold: Color = label.get_theme_color(&"font_color")
		var cold_edge: Color = label.get_theme_color(&"font_outline_color")
		MapLabelStyle.apply(label, set, i, 1.0)
		var white: bool = not MapLabelStyle.is_pinned(set.tiers[i]) or cold == Color.WHITE
		var hot_edge: Color = label.get_theme_color(&"font_outline_color")
		if cold != label.get_theme_color(&"font_color") or not white or cold_edge != MapLabelStyle.OUTLINE_COLOR \
				or hot_edge != MapLabelStyle.OUTLINE_COLOR:
			bad.append(set.texts[i])
		if label.has_theme_color_override(&"font_shadow_color") or label.has_theme_constant_override(&"shadow_offset_x") \
				or label.has_theme_constant_override(&"shadow_offset_y") or label.get_theme_constant(&"shadow_outline_size") != 0:
			shadow.append(set.texts[i])
	var hue: Color = MapNations.label_color(fx.nations[6])
	MapLabelStyle.apply(label, fx, 6, 1.0)
	if not label.get_theme_color(&"font_color").is_equal_approx(hue) or label.get_theme_font_size(&"font_size") \
			!= MapConst.LABEL_TITLE + MapConst.LABEL_TITLE_HOVER_ADD:
		bad.append("title hot")
	if label.get_theme_color(&"font_outline_color") != MapLabelStyle.OUTLINE_WHITE:
		bad.append("title outline")
	MapLabelStyle.apply(label, fx, 6, 0.5)
	if not label.get_theme_color(&"font_color").is_equal_approx(MapLabelStyle.LAND_COLOR.lerp(hue, 0.5)):
		bad.append("title half")
	MapLabelStyle.apply(label, fx, 6, 0.0)
	if label.get_theme_color(&"font_color") != MapLabelStyle.LAND_COLOR \
			or label.get_theme_font_size(&"font_size") != MapConst.LABEL_TITLE \
			or label.get_theme_color(&"font_outline_color") != MapLabelStyle.OUTLINE_COLOR:
		bad.append("title rest")
	MapLabelStyle.apply_lead(label, fx, 6, 1.0)
	if not label.get_theme_color(&"font_color").is_equal_approx(hue) or label.get_theme_font_size(&"font_size") \
			!= MapConst.LABEL_LEAD + MapConst.LABEL_LEAD_HOVER_ADD:
		bad.append("lead hot")
	if label.get_theme_color(&"font_outline_color") != MapLabelStyle.OUTLINE_WHITE:
		bad.append("lead outline")
	MapLabelStyle.apply_lead(label, fx, 6, 0.5)
	if not label.get_theme_color(&"font_color").is_equal_approx(MapLabelStyle.LEAD_COLOR.lerp(hue, 0.5)):
		bad.append("lead half")
	MapLabelStyle.apply(label, regions, 0, 1.0)
	if label.get_theme_color(&"font_outline_color") != MapLabelStyle.OUTLINE_COLOR:
		bad.append("dark nation outline")
	MapLabelStyle.apply(label, fx, 2, 1.0)
	var poi_hot: int = label.get_theme_font_size(&"font_size")
	MapLabelStyle.apply(label, regions, 2, 1.0)
	var region_hot: int = label.get_theme_font_size(&"font_size")
	var region_base: int = MapLabelStyle.font_size(MapLabelSet.Tier.REGION, "wood", false)
	TestFixtures.check(res,
		"hover keeps pin and region colour and dark outline; a nation title and lead ease to its colour and grow",
		bad.is_empty() and poi_hot == MapConst.LABEL_POI_HOVER and region_hot == region_base + 4,
		"%s poi %d region %d" % [bad, poi_hot, region_hot])
	TestFixtures.check(res, "no drop shadow override after apply and the shadow outline size is 0", shadow.is_empty(),
		str(shadow))
	label.free()

#Overlay chip checks on the shown pins around the capital: rects, seam, hit strip, fade, and the text viewport.
static func _chip_cases(res: Dictionary, labels: MapLabels, view: MapView, data: MapLabelSet, cap: int) -> void:
	var cam: MapCamera = view.camera()
	cam.set_target(Vector2(data.pos[cap].x, data.pos[cap].z))
	cam.settle()
	labels.refresh()
	var pins: PackedInt32Array = PackedInt32Array()
	for i: int in labels.visible_records():
		if MapLabelStyle.is_pinned(data.tiers[i]) and labels.slot_of(i) >= 0:
			pins.append(i)
	var poi_chip: bool = false
	var off_rect: PackedStringArray = PackedStringArray()
	var seam: PackedStringArray = PackedStringArray()
	var dead: PackedStringArray = PackedStringArray()
	for i: int in pins:
		var lbl: Label = labels._pool[labels.slot_of(i)]
		var r: Rect2 = labels.text_rect(i)
		poi_chip = poi_chip or (data.tiers[i] == MapLabelSet.Tier.POI and _chip_of(lbl) != null)
		if _chip_of(lbl) == null or not r.is_equal_approx(lbl.get_rect()):
			off_rect.append(data.texts[i])
		if r.position.x != MapLabels.badge_rect(labels._anchors[i]).end.x + 2.0:
			seam.append(data.texts[i])
		var p: Vector2 = Vector2(r.end.x - 2.0, r.get_center().y)
		var owners: int = 0
		for k: int in labels.visible_records():
			owners += 1 if labels._rects[k].has_point(p) else 0
		if owners == 1 and labels._hit(p) != i:
			dead.append(data.texts[i])
	TestFixtures.check(res, "every shown pin's text rect is its pooled Label rect with the chip box", not pins.is_empty()
		and off_rect.is_empty(), "%d pins, off %s" % [pins.size(), off_rect])
	TestFixtures.check(res, "a pinned chip starts at the badge ink edge, 2 px right of the badge",
		not pins.is_empty() and seam.is_empty(),
		str(seam))
	TestFixtures.check(res, "a point 2 px inside a resting chip's right edge hovers its record", dead.is_empty(), str(dead))
	var pois: int = 0
	for i: int in pins:
		pois += 1 if data.tiers[i] == MapLabelSet.Tier.POI else 0
	TestFixtures.check(res, "a shown POI carries the chip", poi_chip or pois == 0,
		"%d POI among %d pins" % [pois, pins.size()])
	var a_fade: float = -1.0
	var was_faded: bool = false
	if not pins.is_empty():
		var r0: Rect2 = labels.text_rect(pins[0])
		labels.set_cover(Rect2(labels.global_position + r0.position, r0.size))
		was_faded = labels.faded(pins[0])
		a_fade = labels._pool[labels.slot_of(pins[0])].modulate.a
		labels.set_cover(Rect2())
	TestFixtures.check(res, "a faded pin's Label, chip included, drops to FADE alpha", was_faded
		and is_equal_approx(a_fade, MapLabels.FADE), "alpha %s" % a_fade)
	var text: SubViewportContainer = labels.get_node_or_null("Text") as SubViewportContainer
	var vp: SubViewport = labels.get_node_or_null("Text/Viewport") as SubViewport
	var pool: Control = labels.get_node_or_null(POOL_PATH) as Control
	var ok: bool = text != null and vp != null and pool != null
	ok = ok and text.mouse_filter == Control.MOUSE_FILTER_IGNORE and text.stretch and text.stretch_shrink == 1
	ok = ok and text.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and vp.transparent_bg and vp.gui_disable_input
	ok = ok and Vector2(vp.size) == pool.size and pool.size == labels.size and pool.get_parent() == vp
	TestFixtures.check(res, "the text viewport ignores the mouse, filters nearest and is the Pool rect in canvas px", ok,
		"%s %s %s" % [vp.size if vp != null else Vector2i.ZERO, pool.size if pool != null else Vector2.ZERO, labels.size])

#Pool stacking follows the shown order, the viewport renders on demand, the ring eases with the chip, the halo is wired.
static func _stack_cases(res: Dictionary, labels: MapLabels) -> void:
	labels.refresh()
	var vis: PackedInt32Array = labels.visible_records()
	var stacked: bool = vis.size() > 1
	var last: int = -1
	for i: int in vis:
		var slot: int = labels.slot_of(i)
		if slot < 0:
			continue
		var at: int = labels._pool[slot].get_index()
		stacked = stacked and at > last
		last = at
	TestFixtures.check(res, "pooled Labels stack in shown order, so the last shown record draws on top like its pin",
		stacked,
		"%d shown" % vis.size())
	var vp: SubViewport = labels.get_node("Text/Viewport") as SubViewport
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	labels.set_cover(Rect2())
	var woke: bool = vp.render_target_update_mode == SubViewport.UPDATE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	labels._fill_pool()
	TestFixtures.check(res, "a fade or a pool fill asks the text viewport for one render; it idles otherwise", woke
		and vp.render_target_update_mode == SubViewport.UPDATE_ONCE)
	var held: int = labels._hover
	var held_t: float = labels._hover_t
	var other: int = vis[0] if not vis.is_empty() else -1
	labels._hover = other
	labels._hover_t = 0.5
	var mid: float = labels._ease_of(other)
	var none: float = labels._ease_of(other + 1)
	labels._hover = held
	labels._hover_t = held_t
	TestFixtures.check(res, "the hovered record eases by the same smoothed t as its chip border; others stay 0",
		mid > 0.0 and mid < 1.0
		and none == 0.0, "%s %s" % [mid, none])
	var mat: ShaderMaterial = (labels.get_node("Text") as SubViewportContainer).material as ShaderMaterial
	TestFixtures.check(res, "the text container carries the one texel ink halo shader", mat != null and mat.shader != null
		and mat.shader.code.contains("ink"))

#While a label is hovered or pinned the map hover follows its record, not the ground under the cursor.
static func _record_hover_cases(res: Dictionary, host: Node, labels: MapLabels, view: MapView, data: MapLabelSet,
		cap: int) -> void:
	var picked: Array = await _badge_pick(res, host, labels, view, data, cap)
	await _repick_and_clear(res, host, labels, view, data, cap, picked[0], picked[1])
	await _nation_text_pick(res, host, labels, view, data, cap)

#The record pick at the capital and the badge point it was taken from.
static func _badge_pick(res: Dictionary, host: Node, labels: MapLabels, view: MapView, data: MapLabelSet, cap: int) -> Array:
	var off: Vector2 = labels.global_position
	var away: Vector2 = view.get_global_rect().position + Vector2(2.0, 2.0)
	_move(host, away)
	var bad: PackedStringArray = []
	var differs: int = 0
	var anchored: bool = true
	var level: int = 0
	for zoom: int in [-4, 4]:
		level += zoom
		for _i: int in absi(zoom): view.camera().zoom_step(signi(zoom))
		await _aim(host, labels, view, data, cap)
		var want_z: Vector3i = _at_record(view, data, cap)
		anchored = anchored and want_z.z != 0
		for p: Vector2 in _pin_points(labels, cap):
			differs += 1 if _ground(view, off + p) != want_z else 0
			_move(host, off + p)
			if labels.hovered_record() != cap or not _holds(view, want_z):
				bad.append("zoom %d %s rec %d hover %s" % [level, p, labels.hovered_record(), view._hover])
		_move(host, away)
	var want: Vector3i = _at_record(view, data, cap)
	_move(host, off + _pin_points(labels, cap)[0])
	var lift: MapLift = view.highlight()._lift()
	lift.step(1.0)
	labels.refresh()
	await host.get_tree().process_frame
	var lifted: float = lift.lift_px(lift.lifted().x, lift.lifted().y)
	for p: Vector2 in _pin_points(labels, cap):
		_move(host, off + p)
		if labels.hovered_record() != cap or not _holds(view, want):
			bad.append("lifted %s rec %d hover %s" % [p, labels.hovered_record(), view._hover])
	_move(host, away)
	var badge: Vector2 = off + _pin_points(labels, cap)[0]
	TestFixtures.check(res,
		"capital badge, text and chip edge keep the record pick at two zooms and with the nation lifted",
		anchored and lifted > 1.0 and bad.is_empty(), "%d of 6 points over other ground, lift %.1f, %s" % [differs, lifted, bad])
	_move(host, away)
	TestFixtures.check(res, "leaving the label returns the map hover to the ground pick", labels.hovered_record() == -1
		and _holds(view, _ground(view, away)), "hover %s ground %s" % [view._hover, _ground(view, away)])
	return [want, badge]

static func _repick_and_clear(res: Dictionary, host: Node, labels: MapLabels, view: MapView, data: MapLabelSet, cap: int,
		want: Vector3i, badge: Vector2) -> void:
	var away: Vector2 = view.get_global_rect().position + Vector2(2.0, 2.0)
	var found: Array = await _discriminating(host, labels, view, data, cap, want)
	var probe: Vector2 = found[0]
	var tried: String = "none over other ground"
	if probe.x >= 0.0:
		tried = "probe over %s" % _ground(view, probe)
	else:
		probe = badge
	_move(host, probe)
	_press(host, probe, MOUSE_BUTTON_LEFT)
	_press(host, probe, MOUSE_BUTTON_LEFT, false)
	var pinned: bool = labels.pinned_record() == cap and _holds(view, want)
	_press_escape(host)
	var after_esc: Vector3i = view._pick(view.get_local_mouse_position())
	var esc_ok: bool = pinned and labels.hovered_record() == -1 and _holds(view, after_esc) and after_esc != want
	_move(host, probe)
	var far: int = cap
	for i: int in data.count():
		var d: float = Vector2(data.pos[i].x - data.pos[cap].x, data.pos[i].z - data.pos[cap].z).length()
		far = i if d > Vector2(data.pos[far].x - data.pos[cap].x, data.pos[far].z - data.pos[cap].z).length() else far
	var held: bool = labels.hovered_record() == cap
	view.camera().set_target(Vector2(data.pos[far].x, data.pos[far].z))
	view.camera().settle()
	labels.refresh()
	var after_cull: Vector3i = view._pick(view.get_local_mouse_position())
	var cull_ok: bool = held and labels.hovered_record() == -1 and _holds(view, after_cull) and after_cull != want
	TestFixtures.check(res, "Escape on a pin and a cull while hovered repick the ground without mouse motion",
		esc_ok and cull_ok,
		"esc %s (pinned %s) cull %s (held %s) hover %s, %s" % [esc_ok, pinned, cull_ok, held, view._hover, tried])
	for _i: int in int(found[1]): view.camera().zoom_step(1)
	await _aim(host, labels, view, data, cap)
	var cleared: Callable = func() -> bool:
		return labels.hovered_record() == -1 and view._hover == Vector3i.ZERO and view.highlight().hovered() == Vector2i.ZERO
	var leaked: PackedStringArray = _leak_check(host, labels, view, badge, away,
		func() -> bool: return labels.hovered_record() == cap and _holds(view, want), cleared)
	TestFixtures.check(res, "a lock or menu clears both the label hover and the map hover", leaked.is_empty(),
		"leaked: " + str(leaked))

static func _nation_text_pick(res: Dictionary, host: Node, labels: MapLabels, view: MapView, data: MapLabelSet, cap: int) -> void:
	var off: Vector2 = labels.global_position
	var away: Vector2 = view.get_global_rect().position + Vector2(2.0, 2.0)
	var counts: PackedInt32Array = [0, 0, 0]
	var wrong: Array[PackedStringArray] = [PackedStringArray(), PackedStringArray(), PackedStringArray()]
	for i: int in data.of_tier(MapLabelSet.Tier.NATION):
		if data.nations[i] <= 0:
			continue
		await _aim(host, labels, view, data, i)
		if not labels.visible_records().has(i):
			continue
		var r: Rect2 = labels.text_rect(i)
		var nw: Vector3i = Vector3i(MapGroupState.Kind.NATION, data.nations[i], 1)
		for gy: int in 3:
			for gx: int in 7:
				var p: Vector2 = off + r.position + r.size * Vector2((gx + 0.5) / 7.0, (gy + 0.5) / 3.0)
				var ground: Vector3i = _ground(view, p)
				_move(host, p)
				if labels.hovered_record() != i:
					continue
				var k: int = 0 if ground.x != MapGroupState.Kind.NATION and ground.y != 0 else (1 if ground.z == 0
					or ground.y == 0 else 2)
				counts[k] += 1
				if not _holds(view, nw):
					wrong[k].append("%s ground %s hover %s" % [data.texts[i], ground, view._hover])
	_move(host, away)
	await _aim(host, labels, view, data, cap)
	var why: String = "settlement %d water or off map %d own nation %d, wrong %d %d %d, first %s" % [counts[0], counts[1],
		counts[2], wrong[0].size(), wrong[1].size(), wrong[2].size(), (wrong[0] + wrong[1] + wrong[2]).slice(0, 3)]
	if counts[0] == 0:
		TestFixtures.skip(res, "nation text over a settlement keeps (NATION, n)", "no sampled point in view; " + why)
	else:
		TestFixtures.check(res, "nation text over a settlement keeps (NATION, n)", wrong[0].is_empty(), why)
	if counts[1] == 0:
		TestFixtures.skip(res, "nation text over water or off the map keeps on_map and id n", "no sampled point in view; " + why)
	else:
		TestFixtures.check(res, "nation text over water or off the map keeps on_map and id n",
			wrong[1].is_empty() and wrong[2].is_empty(),
			why)

#Badge centre, text centre and chip right edge of a pinned record, in MapLabels px.
static func _pin_points(labels: MapLabels, i: int) -> Array[Vector2]:
	var tr: Rect2 = labels.text_rect(i)
	var b: Rect2 = MapLabels.badge_rect(labels.anchor_of(i))
	return [b.position + Vector2.ONE * MapLabels.BADGE * 0.5, tr.get_center(), Vector2(tr.end.x - 1.0, tr.get_center().y)]

static func _aim(host: Node, labels: MapLabels, view: MapView, data: MapLabelSet, i: int) -> void:
	view.camera().set_target(Vector2(data.pos[i].x, data.pos[i].z))
	view.camera().settle()
	labels.refresh()
	await host.get_tree().process_frame

#The hover a record owns: the image px of its position, whatever the camera or the nation lift does.
static func _at_record(view: MapView, data: MapLabelSet, i: int) -> Vector3i:
	return view._vec_of(view._picker.pick_img(Vector2(data.pos[i].x, data.pos[i].z)))

#[global point over the record whose ground pick differs from want or (-1, -1), zoom-out steps taken].
static func _discriminating(host: Node, labels: MapLabels, view: MapView, data: MapLabelSet, i: int, want: Vector3i) -> Array:
	var found: Vector2 = Vector2(-1.0, -1.0)
	var steps: int = 0
	while steps <= 4 and found.x < 0.0:
		await _aim(host, labels, view, data, i)
		for p: Vector2 in _pin_points(labels, i):
			if found.x < 0.0 and _ground(view, labels.global_position + p) != want:
				found = labels.global_position + p
		if found.x < 0.0:
			view.camera().zoom_step(-1)
			steps += 1
	return [found, steps]

static func _ground(view: MapView, global_p: Vector2) -> Vector3i:
	return view._pick(global_p - view.global_position)

static func _holds(view: MapView, want: Vector3i) -> bool:
	return view._hover == want and (want.z == 0 or view.highlight().hovered() == Vector2i(want.x, want.y))

#A nation label eases back to rest after the hover leaves it instead of snapping.
static func _ease_out_case(res: Dictionary, host: Node, labels: MapLabels, view: MapView, data: MapLabelSet) -> void:
	var n: int = -1
	for i: int in data.of_tier(MapLabelSet.Tier.NATION):
		n = i if n < 0 and not data.leads[i].strip_edges().is_empty() else n
	var label: String = "a nation label eases out to rest size after the hover leaves; the hover ease stays smoothed"
	if n < 0:
		TestFixtures.skip(res, label, "no nation record with a lead in labels.tres")
		return
	labels._set_hover(-1)
	var away: Vector2 = view.get_global_rect().position + Vector2(2.0, 2.0)
	_move(host, away)
	await _aim(host, labels, view, data, n)
	var title: Label = _label_for(labels, data, n)
	if title == null:
		TestFixtures.check(res, label, false, "nation %s not pooled" % data.texts[n])
		return
	_move(host, title.get_global_rect().get_center())
	var frames: int = 0
	while labels.hovered_record() == n and labels._ease_of(n) < 1.0 and frames < 600:
		await host.get_tree().process_frame
		frames += 1
	var peak: float = labels._ease_of(n)
	var hot: int = title.get_theme_font_size(&"font_size")
	_move(host, away)
	var trail: PackedFloat32Array = PackedFloat32Array([labels._ease_of(n)])
	frames = 0
	while labels._ease_of(n) > 0.0 and frames < 600:
		await host.get_tree().process_frame
		trail.append(labels._ease_of(n))
		frames += 1
	var falling: bool = trail.size() > 2 and trail[0] > 0.0 and trail[trail.size() - 1] == 0.0
	for k: int in range(1, trail.size()):
		falling = falling and trail[k] <= trail[k - 1]
	await host.get_tree().process_frame
	var slot: int = labels.slot_of(n)
	var lead_slot: int = int(labels._slot_of.get(n * 2 + 1, -1))
	var rest: int = labels._pool[slot].get_theme_font_size(&"font_size") if slot >= 0 else -1
	var lead: int = labels._pool[lead_slot].get_theme_font_size(&"font_size") if lead_slot >= 0 else -1
	TestFixtures.check(res, label, peak == 1.0 and hot == MapConst.LABEL_TITLE + MapConst.LABEL_TITLE_HOVER_ADD and falling
		and rest == MapConst.LABEL_TITLE and lead == MapConst.LABEL_LEAD and labels._leaving == -1,
		"peak %s hot %d steps %d first %s rest %d lead %d" % [peak, hot, trail.size(), trail[0], rest, lead])

#The halo ring follows a white outline and keeps the ink uniform.
static func _halo_shader(res: Dictionary) -> void:
	var path: String = "res://Scripts/Map/Shaders/map_label_halo.gdshader"
	var shader: Shader = load(path) as Shader if ResourceLoader.exists(path) else null
	var code: String = shader.code if shader != null else ""
	TestFixtures.check(res, "the halo shader turns the ring white beside white texels and keeps the ink uniform",
		code.contains("greaterThan(best.rgb, vec3(0.97))") and code.contains("uniform vec4 ink"), path)
