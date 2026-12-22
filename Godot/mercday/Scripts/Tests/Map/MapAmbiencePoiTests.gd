class_name MapAmbiencePoiTests extends RefCounted
#Point of Interest places in the view balance on the baked map, at the Shadetrail: a small place in a wide land view is
#ducked well below the land, zooming onto it raises it step by step to full, a listener past its scaled reach hears none
#of it and a view inside it makes it the dominant class at full gain. Run from MapAmbienceTests.

const PLACE: String = "poi_shadetrail"
const WIDE_W: float = 2871.0
const ASPECT: float = 9.0 / 16.0
#Image px from the place's edge to the listener of the wide view.
const NEAR_PX: float = 439.0
const ZOOM_W: Array[float] = [2871.0, 1600.0, 800.0, 400.0]
#The ducked place stays at least Duck Min Db under the loudest land file; a zoomed or filling place within Full Db of 0.
const DUCK_MIN_DB: float = 12.0
const FULL_DB: float = 6.0
const PAST_PX: float = 64.0


static func run(res: Dictionary) -> void:
	if not MapData.has_bake():
		TestFixtures.skip(res, "Point of Interest balance on the baked map", "no map bake")
		return
	var e: MapAmbienceEmitters = MapAmbienceEmitterTests.shared()
	var c: MapAmbienceClassifier = MapAmbienceClassifier.load_default()
	var place: Array[int] = []
	var box: Rect2 = Rect2()
	var f: int = -1
	for k: int in e.count():
		var fk: int = e.files[k * 4]
		if fk >= 0 and e.file_class[fk] == PLACE and e.settle[k] < 0:
			box = e.rect_of(k) if place.is_empty() else box.merge(e.rect_of(k))
			place.append(k)
			f = fk
	TestFixtures.check(res, "the Shadetrail place has emitters", f >= 0, "emitters %d" % place.size())
	if f < 0:
		return
	_case_ducked(res, e, c, f, box)
	_case_zoom(res, e, c, f, box)
	_case_past_reach(res, e, c, f, box, place)
	_case_fills(res, e, c, f, place)
	e.set_balance(Rect2(), null)


#Scores at at under a view of width w centred on view_at, twice so the pick reads this view's shares.
static func _score(e: MapAmbienceEmitters, c: MapAmbienceClassifier, at: Vector2, view_at: Vector2, w: float) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var size: Vector2 = Vector2(w, w * ASPECT)
	e.set_settlement(at, at, w, 1.0, -1, 0.0)
	for i: int in 2:
		e.set_balance(Rect2(view_at - size * 0.5, size), t)
		e.score(at, w * t.range_views, 0.0, t.falloff_power, c)


#Heard dB of file f in the last score, -INF when it is not among the top files.
static func _heard_db(e: MapAmbienceEmitters, f: int) -> float:
	for i: int in e.top_n:
		if e.top_file[i] == f:
			return linear_to_db(e.top_heard[i])
	return -INF


#Heard dB of the loudest file on the Land bus in the last score.
static func _land_db(e: MapAmbienceEmitters) -> float:
	for i: int in e.top_n:
		if e.file_bus[e.top_file[i]] == MapAudioBuses.LAND:
			return linear_to_db(e.top_heard[i])
	return -INF


#A wide view NEAR_PX off the place's east edge, and one centred on it, keep the place and its balance gain Duck Min Db
#under the land.
static func _case_ducked(res: Dictionary, e: MapAmbienceEmitters, c: MapAmbienceClassifier, f: int, box: Rect2) -> void:
	var notes: PackedStringArray = PackedStringArray()
	var ok: bool = true
	for at: Vector2 in [Vector2(box.end.x + NEAR_PX, box.get_center().y), box.get_center()]:
		_score(e, c, at, at, WIDE_W)
		var poi: float = _heard_db(e, f)
		var land: float = _land_db(e)
		ok = ok and land > -INF and poi <= land - DUCK_MIN_DB and linear_to_db(e.balance_gain(f)) <= -DUCK_MIN_DB
		notes.append("at %s place %.1f dB land %.1f dB gain %.1f dB" % [at, poi, land, linear_to_db(e.balance_gain(f))])
	TestFixtures.check(res, "a small place in a wide land view plays well below the land", ok, "; ".join(notes))


#Zooming in on the place raises its balance gain at every step and ends within Full Db of the loudest file.
static func _case_zoom(res: Dictionary, e: MapAmbienceEmitters, c: MapAmbienceClassifier, f: int, box: Rect2) -> void:
	var at: Vector2 = box.get_center()
	var gains: PackedFloat32Array = PackedFloat32Array()
	for w: float in ZOOM_W:
		_score(e, c, at, at, w)
		gains.append(linear_to_db(e.balance_gain(f)))
	var top: float = linear_to_db(e.top_heard[0]) if e.top_n > 0 else -INF
	var poi: float = _heard_db(e, f)
	var ok: bool = poi >= top - FULL_DB and gains[gains.size() - 1] >= -FULL_DB
	for i: int in range(1, gains.size()):
		ok = ok and gains[i] >= gains[i - 1] - 0.01
	TestFixtures.check(res, "zooming onto a place fades it up to the loudest file", ok,
		"gains dB %s place %.1f dB top %.1f dB" % [str(gains), poi, top])


#A listener PAST_PX beyond the place's scaled reach, inside the view reach, hears none of the place. The plain score
#keeps every file near, so the place is heard halfway inside its reach.
static func _case_past_reach(res: Dictionary, e: MapAmbienceEmitters, c: MapAmbienceClassifier, f: int, box: Rect2,
		place: Array[int]) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var view_reach: float = WIDE_W * t.range_views
	var reach: float = 0.0
	for k: int in place:
		reach = maxf(reach, e.reach_of(k, view_reach))
	e.set_balance(Rect2(), null)
	e.resize_top(e.file_path.size())
	var heard: Array[float] = []
	for at: Vector2 in [Vector2(box.end.x + reach + PAST_PX, box.get_center().y),
			Vector2(box.end.x + reach * 0.5, box.get_center().y)]:
		e.set_settlement(at, at, WIDE_W, 1.0, -1, 0.0)
		e.score(at, view_reach, 0.0, t.falloff_power, c)
		heard.append(_heard_db(e, f))
	e.resize_top(t.top_files)
	var poi: float = heard[0]
	var half: float = heard[1]
	TestFixtures.check(res, "a place is silent past its scaled reach and heard inside it",
		reach < view_reach and poi == -INF and half > -INF,
		"reach %.0f of %.0f past %.1f dB half %.1f dB" % [reach, view_reach, poi, half])


#A view inside the place's largest rect plays its file within Full Db of the loudest file at a balance gain within Full Db.
static func _case_fills(res: Dictionary, e: MapAmbienceEmitters, c: MapAmbienceClassifier, f: int,
		place: Array[int]) -> void:
	var big: Rect2 = Rect2()
	for k: int in place:
		if e.rect_of(k).get_area() > big.get_area():
			big = e.rect_of(k)
	var w: float = minf(big.size.x, big.size.y / ASPECT) * 0.9
	_score(e, c, big.get_center(), big.get_center(), w)
	var gain: float = linear_to_db(e.balance_gain(f))
	var top: float = linear_to_db(e.top_heard[0]) if e.top_n > 0 else -INF
	var poi: float = _heard_db(e, f)
	TestFixtures.check(res, "a place that fills the view plays near full",
		gain >= -FULL_DB and poi >= top - FULL_DB, "gain %.2f dB place %.1f dB top %.1f dB view %.0f" % [gain, poi, top, w])
