extends Node

#Writes the campaign to slot folders and reads it back. An auto-save packs the files its trigger names in one frame
#at a safe point and one worker task writes them, then the manifest, then sweeps the slot. Day start, close, quit
#and a manual save pack every file.

signal saved(slot: String, kind: StringName)
signal failed(slot: String, reason: String)

enum State { IDLE, WANTED, PACKING, WRITING }

const AUTO_SLOT := SaveLayout.AUTO
const MERCS := &"merc_"
const SHOT := &"shot"
const TRIGGERS: Dictionary = {
	&"roster": [&"guild", &"world", &"finance", &"mercday", &"inbox", MERCS],
	&"dispatch": [&"guild", &"world", &"contracts", &"finance", MERCS],
	&"settle": [&"guild", &"world", &"contracts", &"history", &"finance", &"inbox", MERCS],
	&"loan": [&"guild", &"finance", &"inbox"],
	&"purchase": [&"guild", &"finance", &"mercday"],
	&"build": [&"guild", &"finance"],
	&"plan": [&"guild", &"finance", &"mercday"],
	&"onboarding": [&"onboarding", &"guild", &"options", &"progress"],
}

var enabled: bool = false
#What a window close runs once the last write ends.
var quit_call: Callable = Callable()

var _state: State = State.IDLE
var _marked: Dictionary = {}
var _full: bool = false
var _again: bool = false
var _holders: Dictionary = {}
var _waiters: Array[Callable] = []
var _closing: bool = false
var _task: int = -1
var _job: Dictionary = {}
#Generation of the auto manifest this campaign committed or loaded last; -1 when a pass must pack every file.
var _base_gen: int = -1
var _last_unix: int = 0
var _shot: Dictionary = {}
var _shot_day: int = -1
var _read: Dictionary = {}
#True when the last load_steps run restored its slot.
var load_ok: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	quit_call = get_tree().quit
	SaveParts.ensure()
	GameState.roster_changed.connect(mark.bind(&"roster"))
	GameState.dispatched.connect(func(_run: ActiveRun) -> void: mark(&"dispatch"))
	GameState.results_recorded.connect(func(_id: int) -> void: mark(&"settle"))
	FinanceManager.loans_changed.connect(mark.bind(&"loan"))
	BazaarManager.order_placed.connect(func(_order: OrderData) -> void: mark(&"purchase"))
	BazaarManager.order_arrived.connect(func(_order: OrderData) -> void: mark(&"purchase"))
	GuildBuild.changed_hooks.append(mark.bind(&"build"))
	GuildHallState.changed_hooks.append(mark.bind(&"build"))
	SubscriptionManager.changed.connect(mark.bind(&"plan"))
	GameState.clock.day_changed.connect(func(_day: int) -> void: mark())
	GameState.game_started.connect(_on_game_started)
	enabled = false


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	if _closing or not enabled or not GameState.started:
		quit_call.call()
		return
	_closing = true
	mark()
	finish_then(quit_call)


func _process(_delta: float) -> void:
	if _state == State.WRITING:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_end_write()
	if not safe():
		return
	_drop_if_disabled()
	if _state == State.WANTED and (_holders.is_empty() or not _waiters.is_empty()):
		_start_write(pack_job(AUTO_SLOT, &"auto", false))
	elif _state == State.IDLE and not _waiters.is_empty():
		var calls: Array[Callable] = _waiters.duplicate()
		_waiters.clear()
		for done: Callable in calls:
			done.call()


#Requests an auto-save of the files of one trigger; &"" asks for every file.
func mark(part: StringName = &"") -> void:
	if not enabled:
		return
	if part == &"":
		_full = true
	elif TRIGGERS.has(part):
		for file: StringName in TRIGGERS[part]:
			_marked[file] = true
	else:
		push_warning("SaveGame: no trigger named %s, every file is packed" % part)
		_full = true
	if _state == State.IDLE:
		_state = State.WANTED
	elif _state != State.WANTED:
		_again = true


func save_manual(slot: String = "") -> String:
	if slot == "":
		slot = SaveLayout.free_slot()
	if slot == "" or slot == AUTO_SLOT:
		return ""
	if not flush():
		failed.emit(slot, "the campaign is busy")
		return ""
	if _shot.is_empty():
		capture_shot()
	var job: Dictionary = pack_job(slot, &"manual", true)
	_state = State.IDLE
	_commit(job)
	if job.has("error"):
		_drop_empty_slot(slot)
		failed.emit(slot, job["error"])
		return ""
	saved.emit(slot, &"manual")
	return slot


func load_slot(slot: String) -> bool:
	LoadPace.new().run_inline(load_steps(slot))
	return load_ok


#load_slot as steps: the slot read (skipped when read_slot already read this slot), then GameState.restore_steps.
#load_ok holds the result once the last step returns. Driven, the clock is held and auto-save is off throughout.
func load_steps(slot: String) -> Array[LoadStep]:
	var job: Dictionary = {"slot": slot, "fresh": false}
	var steps: Array[LoadStep] = [LoadStep.of(GameState.ROW_RESTORE, _load_begin.bind(job))]
	steps.append_array(_read_steps(job))
	steps.append(LoadStep.of(GameState.ROW_RESTORE, _load_check.bind(job)))
	steps.append_array(GameState.restore_steps(job))
	steps.append(LoadStep.of(GameState.ROW_RESTORE, _load_end.bind(job)))
	return steps


func _load_begin(pace: LoadPace, job: Dictionary) -> void:
	load_ok = false
	await GameState.wait_clock_idle(pace)
	flush()
	if pace.driven:
		job["autosave"] = enabled
		enabled = false
		GameState.hold_time(self)


func _load_check(_pace: LoadPace, job: Dictionary) -> void:
	var read: Dictionary = job["read"]
	_read = {}
	if read["reason"] != "":
		job["failed"] = true
		if job.has("autosave"):
			enabled = bool(job["autosave"])
		failed.emit(job["slot"], read["reason"])
		return
	job["parts"] = read["parts"]
	job["gen"] = read["gen"]
	job["strict"] = GameState.strict_restore
	GameState.strict_restore = true


func _load_end(pace: LoadPace, job: Dictionary) -> void:
	if job.has("strict"):
		GameState.strict_restore = bool(job["strict"])
		if not GameState.restored:
			failed.emit(job["slot"], "the save did not restore")
		else:
			_base_gen = int(job["gen"]) if job["slot"] == AUTO_SLOT else -1
			load_ok = true
	if pace.driven:
		GameState.release_time(self)


#Reads the newest generation of a slot whose files all check, else the one before it, and keeps the result for the
#load_slot call of the same slot. Returns {slot, gen, parts: {file: Dictionary}, reason} with reason "" on success.
func read_slot(slot: String) -> Dictionary:
	LoadPace.new().run_inline(_read_steps({"slot": slot, "fresh": true}))
	return _read


#read_slot as steps that keep their result for load_slot; a slot read_slot already read is not read again.
func read_steps(slot: String) -> Array[LoadStep]:
	return _read_steps({"slot": slot, "fresh": false})


#Reads job["slot"] into _read and job["read"]; job["fresh"] false takes a read of the same slot already kept.
func _read_steps(job: Dictionary) -> Array[LoadStep]:
	return [
		LoadStep.of(GameState.ROW_RESTORE, _read_refs.bind(job)),
		LoadStep.of(GameState.ROW_RESTORE, _read_files.bind(job)),
	]


func _read_refs(_pace: LoadPace, job: Dictionary) -> void:
	job["kept"] = not job["fresh"] and _read.get("slot", "") == job["slot"]
	if job["kept"]:
		job["read"] = _read
	else:
		SaveRefs.rebuild()


func _read_files(pace: LoadPace, job: Dictionary) -> void:
	if job["kept"]:
		return
	var slot: String = job["slot"]
	var out: Dictionary = {"slot": slot, "gen": -1, "parts": {}, "reason": "no save in this slot"}
	if not DirAccess.dir_exists_absolute(SaveLayout.slot_dir(slot)):
		_read = out
		job["read"] = out
		return
	for gen: int in SaveLayout.manifests(slot):
		var path: String = SaveLayout.manifest_path(slot, gen)
		if SaveCodec.stored_version(path) > SaveCodec.VERSION:
			out["reason"] = "the save is from a newer version"
			break
		var manifest: Dictionary = SaveCodec.read(path)
		var whole: bool = _files_match(slot, manifest)
		if pace.due():
			await pace.frame()
		if not whole:
			out["reason"] = "the save is damaged"
			continue
		var parts: Dictionary = _read_parts(slot, manifest)
		if parts.is_empty():
			out["reason"] = "the save is damaged"
			continue
		out = {"slot": slot, "gen": gen, "parts": parts, "reason": ""}
		break
	_read = out
	job["read"] = out


func is_idle() -> bool:
	return _state == State.IDLE


#The moment a pass may pack: no clock step settling, no sliced work armed.
func safe() -> bool:
	var clock: ClockRunner = GameState.clock
	return (clock == null or not clock.busy) and not GameState.clock_moving() and not FrameSlicer.is_armed()


func flush() -> bool:
	if not safe():
		return false
	_drop_if_disabled()
	while _state != State.IDLE:
		if _state == State.WRITING:
			_end_write()
		else:
			_start_write(pack_job(AUTO_SLOT, &"auto", false))
	return true


func finish_then(done: Callable) -> void:
	_waiters.append(done)


#A campaign that left or never restored writes nothing: a pass still waiting to pack is dropped.
func _drop_if_disabled() -> void:
	if enabled or _state != State.WANTED:
		return
	_state = State.IDLE
	_marked.clear()
	_full = false


func hold(holder: Object) -> void:
	_holders[holder.get_instance_id()] = true


func release(holder: Object) -> void:
	_holders.erase(holder.get_instance_id())


func capture_shot() -> void:
	_shot = SaveShot.capture(get_viewport())


#Packs one pass in this frame: the marked files, or every file when full is asked, when no valid base manifest
#exists or for any slot but auto. Returns the job the commit steps write: {slot, gen, kind, files, parts, manifest}.
func pack_job(slot: String, kind: StringName, full: bool) -> Dictionary:
	_state = State.PACKING
	SaveRefs.rebuild()
	var ctx := SaveContext.new()
	for merc: MercenaryData in MercParts.all_mercs():
		ctx.mercs_by_uid[merc.merc_uid] = merc
	var base: Dictionary = {}
	if slot == AUTO_SLOT and _base_gen >= 0:
		base = _valid_manifest(slot, _base_gen)
	var base_files: Dictionary = base.get("files", {})
	var marked: Dictionary = {}
	if slot == AUTO_SLOT:
		full = full or _full
		marked = _marked
		_marked = {}
		_full = false
	full = full or base.is_empty()
	var picked: Array[StringName] = []
	for file: StringName in SaveParts.files():
		var is_merc: bool = String(file).begins_with(MERCS)
		if full or not base_files.has(file) or marked.has(file) or (is_merc and marked.has(MERCS)):
			picked.append(file)
	var files: Dictionary = {} if full else base_files.duplicate(true)
	_last_unix = maxi(_last_unix, int(Time.get_unix_time_from_system()))
	DirAccess.make_dir_recursive_absolute(SaveLayout.slot_dir(slot))
	var gens: PackedInt32Array = SaveLayout.manifests(slot)
	var gen: int = (gens[0] if not gens.is_empty() else 0) + 1
	var parts: Array = []
	for file: StringName in picked:
		parts.append([file, SaveCodec.pack(SaveParts.write_file(file, ctx))])
	var shot: Dictionary = _take_shot(kind)
	if not shot.is_empty():
		parts.append([SHOT, SaveCodec.pack(shot)])
	elif full and base_files.has(SHOT):
		files[SHOT] = base_files[SHOT]
	for part: Array in parts:
		files[part[0]] = {"gen": gen, "sha": "", "bytes": (part[1] as PackedByteArray).size()}
	var meta: Dictionary = CampaignParts.meta_row()
	meta["kind"] = kind
	meta["created_unix"] = _last_unix
	var manifest: Dictionary = {"version": SaveCodec.VERSION, "generation": gen, "minute": CampaignClock.now(),
		"files": files, "meta": meta}
	var paths: PackedStringArray = PackedStringArray()
	for part: Array in parts:
		paths.append(SaveLayout.part_path(slot, part[0], gen))
	return {"slot": slot, "gen": gen, "kind": kind, "full": full, "picked": picked, "parts": parts, "paths": paths,
		"manifest": manifest, "manifest_path": SaveLayout.manifest_path(slot, gen)}


#Commit step one: every packed part file of the job; false and an error line when one fails.
static func commit_parts(job: Dictionary) -> bool:
	var files: Dictionary = job["manifest"]["files"]
	var parts: Array = job["parts"]
	for i: int in parts.size():
		var sha: String = SaveCodec.store(job["paths"][i], parts[i][1])
		if sha == "":
			job["error"] = "could not write %s" % parts[i][0]
			return false
		files[parts[i][0]]["sha"] = sha
	return true


#Commit step two: the manifest, written whole after every part file.
static func commit_manifest(job: Dictionary) -> bool:
	if SaveCodec.write(job["manifest_path"], job["manifest"]) == "":
		job["error"] = "could not write the manifest"
		return false
	return true


static func _commit(job: Dictionary) -> void:
	if commit_parts(job) and commit_manifest(job):
		SaveLayout.sweep(job["slot"])


func _start_write(job: Dictionary) -> void:
	_job = job
	_state = State.WRITING
	_task = WorkerThreadPool.add_task(_commit.bind(job), false, "save")


func _end_write() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var job: Dictionary = _job
	_job = {}
	_state = State.WANTED if _again else State.IDLE
	_again = false
	if job.has("error"):
		if job["full"]:
			_full = true
		for file: StringName in job["picked"]:
			_marked[file] = true
		failed.emit(job["slot"], job["error"])
		return
	_base_gen = job["gen"]
	saved.emit(job["slot"], job["kind"])


#A manual save takes the kept picture or a fresh one; an auto-save takes one on the first pass of each day.
func _take_shot(kind: StringName) -> Dictionary:
	if kind == &"manual":
		var shot: Dictionary = _shot
		_shot = {}
		return shot
	if GameState.day() == _shot_day:
		return {}
	_shot_day = GameState.day()
	return SaveShot.capture(get_viewport())


#The manifest of one generation when it reads and every file it names is on disk with its sha, else {}.
func _valid_manifest(slot: String, gen: int) -> Dictionary:
	var manifest: Dictionary = SaveCodec.read(SaveLayout.manifest_path(slot, gen))
	return manifest if _files_match(slot, manifest) else {}


func _files_match(slot: String, manifest: Dictionary) -> bool:
	if manifest.is_empty():
		return false
	var files: Dictionary = manifest.get("files", {})
	for file: Variant in files:
		var path: String = SaveLayout.part_path(slot, StringName(str(file)), int(files[file].get("gen", -1)))
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != str(files[file].get("sha", "")):
			return false
	return true


#Removes a slot folder that a failed write made and that holds no commit.
func _drop_empty_slot(slot: String) -> void:
	if not SaveLayout.manifests(slot).is_empty():
		return
	var dir: String = SaveLayout.slot_dir(slot)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		DirAccess.remove_absolute(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


func _read_parts(slot: String, manifest: Dictionary) -> Dictionary:
	var parts: Dictionary = {}
	var files: Dictionary = manifest.get("files", {})
	for file: Variant in files:
		if StringName(str(file)) == SHOT:
			continue
		var data: Dictionary = SaveCodec.read(SaveLayout.part_path(slot, StringName(str(file)),
			int(files[file].get("gen", -1))))
		if data.is_empty():
			return {}
		parts[StringName(str(file))] = data
	return parts


func _on_game_started() -> void:
	if _state == State.WRITING:
		_end_write()
	_marked.clear()
	_full = false
	_again = false
	_base_gen = -1
	_shot_day = -1
	_state = State.IDLE
