class_name WalkDriver
extends RefCounted

#Plays the onboarding as a player does: every advance is a pointer or key event pushed through the viewport at a canvas
#point, and every action ends in one verdict. The walk stops on the first verdict that is not OK.

const OK: StringName = &"OK"
const COVERED: StringName = &"COVERED"
const SWALLOWED: StringName = &"SWALLOWED"
const DEAD: StringName = &"DEAD"
const TYPED_OFF: StringName = &"TYPED_OFF"
const REFUSED: StringName = &"REFUSED"
const MUTE: StringName = &"MUTE"
const STALL: StringName = &"STALL"
const SLOW_MS: int = 100
const FROZEN_MS: int = 2000
const EFFECT_MS: int = 2000
const STUCK_MS: int = 15000
const CLOCK_SLACK_MS: int = 30000
const WALK_CAP_MS: int = 1800000
const SHOT_SETTLE_MS: int = 600
const TOUR_SHOT_MS: int = 1200
const CLOCK_FX: Array[StringName] = [&"waitBuilt", &"waitReturn"]
const SWATCH: int = 12
const CELLS: Array[Vector2i] = [Vector2i(10, 10), Vector2i(11, 10), Vector2i(12, 11)]
const HOME_NATION: int = 6
#A nations entry for the first legal nation in view that is not the one of the visit before.
const OTHER_NATION: int = -1
const ZOOM_TRIES: int = 4
const GRID: Vector2i = Vector2i(32, 18)
const PICK_TRIES: int = 16
const SETTLE_FRAMES: int = 6
const SETTLE_MS: int = 8000
const SHOT_IDS: Array[StringName] = [&"ob_07", &"ob_08", &"ob_09", &"ob_13", &"ob_14", &"ob_22", &"ob_24", &"ob_26",
	&"ob_35", &"ob_36", &"ob_38", &"ob_41", &"ob_52", &"ob_54b", &"ob_54c", &"ob_55a5", &"ob_56", &"ob_59a5", &"ob_59a6",
	&"ob_59og", &"ob_59om", &"ob_59ol", &"ob_59a7", &"ob_59a8", &"ob_59b", &"ob_59c", &"ob_62", &"ob_63r", &"ob_63a",
	&"ob_63b", &"ob_63c", &"ob_63g", &"ob_63h", &"ob_63d", &"ob_63dF", &"ob_63e", &"ob_63f", &"ob_63fF", &"ob_64", &"ob_65",
	&"ob_66", &"ob_67", &"ob_68", &"ob_68b", &"ob_69", &"ob_69b", &"ob_71", &"ob_71c", &"ob_70", &"ob_72"]
#Auto lines advance on their own, with no press to wait for, so they take no picture.
const UNSHOT: Array[StringName] = [&"ob_52"]

var host: Node = null
var flow: OnboardingFlow = null
var runner: DialogueRunner = null
var scale: float = 1.0
var shots: String = ""
var guild_name: String = "Test Guild"
#Node id to the answers given on each visit in order; the last one repeats.
var answers: Dictionary = {}
var sounds: SoundTests.PlayLog = SoundTests.PlayLog.new()
#{step, node, action, verdict, ms, why} per action.
var steps: Array[Dictionary] = []
#{node, action, ms} per frame over SLOW_MS.
var slow: Array[Dictionary] = []
#Node key to the longest frame in ms while the walk stood on it.
var longest: Dictionary = {}
var failure: String = ""
var shown: Array[StringName] = []
var shot_files: Array[String] = []
#The named lines whose picture was saved while the line showed.
var shot_lines: Array[StringName] = []
#The caption line each tour picture showed, empty when the caption was gone.
var tour_lines: Array[String] = []
var finished: bool = false
#Type and trigger id of the last notification row the walk pressed.
var pressed_notice: String = ""
#Row id to a Callable(driver) awaited once per visit of that row, before the walk acts on it.
var before_row: Dictionary = {}
#Every label the runner reached in order, with the size of shown and the ms since attach when it was reached.
var labels: Array[StringName] = []
var label_at: Array[int] = []
var label_ms: Array[int] = []
#Label to {occurrence: Callable(driver)}, awaited on the first pass after that occurrence, before its stop test.
var on_label: Dictionary = {}
#Labels and row ids the walk returns at, the first one reached held in stopped.
var stop_at: Array[StringName] = []
var stopped: StringName = &""
#Click rows the walk keeps unpressed, so the clock runs each to its scold.
var unpressed: Array[StringName] = []
#Per nation pick visit a nation id or OTHER_NATION, the last one repeating; picked holds the id of each visit.
var nations: Array[int] = [HOME_NATION]
var picked: Array[int] = []
#Per paint visit the cells pressed, the last set repeating.
var cells: Array = [CELLS]
#The text each name entry opened with, one per visit.
var prefill: Array[String] = []

var _attach_ms: int = 0
var _labels_seen: int = 0
var _rows_seen: int = 0
var _paints: int = 0
var _last_usec: int = 0
var _node_key: String = ""
var _action: String = "boot"
#The control the click step in progress presses, as class, name and text.
var _pressed: String = ""
var _visits: Dictionary = {}
var _stop_seen: String = ""
var _stop_count: int = 0
var _stop_due: int = -1
var _clock_end: int = -1
var _clock_from: int = 0
var _clock_key: String = ""
var _hooked: Array = []


func _init(on: Node) -> void:
	host = on


func start() -> void:
	_last_usec = Time.get_ticks_usec()
	var tree: SceneTree = host.get_tree()
	if not tree.process_frame.is_connected(_on_frame):
		tree.process_frame.connect(_on_frame)
	if not AudioManager.played.is_connected(sounds.record):
		AudioManager.played.connect(sounds.record)


func stop() -> void:
	var tree: SceneTree = host.get_tree()
	if tree.process_frame.is_connected(_on_frame):
		tree.process_frame.disconnect(_on_frame)
	if AudioManager.played.is_connected(sounds.record):
		AudioManager.played.disconnect(sounds.record)
	Engine.time_scale = 1.0


func _on_frame() -> void:
	var now: int = Time.get_ticks_usec()
	var ms: int = int((now - _last_usec) / 1000)
	_last_usec = now
	longest[_node_key] = maxi(int(longest.get(_node_key, 0)), ms)
	if ms <= SLOW_MS:
		return
	slow.append({"node": _node_key, "action": _action, "ms": ms})
	if ms > FROZEN_MS and failure == "":
		failure = "%s frame of %d ms at %s during %s" % [STALL, ms, _node_key, _action]


func frame() -> void:
	await host.get_tree().process_frame


#Waits frame by frame until done holds or limit_ms passes; returns whether it held.
func wait_until(done: Callable, limit_ms: int) -> bool:
	var end: int = Time.get_ticks_msec() + limit_ms
	while not bool(done.call()):
		if Time.get_ticks_msec() >= end or failure != "":
			return bool(done.call())
		await frame()
	return true


#A pointer move to canvas point, then a left press and release there. The verdict is COVERED when another control
#takes the pointer, REFUSED when the target button is disabled, SWALLOWED when the target never sees the press (or,
#for a card line, the press only ends the typing), DEAD when effect does not hold within EFFECT_MS and MUTE when a
#button with a click cue made no sound.
func press(target: Control, point: Vector2, effect: Callable, card_press: bool = false) -> Dictionary:
	var hit: Control = await EventShieldTests.hover(host, point)
	if not _owns(target, hit):
		return _verdict(COVERED, "%s takes the pointer at %s from %s" % [_path(hit), point, _named(target, hit)])
	var button: BaseButton = target as BaseButton
	if button != null and button.disabled:
		return _verdict(REFUSED, "%s is disabled: %s" % [_path(button), button.tooltip_text])
	var typing: bool = card_press and (target as HintCard).is_typing()
	var inputs: Array[int] = [0]
	var hear: Callable = func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			inputs[0] += 1
	hit.gui_input.connect(hear)
	var heard: int = sounds.size()
	var vp: Viewport = host.get_viewport()
	for down: bool in [true, false]:
		vp.push_input(EventShieldTests.left_button(vp.get_final_transform() * point, down))
		await frame()
	if is_instance_valid(hit) and hit.gui_input.is_connected(hear):
		hit.gui_input.disconnect(hear)
	var done: bool = await wait_until(effect, EFFECT_MS)
	if not done:
		if typing or (not card_press and inputs[0] == 0):
			return _verdict(SWALLOWED, "%s got no press%s" % [_path(target), " while the line typed" if typing else ""])
		return _verdict(DEAD, "%s took the press with no effect in %d ms" % [_path(target), EFFECT_MS])
	var cue: Control = (target as HintCard).ok if card_press else button
	var library: SoundLibrary = UiSfx.click_library(cue) if cue != null else null
	if library != null and not _heard_from(library, heard):
		return _verdict(MUTE, "%s made no click sound" % _path(cue))
	return _verdict(OK, "")


func _heard_from(library: SoundLibrary, since: int) -> bool:
	for i: int in range(since, sounds.streams.size()):
		if library.sounds.has(sounds.streams[i]):
			return true
	return false


func press_control(target: Control, effect: Callable) -> Dictionary:
	return await press(target, target.get_global_rect().get_center(), effect)


#Clears the text the entry opened with by Backspace, types text as key events, Shift held for capitals, then reads
#the entry back.
func type_text(entry: TextEntryDialog, text: String) -> Dictionary:
	var vp: Viewport = host.get_viewport()
	var opened: String = entry.text()
	prefill.append(opened)
	for i: int in opened.length():
		vp.push_input(_key(KEY_BACKSPACE, true, 0, false))
		await frame()
		vp.push_input(_key(KEY_BACKSPACE, false, 0, false))
		await frame()
	for i: int in text.length():
		var ch: String = text[i]
		var upper: bool = ch != ch.to_lower()
		if upper:
			vp.push_input(_key(KEY_SHIFT, true, 0, true))
			await frame()
		var code: Key = ch.to_upper().unicode_at(0) as Key
		vp.push_input(_key(code, true, ch.unicode_at(0), upper))
		await frame()
		vp.push_input(_key(code, false, 0, upper))
		await frame()
		if upper:
			vp.push_input(_key(KEY_SHIFT, false, 0, false))
			await frame()
	if entry.text() != text:
		return _verdict(TYPED_OFF, "typed '%s', the entry holds '%s'" % [text, entry.text()])
	return _verdict(OK, "")


static func _key(code: Key, down: bool, unicode: int, shift: bool) -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = down
	key.unicode = unicode
	key.shift_pressed = shift
	return key


static func _verdict(verdict: StringName, why: String) -> Dictionary:
	return {"verdict": verdict, "why": why}


static func _owns(target: Control, hit: Control) -> bool:
	return hit != null and is_instance_valid(target) and (hit == target or target.is_ancestor_of(hit))


#The target path, with both instance ids when the target and the hit share a path.
static func _named(target: Control, hit: Control) -> String:
	var own: String = _path(target)
	if hit != null and is_instance_valid(target) and own == _path(hit):
		return "%s (#%d, hit #%d)" % [own, target.get_instance_id(), hit.get_instance_id()]
	return own


static func _path(node: Node) -> String:
	if node == null or not is_instance_valid(node):
		return "<none>"
	return str(node.get_path()) if node.is_inside_tree() else String(node.name)


func record(action: String, result: Dictionary, ms: int) -> bool:
	var row: Dictionary = {"step": _step_label(), "node": _node_key, "action": action,
		"verdict": result["verdict"], "ms": ms, "why": result["why"], "control": _pressed}
	_pressed = ""
	steps.append(row)
	if result["verdict"] != OK and failure == "":
		failure = "%s at %s %s: %s" % [result["verdict"], _node_key, action, result["why"]]
	return result["verdict"] == OK


#The step of the row acted on, or of the last row shown when the node is no row.
func _step_label() -> String:
	var own: String = String(EventBook.row(StringName(_node_key)).get("step", "")) if _node_key != "" else ""
	if own != "":
		return own
	var at: StringName = shown.back() if not shown.is_empty() else &""
	return String(EventBook.row(at).get("step", "")) if at != &"" else ""


#Listens to the lines and the end of the flow; call it before the first line shows.
func attach(on: OnboardingFlow) -> void:
	flow = on
	runner = flow.runner
	runner.line_shown.connect(func(id: StringName) -> void: shown.append(id))
	runner.finished.connect(func() -> void: finished = true)
	_attach_ms = Time.get_ticks_msec()
	runner.label_reached.connect(_on_label_reached)


func _on_label_reached(label: StringName) -> void:
	labels.append(label)
	label_at.append(shown.size())
	label_ms.append(Time.get_ticks_msec() - _attach_ms)


#Plays the running flow until its runner finishes, a stop_at entry is reached, the first verdict that is not OK, a
#frame over FROZEN_MS or a state that holds still for STUCK_MS.
func walk() -> bool:
	var acted: Array = []
	var watch: Array = []
	var since: int = Time.get_ticks_msec()
	var cap: int = since + WALK_CAP_MS
	while failure == "" and not finished:
		await frame()
		if await _reached_stop():
			break
		if finished or not is_instance_valid(flow) or not flow.alive():
			break
		var node: EventNode = _node()
		_node_key = _key_of(node)
		var state: Array = [runner._index, runner._wait, runner._step, flow.last_stop, CampaignClock.now(),
			runner._ready_targets.duplicate()]
		var now: int = Time.get_ticks_msec()
		if now > cap:
			record("watch", _verdict(STALL, "walk over %d ms: %s" % [WALK_CAP_MS, dump()]), now - since)
			break
		if state != watch:
			watch = state
			since = now
		elif now - since > STUCK_MS:
			record("watch", _verdict(STALL, dump()), now - since)
			break
		_scale_for(node)
		if not await _clock_bound(node):
			break
		await _shoot_tour()
		await _before(node)
		var at: Array = [runner._serial, runner._index, runner._step, runner._wait, runner._ready_targets.duplicate()]
		if at == acted:
			continue
		if await _act(node) != "":
			acted = at
	if failure == "" and stopped == &"":
		await _reached_stop()
	Engine.time_scale = 1.0
	_action = "end"
	return failure == "" and (finished or stopped != &"")


#Takes the labels and rows recorded since the last pass in the order they came, awaits the on_label hook of each label
#and returns true at the first stop_at entry.
func _reached_stop() -> bool:
	while _labels_seen < labels.size() or _rows_seen < shown.size():
		if _labels_seen < labels.size() and label_at[_labels_seen] <= _rows_seen:
			var label: StringName = labels[_labels_seen]
			_labels_seen += 1
			var hooks: Dictionary = on_label.get(label, {}) as Dictionary
			var occurrence: int = labels.slice(0, _labels_seen).count(label)
			if hooks.has(occurrence):
				_action = "label %s" % label
				await (hooks[occurrence] as Callable).call(self)
			if stop_at.has(label):
				stopped = label
				return true
		else:
			var id: StringName = shown[_rows_seen]
			_rows_seen += 1
			if stop_at.has(id):
				stopped = id
				return true
	return false


#Runs the before_row hook of node when the runner has just come to it.
func _before(node: EventNode) -> void:
	var at: Array = [runner._serial, runner._index]
	if at == _hooked:
		return
	_hooked = at
	if node != null and before_row.has(node.id):
		_action = "before %s" % node.id
		await (before_row[node.id] as Callable).call(self)


func _node() -> EventNode:
	if runner._script == null or runner._index < 0 or runner._index >= runner._script.nodes.size():
		return null
	return runner._script.nodes[runner._index]


func _key_of(node: EventNode) -> String:
	var last: String = String(shown.back()) if not shown.is_empty() else ""
	if node == null:
		return last
	if node.id != &"":
		return String(node.id)
	return "%s/%s" % [last, node.fx] if node.fx != &"" else last


#Headless walks run the clock waits, the unpressed rows and the time=run lines at scale; every other step runs at 1.
func _scale_for(node: EventNode) -> void:
	var fast: bool = false
	if _clock_wait(node):
		fast = true
	elif node != null and node.id != &"" and runner._wait == &"auto":
		fast = String(EventBook.data(node.id).get("time", "")) == "run"
	Engine.time_scale = scale if fast else 1.0


#A clock wait ends within the game minutes left over the rate of the speed the script set, plus slack; past that it
#is a STALL. The finished wait is one step of the table.
func _clock_bound(node: EventNode) -> bool:
	var waiting: bool = _clock_wait(node)
	if not waiting or (_clock_end >= 0 and _node_key != _clock_key):
		if _clock_end >= 0:
			_clock_end = -1
			var key: String = _node_key
			_node_key = _clock_key
			record("wait", _verdict(OK, ""), Time.get_ticks_msec() - _clock_from)
			_node_key = key
		if not waiting:
			return true
	var now: int = Time.get_ticks_msec()
	if _clock_end < 0:
		_clock_from = now
		_clock_end = now + _clock_ms(node)
		_clock_key = _node_key
		_action = "wait"
	if now <= _clock_end:
		return true
	record("wait", _verdict(STALL, "the clock wait passed its bound of %d ms; %s" % [_clock_end - _clock_from, dump()]),
		now - _clock_from)
	return false


#A clock fx, or a click row of unpressed waiting for its scold.
func _clock_wait(node: EventNode) -> bool:
	if node == null:
		return false
	if runner._wait == &"fx":
		return CLOCK_FX.has(node.fx)
	return runner._wait == &"click" and node.id != &"" and unpressed.has(node.id)


func _clock_ms(node: EventNode) -> int:
	var left: int = 0
	if unpressed.has(node.id) and runner._wait == &"click":
		left = DialogueRunner.SCOLD_MINUTES
	elif node.fx == &"waitBuilt":
		left = GuildBuild.minutes_left(GuildBuild.PART_MAIN)
	else:
		left = 1 << 20
		for run: Variant in GameState.active_contracts.values():
			if run is ActiveRun:
				left = mini(left, (run as ActiveRun).return_minute() - CampaignClock.now())
		left = maxi(left, 0) if left < (1 << 20) else 0
	var speed: int = GameState.clock.speed if GameState.clock != null else ClockRunner.Speed.PAUSE
	var rate: int = maxi(ClockRunner.STEPS[speed], 1)
	return int(float(left) / float(rate) * 1000.0 / maxf(scale, 1.0)) + CLOCK_SLACK_MS


#The one action the current state asks for and its table name; empty while the runner runs on its own.
func _act(node: EventNode) -> String:
	var card: HintCard = runner.mercdave_layer().card
	match runner._wait:
		&"say":
			if card.is_typing():
				return ""
			await _shoot_line()
			return await _do("say", func() -> Dictionary: return await press_card(runner.mercdave_layer().card))
		&"ask":
			if card.is_typing():
				return ""
			await _shoot_line()
			return await _do("ask", func() -> Dictionary: return await _answer(node, runner.mercdave_layer().card))
		&"type":
			if runner.entry == null or not runner.entry.is_visible_in_tree():
				return ""
			return await _do("type", _type_row)
		&"click":
			if unpressed.has(node.id) or card.is_typing() or runner._ready_targets.is_empty():
				return ""
			if _pressable(runner._ready_targets[0] as Control, _click_target(node)) == null:
				return ""
			await _shoot_line()
			return await _do("click", func() -> Dictionary: return await _click(node))
		&"fx":
			return await _fx(node)
	return ""


func _do(action: String, act: Callable) -> String:
	_action = action
	var started: int = Time.get_ticks_msec()
	var result: Dictionary = await act.call()
	record(action, result, Time.get_ticks_msec() - started)
	return action


#The runner left the state it held when the press went out.
func _moved_from() -> Callable:
	var at: Array = [runner._serial, runner._index, runner._step, runner._wait]
	return func() -> bool: return [runner._serial, runner._index, runner._step, runner._wait] != at or finished


func press_card(card: HintCard) -> Dictionary:
	return await press(card, card.body.get_global_rect().get_center(), _moved_from(), true)


func _answer(node: EventNode, card: HintCard) -> Dictionary:
	var want: String = _next_answer(node.id)
	for child: Node in card.choices.get_children():
		var button: Button = child as Button
		if button != null and button.is_visible_in_tree() and button.text.strip_edges().to_lower() == want.to_lower():
			return await press_control(button, _moved_from())
	return _verdict(DEAD, "no choice '%s' on the card" % want)


#How many times the card has asked the question of row id.
func asked(id: StringName) -> int:
	return int(_visits.get(id, 0))


func _next_answer(id: StringName) -> String:
	var list: Array = answers.get(id, ["Yes"]) as Array
	var seen: int = int(_visits.get(id, 0))
	_visits[id] = seen + 1
	return String(list[mini(seen, list.size() - 1)])


func _type_row() -> Dictionary:
	var entry: TextEntryDialog = runner.entry
	var typed: Dictionary = await type_text(entry, guild_name)
	if typed["verdict"] != OK:
		return typed
	return await press_control(entry.confirm_button, _moved_from())


static func _click_target(node: EventNode) -> StringName:
	return EventBook.parse_line(EventBook.text(node.id), {}).click


#Presses the first ready target the runner lit; a press that only swaps the lit target (a form that opens its confirm)
#counts as worked.
func _click(node: EventNode) -> Dictionary:
	var target: StringName = _click_target(node)
	var lit: Control = runner._ready_targets[0] as Control
	var control: Control = _pressable(lit, target)
	if control == null:
		return _verdict(DEAD, "no pressable control in %s for %s" % [_path(lit), target])
	var button: Button = control as Button
	_pressed = "%s %s \"%s\"" % [control.get_class(), control.name, button.text if button != null else ""]
	var moved: Callable = _moved_from()
	var lit_ref: WeakRef = weakref(lit)
	var swapped: Callable = func() -> bool:
		var held: Object = lit_ref.get_ref()
		return bool(moved.call()) or not is_instance_valid(held) or not runner._ready_targets.has(held)
	await settle(control)
	var item: NotificationItem = control as NotificationItem
	if item != null and item.data() != null:
		pressed_notice = "%s %d" % [item.data().type, item.data().trigger_id]
	if not is_instance_valid(control) or not runner._ready_targets.has(lit):
		return _verdict(DEAD, "%s left the lit targets while it settled" % _path(lit))
	return await press_control(control, swapped)


static func _pressable(lit: Control, target: StringName) -> Control:
	if OnboardingFx.SPEED_OF.has(target):
		var mode: int = int(OnboardingFx.SPEED_OF[target])
		var pool: Array[Node] = [lit]
		pool.append_array(lit.find_children("*", "SpeedButton", true, false))
		for node: Node in pool:
			var speed: SpeedButton = node as SpeedButton
			if speed != null and speed.speed_mode == mode and speed.is_visible_in_tree():
				return speed
		return null
	#The panel lights while its row has not come in yet; the walk waits for the row.
	if lit is NotificationPanel:
		return null
	if lit is BaseButton or lit is NotificationItem:
		return lit
	for node: Node in lit.find_children("*", "BaseButton", true, false):
		if (node as Control).is_visible_in_tree():
			return node as Control
	return lit


func _fx(node: EventNode) -> String:
	if node == null or node.id == &"":
		return ""
	var kind: StringName = EventBook.kind(node.id)
	if kind == &"paint" and flow.painter != null and flow.painter.visible:
		await _shoot_line()
		return await _paint()
	if kind != &"pick":
		return ""
	if flow.view != null and flow.view.nation_pick and flow.nation < 0:
		await _shoot_line()
		return await _do("nation", _pick_nation)
	var guild: GuildHud = flow.guild_hud()
	if flow.site_id == "" and guild != null and not guild.flags().is_empty():
		await _shoot_line()
		return await _do("site", _pick_site)
	return ""


#A swatch, a few canvas cells and Confirm, each one verdict.
func _paint() -> String:
	var painter: LogoPainter = flow.painter
	var wheel: PaletteWheel = painter.get_node(painter.wheel_path) as PaletteWheel
	var canvas: Control = painter.get_node(painter.canvas_path) as Control
	var at: Vector2 = wheel.get_global_transform() * wheel.swatch_centre(SWATCH)
	var held: WeakRef = weakref(painter)
	await _do("swatch", func() -> Dictionary:
		return await press(wheel, at, func() -> bool:
			var live: LogoPainter = held.get_ref() as LogoPainter
			return is_instance_valid(live) and live.swatch == SWATCH))
	if failure != "":
		return "swatch"
	var visit: Array = cells[mini(_paints, cells.size() - 1)] as Array
	_paints += 1
	for cell: Vector2i in visit:
		var slot: int = cell.y * LogoPainter.SIDE + cell.x
		var point: Vector2 = canvas.get_global_transform() * ((Vector2(cell) + Vector2(0.5, 0.5)) * LogoPainter.CELL_PX)
		await _do("paint", func() -> Dictionary:
			return await press(canvas, point, func() -> bool:
				var live: LogoPainter = held.get_ref() as LogoPainter
				return is_instance_valid(live) and live.pixels()[slot] == live.swatch))
		if failure != "":
			return "paint"
	var confirm: Control = painter.get_node(painter.confirm_path) as Control
	return await _do("logo", func() -> Dictionary: return await press_control(confirm, func() -> bool: return flow.painted))


#A press on a map point of a nation that takes a hall, then Confirm on the card it opens.
func _pick_nation() -> Dictionary:
	var view: MapView = flow.view
	var legal: PackedInt32Array = GuildSites.legal_ids()
	var entry: int = nations[mini(picked.size(), nations.size() - 1)]
	var want: int = entry
	var hits: Array[Vector2] = []
	if entry == OTHER_NATION:
		var before: int = picked.back() if not picked.is_empty() else -1
		for zoom: int in ZOOM_TRIES + 1:
			if zoom > 0:
				await zoom_out()
			for id: int in legal:
				if id != before:
					hits = _nation_points(id)
					want = id
				if not hits.is_empty():
					break
			if not hits.is_empty():
				break
		picked.append(want if not hits.is_empty() else OTHER_NATION)
		if hits.is_empty():
			return _verdict(DEAD, "no map point of another nation in view")
	else:
		if want == HOME_NATION and not legal.has(HOME_NATION) and not legal.is_empty():
			want = legal[0]
		picked.append(want)
		hits = _nation_points(want)
		if hits.is_empty():
			return _verdict(DEAD, "no map point of nation %d in view %s" % [want, view.size])
	var sum: Vector2 = Vector2.ZERO
	for p: Vector2 in hits:
		sum += p
	var centre: Vector2 = sum / float(hits.size())
	hits.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(centre) < b.distance_to(centre))
	var popup: NationPopup = flow.popup
	var popup_ref: WeakRef = weakref(popup)
	var tried: int = 0
	var result: Dictionary = _verdict(COVERED, "no point of nation %d reaches the map" % want)
	for p: Vector2 in hits:
		if tried >= PICK_TRIES:
			break
		var point: Vector2 = view.get_global_transform() * p
		var hit: Control = await EventShieldTests.hover(host, point)
		if not _owns(view, hit):
			result = _verdict(COVERED, "%s takes the pointer at %s" % [_path(hit), point])
			tried += 1
			continue
		result = await press(view, point, func() -> bool:
			var live: NationPopup = popup_ref.get_ref() as NationPopup
			return is_instance_valid(live) and live.is_open() and live.nation() == want)
		break
	if result["verdict"] != OK:
		return result
	return await press_control(popup.confirm_button(), func() -> bool: return flow.nation >= 0)


#The GRID sample points of the map view that fall on nation.
func _nation_points(nation: int) -> Array[Vector2]:
	var view: MapView = flow.view
	var size: Vector2 = view.size
	var hits: Array[Vector2] = []
	for y: int in GRID.y:
		for x: int in GRID.x:
			var p: Vector2 = Vector2((x + 0.5) * size.x / GRID.x, (y + 0.5) * size.y / GRID.y)
			if MapData.nation_at_img(view.picker().band_to_img(p)) == nation:
				hits.append(p)
	return hits


#One wheel notch out at the centre of the map view, then a wait until the camera rests.
func zoom_out() -> void:
	var view: MapView = flow.view
	var vp: Viewport = host.get_viewport()
	var at: Vector2 = vp.get_final_transform() * view.get_global_rect().get_center()
	for down: bool in [true, false]:
		var wheel: InputEventMouseButton = InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = down
		wheel.factor = 1.0
		wheel.position = at
		wheel.global_position = at
		vp.push_input(wheel)
		await frame()
	var cam: MapCamera = view.camera()
	await wait_until(func() -> bool: return cam == null or cam.is_settled(), SETTLE_MS)


#Waits until control keeps one global rect for SETTLE_FRAMES frames, so a press never lands on a control in motion.
func settle(control: Control) -> void:
	var last: Array = [Rect2(), 0]
	var held: WeakRef = weakref(control)
	var still: Callable = func() -> bool:
		var live: Control = held.get_ref() as Control
		var rect: Rect2 = live.get_global_rect() if is_instance_valid(live) else Rect2()
		last[1] = last[1] + 1 if rect == last[0] else 0
		last[0] = rect
		return last[1] >= SETTLE_FRAMES
	await wait_until(still, SETTLE_MS)


#The camera still flies to the nation when the flags show, so the pick waits until the flags hold still.
func _pick_site() -> Dictionary:
	var seen: Rect2 = host.get_viewport().get_visible_rect()
	var flags: Array = flow.guild_hud().flags()
	if not flags.is_empty():
		await settle(flags[0] as Control)
	for flag: BuildSiteFlag in flow.guild_hud().flags():
		if flag.is_visible_in_tree() and seen.encloses(flag.get_global_rect()):
			return await press_control(flag, func() -> bool: return flow.site_id != "")
	return _verdict(DEAD, "no site flag shows inside the view")


#Results back, results read, runs out and the last notification pressed, for a STALL dump.
func _counts() -> String:
	return " results %d seen %d active %d notice %s" % [GameState.results.size(), GameState.seen_results.size(),
		GameState.active_contracts.size(), pressed_notice]


#The runner state at a STALL.
func dump() -> String:
	if runner == null:
		return "no runner"
	var node: EventNode = _node()
	var lit: Array[String] = []
	for c: Variant in runner._ready_targets:
		lit.append(_path(c as Control))
	var hovered: Control = host.get_viewport().gui_get_hovered_control()
	var speed: int = GameState.clock.speed if GameState.clock != null else -1
	var top: Control = GuiFrameStack.top()
	return "index %d node %s fx %s wait %s step %d lit %s stop %d minute %d speed %d hovered %s typing %s top %s" % [
		runner._index, _node_key, node.fx if node != null else &"", runner._wait, runner._step, lit, flow.last_stop,
		CampaignClock.now(), speed, _path(hovered), runner.mercdave_layer().card.is_typing(), _path(top)] + _counts()


#One picture per named line in 4k mode, once its text has settled.
func _shoot_line() -> void:
	var id: StringName = StringName(_node_key)
	if shots == "" or not SHOT_IDS.has(id) or shot_lines.has(id):
		return
	var end: int = Time.get_ticks_msec() + SHOT_SETTLE_MS
	await wait_until(func() -> bool: return Time.get_ticks_msec() >= end, SHOT_SETTLE_MS + 100)
	if _key_of(_node()) != String(id):
		return
	if await shoot(String(id)):
		shot_lines.append(id)


#One picture per tour stop, TOUR_SHOT_MS after its caption changed and while it still shows that stop.
func _shoot_tour() -> void:
	if shots == "" or flow.caption == null or not flow.caption.visible:
		return
	var now: int = Time.get_ticks_msec()
	if flow.caption.line() != _stop_seen:
		_stop_seen = flow.caption.line()
		_stop_count += 1
		_stop_due = now + TOUR_SHOT_MS
		return
	if _stop_due >= 0 and now >= _stop_due:
		_stop_due = -1
		await shoot("tour_%02d" % _stop_count)
		tour_lines.append(flow.caption.line() if flow.caption.visible else "")


func shoot(shot_name: String) -> bool:
	await RenderingServer.frame_post_draw
	var image: Image = host.get_viewport().get_texture().get_image()
	var path: String = shots.path_join("%02d_%s.png" % [shot_files.size(), shot_name])
	if image == null or image.save_png(path) != Error.OK:
		return false
	shot_files.append(path)
	return true


#The step table and the slow frame list as printed lines.
func table() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for row: Dictionary in steps:
		out.append("WALK %-4s %-12s %-7s %-9s %6d %s%s" % [row["step"], row["node"], row["action"], row["verdict"],
			row["ms"], row["why"], " pressed %s" % row["control"] if row["control"] != "" else ""])
	for row: Dictionary in slow:
		out.append("WALK SLOW %6d ms %s %s" % [row["ms"], row["node"], row["action"]])
	return out


#The table without its timings, for comparing two runs.
func shape() -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in steps:
		out.append("%s %s %s %s" % [row["step"], row["node"], row["action"], row["verdict"]])
	return out
