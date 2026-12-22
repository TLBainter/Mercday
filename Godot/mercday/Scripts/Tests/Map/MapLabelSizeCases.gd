extends RefCounted

#Overlay cases for land regions and POIs across the zoom range, their presence over real frames, and the continuous
#label size: the Label scale band, a drawn size that follows the camera height and outline and chip widths that follow it.

const LAND_REGION: PackedStringArray = ["wood", "mountains"]
const BAND_STEP: int = 5
const BAND: Vector2 = Vector2(0.9, 1.1)
const FRAMES: int = 30
const ZOOM_NUDGE_S: float = 0.02
const MOVED_PX: float = 0.01
const STILL_PX: float = 1.0e-4
const EXACT_PX: float = 1.0e-3
const RAISE_LEVELS: int = 4
const ROW_PX: float = 2.0
const ROW_SCALE: float = 0.02
const ROW_SEARCH_PX: float = 400.0
const WALK_PX: float = 10.0
const WALK_FROM: int = 60
const WALK_PAST: int = 30
const FLOOR_RAISE: Vector2i = Vector2i(12, 15)
const FLOOR_PAST_PX: int = 25
const FLOOR_STEP_PX: int = 5


static func run(res: Dictionary, host: Node, labels: MapLabels, view: MapView, data: MapLabelSet) -> void:
	var cam: MapCamera = view.camera()
	var z0: float = cam.zoom_target()
	labels._set_hover(-1)
	var region: int = _pick(data, MapLabelSet.Tier.REGION, LAND_REGION)
	var poi: int = _pick(data, MapLabelSet.Tier.POI, PackedStringArray())
	if region < 0 or poi < 0:
		TestFixtures.check(res, "a wood or mountain region and a POI lie inside the camera bounds", false,
			"region %d poi %d" % [region, poi])
		return
	var recs: PackedInt32Array = PackedInt32Array([region, poi])
	_zoom_cases(res, labels, cam, data, recs)
	await _frame_case(res, host, labels, cam, data, recs)
	_continuity_case(res, labels, cam, data, region)
	_raised_anchor_case(res, labels, cam)
	_floor_case(res, labels, cam, poi)
	MapLabelTests._zoom_to(cam, z0)
	labels.refresh()


#First record of tier inside the camera bounds whose category is listed (any category when cats is empty);
#stations and junctions are skipped.
static func _pick(data: MapLabelSet, tier: int, cats: PackedStringArray) -> int:
	for i: int in data.of_tier(tier):
		var at: Vector2 = Vector2(data.pos[i].x, data.pos[i].z)
		if not MapCamera.clamp_img(at).is_equal_approx(at):
			continue
		if not cats.is_empty() and not cats.has(data.categories[i]):
			continue
		if data.texts[i].ends_with(" Station") or data.texts[i].ends_with(" Junction"):
			continue
		return i
	return -1


static func _ground(data: MapLabelSet, i: int) -> Vector2:
	return Vector2(data.pos[i].x, data.pos[i].z)


#Centred at ZOOM_MAX and ZOOM_DEFAULT each record is itself shown; at ZOOM_MIN it draws at the vanish curve of its
#anchor's screen row, floored at LABEL_DRAWN_MIN_SCALE when admitted, and is a candidate exactly when the curve at its
#flat image point admits it.
static func _zoom_cases(res: Dictionary, labels: MapLabels, cam: MapCamera, data: MapLabelSet,
		recs: PackedInt32Array) -> void:
	var bad: PackedStringArray = PackedStringArray()
	var mins: PackedStringArray = PackedStringArray()
	for z: float in [MapConst.ZOOM_MAX, MapConst.ZOOM_DEFAULT, MapConst.ZOOM_MIN]:
		MapLabelTests._zoom_to(cam, z)
		for rec: int in recs:
			MapLabelTests._look(labels, cam, _ground(data, rec))
			var tier: int = data.tiers[rec]
			var cat: String = data.categories[rec]
			if z != MapConst.ZOOM_MIN:
				if not labels.visible_records().has(rec):
					bad.append("%s zoom %.2f" % [data.texts[rec], cam.zoom()])
				continue
			var near: float = MapLabels.near_depth(cam)
			var title: bool = MapLabels.is_title(tier, cat)
			var d: float = MapLabels.anchor_depth(cam, labels.world_anchor_of(rec)) - near
			var want_admit: float = MapLabels.distance_scale(MapLabels.ground_depth(cam, _ground(data, rec)) - near, tier, title)
			var s: float = labels.scale_of(rec)
			var a: float = labels.admit_scale_of(rec)
			var admit: bool = MapLabels.admits(tier, cat, a)
			var want: float = MapLabels.distance_scale(d, tier, title)
			want = maxf(want, MapConst.LABEL_DRAWN_MIN_SCALE) if admit else want
			mins.append("%s %.3f/%.3f %s" % [data.texts[rec], s, a, admit])
			if not is_equal_approx(s, want) or not is_equal_approx(a, want_admit) or labels.candidate_records().has(rec) != admit:
				bad.append("%s zoom %.2f scale %.3f want %.3f admit %.3f want %.3f" % [data.texts[rec], cam.zoom(), s, want, a,
					want_admit])
	TestFixtures.check(res, "a %s region and a POI show centred at ZOOM_MAX and ZOOM_DEFAULT; at ZOOM_MIN they follow"
		% data.categories[recs[0]] + " the vanish curve", bad.is_empty(), "%s min %s" % [bad, mins])


#Aimed at with real frames and no presence settle, each record's pool Label is drawn: alpha above 0 and a font size
#at least the whole step of its rest exact size.
static func _frame_case(res: Dictionary, host: Node, labels: MapLabels, cam: MapCamera, data: MapLabelSet,
		recs: PackedInt32Array) -> void:
	MapLabelTests._zoom_to(cam, MapConst.ZOOM_DEFAULT)
	var bad: PackedStringArray = PackedStringArray()
	for rec: int in recs:
		MapLabelTests._look(labels, cam, MapConst.PLAY_RECT.position)
		labels.settle_presence()
		MapLabelTests._look(labels, cam, _ground(data, rec))
		for _i: int in FRAMES:
			await host.get_tree().process_frame
		var slot: int = labels.slot_of(rec)
		var lbl: Label = labels._pool[slot] if slot >= 0 else null
		var a: float = lbl.modulate.a if lbl != null else -1.0
		var px: int = lbl.get_theme_font_size(&"font_size") if lbl != null else -1
		var least: int = maxi(1, roundi(MapLabelStyle.font_size(data.tiers[rec], data.categories[rec], false)
			* labels.font_k(rec)))
		if lbl == null or not lbl.visible or a <= 0.0 or px < least:
			bad.append("%s slot %d alpha %.3f size %d least %d" % [data.texts[rec], slot, a, px, least])
	TestFixtures.check(res, "after %d real frames a centred region and POI Label has alpha above 0 and its font step"
		% FRAMES, bad.is_empty(), str(bad))


#Drawn labels at two camera heights less than one font step apart. From BAND_STEP up the Label scale stays in BAND;
#small labels draw at their exact size with a wider scale ratio, so at every step the font step times the scale is
#the exact size. A label on the same step changes drawn size between the heights. Outline and chip border are the
#MapLabelStyle.widths of the Label scale and size factor, so their drawn widths stay within half a px of ws times that factor.
static func _continuity_case(res: Dictionary, labels: MapLabels, cam: MapCamera, data: MapLabelSet, rec: int) -> void:
	MapLabelTests._zoom_to(cam, MapConst.ZOOM_DEFAULT)
	MapLabelTests._look(labels, cam, _ground(data, rec))
	labels.settle_presence()
	var a: Dictionary = _snapshot(labels)
	var h0: float = cam.transform.origin.y
	cam.zoom_step(1)
	cam.step(ZOOM_NUDGE_S)
	labels.refresh()
	var b: Dictionary = _snapshot(labels)
	var h1: float = cam.transform.origin.y
	cam.settle()
	MapLabelTests._zoom_to(cam, MapConst.ZOOM_DEFAULT)
	labels.refresh()
	var ws: float = labels._ws
	var out_band: PackedStringArray = PackedStringArray()
	var off_exact: PackedStringArray = PackedStringArray()
	var off_width: PackedStringArray = PackedStringArray()
	for snap: Dictionary in [a, b]:
		for i: int in snap:
			var row: Array = snap[i]
			var step: int = row[0]
			var sc: float = row[1]
			if step >= BAND_STEP and (sc < BAND.x - 1.0e-4 or sc > BAND.y + 1.0e-4):
				out_band.append("%s step %d scale %.3f" % [data.texts[i], step, sc])
			if absf(step * sc - float(row[5])) > EXACT_PX:
				off_exact.append("%s step %d scale %.4f exact %.4f" % [data.texts[i], step, sc, row[5]])
			var w: Vector4i = MapLabelStyle.widths(ws, sc, float(row[6]))
			var border: int = row[4]
			var far: float = 0.5 * sc + 1.0e-4
			if int(row[3]) != w.w or (border >= 0 and (border != w.x
					or (border > 1 and absf(border * sc - MapLabelStyle.CHIP_BORDER * ws * float(row[6])) > far))):
				off_width.append("%s scale %.3f outline %d/%d border %d/%d" % [data.texts[i], sc, row[3], w.w, border, w.x])
	TestFixtures.check(res, "every drawn label at font step %d or more has a Label scale within %.1f..%.1f" % [BAND_STEP,
		BAND.x, BAND.y], not a.is_empty() and out_band.is_empty(), str(out_band.slice(0, 6)))
	TestFixtures.check(res, "every drawn label at every font step draws at its exact size: step times scale",
		not a.is_empty() and off_exact.is_empty(), str(off_exact.slice(0, 6)))
	var chips: int = 0
	for i: int in a:
		var row: Array = a[i]
		if int(row[4]) >= 0 and int(row[4]) == MapLabelStyle.widths(ws, float(row[1]), float(row[6])).x:
			chips += 1
	TestFixtures.check(res, "every drawn outline and chip border is the widths value of its Label scale, with a chip drawn",
		not a.is_empty() and chips > 0 and off_width.is_empty(), "%d chips %s" % [chips, off_width.slice(0, 6)])
	var moved: int = 0
	var still: PackedStringArray = PackedStringArray()
	var drift: PackedStringArray = PackedStringArray()
	for i: int in a:
		if not b.has(i):
			continue
		var ra: Array = a[i]
		var rb: Array = b[i]
		var oa: float = float(ra[3]) * float(ra[1])
		var ob: float = float(rb[3]) * float(rb[1])
		var da: float = float(ra[4]) * float(ra[1])
		var db: float = float(rb[4]) * float(rb[1])
		if absf(oa - ob) >= 1.0 or (int(ra[4]) >= 0 and absf(da - db) >= 1.0):
			drift.append("%s drawn outline %.2f/%.2f border %.2f/%.2f" % [data.texts[i], oa, ob, da, db])
		var dx: float = absf(float(ra[5]) - float(rb[5]))
		if int(ra[0]) != int(rb[0]) or dx < MOVED_PX or dx >= 1.0:
			continue
		moved += 1
		var diff: Vector2 = ((ra[2] as Vector2) - (rb[2] as Vector2)).abs()
		if maxf(diff.x, diff.y) < STILL_PX:
			still.append(data.texts[i])
	TestFixtures.check(res, "between two camera heights less than a font step apart a label on the same step changes size",
		h0 != h1 and moved > 0 and still.is_empty(), "height %.2f to %.2f, %d on one step, unchanged %s" % [h0, h1, moved,
		still.slice(0, 6)])
	TestFixtures.check(res, "drawn outline and chip border stay within a px between the two camera heights",
		not a.is_empty() and drift.is_empty(), str(drift.slice(0, 6)))


#Two POIs on one image point, one at the lowest POI level and one RAISE_LEVELS higher, with the camera at ZOOM_DEFAULT
#walked in from beyond the top edge to past the point: wherever the ground one draws between the vanish floor and full
#size the raised one draws strictly smaller, and both enter the cull at the same step. Moved nearer until both project
#on one screen row, the raised one draws at the ground one's size.
static func _raised_anchor_case(res: Dictionary, labels: MapLabels, cam: MapCamera) -> void:
	var live: MapLabelSet = labels.label_set()
	var pois: PackedInt32Array = live.of_tier(MapLabelSet.Tier.POI)
	var low: int = -1
	for i: int in pois:
		var at: Vector2 = _ground(live, i)
		var ends: Array[Vector2] = [at + Vector2(0.0, WALK_PX * WALK_FROM), at - Vector2(0.0, WALK_PX * WALK_PAST)]
		if ends.all(func(e: Vector2) -> bool: return MapCamera.clamp_img(e).is_equal_approx(e)) \
				and (low < 0 or live.pos[i].y < live.pos[low].y):
			low = i
	var high: int = -1
	for i: int in pois:
		if i != low and high < 0:
			high = i
	if low < 0 or high < 0:
		TestFixtures.check(res, "two POIs and a walk inside the camera bounds for the raised anchor case", false,
			"low %d high %d" % [low, high])
		return
	var kept: Vector3 = live.pos[high]
	var flags: int = MapConst.TRAIL_BIT | MapConst.POND_BIT
	var level: int = (int(live.pos[low].y) & ~flags) + RAISE_LEVELS
	live.pos[high] = Vector3(live.pos[low].x, level, live.pos[low].z)
	MapLabelTests._zoom_to(cam, MapConst.ZOOM_DEFAULT)
	var vp: Vector2 = cam.get_viewport().get_visible_rect().size
	var first_low: int = -1
	var first_high: int = -1
	var sized: int = 0
	var aim: Variant = null
	var not_smaller: PackedStringArray = PackedStringArray()
	for n: int in range(WALK_FROM, -WALK_PAST - 1, -1):
		var goal: Vector2 = _ground(live, low) + Vector2(0.0, WALK_PX * n)
		MapLabelTests._look(labels, cam, goal)
		var step: int = WALK_FROM - n
		if first_low < 0 and labels.candidate_records().has(low):
			first_low = step
		if first_high < 0 and labels.candidate_records().has(high):
			first_high = step
		var s_low: float = labels.scale_of(low)
		if not (_on_screen(labels, cam, low, vp) and _on_screen(labels, cam, high, vp)) \
				or s_low <= MapConst.LABEL_DRAWN_MIN_SCALE + 1.0e-6 or s_low >= 1.0:
			continue
		sized += 1
		aim = goal if aim == null and s_low > 0.3 and s_low < 0.9 else aim
		if labels.scale_of(high) >= s_low - 1.0e-6:
			not_smaller.append("step %d %.3f >= %.3f" % [step, labels.scale_of(high), s_low])
	var row: Array = _same_row(labels, cam, live, low, high, aim) if aim != null else [INF, 0.0, 0.0]
	live.pos[high] = kept
	labels.refresh()
	TestFixtures.check(res, "a POI %d levels above another at the same point draws strictly smaller and enters the cull"
		% RAISE_LEVELS + " at the same step", (level & flags) == 0 and first_low >= 0 and first_high == first_low and sized > 0
		and not_smaller.is_empty(), "ground step %d raised step %d, %d sized, not smaller %s" % [first_low, first_high,
		sized, not_smaller.slice(0, 4)])
	TestFixtures.check(res, "a raised POI on the same screen row as a ground POI draws at its size within %.2f" % ROW_SCALE,
		absf(float(row[0])) <= ROW_PX and absf(float(row[1]) - float(row[2])) <= ROW_SCALE,
		"row gap %.2f px, raised %.3f ground %.3f" % row)


#At ZOOM_MIN a POI raised FLOOR_RAISE levels sits at or up to FLOOR_PAST_PX past the camera target: its anchor depth
#alone sizes it below LABEL_DRAWN_MIN_SCALE while its flat point is admitted, and an admitted record draws at no less.
static func _floor_case(res: Dictionary, labels: MapLabels, cam: MapCamera, poi: int) -> void:
	var live: MapLabelSet = labels.label_set()
	var kept: Vector3 = live.pos[poi]
	var flags: int = MapConst.TRAIL_BIT | MapConst.POND_BIT
	var floor_s: float = MapConst.LABEL_DRAWN_MIN_SCALE
	var title: bool = MapLabels.is_title(MapLabelSet.Tier.POI, live.categories[poi])
	MapLabelTests._zoom_to(cam, MapConst.ZOOM_DEFAULT)
	for _i: int in 4:
		cam.zoom_step(-1)
	cam.settle()
	var below: int = 0
	var clear: bool = true
	var small: PackedStringArray = PackedStringArray()
	for raise: int in range(FLOOR_RAISE.x, FLOOR_RAISE.y + 1):
		var level: int = (int(kept.y) & ~flags) + raise
		clear = clear and (level & flags) == 0
		live.pos[poi] = Vector3(kept.x, level, kept.z)
		for d: int in range(0, FLOOR_PAST_PX + 1, FLOOR_STEP_PX):
			MapLabelTests._look(labels, cam, _ground(live, poi) + Vector2(0.0, d))
			if not labels.candidate_records().has(poi):
				continue
			var near: float = MapLabels.near_depth(cam)
			var raw: float = MapLabels.distance_scale(MapLabels.anchor_depth(cam, labels.world_anchor_of(poi)) - near,
				MapLabelSet.Tier.POI, title)
			below += 1 if raw < floor_s else 0
			if labels.scale_of(poi) < floor_s:
				small.append("raise %d past %d drawn %.3f raw %.3f" % [raise, d, labels.scale_of(poi), raw])
	live.pos[poi] = kept
	labels.refresh()
	TestFixtures.check(res, "an admitted POI raised %d to %d levels at ZOOM_MIN draws at no less than %.2f" % [FLOOR_RAISE.x,
		FLOOR_RAISE.y, floor_s], clear and below > 0 and small.is_empty(), "%d admitted below the floor unfloored, small %s"
		% [below, small.slice(0, 4)])


#With the camera at aim, moves record high (raised) nearer along image z until it projects on the screen row of record
#low: [screen y gap, raised size factor, ground size factor].
static func _same_row(labels: MapLabels, cam: MapCamera, live: MapLabelSet, low: int, high: int, aim: Vector2) -> Array:
	MapLabelTests._look(labels, cam, aim)
	var base: Vector3 = live.pos[high]
	var want: Variant = MapCurve.screen_point(cam, labels.world_anchor_of(low))
	if want == null:
		return [INF, 0.0, 0.0]
	var lo: float = 0.0
	var hi: float = ROW_SEARCH_PX
	for _i: int in 40:
		var mid: float = (lo + hi) * 0.5
		live.pos[high] = base + Vector3(0.0, 0.0, mid)
		var at: Variant = MapCurve.screen_point(cam, labels.world_anchor_of(high))
		if at == null or (at as Vector2).y > (want as Vector2).y:
			hi = mid
		else:
			lo = mid
	live.pos[high] = base + Vector3(0.0, 0.0, (lo + hi) * 0.5)
	labels.refresh()
	var got: Variant = MapCurve.screen_point(cam, labels.world_anchor_of(high))
	var gap: float = (got as Vector2).y - (want as Vector2).y if got != null else INF
	return [gap, labels.scale_of(high), labels.scale_of(low)]


#The record passes the horizon and screen tests refresh applies, at its anchor with lift.
static func _on_screen(labels: MapLabels, cam: MapCamera, i: int, vp: Vector2) -> bool:
	var world: Vector3 = labels.world_anchor_of(i)
	var at: Variant = MapCurve.screen_point(cam, world)
	return MapLabels.horizon_alpha(world) > 0.0 and at != null and MapLabels.in_ndc(at, vp)


#Per drawn title Label: [font step, scale, drawn size, outline size, chip border (-1 without a chip), exact font size,
#size factor].
static func _snapshot(labels: MapLabels) -> Dictionary:
	var out: Dictionary = {}
	var label_set: MapLabelSet = labels.label_set()
	for i: int in labels.visible_records():
		var slot: int = labels.slot_of(i)
		if slot < 0:
			continue
		var lbl: Label = labels._pool[slot]
		var chip: StyleBoxFlat = MapLabelTests._chip_of(lbl)
		var exact: float = MapLabelStyle.font_size(label_set.tiers[i], label_set.categories[i], false) * labels.font_k(i)
		out[i] = [lbl.get_theme_font_size(&"font_size"), lbl.scale.x, lbl.size * lbl.scale,
			lbl.get_theme_constant(&"outline_size"), chip.border_width_left if chip != null else -1, exact, labels.scale_of(i)]
	return out
