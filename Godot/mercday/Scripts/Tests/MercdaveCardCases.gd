class_name MercdaveCardCases

#MercdaveUiTests card checks 4-11 and 13, the card face parts of 8 and 15, on a spawned GameHUD.
#CardPlacement is checked on fixed rects in a 1280 x 644 band.

const TIER_SCENE: String = "res://Scenes/GUI/Subscription/SubscriptionTree.tscn"
const SHADER_PATH: String = "res://Scenes/GUI/Mercdave/DevilNoise.gdshader"
const HINT_DIR_TAG: String = "path=\"res://Resources/Mercdave/Hints/"
const HELP_SCRIPT: String = "res://Scripts/GUI/Mercdave/HelpTarget.gd"
const LABELS_SCENE: String = "res://Scenes/Map/MapLabels.tscn"
const ROOT_INSTANCE: String = "instance=ExtResource(\""
const AREA: Rect2 = Rect2(0, 0, 1280, 644)
const NARROW_AREA: Rect2 = Rect2(0, 0, 400, 700)
const OFF_RING: Rect2 = Rect2(600, 600, 4, 4)
const SPOT_TARGET: Rect2 = Rect2(600, 300, 40, 40)
const BAND: Rect2 = Rect2(0, 0, 1280, 648)
const VIEW: Rect2 = Rect2(0, 0, 1280, 720)
const EVENT_HEIGHTS: Array[float] = [76.0, 105.0, 124.0]
#Seed of the board posting and the mercs the real-window case rolls, so each run lays out the same windows.
const REAL_SEED: int = 2
const WIDTH_STEPS: int = 8
const WIDTH_LIMIT: int = 4
const CARD_H: float = 150.0
const MARGIN: float = 12.0
const MORE_TEXT: String = "probe more text"
const HUD_TAGS: int = 19
const DEVIL_FACE: int = 20
#Ids with no control to tag yet; an entry goes when its control is built. scene_PhysicalStats: the merc
#viewer's Physical Attributes fields are not built (MercLocks.K_PHYSICAL is tabled only).
const PENDING_IDS: Array[String] = ["scene_PhysicalStats"]
const TILE_IDS: Array[StringName] = [&"menu_mercs", &"menu_contracts", &"menu_clients", &"menu_promotions", &"menu_mercday",
	&"menu_finance", &"menu_legal", &"menu_bazaar", &"menu_metrics"]
const OUTER_IDS: Array[StringName] = [&"menu_mercs", &"menu_clients", &"menu_promotions", &"menu_finance", &"menu_legal",
	&"menu_metrics"]


static func run(res: Dictionary, host: Node) -> void:
	_case_placement(res)
	_case_row_rects(res)
	_case_slide_search(res)
	_case_width_settles(res)
	_case_coverage(res)
	var hud: GameHUD = await MercdaveScopeCases.spawn(host)
	var layer: MercdaveLayer = MercdaveScopeCases.layer_of(hud)
	var card: HintCard = layer.card
	Mercdave.toggle()
	await TestFixtures.frames(host, 2)
	var style: StyleBox = card.get_theme_stylebox(&"panel")
	var wide: bool = is_equal_approx(card.size.x, CardPlacement.DOCK_W) or is_equal_approx(card.size.x, CardPlacement.FREE_W)
	TestFixtures.check(res, "HUD card is 344 beside its target or 384 at a spot, 12 px content margins",
		card.visible and wide and style != null
			and is_equal_approx(style.get_margin(SIDE_LEFT), MARGIN) and is_equal_approx(style.get_margin(SIDE_TOP), MARGIN)
			and is_equal_approx(style.get_margin(SIDE_RIGHT), MARGIN)
			and is_equal_approx(style.get_margin(SIDE_BOTTOM), MARGIN),
		"visible %s size %s" % [card.visible, card.size])
	TestFixtures.check(res, "the open card holds campaign time",
		card.visible and GameState.is_time_held(), "visible %s held %s" % [card.visible, GameState.is_time_held()])
	var library: SoundLibrary = UiSfx.click_library(card.ok)
	TestFixtures.check(res, "the card buttons click and hover with the MercDave sets",
		card.ok.click_sfx == UiSfx.config.mercdave_click and card.next_hint.click_sfx == UiSfx.config.mercdave_click
			and card.tell_more.click_sfx == UiSfx.config.mercdave_click and library == UiSfx.config.mercdave_click
			and UiSfx.hover_library(card.ok) == UiSfx.config.mercdave_hover,
		"library %s" % (library.resource_path.get_file() if library != null else "none"))
	await _case_hud_cards(res, host, layer)
	await _case_tier(res, host, layer)
	await _case_buttons(res, host, hud, layer)
	await _case_bell(res, host, hud, layer)
	await _case_lock(res, host, hud, layer)
	await _case_viewer(res, host, hud, layer)
	for screen: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160)]:
		await _case_event_avoid(res, host, hud, layer, screen)
		await _case_event_content(res, host, layer, screen)
		await _case_real_windows(res, host, hud, layer, screen)
	await _case_replace(res, host, layer)
	await _case_poll(res, host, layer)
	await _case_shake(res, host, layer)
	await _case_content_walk(res, host)
	await _case_label_cover(res, host, hud, layer)
	if Mercdave.card_open:
		Mercdave.toggle()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "the closed card lets time run again",
		not card.visible and not GameState.is_time_held(), "visible %s held %s" % [card.visible, GameState.is_time_held()])
	hud.queue_free()
	await TestFixtures.frames(host, 2)


static func _case_placement(res: Dictionary) -> void:
	var none: Array[Rect2] = []
	var right: Rect2 = CardPlacement.place(CARD_H, Rect2(300, 100, 400, 300), none, -1, none, AREA)
	var left: Rect2 = CardPlacement.place(CARD_H, Rect2(800, 100, 400, 300), none, -1, none, AREA)
	var full: Rect2 = CardPlacement.place(CARD_H, AREA, none, -1, none, AREA)
	TestFixtures.check(res, "docks 344 wide right of the box +16, left when no room, spots for a full-screen frame",
		right.position.is_equal_approx(Vector2(716, 100)) and is_equal_approx(right.size.x, CardPlacement.DOCK_W)
			and is_equal_approx(left.position.x, 440.0) and is_equal_approx(full.size.x, CardPlacement.FREE_W)
			and CardPlacement.SPOTS.has(full.position),
		"right %s left %s full %s" % [right, left, full])
	var marks: Array[Rect2] = [Rect2(900, 500, 100, 50)]
	var under: float = CardPlacement.score(Rect2(CardPlacement.SPOTS[0], Vector2(CardPlacement.FREE_W, CARD_H)), marks, 0, none)
	var pick: Rect2 = CardPlacement.place(CARD_H, Rect2(), marks, 0, none, AREA)
	var controls: Array[Rect2] = [Rect2(540, 494, 344, 150)]
	var dodge: Rect2 = CardPlacement.place(CARD_H, Rect2(), marks, 0, controls, AREA)
	TestFixtures.check(res, "beside the target: left first, then above when a control sits under the left candidate",
		is_equal_approx(under, 3.0) and pick.is_equal_approx(Rect2(540, 486, 344, 150))
			and dodge.is_equal_approx(Rect2(900, 334, 344, 150)),
		"under %.2f pick %s dodge %s" % [under, pick, dodge])
	var tiles: Array[Rect2] = []
	for y: float in [90.0, 268.0, 446.0]:
		for x: float in [382.0, 560.0, 738.0]:
			tiles.append(Rect2(x, y, 160, 160))
	var pick6: Rect2 = CardPlacement.place(CARD_H, Rect2(), tiles, 6, tiles, AREA)
	var pick7: Rect2 = CardPlacement.place(CARD_H, Rect2(), tiles, 7, tiles, AREA)
	var whole: Array[Rect2] = [AREA]
	var fallback: Rect2 = CardPlacement.place(CARD_H, Rect2(), whole, 0, none, AREA)
	TestFixtures.check(res, "a bottom-left tile gets the card at its left; a bottom-centre tile falls to a spot",
		pick6.is_equal_approx(Rect2(22, 446, 344, 150)) and CardPlacement.SPOTS.has(pick7.position)
			and is_equal_approx(pick7.size.x, CardPlacement.FREE_W) and CardPlacement.SPOTS.has(fallback.position),
		"tile 6 %s tile 7 %s fallback %s" % [pick6, pick7, fallback])
	var two: Array[Rect2] = [Rect2(300, 100, 160, 160), Rect2(700, 100, 200, 160)]
	var two_far: Array[Rect2] = [Rect2(300, 100, 160, 160), Rect2(740, 100, 200, 160)]
	var one: Array[Rect2] = [Rect2(300, 100, 160, 160)]
	var slot: Rect2 = Rect2(476, 100, 344, 150)
	var heavy_near: bool = CardPlacement.heavy(slot, two, 0)
	var heavy_far: bool = CardPlacement.heavy(slot, two_far, 0)
	var heavy_own: bool = CardPlacement.heavy(Rect2(300, 100, 344, 150), one, 0)
	var pair: Array[Rect2] = [Rect2(300, 100, 160, 160), Rect2(476, 100, 160, 160)]
	var dropped: Rect2 = CardPlacement.place(CARD_H, Rect2(), pair, 0, none, AREA)
	TestFixtures.check(res, "a beside slot covering over half of another mark is skipped; the shown mark never counts",
		heavy_near and not heavy_far and not heavy_own and dropped.is_equal_approx(Rect2(300, 276, 344, 150)),
		"near %s (%.3f) far %s (%.3f) own %s placed %s" % [heavy_near,
			slot.intersection(two[1]).get_area() / two[1].get_area(), heavy_far,
			slot.intersection(two_far[1]).get_area() / two_far[1].get_area(), heavy_own, dropped])
	var bar: Array[Rect2] = [Rect2(600, 656, 80, 30), Rect2(1200, 656, 60, 30)]
	var over: Rect2 = CardPlacement.place(CARD_H, Rect2(), bar, 0, tiles, AREA)
	var edge: Rect2 = CardPlacement.place(CARD_H, Rect2(), bar, 1, tiles, AREA)
	var covered: Array[Rect2] = [over]
	var tall_bar: Rect2 = CardPlacement.place(200.0, Rect2(), bar, 0, covered, AREA)
	var short_bar: Rect2 = CardPlacement.place(100.0, Rect2(), bar, 0, tiles, AREA)
	TestFixtures.check(res,
		"5 a target below the band gets a 344 card on the band edge, left edge on the item, whatever it covers",
		over.is_equal_approx(Rect2(600, 494, 344, 150)) and edge.is_equal_approx(Rect2(936, 494, 344, 150))
			and tall_bar.is_equal_approx(Rect2(600, 444, 344, 200))
			and short_bar.is_equal_approx(Rect2(600, 544, 344, 100)),
		"over %s edge %s tall %s short %s" % [over, edge, tall_bar, short_bar])
	var low: Rect2 = CardPlacement.clamp_top(Rect2(0, 600, 384, 100), AREA)
	var tall: Rect2 = CardPlacement.clamp_top(Rect2(0, 600, 384, 200), AREA)
	TestFixtures.check(res, "the top is clamped to 644-158 (or 644 less a taller card)",
		is_equal_approx(low.position.y, 486.0) and is_equal_approx(tall.position.y, 444.0),
		"low %s tall %s" % [low.position, tall.position])


#Window rows measured at 1280 x 720 base px (the same at 3840 x 2160, scale 3): the event card placed as the layer
#places it covers no content rect and not the focus ring and stays in view; again with every rect and size times 3.
static func _case_row_rects(res: Dictionary) -> void:
	for scale: float in [1.0, 3.0]:
		var bad: Array[String] = []
		for row: Dictionary in _rows():
			for card_h: float in EVENT_HEIGHTS:
				_row_check(row, scale, card_h, bad)
		TestFixtures.check(res, "x%d the event card over a full window covers no label, button, icon or value and no ring"
			% int(scale), bad.is_empty(), "; ".join(bad))
	var stripes: Array[Rect2] = _rects([0, 10, 400, 85, 0, 100, 400, 10, 0, 200, 400, 10, 0, 215, 400, 485])
	var spot: Rect2 = CardPlacement.least_cover(76.0, CardPlacement.DOCK_W, NARROW_AREA, OFF_RING, stripes, Rect2())
	var hits: Array[Rect2] = stripes.filter(func(r: Rect2) -> bool: return spot.intersects(r))
	TestFixtures.check(res, "the event card reaches a clear gap two slides away from every anchor",
		spot.has_area() and hits.is_empty(), "card %s covers %s" % [spot, hits])
	var target: Rect2 = SPOT_TARGET
	var ring: Rect2 = target.grow(CardPlacement.RING_CLEAR)
	var near: Rect2 = CardPlacement.least_cover(76.0, CardPlacement.DOCK_W, AREA, ring, [] as Array[Rect2], target)
	var speck: Array[Rect2] = [Rect2(near.position + Vector2(10, 10), Vector2(0.5, 0.5))]
	var moved: Rect2 = CardPlacement.least_cover(76.0, CardPlacement.DOCK_W, AREA, ring, speck, target)
	TestFixtures.check(res, "a clear option wins over a nearer one that covers a fraction of a pixel",
		moved.has_area() and not moved.intersects(speck[0]), "near %s card %s speck %s" % [near, moved, speck[0]])


#Slide search layouts: a slide that would touch the focus ring of the target it leaves, and clear options that all lie
#on a kept avoid rect.
static func _case_slide_search(res: Dictionary) -> void:
	var h: float = EVENT_HEIGHTS[0]
	var target: Rect2 = Rect2(100, 300, 200, 20)
	var ring: Rect2 = target.grow(CardPlacement.RING_CLEAR)
	var top: float = ring.end.y + h
	var blocks: Array[Rect2] = [Rect2(0, 0, NARROW_AREA.size.x, ring.position.y), target,
		Rect2(0, top, NARROW_AREA.size.x, NARROW_AREA.end.y - top)]
	var below: Rect2 = CardPlacement.least_cover(h, CardPlacement.DOCK_W, NARROW_AREA, ring, blocks, target)
	var spot_ring: Rect2 = SPOT_TARGET.grow(CardPlacement.RING_CLEAR)
	var whole: Array[Rect2] = CardPlacement.slides(Rect2(Vector2(500, 280), Vector2(CardPlacement.DOCK_W, h)), AREA,
		[SPOT_TARGET] as Array[Rect2], spot_ring)
	var spot: Rect2 = Rect2(600.1, 300.3, 40, 40)
	var part_ring: Rect2 = spot.grow(CardPlacement.RING_CLEAR)
	var part: Array[Rect2] = CardPlacement.slides(Rect2(500, 280, 344.2, 76.2), AREA, [spot] as Array[Rect2], part_ring)
	TestFixtures.check(res, "a slide off the lit control lands clear of its focus ring",
		below.has_area() and _hits(below, blocks).is_empty() and not below.intersects(ring)
			and whole.size() == 4 and _hits(spot_ring, whole).is_empty()
			and part.size() == 4 and _hits(part_ring, part).is_empty(),
		"card %s ring %s covers %s slides %s fractional %s" % [below, ring, _hits(below, blocks), whole, part])
	var bands: Array[Rect2] = _rects([0, 336, 400, 220, 0, 260, 400, 52, 0, 20, 400, 68, 0, 628, 400, 72])
	var band: Rect2 = Rect2(0, 60, 400, 60)
	var lists: Dictionary = {"one band": [band], "two kept": [band, Rect2(0, 600, 400, 20)],
		"last let go": [band, NARROW_AREA]}
	var kept: Dictionary = {"one band": [band], "two kept": [band, Rect2(0, 600, 400, 20)], "last let go": [band]}
	var cards: Array[String] = []
	var failed: Array[String] = []
	for key: String in lists:
		var avoid: Array[Rect2] = []
		avoid.assign(lists[key])
		var held: Array[Rect2] = []
		held.assign(kept[key])
		var card: Rect2 = CardPlacement.least_cover(h, CardPlacement.DOCK_W, NARROW_AREA, OFF_RING, bands, Rect2(), avoid)
		cards.append("%s %s" % [key, card])
		if not card.has_area() or not _hits(card, bands).is_empty() or not _hits(card, held).is_empty():
			failed.append(key)
	TestFixtures.check(res, "the slide passes go on while every clear option lies on a kept avoid rect",
		failed.is_empty(), "%s failed %s" % ["; ".join(cards), failed])


static func _hits(card: Rect2, rects: Array[Rect2]) -> Array[Rect2]:
	return rects.filter(func(r: Rect2) -> bool: return card.intersects(r))


#The widths of repeated placements of an event card whose height follows its width as its text rewraps: heights.x high at
#EVENT_W, heights.y high at DOCK_W. The series ends when a placement takes the width the card already has; capped lowers
#the width limit after each placement as the layer does.
static func _widths(content: Array[Rect2], avoid: Array[Rect2], lit: Rect2, heights: Vector2, capped: bool) -> Array[float]:
	var cap: float = HintCard.EVENT_W
	var width: float = HintCard.EVENT_W
	var marks: Array[Rect2] = [lit]
	var seen: Array[float] = []
	for step: int in WIDTH_STEPS:
		var narrow: float = (HintCard.EVENT_W - width) / (HintCard.EVENT_W - CardPlacement.DOCK_W)
		var rect: Rect2 = CardPlacement.place(lerpf(heights.x, heights.y, narrow), Rect2(), marks, 0, [] as Array[Rect2], BAND,
			&"", Rect2(), cap, avoid, VIEW, content)
		seen.append(rect.size.x)
		if capped:
			cap = CardPlacement.capped(cap, rect)
		if is_equal_approx(rect.size.x, width):
			break
		width = rect.size.x
	return seen


#True when the widths never grow and the series ends within WIDTH_LIMIT placements.
static func _settled(widths: Array[float]) -> bool:
	if widths.is_empty() or widths.size() > WIDTH_LIMIT:
		return false
	for i: int in range(1, widths.size()):
		if widths[i] > widths[i - 1] + 0.01:
			return false
	return true


#An event card taller at DOCK_W than at EVENT_W: on content where its placements swing between the two widths, the
#placements with the layer's width limit settle; they settle on every measured row at three card heights as well.
static func _case_width_settles(res: Dictionary) -> void:
	var content: Array[Rect2] = _rects([120, 310, 290, 300, 460, 0, 390, 150, 1180, 120, 70, 190])
	var avoid: Array[Rect2] = [Rect2(16, 16, 1248, 624)]
	var lit: Rect2 = Rect2(1232, 8, 46, 40)
	var open: Array[float] = _widths(content, avoid, lit, Vector2(105, 124), false)
	var shut: Array[float] = _widths(content, avoid, lit, Vector2(105, 124), true)
	TestFixtures.check(res, "event card placements swing between two widths with no limit and settle with the layer's limit",
		open.size() == WIDTH_STEPS and not is_equal_approx(open[0], open[1]) and _settled(shut),
		"open %s limited %s" % [open, shut])
	var loose: Array[String] = []
	for row: Dictionary in _rows():
		var held: Array[Rect2] = []
		var window: Rect2 = row["window"] as Rect2
		if window.has_area():
			held.append(window)
		var rects: Array[Rect2] = row["content"]
		for heights: Vector2 in [Vector2(76, 105), Vector2(105, 124), Vector2(76, 124)]:
			var seen: Array[float] = _widths(rects, held, row["lit"] as Rect2, heights, true)
			if not _settled(seen):
				loose.append("%s at heights %s took %s" % [row["name"], heights, seen])
	TestFixtures.check(res, "event card placements with the width limit settle on every measured row at three card heights",
		loose.is_empty(), "; ".join(loose))


static func _row_check(row: Dictionary, scale: float, card_h: float, bad: Array[String]) -> void:
	var lit: Rect2 = _scaled(row["lit"] as Rect2, scale)
	var window: Rect2 = _scaled(row["window"] as Rect2, scale)
	var content: Array[Rect2] = []
	for rect: Rect2 in row["content"]:
		content.append(_scaled(rect, scale))
	var marks: Array[Rect2] = [lit]
	var avoid: Array[Rect2] = []
	if window.has_area():
		avoid.append(window)
	var view: Rect2 = _scaled(VIEW, scale)
	var card: Rect2 = CardPlacement.place(card_h * scale, Rect2(), marks, 0, [] as Array[Rect2], _scaled(BAND, scale),
		&"", Rect2(), HintCard.EVENT_W * scale, avoid, view, content)
	var over: Array[Rect2] = content.filter(func(r: Rect2) -> bool: return card.intersects(r))
	if not over.is_empty() or card.intersects(lit.grow(CardPlacement.RING_CLEAR)) or not view.encloses(card):
		bad.append("%s at height %d card %s covers %s" % [row["name"], int(card_h), card, over])


static func _scaled(rect: Rect2, scale: float) -> Rect2:
	return Rect2(rect.position * scale, rect.size * scale)


static func _rects(values: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i: int in range(0, values.size() - 3, 4):
		out.append(Rect2(float(values[i]), float(values[i + 1]), float(values[i + 2]), float(values[i + 3])))
	return out


#name, lit target, window panel (empty on the map HUD) and content rects of each measured row.
static func _rows() -> Array[Dictionary]:
	var full: Rect2 = Rect2(16, 16, 1248, 624)
	var preview: Array = [1066, 25, 100, 18, 1236, 8, 36, 36]
	for k: int in 8:
		preview.append_array([1066.0, 55.0 + 52.0 * k, 192.0, 40.0])
	var team: Array = [22, 25, 236, 18, 22, 52, 188, 24, 216, 52, 40, 26, 22, 100, 232, 56, 22, 160, 232, 56,
		24, 224, 232, 62, 298, 27, 44, 44, 357, 32, 340, 18, 357, 55, 335, 14, 705, 40, 90, 16, 803, 38, 55, 20,
		865, 32, 160, 30, 298, 143, 60, 14, 375, 135, 647, 32, 298, 190, 60, 14, 375, 181, 647, 32, 298, 258, 40, 14,
		935, 258, 90, 12, 298, 280, 120, 235, 298, 560, 150, 16, 298, 583, 230, 16, 298, 605, 110, 14,
		544, 567, 85, 35, 638, 567, 85, 35, 732, 567, 85, 35, 832, 557, 190, 56]
	team.append_array(preview)
	var ready: Array = [22, 25, 236, 18, 22, 52, 188, 24, 216, 52, 40, 26, 22, 100, 232, 56, 22, 160, 232, 56,
		24, 222, 232, 64, 298, 32, 44, 44, 357, 32, 260, 18, 357, 55, 100, 12, 357, 73, 280, 12, 705, 46, 90, 16,
		803, 44, 55, 20, 865, 40, 160, 30, 298, 126, 60, 14, 298, 160, 60, 14, 375, 151, 647, 32, 298, 206, 60, 14,
		375, 197, 647, 32, 298, 274, 40, 14, 895, 274, 126, 12, 298, 296, 120, 218, 298, 567, 85, 35,
		392, 567, 85, 35, 486, 567, 85, 35, 587, 562, 180, 16, 587, 585, 230, 16, 832, 557, 190, 56]
	ready.append_array(preview)
	var board: Array = [26, 28, 60, 14, 296, 28, 26, 14, 26, 56, 168, 24, 204, 56, 38, 26, 254, 56, 66, 24,
		26, 108, 296, 68, 26, 180, 296, 60, 26, 250, 296, 60, 374, 34, 150, 150, 543, 103, 46, 54, 600, 124, 100, 16,
		714, 92, 60, 10, 718, 118, 52, 52, 552, 182, 220, 30, 797, 182, 220, 30, 388, 250, 830, 50,
		386, 346, 260, 34, 680, 346, 260, 34, 975, 346, 260, 34, 374, 410, 200, 12, 670, 410, 150, 12,
		965, 410, 190, 12, 970, 436, 272, 28, 970, 472, 272, 28, 970, 508, 272, 28, 1232, 8, 46, 40]
	for y: float in [434.0, 470.0, 506.0, 542.0]:
		board.append_array([378.0, y, 262.0, 30.0, 672.0, y, 262.0, 30.0])
	var title: Array = [543, 40, 540, 22, 543, 70, 100, 12, 1145, 80, 70, 22]
	var deadline: Array = [543, 40, 300, 22, 543, 70, 330, 12, 1145, 80, 24, 22, 1172, 80, 44, 22]
	var ledger: Array = [18, 16, 966, 42, 992, 18, 52, 44, 1052, 18, 52, 44, 1108, 16, 60, 48, 1172, 18, 52, 44,
		1236, 8, 36, 36, 44, 92, 170, 80, 240, 92, 170, 80, 438, 92, 170, 80, 634, 92, 170, 80, 840, 92, 100, 12,
		46, 224, 120, 14, 609, 217, 184, 24, 46, 264, 115, 30, 46, 314, 250, 16, 60, 356, 710, 32, 60, 394, 710, 32,
		60, 432, 710, 46, 60, 484, 710, 46, 60, 536, 710, 46, 60, 588, 710, 10, 784, 342, 12, 170, 842, 290, 160, 14]
	for y: float in [126.0, 152.0, 178.0, 204.0, 230.0]:
		ledger.append_array([840.0, y, 400.0, 14.0])
	var hud: Array = [16, 16, 62, 62, 16, 92, 62, 62, 16, 162, 62, 62, 1060, 16, 62, 62, 1130, 16, 62, 62,
		1200, 16, 62, 62, 20, 594, 282, 30, 1200, 565, 63, 62, 24, 672, 90, 30, 450, 676, 340, 22, 820, 676, 90, 22,
		936, 666, 40, 40, 1010, 670, 38, 36, 1050, 670, 38, 36, 1090, 670, 38, 36, 1125, 670, 47, 36, 1170, 670, 40, 36,
		1210, 664, 52, 46]
	return [
		{"name": "merc list", "lit": Rect2(16, 95, 246, 126), "window": full, "content": _rects(team)},
		{"name": "contract close", "lit": Rect2(1232, 8, 46, 40), "window": full, "content": _rects(board + title)},
		{"name": "contract deadline", "lit": Rect2(1232, 8, 46, 40), "window": full, "content": _rects(board + deadline)},
		{"name": "hiring tab", "lit": Rect2(1108, 16, 60, 48), "window": full,
			"content": _rects(ledger + [842, 326, 392, 46])},
		{"name": "fast forward", "lit": Rect2(1125, 670, 47, 36), "window": Rect2(), "content": _rects(hud)},
		{"name": "pause", "lit": Rect2(1050, 670, 38, 36), "window": Rect2(), "content": _rects(hud)},
		{"name": "loans tab", "lit": Rect2(992, 18, 52, 44), "window": full,
			"content": _rects(ledger + [842, 314, 132, 12])},
		{"name": "dispatch button", "lit": Rect2(832, 557, 190, 56), "window": full, "content": _rects(ready)}]


#A window filling the band with a lit button at its top right and labels beside it: the event card keeps off them.
static func _case_event_content(res: Dictionary, host: Node, layer: MercdaveLayer, screen: Vector2i) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	var modal: GuiModal = _modal(layer, Rect2(16, 16, 1248, 624))
	var lit: Button = Button.new()
	lit.text = "X"
	modal.add_child(lit)
	lit.position = Vector2(1200, 4)
	lit.size = Vector2(44, 40)
	for row: Rect2 in _rects([24, 8, 300, 20, 360, 8, 640, 24, 360, 40, 300, 16, 1060, 56, 160, 24, 24, 100, 1200, 30,
			24, 140, 600, 30, 640, 140, 584, 30]):
		_label(modal, row)
	layer.card.set_event_mode(true)
	layer.refresh()
	await TestFixtures.frames(host, 2)
	layer.place_line(&"", Rect2(), lit.get_global_rect())
	await TestFixtures.frames(host, 1)
	var card: Rect2 = layer.card.get_global_rect()
	var over: Array[String] = []
	for node: Node in modal.get_children():
		if (node is Label or node is Button) and card.intersects((node as Control).get_global_rect()):
			over.append("%s" % (node as Control).get_global_rect())
	await _drop_modal(host, layer, modal)
	window.size = kept
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "at %s the event card over a full window keeps off its labels and the lit button" % screen,
		over.is_empty() and card.has_area(), "card %s over %s" % [card, over])


#A shown line with no window; a window opens small, then grows over the card with label rows: the card moves off them.
static func _case_replace(res: Dictionary, host: Node, layer: MercdaveLayer) -> void:
	layer.card.set_event_mode(true)
	layer.refresh()
	layer.place_line(&"", Rect2(), Rect2())
	await TestFixtures.frames(host, 2)
	var modal: GuiModal = _modal(layer, Rect2(16, 16, 300, 200))
	var rows: Array[Label] = []
	for y: int in range(300, 620, 44):
		var row: Label = _label(modal, Rect2(0, y - 16, 1248, 40))
		row.visible = false
		rows.append(row)
	await TestFixtures.frames(host, 2)
	var before: Rect2 = layer.card.get_global_rect()
	var under: bool = rows.any(func(row: Label) -> bool: return before.intersects(row.get_global_rect()))
	layer._poll = -60.0
	modal.size = Vector2(1248, 624)
	for row: Label in rows:
		row.visible = true
	await TestFixtures.frames(host, 2)
	var card: Rect2 = layer.card.get_global_rect()
	var over: Array[Rect2] = []
	for row: Label in rows:
		if card.intersects(row.get_global_rect()):
			over.append(row.get_global_rect())
	await _drop_modal(host, layer, modal)
	TestFixtures.check(res, "a window that grows under a shown event card moves the card off its content, the poll held off",
		under and over.is_empty() and card.has_area(), "under %s before %s card %s over %s" % [under, before, card, over])


#A shown line under a window whose content changes in place: a label that appears under the card moves the card off it.
static func _case_poll(res: Dictionary, host: Node, layer: MercdaveLayer) -> void:
	layer.card.set_event_mode(true)
	layer.refresh()
	layer.place_line(&"", Rect2(), Rect2())
	var modal: GuiModal = _modal(layer, Rect2(16, 16, 1248, 624))
	await TestFixtures.frames(host, 3)
	var before: Rect2 = layer.card.get_global_rect()
	layer._width_cap = CardPlacement.DOCK_W
	var row: Label = _label(modal, Rect2(before.position - modal.get_global_rect().position, before.size))
	var under: Rect2 = row.get_global_rect()
	await host.get_tree().create_timer(MercdaveLayer.POLL_SECONDS * 2.0).timeout
	await TestFixtures.frames(host, 2)
	var card: Rect2 = layer.card.get_global_rect()
	var cap: float = layer._width_cap
	await _drop_modal(host, layer, modal)
	TestFixtures.check(res, "a label that appears under a shown event card moves the card off it within the poll time",
		card.has_area() and not card.intersects(under), "before %s card %s label %s" % [before, card, under])
	TestFixtures.check(res, "a card the poll places again keeps the width limit it had",
		is_equal_approx(cap, CardPlacement.DOCK_W) and card.size.x <= CardPlacement.DOCK_W + 0.01,
		"limit %s card %s" % [cap, card])


#A shown line under a window while the HUD shakes: a label that appears under the card is read only after the shake.
static func _case_shake(res: Dictionary, host: Node, layer: MercdaveLayer) -> void:
	layer.card.set_event_mode(true)
	layer.refresh()
	layer.place_line(&"", Rect2(), Rect2())
	var modal: GuiModal = _modal(layer, Rect2(16, 16, 1248, 624))
	await TestFixtures.frames(host, 3)
	var before: Rect2 = layer._event_rect
	var row: Label = _label(modal, Rect2(before.position - modal.get_global_rect().position, before.size))
	layer.shake.shake(1)
	var moving: int = layer.shake.moving()
	layer._keep_event_card(MercdaveLayer.POLL_SECONDS * 2.0)
	var during: Rect2 = layer._event_rect
	await host.get_tree().create_timer(ScreenShake.SECONDS + MercdaveLayer.POLL_SECONDS * 3.0).timeout
	await TestFixtures.frames(host, 2)
	var card: Rect2 = layer.card.get_global_rect()
	var under: Rect2 = row.get_global_rect()
	await _drop_modal(host, layer, modal)
	TestFixtures.check(res, "the event card is not placed again while the HUD shakes and is once the shake ends",
		moving > 0 and during == before and card.has_area() and not card.intersects(under),
		"moving %d before %s during %s card %s label %s" % [moving, before, during, card, under])


static func _modal(layer: MercdaveLayer, rect: Rect2) -> GuiModal:
	var modal: GuiModal = GuiModal.new()
	var backdrop: Control = Control.new()
	backdrop.name = "Backdrop"
	modal.add_child(backdrop)
	layer.get_parent().add_child(modal)
	modal.present()
	modal.position = rect.position
	modal.size = rect.size
	return modal


static func _label(parent: Control, rect: Rect2) -> Label:
	var label: Label = Label.new()
	label.text = "probe"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	label.position = rect.position
	label.size = rect.size
	return label


static func _tex(parent: Control, rect: Rect2, texture: Texture2D) -> TextureRect:
	var row: TextureRect = TextureRect.new()
	row.texture = texture
	row.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if parent != null:
		parent.add_child(row)
	row.position = rect.position
	row.size = rect.size
	return row


static func _drop_modal(host: Node, layer: MercdaveLayer, modal: GuiModal) -> void:
	modal.close()
	modal.get_parent().remove_child(modal)
	modal.free()
	layer.place_line(&"", Rect2(), Rect2())
	layer.card.set_event_mode(false)
	layer.refresh()
	await TestFixtures.frames(host, 1)


#On a board of one posting: the contracts window with its close button lit, the finance window with its Hiring tab lit
#and the dispatch window of a two slot posting with its merc list lit, then with a leader set and its Dispatch button
#lit: the event card covers no content rect the real window shows and keeps off the focus ring.
static func _case_real_windows(res: Dictionary, host: Node, hud: GameHUD, layer: MercdaveLayer, screen: Vector2i) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	var met: Array[String] = []
	var rolled: int = randi()
	if GameState.board == null:
		GuiFixtures.fresh_game()
	var kept_entries: Array[BoardEntry] = []
	kept_entries.assign(GameState.board.entries)
	var kept_next: int = GameState.board.next_id
	seed(REAL_SEED)
	GameState.board.launch(CampaignClock.now(), 1)
	GameState.refresh_views()
	if GameState.mercs.size() < 2:
		TestFixtures.add_mercs(2 - GameState.mercs.size())
	seed(rolled)
	for key: StringName in [&"contracts", &"finance", &"merc list", &"dispatch button", &"full board"]:
		if key == &"full board":
			seed(REAL_SEED)
			GameState.board.launch(CampaignClock.now())
			GameState.refresh_views()
			seed(rolled)
		var viewer: Node = hud.open_viewer(&"finance" if key == &"finance" else &"contracts")
		if viewer == null:
			met.append("%s did not open" % key)
			continue
		await MercdaveScopeCases.settle(host)
		var lit: Control = null
		var held: Vector2i = Vector2i.ZERO
		var view: ContractView = null
		if key == &"merc list" or key == &"dispatch button":
			view = GameState.contracts[0] if not GameState.contracts.is_empty() else null
			var dispatch: DispatchWindow = null
			if view != null and viewer is ContractViewer:
				held = Vector2i(view.merc_min, view.merc_max)
				view.merc_min = 1
				view.merc_max = 2
				dispatch = (viewer as ContractViewer).window().open(ContractViewer.DISPATCH_SCENE,
					func(node: Node) -> void: (node as DispatchWindow).contract = view) as DispatchWindow
				await MercdaveScopeCases.settle(host)
			if dispatch != null and key == &"dispatch button":
				var row: DispatchRosterItem = dispatch.roster_panel().first_free_row()
				if row != null and dispatch.place(row.merc_uid(), 0):
					lit = dispatch.action_bar.dispatch_button
				await MercdaveScopeCases.settle(host)
			elif dispatch != null:
				lit = dispatch.roster
		else:
			lit = _lit_of(GuiFrameStack.top(), "Hiring" if key == &"finance" else "")
		var top: Control = GuiFrameStack.top()
		if lit != null:
			layer.card.set_event_mode(true)
			layer.refresh()
			await TestFixtures.frames(host, 2)
			layer.place_line(&"", Rect2(), lit.get_global_rect())
			await TestFixtures.frames(host, 2)
			var card: Rect2 = layer.card.get_global_rect()
			await TestFixtures.frames(host, 3)
			if layer.card.get_global_rect() != card:
				met.append("%s card keeps moving %s then %s" % [key, card, layer.card.get_global_rect()])
			var content: Array[Rect2] = HintScope.content_rects(top, [layer] as Array[Node])
			var over: Array[Rect2] = content.filter(func(r: Rect2) -> bool: return card.intersects(r))
			if content.size() < 10 or not over.is_empty() or not card.has_area() \
					or card.intersects(lit.get_global_rect().grow(CardPlacement.RING_CLEAR)):
				met.append("%s card %s lit %s content %d over %s" % [key, card, lit.get_global_rect(), content.size(), over])
			layer.place_line(&"", Rect2(), Rect2())
			layer.card.set_event_mode(false)
			layer.refresh()
		else:
			met.append("%s has no lit control" % key)
		if view != null and viewer is ContractViewer:
			(viewer as ContractViewer).window().close()
			view.merc_min = held.x
			view.merc_max = held.y
			await MercdaveScopeCases.settle(host)
		hud.popup().close()
		await MercdaveScopeCases.settle(host)
	GameState.board.entries.assign(kept_entries)
	GameState.board.next_id = kept_next
	GameState.refresh_views()
	window.size = kept
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res,
		"at %s the event card over the real contracts, finance and dispatch windows covers none of their content" % screen,
		met.is_empty(), "; ".join(met))


#The tab under root with this label, else with no label the visible button nearest the top right corner.
static func _lit_of(root: Control, tab: String) -> Control:
	if tab != "":
		for node: Node in root.find_children("*", "TabStrip", true, false):
			var strip: TabStrip = node as TabStrip
			if strip.labels.has(tab):
				return strip.button_at(strip.labels.find(tab))
		return null
	var best: Control = null
	for node: Node in root.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		if not button.is_visible_in_tree() or not HintScope.on_screen(button):
			continue
		var rect: Rect2 = button.get_global_rect()
		if best == null or rect.end.x - rect.position.y > best.get_global_rect().end.x - best.get_global_rect().position.y:
			best = button
	return best


#content_rects cuts a row to its clipping parent and drops a row scrolled out of it, leaves out a texture over
#CONTENT_SHARE of the view but keeps a row on it, keeps only the text width of a one line label, keeps a leaf that draws,
#keeps a scroll bar and a drop slot with its frame, reads nothing inside a nested viewport and keeps the top rows when a
#deep list fills MAX_CONTROLS.
static func _case_content_walk(res: Dictionary, host: Node) -> void:
	var root: Control = Control.new()
	host.add_child(root)
	root.size = VIEW.size
	var clip: Control = Control.new()
	clip.clip_contents = true
	root.add_child(clip)
	clip.position = Vector2(100, 100)
	clip.size = Vector2(200, 100)
	var image: ImageTexture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	_tex(clip, Rect2(0, 0, 180, 20), image)
	_tex(clip, Rect2(0, 90, 180, 40), image)
	_tex(clip, Rect2(0, 200, 180, 20), image)
	var big: TextureRect = _tex(root, Rect2(400, 100, 800, 500), image)
	_tex(big, Rect2(10, 10, 100, 20), image)
	_tex(root, Rect2(20, 650, 120, 24), image)
	var short: Label = Label.new()
	short.text = "probe"
	root.add_child(short)
	short.position = Vector2(700, 620)
	short.size = Vector2(500, 24)
	var inner: SubViewport = SubViewport.new()
	root.add_child(inner)
	var hidden: TextureRect = _tex(null, Rect2(900, 20, 90, 22), image)
	inner.add_child(hidden)
	var painter: GDScript = GDScript.new()
	painter.source_code = "extends Control\n\nfunc _draw() -> void:\n\tdraw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)\n"
	painter.reload()
	for spot: Rect2 in [Rect2(160, 620, 80, 16), Rect2(260, 620, 80, 16)]:
		var leaf: Control = Control.new()
		if spot.position.x < 200.0:
			leaf.set_script(painter)
		root.add_child(leaf)
		leaf.position = spot.position
		leaf.size = spot.size
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	root.add_child(scroll)
	scroll.position = Vector2(20, 400)
	scroll.size = Vector2(200, 120)
	var taker: GDScript = GDScript.new()
	taker.source_code = "extends Control\n\nfunc _can_drop_data(_at: Vector2, _data: Variant) -> bool:\n\treturn false\n"
	taker.reload()
	var slot: Control = Control.new()
	slot.set_script(taker)
	root.add_child(slot)
	slot.position = Vector2(560, 420)
	slot.size = Vector2(120, 80)
	_label(slot, Rect2(10, 10, 60, 20))
	var pile: Control = Control.new()
	root.add_child(pile)
	var pile_rows: int = HintScope.MAX_CONTROLS + 50
	for i: int in pile_rows:
		_tex(pile, Rect2(320, 10 + i, 60, 8), image)
	await TestFixtures.frames(host, 1)
	var found: Array[Rect2] = HintScope.content_rects(root, [] as Array[Node])
	var bar: Rect2 = scroll.get_v_scroll_bar().get_global_rect()
	var inked: Array[Rect2] = found.filter(func(r: Rect2) -> bool: return r.position == Vector2(700, 620))
	root.queue_free()
	await TestFixtures.frames(host, 1)
	var wants: Dictionary = {"inside row": Rect2(100, 100, 180, 20), "cut row": Rect2(100, 190, 180, 10),
		"row on the backdrop": Rect2(410, 110, 100, 20), "top row": Rect2(20, 650, 120, 24),
		"drawn leaf": Rect2(160, 620, 80, 16), "scroll bar": bar, "drop slot": Rect2(560, 420, 120, 80),
		"first pile row": Rect2(320, 10, 60, 8)}
	var miss: Array[String] = []
	for want: String in wants:
		if not found.has(wants[want]):
			miss.append(want)
	for drop: Array in [["scrolled out row", Rect2(100, 300, 180, 20)], ["row before the cut", Rect2(100, 190, 180, 40)],
			["backdrop", Rect2(400, 100, 800, 500)], ["nested viewport", Rect2(900, 20, 90, 22)],
			["plain leaf", Rect2(260, 620, 80, 16)], ["last pile row", Rect2(320, 9 + pile_rows, 60, 8)]]:
		if found.has(drop[1]):
			miss.append("%s kept" % drop[0])
	if inked.size() != 1 or inked[0].size.x >= 200.0:
		miss.append("short label %s" % [inked])
	TestFixtures.check(res,
		"content rects are cut to their clip, keep drawn leaves, scroll bars and drop slots, skip backdrops and nested"
			+ " viewports, keep top rows",
		miss.is_empty() and found.size() == HintScope.MAX_CONTROLS, "%s found %d" % [miss, found.size()])


#Each HUD hint in turn: the card clears its target and sits beside it or at a spot; outer tiles get one beside.
static func _case_hud_cards(res: Dictionary, host: Node, layer: MercdaveLayer) -> void:
	var tiles: Array[Rect2] = []
	for id: StringName in TILE_IDS:
		var tile: Control = layer.control_for(id)
		if tile != null:
			tiles.append(tile.get_global_rect())
	var shown_ids: Array[StringName] = Mercdave.marks.duplicate()
	if Mercdave.card_open and HintBook.is_valid(Mercdave.current):
		shown_ids.push_front(Mercdave.current)
	var covering: Array[StringName] = []
	var far: Array[StringName] = []
	var spotted: Array[StringName] = []
	var outer_bad: Array[StringName] = []
	var legal_left: bool = false
	var band: Rect2 = CardPlacement.band(layer.get_viewport_rect().size)
	var bar: Array[StringName] = []
	var bar_bad: Array[StringName] = []
	for id: StringName in shown_ids:
		Mercdave.show_hint(id)
		await TestFixtures.frames(host, 2)
		var box: Control = layer.control_for(id)
		if box == null:
			covering.append(id)
			continue
		var target: Rect2 = box.get_global_rect()
		var card: Rect2 = layer.card.get_global_rect()
		var near: bool = CardPlacement.gap(card, target) <= CardPlacement.DOCK_GAP + 1.0
		if card.intersects(target):
			covering.append(id)
		if target.position.y >= band.end.y:
			var x: float = clampf(target.position.x, band.position.x, band.end.x - CardPlacement.DOCK_W)
			var y: float = band.end.y - card.size.y
			bar.append(id)
			if not (is_equal_approx(card.size.x, CardPlacement.DOCK_W) and is_equal_approx(card.position.x, x)
					and is_equal_approx(card.position.y, y) and is_equal_approx(card.end.y, band.end.y)):
				bar_bad.append(id)
			continue
		if not near and not CardPlacement.SPOTS.has(card.position):
			far.append(id)
		if not near:
			spotted.append(id)
		if OUTER_IDS.has(id):
			var clear: bool = near
			for tile: Rect2 in tiles:
				clear = clear and not card.intersects(tile)
			if not clear:
				outer_bad.append(id)
		if id == &"menu_legal":
			legal_left = is_equal_approx(card.end.x, target.position.x - CardPlacement.DOCK_GAP)
	Mercdave.close()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "every HUD hint card clears its target and sits beside it or at a spot",
		covering.is_empty() and far.is_empty() and not tiles.is_empty(),
		"covering %s far %s at a spot %s" % [covering, far, spotted])
	TestFixtures.check(res, "the six outer tiles get an adjacent card; menu_legal sits at its left",
		outer_bad.is_empty() and legal_left and tiles.size() == TILE_IDS.size(),
		"outer bad %s legal left %s tiles %d at a spot %s" % [outer_bad, legal_left, tiles.size(), spotted])
	TestFixtures.check(res,
		"5 the six bottom bar hints get a 344 card on the band edge over the HUD, left edge on the item",
		bar.size() == 6 and bar_bad.is_empty(),
		"bar %s bad %s at a spot %s" % [bar, bar_bad, spotted])


#Hard: every hint id outside PENDING_IDS has a HelpTarget in a scene and no pending id has one.
static func _case_coverage(res: Dictionary) -> void:
	var tagged: Dictionary = {}
	var helped: Dictionary = {}
	var bases: Dictionary = {}
	_scan_scenes("res://Scenes", tagged, helped, bases)
	var leaks: Array[String] = []
	for scene: String in bases:
		if helped.has(bases[scene]):
			leaks.append("%s from %s" % [scene.get_file(), String(bases[scene]).get_file()])
	TestFixtures.check(res, "no scene inherits a HelpTarget from the scene it extends",
		leaks.is_empty(), "leaks %s" % [leaks])
	var unknown: Array[String] = []
	for id: String in tagged:
		if not HintBook.ids().has(StringName(id)):
			unknown.append(id)
	var untagged: PackedStringArray = PackedStringArray()
	for id: StringName in HintBook.ids():
		if not tagged.has(String(id)) and not PENDING_IDS.has(String(id)):
			untagged.append(String(id))
	var pending_tagged: Array[String] = []
	for pending: String in PENDING_IDS:
		if tagged.has(pending):
			pending_tagged.append(pending)
	print("MERCDAVE UI 10 hint ids no HelpTarget references (%d): %s; pending %s" % [untagged.size(),
		", ".join(untagged), PENDING_IDS])
	TestFixtures.check(res, "every hint id outside the pending list has a HelpTarget in a scene and no pending id has one",
		untagged.is_empty() and pending_tagged.is_empty(), "untagged %s pending tagged %s" % [untagged, pending_tagged])
	TestFixtures.check(res, "every hint a scene links is a shipped id and the HUD tags are in place",
		unknown.is_empty() and tagged.size() >= HUD_TAGS, "tagged %d unknown %s" % [tagged.size(), unknown])


static func _scan_scenes(dir_path: String, tagged: Dictionary, helped: Dictionary, bases: Dictionary) -> void:
	for scene: String in TestFixtures.files_under(dir_path, "tscn"):
		var text: String = FileAccess.get_file_as_string(scene)
		if text.contains(HELP_SCRIPT):
			helped[scene] = true
		var base: String = _root_base(text)
		if not base.is_empty():
			bases[scene] = base
		var at: int = text.find(HINT_DIR_TAG)
		while at >= 0:
			var start: int = at + HINT_DIR_TAG.length()
			var stop: int = text.find(".tres", start)
			if stop > start:
				tagged[text.substr(start, stop - start)] = true
			at = text.find(HINT_DIR_TAG, start)


#The scene a .tscn extends: the path of the ext_resource its root node instances, or "".
static func _root_base(text: String) -> String:
	var head_at: int = text.find("[node ")
	if head_at < 0:
		return ""
	var head_end: int = text.find("\n", head_at)
	if head_end < 0:
		head_end = text.length()
	var head: String = text.substr(head_at, head_end - head_at)
	var id_at: int = head.find(ROOT_INSTANCE)
	if id_at < 0 or head.contains(" parent="):
		return ""
	id_at += ROOT_INSTANCE.length()
	var key: String = " id=\"%s\"" % head.substr(id_at, head.find("\"", id_at) - id_at)
	for line: String in text.split("\n"):
		if line.begins_with("[ext_resource") and line.contains(key):
			var path_at: int = line.find("path=\"") + 6
			return line.substr(path_at, line.find("\"", path_at) - path_at)
	return ""


static func _case_tier(res: Dictionary, host: Node, layer: MercdaveLayer) -> void:
	var tree: UpgradeTree = (load(TIER_SCENE) as PackedScene).instantiate() as UpgradeTree
	host.add_child(tree)
	tree.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tier: TreeLevelDialog = tree.dialog()
	await TestFixtures.frames(host, 2)
	#The dialog's own hint (D4b tag) is read first so its scope opens on sys_none.
	Mercdave.show_hint(&"scene_TierPopup")
	Mercdave.ok()
	var sink: MercdaveScopeCases.WarnLog = MercdaveScopeCases.WarnLog.new()
	OS.add_logger(sink)
	tier.open_for("promotions")
	await MercdaveScopeCases.settle(host)
	if not Mercdave.card_open:
		Mercdave.toggle()
	await TestFixtures.frames(host, 3)
	OS.remove_logger(sink)
	var box: Rect2 = tier.get_global_rect()
	var at: Rect2 = layer.card.get_global_rect()
	TestFixtures.check(res, "TreeLevelDialog open: the card docks 344 wide 16 px beside its box with no script error",
		GuiFrameStack.top() == tier and layer.card.visible and is_equal_approx(at.size.x, CardPlacement.DOCK_W)
			and not at.intersects(box) and sink.errors == 0
			and (is_equal_approx(at.position.x, box.end.x + CardPlacement.DOCK_GAP) or is_equal_approx(at.end.x,
				box.position.x - CardPlacement.DOCK_GAP)),
		"box %s card %s errors %d" % [box, at, sink.errors])
	var card: HintCard = layer.card
	TestFixtures.check(res, "sys_none card is titled Mercdave with Ok only",
		Mercdave.current == HintBook.SYS_NONE and card.title.text == HintCard.TITLE_NONE and card.ok.visible
			and not card.next_hint.visible and not card.tell_more.visible and not card.step.visible,
		"current %s title %s" % [Mercdave.current, card.title.text])
	tier.close()
	tree.queue_free()
	await MercdaveScopeCases.settle(host)


static func _case_buttons(res: Dictionary, host: Node, hud: GameHUD, layer: MercdaveLayer) -> void:
	Mercdave.reset_for_tests()
	var card: HintCard = layer.card
	var win: SubWindow = hud.popup()
	var content: Control = win.open(MercdaveScopeCases.probe(MercdaveScopeCases.PROBE_A)) as Control
	var ids: Array[StringName] = MercdaveScopeCases.fresh_ids(2)
	MercdaveScopeCases.target(content, ids[0], Rect2(40, 40, 120, 40))
	await MercdaveScopeCases.settle(host)
	Mercdave.toggle()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "one mark: Next Hint hidden, step 1 of 1",
		Mercdave.current == ids[0] and card.visible and not card.next_hint.visible and card.step.text == "1 of 1",
		"current %s next %s step %s" % [Mercdave.current, card.next_hint.visible, card.step.text])
	MercdaveScopeCases.target(content, ids[1], Rect2(40, 120, 120, 40))
	var row: Dictionary = HintBook.row(ids[0])
	var had: bool = row.has("more")
	var kept: Variant = row.get("more", "")
	row["more"] = MORE_TEXT
	Mercdave.reset_for_tests()
	await MercdaveScopeCases.settle(host)
	Mercdave.show_hint(ids[0])
	await TestFixtures.frames(host, 2)
	var tell: Rect2 = card.tell_more.get_global_rect()
	var next: Rect2 = card.next_hint.get_global_rect()
	var ok: Rect2 = card.ok.get_global_rect()
	TestFixtures.check(res, "Ok sits right of Next Hint and Tell Me More by x extents",
		card.tell_more.visible and card.next_hint.visible and tell.end.x <= next.position.x + 0.5
			and next.end.x <= ok.position.x + 0.5 and card.step.text == "1 of 2",
		"tell %s next %s ok %s" % [tell, next, ok])
	#A second card: the layer sets its own card back to the width of the spot it picked on every resize.
	var docked: HintCard = (load(card.scene_file_path) as PackedScene).instantiate() as HintCard
	host.add_child(docked)
	docked.custom_minimum_size.x = CardPlacement.DOCK_W
	docked.reset_size()
	await TestFixtures.frames(host, 1)
	var row_min: float = (docked.ok.get_parent() as Control).get_combined_minimum_size().x
	TestFixtures.check(res, "a docked card with Tell Me More, Next Hint and Ok shown stays 344 wide",
		docked.tell_more.visible and docked.next_hint.visible and is_equal_approx(docked.size.x, CardPlacement.DOCK_W),
		"card %.2f wide, buttons row minimum %.2f" % [docked.size.x, row_min])
	docked.queue_free()
	card.tell_more.pressed.emit()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "Tell Me More shows the more text and hides itself after the press",
		Mercdave.showing_more and not card.tell_more.visible and card.body.text == MORE_TEXT,
		"more %s visible %s" % [Mercdave.showing_more, card.tell_more.visible])
	if had:
		row["more"] = kept
	else:
		row.erase("more")
	await _case_hover(res, host, card)
	await _case_card_devil(res, host, card, ids[0])
	win.close()
	await MercdaveScopeCases.settle(host)


#Real pointer motion: the card body, then Ok, keeps the +5 face; a point off the card drops it.
static func _case_hover(res: Dictionary, host: Node, card: HintCard) -> void:
	var rect: Rect2 = card.get_global_rect()
	var off_at: Vector2 = Vector2(4, 4) if not rect.has_point(Vector2(4, 4)) else rect.end + Vector2(8, 8)
	await _move(host, off_at)
	await _move(host, rect.position + Vector2(MARGIN, MARGIN) * 0.5)
	var on_body: bool = card.face.hovered and card.face.level() == MercdaveFace.HOVER_FACE
	await _move(host, card.ok.get_global_rect().get_center())
	var on_ok: bool = card.face.hovered and card.face.level() == MercdaveFace.HOVER_FACE
	await _move(host, off_at)
	TestFixtures.check(res, "pointer over the card body then Ok shows the +5 face; moving off restores the hint face",
		on_body and on_ok and not card.face.hovered and card.face.level() == Mercdave.face_level(),
		"body %s ok %s after %s" % [on_body, on_ok, card.face.hovered])


static func _move(host: Node, at: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	host.get_viewport().push_input(motion, true)
	await TestFixtures.frames(host, 1)


static func _case_card_devil(res: Dictionary, host: Node, card: HintCard, id: StringName) -> void:
	var hint: MercdaveHint = HintBook.hint(id)
	var kept: int = hint.face
	hint.face = DEVIL_FACE
	Mercdave.show_hint(id)
	await TestFixtures.frames(host, 2)
	var mat: ShaderMaterial = card.face.art.material as ShaderMaterial
	var devil_ok: bool = mat != null and mat.shader != null and mat.shader.resource_path == SHADER_PATH
	hint.face = 2
	Mercdave.show_hint(id)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "the card face takes the DevilNoise material on a devil hint and drops it on face 2",
		devil_ok and card.face.art.material == null, "devil %s after %s" % [devil_ok, card.face.art.material])
	hint.face = kept


static func _case_bell(res: Dictionary, host: Node, hud: GameHUD, layer: MercdaveLayer) -> void:
	var bell: NotificationBell = hud.bell() as NotificationBell
	if bell == null:
		TestFixtures.check(res, "the HUD has a NotificationBell for the card cases", false, "no bell")
		return
	bell.open_panel()
	await MercdaveScopeCases.settle(host)
	if not Mercdave.card_open:
		Mercdave.toggle()
	await TestFixtures.frames(host, 2)
	layer.card.global_position = Vector2(16, 300)
	var on_card: Vector2 = layer.card.get_global_rect().get_center()
	var away: Vector2 = Vector2(640, 600)
	var clear: bool = not bell.panel().get_global_rect().has_point(on_card)
	bell._input(_click(on_card))
	var kept: bool = bell.panel_open()
	Mercdave.close()
	await TestFixtures.frames(host, 1)
	clear = clear and not MercdaveLayer.has_point(away)
	bell._input(_click(away))
	TestFixtures.check(res, "a click on the card leaves the notification panel open; a click elsewhere closes it",
		clear and kept and not bell.panel_open(), "clear %s kept %s open %s" % [clear, kept, bell.panel_open()])
	bell.close_panel()
	await MercdaveScopeCases.settle(host)


static func _case_lock(res: Dictionary, host: Node, hud: GameHUD, layer: MercdaveLayer) -> void:
	var dialog: FeatureLockDialog = hud.open_lock_dialog(&"promotions")
	if dialog == null:
		TestFixtures.check(res, "the promotions FeatureLockDialog opens", false, "no dialog")
		return
	await MercdaveScopeCases.settle(host)
	if not Mercdave.card_open:
		Mercdave.toggle()
	await TestFixtures.frames(host, 3)
	var opened: bool = layer.card.visible
	var at: Vector2 = layer.card.ok.get_global_rect().get_center()
	host.get_viewport().push_input(_click(at), true)
	host.get_viewport().push_input(_click(at, false), true)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "FeatureLockDialog open: clicking Ok closes the card and the dialog stays open",
		opened and not Mercdave.card_open and not layer.card.visible and dialog.visible,
		"opened %s card %s dialog %s" % [opened, Mercdave.card_open, dialog.visible])
	dialog.close()
	await MercdaveScopeCases.settle(host)


#The merc viewer's top-left CGN tile: the card opens beside it; moving the tile moves the card.
static func _case_viewer(res: Dictionary, host: Node, hud: GameHUD, layer: MercdaveLayer) -> void:
	var viewer: MercViewer = hud.open_viewer(&"mercs") as MercViewer
	if viewer == null:
		TestFixtures.check(res, "the mercs viewer opens", false, "no viewer")
		return
	viewer.select_tab(MercViewer.TAB_NAMES.find(&"overview"))
	await MercdaveScopeCases.settle(host)
	Mercdave.show_hint(&"scene_AttributeBox")
	await MercdaveScopeCases.settle(host)
	var tile: Control = layer.control_for(&"scene_AttributeBox")
	var band: Rect2 = CardPlacement.band(layer.get_viewport_rect().size)
	var target: Rect2 = tile.get_global_rect() if tile != null else Rect2()
	var card: Rect2 = layer.card.get_global_rect()
	TestFixtures.check(res, "a top-left viewer tile gets the card beside it, not in the far corner",
		tile != null and layer.card.visible and not card.intersects(target) and CardPlacement.gap(card, target) <= 40.0
			and band.encloses(card),
		"tile %s card %s candidates %s" % [target, card, _scores(layer, target, band)])
	TestFixtures.check(res, "the card keeps its anchor after the mark leaves",
		tile != null and Mercdave.current == &"scene_AttributeBox" and not Mercdave.marks.has(&"scene_AttributeBox")
			and layer.card.visible and not card.intersects(target) and CardPlacement.gap(card, target) <= 40.0,
		"current %s marks %d gap %.1f" % [Mercdave.current, Mercdave.marks.size(), CardPlacement.gap(card, target)])
	var was: Vector2 = layer.card.global_position
	var moved: Rect2 = Rect2()
	if tile != null:
		tile.position += Vector2(0, 200)
		await TestFixtures.frames(host, 2)
		moved = tile.get_global_rect()
	var now: Rect2 = layer.card.get_global_rect()
	TestFixtures.check(res, "the card re-places itself when the shown target moves",
		tile != null and not now.position.is_equal_approx(was) and not now.intersects(moved),
		"was %s now %s target %s" % [was, now, moved])
	if tile != null:
		tile.position -= Vector2(0, 200)
	Mercdave.close()
	hud.popup().close()
	await MercdaveScopeCases.settle(host)


#An event card keeps off a HUD panel beside a top left target, off the open menu grid, off the panel that holds
#its target inside a full screen frame and off a modal panel over half the band, at 1280x720 and at 3840x2160, where
#the window draws the canvas at scale 3.
static func _case_event_avoid(res: Dictionary, host: Node, hud: GameHUD, layer: MercdaveLayer, screen: Vector2i) -> void:
	var window: Window = host.get_tree().root
	var kept: Vector2i = window.size
	window.size = screen
	layer.card.set_event_mode(true)
	layer.card.visible = true
	await TestFixtures.frames(host, 2)
	var met: Array[String] = []
	var scale: float = window.get_final_transform().x.x
	if absf(scale - screen.x / 1280.0) > 0.01:
		met.append("canvas scale %f" % scale)
	var root: Node = layer.get_parent()
	var probe: PanelContainer = PanelContainer.new()
	root.add_child(probe)
	probe.position = Vector2(398, 12)
	probe.size = Vector2(484, 231)
	await TestFixtures.frames(host, 1)
	_avoid_check(layer, Rect2(20, 20, 56, 56), probe.get_global_rect(), "beside panel", met)
	root.remove_child(probe)
	probe.free()
	var grid: Control = hud.find_children("*", "MenuGrid", true, false)[0] as Control
	var shown: bool = grid.visible
	grid.visible = true
	await TestFixtures.frames(host, 1)
	_avoid_check(layer, Rect2(), grid.get_global_rect(), "menu grid", met)
	grid.visible = shown
	var frame: Control = Control.new()
	root.add_child(frame)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	frame.add_child(panel)
	panel.position = Vector2(190, 151)
	panel.size = Vector2(900, 341)
	await TestFixtures.frames(host, 1)
	_avoid_check(layer, Rect2(966, 430, 102, 40), panel.get_global_rect(), "holding panel", met)
	root.remove_child(frame)
	frame.free()
	var modal: GuiModal = GuiModal.new()
	var backdrop: Control = Control.new()
	backdrop.name = "Backdrop"
	modal.add_child(backdrop)
	root.add_child(modal)
	modal.present()
	modal.position = Vector2(140, 150)
	modal.size = Vector2(1000, 450)
	await TestFixtures.frames(host, 1)
	_avoid_check(layer, Rect2(600, 300, 60, 40), modal.panel_rect(), "wide modal", met)
	modal.close()
	root.remove_child(modal)
	modal.free()
	layer.place_line(&"", Rect2(), Rect2())
	layer.card.set_event_mode(false)
	window.size = kept
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, ("at %s the event card keeps off the panel beside it, the menu grid, the panel holding its"
		+ " target and a wide modal panel") % screen, met.is_empty(), str(met))


#An event card moved over a shown map label hides every label under it, and the hidden label comes back once the
#card moves off.
static func _case_label_cover(res: Dictionary, host: Node, hud: GameHUD, layer: MercdaveLayer) -> void:
	if not MapData.has_bake() or not ResourceLoader.exists(LABELS_SCENE):
		TestFixtures.skip(res, "the event card hides the map labels under it", "needs the terrain bake and the MapLabels scene")
		return
	var view: MapView = MapTestFixtures.make_view(host)
	var labels: MapLabels = (load(LABELS_SCENE) as PackedScene).instantiate() as MapLabels
	labels.map_view_path = NodePath("../" + String(view.name))
	host.add_child(labels)
	hud.map_labels.visible = false
	await TestFixtures.frames(host, 3)
	var shown: PackedInt32Array = labels.visible_records()
	if shown.is_empty():
		TestFixtures.skip(res, "the event card hides the map labels under it", "no map label is shown")
	else:
		await _label_cover_check(res, host, layer, labels, shown)
	hud.map_labels.visible = true
	labels.queue_free()
	view.queue_free()
	await TestFixtures.frames(host, 2)


static func _label_cover_check(res: Dictionary, host: Node, layer: MercdaveLayer, labels: MapLabels,
		shown: PackedInt32Array) -> void:
	layer.card.set_event_mode(true)
	layer.card.visible = true
	layer.place_line(&"", Rect2(), Rect2())
	await TestFixtures.frames(host, 2)
	var under: Rect2 = labels.shown_rects()[0]
	layer.jitter(under.get_center() - layer.card.get_global_rect().get_center())
	await TestFixtures.frames(host, 2)
	var card: Rect2 = layer.card.get_global_rect()
	var rects: Array[Rect2] = labels.shown_rects()
	var met: int = 0
	var bright: Array[int] = []
	for k: int in mini(shown.size(), rects.size()):
		if rects[k].intersects(card):
			met += 1
			if labels.label_alpha(shown[k]) > 0.0:
				bright.append(shown[k])
	TestFixtures.check(res, "the event card hides every map label under it", met > 0 and bright.is_empty(),
		"met %d drawn %s card %s" % [met, bright, card])
	layer.jitter(Vector2.ZERO)
	layer.card.visible = false
	layer.card.set_event_mode(false)
	layer.refresh()
	await TestFixtures.frames(host, 2)
	var back: bool = not labels.faded(shown[0]) or (layer.card.visible and layer.card.get_global_rect().intersects(under))
	TestFixtures.check(res, "a label the card leaves is drawn at full alpha again", back, "")


static func _avoid_check(layer: MercdaveLayer, target: Rect2, panel: Rect2, label: String, met: Array[String]) -> void:
	layer.place_line(&"", Rect2(), target)
	var card: Rect2 = layer.card.get_global_rect()
	if card.intersects(panel) or card.intersects(target) or not card.has_area():
		met.append("%s: card %s panel %s target %s avoid %s" % [label, card, panel, target,
			layer.avoid_rects(CardPlacement.band(layer.get_viewport_rect().size))])


#"name score gap" for every candidate CardPlacement.place weighs, with the marks and controls the layer passes.
static func _scores(layer: MercdaveLayer, target: Rect2, band: Rect2) -> String:
	var marks: Array[Rect2] = []
	for id: StringName in Mercdave.marks:
		var box: Control = layer.control_for(id)
		marks.append(box.get_global_rect() if box != null else Rect2())
	var current: int = Mercdave.marks.find(Mercdave.current)
	var shown: Control = layer.control_for(Mercdave.current)
	if current < 0 and shown != null:
		marks.append(shown.get_global_rect())
		current = marks.size() - 1
	var scope: Node = layer._root if is_instance_valid(layer._root) else layer.get_parent()
	var controls: Array[Rect2] = HintScope.control_rects(scope, layer)
	var card_h: float = layer.card.size.y
	var rects: Array[Rect2] = CardPlacement.candidates(target, card_h, marks, current, band)
	var sides: int = rects.size() - CardPlacement.SPOTS.size()
	var out: Array[String] = []
	for i: int in rects.size():
		var label: String = "beside%d" % i if i < sides else "spot%d" % (i - sides)
		out.append("%s %s %.2f %.2f" % [label, rects[i].position, CardPlacement.score(rects[i], marks, current,
			controls), CardPlacement.gap(rects[i], target) / CardPlacement.NEAR_UNIT])
	return "; ".join(out)


static func _click(at: Vector2, down: bool = true) -> InputEventMouseButton:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	click.position = at
	click.global_position = at
	return click
