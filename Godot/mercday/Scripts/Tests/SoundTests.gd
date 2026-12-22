class_name SoundTests

#The sound layer: the bus layout, the cue libraries, the AudioManager pool, frame queue and fades, plus the play log
#and campaign helpers the other sound suites share. Run with the sound-tests harness flag.

const SFX_RATE: int = 44100
const UI_BUS: String = "UI"
const EVENT_BUS: String = "Sound Effects"
const LIBRARY_DIR: String = "res://Resources/Audio/Libraries/"
const STREAM_TOTAL: int = 95
#Library name to the number of wav files the inventory gives it.
const LIBRARY_COUNTS: Dictionary = {
	"click": 6, "big_button_click": 5, "upgrade_click": 2, "slider": 1, "summon_window": 2,
	"dismiss_window": 1, "equip": 4, "unequip": 5, "hover": 4, "captured": 2, "contract_failure": 1,
	"contract_success": 1, "dead": 2, "dispatch_foot": 3, "graph_draw": 6, "alert_bad": 1,
	"message_basic": 1, "alert_neutral": 1, "alert_positive": 1, "money": 12, "new_contract": 2,
	"permit": 1, "reject": 3, "hover_disabled": 1, "click_disabled": 1,
	"dispatch_caravan": 5, "dispatch_train": 4, "dispatch_airship": 6, "dispatch_teleport": 3,
	"mercdave_click": 3, "mercdave_hover": 4, "mercdave_text": 1,
}


#Every AudioManager play heard since the last clear(), with the volume each one played at.
class PlayLog extends RefCounted:
	var streams: Array[AudioStream] = []
	var buses: Array[String] = []
	var pitches: Array[float] = []
	var volumes: Array[float] = []

	func record(stream: AudioStream, bus: String, pitch: float) -> void:
		streams.append(stream)
		buses.append(bus)
		pitches.append(pitch)
		volumes.append(float(AudioManager.last.get("volume_db", 0.0)))

	func clear() -> void:
		streams.clear()
		buses.clear()
		pitches.clear()
		volumes.clear()

	func size() -> int:
		return streams.size()

	func hits(library: SoundLibrary) -> int:
		var out: int = 0
		for stream: AudioStream in streams:
			if library != null and library.sounds.has(stream):
				out += 1
		return out

	#The volume of the first play drawn from library, or -INF when none was heard.
	func volume_of(library: SoundLibrary) -> float:
		for i: int in streams.size():
			if library != null and library.sounds.has(streams[i]):
				return volumes[i]
		return -INF

	#Plays heard from library on bus.
	func hits_on(library: SoundLibrary, bus: String) -> int:
		var out: int = 0
		for i: int in streams.size():
			if library != null and library.sounds.has(streams[i]) and buses[i] == bus:
				out += 1
		return out

	#The pitches heard from library, in play order.
	func pitches_of(library: SoundLibrary) -> Array[float]:
		var out: Array[float] = []
		for i: int in streams.size():
			if library != null and library.sounds.has(streams[i]):
				out.append(pitches[i])
		return out

	#Exactly one play was heard, drawn from library, on bus.
	func only(library: SoundLibrary, bus: String) -> bool:
		return streams.size() == 1 and hits(library) == 1 and buses[0] == bus

	func pitch_is(want: float) -> bool:
		return not pitches.is_empty() and is_equal_approx(pitches[pitches.size() - 1], want)

	func text() -> String:
		var parts: PackedStringArray = PackedStringArray()
		for i: int in streams.size():
			parts.append("%s on %s at %.3f" % [streams[i].resource_path.get_file(), buses[i], pitches[i]])
		return "nothing" if parts.is_empty() else ", ".join(parts)


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var heard := PlayLog.new()
	AudioManager.played.connect(heard.record)
	_fresh()
	await _drain(host, heard)
	_case_buses(res, host, heard)
	_case_config(res, host, heard)
	_case_sample_rate(res, host, heard)
	_case_manager(res, host, heard)
	await _case_queue(res, host, heard)
	await _case_volume_queue(res, host, heard)
	await _case_dispatch_fade(res, host, heard)
	AudioManager.stop_all()
	AudioManager.played.disconnect(heard.record)
	return TestFixtures.summarize(res, "SOUND")


#A paused new campaign, so no clock tick moves money or posts contracts while a case listens.
static func _fresh() -> void:
	seed(7)
	GameState.set_speed(ClockRunner.Speed.PAUSE)
	GameState.start_new_game()
	SubscriptionManager.max_out()


#Closes every frame and starts a fresh campaign with nothing heard.
static func _reset(host: Node, heard: PlayLog) -> void:
	GuiFrameStack.clear()
	_fresh()
	await _drain(host, heard)


#Lets every queued cue flush, then forgets what was heard.
#A money fly left counters ticking with a note sound per step; they land in silence before each case listens.
static func _drain(host: Node, heard: PlayLog) -> void:
	for node: Node in host.get_tree().root.find_children("*", "HBoxContainer", true, false):
		if node is MoneyMenu:
			(node as MoneyMenu).finish_ticks()
	await TestFixtures.frames(host, 2)
	heard.clear()


static func _name_of(library: SoundLibrary) -> String:
	if library == null:
		return "null"
	for key: String in LIBRARY_COUNTS:
		if UiSfx.config.get(key) == library:
			return key
	return library.resource_path.get_file()


static func _player_text(player: AudioStreamPlayer) -> String:
	if player == null:
		return "no player"
	return "bus %s, pitch %.3f, playing %s" % [player.bus, player.pitch_scale, player.playing]


static func _send_of(index: int) -> String:
	return String(AudioServer.get_bus_send(index)) if index >= 0 else "missing"


#The travel keys that own a dispatch library, each to its config slot.
static func _own_dispatch(cfg: SfxConfig) -> Dictionary:
	return {"caravan": cfg.dispatch_caravan, "train": cfg.dispatch_train, "airship": cfg.dispatch_airship,
		"teleport": cfg.dispatch_teleport}


static func _case_buses(res: Dictionary, _host: Node, _heard: PlayLog) -> void:
	var sfx: int = AudioServer.get_bus_index(EVENT_BUS)
	var ui: int = AudioServer.get_bus_index(UI_BUS)
	var music: int = AudioServer.get_bus_index("Music")
	TestFixtures.check(res, "the Sound Effects, UI and Music buses exist", sfx > 0 and ui > 0 and music > 0,
		"Sound Effects %d, UI %d, Music %d of %d buses" % [sfx, ui, music, AudioServer.bus_count])
	TestFixtures.check(res, "UI sends to Sound Effects and Sound Effects sends to Master",
		_send_of(ui) == EVENT_BUS and _send_of(sfx) == "Master",
		"UI to %s, Sound Effects to %s" % [_send_of(ui), _send_of(sfx)])
	var real_ux: Variant = GameSettings.value(&"ux")
	GameSettings.set_value(&"ux", 1.0, false)
	var ui_db: float = AudioServer.get_bus_volume_db(ui) if ui >= 0 else 0.0
	GameSettings.set_value(&"ux", real_ux, false)
	TestFixtures.check(res, "the UI bus sits 6 dB under the event bus", is_equal_approx(ui_db, -6.0),
		"UI %.2f dB" % ui_db)
	TestFixtures.check(res, "bus_or_master keeps a real bus and sends a missing one to Master",
		AudioManager.bus_or_master("Nope") == "Master" and AudioManager.bus_or_master(UI_BUS) == UI_BUS
		and AudioManager.bus_or_master(EVENT_BUS) == EVENT_BUS and AudioManager.DEFAULT_BUS == EVENT_BUS,
		"Nope to %s, default %s" % [AudioManager.bus_or_master("Nope"), AudioManager.DEFAULT_BUS])


static func _case_sample_rate(res: Dictionary, _host: Node, _heard: PlayLog) -> void:
	var paths: Array[String] = TestFixtures.files_under("res://Sound/SFX", "wav")
	var unloaded: Array[String] = []
	var off: Array[String] = []
	for path: String in paths:
		var wav: AudioStreamWAV = load(path) as AudioStreamWAV
		if wav == null:
			unloaded.append(path)
		elif wav.mix_rate != SFX_RATE:
			off.append("%s %d" % [path.trim_prefix("res://Sound/SFX/"), wav.mix_rate])
	TestFixtures.check(res, "every SFX wav loads as AudioStreamWAV", not paths.is_empty() and unloaded.is_empty(),
		"%d files, unloaded %s" % [paths.size(), str(unloaded)])
	TestFixtures.check(res, "every SFX wav is 44.1 kHz", off.is_empty(), TestFixtures.detail(off, paths.size(), "wavs"))
	var cfg: SfxConfig = UiSfx.config
	if cfg == null:
		return
	var slow: Array[String] = []
	var checked: int = 0
	for prop: Dictionary in cfg.get_property_list():
		var key: String = prop["name"]
		var value: Variant = cfg.get(key)
		if typeof(value) != TYPE_OBJECT or not (value is SoundLibrary):
			continue
		var library: SoundLibrary = value
		for stream: AudioStream in library.sounds:
			var wav: AudioStreamWAV = stream as AudioStreamWAV
			checked += 1
			if wav == null or wav.mix_rate != SFX_RATE:
				slow.append("%s %s" % [key, stream.resource_path.get_file() if stream != null else "null"])
	TestFixtures.check(res, "every config library stream is a 44.1 kHz AudioStreamWAV", checked > 0 and slow.is_empty(),
		TestFixtures.detail(slow, checked, "streams"))


static func _case_config(res: Dictionary, _host: Node, _heard: PlayLog) -> void:
	var loaded: Resource = load(UiSfx.CONFIG_PATH)
	var cfg: SfxConfig = loaded as SfxConfig
	TestFixtures.check(res, "the saved config loads as the one SfxConfig UiSfx and GameSfx share",
		cfg != null and UiSfx.config == cfg and GameSfx.config == cfg, "loaded %s" % str(loaded))
	if cfg == null:
		return
	TestFixtures.check(res, "interface cues use the UI bus and event cues the Sound Effects bus",
		cfg.ui_bus == &"UI" and cfg.event_bus == &"Sound Effects",
		"ui %s, event %s" % [cfg.ui_bus, cfg.event_bus])
	var bad: Array[String] = []
	var total: int = 0
	var files: Dictionary = {}
	for key: String in LIBRARY_COUNTS:
		var library: SoundLibrary = cfg.get(key) as SoundLibrary
		var want: int = int(LIBRARY_COUNTS[key])
		if library == null:
			bad.append("%s unset" % key)
			continue
		if library != load(LIBRARY_DIR + key + ".tres"):
			bad.append("%s is not its library file" % key)
		if library.sounds.size() != want:
			bad.append("%s holds %d of %d" % [key, library.sounds.size(), want])
		for stream: AudioStream in library.sounds:
			if stream == null:
				bad.append("%s holds a null stream" % key)
				continue
			total += 1
			files[stream.resource_path] = true
	TestFixtures.check(res, "the 32 libraries are set with their inventory stream counts", bad.is_empty(),
		TestFixtures.detail(bad, LIBRARY_COUNTS.size(), "libraries"))
	TestFixtures.check(res, "the libraries hold %d streams and use each wav file once" % STREAM_TOTAL,
		total == STREAM_TOTAL and files.size() == STREAM_TOTAL,
		"%d streams from %d distinct files" % [total, files.size()])
	var foot: SoundLibrary = cfg.dispatch_foot
	TestFixtures.check(res, "dispatch_library maps foot to dispatch_foot",
		foot != null and cfg.dispatch_library("foot") == foot, _name_of(cfg.dispatch_library("foot")))
	var own: Dictionary = _own_dispatch(cfg)
	var wrong: Array[String] = []
	for key: String in own:
		var library: SoundLibrary = own[key] as SoundLibrary
		if library == null or library == foot or cfg.dispatch_library(key) != library:
			wrong.append("'%s' to %s" % [key, _name_of(cfg.dispatch_library(key))])
	TestFixtures.check(res, "dispatch_library maps caravan, train, airship and teleport to their own libraries",
		wrong.is_empty(), TestFixtures.detail(wrong, own.size(), "keys"))
	var strays: Array[String] = []
	for key: String in ["horse", "", "nonsense"]:
		if cfg.dispatch_library(key) != foot:
			strays.append("'%s' to %s" % [key, _name_of(cfg.dispatch_library(key))])
	TestFixtures.check(res, "a travel key with no library of its own falls back to dispatch_foot",
		strays.is_empty(), TestFixtures.detail(strays, 3, "keys"))
	var silent: Array[String] = []
	for mode: Dictionary in GuiTypes.TRAVEL_MODES:
		var library: SoundLibrary = cfg.dispatch_library(String(mode["key"]))
		if library == null or library.is_empty():
			silent.append(String(mode["key"]))
	TestFixtures.check(res, "every travel mode resolves to a dispatch library with sounds", silent.is_empty(),
		TestFixtures.detail(silent, GuiTypes.TRAVEL_MODES.size(), "modes"))


static func _case_manager(res: Dictionary, _host: Node, heard: PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var stream: AudioStream = cfg.click.sounds[0]
	AudioManager.stop_all()
	heard.clear()
	var count: int = AudioManager.play_count
	var player: AudioStreamPlayer = AudioManager.play(stream, UI_BUS, 1.1)
	var started: bool = player != null and player.playing
	TestFixtures.check(res, "play hands back a pool player set to the stream, bus and pitch",
		player != null and player.get_parent() == AudioManager and player.stream == stream
		and player.bus == &"UI" and is_equal_approx(player.pitch_scale, 1.1), _player_text(player))
	TestFixtures.check(res, "the player play hands back is playing", started, _player_text(player))
	TestFixtures.check(res, "play records last, counts the play and emits played once",
		AudioManager.last.get("stream") == stream and AudioManager.last.get("bus") == UI_BUS
		and is_equal_approx(float(AudioManager.last.get("pitch", 0.0)), 1.1)
		and AudioManager.play_count == count + 1 and heard.only(cfg.click, UI_BUS), heard.text())
	var lost: AudioStreamPlayer = AudioManager.play(stream, "Nope")
	TestFixtures.check(res, "a play on a missing bus lands on Master",
		lost != null and lost.bus == &"Master" and AudioManager.last.get("bus") == "Master", _player_text(lost))
	heard.clear()
	count = AudioManager.play_count
	var empty := SoundLibrary.new()
	var nothing: bool = AudioManager.play(null) == null and AudioManager.play_library(empty) == null \
		and AudioManager.play_library(null) == null
	AudioManager.queue(empty)
	AudioManager.queue(null)
	TestFixtures.check(res, "a null stream or an empty library plays and queues nothing",
		nothing and heard.size() == 0 and AudioManager.play_count == count and AudioManager.pending_count() == 0,
		"%s, pending %d" % [heard.text(), AudioManager.pending_count()])
	AudioManager.stop_all()
	var first: AudioStreamPlayer = AudioManager.play(stream)
	var kids: int = AudioManager.get_child_count()
	first.stop()
	var again: AudioStreamPlayer = AudioManager.play(stream)
	TestFixtures.check(res, "a stopped player is reused before the pool grows",
		again == first and AudioManager.get_child_count() == kids,
		"same %s, children %d then %d" % [again == first, kids, AudioManager.get_child_count()])
	heard.clear()
	var burst: int = AudioManager.MAX_PLAYERS + 6
	for _i: int in burst:
		AudioManager.play(stream)
	TestFixtures.check(res, "a burst of plays never grows the pool past MAX_PLAYERS",
		AudioManager.get_child_count() <= AudioManager.MAX_PLAYERS and heard.size() == burst,
		"%d children after %d of %d plays" % [AudioManager.get_child_count(), heard.size(), burst])
	AudioManager.stop_all()
	var busy: int = 0
	for child: Node in AudioManager.get_children():
		var each: AudioStreamPlayer = child as AudioStreamPlayer
		if each != null and each.playing:
			busy += 1
	TestFixtures.check(res, "stop_all silences every pool player", busy == 0, "%d still playing" % busy)
	heard.clear()


static func _case_queue(res: Dictionary, host: Node, heard: PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	heard.clear()
	AudioManager.queue(cfg.money, UI_BUS, 0.9)
	AudioManager.queue(cfg.money, UI_BUS, 1.1)
	AudioManager.queue(cfg.money, EVENT_BUS, 1.2)
	var waiting: int = AudioManager.pending_count()
	AudioManager.flush()
	TestFixtures.check(res, "three requests for one library in a frame wait as one and flush as one play",
		waiting == 1 and heard.size() == 1 and heard.hits(cfg.money) == 1 and AudioManager.pending_count() == 0,
		"pending %d, heard %s" % [waiting, heard.text()])
	TestFixtures.check(res, "the latest request's bus and pitch win",
		heard.size() == 1 and heard.buses[0] == EVENT_BUS and heard.pitch_is(1.2), heard.text())
	heard.clear()
	AudioManager.queue(cfg.money)
	AudioManager.queue(cfg.permit)
	AudioManager.queue(cfg.money)
	waiting = AudioManager.pending_count()
	await host.get_tree().process_frame
	TestFixtures.check(res, "two libraries wait as two and the deferred flush plays both by the next frame",
		waiting == 2 and heard.size() == 2 and heard.hits(cfg.money) == 1 and heard.hits(cfg.permit) == 1
		and AudioManager.pending_count() == 0, "pending %d, heard %s" % [waiting, heard.text()])
	TestFixtures.check(res, "a queue with no bus plays on Sound Effects", heard.buses.count(EVENT_BUS) == 2,
		heard.text())
	heard.clear()
	AudioManager.queue(cfg.money)
	await host.get_tree().process_frame
	AudioManager.queue(cfg.money)
	await host.get_tree().process_frame
	TestFixtures.check(res, "one library queued on two frames plays twice",
		heard.size() == 2 and heard.hits(cfg.money) == 2, heard.text())
	heard.clear()
	AudioManager.queue(cfg.money)
	AudioManager.stop_all()
	await host.get_tree().process_frame
	TestFixtures.check(res, "stop_all drops the waiting queue",
		heard.size() == 0 and AudioManager.pending_count() == 0, heard.text())


#The volume rides through play, play_library and the frame queue; unqueue drops a cue still waiting.
static func _case_volume_queue(res: Dictionary, host: Node, heard: PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var stream: AudioStream = cfg.click.sounds[0]
	await _drain(host, heard)
	AudioManager.stop_all()
	var player: AudioStreamPlayer = AudioManager.play(stream, UI_BUS, 1.0, -6.0)
	TestFixtures.check(res, "play sets the player volume and records it in last and the callback",
		player != null and is_equal_approx(player.volume_db, -6.0)
			and is_equal_approx(float(AudioManager.last.get("volume_db", 0.0)), -6.0)
			and heard.size() == 1 and is_equal_approx(heard.volumes[0], -6.0),
		"%s; volumes %s" % [_player_text(player), str(heard.volumes)])
	if player != null:
		player.stop()
	var again: AudioStreamPlayer = AudioManager.play(stream, UI_BUS)
	TestFixtures.check(res, "the next play on the same pool player is back at full volume",
		again != null and again == player and is_equal_approx(again.volume_db, 0.0)
			and is_equal_approx(float(AudioManager.last.get("volume_db", 0.0)), 0.0),
		"%s; last %.1f dB" % [_player_text(again), float(AudioManager.last.get("volume_db", 0.0))])
	heard.clear()
	AudioManager.play_library(cfg.click, UI_BUS, 1.0, -4.0)
	TestFixtures.check(res, "play_library passes the volume through",
		heard.only(cfg.click, UI_BUS) and is_equal_approx(heard.volumes[0], -4.0), str(heard.volumes))
	AudioManager.stop_all()
	heard.clear()
	AudioManager.queue(cfg.money, EVENT_BUS, 1.0, -3.0)
	AudioManager.queue(cfg.money, EVENT_BUS, 1.0, -9.0)
	AudioManager.flush()
	TestFixtures.check(res, "a repeat queue before the flush replaces the volume and plays once",
		heard.only(cfg.money, EVENT_BUS) and is_equal_approx(heard.volumes[0], -9.0), str(heard.volumes))
	heard.clear()
	AudioManager.queue(cfg.money)
	var dropped: bool = AudioManager.unqueue(cfg.money)
	var twice: bool = AudioManager.unqueue(cfg.money)
	var pending: int = AudioManager.pending_count()
	await host.get_tree().process_frame
	TestFixtures.check(res, "unqueue drops a waiting cue once, a null library drops nothing and nothing plays",
		dropped and not twice and not AudioManager.unqueue(null) and pending == 0 and heard.size() == 0,
		"dropped %s, again %s, pending %d, heard %s" % [dropped, twice, pending, heard.text()])
	heard.clear()
	AudioManager.queue(cfg.money)
	AudioManager.queue(cfg.permit)
	AudioManager.unqueue(cfg.money)
	await host.get_tree().process_frame
	TestFixtures.check(res, "unqueue leaves the other waiting libraries alone",
		heard.only(cfg.permit, EVENT_BUS), heard.text())
	AudioManager.stop_all()
	heard.clear()


#A dispatch window over the first open board posting, widened to five slots by the contract suite helper.
static func _dispatch_window(host: Node) -> DispatchWindow:
	for view: ContractView in GameState.contracts:
		if view.status == GuiTypes.ContractStatus.AVAILABLE:
			return await GuiFixtures.wide_window(view, host)
	return null


#A fresh campaign hired up to roster mercs and a five-slot dispatch window with at least roster candidates.
#The label check reports a window that falls short; that window is freed and null comes back.
static func _slots_window(res: Dictionary, host: Node, heard: PlayLog, roster: int, label: String) -> DispatchWindow:
	GuiFrameStack.clear()
	_fresh()
	TestFixtures.add_mercs(roster - GameState.mercs.size())
	await _drain(host, heard)
	var window: DispatchWindow = await _dispatch_window(host)
	var usable: bool = window != null and window.slot_count() == 5 and window.candidates.size() >= roster
	TestFixtures.check(res, label, usable,
		"slots %d mercs %d" % [window.slot_count() if window != null else -1,
		window.candidates.size() if window != null else -1])
	if usable:
		return window
	if window != null:
		window.queue_free()
	GuiFrameStack.clear()
	return null


#A dispatch cue starts at full volume and fades to silence over DISPATCH_FADE_SECONDS. A fade is linear in linear
#volume, a repeat queue replaces it, and a player that the pool hands out again or that stop_all stops drops it.
static func _case_dispatch_fade(res: Dictionary, host: Node, heard: PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	await _drain(host, heard)
	AudioManager.stop_all()
	GameSfx.play_dispatch("foot")
	AudioManager.flush()
	var player: AudioStreamPlayer = AudioManager.last.get("player") as AudioStreamPlayer
	var fade: Tween = AudioManager.fade_of(player)
	var fade_seconds: float = float(AudioManager.last.get("fade", 0.0))
	TestFixtures.check(res, "a dispatch cue plays dispatch_foot at full volume and starts its fade at once",
		heard.only(cfg.dispatch_foot, EVENT_BUS) and is_equal_approx(heard.volumes[0], 0.0)
			and AudioManager.fading(player) and fade != null
			and is_equal_approx(fade_seconds, GameSfx.DISPATCH_FADE_SECONDS),
		"%s; %s; fade %.2f s" % [heard.text(), _player_text(player), fade_seconds])
	if fade != null:
		fade.custom_step(GameSfx.DISPATCH_FADE_SECONDS + 0.1)
	var linear: float = player.volume_linear if player != null else -1.0
	TestFixtures.check(res, "stepping the dispatch fade 2.1 s leaves its player silent and stopped",
		player != null and fade != null and linear >= 0.0 and linear <= 0.0001 and not player.playing
			and not AudioManager.fading(player),
		"linear %.4f; %s" % [linear, _player_text(player)])
	AudioManager.stop_all()
	var stream: AudioStream = cfg.dispatch_foot.sounds[0]
	var half: AudioStreamPlayer = AudioManager.play(stream, EVENT_BUS, 1.0, 0.0, 2.0)
	var half_fade: Tween = AudioManager.fade_of(half)
	if half_fade != null:
		half_fade.custom_step(1.0)
	var mid: float = half.volume_linear if half != null else -1.0
	TestFixtures.check(res, "a fade is linear in linear volume and reads 0.5 halfway through",
		half_fade != null and absf(mid - 0.5) < 0.01 and half.playing, "linear %.3f; %s" % [mid, _player_text(half)])
	if half != null:
		half.stop()
	var reused: AudioStreamPlayer = AudioManager.play(stream, EVENT_BUS, 1.0, -3.0)
	TestFixtures.check(res, "a stopped player the pool hands out again drops its old fade and keeps the new volume",
		reused != null and reused == half and not AudioManager.fading(reused) and is_equal_approx(reused.volume_db, -3.0)
			and half_fade != null and not half_fade.is_running(),
		_player_text(reused))
	AudioManager.stop_all()
	heard.clear()
	AudioManager.queue(cfg.money, EVENT_BUS, 1.0, 0.0, 1.5)
	AudioManager.queue(cfg.money, EVENT_BUS, 1.0, 0.0, 0.0)
	AudioManager.flush()
	var plain: AudioStreamPlayer = AudioManager.last.get("player") as AudioStreamPlayer
	var plain_fade: float = float(AudioManager.last.get("fade", -1.0))
	AudioManager.queue(cfg.money, EVENT_BUS, 1.0, 0.0, 0.0)
	AudioManager.queue(cfg.money, EVENT_BUS, 1.0, 0.0, 1.5)
	AudioManager.flush()
	var faded: AudioStreamPlayer = AudioManager.last.get("player") as AudioStreamPlayer
	var faded_fade: float = float(AudioManager.last.get("fade", -1.0))
	TestFixtures.check(res, "a repeat queue before the flush replaces the fade",
		heard.size() == 2 and heard.hits(cfg.money) == 2 and is_zero_approx(plain_fade) and not AudioManager.fading(plain)
			and is_equal_approx(faded_fade, 1.5) and AudioManager.fading(faded),
		"fades %.2f then %.2f; %s" % [plain_fade, faded_fade, heard.text()])
	AudioManager.stop_all()
	TestFixtures.check(res, "stop_all stops a fading player and drops its fade, and a null player never fades",
		faded != null and not faded.playing and not AudioManager.fading(faded) and not AudioManager.fading(null)
			and AudioManager.fade_of(null) == null,
		_player_text(faded))
	heard.clear()
