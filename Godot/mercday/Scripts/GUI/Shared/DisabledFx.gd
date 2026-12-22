class_name DisabledFx

#The nudge of a control that refuses a press: it moves a couple of pixels either side for NUDGE_SECONDS and returns to
#the exact place it started from. The nudge makes no sound; the cue of the refused press belongs to the caller.

const NUDGE_SECONDS: float = 0.12
const NUDGE_STEPS: PackedFloat32Array = [2.0, -2.0, 1.0, -1.0, 0.0]
const START_META: StringName = &"disabled_fx_start"
const TWEEN_META: StringName = &"disabled_fx_tween"


#Starts the nudge of c. A control that is still moving restarts from the place it first started at. A null, freed or
#non-Control value does nothing.
static func reject(c: Variant) -> void:
	if not is_instance_valid(c) or not (c is Control):
		return
	var control: Control = c as Control
	if not control.is_inside_tree():
		return
	var start: Vector2 = control.get_meta(START_META, control.position)
	var running: Variant = control.get_meta(TWEEN_META) if control.has_meta(TWEEN_META) else null
	if running is Tween:
		(running as Tween).kill()
	control.set_meta(START_META, start)
	var move: Callable = func(left: float) -> void:
		control.position = start + Vector2(QuantityStepper.shake_at(left, NUDGE_SECONDS, NUDGE_STEPS), 0.0)
	var rest: Callable = func() -> void:
		control.position = start
		control.remove_meta(START_META)
		control.remove_meta(TWEEN_META)
	var tween: Tween = control.create_tween()
	control.set_meta(TWEEN_META, tween)
	tween.tween_method(move, NUDGE_SECONDS, 0.0, NUDGE_SECONDS)
	tween.tween_callback(rest)


#True from the start of the nudge of c until it ends.
static func is_nudging(c: Variant) -> bool:
	return is_instance_valid(c) and c is Control and (c as Control).has_meta(START_META)
