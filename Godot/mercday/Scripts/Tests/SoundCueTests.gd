class_name SoundCueTests

#The GameSfx event cues: window summon and dismiss, dispatch, results, notices, money, graphs and
#dispatch slots. Run with the sound-cue-tests harness flag.

const SUBWINDOW_SCENE: String = "res://Scenes/GUI/Shared/SubWindow.tscn"
const CHART_SCENE: String = "res://Scenes/GUI/Metrics/LineChart.tscn"
#The roster the slot case hires up to: five mercs for five slots.
const SLOT_ROSTER: int = 5


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var heard := SoundTests.PlayLog.new()
	AudioManager.played.connect(heard.record)
	SoundTests._fresh()
	await SoundTests._drain(host, heard)
	await _case_summon_dismiss(res, host, heard)
	await _case_dispatched(res, host, heard)
	await _case_results(res, host, heard)
	await _case_notices(res, host, heard)
	await _case_events(res, host, heard)
	await _case_graph(res, host, heard)
	await _case_money_gate(res, host, heard)
	await _case_money_stack(res, host, heard)
	await _case_alerted(res, host, heard)
	await _case_positive(res, host, heard)
	await _case_slot_equip(res, host, heard)
	await _case_notice_level(res, host, heard)
	await _case_notice_order(res, host, heard)
	await _case_fly_cue(res, host, heard)
	await _case_graph_scrub(res, host, heard)
	await _case_chart_scrub(res, host, heard)
	AudioManager.stop_all()
	AudioManager.played.disconnect(heard.record)
	return TestFixtures.summarize(res, "SOUND CUE")


#Runs every ticking HUD counter to its end at once.
static func _tick_out(host: Node) -> void:
	for node: Node in host.get_tree().get_nodes_in_group(MoneyMenu.GROUP):
		var counter: MoneyMenu = node as MoneyMenu
		if counter.is_ticking():
			counter._process(MoneyFly.DURATION)


#Counters other than the one under test land in silence so their launch-time ticks do not sound on the next frame.
static func _land_others(host: Node, keep: MoneyMenu) -> void:
	for node: Node in host.get_tree().get_nodes_in_group(MoneyMenu.GROUP):
		if node != keep:
			(node as MoneyMenu).finish_ticks()


#A fly just asked for sounds once per sprite on a ticking HUD counter, or once at launch with no ticking counter.
static func _fly_heard(host: Node, heard: SoundTests.PlayLog, amount: int) -> bool:
	var want: int = 1
	for node: Node in host.get_tree().get_nodes_in_group(MoneyMenu.GROUP):
		if (node as MoneyMenu).is_ticking():
			want = MoneyFly.sprite_count(amount)
	_tick_out(host)
	await host.get_tree().process_frame
	var cfg: SfxConfig = UiSfx.config
	return heard.size() == want and heard.hits(cfg.money) == want and not heard.buses.has(SoundTests.UI_BUS)


static func _names(list: Array[SoundLibrary]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for library: SoundLibrary in list:
		parts.append(SoundTests._name_of(library))
	return "[" + ", ".join(parts) + "]"


static func _result(failed: bool, fates: Array[int]) -> ContractResultData:
	var result := ContractResultData.new()
	result.failed = failed
	for fate: int in fates:
		var member := ResultMemberData.new()
		member.fate = fate
		result.members.append(member)
	return result


static func _notice(type: StringName, urgency: int, snap: Dictionary = {}) -> NotificationData:
	var row := NotificationData.new()
	row.type = type
	row.urgency = urgency
	row.snap = snap
	return row


static func _stock_snap(pct: float) -> Dictionary:
	return {"company_id": 0, "company": "Test Co", "pct": pct, "band": 1 if pct >= 0.0 else -1}


static func _series(keys: Array[String], points: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key: String in keys:
		var line: Array[Dictionary] = []
		for day: int in points:
			line.append({"day": day, "value": float(day + 1) * 3.0})
		out.append({"key": key, "label": key.capitalize(), "fmt": "int", "color": Color.WHITE,
			"points": line})
	return out


static func _case_summon_dismiss(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	GuiFrameStack.clear()
	var win: SubWindow = (load(SUBWINDOW_SCENE) as PackedScene).instantiate() as SubWindow
	host.add_child(win)
	await host.get_tree().process_frame
	heard.clear()
	win.present()
	await host.get_tree().process_frame
	TestFixtures.check(res, "presenting a hidden window plays summon_window on UI",
		win.is_open() and heard.only(cfg.summon_window, SoundTests.UI_BUS), heard.text())
	heard.clear()
	win.present()
	await host.get_tree().process_frame
	TestFixtures.check(res, "presenting an open window again plays nothing", heard.size() == 0, heard.text())
	heard.clear()
	win.close()
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing an open window plays dismiss_window on UI",
		not win.is_open() and heard.only(cfg.dismiss_window, SoundTests.UI_BUS), heard.text())
	heard.clear()
	win.close()
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing a hidden window plays nothing", heard.size() == 0, heard.text())
	heard.clear()
	win.summon_sfx = cfg.equip
	win.dismiss_sfx = cfg.unequip
	win.present()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a window's summon_sfx replaces summon_window", heard.only(cfg.equip, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	win.close()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a window's dismiss_sfx replaces dismiss_window", heard.only(cfg.unequip, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	UiSfx.play_summon()
	UiSfx.play_dismiss(cfg.permit)
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_summon with no library plays summon_window; play_dismiss plays the one given",
		heard.size() == 2 and heard.hits(cfg.summon_window) == 1 and heard.hits(cfg.permit) == 1,
		heard.text())
	win.queue_free()
	GuiFrameStack.clear()


static func _case_dispatched(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var trip := ActiveRun.new()
	trip.travel_mode = "foot"
	heard.clear()
	GameState.dispatched.emit(trip)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a dispatch on foot plays dispatch_foot on Sound Effects",
		heard.only(cfg.dispatch_foot, SoundTests.EVENT_BUS), heard.text())
	var own: Dictionary = SoundTests._own_dispatch(cfg)
	for key: String in own:
		trip.travel_mode = key
		heard.clear()
		GameState.dispatched.emit(trip)
		await host.get_tree().process_frame
		TestFixtures.check(res, "a dispatch by %s plays dispatch_%s on Sound Effects" % [key, key],
			heard.only(own[key] as SoundLibrary, SoundTests.EVENT_BUS), heard.text())
	trip.travel_mode = "horse"
	heard.clear()
	GameState.dispatched.emit(trip)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a dispatch by horse falls back to dispatch_foot",
		heard.only(cfg.dispatch_foot, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	GameSfx.play_dispatch("horse")
	GameSfx.play_dispatch("nonsense")
	await host.get_tree().process_frame
	TestFixtures.check(res, "two fallback dispatches in one frame play dispatch_foot once",
		heard.only(cfg.dispatch_foot, SoundTests.EVENT_BUS), heard.text())


static func _case_results(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var won: ContractResultData = _result(false, [ResultMemberData.Fate.ALIVE, ResultMemberData.Fate.DEAD])
	var lost: ContractResultData = _result(true, [ResultMemberData.Fate.CAPTURED])
	var clean: ContractResultData = _result(false, [ResultMemberData.Fate.ALIVE])
	var grim: ContractResultData = _result(true, [ResultMemberData.Fate.CAPTURED, ResultMemberData.Fate.DEAD])
	var want_won: Array[SoundLibrary] = [cfg.contract_success, cfg.dead]
	var want_lost: Array[SoundLibrary] = [cfg.contract_failure, cfg.captured]
	var want_clean: Array[SoundLibrary] = [cfg.contract_success]
	var want_grim: Array[SoundLibrary] = [cfg.contract_failure, cfg.dead, cfg.captured]
	TestFixtures.check(res, "a success with a dead member cues success then dead",
		GameSfx.result_libraries(won) == want_won, _names(GameSfx.result_libraries(won)))
	TestFixtures.check(res, "a failure with a captured member cues failure then captured",
		GameSfx.result_libraries(lost) == want_lost, _names(GameSfx.result_libraries(lost)))
	TestFixtures.check(res, "a success where everyone lived cues success alone",
		GameSfx.result_libraries(clean) == want_clean, _names(GameSfx.result_libraries(clean)))
	TestFixtures.check(res, "a failure with both fates cues failure, dead, captured",
		GameSfx.result_libraries(grim) == want_grim, _names(GameSfx.result_libraries(grim)))
	heard.clear()
	GameSfx.play_result(won)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a settled contract plays its outcome cue at once and alone",
		heard.only(cfg.contract_success, SoundTests.EVENT_BUS), heard.text())
	await host.get_tree().create_timer(GameSfx.RESULT_FOLLOW_SECONDS + 0.2).timeout
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "the dead cue follows RESULT_FOLLOW_SECONDS later on Sound Effects",
		heard.size() == 2 and heard.hits(cfg.dead) == 1 and cfg.dead.sounds.has(heard.streams[1])
		and heard.buses[1] == SoundTests.EVENT_BUS, heard.text())
	heard.clear()
	GameSfx.play_result(grim)
	await host.get_tree().process_frame
	var first: String = heard.text()
	var first_ok: bool = heard.only(cfg.contract_failure, SoundTests.EVENT_BUS)
	await host.get_tree().create_timer(GameSfx.RESULT_FOLLOW_SECONDS + 0.2).timeout
	await TestFixtures.frames(host, 2)
	TestFixtures.check(res, "a failure with both fates plays failure, then dead and captured together",
		first_ok and heard.size() == 3 and heard.hits(cfg.dead) == 1 and heard.hits(cfg.captured) == 1,
		"first %s; all %s" % [first, heard.text()])
	heard.clear()


static func _case_notices(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var info: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
		NotificationData.Urgency.INFORMATIONAL))
	TestFixtures.check(res, "an informational notice plays message_basic", info == cfg.message_basic,
		SoundTests._name_of(info))
	var important: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
		NotificationData.Urgency.IMPORTANT))
	TestFixtures.check(res, "an important notice plays alert_neutral", important == cfg.alert_neutral,
		SoundTests._name_of(important))
	var urgent: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
		NotificationData.Urgency.URGENT))
	TestFixtures.check(res, "an urgent notice plays alert_bad", urgent == cfg.alert_bad, SoundTests._name_of(urgent))
	var settled: Array[String] = []
	for urgency: int in [NotificationData.Urgency.INFORMATIONAL, NotificationData.Urgency.URGENT]:
		var won: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_CONTRACT_COMPLETED, urgency))
		var lost: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_CONTRACT_FAILED, urgency))
		if won != cfg.alert_neutral:
			settled.append("completed at %d plays %s" % [urgency, SoundTests._name_of(won)])
		if lost != cfg.alert_neutral:
			settled.append("failed at %d plays %s" % [urgency, SoundTests._name_of(lost)])
	TestFixtures.check(res, "a completed or failed contract notice plays alert_neutral at any urgency",
		settled.is_empty(), TestFixtures.detail(settled, 4, "rows"))
	var up: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_STOCK_MOVE,
		NotificationData.Urgency.INFORMATIONAL, _stock_snap(4.2)))
	var down: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_STOCK_MOVE,
		NotificationData.Urgency.INFORMATIONAL, _stock_snap(-4.2)))
	TestFixtures.check(res, "a rising stock move plays alert_positive and a falling one message_basic",
		up == cfg.alert_positive and down == cfg.message_basic,
		"%s, %s" % [SoundTests._name_of(up), SoundTests._name_of(down)])
	heard.clear()
	NotificationCenter.push(NotificationData.TYPE_LOAN_OFFER, 1, {}, NotificationData.Urgency.URGENT)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an urgent push plays alert_bad on Sound Effects",
		heard.only(cfg.alert_bad, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	NotificationCenter.push(NotificationData.TYPE_STOCK_MOVE, 0, _stock_snap(2.5),
		NotificationData.Urgency.INFORMATIONAL)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a rising stock move push plays alert_positive",
		heard.only(cfg.alert_positive, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	NotificationCenter.push(NotificationData.TYPE_CONTRACT_COMPLETED, 2, {}, NotificationData.Urgency.IMPORTANT)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a contract completed push plays alert_neutral on Sound Effects",
		heard.only(cfg.alert_neutral, SoundTests.EVENT_BUS), heard.text())
	NotificationCenter.reset()
	await host.get_tree().process_frame
	heard.clear()


static func _case_events(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	heard.clear()
	GameState.money_moved.emit(10, "test")
	await host.get_tree().process_frame
	TestFixtures.check(res, "money coming in plays money on Sound Effects", heard.only(cfg.money, SoundTests.EVENT_BUS),
		heard.text())
	heard.clear()
	GameState.money_moved.emit(-25, "test")
	await host.get_tree().process_frame
	TestFixtures.check(res, "money going out plays money too", heard.only(cfg.money, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	GameState.money_moved.emit(0, "test")
	await host.get_tree().process_frame
	TestFixtures.check(res, "a zero money move plays nothing", heard.size() == 0, heard.text())
	heard.clear()
	GameState.contracts_posted.emit(2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "new postings emitted alone play no cue of their own", heard.size() == 0, heard.text())
	heard.clear()
	GameState.contract_rejected.emit(1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a rejected contract plays reject", heard.only(cfg.reject, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	LegalManager.permit_granted.emit(1, &"test")
	await host.get_tree().process_frame
	TestFixtures.check(res, "a granted permit plays permit", heard.only(cfg.permit, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	GameSfx.play_mercdave_text()
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_mercdave_text queues mercdave_text on the Sound Effects bus",
		heard.hits_on(cfg.mercdave_text, SoundTests.EVENT_BUS) == 1, heard.text())
	heard.clear()
	var spoke_hooked: bool = Mercdave.spoke.is_connected(GameSfx.play_mercdave_text)
	TestFixtures.check(res, "Mercdave.spoke reaches GameSfx.play_mercdave_text", spoke_hooked,
		"connected %s" % spoke_hooked)
	UiSfx.play_equip()
	await host.get_tree().process_frame
	var equip_ok: bool = heard.only(cfg.equip, SoundTests.UI_BUS)
	var equip_text: String = heard.text()
	heard.clear()
	UiSfx.play_unequip()
	await host.get_tree().process_frame
	TestFixtures.check(res, "equip and unequip play their own libraries on UI",
		equip_ok and heard.only(cfg.unequip, SoundTests.UI_BUS), "%s; %s" % [equip_text, heard.text()])
	heard.clear()
	GameState.money_moved.emit(5, "test")
	GameState.contracts_posted.emit(1)
	GameState.contract_rejected.emit(3)
	LegalManager.permit_granted.emit(2, &"test")
	GameState.money_moved.emit(7, "test")
	await host.get_tree().process_frame
	TestFixtures.check(res, "five event signals in one frame play money, reject and permit once each and no posting cue",
		heard.size() == 3 and heard.hits(cfg.money) == 1 and heard.hits(cfg.new_contract) == 0
		and heard.hits(cfg.reject) == 1 and heard.hits(cfg.permit) == 1, heard.text())
	heard.clear()


static func _case_graph(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var chart: LineChart = (load(CHART_SCENE) as PackedScene).instantiate() as LineChart
	chart.tween_seconds = 0.4
	chart.custom_minimum_size = Vector2(480.0, 240.0)
	host.add_child(chart)
	await host.get_tree().process_frame
	heard.clear()
	chart.set_series(_series(["cash"], 4))
	await host.get_tree().process_frame
	var drawing: AudioStreamPlayer = GameSfx.graph_player()
	TestFixtures.check(res, "a chart drawing in a fresh metric set plays graph_draw on Sound Effects at GRAPH_DB",
		heard.only(cfg.graph_draw, SoundTests.EVENT_BUS) and is_equal_approx(heard.volumes[0], GameSfx.GRAPH_DB),
		"%s; volumes %s" % [heard.text(), str(heard.volumes)])
	TestFixtures.check(res, "the draw cue fades out with the reveal", drawing != null and AudioManager.fading(drawing),
		SoundTests._player_text(drawing))
	heard.clear()
	chart.set_series(_series(["cash"], 6))
	await host.get_tree().process_frame
	TestFixtures.check(res, "new points for the same metrics redraw without a sound", heard.size() == 0,
		heard.text())
	heard.clear()
	var second: LineChart = (load(CHART_SCENE) as PackedScene).instantiate() as LineChart
	second.tween_seconds = 0.4
	host.add_child(second)
	await host.get_tree().process_frame
	heard.clear()
	second.set_series(_series(["cash"], 4))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a second chart revealing while a draw cue plays stays silent", heard.size() == 0,
		heard.text())
	second.queue_free()
	AudioManager.stop_all()
	var hidden: LineChart = (load(CHART_SCENE) as PackedScene).instantiate() as LineChart
	hidden.tween_seconds = 0.4
	hidden.visible = false
	host.add_child(hidden)
	await host.get_tree().process_frame
	heard.clear()
	hidden.set_series(_series(["cash"], 4))
	await host.get_tree().process_frame
	var silent_hidden: bool = heard.size() == 0
	hidden.visible = true
	await host.get_tree().process_frame
	TestFixtures.check(res, "a hidden chart holds its reveal and its draw cue until it shows",
		silent_hidden and heard.only(cfg.graph_draw, SoundTests.EVENT_BUS), heard.text())
	hidden.queue_free()
	AudioManager.stop_all()
	heard.clear()
	chart.set_series(_series(["cash", "fame"], 6))
	await host.get_tree().process_frame
	TestFixtures.check(res, "adding a metric draws the chart in again with graph_draw",
		heard.only(cfg.graph_draw, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	chart.set_series(_series(["gone"], 0))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a chart with no points stays silent", heard.size() == 0, heard.text())
	var still: LineChart = (load(CHART_SCENE) as PackedScene).instantiate() as LineChart
	still.tween_seconds = 0.0
	host.add_child(still)
	await host.get_tree().process_frame
	heard.clear()
	still.set_series(_series(["cash"], 4))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a chart with no reveal tween draws without a sound", heard.size() == 0,
		heard.text())
	chart.queue_free()
	still.queue_free()
	await host.get_tree().process_frame
	heard.clear()


#Money moved by the running clock stays silent; a direct spend or refund and every cued payout fly play money.
static func _case_money_gate(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	await SoundTests._drain(host, heard)
	GameState._clock_depth = 1
	var moving: bool = GameState.clock_moving()
	GameState.money_moved.emit(-40, "test")
	GameState.money_moved.emit(60, "test")
	GameState._clock_depth = 0
	await host.get_tree().process_frame
	TestFixtures.check(res, "money moved while the clock runs plays nothing",
		moving and not GameState.clock_moving() and heard.size() == 0, heard.text())
	heard.clear()
	GameState.refund(25, "test")
	await host.get_tree().process_frame
	var refund_ok: bool = heard.only(cfg.money, SoundTests.EVENT_BUS)
	var refund_text: String = heard.text()
	heard.clear()
	var spent: bool = GameState.spend(25, "test")
	await host.get_tree().process_frame
	TestFixtures.check(res, "a direct refund and a direct spend each play money on Sound Effects",
		refund_ok and spent and heard.only(cfg.money, SoundTests.EVENT_BUS), "%s; %s" % [refund_text, heard.text()])
	heard.clear()
	for _i: int in 20:
		GameSfx.play_money(10)
		await host.get_tree().process_frame
	var low: float = INF
	var high: float = -INF
	var off: Array[String] = []
	for pitch: float in heard.pitches:
		low = minf(low, pitch)
		high = maxf(high, pitch)
		if pitch < GameSfx.MONEY_PITCH_LOW or pitch > GameSfx.MONEY_PITCH_HIGH:
			off.append("%.3f" % pitch)
	TestFixtures.check(res, "twenty money cues land between 0.85 and 1.15 at more than one pitch",
		heard.size() == 20 and heard.hits(cfg.money) == 20 and off.is_empty() and high - low > 0.01,
		"%d heard from %.3f to %.3f; %s" % [heard.size(), low, high, TestFixtures.detail(off, 20, "pitches")])
	heard.clear()
	GameState.fly_money(50)
	var in_ok: bool = await _fly_heard(host, heard, 50)
	var in_text: String = heard.text()
	heard.clear()
	GameState.fly_money(-50)
	var out_ok: bool = await _fly_heard(host, heard, -50)
	TestFixtures.check(res, "a payout fly plays one money sound per counter step coming in and going out",
		in_ok and out_ok, "%s; %s" % [in_text, heard.text()])
	heard.clear()
	GameState._clock_depth = 1
	GameState.fly_money(30)
	GameState._clock_depth = 0
	TestFixtures.check(res, "a payout fly plays money even while the clock runs",
		await _fly_heard(host, heard, 30), heard.text())
	heard.clear()
	GameState.fly_money(0)
	GameSfx.play_money(0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a zero fly or a zero money cue plays nothing", heard.size() == 0, heard.text())
	heard.clear()


#A money cue sharing a frame with a direct-action cue plays at -6 dB; the action cue keeps full volume.
static func _case_money_stack(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	await SoundTests._drain(host, heard)
	GameSfx.play_dispatch("foot")
	GameSfx.play_money(-30)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a dispatch then money in one frame play together, money at -6 dB and the dispatch at 0",
		heard.size() == 2 and is_equal_approx(heard.volume_of(cfg.money), GameSfx.STACKED_MONEY_DB)
			and is_equal_approx(heard.volume_of(cfg.dispatch_foot), 0.0),
		"%s; volumes %s" % [heard.text(), str(heard.volumes)])
	heard.clear()
	GameState.money_moved.emit(-20, "test")
	LegalManager.permit_granted.emit(1, &"test")
	await host.get_tree().process_frame
	TestFixtures.check(res, "money then a permit in one frame drops the money to -6 dB and keeps the permit at 0",
		heard.size() == 2 and is_equal_approx(heard.volume_of(cfg.money), GameSfx.STACKED_MONEY_DB)
			and is_equal_approx(heard.volume_of(cfg.permit), 0.0),
		"%s; volumes %s" % [heard.text(), str(heard.volumes)])
	heard.clear()
	GameSfx.play_money(40)
	var pitch: float = GameSfx._money_pitch
	GameSfx.note_action_cue()
	await host.get_tree().process_frame
	TestFixtures.check(res, "an action cue after money in one frame keeps one money cue at -6 dB and its pitch",
		heard.only(cfg.money, SoundTests.EVENT_BUS) and heard.pitch_is(pitch)
			and is_equal_approx(heard.volumes[0], GameSfx.STACKED_MONEY_DB),
		"%s; volumes %s" % [heard.text(), str(heard.volumes)])
	heard.clear()
	GameSfx.note_action_cue()
	await host.get_tree().process_frame
	var lone: int = heard.size()
	GameSfx.play_money(15)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an action cue alone plays nothing and money a frame later plays at full volume",
		lone == 0 and heard.only(cfg.money, SoundTests.EVENT_BUS) and is_equal_approx(heard.volumes[0], 0.0),
		"%s; volumes %s" % [heard.text(), str(heard.volumes)])
	heard.clear()
	GameSfx.play_money(5)
	GameSfx.play_money(5)
	await host.get_tree().process_frame
	TestFixtures.check(res, "two money cues in one frame stack into two sounds, as the counter ticks need",
		heard.size() == 2 and heard.hits(cfg.money) == 2, heard.text())
	heard.clear()


#A notice cue fires once per arrival: a pushed row is marked alerted, every raise and read re-fire alerts,
#and a new game opens without a notice cue.
static func _case_alerted(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var probe := &"soundDeadline"
	var saved: Dictionary = NotificationCenter.rules.duplicate()
	NotificationCenter.rules.clear()
	NotificationCenter.reset()
	await SoundTests._drain(host, heard)
	var pushes: Array[int] = []
	var on_push: Callable = func(pushed_row: NotificationData) -> void: pushes.append(pushed_row.id)
	NotificationCenter.pushed.connect(on_push)
	var quiet: NotificationData = NotificationCenter.push(NotificationData.TYPE_LOAN_OFFER, 1, {},
		NotificationData.Urgency.URGENT, "")
	await host.get_tree().process_frame
	TestFixtures.check(res, "a push is marked alerted and reaches pushed once",
		quiet.alerted and pushes.size() == 1 and pushes[0] == quiet.id,
		"%s; %d pushes" % [heard.text(), pushes.size()])
	NotificationCenter.pushed.disconnect(on_push)
	var hours: Dictionary = {7: 10.0}
	var open_fn: Callable = func() -> Array: return hours.keys()
	var hours_fn: Callable = func(trigger: int) -> float: return float(hours.get(trigger, 200.0))
	NotificationCenter.add_rule(probe, {"open": open_fn, "hours_left": hours_fn, "kind": "Finance"})
	var now: int = CampaignClock.now()
	var refire: int = now + NotificationCenter.REFIRE_MINUTES
	heard.clear()
	NotificationCenter.escalate(now)
	await host.get_tree().process_frame
	var raised: NotificationData = NotificationCenter.latest(probe, 7)
	TestFixtures.check(res, "a deadline going urgent plays alert_bad once",
		raised != null and raised.alerted and heard.only(cfg.alert_bad, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	NotificationCenter.escalate(refire)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an unread urgent row stays silent at the re-fire mark", heard.size() == 0, heard.text())
	if raised != null:
		NotificationCenter.mark_read(raised.id)
	heard.clear()
	NotificationCenter.escalate(refire)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a read urgent row re-fires eight hours on with alert_bad",
		heard.only(cfg.alert_bad, SoundTests.EVENT_BUS) and NotificationCenter.latest(probe, 7) != raised, heard.text())
	hours[9] = 10.0
	heard.clear()
	NotificationCenter.escalate(now)
	await host.get_tree().process_frame
	var second: NotificationData = NotificationCenter.latest(probe, 9)
	TestFixtures.check(res, "a second deadline going urgent plays alert_bad once",
		second != null and second.alerted and second.urgency == NotificationData.Urgency.URGENT
			and heard.only(cfg.alert_bad, SoundTests.EVENT_BUS), heard.text())
	if second != null:
		NotificationCenter.mark_read(second.id)
	heard.clear()
	NotificationCenter.escalate(refire)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the next re-fire of the second trigger plays alert_bad",
		heard.only(cfg.alert_bad, SoundTests.EVENT_BUS), heard.text())
	NotificationCenter.remove_rule(probe)
	for key: Variant in saved.keys():
		NotificationCenter.add_rule(StringName(key), saved[key])
	FinanceManager._register_rule()
	heard.clear()
	SoundTests._fresh()
	await TestFixtures.frames(host, 2)
	var offer_rows: int = _offer_rows()
	var notice_hits: int = (heard.hits(cfg.message_basic) + heard.hits(cfg.alert_neutral)
		+ heard.hits(cfg.alert_bad) + heard.hits(cfg.alert_positive))
	TestFixtures.check(res, "a new game opens without a notice cue and holds no loan offer or offer row",
		notice_hits == 0 and offer_rows == 0 and FinanceManager.offers.is_empty(),
		"%d offer rows, %d offers; %s" % [offer_rows, FinanceManager.offers.size(), heard.text()])
	heard.clear()
	NotificationCenter.escalate(CampaignClock.now())
	await host.get_tree().process_frame
	TestFixtures.check(res, "the first escalate of a new game raises no offer row and plays no cue",
		_offer_rows() == 0 and heard.size() == 0, "%d offer rows; %s" % [_offer_rows(), heard.text()])
	heard.clear()


#How many bell rows carry a loan offer.
static func _offer_rows() -> int:
	var count: int = 0
	for row: NotificationData in NotificationCenter.items:
		if row.type == NotificationData.TYPE_LOAN_OFFER:
			count += 1
	return count


#Good news chimes alert_positive at any urgency; a failed contract notice stays silent.
static func _case_positive(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var approved_snap: Dictionary = {"approved": true}
	var refused_snap: Dictionary = {"approved": false}
	var approved: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
		NotificationData.Urgency.INFORMATIONAL, approved_snap))
	var refused: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
		NotificationData.Urgency.INFORMATIONAL, refused_snap))
	TestFixtures.check(res, "an approved loan offer plays alert_positive and a refused one message_basic",
		approved == cfg.alert_positive and refused == cfg.message_basic,
		"%s, %s" % [SoundTests._name_of(approved), SoundTests._name_of(refused)])
	var important: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
		NotificationData.Urgency.IMPORTANT, approved_snap))
	var urgent: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
		NotificationData.Urgency.URGENT, approved_snap))
	TestFixtures.check(res, "an important or urgent approved offer plays alert_positive",
		important == cfg.alert_positive and urgent == cfg.alert_positive,
		"%s, %s" % [SoundTests._name_of(important), SoundTests._name_of(urgent)])
	var wrong: Array[String] = []
	for offer_row: Dictionary in LoanFixtures.FIXTURE_OFFERS:
		var library: SoundLibrary = GameSfx.notice_library(_notice(NotificationData.TYPE_LOAN_OFFER,
			NotificationData.Urgency.INFORMATIONAL, offer_row))
		var want: SoundLibrary = cfg.alert_positive if bool(offer_row["approved"]) else cfg.message_basic
		if library != want:
			wrong.append("%s (%s) plays %s" % [offer_row["lender"], offer_row["outcome"], SoundTests._name_of(library)])
	TestFixtures.check(res, "each fixture offer plays alert_positive when approved and message_basic when not",
		wrong.is_empty(), TestFixtures.detail(wrong, LoanFixtures.FIXTURE_OFFERS.size(), "offers"))
	await SoundTests._drain(host, heard)
	NotificationCenter.push(NotificationData.TYPE_CONTRACT_FAILED, 903, {}, NotificationData.Urgency.IMPORTANT)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a contract failed push plays alert_neutral",
		heard.only(cfg.alert_neutral, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	NotificationCenter.push(NotificationData.TYPE_LOAN_OFFER, 901, approved_snap,
		NotificationData.Urgency.INFORMATIONAL)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an approved loan offer push plays alert_positive on Sound Effects",
		heard.only(cfg.alert_positive, SoundTests.EVENT_BUS), heard.text())
	NotificationCenter.reset()
	FinanceManager.reset()
	await SoundTests._drain(host, heard)


#A merc landing in a dispatch slot plays equip, slots that only empty play unequip, and an opening window is silent.
static func _case_slot_equip(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var window: DispatchWindow = await SoundTests._slots_window(res, host, heard, SLOT_ROSTER,
		"a dispatch window opens with five slots and at least five mercs to place")
	if window == null:
		return
	TestFixtures.check(res, "opening a dispatch window plays no equip or unequip",
		heard.hits(cfg.equip) == 0 and heard.hits(cfg.unequip) == 0, heard.text())
	var uids: Array[int] = []
	for view: MercView in window.candidates:
		uids.append(view.uid)
	heard.clear()
	window.place(uids[0], 0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "placing a merc in an empty slot plays equip on UI", heard.only(cfg.equip, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	window.place(uids[1], 1)
	await host.get_tree().process_frame
	TestFixtures.check(res, "placing a second merc plays equip again", heard.only(cfg.equip, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	window.place(uids[0], 2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "moving a placed merc to another slot plays equip and no unequip",
		heard.only(cfg.equip, SoundTests.UI_BUS), heard.text())
	heard.clear()
	window.swap_slots(1, 2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "swapping two filled slots plays equip and no unequip",
		heard.only(cfg.equip, SoundTests.UI_BUS), heard.text())
	heard.clear()
	window.swap_slots(2, 3)
	await host.get_tree().process_frame
	TestFixtures.check(res, "swapping a filled slot with an empty one plays equip and no unequip",
		heard.only(cfg.equip, SoundTests.UI_BUS), heard.text())
	heard.clear()
	window.remove_slot(3)
	await host.get_tree().process_frame
	TestFixtures.check(res, "emptying a slot plays unequip on UI", heard.only(cfg.unequip, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	window.remove_slot(3)
	await host.get_tree().process_frame
	TestFixtures.check(res, "emptying an empty slot plays nothing",
		heard.hits(cfg.equip) == 0 and heard.hits(cfg.unequip) == 0, heard.text())
	var placed_row: DispatchRosterItem = GuiFixtures.roster_row(window.roster_panel(), uids[0])
	var placed_found: bool = placed_row != null
	heard.clear()
	if placed_found:
		placed_row.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "pressing the roster row of a placed merc frees the slot and plays unequip",
		placed_found and window.filled_count() == 0 and heard.hits(cfg.unequip) == 1
		and heard.hits(cfg.equip) == 0, "filled %d, %s" % [window.filled_count(), heard.text()])
	for slot: int in 3:
		window.place(uids[2 + slot], slot)
	await host.get_tree().process_frame
	heard.clear()
	window.clear_team()
	await host.get_tree().process_frame
	TestFixtures.check(res, "clearing a team of three plays unequip once", heard.only(cfg.unequip, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	window.clear_team()
	await host.get_tree().process_frame
	TestFixtures.check(res, "clearing an empty team plays nothing",
		heard.hits(cfg.equip) == 0 and heard.hits(cfg.unequip) == 0, heard.text())
	heard.clear()
	window.optimize()
	await host.get_tree().process_frame
	TestFixtures.check(res, "optimize over an empty team plays equip once",
		window.filled_count() >= 2 and heard.only(cfg.equip, SoundTests.UI_BUS),
		"filled %d, %s" % [window.filled_count(), heard.text()])
	window.queue_free()
	GuiFrameStack.clear()
	await host.get_tree().process_frame
	heard.clear()
	var reopened: DispatchWindow = await SoundTests._dispatch_window(host)
	TestFixtures.check(res, "a window opened after a team was built plays no equip or unequip",
		reopened != null and heard.hits(cfg.equip) == 0 and heard.hits(cfg.unequip) == 0, heard.text())
	if reopened != null:
		reopened.queue_free()
	GuiFrameStack.clear()


#Every notification cue plays at NOTICE_DB, about 75 percent linear volume; a postings row chimes once per day.
static func _case_notice_level(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	NotificationCenter.reset()
	await SoundTests._drain(host, heard)
	GameSfx.play_notice(_notice(NotificationData.TYPE_LOAN_OFFER, NotificationData.Urgency.INFORMATIONAL))
	await host.get_tree().process_frame
	TestFixtures.check(res, "an informational notice plays message_basic at -2.5 dB",
		heard.only(cfg.message_basic, SoundTests.EVENT_BUS) and is_equal_approx(heard.volume_of(cfg.message_basic), -2.5)
			and is_equal_approx(float(AudioManager.last.get("volume_db", 0.0)), GameSfx.NOTICE_DB),
		"%s; volumes %s" % [heard.text(), str(heard.volumes)])
	heard.clear()
	GameSfx.play_notice(_notice(NotificationData.TYPE_LOAN_OFFER, NotificationData.Urgency.IMPORTANT))
	GameSfx.play_notice(_notice(NotificationData.TYPE_LOAN_OFFER, NotificationData.Urgency.URGENT))
	GameSfx.play_notice(_notice(NotificationData.TYPE_STOCK_MOVE, NotificationData.Urgency.INFORMATIONAL,
		_stock_snap(4.2)))
	await host.get_tree().process_frame
	var loud: Array[String] = []
	for i: int in heard.size():
		if not is_equal_approx(heard.volumes[i], GameSfx.NOTICE_DB):
			loud.append("%s at %.1f dB" % [heard.streams[i].resource_path.get_file(), heard.volumes[i]])
	TestFixtures.check(res, "alert_neutral, alert_bad and alert_positive notices all play at NOTICE_DB",
		heard.size() == 3 and heard.hits(cfg.alert_neutral) == 1 and heard.hits(cfg.alert_bad) == 1
			and heard.hits(cfg.alert_positive) == 1 and loud.is_empty(),
		"%s; %s" % [heard.text(), TestFixtures.detail(loud, 3, "cues")])
	heard.clear()
	var day: int = TrynnCalendar.day_index(CampaignClock.now())
	var row: NotificationData = NotificationCenter.add_postings(day, 2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a new postings row chimes message_basic at NOTICE_DB and never new_contract",
		row != null and heard.only(cfg.message_basic, SoundTests.EVENT_BUS)
		and is_equal_approx(heard.volumes[0], GameSfx.NOTICE_DB)
			and heard.hits(cfg.new_contract) == 0,
		"%s; volumes %s" % [heard.text(), str(heard.volumes)])
	heard.clear()
	var same: NotificationData = NotificationCenter.add_postings(day, 3)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a second posting the same day raises the row's count without a second chime",
		row != null and same == row and int(row.snap.get("count", 0)) == 5 and heard.size() == 0,
		"count %s; %s" % [str(row.snap.get("count", "none")) if row != null else "no row", heard.text()])
	NotificationCenter.reset()
	await SoundTests._drain(host, heard)


#The kind of news decides before the urgency: urgent good news still chimes alert_positive.
static func _case_notice_order(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var urgent: int = NotificationData.Urgency.URGENT
	var stock: StringName = NotificationData.TYPE_STOCK_MOVE
	var loan: StringName = NotificationData.TYPE_LOAN_OFFER
	var rising: SoundLibrary = GameSfx.notice_library(_notice(stock, urgent, _stock_snap(6.0)))
	var offer: SoundLibrary = GameSfx.notice_library(_notice(loan, urgent))
	TestFixtures.check(res, "an urgent rising stock move plays alert_positive and an urgent loan offer alert_bad",
		rising == cfg.alert_positive and offer == cfg.alert_bad,
		"%s, %s" % [SoundTests._name_of(rising), SoundTests._name_of(offer)])
	var falling: SoundLibrary = GameSfx.notice_library(_notice(stock, urgent, _stock_snap(-6.0)))
	var refused: SoundLibrary = GameSfx.notice_library(_notice(loan, urgent, {"approved": false}))
	var lifted: SoundLibrary = GameSfx.notice_library(_notice(stock, NotificationData.Urgency.IMPORTANT, _stock_snap(3.0)))
	TestFixtures.check(res, "urgent bad news plays alert_bad and important good news alert_positive",
		falling == cfg.alert_bad and refused == cfg.alert_bad and lifted == cfg.alert_positive,
		"%s, %s, %s" % [SoundTests._name_of(falling), SoundTests._name_of(refused), SoundTests._name_of(lifted)])
	NotificationCenter.reset()
	await SoundTests._drain(host, heard)
	NotificationCenter.push(stock, 0, _stock_snap(5.0), urgent)
	await host.get_tree().process_frame
	TestFixtures.check(res, "an urgent rising stock push plays alert_positive on Sound Effects",
		heard.only(cfg.alert_positive, SoundTests.EVENT_BUS), heard.text())
	NotificationCenter.reset()
	await SoundTests._drain(host, heard)


#A fly with its cue off still asks the HUD to fly the notes but stays silent; only money_fly_cued plays money.
static func _case_fly_cue(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	await SoundTests._drain(host, heard)
	var flights: Array[int] = []
	var on_fly: Callable = func(amount: int) -> void: flights.append(amount)
	GameState.money_fly_requested.connect(on_fly)
	GameState.fly_money(50, false)
	_tick_out(host)
	await host.get_tree().process_frame
	var quiet_size: int = heard.size()
	var quiet_text: String = heard.text()
	heard.clear()
	GameState.fly_money(50)
	var cued_ok: bool = await _fly_heard(host, heard, 50)
	GameState.money_fly_requested.disconnect(on_fly)
	TestFixtures.check(res, "a fly with the cue off plays nothing and a cued fly plays money, and both still fly",
		quiet_size == 0 and cued_ok and flights.size() == 2 and flights[0] == 50
			and flights[1] == 50,
		"%s; %s; flights %s" % [quiet_text, heard.text(), str(flights)])
	heard.clear()
	GameState.money_fly_requested.emit(40)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a bare money_fly_requested without money_fly_cued plays nothing", heard.size() == 0,
		heard.text())
	heard.clear()
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await SoundTests._drain(host, heard)
	var counter: MoneyMenu = hud.bottom_bar.money_menu()
	GameState.fly_money(5)
	var ticking: bool = counter.is_ticking()
	counter._process(MoneyFly.DURATION)
	_land_others(host, counter)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a cued fly of five ticks the HUD counter with five money sounds and no launch cue",
		ticking and heard.size() == 5 and heard.hits(cfg.money) == 5, heard.text())
	hud.queue_free()
	await SoundTests._drain(host, heard)


#One graph_draw texture follows the pointer: the pitch bends on the live player, graph_scrub_end or the idle timer
#fades it out, a pick that runs out hands over to a new pick, and an empty library keeps it silent.
static func _case_graph_scrub(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	await SoundTests._drain(host, heard)
	AudioManager.stop_all()
	GameSfx.graph_scrub(0.0)
	var player: AudioStreamPlayer = GameSfx.scrub_player()
	TestFixtures.check(res, "a scrub at the left edge starts one graph_draw on Sound Effects at pitch 0.95",
		heard.only(cfg.graph_draw, SoundTests.EVENT_BUS) and heard.pitch_is(GameSfx.SCRUB_PITCH_LOW) and player != null
			and is_equal_approx(player.pitch_scale, 0.95),
		"%s; %s" % [heard.text(), SoundTests._player_text(player)])
	GameSfx.graph_scrub(1.0)
	var same: AudioStreamPlayer = GameSfx.scrub_player()
	TestFixtures.check(res, "a scrub at the right edge bends the same player to 1.05 without a second start",
		heard.size() == 1 and player != null and same == player and is_equal_approx(same.pitch_scale, 1.05),
		"%s; %s" % [heard.text(), SoundTests._player_text(same)])
	GameSfx.graph_scrub(0.5)
	var mid: float = player.pitch_scale if player != null else 0.0
	GameSfx.graph_scrub(-3.0)
	var under: float = player.pitch_scale if player != null else 0.0
	GameSfx.graph_scrub(7.0)
	var over: float = player.pitch_scale if player != null else 0.0
	TestFixtures.check(res, "the scrub pitch runs linearly across the plot and clamps outside it",
		is_equal_approx(mid, 1.0) and is_equal_approx(under, 0.95) and is_equal_approx(over, 1.05)
			and heard.size() == 1 and GameSfx.scrub_player() == player,
		"%.3f, %.3f, %.3f; %s" % [mid, under, over, heard.text()])
	GameSfx.graph_scrub_end()
	var was_fading: bool = AudioManager.fading(player)
	var forgot: bool = GameSfx.scrub_player() == null
	var fade: Tween = AudioManager.fade_of(player)
	if fade != null:
		fade.custom_step(0.2)
	TestFixtures.check(res, "graph_scrub_end fades the scrub, custom_step(0.2) stops it and scrub_player() is null",
		was_fading and forgot and fade != null and player != null and not player.playing
			and GameSfx.scrub_player() == null,
		"fading %s; %s" % [was_fading, SoundTests._player_text(player)])
	await SoundTests._drain(host, heard)
	GameSfx.graph_scrub(0.25)
	var idle: AudioStreamPlayer = GameSfx.scrub_player()
	await host.get_tree().create_timer(GameSfx.SCRUB_IDLE_SECONDS + 0.1).timeout
	TestFixtures.check(res, "a scrub that gets no new point for SCRUB_IDLE_SECONDS ends on its own",
		idle != null and GameSfx.scrub_player() == null and (AudioManager.fading(idle) or not idle.playing)
			and heard.only(cfg.graph_draw, SoundTests.EVENT_BUS),
		"%s; %s" % [SoundTests._player_text(idle), heard.text()])
	AudioManager.stop_all()
	await SoundTests._drain(host, heard)
	GameSfx.graph_scrub(0.5)
	var first: AudioStreamPlayer = GameSfx.scrub_player()
	if first != null:
		first.stop()
		first.finished.emit()
	var next: AudioStreamPlayer = GameSfx.scrub_player()
	TestFixtures.check(res, "a scrub pick that runs out hands over to a new graph_draw pick at the same pitch",
		first != null and next != null and next.playing and is_equal_approx(next.pitch_scale, 1.0)
			and heard.size() == 2 and heard.hits(cfg.graph_draw) == 2,
		"%s; %s" % [SoundTests._player_text(next), heard.text()])
	GameSfx.graph_scrub_end()
	AudioManager.stop_all()
	await SoundTests._drain(host, heard)
	var saved: SoundLibrary = GameSfx.config.graph_draw
	GameSfx.config.graph_draw = SoundLibrary.new()
	GameSfx.graph_scrub(0.5)
	var empty_player: AudioStreamPlayer = GameSfx.scrub_player()
	GameSfx.config.graph_draw = null
	GameSfx.graph_scrub(0.5)
	var null_player: AudioStreamPlayer = GameSfx.scrub_player()
	GameSfx.config.graph_draw = saved
	await host.get_tree().process_frame
	TestFixtures.check(res, "a scrub with an empty or missing graph_draw library plays nothing",
		empty_player == null and null_player == null and heard.size() == 0, heard.text())
	GameSfx.graph_scrub_end()
	heard.clear()


#Hovering across a chart drives the scrub: the left of the plot reads low and the right high, moves inside one
#point's bucket leave it alone, and hide_tip or the pointer leaving ends it.
static func _case_chart_scrub(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var chart: LineChart = (load(CHART_SCENE) as PackedScene).instantiate() as LineChart
	chart.tween_seconds = 0.0
	chart.custom_minimum_size = Vector2(400.0, 200.0)
	host.add_child(chart)
	chart.size = Vector2(400.0, 200.0)
	await host.get_tree().process_frame
	chart.set_series(_series(["cash"], 2))
	AudioManager.stop_all()
	await SoundTests._drain(host, heard)
	var plot: Rect2 = chart.plot_rect()
	var mid_y: float = plot.get_center().y
	chart.hover_at(Vector2(plot.position.x + 4.0, mid_y))
	var left: AudioStreamPlayer = GameSfx.scrub_player()
	var low: float = left.pitch_scale if left != null else 0.0
	chart.hover_at(Vector2(plot.position.x + 40.0, mid_y))
	var inside: float = left.pitch_scale if left != null else 0.0
	chart.hover_at(Vector2(plot.end.x - 4.0, mid_y))
	var right: AudioStreamPlayer = GameSfx.scrub_player()
	var high: float = right.pitch_scale if right != null else 0.0
	TestFixtures.check(res, "hovering a chart from the left of the plot to the right raises the scrub pitch",
		left != null and right == left and low < 0.97 and high > 1.03 and heard.only(cfg.graph_draw, SoundTests.EVENT_BUS),
		"%.3f to %.3f; %s" % [low, high, heard.text()])
	TestFixtures.check(res, "pointer moves inside one point's bucket leave the scrub pitch alone",
		left != null and is_equal_approx(inside, low), "%.3f then %.3f" % [low, inside])
	chart.hide_tip()
	TestFixtures.check(res, "hide_tip on a hovered chart fades the scrub out",
		left != null and AudioManager.fading(left) and GameSfx.scrub_player() == null and chart.hovered_index() == -1,
		SoundTests._player_text(left))
	chart.hover_at(Vector2(plot.position.x + 4.0, mid_y))
	var again: AudioStreamPlayer = GameSfx.scrub_player()
	chart.notification(Control.NOTIFICATION_MOUSE_EXIT)
	TestFixtures.check(res, "the pointer leaving a hovered chart ends the scrub",
		again != null and AudioManager.fading(again) and GameSfx.scrub_player() == null and chart.hovered_index() == -1,
		SoundTests._player_text(again))
	chart.queue_free()
	await host.get_tree().process_frame
	AudioManager.stop_all()
	heard.clear()
