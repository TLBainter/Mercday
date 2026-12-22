class_name SoundUiTests

#The UiSfx button layer: default and override clicks, hover gating, replay and pitch, disabled cues,
#custom hooks and the stepper and tier dialog ticks. Run with the sound-ui-tests harness flag.

const GRID_BUTTON_SCENE: String = "res://Scenes/GUI/Shared/GridMenuButton.tscn"
const BEVEL_SCENE: String = "res://Scenes/GUI/Shared/BevelButton.tscn"
const TIER_SCENE: String = "res://Scenes/GUI/Subscription/SubscriptionTree.tscn"
#A tier dialog hold slice a little over 1 / HOLD_RATE seconds, so each slice steps exactly once.
const TIER_SLICE: float = 0.17
const STAR_PICKER_SCENE: String = "res://Scenes/GUI/Shared/StarRangePicker.tscn"
const BELL_SCENE: String = "res://Scenes/GUI/Notifications/NotificationBell.tscn"
#Custom clickable controls that opt in to the UiSfx hook through a no-arg pressed signal.
const HOOK_SCENES: Array[String] = [
	"res://Scenes/GUI/Contracts/TeamSlot.tscn",
	STAR_PICKER_SCENE,
	BELL_SCENE,
	"res://Scenes/GUI/Subscription/SubscriptionTree.tscn",
]
const STEPPER_SCENE: String = "res://Scenes/GUI/Shared/QuantityStepper.tscn"
const PAYROLL_STEPPER_SCENE: String = "res://Scenes/GUI/Finance/Payroll/PayrollStepper.tscn"


#A plain Button carrying the click_sfx and hover_sfx properties UiSfx reads.
class SfxProbe extends Button:
	var click_sfx: SoundLibrary = null
	var hover_sfx: SoundLibrary = null


#A plain Control that opts in to the UiSfx hook with a no-arg pressed and a no-arg sfx_hovered.
class HookProbe extends Control:
	signal pressed
	signal sfx_hovered

	func press() -> void:
		pressed.emit()

	func hover() -> void:
		sfx_hovered.emit()


#A Control whose pressed carries an argument, which keeps it out of the UiSfx hook.
class ArgProbe extends Control:
	signal pressed(value: int)

	func press(value: int) -> void:
		pressed.emit(value)


static func run(host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	var heard := SoundTests.PlayLog.new()
	AudioManager.played.connect(heard.record)
	SoundTests._fresh()
	await SoundTests._drain(host, heard)
	await _case_default_click(res, host, heard)
	await _case_big_button(res, host, heard)
	await _case_overrides(res, host, heard)
	await _case_hover_gate(res, host, heard)
	await _case_hover_replay(res, host, heard)
	await _case_slid_hover(res, host, heard)
	await _case_notice_replay(res, host, heard)
	await _case_hover_cue(res, host, heard)
	await _case_generic_hook(res, host, heard)
	await _case_disabled_press(res, host, heard)
	await _case_disabled_push(res, host, heard)
	await _case_hover_pitch(res, host, heard)
	_case_hover_set(res, host, heard)
	await _case_disabled_hover(res, host, heard)
	await _case_step_reject(res, host, heard)
	await _case_custom_hooks(res, host, heard)
	await _case_star_hover(res, host, heard)
	await _case_block_reject(res, host, heard)
	await _case_pitch(res, host, heard)
	await _case_upgrade_dialog(res, host, heard)
	await _case_stepper_steps(res, host, heard)
	await _case_payroll_steps(res, host, heard)
	await _case_tier_hold(res, host, heard)
	AudioManager.stop_all()
	AudioManager.played.disconnect(heard.record)
	return TestFixtures.summarize(res, "SOUND UI")


#Waits out the hover window so the pointer counts as still.
static func _stale_pointer(host: Node) -> void:
	await TestFixtures.frames(host, UiSfx.HOVER_FRAMES + 2)


static func _hover_pitch_ok(pitch: float) -> bool:
	return pitch >= UiSfx.HOVER_PITCH_LOW and pitch <= UiSfx.HOVER_PITCH_HIGH


#A full click: press down, pressed, release.
static func _click(button: BaseButton) -> void:
	button.button_down.emit()
	button.pressed.emit()
	button.button_up.emit()


static func _case_default_click(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var button := Button.new()
	host.add_child(button)
	TestFixtures.check(res, "a Button entering the tree carries the hook mark of its own id",
		button.get_meta(UiSfx.HOOK_META, 0) == button.get_instance_id(),
		str(button.get_meta(UiSfx.HOOK_META, 0)))
	TestFixtures.check(res, "a plain Button clicks and hovers with the config defaults",
		UiSfx.click_library(button) == cfg.click and UiSfx.hover_library(button) == cfg.hover,
		"%s, %s" % [SoundTests._name_of(UiSfx.click_library(button)), SoundTests._name_of(UiSfx.hover_library(button))])
	heard.clear()
	button.pressed.emit()
	button.pressed.emit()
	button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "three presses in one frame play one click on UI at pitch 1",
		heard.only(cfg.click, SoundTests.UI_BUS) and heard.pitch_is(1.0), heard.text())
	var copy: Button = button.duplicate() as Button
	host.add_child(copy)
	TestFixtures.check(res, "a duplicated Button is hooked again under its own id",
		copy.get_meta(UiSfx.HOOK_META, 0) == copy.get_instance_id(),
		"mark %s, id %d" % [str(copy.get_meta(UiSfx.HOOK_META, 0)), copy.get_instance_id()])
	heard.clear()
	copy.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the duplicate clicks", heard.only(cfg.click, SoundTests.UI_BUS), heard.text())
	var box := CheckBox.new()
	host.add_child(box)
	heard.clear()
	box.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "any BaseButton kind clicks, a CheckBox too", heard.only(cfg.click, SoundTests.UI_BUS),
		heard.text())
	var loose := Button.new()
	heard.clear()
	loose.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a Button outside the tree is not hooked and stays silent",
		loose.get_meta(UiSfx.HOOK_META, 0) == 0 and heard.size() == 0, heard.text())
	loose.free()
	button.queue_free()
	copy.queue_free()
	box.queue_free()


static func _case_big_button(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var tile: GridMenuButton = (load(GRID_BUTTON_SCENE) as PackedScene).instantiate() as GridMenuButton
	host.add_child(tile)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a GridMenuButton carries big_button_click as its click_sfx",
		tile.click_sfx == cfg.big_button_click and UiSfx.click_library(tile) == cfg.big_button_click,
		"%s, %s" % [SoundTests._name_of(tile.click_sfx), SoundTests._name_of(UiSfx.click_library(tile))])
	TestFixtures.check(res, "a GridMenuButton keeps the default hover", UiSfx.hover_library(tile) == cfg.hover,
		SoundTests._name_of(UiSfx.hover_library(tile)))
	var marker: HintMarker = HintMarker.new()
	host.add_child(marker)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a HintMarker clicks with mercdave_click and hovers with mercdave_hover",
		UiSfx.click_library(marker) == cfg.mercdave_click and UiSfx.hover_library(marker) == cfg.mercdave_hover,
		"%s, %s" % [SoundTests._name_of(UiSfx.click_library(marker)), SoundTests._name_of(UiSfx.hover_library(marker))])
	marker.queue_free()
	heard.clear()
	tile.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "pressing a menu tile plays a big button click on UI, not the plain click",
		heard.only(cfg.big_button_click, SoundTests.UI_BUS) and heard.hits(cfg.click) == 0, heard.text())
	tile.queue_free()
	var hud: GameHUD = GuiHudTests.spawn_hud(host)
	await host.get_tree().process_frame
	var bazaar: GridMenuButton = hud.button_of(&"bazaar")
	TestFixtures.check(res, "the HUD's bazaar tile clicks with big_button_click",
		bazaar != null and UiSfx.click_library(bazaar) == cfg.big_button_click,
		"tile %s, %s" % [str(bazaar), SoundTests._name_of(UiSfx.click_library(bazaar)) if bazaar != null else "-"])
	heard.clear()
	UiSfx.note_pointer()
	if bazaar != null:
		bazaar.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a HUD tile hovers with the default hover once the pointer moves",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	hud.queue_free()
	await _stale_pointer(host)
	heard.clear()


static func _case_overrides(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var button := Button.new()
	host.add_child(button)
	UiSfx.override_click(button, cfg.money)
	heard.clear()
	button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a click override plays its own library on UI",
		UiSfx.click_library(button) == cfg.money and heard.only(cfg.money, SoundTests.UI_BUS), heard.text())
	UiSfx.override_click(button, null)
	heard.clear()
	button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a null click override silences the button",
		UiSfx.click_library(button) == null and heard.size() == 0, heard.text())
	UiSfx.clear_overrides(button)
	heard.clear()
	button.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "clear_overrides restores the default click",
		UiSfx.click_library(button) == cfg.click and heard.only(cfg.click, SoundTests.UI_BUS), heard.text())
	var probe := SfxProbe.new()
	probe.click_sfx = cfg.permit
	host.add_child(probe)
	heard.clear()
	probe.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a button's own click_sfx property plays in place of the default",
		UiSfx.click_library(probe) == cfg.permit and heard.only(cfg.permit, SoundTests.UI_BUS), heard.text())
	probe.click_sfx = null
	TestFixtures.check(res, "a null click_sfx property falls back to the default click",
		UiSfx.click_library(probe) == cfg.click, SoundTests._name_of(UiSfx.click_library(probe)))
	probe.click_sfx = cfg.permit
	UiSfx.override_click(probe, cfg.reject)
	TestFixtures.check(res, "an override wins over the click_sfx property",
		UiSfx.click_library(probe) == cfg.reject, SoundTests._name_of(UiSfx.click_library(probe)))
	host.remove_child(probe)
	TestFixtures.check(res, "an override is dropped when its button leaves the tree",
		UiSfx.click_library(probe) == cfg.permit, SoundTests._name_of(UiSfx.click_library(probe)))
	probe.free()
	var bevel: BevelButton = (load(BEVEL_SCENE) as PackedScene).instantiate() as BevelButton
	host.add_child(bevel)
	var plain: bool = UiSfx.click_library(bevel) == cfg.click and UiSfx.hover_library(bevel) == cfg.hover
	bevel.click_sfx = cfg.equip
	bevel.hover_sfx = cfg.unequip
	heard.clear()
	bevel.pressed.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a BevelButton clicks the default until its click_sfx and hover_sfx are set",
		plain and UiSfx.hover_library(bevel) == cfg.unequip and heard.only(cfg.equip, SoundTests.UI_BUS),
		"default %s, heard %s" % [plain, heard.text()])
	button.queue_free()
	bevel.queue_free()


static func _case_hover_gate(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var button := Button.new()
	host.add_child(button)
	await _stale_pointer(host)
	heard.clear()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a hover under a still pointer stays silent", heard.size() == 0, heard.text())
	UiSfx.note_pointer()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a hover right after pointer motion plays a hover cue on UI between 0.95 and 1.05",
		heard.only(cfg.hover, SoundTests.UI_BUS) and _hover_pitch_ok(heard.pitches[0]), heard.text())
	await _stale_pointer(host)
	heard.clear()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the pointer counts as still again after HOVER_FRAMES frames", heard.size() == 0,
		heard.text())
	button.disabled = true
	UiSfx.note_pointer()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a disabled button never plays the default hover", heard.hits(cfg.hover) == 0,
		heard.text())
	button.disabled = false
	heard.clear()
	UiSfx.override_hover(button, cfg.permit)
	UiSfx.note_pointer()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a hover override replaces the default hover", heard.only(cfg.permit, SoundTests.UI_BUS),
		heard.text())
	UiSfx.override_hover(button, null)
	heard.clear()
	UiSfx.note_pointer()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a null hover override silences the hover",
		UiSfx.hover_library(button) == null and heard.size() == 0, heard.text())
	UiSfx.clear_overrides(button)
	await _stale_pointer(host)
	heard.clear()
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(1270.0, 710.0)
	host.get_viewport().push_input(motion)
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a mouse motion event through the viewport opens the hover gate",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	button.queue_free()
	await _stale_pointer(host)
	heard.clear()


#A left mouse button event, down or up.
static func _left_press(down: bool) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = down
	return click


#A point local to control, in the canvas space UiSfx._input reads event positions in.
static func _point_in(control: Control, local: Vector2) -> Vector2:
	return control.get_global_transform_with_canvas() * local


#One pointer step as push_input reports it: the exit of from, the enter of to, then a motion event at the given point.
static func _cross(from: Control, to: Control, at: Vector2) -> void:
	UiSfx.note_pointer()
	if from != null:
		from.mouse_exited.emit()
	if to != null:
		to.mouse_entered.emit()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	UiSfx._input(motion)


#A hooked button with a hooked child button inside its rect: crossing the child and back replays no parent hover.
static func _case_hover_replay(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var layer := CanvasLayer.new()
	layer.layer = 128
	host.add_child(layer)
	var outer := Button.new()
	outer.position = Vector2(400.0, 300.0)
	outer.size = Vector2(120.0, 60.0)
	layer.add_child(outer)
	var inner := Button.new()
	inner.position = Vector2(80.0, 12.0)
	inner.size = Vector2(30.0, 30.0)
	outer.add_child(inner)
	UiSfx.override_hover(inner, cfg.permit)
	await _stale_pointer(host)
	heard.clear()
	var face: Vector2 = _point_in(outer, Vector2(10.0, outer.size.y * 0.5))
	var away: Vector2 = _point_in(outer, Vector2(-60.0, -60.0))
	_cross(null, outer, face)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the pointer entering a hooked button from outside plays its hover once",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	heard.clear()
	_cross(outer, inner, _point_in(inner, inner.size * 0.5))
	await host.get_tree().process_frame
	TestFixtures.check(res, "moving onto a hooked child button plays only the child's hover",
		heard.only(cfg.permit, SoundTests.UI_BUS), heard.text())
	heard.clear()
	_cross(inner, outer, face)
	await host.get_tree().process_frame
	TestFixtures.check(res, "coming back off the child inside the parent's rect replays no parent hover",
		heard.size() == 0, heard.text())
	_cross(outer, null, away)
	await host.get_tree().process_frame
	heard.clear()
	_cross(null, outer, face)
	await host.get_tree().process_frame
	TestFixtures.check(res, "leaving the parent's rect and coming back plays the parent's hover again",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	UiSfx.clear_overrides(inner)
	layer.queue_free()
	await _stale_pointer(host)
	heard.clear()


#A button that slides under a still pointer stays silent, then plays its hover once on the next motion inside it.
static func _case_slid_hover(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var layer := CanvasLayer.new()
	layer.layer = 128
	host.add_child(layer)
	var button := Button.new()
	button.position = Vector2(400.0, 300.0)
	button.size = Vector2(120.0, 60.0)
	layer.add_child(button)
	await _stale_pointer(host)
	var spot: Vector2 = _point_in(button, button.size * 0.5) + Vector2(0.0, 200.0)
	await EventShieldTests.hover(host, spot)
	await _stale_pointer(host)
	heard.clear()
	button.position += Vector2(0.0, 200.0)
	await TestFixtures.frames(host, 3)
	var still: int = heard.size()
	await EventShieldTests.hover(host, spot + Vector2(4.0, 0.0))
	await host.get_tree().process_frame
	var moved: bool = heard.only(cfg.hover, SoundTests.UI_BUS)
	heard.clear()
	await EventShieldTests.hover(host, spot + Vector2(8.0, 0.0))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a button slid under a still pointer plays its hover once on the next motion inside it",
		still == 0 and moved and heard.size() == 0, "still %d moved %s again %s" % [still, moved, heard.text()])
	layer.queue_free()
	await _stale_pointer(host)
	heard.clear()


#A real unread NotificationItem, built the way GuiFixtures.open_bell does: its mark-read X is the inner button.
static func _case_notice_replay(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	NotificationCenter.reset()
	var bell: NotificationBell = (load(BELL_SCENE) as PackedScene).instantiate() as NotificationBell
	host.add_child(bell)
	await host.get_tree().process_frame
	var row: NotificationData = NotificationCenter.push(NotificationData.TYPE_CONTRACT_COMPLETED, 11,
		{"name": "Replay Probe", "difficulty": 3.5, "reward": 1250})
	bell.open_panel()
	await SoundTests._drain(host, heard)
	await _stale_pointer(host)
	heard.clear()
	var panel: NotificationPanel = bell.panel()
	var card: NotificationItem = null
	if row != null and panel != null:
		card = panel.card_for(row.id)
	var mark: Button = card.mark_button() if card != null else null
	var walkable: bool = mark != null and mark.is_visible_in_tree() and not row.read
	var mark_at: Vector2 = _point_in(mark, mark.size * 0.5) if walkable else Vector2.ZERO
	if walkable:
		var mark_local: Vector2 = card.get_global_transform_with_canvas().affine_inverse() * mark_at
		walkable = Rect2(Vector2.ZERO, card.size).has_point(mark_local)
	TestFixtures.check(res, "an unread notice card shows its mark-read X inside its own rect", walkable,
		"row %s, card %s, mark %s, shown %s" % [row != null, card != null, mark != null,
		mark != null and mark.is_visible_in_tree()])
	if not walkable:
		bell.queue_free()
		NotificationCenter.reset()
		await _stale_pointer(host)
		heard.clear()
		return
	var face: Vector2 = _point_in(card, Vector2(12.0, card.size.y * 0.5))
	var away: Vector2 = _point_in(card, Vector2(-40.0, -40.0))
	_cross(null, card, face)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the pointer entering an unread notice card plays its hover once",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	heard.clear()
	_cross(card, mark, mark_at)
	await host.get_tree().process_frame
	TestFixtures.check(res, "moving onto the notice card's mark-read X plays only the X's hover",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	heard.clear()
	_cross(mark, card, face)
	await host.get_tree().process_frame
	TestFixtures.check(res, "coming back off the mark-read X onto its notice card replays no card hover",
		heard.size() == 0, heard.text())
	_cross(card, null, away)
	await host.get_tree().process_frame
	heard.clear()
	_cross(null, card, face)
	await host.get_tree().process_frame
	TestFixtures.check(res, "leaving the notice card and coming back plays its hover again",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	bell.queue_free()
	NotificationCenter.reset()
	await _stale_pointer(host)
	heard.clear()


#play_hover_cue: the default hover past a still pointer and past any hover override.
static func _case_hover_cue(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var probe := Button.new()
	host.add_child(probe)
	await _stale_pointer(host)
	heard.clear()
	UiSfx.play_hover_cue()
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_hover_cue under a still pointer plays one default hover on UI between 0.95 and 1.05",
		heard.only(cfg.hover, SoundTests.UI_BUS) and _hover_pitch_ok(heard.pitches[0]), heard.text())
	heard.clear()
	UiSfx.play_hover_cue(1.2)
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_hover_cue(1.2) plays the default hover at pitch 1.2",
		heard.only(cfg.hover, SoundTests.UI_BUS) and heard.pitch_is(1.2), heard.text())
	UiSfx.override_hover(probe, null)
	heard.clear()
	UiSfx.note_pointer()
	probe.mouse_entered.emit()
	UiSfx.play_hover_cue()
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_hover_cue plays the default hover while a null override silences the hovered control",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	UiSfx.override_hover(probe, cfg.permit)
	heard.clear()
	UiSfx.note_pointer()
	probe.mouse_entered.emit()
	UiSfx.play_hover_cue()
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_hover_cue plays the default hover beside a hover override, never the override library",
		heard.size() == 2 and heard.hits_on(cfg.hover, SoundTests.UI_BUS) == 1
		and heard.hits_on(cfg.permit, SoundTests.UI_BUS) == 1, heard.text())
	UiSfx.clear_overrides(probe)
	probe.queue_free()
	await _stale_pointer(host)
	heard.clear()


static func _case_generic_hook(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var probe := HookProbe.new()
	host.add_child(probe)
	TestFixtures.check(res, "a Control with a no-arg pressed signal is hooked",
		probe.get_meta(UiSfx.HOOK_META, 0) == probe.get_instance_id(), str(probe.get_meta(UiSfx.HOOK_META, 0)))
	heard.clear()
	probe.press()
	await host.get_tree().process_frame
	TestFixtures.check(res, "its pressed signal plays the default click on UI", heard.only(cfg.click, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	UiSfx.note_pointer()
	probe.hover()
	await host.get_tree().process_frame
	TestFixtures.check(res, "its sfx_hovered signal plays the hover on UI", heard.only(cfg.hover, SoundTests.UI_BUS),
		heard.text())
	heard.clear()
	UiSfx.note_pointer()
	probe.mouse_entered.emit()
	await host.get_tree().process_frame
	var hover: Callable = UiSfx.play_hover.bind(probe)
	TestFixtures.check(res, "sfx_hovered takes the place of mouse_entered as its hover",
		probe.sfx_hovered.is_connected(hover) and not probe.mouse_entered.is_connected(hover) and heard.size() == 0,
		heard.text())
	var arg := ArgProbe.new()
	host.add_child(arg)
	heard.clear()
	arg.press(3)
	UiSfx.note_pointer()
	arg.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a pressed signal with an argument leaves the Control unhooked",
		arg.get_meta(UiSfx.HOOK_META, 0) == 0 and heard.size() == 0, heard.text())
	probe.queue_free()
	arg.queue_free()
	await _stale_pointer(host)
	heard.clear()


static func _case_disabled_press(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var button := Button.new()
	button.disabled = true
	host.add_child(button)
	heard.clear()
	button.gui_input.emit(_left_press(true))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a left press on a disabled button plays click_disabled on the UI bus",
		heard.only(cfg.click_disabled, SoundTests.UI_BUS), heard.text())
	var kept: SoundLibrary = cfg.click_disabled
	cfg.click_disabled = null
	heard.clear()
	button.gui_input.emit(_left_press(true))
	await host.get_tree().process_frame
	cfg.click_disabled = kept
	TestFixtures.check(res, "a disabled press with click_disabled null falls back to the reject cue on the event bus",
		heard.only(cfg.reject, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	var right: InputEventMouseButton = _left_press(true)
	right.button_index = MOUSE_BUTTON_RIGHT
	button.gui_input.emit(right)
	button.gui_input.emit(_left_press(false))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a right press or a left release on a disabled button stays silent", heard.size() == 0,
		heard.text())
	button.disabled = false
	heard.clear()
	button.gui_input.emit(_left_press(true))
	await host.get_tree().process_frame
	TestFixtures.check(res, "a left press on an enabled button plays neither click_disabled nor reject",
		heard.size() == 0, heard.text())
	button.queue_free()


#A real press pushed through the viewport onto a disabled button on the top canvas layer.
static func _case_disabled_push(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var layer := CanvasLayer.new()
	layer.layer = 128
	host.add_child(layer)
	var button := Button.new()
	button.disabled = true
	button.position = Vector2(40.0, 40.0)
	button.size = Vector2(120.0, 40.0)
	layer.add_child(button)
	await host.get_tree().process_frame
	heard.clear()
	var at: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	var down: InputEventMouseButton = _left_press(true)
	down.position = at
	down.global_position = at
	host.get_viewport().push_input(down, true)
	var up: InputEventMouseButton = _left_press(false)
	up.position = at
	up.global_position = at
	host.get_viewport().push_input(up, true)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a real left press pushed onto a disabled button plays click_disabled on the UI bus",
		heard.only(cfg.click_disabled, SoundTests.UI_BUS), heard.text())
	layer.queue_free()
	await _stale_pointer(host)
	heard.clear()


static func _case_hover_pitch(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var button := Button.new()
	host.add_child(button)
	heard.clear()
	for _i: int in 20:
		UiSfx.note_pointer()
		button.mouse_entered.emit()
		await host.get_tree().process_frame
	var inside: bool = heard.size() == 20 and heard.hits(cfg.hover) == 20
	var varied: bool = false
	for pitch: float in heard.pitches:
		inside = inside and _hover_pitch_ok(pitch)
		varied = varied or not is_equal_approx(pitch, 1.0)
	TestFixtures.check(res, "twenty hovers land between 0.95 and 1.05 and do not all sit at 1.0", inside and varied,
		heard.text())
	button.queue_free()
	await _stale_pointer(host)
	heard.clear()


static func _case_hover_set(res: Dictionary, _host: Node, _heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var held: int = cfg.hover_disabled.sounds.size() if cfg.hover_disabled != null else 0
	TestFixtures.check(res, "the hover_disabled slot holds one stream", held == 1,
		"%s with %d streams" % [SoundTests._name_of(cfg.hover_disabled), held])
	var hover: SoundLibrary = load(SoundTests.LIBRARY_DIR + "hover.tres") as SoundLibrary
	var names: PackedStringArray = PackedStringArray()
	if hover != null:
		for stream: AudioStream in hover.sounds:
			names.append("null" if stream == null else stream.resource_path.get_file())
	var joined: String = ", ".join(names)
	TestFixtures.check(res, "the hover library holds four streams", names.size() == 4, joined)


static func _case_disabled_hover(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var button := Button.new()
	button.disabled = true
	host.add_child(button)
	heard.clear()
	UiSfx.note_pointer()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a disabled button plays hover_disabled once on the UI bus",
		heard.only(cfg.hover_disabled, SoundTests.UI_BUS), heard.text())
	UiSfx.override_hover(button, null)
	heard.clear()
	UiSfx.note_pointer()
	button.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a null hover override keeps a disabled button silent", heard.size() == 0, heard.text())
	button.queue_free()
	await _stale_pointer(host)
	heard.clear()


static func _case_step_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var button := Button.new()
	host.add_child(button)
	UiSfx.override_click(button, null)
	heard.clear()
	UiSfx.play_step(button)
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_step plays the default click even when an override silences the button",
		heard.only(cfg.click, SoundTests.UI_BUS), heard.text())
	UiSfx.clear_overrides(button)
	heard.clear()
	UiSfx.play_click(button)
	UiSfx.reject_press(button)
	await host.get_tree().process_frame
	TestFixtures.check(res, "reject_press after the click drops the click and plays the reject cue",
		heard.only(cfg.reject, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	UiSfx.reject_press(button)
	UiSfx.play_click(button)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a click after reject_press in the same frame stays dropped",
		heard.only(cfg.reject, SoundTests.EVENT_BUS), heard.text())
	heard.clear()
	UiSfx.play_click(button)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the next frame clicks again", heard.only(cfg.click, SoundTests.UI_BUS), heard.text())
	heard.clear()
	button.pressed.emit()
	UiSfx.reject_press()
	await host.get_tree().process_frame
	TestFixtures.check(res, "reject_press with no control drops the default click",
		heard.only(cfg.reject, SoundTests.EVENT_BUS), heard.text())
	button.queue_free()


static func _case_custom_hooks(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var missed: Array[String] = []
	var nodes: Array[Control] = []
	for path: String in HOOK_SCENES:
		var node: Control = (load(path) as PackedScene).instantiate() as Control
		host.add_child(node)
		nodes.append(node)
		if node.get_meta(UiSfx.HOOK_META, 0) != node.get_instance_id():
			missed.append(path.get_file())
	TestFixtures.check(res, "the custom clickable controls carry the UiSfx hook", missed.is_empty(),
		TestFixtures.detail(missed, HOOK_SCENES.size(), "scenes"))
	var slot: Control = nodes[0]
	var picker: Control = nodes[1]
	await _stale_pointer(host)
	heard.clear()
	UiSfx.note_pointer()
	slot.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a team slot hovers through sfx_hovered outside a drag",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	heard.clear()
	UiSfx.note_pointer()
	picker.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the star picker never hovers", UiSfx.hover_library(picker) == null and heard.size() == 0,
		heard.text())
	for node: Control in nodes:
		node.queue_free()
	await _stale_pointer(host)
	heard.clear()


#The picker x of the left or the right half of a star, two pixels in from the star edge.
static func _star_half_x(picker: StarRangePicker, row: int, star: int, right_half: bool) -> float:
	var left: float = picker._stars_x(row) + float(star - 1) * (picker._star_px() + picker._star_gap())
	return left + (picker._star_px() - 2.0 if right_half else 2.0)


static func _star_motion_at(x: float) -> InputEventMouseMotion:
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(x, 4.0)
	return motion


static func _case_star_hover(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var picker: StarRangePicker = (load(STAR_PICKER_SCENE) as PackedScene).instantiate() as StarRangePicker
	host.add_child(picker)
	await SoundTests._drain(host, heard)
	await _stale_pointer(host)
	var min_row: int = StarRangePicker.ROW_MIN
	var max_row: int = StarRangePicker.ROW_MAX
	picker._gui_input(_star_motion_at(_star_half_x(picker, min_row, 1, false)))
	await host.get_tree().process_frame
	TestFixtures.check(res, "pointer motion onto a star plays one hover cue on the UI bus with a stale pointer",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	TestFixtures.check(res, "the star hover cue pitch sits between HOVER_PITCH_LOW and HOVER_PITCH_HIGH",
		heard.size() == 1 and _hover_pitch_ok(heard.pitches[0]), heard.text())
	heard.clear()
	picker._gui_input(_star_motion_at(_star_half_x(picker, min_row, 1, true)))
	await host.get_tree().process_frame
	TestFixtures.check(res, "motion to the other half of the same star plays nothing",
		heard.size() == 0, heard.text())
	picker._gui_input(_star_motion_at(_star_half_x(picker, min_row, 1, false)))
	await host.get_tree().process_frame
	TestFixtures.check(res, "motion back to the first half of the same star plays nothing",
		heard.size() == 0, heard.text())
	picker._gui_input(_star_motion_at(_star_half_x(picker, min_row, 2, false)))
	await host.get_tree().process_frame
	TestFixtures.check(res, "motion onto the next star plays one hover cue on the UI bus",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	heard.clear()
	picker._gui_input(_star_motion_at(picker._stars_x(min_row) * 0.5))
	await host.get_tree().process_frame
	TestFixtures.check(res, "motion onto the row label plays nothing", heard.size() == 0, heard.text())
	picker._gui_input(_star_motion_at(_star_half_x(picker, min_row, 2, true)))
	await host.get_tree().process_frame
	TestFixtures.check(res, "motion from the row label back onto a star plays one hover cue",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	heard.clear()
	picker._gui_input(_star_motion_at(_star_half_x(picker, max_row, 2, false)))
	await host.get_tree().process_frame
	TestFixtures.check(res, "the same star number on the other row plays one hover cue",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	heard.clear()
	picker.notification(Control.NOTIFICATION_MOUSE_EXIT)
	picker._gui_input(_star_motion_at(_star_half_x(picker, max_row, 2, true)))
	await host.get_tree().process_frame
	TestFixtures.check(res, "leaving the picker resets the star so the next entry plays one hover cue",
		heard.only(cfg.hover, SoundTests.UI_BUS), heard.text())
	picker.queue_free()
	await SoundTests._drain(host, heard)


static func _case_block_reject(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var plan_was: int = SubscriptionManager.plan()
	var tiers_was: Dictionary = SubscriptionManager.tiers().duplicate()
	SubscriptionManager.set_state(SubscriptionManager.Plan.PRO, {})
	var tree: UpgradeTree = (load(TIER_SCENE) as PackedScene).instantiate() as UpgradeTree
	host.add_child(tree)
	tree.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await host.get_tree().process_frame
	var id: String = ""
	for key: String in tree.canvas().block_ids():
		if key != SubscriptionTreeConfig.ROOT_ID and not tree.canvas().block(key).is_usable():
			id = key
			break
	var dim: TreeNodeTile = tree.canvas().block(id)
	var base: TreeNodeTile = tree.canvas().block(SubscriptionTreeConfig.ROOT_ID)
	await SoundTests._drain(host, heard)
	var caught: Array[String] = []
	dim.pressed_block.connect(func(pressed_id: String) -> void: caught.append(pressed_id))
	heard.clear()
	dim.press()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a dimmed module press plays the Bad Click cue on the UI bus",
		heard.only(cfg.click_disabled, SoundTests.UI_BUS), heard.text())
	TestFixtures.check(res, "a dimmed module press opens nothing and leaves the event bus silent",
		not dim.is_usable() and caught.is_empty() and heard.buses.count(SoundTests.EVENT_BUS) == 0
		and heard.hits(cfg.reject) == 0,
		"opened %s, heard %s" % [caught, heard.text()])
	heard.clear()
	base.press()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a press on the Base module stays silent", heard.size() == 0, heard.text())
	heard.clear()
	UiSfx.note_pointer()
	dim.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a dimmed module hover plays the Bad Hover cue on the UI bus",
		heard.only(cfg.hover_disabled, SoundTests.UI_BUS), heard.text())
	heard.clear()
	UiSfx.note_pointer()
	base.mouse_entered.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a base module hover stays silent", heard.size() == 0, heard.text())
	tree.queue_free()
	SubscriptionManager.set_state(plan_was, tiers_was)


static func _case_pitch(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	TestFixtures.check(res, "pitch_for runs 0.75 at 0, 1.0 at half and 1.25 at 1",
		is_equal_approx(UiSfx.pitch_for(0.0), 0.75) and is_equal_approx(UiSfx.pitch_for(0.5), 1.0)
		and is_equal_approx(UiSfx.pitch_for(1.0), 1.25),
		"%.3f, %.3f, %.3f" % [UiSfx.pitch_for(0.0), UiSfx.pitch_for(0.5), UiSfx.pitch_for(1.0)])
	TestFixtures.check(res, "pitch_for clamps a ratio outside 0 to 1",
		is_equal_approx(UiSfx.pitch_for(-2.0), UiSfx.PITCH_LOW) and is_equal_approx(UiSfx.pitch_for(3.0),
		UiSfx.PITCH_HIGH), "%.3f, %.3f" % [UiSfx.pitch_for(-2.0), UiSfx.pitch_for(3.0)])
	heard.clear()
	UiSfx.play_slider(0.25)
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_slider plays the slider on UI at its ratio's pitch",
		heard.only(cfg.slider, SoundTests.UI_BUS) and heard.pitch_is(0.875), heard.text())
	heard.clear()
	UiSfx.play_upgrade(1.0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "play_upgrade plays the upgrade click on UI at its ratio's pitch",
		heard.only(cfg.upgrade_click, SoundTests.UI_BUS) and heard.pitch_is(1.25), heard.text())
	var slider := PixelSlider.new()
	slider.max_value = 10.0
	host.add_child(slider)
	heard.clear()
	slider._apply(10.0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a PixelSlider moved to its top plays the slider at 1.25",
		heard.only(cfg.slider, SoundTests.UI_BUS) and heard.pitch_is(1.25), heard.text())
	heard.clear()
	slider._apply(10.0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a PixelSlider move that keeps its value plays nothing", heard.size() == 0,
		heard.text())
	var dual := DualSlider.new()
	dual.max_value = 10.0
	host.add_child(dual)
	dual.set_range_silent(2.0, 10.0)
	dual._active = DualSlider.Thumb.HIGH
	heard.clear()
	dual._apply(6.0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a DualSlider high thumb moved to 6 of 10 plays the slider at pitch_for(0.6)",
		is_equal_approx(dual.high, 6.0) and heard.only(cfg.slider, SoundTests.UI_BUS)
		and heard.pitch_is(UiSfx.pitch_for(0.6)),
		"high %.1f, heard %s" % [dual.high, heard.text()])
	dual._active = -1
	heard.clear()
	dual._apply(3.0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a DualSlider with no thumb held stays silent", heard.size() == 0, heard.text())
	slider.queue_free()
	dual.queue_free()


static func _case_upgrade_dialog(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	GuiFrameStack.clear()
	var tree: UpgradeTree = (load(TIER_SCENE) as PackedScene).instantiate() as UpgradeTree
	host.add_child(tree)
	tree.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dlg: TreeLevelDialog = tree.dialog()
	await host.get_tree().process_frame
	TestFixtures.check(res, "the tier dialog's plus and minus buttons are silenced",
		UiSfx.click_library(dlg._plus) == null and UiSfx.click_library(dlg._minus) == null,
		"plus %s, minus %s" % [SoundTests._name_of(UiSfx.click_library(dlg._plus)),
		SoundTests._name_of(UiSfx.click_library(dlg._minus))])
	var id: String = UpgradeDefs.ORDER[0]
	heard.clear()
	dlg.open_for(id)
	await host.get_tree().process_frame
	TestFixtures.check(res, "opening the hidden tier dialog plays summon_window on UI",
		dlg.is_open() and heard.only(cfg.summon_window, SoundTests.UI_BUS), heard.text())
	heard.clear()
	dlg.open_for(id, Vector2(300.0, 120.0))
	await host.get_tree().process_frame
	TestFixtures.check(res, "opening it again while visible plays nothing", heard.size() == 0, heard.text())
	var ratio: float = dlg.upgrade_ratio()
	TestFixtures.check(res, "upgrade_ratio is the tier over the max tier, inside 0 to 1",
		is_equal_approx(ratio, float(dlg.tier()) / float(maxi(1, dlg.max_tier()))) and ratio >= 0.0 and ratio <= 1.0,
		"%.3f at tier %d of %d" % [ratio, dlg.tier(), dlg.max_tier()])
	heard.clear()
	_click(dlg._plus)
	await host.get_tree().process_frame
	var plus_text: String = heard.text()
	var plus_ok: bool = heard.hits(cfg.upgrade_click) + heard.hits(cfg.reject) >= 1
	var clicks: int = heard.hits(cfg.click)
	heard.clear()
	_click(dlg._minus)
	await host.get_tree().process_frame
	var minus_ok: bool = heard.hits(cfg.upgrade_click) + heard.hits(cfg.reject) >= 1
	clicks += heard.hits(cfg.click)
	TestFixtures.check(res, "pressing plus or minus never plays the default click", clicks == 0,
		"plus %s; minus %s" % [plus_text, heard.text()])
	TestFixtures.check(res, "each plus or minus press answers with the upgrade click or the reject",
		plus_ok and minus_ok, "plus %s; minus %s" % [plus_text, heard.text()])
	ratio = dlg.upgrade_ratio()
	heard.clear()
	UiSfx.play_upgrade(ratio)
	await host.get_tree().process_frame
	TestFixtures.check(res, "the upgrade cue at the dialog's ratio plays on UI at pitch_for(ratio)",
		heard.only(cfg.upgrade_click, SoundTests.UI_BUS) and heard.pitch_is(UiSfx.pitch_for(ratio)),
		"ratio %.3f, heard %s" % [ratio, heard.text()])
	heard.clear()
	dlg.close()
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing the open tier dialog plays dismiss_window on UI",
		not dlg.is_open() and heard.only(cfg.dismiss_window, SoundTests.UI_BUS), heard.text())
	heard.clear()
	dlg.close()
	await host.get_tree().process_frame
	TestFixtures.check(res, "closing it again while hidden plays nothing", heard.size() == 0, heard.text())
	tree.queue_free()
	GuiFrameStack.clear()


#QuantityStepper: one click per real move and none on release, the reject alone at a bound, silence at reject_seconds 0.
static func _case_stepper_steps(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var stepper: QuantityStepper = (load(STEPPER_SCENE) as PackedScene).instantiate() as QuantityStepper
	host.add_child(stepper)
	await host.get_tree().process_frame
	var sides: Array[int] = []
	var moves: Array[int] = []
	stepper.rejected.connect(func(side: int) -> void: sides.append(side))
	stepper.value_changed.connect(func(v: int) -> void: moves.append(v))
	var minus_lib: SoundLibrary = UiSfx.click_library(stepper.minus_button)
	var plus_lib: SoundLibrary = UiSfx.click_library(stepper.plus_button)
	TestFixtures.check(res, "a quantity stepper rejects for REJECT_SECONDS by default and silences both buttons",
		is_equal_approx(stepper.reject_seconds, QuantityStepper.REJECT_SECONDS) and minus_lib == null and plus_lib == null,
		"reject_seconds %.2f, minus %s, plus %s" % [stepper.reject_seconds, SoundTests._name_of(minus_lib),
		SoundTests._name_of(plus_lib)])
	stepper.max_value = 5
	stepper.set_value_silent(3)
	await SoundTests._drain(host, heard)
	stepper.press_plus()
	await host.get_tree().process_frame
	TestFixtures.check(res, "press_plus from 3 moves to 4 and plays one click on UI",
		stepper.value == 4 and heard.only(cfg.click, SoundTests.UI_BUS),
		"value %d, heard %s" % [stepper.value, heard.text()])
	heard.clear()
	_click(stepper.plus_button)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a full plus click moves one step and its release adds no second click",
		stepper.value == 5 and heard.only(cfg.click, SoundTests.UI_BUS),
		"value %d, heard %s" % [stepper.value, heard.text()])
	heard.clear()
	sides.clear()
	stepper.plus_button.button_down.emit()
	var shaking: bool = stepper.is_rejecting() and stepper.rejected_side() == 1
	stepper.step_hold(1.0)
	stepper.plus_button.pressed.emit()
	stepper.plus_button.button_up.emit()
	await host.get_tree().process_frame
	TestFixtures.check(res, "plus at the ceiling shakes, arms no hold and plays only the reject on the event bus",
		stepper.value == 5 and shaking and sides.size() == 1 and sides[0] == 1
		and heard.only(cfg.reject, SoundTests.EVENT_BUS),
		"value %d, shaking %s, sides %s, heard %s" % [stepper.value, shaking, sides, heard.text()])
	stepper.end_reject()
	stepper.step = 2
	stepper.set_value_silent(4)
	sides.clear()
	await SoundTests._drain(host, heard)
	stepper.press_plus()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a step 2 press from 4 under a ceiling of 5 lands on 5 and plays only the reject",
		stepper.value == 5 and sides.size() == 1 and sides[0] == 1 and heard.only(cfg.reject, SoundTests.EVENT_BUS),
		"value %d, sides %s, heard %s" % [stepper.value, sides, heard.text()])
	stepper.step = 1
	stepper.end_reject()
	stepper.max_value = 100
	stepper.set_value_silent(0)
	sides.clear()
	await SoundTests._drain(host, heard)
	moves.clear()
	stepper.hold_start(1)
	stepper.set_process(false)
	var clicks: int = 0
	var stray: int = 0
	var most: int = 0
	for _i: int in 60:
		var was: int = moves.size()
		stepper.step_hold(1.0 / 60.0)
		most = maxi(most, moves.size() - was)
		await host.get_tree().process_frame
		clicks += heard.hits_on(cfg.click, SoundTests.UI_BUS)
		stray += heard.size() - heard.hits(cfg.click)
		heard.clear()
	TestFixtures.check(res, "one second of hold steps at least 8 times, at most once a slice, with one click per step",
		moves.size() >= 8 and most <= 1 and clicks == moves.size() and stray == 0 and sides.is_empty(),
		"%d moves, most %d in a slice, %d clicks, %d other plays, sides %s" % [moves.size(), most, clicks, stray, sides])
	stepper.max_value = stepper.value + 2
	var top: int = stepper.max_value
	clicks = 0
	var rejects: int = 0
	var guard: int = 30
	while not stepper.is_rejecting() and guard > 0:
		guard -= 1
		stepper.step_hold(1.0 / 60.0)
		await host.get_tree().process_frame
		clicks += heard.hits_on(cfg.click, SoundTests.UI_BUS)
		rejects += heard.hits_on(cfg.reject, SoundTests.EVENT_BUS)
		heard.clear()
	#A hold that did not stop would step into the ceiling again here and report a second reject.
	stepper.step_hold(1.0)
	TestFixtures.check(res, "a hold run into the ceiling clicks twice more, then plays one reject and stops",
		stepper.value == top and clicks == 2 and rejects == 1 and sides.size() == 1 and sides[0] == 1,
		"value %d of %d, %d clicks, %d rejects, sides %s" % [stepper.value, top, clicks, rejects, sides])
	stepper.end_reject()
	stepper.reject_seconds = 0.0
	sides.clear()
	await SoundTests._drain(host, heard)
	stepper.press_plus()
	await host.get_tree().process_frame
	TestFixtures.check(res, "at reject_seconds 0 a press at the ceiling plays nothing and reports no reject",
		stepper.value == top and heard.size() == 0 and sides.is_empty() and not stepper.is_rejecting(),
		"value %d, sides %s, heard %s" % [stepper.value, sides, heard.text()])
	stepper.queue_free()
	await SoundTests._drain(host, heard)


#PayrollStepper: silent release clicks on all four buttons, one click per tick, the reject alone at the max and
#click_disabled alone on a disabled button.
static func _case_payroll_steps(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	var pay: PayrollStepper = (load(PAYROLL_STEPPER_SCENE) as PackedScene).instantiate() as PayrollStepper
	host.add_child(pay)
	await host.get_tree().process_frame
	var sides: Array[int] = []
	pay.rejected.connect(func(side: int) -> void: sides.append(side))
	var buttons: Array[Button] = [pay.minus_button, pay.plus_button, pay.minus_small, pay.plus_small]
	var loud: PackedStringArray = PackedStringArray()
	for button: Button in buttons:
		if UiSfx.click_library(button) != null:
			loud.append(String(button.name))
	TestFixtures.check(res, "the payroll stepper silences the release click of all four buttons",
		loud.is_empty(), "still clicking: %s" % ", ".join(loud))
	pay.max_value = 10
	pay.set_value_silent(5)
	await SoundTests._drain(host, heard)
	_click(pay.plus_button)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a full payroll plus click ticks 5 to 6 and plays one click on UI",
		pay.value == 6 and heard.only(cfg.click, SoundTests.UI_BUS), "value %d, heard %s" % [pay.value, heard.text()])
	pay.set_value_silent(10)
	heard.clear()
	sides.clear()
	pay.press_plus()
	var shaking: bool = pay.is_rejecting() and pay.rejected_side() == 1
	await host.get_tree().process_frame
	TestFixtures.check(res, "payroll plus at the max shakes and plays only the reject on the event bus",
		pay.value == 10 and shaking and sides.size() == 1 and sides[0] == 1
		and heard.only(cfg.reject, SoundTests.EVENT_BUS),
		"value %d, shaking %s, sides %s, heard %s" % [pay.value, shaking, sides, heard.text()])
	pay.step = 2
	pay.set_value_silent(9)
	sides.clear()
	await SoundTests._drain(host, heard)
	pay.press_plus()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a step 2 payroll press from 9 under a max of 10 lands on 10 and plays only the reject",
		pay.value == 10 and sides.size() == 1 and sides[0] == 1 and heard.only(cfg.reject, SoundTests.EVENT_BUS),
		"value %d, sides %s, heard %s" % [pay.value, sides, heard.text()])
	pay.disabled = true
	await SoundTests._drain(host, heard)
	var on_plus: InputEventMouseButton = _left_press(true)
	on_plus.position = pay.get_global_transform().affine_inverse() * pay.plus_button.get_global_rect().get_center()
	pay._gui_input(on_plus)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a left press on a disabled payroll stepper's plus button plays only click_disabled",
		pay.value == 10 and heard.only(cfg.click_disabled, SoundTests.UI_BUS),
		"value %d, heard %s" % [pay.value, heard.text()])
	heard.clear()
	var on_box: InputEventMouseButton = _left_press(true)
	on_box.position = pay.get_global_transform().affine_inverse() * pay.middle.get_global_rect().get_center()
	pay._gui_input(on_box)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a left press on a disabled payroll stepper's value box plays nothing",
		heard.size() == 0, heard.text())
	pay.queue_free()
	await SoundTests._drain(host, heard)


#TreeLevelDialog hold-repeat, walked down from the top tier: a raise also needs budget a fresh game may lack.
static func _case_tier_hold(res: Dictionary, host: Node, heard: SoundTests.PlayLog) -> void:
	var cfg: SfxConfig = UiSfx.config
	GuiFrameStack.clear()
	SubscriptionManager.max_out()
	var id: String = ""
	for each: String in UpgradeDefs.ORDER:
		if each != "seats" and each != "contracts" and UpgradeDefs.tier_count(each) >= 4:
			id = each
			break
	var tree: UpgradeTree = (load(TIER_SCENE) as PackedScene).instantiate() as UpgradeTree
	host.add_child(tree)
	tree.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dlg: TreeLevelDialog = tree.dialog()
	await host.get_tree().process_frame
	dlg.open_for(id)
	await SoundTests._drain(host, heard)
	var top: int = dlg.max_tier()
	_click(dlg._minus)
	var press_tier: int = dlg.tier()
	var left_armed: bool = dlg.is_holding() or dlg.is_processing()
	await host.get_tree().process_frame
	TestFixtures.check(res, "a full minus click drops one tier, plays only the upgrade cue on UI and leaves no hold",
		id != "" and top >= 4 and press_tier == top - 1 and not left_armed
		and heard.only(cfg.upgrade_click, SoundTests.UI_BUS),
		"id '%s', tier %d of %d, armed %s, heard %s" % [id, press_tier, top, left_armed, heard.text()])
	SubscriptionManager.max_out()
	await SoundTests._drain(host, heard)
	dlg.hold_begin(-1)
	var armed: bool = dlg.is_holding() and dlg.is_processing()
	dlg.set_process(false)
	var first_tier: int = dlg.tier()
	await host.get_tree().process_frame
	var pitches: Array[float] = heard.pitches_of(cfg.upgrade_click)
	TestFixtures.check(res, "hold_begin(-1) steps once right away, plays one upgrade cue and arms the repeat",
		first_tier == top - 1 and armed and heard.only(cfg.upgrade_click, SoundTests.UI_BUS),
		"tier %d of %d, armed %s, heard %s" % [first_tier, top, armed, heard.text()])
	heard.clear()
	dlg.step_hold(TreeLevelDialog.HOLD_DELAY)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a held minus steps nothing and plays nothing until HOLD_DELAY has passed",
		dlg.tier() == top - 1 and dlg.is_holding() and heard.size() == 0,
		"tier %d, holding %s, heard %s" % [dlg.tier(), dlg.is_holding(), heard.text()])
	var per_slice: Array[int] = []
	for _i: int in 3:
		heard.clear()
		dlg.step_hold(TIER_SLICE)
		await host.get_tree().process_frame
		per_slice.append(heard.hits_on(cfg.upgrade_click, SoundTests.UI_BUS))
		pitches.append_array(heard.pitches_of(cfg.upgrade_click))
	var falling: bool = pitches.size() == 4
	for i: int in range(1, pitches.size()):
		falling = falling and pitches[i] < pitches[i - 1]
	var last_ok: bool = (not pitches.is_empty()
		and is_equal_approx(pitches[pitches.size() - 1], UiSfx.pitch_for(dlg.upgrade_ratio())))
	TestFixtures.check(res, "three repeat slices step one tier each, one upgrade cue apiece at a falling pitch",
		dlg.tier() == top - 4 and per_slice.size() == 3 and per_slice.count(1) == 3 and falling and last_ok,
		"tier %d of %d, cues per slice %s, pitches %s" % [dlg.tier(), top, per_slice, pitches])
	var more: int = 0
	var rejects: int = 0
	var stray: int = 0
	var kind: String = ""
	var guard: int = top + 2
	heard.clear()
	while dlg.is_holding() and guard > 0:
		guard -= 1
		dlg.step_hold(TIER_SLICE)
		if not dlg.is_holding():
			kind = dlg.reject_kind()
		await host.get_tree().process_frame
		more += heard.hits_on(cfg.upgrade_click, SoundTests.UI_BUS)
		rejects += heard.hits_on(cfg.reject, SoundTests.EVENT_BUS)
		stray += heard.size() - heard.hits(cfg.upgrade_click) - heard.hits(cfg.reject)
		heard.clear()
	TestFixtures.check(res, "the hold walks down to tier 0, then the refused step plays one reject and ends the hold",
		dlg.tier() == 0 and more == top - 4 and rejects == 1 and stray == 0 and kind == "down"
			and not dlg.is_holding() and not dlg.is_processing(),
		"tier %d, %d more cues, %d rejects, %d other plays, kind '%s', holding %s" % [dlg.tier(), more, rejects,
			stray, kind, dlg.is_holding()])
	dlg.step_hold(1.0)
	await host.get_tree().process_frame
	TestFixtures.check(res, "a slice after the refusal steps nothing and plays nothing",
		dlg.tier() == 0 and heard.size() == 0, "tier %d, heard %s" % [dlg.tier(), heard.text()])
	SubscriptionManager.max_out()
	await SoundTests._drain(host, heard)
	dlg.hold_begin(1)
	var up_armed: bool = dlg.is_holding() or dlg.is_processing()
	var up_kind: String = dlg.reject_kind()
	await host.get_tree().process_frame
	TestFixtures.check(res, "hold_begin(1) at the top tier plays only the reject and arms nothing",
		dlg.tier() == top and not up_armed and up_kind == "up" and heard.only(cfg.reject, SoundTests.EVENT_BUS),
		"tier %d of %d, armed %s, kind '%s', heard %s" % [dlg.tier(), top, up_armed, up_kind, heard.text()])
	dlg.hold_begin(-1)
	var was_holding: bool = dlg.is_holding()
	dlg.close()
	TestFixtures.check(res, "closing the dialog mid hold ends the hold and its processing",
		was_holding and not dlg.is_holding() and not dlg.is_processing(),
		"holding before %s, after %s, processing %s" % [was_holding, dlg.is_holding(), dlg.is_processing()])
	tree.queue_free()
	GuiFrameStack.clear()
	SubscriptionManager.max_out()
	await SoundTests._drain(host, heard)
