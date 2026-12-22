class_name MapAmbienceStackTests extends RefCounted
#Stack rows: the loader reads the Stack column, stack picks score like normal picks in their own set, normal picks never
#return them, an overlay rides only on the emitters of its base and ranks under it, and the warm marsh carries one by day
#and none at night. Run from MapAmbienceTests.

const MARSH_AT: Vector2 = Vector2(2176, 1044)
const MARSH_REACH: float = 1024.0


static func run(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	_case_loader(res)
	_case_pick(res)
	_case_marsh(res, table)
	if not MapData.has_bake():
		TestFixtures.skip(res, "overlays on the baked map", "no map bake")
		return
	var e: MapAmbienceEmitters = MapAmbienceEmitterTests.shared()
	_case_area(res, e)
	_case_rank(res, e)
	_case_voices(res, host, table)


static func _row(cls: String, nation: String, night: String, file: String, stack: String, line: int) -> Dictionary:
	return {"Class": cls, "Nation": nation, "Place": "", "Night": night, "Climate": "Warm", "File": file,
		"Volume dB": "-6", "Category": "Land", "Priority": "3", "Creature": "1", "Stack": stack, "_row": line}


static func _files(rows: Array[Dictionary]) -> String:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in rows:
		out.append(String(row["path"]).get_file())
	return ",".join(out)


#Blank and 0 read as normal rows, 1 as a Stack row, any other value is an error naming the line.
static func _case_loader(res: Dictionary) -> void:
	var raw: Array[Dictionary] = [_row("marsh", "", "No", "a.ogg", "", 2), _row("marsh", "", "No", "b.ogg", "0", 3),
		_row("marsh", "", "No", "c.ogg", "1", 4), _row("marsh", "", "No", "d.ogg", "2", 5),
		_row("marsh", "", "No", "e.ogg", "x", 6)]
	var t: MapAmbienceTable = MapAmbienceTable.from_rows(raw)
	var flags: Array[bool] = []
	for row: Dictionary in t.rows:
		flags.append(bool(row["stack"]))
	var errs: PackedStringArray = PackedStringArray(t.errors)
	var ok: bool = flags == [false, false, true] and errs.size() == 2 \
		and errs[0] == "line 5: Stack must be blank, 0 or 1" and errs[1] == "line 6: Stack must be blank, 0 or 1"
	TestFixtures.check(res, "the Stack column reads blank and 0 as normal, 1 as a stack and rejects other values", ok,
		"%s %s" % [str(flags), str(errs)])
	var raw_cols: Array[Dictionary] = TsvReader.load_header_rows(MapAmbienceTable.TSV_PATH)
	var cols: Array = raw_cols[0].keys() if not raw_cols.is_empty() else []
	var at: int = cols.find("Stack")
	TestFixtures.check(res, "MapAmbience.tsv carries the Stack column after Creature",
		at > 0 and cols[at - 1] == "Creature", str(cols))


#A nation stack row beats the generic stack rows, the top score are alternates, normal picks and class_suits skip stack
#rows and a stack pick returns no normal row.
static func _case_pick(res: Dictionary) -> void:
	var raw: Array[Dictionary] = [_row("marsh", "", "No", "base.ogg", "0", 2), _row("marsh", "", "No", "over1.ogg", "1", 3),
		_row("marsh", "", "No", "over2.ogg", "1", 4), _row("marsh", "Copari", "No", "overc.ogg", "1", 5),
		_row("bog", "", "No", "bog.ogg", "1", 6)]
	var t: MapAmbienceTable = MapAmbienceTable.from_rows(raw)
	var copari: int = MapAmbienceTable.nation_id("Copari")
	var none: PackedStringArray = PackedStringArray()
	var generic: String = _files(t.pick_stack("marsh", 0, none, false))
	var nation: String = _files(t.pick_stack("marsh", copari, none, false))
	var night: String = _files(t.pick_stack("marsh", 0, none, true))
	var normal: String = _files(t.pick("marsh", copari, none, false))
	var bog: String = _files(t.pick("bog", 0, none, false))
	TestFixtures.check(res, "stack picks score like normal picks: nation first, top score alternates, night gated",
		generic == "over1.ogg,over2.ogg" and nation == "overc.ogg" and night.is_empty(),
		"generic %s nation %s night %s" % [generic, nation, night])
	TestFixtures.check(res, "a normal pick and class_suits never take a stack row",
		normal == "base.ogg" and not bog.contains("bog.ogg") and not t.class_suits("bog", false)
		and t.class_suits("marsh", false), "normal %s bog %s" % [normal, bog])


#The warm marsh has stack rows by day and none at night, each a Creature row on the Land bus.
static func _case_marsh(res: Dictionary, table: MapAmbienceTable) -> void:
	var none: PackedStringArray = PackedStringArray()
	var day: Array[Dictionary] = table.pick_stack("marsh", 0, none, false, MapAudioBuses.LAND)
	var night: Array[Dictionary] = table.pick_stack("marsh", 0, none, true, MapAudioBuses.LAND)
	var ok: bool = day.size() == 3 and night.is_empty()
	for row: Dictionary in day:
		ok = ok and bool(row["creature"]) and String(row["path"]).get_file().begins_with("SFX_Marsh_Creature-Overlay")
	TestFixtures.check(res, "the warm marsh carries a creature overlay by day and none at night", ok,
		"day %s night %s" % [_files(day), _files(night)])


#Every overlay id sits on an emitter that plays a base file in the same state, its file takes the base's class, and the
#marsh has emitters with an overlay.
static func _case_area(res: Dictionary, e: MapAmbienceEmitters) -> void:
	var bad: Array[String] = []
	var held: int = 0
	var marsh: int = 0
	for k: int in e.count():
		for s: int in MapAmbienceEmitters.STATES:
			var o: int = e.stack[k * 4 + s]
			if o < 0:
				continue
			held += 1
			var b: int = e.files[k * 4 + s]
			if b < 0 or e.file_stack[o] != 1 or e.file_stack[b] != 0 or e.file_class[o] != e.file_class[b]:
				bad.append("emitter %d state %d" % [k, s])
			elif e.file_class[b] == "marsh":
				marsh += 1
	TestFixtures.check(res, "an overlay only rides an emitter with a base file of its class",
		held > 0 and marsh > 0 and bad.is_empty(), "marsh %d %s" % [marsh, TestFixtures.detail(bad, held, "overlays")])


#By day on the marsh, with every file kept, the overlay ranks under its base, the marsh file it rides.
static func _case_rank(res: Dictionary, e: MapAmbienceEmitters) -> void:
	var t: MapAmbienceTuning = MapAmbienceTuning.shared()
	var view: Vector2 = Vector2(MARSH_REACH, MARSH_REACH * 9.0 / 16.0)
	e.set_settlement(MARSH_AT, MARSH_AT, MARSH_REACH, 1.0, -1, 0.0)
	e.resize_top(e.file_path.size())
	for i: int in 2:
		e.set_balance(Rect2(MARSH_AT - view * 0.5, view), t)
		e.score(MARSH_AT, MARSH_REACH * t.range_views, 0.0, t.falloff_power, null)
	var over: int = -1
	var base_at: int = -1
	var base: int = -1
	for i: int in e.top_n:
		if e.file_stack[e.top_file[i]] == 1 and over < 0:
			over = i
			base = e.stack_base(e.top_file[i])
	for i: int in e.top_n:
		if e.top_file[i] == base:
			base_at = i
	var names: PackedStringArray = PackedStringArray()
	for i: int in e.top_n:
		names.append(e.file_path[e.top_file[i]].get_file())
	var ok: bool = over >= 0 and base_at >= 0 and base_at < over and e.file_class[base] == "marsh" \
		and e.top_heard[over] <= e.top_heard[base_at]
	TestFixtures.check(res, "on the marsh by day the overlay plays under its base, ranked below it", ok,
		"overlay #%d base #%d %s" % [over, base_at, ",".join(names)])
	e.resize_top(t.top_files)
	e.set_balance(Rect2(), null)


#Walking the marsh by day the pool plays the overlay, and every frame an audible overlay has its base held and wanted.
static func _case_voices(res: Dictionary, host: Node, table: MapAmbienceTable) -> void:
	MapAmbienceWorldTests._load_warm(table)
	var rig: Array = MapAmbienceWorldTests._rig(host, table, MapAmbienceClassifier.load_default(), MARSH_AT, false)
	var amb: MapAmbience = rig[2]
	var v: MapAmbienceVoices = amb.voices()
	var played: bool = false
	var bad: Array[String] = []
	var frames: int = 0
	var from: Vector2 = MARSH_AT
	for to: Vector2 in [MARSH_AT + Vector2(160, 0), MARSH_AT, MARSH_AT + Vector2(0, 120), MARSH_AT]:
		for i: int in 60:
			var p: Vector2 = from.lerp(to, float(i + 1) / 60.0)
			MapAmbienceWorldTests._move(rig, {}, p, p, MapAmbienceWorldTests.FRAME_DT)
			frames += 1
			for j: int in v.size():
				var f: int = v.file_of(j)
				if f < 0 or amb.emitters.file_stack[f] != 1 or v.goal_of(j) <= 0.0:
					continue
				played = true
				var h: int = v.holder(amb.emitters.stack_base(f))
				if h < 0 or v.goal_of(h) <= 0.0:
					bad.append(amb.emitters.file_path[f].get_file())
		from = to
	MapAmbienceWorldTests._drop(rig)
	TestFixtures.check(res, "the pool plays an overlay only while its base plays", played and bad.is_empty(),
		"played %s %s" % [played, TestFixtures.detail(bad, frames, "frames")])
