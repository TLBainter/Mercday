class_name NationCycle extends Node
#Steps the nation pick through the buildable nations: the Left and Right keys and the card's arrows frame the next
#nation, open its card and light it on the map. Works only while the map takes a nation pick.

const CARD_SHIFT: float = 0.12

var flow: OnboardingFlow = null
var _hovered: int = 0


func bind(owner_flow: OnboardingFlow) -> void:
	flow = owner_flow
	if flow.popup != null:
		flow.popup.step_requested.connect(step)
	if flow.view != null:
		flow.view.nation_hovered.connect(func(n: int, _at: Vector2) -> void: _hovered = n)


func active() -> bool:
	return flow != null and is_instance_valid(flow) and flow.view != null and flow.view.nation_pick


func _input(event: InputEvent) -> void:
	if not active():
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_LEFT:
		step(-1)
	elif key.keycode == KEY_RIGHT:
		step(1)
	else:
		return
	get_viewport().set_input_as_handled()


#Moves dir places along the tour order from the open card's nation, else the hovered one; wraps at both ends.
func step(dir: int) -> void:
	if not active():
		return
	var n: int = next_of(current(), dir)
	flow.frame(MapNations.rect_of(n), false)
	if flow.popup != null:
		var band: Rect2 = flow.get_viewport().get_visible_rect()
		flow.popup.open_for(n, band.get_center() + Vector2(band.size.x * CARD_SHIFT, 0.0))
	flow.view.mark_nation(n)


func current() -> int:
	if flow.popup != null and flow.popup.nation() > 0:
		return flow.popup.nation()
	return _hovered


#The nation dir places from n in the tour order; a nation outside the order starts at either end.
static func next_of(n: int, dir: int) -> int:
	var order: Array[int] = OnboardingFx.TOUR
	var at: int = order.find(n)
	if at < 0:
		return order[0] if dir > 0 else order.back()
	return order[posmod(at + dir, order.size())]
