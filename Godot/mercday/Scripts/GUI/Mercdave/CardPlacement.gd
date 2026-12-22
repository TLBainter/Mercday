class_name CardPlacement

#Where the MercDave card opens: beside the box of the open frame (right, then left) when it fits
#without covering the box. Free placement first tries beside the current target (right, left, below,
#above; DOCK_W wide, DOCK_GAP away, inside the band, never over the target, skipped when it covers more
#than HEAVY_COVER of another marked box), then the six spots; every candidate is scored by cover plus
#its gap to the target divided by NEAR_UNIT, lowest wins, ties keep the earlier candidate. A target below
#the band (a bottom bar item) gets the card's bottom on the band's bottom edge (the bar top), its left
#edge on the target, whatever that covers. Only the free placements keep the MIN_H reserve.
#An event line may name a pos: one of ANCHORS, beside (the free search around the target), or time and guild
#(the free search around pos_rect); a width above 0 replaces DOCK_W and FREE_W.
#A free placement never covers the current target or an avoid rect while a candidate stays clear of them: a wide card
#narrows step by step down to DOCK_W, then takes the side of what it keeps clear of with the most room in area, then
#in view. When nothing stays clear of every avoid rect, the last avoid rect is let go and the search runs again, down to
#the current target alone.

const DOCK_W: float = 344.0
const FREE_W: float = 384.0
const DOCK_GAP: float = 16.0
const MIN_H: float = 158.0
const CURRENT_WEIGHT: float = 3.0
const CONTROL_COST: float = 0.5
const NEAR_UNIT: float = 150.0
const HEAVY_COVER: float = 0.5
const ANCHOR_SIDE: float = 16.0
const ANCHOR_BOTTOM: float = 8.0
const ANCHOR_MARGIN: float = 8.0
const ANCHORS: Array[StringName] = [&"tl", &"tc", &"tr", &"ml", &"c", &"mr", &"bl", &"bc", &"br"]
const SPOTS: Array[Vector2] = [Vector2(880, 474), Vector2(16, 474), Vector2(880, 16), Vector2(16, 16),
	Vector2(448, 474), Vector2(448, 16)]
const NARROW_STEP: float = 88.0
const SLIDE_PASSES: int = 3
const SLIDE_BEAM: int = 16
const RING_CLEAR: float = HintFocus.EVENT_PAD_PX + MercdaveLayer.OUTLINE_PX


static func band(view: Vector2) -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(view.x, GuiFrameStack.band_height(view.y)))


#The box a card docks beside: the panel of a GuiModal, the rect of another frame, empty for the HUD.
static func box_of(root: Control) -> Rect2:
	if root == null:
		return Rect2()
	if root is GuiModal:
		return (root as GuiModal).panel_rect()
	return root.get_global_rect()


#The card rect. marks are the rects of the marked targets; current indexes the shown one (-1: none). A free placement
#that covers a content rect or the focus ring is replaced by the least covering option of least_cover.
static func place(card_h: float, box: Rect2, marks: Array[Rect2], current: int, controls: Array[Rect2],
		area: Rect2, pos: StringName = &"", pos_rect: Rect2 = Rect2(), width: float = 0.0,
		avoid: Array[Rect2] = [], view: Rect2 = Rect2(), content: Array[Rect2] = []) -> Rect2:
	var auto: bool = pos == &"" or pos == &"auto" or pos == &"time" or pos == &"guild"
	if not auto and pos != &"beside":
		return anchor(pos, Vector2(width if width > 0.0 else FREE_W, card_h), area)
	var around: bool = (pos == &"time" or pos == &"guild") and pos_rect.has_area()
	if around:
		marks = marks.duplicate()
		marks.append(pos_rect)
		current = marks.size() - 1
	var target: Rect2 = marks[current] if 0 <= current and current < marks.size() else Rect2()
	var at: Rect2 = free_place(card_h, box, marks, current, controls, area, auto and not around, auto, width, avoid,
		view)
	if content.is_empty():
		return at
	var ring: Rect2 = target.grow(RING_CLEAR) if width > 0.0 and target.has_area() else target
	if not covers(at, ring, content):
		return at
	var better: Rect2 = least_cover(card_h, width, area, ring, content, target, avoid, at)
	return better if better.has_area() else at


#The free placement of place: docked beside box when dock and it fits, the bottom centre for an untargeted line when
#auto, above the bar for a target below area, else the clear or lowest scored candidate.
static func free_place(card_h: float, box: Rect2, marks: Array[Rect2], current: int, controls: Array[Rect2],
		area: Rect2, dock: bool, auto: bool, width: float, avoid: Array[Rect2], view: Rect2) -> Rect2:
	var free_w: float = width if width > 0.0 else FREE_W
	var has_target: bool = 0 <= current and current < marks.size() and marks[current].has_area()
	if width > 0.0 and auto and not has_target and not box.has_area():
		var bottom: Rect2 = anchor(&"bc", Vector2(free_w, card_h), area)
		if not covers(bottom, Rect2(), avoid):
			return bottom
	if box.has_area() and dock:
		var wanted: Vector2 = Vector2(width if width > 0.0 else DOCK_W, card_h)
		var dock_gap: float = DOCK_GAP - TooltipPanel.GAP
		var docked: Rect2 = Rect2(TooltipPanel.tip_position(box.grow_individual(dock_gap, 0.0, dock_gap, 0.0), wanted,
			area, &"right"), wanted)
		if not docked.intersects(box):
			return clamp_top(docked, area)
	var current_rect: Rect2 = marks[current] if 0 <= current and current < marks.size() else Rect2()
	if current_rect.has_area() and current_rect.position.y >= area.end.y:
		return above_bar(current_rect, card_h, area, width)
	var keep: Array[Rect2] = avoid.duplicate()
	var found: Rect2 = clear_spot(card_h, marks, current, controls, area, view, width, free_w, keep)
	while not found.has_area() and not keep.is_empty():
		keep.pop_back()
		found = clear_spot(card_h, marks, current, controls, area, view, width, free_w, keep)
	if found.has_area():
		return found
	var options: Array[Rect2] = []
	for rect: Rect2 in candidates(current_rect, card_h, marks, current, area, width):
		options.append(clamp_top(rect, area))
	return lowest(options, marks, current, controls, current_rect)


#The option that covers the least content area and never the ring: beside target and the ANCHORS at width and at
#DOCK_W, for a target below area the card above the bar slid left off the content it covers, and each of them moved
#by slides once, then again up to SLIDE_PASSES times while no option clear of the ring and of the avoid rects still kept
#is clear of the content; each pass after the first moves only the SLIDE_BEAM cheapest options it found.
#Options clear of every avoid rect come first; while none is, the last avoid rect is let go. Equal cover goes to the
#option nearest target, or with no target to the option whose centre is nearest prefer. Empty when every option touches
#the ring.
static func least_cover(card_h: float, width: float, area: Rect2, ring: Rect2, content: Array[Rect2], target: Rect2,
		avoid: Array[Rect2] = [], prefer: Rect2 = Rect2()) -> Rect2:
	var frontier: Array[Rect2] = []
	var below: bool = target.has_area() and target.position.y >= area.end.y
	for w: float in ([width, DOCK_W] if width > DOCK_W else [DOCK_W]):
		var size: Vector2 = Vector2(w, card_h)
		if target.has_area() and not below:
			frontier.append_array(beside(target, card_h, area, w))
		for key: StringName in ANCHORS:
			frontier.append(anchor(key, size, area))
		if below:
			frontier.append(slid_above_bar(target, card_h, area, w, content))
	var costs: Dictionary = {}
	var passes: int = 0
	while not frontier.is_empty():
		var clear: bool = false
		var fresh: Array[Rect2] = []
		for rect: Rect2 in frontier:
			if costs.has(rect):
				continue
			var cost: float = 0.0
			for item: Rect2 in content:
				cost += rect.intersection(item).get_area()
			costs[rect] = cost
			fresh.append(rect)
		var kept: Array[Rect2] = kept_avoid(costs, ring, avoid)
		for rect: Rect2 in fresh:
			clear = clear or (costs[rect] <= 0.0 and not covers(rect, ring, kept))
		if passes >= SLIDE_PASSES or (clear and passes > 0):
			break
		var next: Array[Rect2] = []
		for rect: Rect2 in (cheapest(fresh, costs, SLIDE_BEAM) if passes > 0 else fresh):
			next.append_array(slides(rect, area, content, ring))
		frontier = next
		passes += 1
	var keep: Array[Rect2] = kept_avoid(costs, ring, avoid)
	var best: Rect2 = Rect2()
	var best_cost: float = INF
	var best_gap: float = INF
	for rect: Rect2 in costs:
		if covers(rect, ring, keep):
			continue
		var cost: float = costs[rect]
		var apart: float = gap(rect, target) if target.has_area() \
			else rect.get_center().distance_to(prefer.get_center())
		if cost < best_cost or (is_equal_approx(cost, best_cost) and apart < best_gap):
			best = rect
			best_cost = cost
			best_gap = apart
	return best


#avoid less its last rects, let go one by one while every option in costs touches ring or a rect still kept.
static func kept_avoid(costs: Dictionary, ring: Rect2, avoid: Array[Rect2]) -> Array[Rect2]:
	var keep: Array[Rect2] = avoid.duplicate()
	while not keep.is_empty() and costs.keys().all(func(rect: Rect2) -> bool: return covers(rect, ring, keep)):
		keep.pop_back()
	return keep


#The width limit of the next placement of an event card: width, lowered to the width placed took but never under DOCK_W.
#A card placed narrower is never placed wider again, so a text that rewraps at the new width cannot swing the card
#between two widths.
static func capped(width: float, placed: Rect2) -> float:
	return minf(width, maxf(DOCK_W, placed.size.x)) if placed.has_area() else width


#The count rects with the lowest cost in costs, cheaper first, equal costs in their order in rects.
static func cheapest(rects: Array[Rect2], costs: Dictionary, count: int) -> Array[Rect2]:
	var left: Array[Rect2] = rects.duplicate()
	var out: Array[Rect2] = []
	while out.size() < count and not left.is_empty():
		var at: int = 0
		for i: int in range(1, left.size()):
			if costs[left[i]] < costs[left[at]]:
				at = i
		out.append(left[at])
		left.remove_at(at)
	return out


#rect moved right, left, down and up just past the content rects it covers, ANCHOR_MARGIN off them and on to the edge of
#ring when it would touch ring, kept inside area.
static func slides(rect: Rect2, area: Rect2, content: Array[Rect2], ring: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var hit: Rect2 = Rect2()
	for item: Rect2 in content:
		if rect.intersects(item):
			hit = item if not hit.has_area() else hit.merge(item)
	if not hit.has_area():
		return out
	var inner: Rect2 = area.grow(-ANCHOR_MARGIN)
	var edges: Array[Vector2] = [Vector2(ring.end.x, rect.position.y),
		Vector2(ring.position.x - rect.size.x, rect.position.y),
		Vector2(rect.position.x, ring.end.y),
		Vector2(rect.position.x, ring.position.y - rect.size.y)]
	var spots: Array[Vector2] = [Vector2(hit.end.x + ANCHOR_MARGIN, rect.position.y),
		Vector2(hit.position.x - ANCHOR_MARGIN - rect.size.x, rect.position.y),
		Vector2(rect.position.x, hit.end.y + ANCHOR_MARGIN),
		Vector2(rect.position.x, hit.position.y - ANCHOR_MARGIN - rect.size.y)]
	for i: int in spots.size():
		var moved: Rect2 = Rect2(spots[i], rect.size)
		if ring.has_area() and moved.intersects(ring):
			moved.position = edges[i]
		if inner.encloses(moved):
			out.append(moved)
	return out


#above_bar moved left past each content rect it covers, ANCHOR_MARGIN off it, while it stays inside area.
static func slid_above_bar(target: Rect2, card_h: float, area: Rect2, width: float, content: Array[Rect2]) -> Rect2:
	var rect: Rect2 = above_bar(target, card_h, area, width)
	var moved: bool = true
	while moved:
		moved = false
		for item: Rect2 in content:
			var x: float = item.position.x - ANCHOR_MARGIN - rect.size.x
			if rect.intersects(item) and x < rect.position.x and x >= area.position.x:
				rect.position.x = x
				moved = true
	return rect


#The best candidate clear of the current target (of its focus ring with a width above 0) and avoid, narrowed step by
#step down to DOCK_W, else the roomiest side of area beside them, else of view (the bottom bar too); empty when nothing
#stays clear.
static func clear_spot(card_h: float, marks: Array[Rect2], current: int, controls: Array[Rect2], area: Rect2,
		view: Rect2, width: float, free_w: float, avoid: Array[Rect2]) -> Rect2:
	var target: Rect2 = marks[current] if 0 <= current and current < marks.size() else Rect2()
	var ring: Rect2 = target.grow(RING_CLEAR) if width > 0.0 and target.has_area() else target
	var w: float = width
	while true:
		var clear: Array[Rect2] = []
		for rect: Rect2 in candidates(target, card_h, marks, current, area, w):
			var at: Rect2 = clamp_top(rect, area)
			if not covers(at, ring, avoid):
				clear.append(at)
		if not clear.is_empty():
			return lowest(clear, marks, current, controls, target)
		if w <= DOCK_W:
			break
		w = maxf(DOCK_W, w - NARROW_STEP)
	var keep: Rect2 = ring
	for rect: Rect2 in avoid:
		keep = rect if not keep.has_area() else keep.merge(rect)
	var side: Rect2 = roomiest(keep, Vector2(free_w, card_h), area)
	if not side.has_area() and view.has_area():
		side = roomiest(keep, Vector2(free_w, card_h), view)
	return side


#True when card covers target or any avoid rect.
static func covers(card: Rect2, target: Rect2, avoid: Array[Rect2]) -> bool:
	if target.has_area() and card.intersects(target):
		return true
	for rect: Rect2 in avoid:
		if rect.has_area() and card.intersects(rect):
			return true
	return false


#The option with the lowest score plus gap to target over NEAR_UNIT; ties keep the earlier option.
static func lowest(options: Array[Rect2], marks: Array[Rect2], current: int, controls: Array[Rect2],
		target: Rect2) -> Rect2:
	var best: Rect2 = options[0]
	var best_score: float = INF
	for rect: Rect2 in options:
		var value: float = score(rect, marks, current, controls) + gap(rect, target) / NEAR_UNIT
		if value < best_score - 0.01:
			best = rect
			best_score = value
	return best


#The card beside keep in the side of view with the most room that holds it, narrowed down to DOCK_W to fit and
#centred on keep; empty when no side holds it.
static func roomiest(keep: Rect2, size: Vector2, view: Rect2) -> Rect2:
	if not keep.has_area():
		return Rect2()
	var sides: Array[Rect2] = [
		Rect2(view.position.x, keep.end.y, view.size.x, view.end.y - keep.end.y),
		Rect2(view.position.x, view.position.y, view.size.x, keep.position.y - view.position.y),
		Rect2(keep.end.x, view.position.y, view.end.x - keep.end.x, view.size.y),
		Rect2(view.position.x, view.position.y, keep.position.x - view.position.x, view.size.y)]
	var best: Rect2 = Rect2()
	var best_area: float = 0.0
	for side: Rect2 in sides:
		var room: Rect2 = side.grow(-ANCHOR_MARGIN)
		var w: float = minf(size.x, room.size.x)
		if w < DOCK_W or size.y > room.size.y or room.get_area() <= best_area:
			continue
		var at: Vector2 = keep.get_center() - Vector2(w, size.y) * 0.5
		at.x = clampf(at.x, room.position.x, room.end.x - w)
		at.y = clampf(at.y, room.position.y, room.end.y - size.y)
		best = Rect2(at, Vector2(w, size.y))
		best_area = room.get_area()
	return best


#The free placement candidates in order: the rects beside target that are not heavy, then the SPOTS.
#A width above 0 sizes every candidate and keeps the spots inside area.
static func candidates(target: Rect2, card_h: float, marks: Array[Rect2], current: int, area: Rect2,
		width: float = 0.0) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if target.has_area():
		for rect: Rect2 in beside(target, card_h, area, width):
			if not heavy(rect, marks, current):
				out.append(rect)
	for spot: Vector2 in SPOTS:
		if width > 0.0:
			var x: float = clampf(spot.x, area.position.x + ANCHOR_SIDE, area.end.x - ANCHOR_SIDE - width)
			out.append(Rect2(Vector2(x, spot.y), Vector2(width, card_h)))
		else:
			out.append(Rect2(spot, Vector2(FREE_W, card_h)))
	return out


#The rects beside target, DOCK_GAP from it after the top clamp, that fit the band: right, left, below, above. With a
#width above 0, below and above centre on a target wider than the card, keep ANCHOR_MARGIN from the band edges, and a
#rect closer than RING_CLEAR to the target (inside its focus ring) is dropped.
static func beside(target: Rect2, card_h: float, area: Rect2, width: float = 0.0) -> Array[Rect2]:
	var size: Vector2 = Vector2(width if width > 0.0 else DOCK_W, card_h)
	var wide: bool = width > 0.0 and target.size.x > size.x
	var mid_x: float = target.get_center().x - size.x * 0.5 if wide else target.position.x
	var min_gap: float = RING_CLEAR if width > 0.0 else 0.0
	var tries: Array[Rect2] = [Rect2(Vector2(target.end.x + DOCK_GAP, target.position.y), size),
		Rect2(Vector2(target.position.x - DOCK_GAP - size.x, target.position.y), size),
		Rect2(Vector2(mid_x, target.end.y + DOCK_GAP), size),
		Rect2(Vector2(mid_x, target.position.y - DOCK_GAP - size.y), size)]
	var inner: Rect2 = area.grow(-ANCHOR_MARGIN)
	var out: Array[Rect2] = []
	for i: int in tries.size():
		var rect: Rect2 = tries[i]
		if i < 2:
			rect.position.y = clampf(rect.position.y, area.position.y, area.end.y - size.y)
		else:
			rect.position.x = clampf(rect.position.x, area.position.x, area.end.x - size.x)
			if width > 0.0 and inner.size.x >= size.x:
				rect.position.x = clampf(rect.position.x, inner.position.x, inner.end.x - size.x)
		rect = clamp_top(rect, area)
		var apart: float = gap(rect, target)
		if area.encloses(rect) and not rect.intersects(target) and apart >= min_gap and apart <= DOCK_GAP + 0.5:
			out.append(rect)
	return out


#A target below the band (a bottom bar item): the card sits on the band's bottom edge, its left edge on the
#target, moved left only as far as the band needs; the real card height, no MIN_H reserve.
static func above_bar(target: Rect2, card_h: float, area: Rect2, width: float = 0.0) -> Rect2:
	var size: Vector2 = Vector2(width if width > 0.0 else DOCK_W, card_h)
	var x: float = clampf(target.position.x, area.position.x, area.end.x - size.x)
	var top: float = maxf(area.position.y, area.end.y - card_h)
	return Rect2(Vector2(x, top), size)


#The shortest distance between two rects; 0 when they touch, overlap or target has no area.
static func gap(card: Rect2, target: Rect2) -> float:
	if not target.has_area():
		return 0.0
	var dx: float = maxf(0.0, maxf(target.position.x - card.end.x, card.position.x - target.end.x))
	var dy: float = maxf(0.0, maxf(target.position.y - card.end.y, card.position.y - target.end.y))
	return Vector2(dx, dy).length()


#The covered share of each marked target (the current one weighs 3) plus 0.5 per covered control.
static func score(card: Rect2, marks: Array[Rect2], current: int, controls: Array[Rect2]) -> float:
	var total: float = 0.0
	for i: int in marks.size():
		var mark: Rect2 = marks[i]
		if mark.has_area():
			var share: float = card.intersection(mark).get_area() / mark.get_area()
			total += share * (CURRENT_WEIGHT if i == current else 1.0)
	for rect: Rect2 in controls:
		if card.intersects(rect):
			total += CONTROL_COST
	return total


#True when card covers more than HEAVY_COVER of any marked box other than the current one.
static func heavy(card: Rect2, marks: Array[Rect2], current: int) -> bool:
	for i: int in marks.size():
		var mark: Rect2 = marks[i]
		if i != current and mark.has_area() and card.intersection(mark).get_area() / mark.get_area() > HEAVY_COVER:
			return true
	return false


#The rect of an ANCHORS pos: 16 px from the sides and the top, centred, or 8 px above the bottom of area,
#kept 8 px inside area. An unknown pos gives the bc rect.
static func anchor(pos: StringName, size: Vector2, area: Rect2) -> Rect2:
	var key: String = String(pos) if ANCHORS.has(pos) else "bc"
	var col: String = "c" if key == "c" else key.substr(1, 1)
	var row: String = "m" if key == "c" else key.substr(0, 1)
	var x: float = area.position.x + (area.size.x - size.x) * 0.5
	if col == "l":
		x = area.position.x + ANCHOR_SIDE
	elif col == "r":
		x = area.end.x - ANCHOR_SIDE - size.x
	var y: float = area.position.y + (area.size.y - size.y) * 0.5
	if row == "t":
		y = area.position.y + ANCHOR_SIDE
	elif row == "b":
		y = area.end.y - ANCHOR_BOTTOM - size.y
	x = clampf(x, area.position.x + ANCHOR_MARGIN, maxf(area.position.x + ANCHOR_MARGIN, area.end.x - ANCHOR_MARGIN - size.x))
	y = clampf(y, area.position.y + ANCHOR_MARGIN, maxf(area.position.y + ANCHOR_MARGIN, area.end.y - ANCHOR_MARGIN - size.y))
	return Rect2(Vector2(x, y), size)


static func clamp_top(card: Rect2, area: Rect2) -> Rect2:
	var out: Rect2 = card
	out.position.y = maxf(area.position.y, minf(out.position.y, area.end.y - maxf(MIN_H, out.size.y)))
	return out
