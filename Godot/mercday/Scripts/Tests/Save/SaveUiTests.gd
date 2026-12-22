extends RefCounted

#The save list over real slot folders: the SaveIndex rows read from disk, the SaveBar and SaveDetail cells of damaged and
#other-version rows, the save mode of FileSelect with its Overwrite and Load confirms, and the Save and Load pages of
#the Game Menu tab. Run with the save-ui-tests harness flag.

const TAB_SCENE: String = "res://Scenes/GUI/Shared/GameMenuTab.tscn"
const NEW_VERSION: int = SaveCodec.VERSION + 1


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	SaveIndex.source = Callable()
	_empty_root(res)
	_board_rows(res)
	_older_generation(res)
	_newest_decides(res)
	_copy_rules(res)
	_delete_rules(res)
	_full_root(res)
	_source_seam(res)
	_only_damaged(res)
	await _load_cells(host, res)
	await _detail_pane(host, res)
	_shot_data(res)
	await _row_counts(host, res)
	await _moved_row(host, res)
	await _moved_actions(host, res)
	await _pick_rules(host, res)
	await _overwrite_confirm(host, res)
	await _load_confirm(host, res)
	await _full_list(host, res)
	await _tab_flows(host, res)
	await _tab_file_signals(host, res)
	SaveIndex.source = Callable()
	SaveKit.clear_scratch()
	return TestFixtures.summarize(res, "SAVE UI")


#Writes one slot folder: a world and a guild part, a shot part when opts holds shot bytes, then the manifest.
#opts: gen (default 1), version (the container head of the manifest, default the current one), shot (png bytes),
#pad (filler length of the parts).
static func write_slot(slot: String, meta: Dictionary, opts: Dictionary = {}) -> void:
	var gen: int = int(opts.get("gen", 1))
	var parts: Array[String] = ["world", "guild"]
	if opts.has("shot"):
		parts.append("shot")
	DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(slot))
	var files: Dictionary = {}
	for part: String in parts:
		var path: String = SaveLayout.part_path(slot, StringName(part), gen)
		var body: Dictionary = {"pad": "x".repeat(int(opts.get("pad", 64)))}
		if part == "shot":
			body = {"png": opts["shot"]}
		var sha: String = SaveCodec.write(path, body)
		files[part] = {"gen": gen, "sha": sha, "bytes": FileAccess.get_file_as_bytes(path).size()}
	var manifest: Dictionary = {"version": SaveCodec.VERSION, "generation": gen,
		"minute": int(meta.get("minute", 0)), "files": files, "meta": meta}
	var bytes: PackedByteArray = SaveCodec.pack(manifest)
	bytes.encode_u16(0, int(opts.get("version", SaveCodec.VERSION)))
	SaveCodec.store(SaveLayout.manifest_path(slot, gen), bytes)


#Flips every bit of one byte in the middle of a file, which the encrypted reader rejects.
static func flip_byte(path: String) -> void:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return
	var at: int = bytes.size() >> 1
	bytes[at] = bytes[at] ^ 0xFF
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_buffer(bytes)
		file.close()


static func meta_of(guild: String, minute: int, age_s: int, kind: String = SaveIndex.KIND_MANUAL) -> Dictionary:
	return {"guild_name": guild, "plan": "pro", "minute": minute, "kind": kind, "beaten": false, "playtime_s": 7200,
		"created_unix": int(Time.get_unix_time_from_system()) - age_s, "nation": "Aisling", "difficulty": 3,
		"onboarding": true, "notes": 1200, "debt": 0, "mercs": 4, "contracts_done": 2}


#An auto row, three readable manual rows (slot01 with a shot part), a damaged slot04 and a slot05 made by another version.
#List order: auto, slot02, slot01, slot03, slot04, slot05.
static func fill_board() -> void:
	write_slot(SaveLayout.AUTO, meta_of("Iron Wolves", 1000, 7200, "Auto-save"))
	write_slot("slot01", meta_of("First Guild", 9000, 3000), {"shot": shot_png()})
	write_slot("slot02", meta_of("Second Guild", 2000, 60))
	write_slot("slot03", meta_of("Third Guild", 5000, 4000))
	write_slot("slot04", meta_of("Broken Guild", 3000, 5000))
	flip_byte(SaveLayout.manifest_path("slot04", 1))
	write_slot("slot05", meta_of("Future Guild", 4000, 600), {"version": NEW_VERSION})


#Slots slot01 to slotN with slot01 the newest.
static func write_manual(count: int) -> void:
	for i: int in range(1, count + 1):
		write_slot("slot%02d" % i, meta_of("Guild %d" % i, 1000 * i, 60 * i))


static func shot_png(width: int = 16, height: int = 9) -> PackedByteArray:
	var image: Image = Image.create_empty(width, height, false, Image.FORMAT_RGB8)
	for y: int in height:
		for x: int in width:
			image.set_pixel(x, y, Color(float(x) / float(width), float(y) / float(height), 0.6))
	return image.save_png_to_buffer()


static func raw_bytes(count: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(count)
	return out


#A fresh empty save root under the scratch folder.
static func fresh() -> void:
	SaveKit.clear_scratch()
	SaveKit.scratch_root()


static func slots_of(rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in rows:
		out.append(str(row.get("slot", "")))
	return out


static func by_slot(rows: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in rows:
		out[str(row.get("slot", ""))] = row
	return out


static func parts_bytes(slot: String, names: Array, gen: int = 1) -> int:
	var total: int = 0
	for part: Variant in names:
		total += FileAccess.get_file_as_bytes(SaveLayout.part_path(slot, StringName(str(part)), gen)).size()
	return total


static func same_part(a: String, b: String, part: StringName) -> bool:
	var sha: String = FileAccess.get_sha256(SaveLayout.part_path(a, part, 1))
	return sha != "" and sha == FileAccess.get_sha256(SaveLayout.part_path(b, part, 1))


static func facts_shown(pane: SaveDetail) -> int:
	var shown: int = 0
	for line: Array in SaveDetail.LINES:
		var row: ValueRow = pane.row(str(line[0]))
		if row != null and row.visible:
			shown += 1
	return shown


static func bars_by_slot(fs: FileSelect) -> Dictionary:
	var out: Dictionary = {}
	for bar: SaveBar in fs.bars():
		out[bar.slot()] = bar
	return out


static func first_empty(fs: FileSelect) -> SaveBar:
	for bar: SaveBar in fs.bars():
		if bar.is_empty():
			return bar
	return null


#The slots a list emitted: {"save": [...], "load": [...]}.
static func collect(fs: FileSelect) -> Dictionary:
	var got: Dictionary = {"save": [], "load": []}
	fs.save_picked.connect(func(slot: String) -> void: (got["save"] as Array).append(slot))
	fs.load_picked.connect(func(slot: String) -> void: (got["load"] as Array).append(slot))
	return got


static func open_list(host: Node, mode: StringName, running: bool) -> FileSelect:
	var window: SubWindow = FileSelect.open_window(host, mode, running)
	await TestFixtures.frames(host, 2)
	return window.current() as FileSelect


static func close_list(host: Node, fs: FileSelect) -> void:
	var window: Node = fs.get_parent().get_parent() if is_instance_valid(fs) else null
	if is_instance_valid(fs) and fs.confirm_dialog().is_open():
		fs.confirm_dialog().close()
	if window is SubWindow and (window as SubWindow).is_open():
		(window as SubWindow).close()
	if window != null:
		window.queue_free()
	SaveIndex.source = Callable()
	await TestFixtures.frames(host, 2)


#Presses the confirm or the cancel button of the open confirm dialog of a list.
static func answer(host: Node, fs: FileSelect, yes: bool) -> void:
	await TestFixtures.frames(host, 1)
	if yes:
		fs.confirm_dialog().press_confirm()
	else:
		fs.confirm_dialog().press_cancel()
	await TestFixtures.frames(host, 1)


static func _empty_root(res: Dictionary) -> void:
	fresh()
	TestFixtures.check(res, "an empty root lists nothing and has no latest save",
		SaveIndex.read_slots().is_empty() and SaveIndex.list().is_empty() and not SaveIndex.has_any()
			and SaveIndex.latest().is_empty() and SaveIndex.last_save().is_empty())


static func _board_rows(res: Dictionary) -> void:
	fresh()
	fill_board()
	var rows: Array[Dictionary] = SaveIndex.read_slots()
	var order: Array[String] = slots_of(rows)
	TestFixtures.check(res, "read_slots lists auto, the newest manual rows, then the damaged row",
		order == ["auto", "slot02", "slot01", "slot03", "slot04", "slot05"], str(order))
	TestFixtures.check(res, "list matches read_slots when no source is set", slots_of(SaveIndex.list()) == order)
	var by: Dictionary = by_slot(rows)
	var auto: Dictionary = by["auto"]
	var good: Dictionary = by["slot01"]
	var plain: Dictionary = by["slot02"]
	TestFixtures.check(res, "a readable row holds its meta with the slot, auto, version, shot and damaged keys",
		str(good.get("guild_name", "")) == "First Guild" and str(good["slot"]) == "slot01" and not bool(good["auto"])
			and bool(auto["auto"]) and not bool(good["damaged"]) and int(good["version"]) == SaveCodec.VERSION
			and int(good["minute"]) == 9000, str(good.keys()))
	TestFixtures.check(res, "bytes is the size of the part files the manifest lists",
		int(good["bytes"]) == parts_bytes("slot01", ["world", "guild", "shot"])
			and int(auto["bytes"]) == parts_bytes("auto", ["world", "guild"]), "%s %s" % [good["bytes"], auto["bytes"]])
	TestFixtures.check(res, "the shot flag is set only on the row with a shot part",
		bool(good["shot"]) and not bool(plain["shot"]) and not bool(auto["shot"]))
	var damaged: Dictionary = by["slot04"]
	var keys: Array = damaged.keys()
	keys.sort()
	TestFixtures.check(res, "a flipped manifest reads as a damaged row holding only slot, auto, bytes and damaged",
		keys == ["auto", "bytes", "damaged", "slot"] and bool(damaged["damaged"]) and int(damaged["bytes"]) > 0,
		str(keys))
	var other: Dictionary = by["slot05"]
	var other_keys: Array = other.keys()
	other_keys.sort()
	TestFixtures.check(res, "a manifest from another version stays listed with that version",
		int(other["version"]) == NEW_VERSION and not bool(other["damaged"])
			and other_keys == ["auto", "bytes", "damaged", "shot", "slot", "version"]
			and SaveBar.status_text(other) == SaveBar.OTHER_VERSION_TEXT and SaveBar.status_text(good) == ""
			and SaveBar.status_text(damaged) == SaveBar.DAMAGED_TEXT, str(other.get("version", "")))
	var newest: Dictionary = SaveIndex.latest()
	var last: Dictionary = SaveIndex.last_save()
	TestFixtures.check(res, "latest and last_save name the newest readable row and skip the damaged one",
		str(newest.get("slot", "")) == "slot02" and int(last.get("unix", 0)) == int(plain["created_unix"])
			and str(last.get("kind", "")) == SaveIndex.KIND_MANUAL, str(last))


static func _older_generation(res: Dictionary) -> void:
	fresh()
	write_slot("slot01", meta_of("Old Guild", 1000, 100), {"gen": 1})
	write_slot("slot01", meta_of("New Guild", 2000, 50), {"gen": 2})
	var before: String = str((by_slot(SaveIndex.read_slots())["slot01"] as Dictionary).get("guild_name", ""))
	flip_byte(SaveLayout.manifest_path("slot01", 2))
	var row: Dictionary = by_slot(SaveIndex.read_slots())["slot01"]
	TestFixtures.check(res, "a flipped newest manifest falls back to the older generation",
		before == "New Guild" and str(row.get("guild_name", "")) == "Old Guild" and not bool(row["damaged"]),
		"%s -> %s" % [before, row.get("guild_name", "")])


#A newest manifest from another version decides the row even when an older generation reads.
static func _newest_decides(res: Dictionary) -> void:
	fresh()
	write_slot("slot01", meta_of("Old Guild", 1000, 100), {"gen": 1})
	write_slot("slot01", meta_of("New Guild", 2000, 50), {"gen": 2, "version": NEW_VERSION})
	var row: Dictionary = by_slot(SaveIndex.read_slots())["slot01"]
	TestFixtures.check(res, "a newest manifest from another version hides the older generation",
		int(row.get("version", 0)) == NEW_VERSION and not row.has("guild_name") and not bool(row["damaged"])
			and SaveIndex.latest().is_empty() and SaveIndex.last_save().is_empty(), str(row))
	var gen: int = SaveIndex._shot_gen(SaveCodec.read(SaveLayout.manifest_path("slot01", 1)))
	TestFixtures.check(res, "the shot entry is found under the key type a read manifest holds",
		SaveIndex._shot_gen({"files": {"shot": {"gen": 4}}}) == 4
			and SaveIndex._shot_gen({"files": {&"shot": {"gen": 5}}}) == 5 and gen == -1, str(gen))


static func _copy_rules(res: Dictionary) -> void:
	fresh()
	fill_board()
	var before: Dictionary = by_slot(SaveIndex.read_slots())
	var stamp: int = int(Time.get_unix_time_from_system())
	var id: String = SaveIndex.copy("slot01")
	var made: Dictionary = by_slot(SaveIndex.read_slots()).get("slot06", {})
	TestFixtures.check(res, "copy takes the first free manual slot id", id == "slot06" and not made.is_empty(), id)
	TestFixtures.check(res, "a copy keeps the part files, the size and the shot of its source",
		same_part("slot06", "slot01", &"world") and same_part("slot06", "slot01", &"guild")
			and same_part("slot06", "slot01", &"shot") and bool(made.get("shot", false))
			and int(made.get("bytes", -1)) == int((before["slot01"] as Dictionary)["bytes"]))
	var written: int = int(made.get("created_unix", 0))
	TestFixtures.check(res, "a copy is stamped as a manual save written now",
		str(made.get("kind", "")) == SaveIndex.KIND_MANUAL and written >= stamp and written <= stamp + 5,
		"%d vs %d" % [written, stamp])
	var from_auto: String = SaveIndex.copy(SaveLayout.AUTO)
	var auto_copy: Dictionary = by_slot(SaveIndex.read_slots()).get(from_auto, {})
	TestFixtures.check(res, "copying the auto-save makes a manual save of it in the next free slot",
		from_auto == "slot07" and str(auto_copy.get("kind", "")) == SaveIndex.KIND_MANUAL
			and not bool(auto_copy.get("auto", true)) and str(auto_copy.get("guild_name", "")) == "Iron Wolves",
		from_auto)
	var count: int = SaveLayout.slots_on_disk().size()
	TestFixtures.check(res, "copy of a slot that is not on disk returns an empty id and adds no folder",
		SaveIndex.copy("slot20") == "" and SaveLayout.slots_on_disk().size() == count)


static func _delete_rules(res: Dictionary) -> void:
	fresh()
	fill_board()
	var gone: bool = SaveIndex.delete("slot03")
	TestFixtures.check(res, "delete removes the slot folder and the row",
		gone and not DirAccess.dir_exists_absolute(SaveLayout.slot_dir("slot03"))
			and not slots_of(SaveIndex.list()).has("slot03"))
	TestFixtures.check(res, "delete refuses the auto row and a slot that is not there",
		not SaveIndex.delete(SaveLayout.AUTO) and DirAccess.dir_exists_absolute(SaveLayout.slot_dir(SaveLayout.AUTO))
			and not SaveIndex.delete("slot21"))
	TestFixtures.check(res, "a damaged slot can be deleted",
		SaveIndex.delete("slot04") and not DirAccess.dir_exists_absolute(SaveLayout.slot_dir("slot04")))
	TestFixtures.check(res, "the first free id is reused after a delete", SaveIndex.copy("slot01") == "slot03")


static func _full_root(res: Dictionary) -> void:
	fresh()
	write_manual(SaveLayout.MANUAL_MAX)
	var count: int = SaveLayout.slots_on_disk().size()
	TestFixtures.check(res, "with every manual slot used copy returns an empty id and adds no folder",
		SaveIndex.copy("slot01") == "" and SaveLayout.slots_on_disk().size() == count and count == SaveLayout.MANUAL_MAX,
		str(count))


static func _source_seam(res: Dictionary) -> void:
	fresh()
	fill_board()
	var on_disk: PackedStringArray = SaveLayout.slots_on_disk()
	var rows: Array[Dictionary] = [{"slot": "x1", "auto": false, "guild_name": "Injected", "created_unix": 100}]
	SaveIndex.source = func() -> Array[Dictionary]: return rows
	var listed: Array[String] = slots_of(SaveIndex.list())
	var made: String = SaveIndex.copy("x1")
	var grown: Array[String] = slots_of(SaveIndex.list())
	var removed: bool = SaveIndex.delete(made)
	SaveIndex.source = Callable()
	TestFixtures.check(res, "an injected source replaces the disk rows and copy and delete only change it",
		listed == ["x1"] and made == "slot01" and grown == ["slot01", "x1"] and removed
			and SaveLayout.slots_on_disk() == on_disk and SaveIndex.read_slots().size() == on_disk.size(),
		"%s %s %s" % [listed, made, grown])


static func _only_damaged(res: Dictionary) -> void:
	fresh()
	write_slot("slot01", meta_of("Lost Guild", 1000, 100))
	flip_byte(SaveLayout.manifest_path("slot01", 1))
	TestFixtures.check(res, "with only a damaged slot there is a row but no latest save",
		SaveIndex.has_any() and SaveIndex.latest().is_empty() and SaveIndex.last_save().is_empty())


static func _load_cells(host: Node, res: Dictionary) -> void:
	fresh()
	fill_board()
	var fs: FileSelect = await open_list(host, &"load", false)
	var bars: Dictionary = bars_by_slot(fs)
	var good: SaveBar = bars["slot01"]
	var plain: SaveBar = bars["slot02"]
	var damaged: SaveBar = bars["slot04"]
	var other: SaveBar = bars["slot05"]
	var cells: Array[String] = []
	for which: StringName in [&"when", &"plan", &"kind", &"played", &"created"]:
		cells.append(damaged.cell_text(which))
	TestFixtures.check(res, "a damaged row shows its note, empty detail cells and its size",
		damaged.guild_label().text == SaveBar.DAMAGED_TEXT and cells == ["", "", "", "", ""]
			and damaged.cell_text(&"size") == SaveBar.size_text(int(damaged.meta["bytes"])), str(cells))
	TestFixtures.check(res, "damaged slot: Load disabled",
		damaged.load_button().disabled and not damaged.delete_button().disabled and not good.load_button().disabled,
		"%s Load off, Delete on" % damaged.slot())
	TestFixtures.check(res, "an other-version row shows its note and cannot be loaded",
		other.guild_label().text == SaveBar.OTHER_VERSION_TEXT and other.load_button().disabled
			and other.cell_text(&"plan") == "" and not other.delete_button().disabled)
	TestFixtures.check(res, "a good row shows its guild, date, plan and kind",
		good.guild_label().text == "First Guild" and good.cell_text(&"when") == SaveBar.when_text(9000)
			and good.cell_text(&"plan") == SaveBar.plan_name("pro") and good.cell_text(&"kind") == SaveIndex.KIND_MANUAL)
	var cell: IconRect = plain.logo_cell()
	TestFixtures.check(res, "a row without a logo shows the banner placeholder",
		cell.visible and cell.icon_id == SaveBar.LOGO_ID and cell.pixel_scale == SaveBar.LOGO_SCALE,
		"%s x%s" % [cell.icon_id, cell.pixel_scale])
	var logo: PackedByteArray = raw_bytes(SaveBar.LOGO_BYTES)
	for i: int in logo.size():
		logo[i] = i % GuildIdentity.PALETTE.size()
	var made: Texture2D = GuildIdentity.texture_of(logo, 1)
	var with_logo: Dictionary = plain.meta.duplicate(true)
	with_logo["logo"] = logo
	plain.fill_row(with_logo)
	TestFixtures.check(res, "a row with a logo draws it",
		made != null and cell.icon_id == "" and cell.icon != null and SaveBar.logo_texture(with_logo) != null,
		"%s" % cell.icon_id)
	TestFixtures.check(res, "a logo of the wrong size or no logo draws nothing",
		SaveBar.logo_texture({"logo": raw_bytes(10)}) == null and SaveBar.logo_texture({}) == null)
	await close_list(host, fs)


static func _detail_pane(host: Node, res: Dictionary) -> void:
	fresh()
	fill_board()
	write_slot("slot06", meta_of("Blank Guild", 6000, 900), {"shot": raw_bytes(8)})
	var fs: FileSelect = await open_list(host, &"load", false)
	var bars: Dictionary = bars_by_slot(fs)
	var good: SaveBar = bars["slot01"]
	var plain: SaveBar = bars["slot02"]
	var damaged: SaveBar = bars["slot04"]
	var other: SaveBar = bars["slot05"]
	var pane: SaveDetail = fs.detail()
	var title: Label = pane.get_node(pane.title_path)
	var thumb: TextureRect = pane.get_node(pane.thumb_path)
	fs.press_bar(damaged)
	TestFixtures.check(res, "the detail of a damaged row is titled Damaged with no facts and no thumbnail",
		title.text == SaveBar.DAMAGED_TEXT and facts_shown(pane) == 0 and not thumb.visible, title.text)
	fs.press_bar(other)
	TestFixtures.check(res, "the detail of an other-version row shows its note and no facts",
		title.text == SaveBar.OTHER_VERSION_TEXT and facts_shown(pane) == 0, title.text)
	fs.press_bar(good)
	TestFixtures.check(res, "the detail of a good row shows the guild and every fact",
		title.text == "First Guild" and facts_shown(pane) == SaveDetail.LINES.size(), "%d facts" % facts_shown(pane))
	TestFixtures.check(res, "a row with a shot file shows its stored thumbnail",
		thumb.visible and thumb.texture != null and thumb.texture.get_width() == 16 and thumb.texture.get_height() == 9)
	fs.press_bar(plain)
	TestFixtures.check(res, "a row without a shot file hides the thumbnail", not thumb.visible)
	fs.press_bar(good)
	var shown: Texture2D = thumb.texture
	fs.press_bar(bars["slot06"])
	TestFixtures.check(res, "a row whose shot does not decode leaves no picture of the row before",
		shown != null and thumb.texture != shown and not thumb.visible)
	var no_map: Dictionary = plain.meta.duplicate(true)
	no_map["camera"] = null
	pane.fill(no_map)
	TestFixtures.check(res, "a row with a null camera and no shot hides the thumbnail", not thumb.visible)
	await close_list(host, fs)


static func _shot_data(res: Dictionary) -> void:
	var png: Texture2D = SaveDetail.shot_texture({"png": shot_png()})
	TestFixtures.check(res, "shot_texture reads png bytes",
		png != null and png.get_width() == 16 and png.get_height() == 9)
	TestFixtures.check(res, "shot_texture returns null for data with no png bytes",
		SaveDetail.shot_texture({}) == null and SaveDetail.shot_texture({"png": "text"}) == null)


static func _row_counts(host: Node, res: Dictionary) -> void:
	var counts: Array[int] = []
	for filled: int in 5:
		fresh()
		write_manual(filled)
		var fs: FileSelect = await open_list(host, &"save", true)
		counts.append(fs.bars().size())
		await close_list(host, fs)
	TestFixtures.check(res, "save mode lists 5, 10, 15, 20 and 25 rows for 0 to 4 saved slots",
		counts == [5, 10, 15, 20, 25], str(counts))


static func _moved_row(host: Node, res: Dictionary) -> void:
	fresh()
	write_manual(4)
	var fs: FileSelect = await open_list(host, &"save", true)
	var got: Dictionary = collect(fs)
	fs.ask_delete("slot02")
	await answer(host, fs, true)
	var bars: Array[SaveBar] = fs.bars()
	TestFixtures.check(res, "deleting a slot moves the rows up and the list shrinks to 20 rows",
		bars.size() == 20 and bars[1].slot() == "slot03" and not SaveLayout.slots_on_disk().has("slot02"),
		"%d rows, second %s" % [bars.size(), bars[1].slot()])
	fs.press_bar(bars[1])
	await answer(host, fs, true)
	TestFixtures.check(res, "Overwrite on the moved row emits that row's own slot", got["save"] == ["slot03"],
		str(got["save"]))
	fs.press_bar(first_empty(fs))
	TestFixtures.check(res, "an empty row emits the first free slot, the one just freed, without a confirm",
		got["save"] == ["slot03", "slot02"] and not fs.confirm_dialog().is_open(), str(got["save"]))
	await close_list(host, fs)


static func _moved_actions(host: Node, res: Dictionary) -> void:
	fresh()
	write_manual(4)
	var fs: FileSelect = await open_list(host, &"load", true)
	var got: Dictionary = collect(fs)
	fs.ask_delete("slot02")
	var asked: Array[String] = fs.confirm_dialog().button_labels()
	await answer(host, fs, true)
	TestFixtures.check(res, "the Delete confirm has Keep it on the left and Delete on the right",
		asked == ["Keep it", "Delete"], str(asked))
	var moved: SaveBar = fs.bars()[1]
	var own: String = moved.slot()
	moved.load_button().pressed.emit()
	await answer(host, fs, true)
	moved.delete_button().pressed.emit()
	await answer(host, fs, true)
	var left: Array[String] = slots_of(SaveIndex.read_slots())
	TestFixtures.check(res, "Load and Delete of the moved row act on its own slot",
		own == "slot03" and got["load"] == ["slot03"] and left == ["slot01", "slot04"],
		"%s %s %s" % [own, got["load"], left])
	await close_list(host, fs)


static func _pick_rules(host: Node, res: Dictionary) -> void:
	fresh()
	fill_board()
	var fs: FileSelect = await open_list(host, &"save", false)
	var got: Dictionary = collect(fs)
	var bars: Dictionary = bars_by_slot(fs)
	var auto: SaveBar = bars[SaveLayout.AUTO]
	var used: SaveBar = bars["slot02"]
	fs.press_bar(auto)
	TestFixtures.check(res, "the auto row is shown but cannot be picked",
		auto.disabled and got["save"] == [] and not fs.confirm_dialog().is_open())
	fs.press_bar(used)
	fs.press_bar(first_empty(fs))
	TestFixtures.check(res, "outside a running game a pick emits at once and an empty row emits an empty id",
		got["save"] == ["slot02", ""] and not fs.confirm_dialog().is_open(), str(got["save"]))
	await close_list(host, fs)


static func _overwrite_confirm(host: Node, res: Dictionary) -> void:
	fresh()
	fill_board()
	var fs: FileSelect = await open_list(host, &"save", true)
	var window: SubWindow = fs.get_parent().get_parent() as SubWindow
	var got: Dictionary = collect(fs)
	var closes: Array[int] = [0]
	fs.closed.connect(func() -> void: closes[0] += 1)
	var target: SaveBar = bars_by_slot(fs)["slot02"]
	fs.press_bar(target)
	await TestFixtures.frames(host, 1)
	var dialog: ConfirmDialog = fs.confirm_dialog()
	var labels: Array[String] = dialog.button_labels()
	TestFixtures.check(res, "picking a used row in a running game asks Overwrite with Cancel on the left",
		dialog.is_open() and labels == ["Cancel", "Overwrite"] and dialog.title == FileSelect.OVERWRITE_TITLE
			and dialog.severity() == ConfirmDialog.Severity.ORANGE and dialog.confirm_kind == &"danger"
			and got["save"] == [], "%s %s" % [labels, dialog.title])
	var want: String = "Second Guild, " + SaveBar.when_text(2000)
	TestFixtures.check(res, "the Overwrite confirm names the guild and its save time", dialog.message == want,
		dialog.message)
	dialog.press_cancel()
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "Cancel on the Overwrite confirm emits nothing", got["save"] == [] and not dialog.is_open())
	fs.press_bar(target)
	await TestFixtures.frames(host, 1)
	TestFixtures.push_cancel(host)
	await TestFixtures.frames(host, 2)
	var first: bool = not dialog.is_open() and window.is_open() and got["save"] == []
	TestFixtures.push_cancel(host)
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "Esc closes the Overwrite confirm first and then the window",
		first and not window.is_open() and closes[0] == 1, "first %s" % first)
	window.queue_free()
	await TestFixtures.frames(host, 2)


static func _load_confirm(host: Node, res: Dictionary) -> void:
	fresh()
	fill_board()
	var fs: FileSelect = await open_list(host, &"load", true)
	var got: Dictionary = collect(fs)
	var good: SaveBar = bars_by_slot(fs)["slot01"]
	fs.press_bar(good)
	good.load_button().pressed.emit()
	await TestFixtures.frames(host, 1)
	var dialog: ConfirmDialog = fs.confirm_dialog()
	var labels: Array[String] = dialog.button_labels()
	TestFixtures.check(res, "Load in a running game asks first with Cancel on the left and a green Load",
		dialog.is_open() and labels == ["Cancel", "Load"] and dialog.title == FileSelect.LOAD_TITLE
			and dialog.message == FileSelect.LOAD_TEXT and dialog.severity() == ConfirmDialog.Severity.ORANGE
			and dialog.confirm_kind == &"go" and got["load"] == [], str(labels))
	dialog.press_cancel()
	await TestFixtures.frames(host, 1)
	TestFixtures.check(res, "Cancel on the Load confirm emits nothing", got["load"] == [] and not dialog.is_open())
	good.load_button().pressed.emit()
	await answer(host, fs, true)
	TestFixtures.check(res, "Load on the confirm emits the slot", got["load"] == ["slot01"], str(got["load"]))
	await close_list(host, fs)
	var plain: FileSelect = await open_list(host, &"load", false)
	var direct: Dictionary = collect(plain)
	var row: SaveBar = bars_by_slot(plain)["slot02"]
	row.load_button().pressed.emit()
	TestFixtures.check(res, "outside a running game Load emits at once",
		direct["load"] == ["slot02"] and not plain.confirm_dialog().is_open(), str(direct["load"]))
	await close_list(host, plain)


static func _full_list(host: Node, res: Dictionary) -> void:
	fresh()
	write_manual(SaveLayout.MANUAL_MAX)
	write_slot(SaveLayout.AUTO, meta_of("Iron Wolves", 1000, 7200, "Auto-save"))
	var fs: FileSelect = await open_list(host, &"load", false)
	var off: int = 0
	var tipped: int = 0
	for bar: SaveBar in fs.bars():
		off += 1 if bar.copy_button().disabled else 0
		tipped += 1 if bar.copy_button().tooltip_text == SaveBar.NO_SLOT_TIP else 0
	TestFixtures.check(res, "25 slots used: Copy disabled", off == 26 and tipped == 26 and fs.bars().size() == 26,
		"%d off, %d with the tooltip" % [off, tipped])
	var disk: int = SaveLayout.slots_on_disk().size()
	TestFixtures.check(res, "slot count on disk",
		disk == 26 and SaveIndex.read_slots().size() == disk
			and fs.count_text_shown() == FileSelect.count_text(SaveLayout.MANUAL_MAX), "%d slots" % disk)
	await close_list(host, fs)


static func _tab_flows(host: Node, res: Dictionary) -> void:
	fresh()
	fill_board()
	var tab: GameMenuTab = (load(TAB_SCENE) as PackedScene).instantiate() as GameMenuTab
	tab.save_enabled = true
	host.add_child(tab)
	await TestFixtures.frames(host, 2)
	var saves: Array[String] = []
	var loads: Array[String] = []
	tab.save_requested.connect(func(slot: String) -> void: saves.append(slot))
	tab.load_requested.connect(func(slot: String) -> void: loads.append(slot))
	tab.button(&"save").pressed.emit()
	await TestFixtures.frames(host, 3)
	var fs: FileSelect = tab.file_select()
	TestFixtures.check(res, "Save opens the file list in save mode over a running game",
		fs != null and fs.mode == &"save" and fs.in_game and tab.files_window().is_open())
	if fs == null:
		tab.queue_free()
		return
	var used: SaveBar = bars_by_slot(fs)["slot02"]
	fs.press_bar(used)
	await answer(host, fs, false)
	TestFixtures.check(res, "Cancel on the Overwrite confirm keeps the window open and requests nothing",
		saves.is_empty() and tab.files_window().is_open())
	fs.press_bar(used)
	await answer(host, fs, true)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "a confirmed Overwrite closes the window and requests that slot",
		saves == ["slot02"] and not tab.files_window().is_open(), str(saves))
	tab.button(&"save").pressed.emit()
	await TestFixtures.frames(host, 3)
	fs = tab.file_select()
	fs.press_bar(first_empty(fs))
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "an empty row requests the first free slot with no confirm",
		saves == ["slot02", "slot06"] and not tab.files_window().is_open(), str(saves))
	tab.button(&"load").pressed.emit()
	await TestFixtures.frames(host, 3)
	fs = tab.file_select()
	TestFixtures.check(res, "Load opens the file list in load mode over a running game",
		fs != null and fs.mode == &"load" and fs.in_game and tab.files_window().is_open())
	var good: SaveBar = bars_by_slot(fs)["slot01"]
	fs.press_bar(good)
	good.load_button().pressed.emit()
	await answer(host, fs, false)
	TestFixtures.check(res, "Cancel on the Load confirm requests nothing", loads.is_empty() and tab.files_window().is_open())
	good.load_button().pressed.emit()
	await answer(host, fs, true)
	await TestFixtures.frames(host, 3)
	TestFixtures.check(res, "a confirmed Load closes the window and requests that slot",
		loads == ["slot01"] and not tab.files_window().is_open(), str(loads))
	var before: String = GameMenuTab.last_save_text()
	write_slot("slot07", meta_of("Newest Guild", 7000, 0, "Quick save"))
	tab.refresh()
	var after: String = GameMenuTab.last_save_text()
	TestFixtures.check(res, "the last-save line follows a newer manifest on disk",
		after != before and after.contains("Quick save") and tab.last_save_label().text == after,
		"%s | %s" % [before, after])
	tab.queue_free()
	await TestFixtures.frames(host, 2)


static func _tab_file_signals(host: Node, res: Dictionary) -> void:
	fresh()
	var tab: GameMenuTab = (load(TAB_SCENE) as PackedScene).instantiate() as GameMenuTab
	tab.save_enabled = true
	host.add_child(tab)
	await TestFixtures.frames(host, 2)
	var counts: Dictionary = {"opened": 0, "closed": 0}
	tab.files_opened.connect(func() -> void: counts.opened += 1)
	tab.files_closed.connect(func() -> void: counts.closed += 1)
	tab.open_files(&"load")
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "open_files emits files_opened once and files_closed not at all",
		counts.opened == 1 and counts.closed == 0, str(counts))
	tab.files_window().close()
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "closing the file window emits files_closed once",
		counts.opened == 1 and counts.closed == 1, str(counts))
	tab.open_files(&"save")
	await TestFixtures.frames(host, 2)
	host.remove_child(tab)
	TestFixtures.check(res, "a tab leaving the tree with its window open emits files_closed",
		counts.opened == 2 and counts.closed == 2, str(counts))
	tab.free()
