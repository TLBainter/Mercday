class_name MapAmbienceEmitters extends RefCounted
#Ambience emitters baked from MapAmbienceClassifier, with no nodes. The play rect is classed every SAMPLE_PX with no snow
#and resolved for open and snowy cells. Each sample's voices (its class loop, the land loop under a water or coast class
#and the loop of each Point of Interest place) pick their MapAmbience.tsv files by day and night on open and snowy
#cells, and each CELL_PX cell holds every voice of its samples. The cells of one voice merge into rects, one emitter
#each, and each classed settlement adds its grown rect as an emitter of its own loop. Rows that tie pick their
#alternate by a hash of the ALT_PX block. score() rates the emitters near a listener through BUCKET_PX buckets, nearest
#ring first, and keeps the loudest distinct files. The emitters of one bucket that share their files form a group whose
#rect and top gain bound its members, so a group that cannot beat the files it plays or the last of the loudest files
#skips its members, and the rings stop once a ring cannot beat the last of the loudest files.
#With set_balance the same bucket pass also sums, per file, the emitter area inside the view weighted from 1 at the view
#centre to 0 at half its diagonal; files of one class pool their shares. Coast and sea emitters fall off at Water Falloff
#Power. The kept files then rank by heard level times balance_gain and the total power stays under Ceiling Db.
#Each Point of Interest place pools its view share like a land class, and its emitters reach Poi Reach Sides times the
#longest side of their place's connected area, no less than Poi Reach Min Px and no more than the score reach.
#Settlement files stay out of the shares.
#Each state of a voice also picks a Stack row over its normal row (MapAmbienceTable.pick_stack) by the same hash. That
#overlay file rides on the emitters of its base: it scores with their distance, falloff and gain at its own volume, takes
#the class of its base for the shares and adds no area, and ranks just under its base, so it never keeps a place in the
#top files its base does not hold.

const SAMPLE_PX: float = 32.0
const CELL_PX: float = 64.0
const BUCKET_PX: float = 512.0
#Groups whose snowy state for the view balance is re-read each score.
const SNOW_READS: int = 24
const SAME_FILE: int = -2
#Fraction of the view diagonal a view moves or resizes, or night weight change, before the class shares are summed again.
const SHARE_MOVE: float = 0.02
const ALT_PX: float = 512.0
const SETTLE_PX: float = 256.0
#File ids per emitter: day open, night open, day cold, night cold.
const STATES: int = 4
#Samples between budget checks of build_step.
const TIME_CHECK: int = 16
#Classes whose files take the water falloff and the water bed cap.
const WATER_CLASSES: PackedStringArray = ["coast", "sea"]
#Share fraction within which a place ties the dominant land class.
const TIE_SHARE: float = 0.001
#Rank of an overlay file as a fraction of its base's rank, at most.
const STACK_RANK: float = 0.999

enum Phase { SAMPLE, MERGE, SETTLE, DONE }

#Files: one per path and bus, with the row volume, the class the file was first picked for, its Creature flag and
#whether it comes from a Stack row.
var file_path: PackedStringArray = PackedStringArray()
var file_bus: Array[StringName] = []
var file_db: PackedFloat32Array = PackedFloat32Array()
var file_lin: PackedFloat32Array = PackedFloat32Array()
var file_class: PackedStringArray = PackedStringArray()
var file_creature: PackedByteArray = PackedByteArray()
var file_stack: PackedByteArray = PackedByteArray()
#Per emitter: x0, y0, x1, y1; STATES file ids (-1 none); STATES overlay file ids (-1 none); settlement index (-1 none);
#gain.
var rects: PackedFloat32Array = PackedFloat32Array()
var files: PackedInt32Array = PackedInt32Array()
var stack: PackedInt32Array = PackedInt32Array()
var settle: PackedInt32Array = PackedInt32Array()
var gain: PackedFloat32Array = PackedFloat32Array()
#Last score: top file ids, heard level (score times row volume), score and nearest emitter point, loudest first.
var top_file: PackedInt32Array = PackedInt32Array()
var top_heard: PackedFloat32Array = PackedFloat32Array()
var top_score: PackedFloat32Array = PackedFloat32Array()
var top_at: PackedVector2Array = PackedVector2Array()
var top_n: int = 0
#Emitter distance checks of the last score.
var checks: int = 0
var build_usec: int = 0

var _classifier: MapAmbienceClassifier = null
var _table: MapAmbienceTable = null
var _phase: Phase = Phase.SAMPLE
var _next: int = 0
var _origin: Vector2 = Vector2.ZERO
var _scols: int = 0
var _srows: int = 0
var _cols: int = 0
var _rows: int = 0
var _file_id: Dictionary = {}
var _voices: Array[Vector4i] = []
var _voice_stack: Array[Vector4i] = []
var _voice_class: PackedStringArray = PackedStringArray()
var _voice_id: Dictionary = {}
#Voice ids by sample key, and voice ids by cell.
var _memo: Dictionary = {}
var _cells: Array[PackedInt32Array] = []
var _place_keys: PackedStringArray = PackedStringArray()
var _buildings: PackedInt32Array = PackedInt32Array()
var _settle_emitters: PackedInt32Array = PackedInt32Array()
var _bcols: int = 0
var _brows: int = 0
var _bucket_start: PackedInt32Array = PackedInt32Array()
var _bucket_items: PackedInt32Array = PackedInt32Array()
#Groups per bucket from _grp_start; per group: x0, y0, x1, y1, top member gain, an emitter of its files, members.
var _grp_start: PackedInt32Array = PackedInt32Array()
var _grp_rect: PackedFloat32Array = PackedFloat32Array()
var _grp_gain: PackedFloat32Array = PackedFloat32Array()
var _grp_rep: PackedInt32Array = PackedInt32Array()
var _mem_start: PackedInt32Array = PackedInt32Array()
var _mem: PackedInt32Array = PackedInt32Array()
var _seen: PackedInt32Array = PackedInt32Array()
var _stamp: int = 0
var _best_stamp: PackedInt32Array = PackedInt32Array()
var _best_heard: PackedFloat32Array = PackedFloat32Array()
var _best_score: PackedFloat32Array = PackedFloat32Array()
var _best_at: PackedVector2Array = PackedVector2Array()
#Per overlay file the base file of the emitter it was loudest on this score.
var _best_base: PackedInt32Array = PackedInt32Array()
var _touched: PackedInt32Array = PackedInt32Array()
#Loudest distinct files so far in the running score, loudest first, and the bounds of every emitter gain and file volume.
var _run_file: PackedInt32Array = PackedInt32Array()
var _run_heard: PackedFloat32Array = PackedFloat32Array()
var _run_n: int = 0
var _top_gain: float = 0.0
var _top_lin: float = 0.0
#Settlement index into _settle_emitters playing now (-1 none), and per SETTLE_PX cell those that can be nearest in it.
var playing_settlement: int = -1
var _settle_start: PackedInt32Array = PackedInt32Array()
var _settle_items: PackedInt32Array = PackedInt32Array()
var _settle_cols: int = 0
var _settle_rows: int = 0
var _settle_of: Dictionary = {}
var _settle_checks: int = 0
#Balance: class names, per file its class id and whether it stays out of the shares (a settlement file), per class
#whether it is water and whether it is a Point of Interest place, per emitter whether it plays water and the longest
#side of its place's connected area (0 off a place), per group its area and area centre inside its bucket and the
#longest place side of its members.
var class_names: PackedStringArray = PackedStringArray()
var file_cid: PackedInt32Array = PackedInt32Array()
var _file_free: PackedByteArray = PackedByteArray()
var _cls_poi: PackedByteArray = PackedByteArray()
var _e_side: PackedFloat32Array = PackedFloat32Array()
var _grp_side: PackedFloat32Array = PackedFloat32Array()
#Poi Reach Sides and Poi Reach Min Px of the running score.
var _poi_sides: float = 0.0
var _poi_min: float = 0.0
#Per file class gain from the last share pass and file volume times that gain.
var _fgain: PackedFloat32Array = PackedFloat32Array()
var _fbal: PackedFloat32Array = PackedFloat32Array()
var _cls_water: PackedByteArray = PackedByteArray()
var _cls_id: Dictionary = {}
var _e_water: PackedByteArray = PackedByteArray()
var _grp_area: PackedFloat32Array = PackedFloat32Array()
var _grp_mid: PackedVector2Array = PackedVector2Array()
var _grp_free: PackedByteArray = PackedByteArray()
#1 when the group's emitters carry an overlay file.
var _grp_stack: PackedByteArray = PackedByteArray()
#Group snowy state at the area centre: 0 open, 1 snowy, 2 not yet read.
var _grp_snow: PackedByteArray = PackedByteArray()
#Class of each group state's file, -1 for none or a settlement file, SAME_FILE for a night file that is the day file.
var _grp_cls: PackedInt32Array = PackedInt32Array()
var _snow_next: int = 0
#Balance of the last score: tuning (null: off), view rect, its centre and half diagonal, the water falloff power, the
#weighted area per file and the files holding any, the share per class and the dominant class with its share.
var _bal: MapAmbienceTuning = null
var _view: Rect2 = Rect2()
var _area_on: bool = false
var _vc: Vector2 = Vector2.ZERO
var _vhalf: float = 1.0
var _wpow: float = 1.0
var _was_top: PackedInt32Array = PackedInt32Array()
var _top_rank: PackedFloat32Array = PackedFloat32Array()
var _top_mark: int = 0
var _cls_share: PackedFloat32Array = PackedFloat32Array()
#Gain per class from the last balanced score; the scoring pass prunes against it before this score's shares are known.
var _cls_gain: PackedFloat32Array = PackedFloat32Array()
#View and night weight of the last share pass; a score whose view moves less than SHARE_MOVE keeps those shares.
var _share_view: Rect2 = Rect2()
var _share_wn: float = -1.0
var _fresh: bool = false
var dominant: int = -1
var dominant_share: float = 0.0


static func build_now(classifier: MapAmbienceClassifier, table: MapAmbienceTable) -> MapAmbienceEmitters:
	var out: MapAmbienceEmitters = MapAmbienceEmitters.new()
	out.begin(classifier, table)
	while not out.build_step(1 << 30):
		pass
	return out


func begin(classifier: MapAmbienceClassifier, table: MapAmbienceTable) -> void:
	_classifier = classifier
	_table = table
	_place_keys = table.place_keys(MapAudioBuses.POI)
	var play: Rect2 = Rect2(MapConst.PLAY_RECT)
	_origin = play.position
	_scols = ceili(play.size.x / SAMPLE_PX)
	_srows = ceili(play.size.y / SAMPLE_PX)
	var per: int = roundi(CELL_PX / SAMPLE_PX)
	_cols = ceili(float(_scols) / per)
	_rows = ceili(float(_srows) / per)
	_cells.resize(_cols * _rows)
	_phase = Phase.SAMPLE
	_next = 0


func is_ready() -> bool:
	return _phase == Phase.DONE


func count() -> int:
	return settle.size()


#Runs the build until budget_usec passes; true once it is done.
func build_step(budget_usec: int) -> bool:
	var t0: int = Time.get_ticks_usec()
	var stop: int = t0 + budget_usec
	if _phase == Phase.SAMPLE:
		var total: int = _scols * _srows
		var per: int = roundi(CELL_PX / SAMPLE_PX)
		while _next < total:
			var sx: int = _next % _scols
			var sy: int = _next / _scols
			_add_sample(sx, sy, (sy / per) * _cols + sx / per)
			_next += 1
			if _next % TIME_CHECK == 0 and Time.get_ticks_usec() >= stop:
				build_usec += Time.get_ticks_usec() - t0
				return false
		_phase = Phase.MERGE
	if _phase == Phase.MERGE:
		_merge()
		_phase = Phase.SETTLE
	if _phase == Phase.SETTLE:
		_add_settlements()
		_finish()
		_phase = Phase.DONE
	build_usec += Time.get_ticks_usec() - t0
	return true


func _add_sample(sx: int, sy: int, cell: int) -> void:
	var p: Vector2 = _origin + Vector2(sx + 0.5, sy + 0.5) * SAMPLE_PX
	var base: Dictionary = _classifier._base(p, false)
	var open: Dictionary = _classifier._resolve(base, false)
	var cold: Dictionary = _classifier._resolve(base, true)
	var block: Vector2i = Vector2i((p / ALT_PX).floor())
	var places: PackedStringArray = open["places"]
	var key: String = "%s/%s/%s/%s/%d/%s/%d/%d" % [open["class"], cold["class"], open.get("land", ""),
		cold.get("land", ""), int(open["nation"]), "|".join(places), block.x, block.y]
	var ids: Variant = _memo.get(key)
	if ids == null:
		ids = _sample_voices(open, cold, block)
		_memo[key] = ids
	var held: PackedInt32Array = _cells[cell]
	for v: int in ids:
		if not held.has(v):
			held.append(v)
	_cells[cell] = held


func _sample_voices(open: Dictionary, cold: Dictionary, block: Vector2i) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var nation: int = open["nation"]
	var places: PackedStringArray = open["places"]
	var h: int = absi(hash(block))
	var main: int = _voice(String(open["class"]), String(cold["class"]), nation, places, h, &"")
	var lo: String = String(open.get("land", ""))
	var lc: String = String(cold.get("land", ""))
	var land: int = _voice(lo if lo != String(open["class"]) else "", lc if lc != String(cold["class"]) else "", nation,
		places, h + 1, MapAudioBuses.LAND)
	for v: int in [main, land]:
		if v >= 0 and not out.has(v):
			out.append(v)
	for place: String in places:
		if not _place_keys.has(place):
			continue
		var one: PackedStringArray = PackedStringArray([place])
		var f: Vector4i = Vector4i(-1, -1, -1, -1)
		var st: Vector4i = Vector4i(-1, -1, -1, -1)
		for s: int in STATES:
			var rows: Array[Dictionary] = _table.pick("", 0, one, s % 2 == 1, MapAudioBuses.POI, s >= 2)
			f[s] = _file_of(rows, h + 2, place, false)
			if f[s] >= 0:
				st[s] = _stack_file(rows, "", 0, one, s % 2 == 1, MapAudioBuses.POI, s >= 2, h + 2, place, false)
		var v: int = _voice_of(f, st, place)
		if v >= 0 and not out.has(v):
			out.append(v)
	return out


#Voice of class cls_open on open cells and cls_cold on snowy ones (blank for none) on bus (&"" for the class bus).
func _voice(cls_open: String, cls_cold: String, nation: int, places: PackedStringArray, h: int, bus: StringName) -> int:
	var f: Vector4i = Vector4i(-1, -1, -1, -1)
	var st: Vector4i = Vector4i(-1, -1, -1, -1)
	for s: int in STATES:
		var cold: bool = s >= 2
		var cls: String = cls_cold if cold else cls_open
		if cls.is_empty():
			continue
		var cat: StringName = bus if not bus.is_empty() else MapAudioBuses.category_of(cls)
		var rows: Array[Dictionary] = _table.pick(cls, nation, places, s % 2 == 1, cat, cold)
		f[s] = _file_of(rows, h, cls, false)
		if f[s] >= 0:
			st[s] = _stack_file(rows, cls, nation, places, s % 2 == 1, cat, cold, h, cls, false)
	return _voice_of(f, st, cls_open if not cls_open.is_empty() else cls_cold)


#Voice of files f with overlay files st.
func _voice_of(f: Vector4i, st: Vector4i, cls: String) -> int:
	if f == Vector4i(-1, -1, -1, -1):
		return -1
	var key: Variant = _files_key(f, st)
	var got: Variant = _voice_id.get(key)
	if got != null:
		return got
	_voice_id[key] = _voices.size()
	_voices.append(f)
	_voice_stack.append(st)
	_voice_class.append(cls)
	return _voices.size() - 1


static func _files_key(f: Vector4i, st: Vector4i) -> Variant:
	return f if st == Vector4i(-1, -1, -1, -1) else [f, st]


#File id of the Stack row h picks over normal rows picked for class cls (blank for a place): the overlay rows of the
#class those rows resolved to; -1 for none. The file joins the shares as name.
func _stack_file(rows: Array[Dictionary], cls: String, nation: int, places: PackedStringArray, night: bool,
		cat: StringName, cold: bool, h: int, name: String, check: bool) -> int:
	var c: String = cls
	for row: Dictionary in rows:
		if not String(row["class"]).is_empty():
			c = row["class"]
			break
	return _file_of(_table.pick_stack(c, nation, places, night, cat, cold), h, name, check)


#File id of the alternate h picks among rows; with check, only rows whose file exists count.
func _file_of(rows: Array[Dictionary], h: int, cls: String, check: bool) -> int:
	var list: Array[Dictionary] = rows
	if check:
		list = []
		for row: Dictionary in rows:
			if ResourceLoader.exists(String(row["path"])):
				list.append(row)
	if list.is_empty():
		return -1
	var row: Dictionary = list[h % list.size()]
	var key: String = String(row["path"]) + "|" + String(row["category"])
	var got: Variant = _file_id.get(key)
	if got != null:
		return got
	_file_id[key] = file_path.size()
	file_path.append(String(row["path"]))
	file_bus.append(row["category"])
	file_db.append(float(row["volume_db"]))
	file_lin.append(db_to_linear(float(row["volume_db"])))
	_top_lin = maxf(_top_lin, file_lin[file_lin.size() - 1])
	_fgain.append(1.0)
	_fbal.append(file_lin[file_lin.size() - 1])
	file_class.append(cls)
	file_creature.append(1 if bool(row.get("creature", false)) else 0)
	file_stack.append(1 if bool(row.get("stack", false)) else 0)
	if not _cls_id.has(cls):
		_cls_id[cls] = class_names.size()
		class_names.append(cls)
		_cls_water.append(1 if WATER_CLASSES.has(cls) else 0)
		_cls_poi.append(0)
	file_cid.append(_cls_id[cls])
	_file_free.append(1 if row["category"] == MapAudioBuses.POI else 0)
	return file_path.size() - 1


#Greedy rects per voice over the cells that hold it.
func _merge() -> void:
	var by_voice: Array[PackedInt32Array] = []
	by_voice.resize(_voices.size())
	for c: int in _cells.size():
		for v: int in _cells[c]:
			by_voice[v].append(c)
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(_cols * _rows)
	var side_of: PackedFloat32Array = PackedFloat32Array()
	side_of.resize(_cols * _rows)
	for v: int in _voices.size():
		mask.fill(0)
		for c: int in by_voice[v]:
			mask[c] = 1
		var poi: bool = _mark_poi(_voices[v])
		if poi:
			_place_sides(by_voice[v], mask, side_of)
		for c: int in by_voice[v]:
			if mask[c] == 0:
				continue
			var x0: int = c % _cols
			var y0: int = c / _cols
			var w: int = 1
			while x0 + w < _cols and mask[y0 * _cols + x0 + w] == 1:
				w += 1
			var h: int = 1
			while y0 + h < _rows and _row_full(mask, x0, y0 + h, w):
				h += 1
			for y: int in range(y0, y0 + h):
				for x: int in range(x0, x0 + w):
					mask[y * _cols + x] = 0
			var a: Vector2 = _origin + Vector2(x0, y0) * CELL_PX
			_add(a, a + Vector2(w, h) * CELL_PX, _voices[v], _voice_stack[v], -1)
			if poi:
				_e_side[_e_side.size() - 1] = side_of[c]
	_cells.clear()
	_memo.clear()


#True when voice f plays a Point of Interest place; its files then join the shares and its classes count as places.
func _mark_poi(f: Vector4i) -> bool:
	var poi: bool = false
	for s: int in STATES:
		if f[s] >= 0 and file_bus[f[s]] == MapAudioBuses.POI:
			poi = true
			_file_free[f[s]] = 0
			_cls_poi[file_cid[f[s]]] = 1
	return poi


#Writes into side_of, for each cell of the list, the longest side of the bounding box of its 4-connected area in mask.
func _place_sides(list: PackedInt32Array, mask: PackedByteArray, side_of: PackedFloat32Array) -> void:
	for c: int in list:
		if mask[c] != 1:
			continue
		var area: PackedInt32Array = PackedInt32Array([c])
		mask[c] = 2
		var lo: Vector2i = Vector2i(c % _cols, c / _cols)
		var hi: Vector2i = lo
		var i: int = 0
		while i < area.size():
			var at: int = area[i]
			i += 1
			var x: int = at % _cols
			var y: int = at / _cols
			lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
			hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
			for n: int in [at - 1 if x > 0 else -1, at + 1 if x < _cols - 1 else -1, at - _cols, at + _cols]:
				if n >= 0 and n < mask.size() and mask[n] == 1:
					mask[n] = 2
					area.append(n)
		var side: float = float(maxi(hi.x - lo.x, hi.y - lo.y) + 1) * CELL_PX
		for at: int in area:
			side_of[at] = side
	for c: int in list:
		mask[c] = 1


func _row_full(mask: PackedByteArray, x0: int, y: int, w: int) -> bool:
	for x: int in range(x0, x0 + w):
		if mask[y * _cols + x] == 0:
			return false
	return true


func _add(a: Vector2, b: Vector2, f: Vector4i, st: Vector4i, settlement: int) -> void:
	rects.append_array([a.x, a.y, b.x, b.y])
	files.append_array([f.x, f.y, f.z, f.w])
	stack.append_array([st.x, st.y, st.z, st.w])
	settle.append(settlement)
	gain.append(1.0)
	_e_side.append(0.0)


#One emitter per classed settlement over its grown rect, from its own rows by day and night (cold cells keep them).
func _add_settlements() -> void:
	var table: MapSettlements = _classifier.settlement_table()
	if table == null:
		return
	var ids: PackedInt32Array = _classifier.settlement_ids()
	var grown: Array[Rect2] = _classifier.settlement_rects()
	for k: int in ids.size():
		var rec: Dictionary = table.record(ids[k])
		var cls: String = MapAmbienceClassifier.SETTLE_KIND[String(rec.get("kind", ""))]
		var places: PackedStringArray = PackedStringArray([String(rec.get("id", "")).to_lower()])
		var nation: int = int(rec.get("nation", 0))
		var h: int = absi(hash(ids[k]))
		var day_rows: Array[Dictionary] = _table.pick(cls, nation, places, false, MapAudioBuses.POI)
		var night_rows: Array[Dictionary] = _table.pick(cls, nation, places, true, MapAudioBuses.POI)
		var day: int = _file_of(day_rows, h, cls, true)
		var night: int = _file_of(night_rows, h, cls, true)
		if day < 0 and night < 0:
			continue
		var sd: int = -1
		var sn: int = -1
		if day >= 0:
			sd = _stack_file(day_rows, cls, nation, places, false, MapAudioBuses.POI, false, h, cls, true)
		if night >= 0:
			sn = _stack_file(night_rows, cls, nation, places, true, MapAudioBuses.POI, false, h, cls, true)
		for f: int in [sd, sn]:
			if f >= 0:
				_file_free[f] = 1
		for f: int in [day, night]:
			if f >= 0:
				_file_free[f] = 1
		_settle_emitters.append(settle.size())
		_buildings.append(int(rec.get("buildings", 0)))
		_add(grown[k].position, grown[k].end, Vector4i(day, night, day, night), Vector4i(sd, sn, sd, sn), ids[k])
		gain[gain.size() - 1] = MapCityVolume.size_gain(_buildings[_buildings.size() - 1])


func _finish() -> void:
	var n: int = count()
	_bcols = ceili(float(_cols) * CELL_PX / BUCKET_PX)
	_brows = ceili(float(_rows) * CELL_PX / BUCKET_PX)
	var lists: Array[PackedInt32Array] = []
	lists.resize(_bcols * _brows)
	for e: int in n:
		var lo: Vector2i = _bucket(Vector2(rects[e * 4], rects[e * 4 + 1]))
		var hi: Vector2i = _bucket(Vector2(rects[e * 4 + 2] - 0.001, rects[e * 4 + 3] - 0.001))
		for by: int in range(lo.y, hi.y + 1):
			for bx: int in range(lo.x, hi.x + 1):
				lists[by * _bcols + bx].append(e)
	_bucket_start.resize(lists.size() + 1)
	_bucket_items.clear()
	for b: int in lists.size():
		_bucket_start[b] = _bucket_items.size()
		_bucket_items.append_array(lists[b])
	_bucket_start[lists.size()] = _bucket_items.size()
	_group(lists)
	_settle_buckets()
	_seen.resize(n)
	_seen.fill(0)
	var nf: int = file_path.size()
	_best_stamp.resize(nf)
	_best_stamp.fill(0)
	_best_heard.resize(nf)
	_best_score.resize(nf)
	_best_at.resize(nf)
	_best_base.resize(nf)
	_best_base.fill(-1)
	_touched.resize(nf)
	_was_top.resize(nf)
	_was_top.fill(0)
	_cls_share.resize(class_names.size())
	_e_water.resize(n)
	for e: int in n:
		var wet: int = 0
		for s: int in STATES:
			var f: int = files[e * 4 + s]
			if f >= 0 and _cls_water[file_cid[f]] == 1:
				wet = 1
		_e_water[e] = wet
	var tune: MapAmbienceTuning = MapAmbienceTuning.shared()
	_poi_sides = tune.poi_reach_sides
	_poi_min = tune.poi_reach_min_px
	resize_top(tune.top_files)


func _group(lists: Array[PackedInt32Array]) -> void:
	_grp_start.resize(lists.size() + 1)
	_mem_start.clear()
	for b: int in lists.size():
		_grp_start[b] = _grp_rep.size()
		var by_files: Dictionary = {}
		for e: int in lists[b]:
			var key: Variant = _files_key(Vector4i(files[e * 4], files[e * 4 + 1], files[e * 4 + 2], files[e * 4 + 3]),
				Vector4i(stack[e * 4], stack[e * 4 + 1], stack[e * 4 + 2], stack[e * 4 + 3]))
			if not by_files.has(key):
				by_files[key] = PackedInt32Array()
			var held: PackedInt32Array = by_files[key]
			held.append(e)
			by_files[key] = held
		for key: Variant in by_files:
			var held: PackedInt32Array = by_files[key]
			var r: Rect2 = Rect2(rects[held[0] * 4], rects[held[0] * 4 + 1], 0.0, 0.0)
			for e: int in held:
				r = r.expand(Vector2(rects[e * 4], rects[e * 4 + 1])).expand(Vector2(rects[e * 4 + 2], rects[e * 4 + 3]))
			_grp_rect.append_array([r.position.x, r.position.y, r.end.x, r.end.y])
			_grp_gain.append(1.0)
			var side: float = 0.0
			for e: int in held:
				side = maxf(side, _e_side[e])
			_grp_side.append(side)
			_grp_rep.append(held[0])
			var bb: Rect2 = Rect2(_origin + Vector2(b % _bcols, b / _bcols) * BUCKET_PX, Vector2(BUCKET_PX, BUCKET_PX))
			var piece: Vector3 = _clip_area(held, 0, held.size(), bb)
			_grp_area.append(piece.z)
			_grp_mid.append(Vector2(piece.x, piece.y))
			_grp_snow.append(2)
			var free: int = 1
			for s: int in STATES:
				var f: int = files[held[0] * 4 + s]
				if f >= 0 and _file_free[f] == 0:
					free = 0
				if s % 2 == 1 and f == files[held[0] * 4 + s - 1]:
					_grp_cls.append(SAME_FILE)
				else:
					_grp_cls.append(file_cid[f] if f >= 0 and _file_free[f] == 0 else -1)
			_grp_free.append(free)
			_grp_stack.append(1 if key is Array else 0)
			_mem_start.append(_mem.size())
			_mem.append_array(held)
	_grp_start[lists.size()] = _grp_rep.size()
	_mem_start.append(_mem.size())
	_group_gains()


#Area inside clip of the emitters list[from] to list[to - 1] and its area centre: (x, y, area), area 0 when none is in.
func _clip_area(list: PackedInt32Array, from: int, to: int, clip: Rect2) -> Vector3:
	var a: float = 0.0
	var sum: Vector2 = Vector2.ZERO
	for j: int in range(from, to):
		var e: int = list[j]
		var x0: float = maxf(rects[e * 4], clip.position.x)
		var y0: float = maxf(rects[e * 4 + 1], clip.position.y)
		var x1: float = minf(rects[e * 4 + 2], clip.end.x)
		var y1: float = minf(rects[e * 4 + 3], clip.end.y)
		if x1 <= x0 or y1 <= y0:
			continue
		var ar: float = (x1 - x0) * (y1 - y0)
		a += ar
		sum += Vector2(x0 + x1, y0 + y1) * (0.5 * ar)
	if a <= 0.0:
		return Vector3.ZERO
	return Vector3(sum.x / a, sum.y / a, a)


#Per SETTLE_PX cell the settlements that can be nearest to some point in it: those whose rect lies no farther than the
#smallest farthest-corner distance of any settlement. Settlement emitters start silent, group bounds kept at size gain.
func _settle_buckets() -> void:
	_settle_of.clear()
	for k: int in _settle_emitters.size():
		var e: int = _settle_emitters[k]
		gain[e] = 0.0
		_settle_of[settle[e]] = k
	_settle_cols = ceili(float(_cols) * CELL_PX / SETTLE_PX)
	_settle_rows = ceili(float(_rows) * CELL_PX / SETTLE_PX)
	var nb: int = _settle_cols * _settle_rows
	_settle_start.resize(nb + 1)
	_settle_items.clear()
	for b: int in nb:
		_settle_start[b] = _settle_items.size()
		var lo: Vector2 = _origin + Vector2(b % _settle_cols, b / _settle_cols) * SETTLE_PX
		var box: Rect2 = Rect2(lo, Vector2(SETTLE_PX, SETTLE_PX))
		var cap: float = INF
		for k: int in _settle_emitters.size():
			var e: int = _settle_emitters[k]
			var far: float = 0.0
			for c: Vector2 in [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]:
				far = maxf(far, rect_dist(e, c))
			cap = minf(cap, far)
		for k: int in _settle_emitters.size():
			var r: Rect2 = rect_of(_settle_emitters[k])
			var dx: float = maxf(maxf(r.position.x - box.end.x, box.position.x - r.end.x), 0.0)
			var dy: float = maxf(maxf(r.position.y - box.end.y, box.position.y - r.end.y), 0.0)
			if Vector2(dx, dy).length() <= cap:
				_settle_items.append(k)
	_settle_start[nb] = _settle_items.size()
	playing_settlement = -1


func _group_gains() -> void:
	_top_gain = 0.0
	for g: int in _grp_rep.size():
		var top: float = 0.0
		for j: int in range(_mem_start[g], _mem_start[g + 1]):
			top = maxf(top, gain[_mem[j]])
		_grp_gain[g] = top
		_top_gain = maxf(_top_gain, top)


#Emitter groups over every bucket.
func group_count() -> int:
	return _grp_rep.size()


func resize_top(k: int) -> void:
	top_file.resize(k)
	top_heard.resize(k)
	_top_rank.resize(k)
	top_score.resize(k)
	top_at.resize(k)
	top_n = 0
	var run: int = maxi(k, _bal.candidate_files) if _bal != null else k
	_run_file.resize(run)
	_run_heard.resize(run)
	_run_n = 0


#Balances the next scores over view by tuning t (null: plain heard levels); Candidate Files bounds the files kept
#while scoring.
func set_balance(view: Rect2, t: MapAmbienceTuning) -> void:
	if t != _bal:
		_share_wn = -1.0
	_bal = t
	_view = view
	var k: int = maxi(top_file.size(), t.candidate_files) if t != null else top_file.size()
	if _run_file.size() != k:
		_run_file.resize(k)
		_run_heard.resize(k)
		_run_n = 0


func _bucket(p: Vector2) -> Vector2i:
	var q: Vector2 = ((p - _origin) / BUCKET_PX).floor()
	return Vector2i(clampi(int(q.x), 0, _bcols - 1), clampi(int(q.y), 0, _brows - 1))


#Plays one settlement: the hovered one (settlement id, -1 none), else the one nearest the camera centre at within
#limit px. Its gain is MapCityVolume.gain from the zoom share and its rect distances from at and cursor in view widths
#(w px), cursor at INF when off the map; every other settlement is silent. The next score counts its rect checks.
func set_settlement(at: Vector2, cursor: Vector2, w: float, zoom_t: float, hovered: int, limit: float) -> void:
	var pick: int = -1
	var best: float = limit
	_settle_checks = 0
	if _settle_of.has(hovered):
		pick = _settle_of[hovered]
		best = rect_dist(_settle_emitters[pick], at)
	if pick < 0 and not _settle_emitters.is_empty():
		var q: Vector2 = ((at - _origin) / SETTLE_PX).floor()
		var b: int = clampi(int(q.y), 0, _settle_rows - 1) * _settle_cols + clampi(int(q.x), 0, _settle_cols - 1)
		for j: int in range(_settle_start[b], _settle_start[b + 1]):
			var k: int = _settle_items[j]
			_settle_checks += 1
			var d: float = rect_dist(_settle_emitters[k], at)
			if d < best:
				best = d
				pick = k
	if playing_settlement >= 0 and playing_settlement != pick:
		gain[_settle_emitters[playing_settlement]] = 0.0
	playing_settlement = pick
	if pick < 0:
		return
	var e: int = _settle_emitters[pick]
	var hov: bool = hovered >= 0 and settle[e] == hovered
	gain[e] = MapCityVolume.gain(_buildings[pick], zoom_t, best / w, rect_dist(e, cursor) / w, hov)


func settlement_count() -> int:
	return _settle_emitters.size()


#Settlement id, emitter and building count of settlement index k.
func settlement_id(k: int) -> int:
	return settle[_settle_emitters[k]]


func settlement_emitter(k: int) -> int:
	return _settle_emitters[k]


func settlement_buildings(k: int) -> int:
	return _buildings[k]


func rect_of(e: int) -> Rect2:
	return Rect2(rects[e * 4], rects[e * 4 + 1], rects[e * 4 + 2] - rects[e * 4], rects[e * 4 + 3] - rects[e * 4 + 1])


#Distance from p to emitter e's rect, 0 inside.
func rect_dist(e: int, p: Vector2) -> float:
	var dx: float = maxf(maxf(rects[e * 4] - p.x, p.x - rects[e * 4 + 2]), 0.0)
	var dy: float = maxf(maxf(rects[e * 4 + 1] - p.y, p.y - rects[e * 4 + 3]), 0.0)
	return Vector2(dx, dy).length()


#Scores every emitter within its reach of at: gain times (1 - distance / reach) to power, the day and night files of its
#state weighted by the cosine and sine of the night share times PI / 2, snowy where snow says the nearest point lies on
#a snowy cell (null: open). Keeps the loudest emitter per file and the top_file.size() loudest files; returns top_n.
func score(at: Vector2, reach: float, night: float, power: float, snow: MapAmbienceClassifier) -> int:
	_stamp += 1
	checks = _settle_checks
	_settle_checks = 0
	top_n = 0
	_run_n = 0
	if not is_ready() or reach <= 0.0:
		return 0
	_area_on = _bal != null and _view.has_area()
	_wpow = maxf(_bal.water_falloff_power, power) if _area_on else power
	var tune: MapAmbienceTuning = _bal if _bal != null else MapAmbienceTuning.shared()
	_poi_sides = tune.poi_reach_sides
	_poi_min = tune.poi_reach_min_px
	var wd: float = cos(night * PI * 0.5)
	var wn: float = sin(night * PI * 0.5)
	var lo: Vector2i = _bucket(at - Vector2(reach, reach))
	var hi: Vector2i = _bucket(at + Vector2(reach, reach))
	var far: float = 0.0
	_fresh = _area_on and _view_moved(wn)
	if _fresh:
		_share_view = _view
		_share_wn = wn
		dominant = -1
		dominant_share = 0.0
		_age_snow()
		_cls_share.resize(class_names.size())
		_cls_share.fill(0.0)
		_vc = _view.get_center()
		_vhalf = maxf(_view.size.length() * 0.5, 1.0)
		var vlo: Vector2i = _bucket(_view.position)
		var vhi: Vector2i = _bucket(_view.end)
		lo = Vector2i(mini(lo.x, vlo.x), mini(lo.y, vlo.y))
		hi = Vector2i(maxi(hi.x, vhi.x), maxi(hi.y, vhi.y))
		for c: Vector2 in [_view.position, _view.end, Vector2(_view.position.x, _view.end.y),
				Vector2(_view.end.x, _view.position.y)]:
			far = maxf(far, at.distance_to(c))
	var nt: int = _rings(at, reach, power, wd, wn, snow, lo, hi, far)
	if _fresh:
		_shares()
		_cls_gain.resize(_cls_share.size())
		for c: int in _cls_share.size():
			_cls_gain[c] = _class_gain(c)
		for f: int in file_lin.size():
			_fgain[f] = 1.0 if _file_free[f] == 1 or file_cid[f] >= _cls_gain.size() else _cls_gain[file_cid[f]]
			_fbal[f] = file_lin[f] * _fgain[f]
	var k: int = top_file.size()
	var keep: float = db_to_linear(_bal.keep_db) if _area_on else 1.0
	for i: int in nt:
		var f: int = _touched[i]
		var heard: float = _best_heard[f] * balance_gain(f) if _area_on else _best_heard[f]
		var rank: float = heard * keep if _was_top[f] == _top_mark and _top_mark > 0 else heard
		if file_stack[f] == 1:
			var b: int = _best_base[f]
			var bh: float = _best_heard[b] * balance_gain(b) if _area_on else _best_heard[b]
			rank = minf(rank, (bh * keep if _was_top[b] == _top_mark and _top_mark > 0 else bh) * STACK_RANK)
		if top_n == k and rank <= _top_rank[k - 1]:
			continue
		var at_i: int = mini(top_n, k - 1)
		while at_i > 0 and _top_rank[at_i - 1] < rank:
			top_file[at_i] = top_file[at_i - 1]
			top_heard[at_i] = top_heard[at_i - 1]
			_top_rank[at_i] = _top_rank[at_i - 1]
			top_score[at_i] = top_score[at_i - 1]
			top_at[at_i] = top_at[at_i - 1]
			at_i -= 1
		top_file[at_i] = f
		top_heard[at_i] = heard
		_top_rank[at_i] = rank
		top_score[at_i] = _best_score[f]
		top_at[at_i] = _best_at[f]
		top_n = mini(top_n + 1, k)
	_top_mark = _stamp
	for i: int in top_n:
		_was_top[top_file[i]] = _stamp
	if _area_on:
		var power_sum: float = 0.0
		for i: int in top_n:
			power_sum += top_heard[i] * top_heard[i]
		var cap: float = db_to_linear(_bal.ceiling_db)
		if power_sum > cap * cap:
			var scale: float = cap / sqrt(power_sum)
			for i: int in top_n:
				top_heard[i] *= scale
	return top_n


#Scores the buckets in rings out from at over lo to hi and returns the touched file count. Past the rings that can
#still beat the last of the loudest files, buckets nearer than far only add their view area.
func _rings(at: Vector2, reach: float, power: float, wd: float, wn: float, snow: MapAmbienceClassifier, lo: Vector2i,
		hi: Vector2i, far: float) -> int:
	var nt: int = 0
	var cb: Vector2i = _bucket(at)
	var rings: int = maxi(maxi(cb.x - lo.x, hi.x - cb.x), maxi(cb.y - lo.y, hi.y - cb.y))
	var live: bool = true
	for r: int in rings + 1:
		var near: float = maxf(0.0, (r - 1) * BUCKET_PX)
		live = live and near < reach and pow(1.0 - near / reach, power) * _top_gain * _top_lin > _last_heard()
		if not live and near >= far:
			break
		for by: int in range(maxi(cb.y - r, lo.y), mini(cb.y + r, hi.y) + 1):
			if absi(by - cb.y) == r:
				for bx: int in range(maxi(cb.x - r, lo.x), mini(cb.x + r, hi.x) + 1):
					nt = _score_bucket(by * _bcols + bx, at, reach, power, wd, wn, snow, nt, live)
				continue
			if cb.x - r >= lo.x:
				nt = _score_bucket(by * _bcols + cb.x - r, at, reach, power, wd, wn, snow, nt, live)
			if cb.x + r <= hi.x:
				nt = _score_bucket(by * _bcols + cb.x + r, at, reach, power, wd, wn, snow, nt, live)
	return nt


#True when the view or night weight wn moved by SHARE_MOVE or more since the last share pass.
func _view_moved(wn: float) -> bool:
	var tol: float = _view.size.length() * SHARE_MOVE
	return absf(wn - _share_wn) >= SHARE_MOVE or _view.position.distance_to(_share_view.position) >= tol \
		or _view.size.distance_to(_share_view.size) >= tol


#Class shares of the weighted view area summed by this score and the dominant class. A place that ties the land under
#it within TIE_SHARE is the dominant class.
func _shares() -> void:
	var total: float = 0.0
	for c: int in _cls_share.size():
		total += _cls_share[c]
	if total <= 0.0:
		return
	for c: int in _cls_share.size():
		_cls_share[c] /= total
		if _cls_share[c] > dominant_share:
			dominant_share = _cls_share[c]
			dominant = c
	if dominant < 0 or _cls_poi[dominant] == 1:
		return
	for c: int in _cls_share.size():
		if _cls_poi[c] == 1 and _cls_share[c] >= dominant_share * (1.0 - TIE_SHARE):
			dominant = c
			return


#Ranks file f with the Keep Db of a top file in the next score, for a file whose voice still holds it.
func hold(f: int) -> void:
	if f >= 0 and f < _was_top.size():
		_was_top[f] = _top_mark


#Share of the weighted view area held by the class of file f in the last balanced score.
func class_share(f: int) -> float:
	return _cls_share[file_cid[f]] if _area_on and file_cid[f] < _cls_share.size() else 0.0


#Gain of file f from the last balanced score: its class gain, 1 for a settlement file or a score without a balance.
#While a score runs its pruning uses the gains of the score before.
func balance_gain(f: int) -> float:
	return _fgain[f] if _area_on else 1.0


#Gain of class c from its share against the dominant share: Share Power times its decibel ratio, no lower than Share
#Floor Db, less Duck Db times the dominance (Dominance Min to Dominance Full of the dominant share) times one less the
#ratio. A water class stays under Water Bed Db until its share nears Water Own Share over Water Own Span.
func _class_gain(c: int) -> float:
	if dominant_share <= 0.0:
		return 1.0
	var s: float = _cls_share[c]
	var rel: float = clampf(s / dominant_share, 0.0, 1.0)
	var db: float = _bal.share_floor_db
	if rel > 0.0:
		db = maxf(db, 20.0 * _bal.share_power * log(rel) / log(10.0))
	db -= _bal.duck_db * smoothstep(_bal.dominance_min, _bal.dominance_full, dominant_share) * (1.0 - rel)
	if _cls_water[c] == 1:
		var own: float = smoothstep(_bal.water_own_share - _bal.water_own_span, _bal.water_own_share, s)
		db = minf(db, lerpf(_bal.water_bed_db, 0.0, own))
	return db_to_linear(db)


func _score_bucket(b: int, at: Vector2, reach: float, power: float, wd: float, wn: float,
		snow: MapAmbienceClassifier, nt: int, live: bool) -> int:
	if _fresh:
		_bucket_area(b, wd, wn, snow)
	if not live:
		return nt
	for g: int in range(_grp_start[b], _grp_start[b + 1]):
		checks += 1
		var gq: Vector2 = Vector2(clampf(at.x, _grp_rect[g * 4], _grp_rect[g * 4 + 2]),
			clampf(at.y, _grp_rect[g * 4 + 1], _grp_rect[g * 4 + 3]))
		var gd: float = at.distance_to(gq)
		var gr: float = reach if _grp_side[g] <= 0.0 else _place_reach(_grp_side[g], reach)
		if gd >= gr:
			continue
		var top: float = pow(1.0 - gd / gr, power) * _grp_gain[g]
		var rep: int = _grp_rep[g] * 4
		var lay: bool = _grp_stack[g] == 1
		if top * _grp_lin(rep, lay) <= _last_heard():
			continue
		if not (_beats(files[rep], files[rep + 1], top, wd, wn) or _beats(files[rep + 2], files[rep + 3], top, wd, wn)
				or (lay and (_beats(stack[rep], stack[rep + 1], top, wd, wn)
				or _beats(stack[rep + 2], stack[rep + 3], top, wd, wn)))):
			continue
		for j: int in range(_mem_start[g], _mem_start[g + 1]):
			var e: int = _mem[j]
			if _seen[e] == _stamp:
				continue
			_seen[e] = _stamp
			checks += 1
			var q: Vector2 = Vector2(clampf(at.x, rects[e * 4], rects[e * 4 + 2]),
				clampf(at.y, rects[e * 4 + 1], rects[e * 4 + 3]))
			var d: float = at.distance_to(q)
			var er: float = reach if _e_side[e] <= 0.0 else _place_reach(_e_side[e], reach)
			if d >= er:
				continue
			var s: float = pow(1.0 - d / er, _wpow if _e_water[e] == 1 else power) * gain[e]
			if s <= 0.0:
				continue
			var c: int = e * 4 + (2 if snow != null and snow.snowy(q) else 0)
			var fd: int = files[c]
			var fn: int = files[c + 1]
			if fd == fn:
				nt = _offer(fd, s, q, nt)
			else:
				if fd >= 0 and wd > 0.0001:
					nt = _offer(fd, s * wd, q, nt)
				if fn >= 0 and wn > 0.0001:
					nt = _offer(fn, s * wn, q, nt)
			if not lay:
				continue
			var sd: int = stack[c]
			var sn: int = stack[c + 1]
			if sd == sn:
				if sd >= 0:
					var day: bool = fd == fn or wd >= wn
					nt = _offer_stack(sd, s if fd == fn else s * maxf(wd, wn), q, nt, fd if day else fn)
			else:
				if sd >= 0 and wd > 0.0001:
					nt = _offer_stack(sd, s * wd, q, nt, fd)
				if sn >= 0 and wn > 0.0001:
					nt = _offer_stack(sn, s * wn, q, nt, fn)
	return nt


#Adds the centre weighted area of every group of bucket b inside the view to its day and night files at weights wd and
#wn. A group on the view edge keeps the area its emitters have inside the view. Snowy states come from
#snow at each group's area centre, SNOW_READS groups re-read a score.
func _bucket_area(b: int, wd: float, wn: float, snow: MapAmbienceClassifier) -> void:
	var bb: Rect2 = Rect2(_origin + Vector2(b % _bcols, b / _bcols) * BUCKET_PX, Vector2(BUCKET_PX, BUCKET_PX))
	var clip: Rect2 = bb.intersection(_view)
	if clip.size.x <= 0.0 or clip.size.y <= 0.0:
		return
	var whole: bool = _view.encloses(bb)
	for g: int in range(_grp_start[b], _grp_start[b + 1]):
		if _grp_free[g] == 1:
			continue
		var a: float = _grp_area[g]
		var mid: Vector2 = _grp_mid[g]
		if not whole:
			var piece: Vector3 = _clip_area(_mem, _mem_start[g], _mem_start[g + 1], clip)
			if piece.z <= 0.0:
				continue
			a = piece.z
			mid = Vector2(piece.x, piece.y)
		var wa: float = a * maxf(0.0, 1.0 - mid.distance_to(_vc) / _vhalf)
		if wa <= 0.0:
			continue
		var c: int = g * 4 + (2 if snow != null and _snowy(g, snow) else 0)
		var cd: int = _grp_cls[c]
		var cn: int = _grp_cls[c + 1]
		if cn == SAME_FILE:
			if cd >= 0:
				_cls_share[cd] += wa
		else:
			if cd >= 0:
				_cls_share[cd] += wa * wd
			if cn >= 0:
				_cls_share[cn] += wa * wn


func _snowy(g: int, snow: MapAmbienceClassifier) -> bool:
	if _grp_snow[g] == 2:
		_grp_snow[g] = 1 if snow.snowy(_grp_mid[g]) else 0
	return _grp_snow[g] == 1


#Marks SNOW_READS groups from a rotating start for a fresh snowy read.
func _age_snow() -> void:
	var n: int = _grp_snow.size()
	for i: int in mini(SNOW_READS, n):
		_grp_snow[_snow_next] = 2
		_snow_next = (_snow_next + 1) % n


#True when score s could raise the best heard of day file fd at weight wd or night file fn at weight wn.
func _beats(fd: int, fn: int, s: float, wd: float, wn: float) -> bool:
	if fd == fn:
		return _could(fd, s)
	return (wd > 0.0001 and _could(fd, s * wd)) or (wn > 0.0001 and _could(fn, s * wn))


#Top file volume of the emitter files from index rep, and its overlay files when lay, each times its balance gain from
#the last balanced score.
func _grp_lin(rep: int, lay: bool) -> float:
	var vol: PackedFloat32Array = _fbal if _area_on else file_lin
	var lin: float = 0.0
	for s: int in STATES:
		if files[rep + s] >= 0:
			lin = maxf(lin, vol[files[rep + s]])
		if lay and stack[rep + s] >= 0:
			lin = maxf(lin, vol[stack[rep + s]])
	return lin


#Reach of an emitter whose place has longest side px under the score reach.
func _place_reach(side: float, reach: float) -> float:
	return minf(reach, maxf(_poi_min, _poi_sides * side))


#Reach of emitter e under the score reach by the tuning of the last score.
func reach_of(e: int, reach: float) -> float:
	return reach if _e_side[e] <= 0.0 else _place_reach(_e_side[e], reach)


#Heard level of the last of the loudest files so far, 0 while fewer files are heard.
func _last_heard() -> float:
	return _run_heard[_run_n - 1] if _run_n == _run_file.size() else 0.0


#Raises file f to heard among the loudest files so far, heard times its last balance gain under a balance.
func _keep(f: int, heard: float) -> void:
	var i: int = -1
	for j: int in _run_n:
		if _run_file[j] == f:
			i = j
			break
	if i < 0:
		if _run_n < _run_file.size():
			i = _run_n
			_run_n += 1
		elif heard <= _run_heard[_run_n - 1]:
			return
		else:
			i = _run_n - 1
	while i > 0 and _run_heard[i - 1] < heard:
		_run_file[i] = _run_file[i - 1]
		_run_heard[i] = _run_heard[i - 1]
		i -= 1
	_run_file[i] = f
	_run_heard[i] = heard


#Offers overlay file f like _offer and keeps base, the file it rides on, while this offer is its loudest.
func _offer_stack(f: int, s: float, q: Vector2, nt: int, base: int) -> int:
	var was: float = _best_heard[f] if _best_stamp[f] == _stamp else -1.0
	nt = _offer(f, s, q, nt)
	if _best_heard[f] > was:
		_best_base[f] = base
	return nt


#Base file of overlay file f at its loudest emitter in the last score; -1 for a normal file.
func stack_base(f: int) -> int:
	return _best_base[f] if f >= 0 and f < file_stack.size() and file_stack[f] == 1 else -1


func _could(f: int, s: float) -> bool:
	return f >= 0 and s > 0.0 and (_best_stamp[f] != _stamp or s * file_lin[f] > _best_heard[f])


func _offer(f: int, s: float, q: Vector2, nt: int) -> int:
	if f < 0:
		return nt
	var heard: float = s * file_lin[f]
	if _best_stamp[f] != _stamp:
		_best_stamp[f] = _stamp
		_best_heard[f] = heard
		_best_score[f] = s
		_best_at[f] = q
		_touched[nt] = f
		_keep(f, heard * _fgain[f] if _area_on else heard)
		return nt + 1
	if heard > _best_heard[f]:
		_best_heard[f] = heard
		_best_score[f] = s
		_best_at[f] = q
		_keep(f, heard * _fgain[f] if _area_on else heard)
	return nt


#File ids of the emitters whose rect holds p in state (0 day open, 1 night open, 2 day cold, 3 night cold).
func files_at(p: Vector2, state: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	var b: int = _bucket(p).y * _bcols + _bucket(p).x
	for j: int in range(_bucket_start[b], _bucket_start[b + 1]):
		var e: int = _bucket_items[j]
		var r: Rect2 = Rect2(rects[e * 4], rects[e * 4 + 1], rects[e * 4 + 2] - rects[e * 4],
			rects[e * 4 + 3] - rects[e * 4 + 1])
		var f: int = files[e * 4 + state]
		if r.has_point(p) and f >= 0 and not out.has(f):
			out.append(f)
	return out


#File id of path on bus; -1 when no emitter plays it.
func file_of(path: String, bus: StringName) -> int:
	return int(_file_id.get(path + "|" + String(bus), -1))


#File id of a row outside the emitters (the neutral underlay), added on first use with no emitter.
func extra_file(row: Dictionary, cls: String) -> int:
	var before: int = file_path.size()
	var one: Array[Dictionary] = [row]
	var f: int = _file_of(one, 0, cls, false)
	if file_path.size() != before:
		_best_stamp.append(0)
		_best_heard.append(0.0)
		_best_score.append(0.0)
		_best_at.append(Vector2.ZERO)
		_best_base.append(-1)
		_touched.append(0)
		_was_top.append(0)
	return f
