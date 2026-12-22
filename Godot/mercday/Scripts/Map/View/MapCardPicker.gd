class_name MapCardPicker extends Node
#Hover pick over MapCardLayer cards by screen rect. Each rect follows the card grown by its hover weight (group R),
#cut to the lying figure when seated and raised by the nation or group lift as the card shader draws it;
#the hovered card stays hovered while the point is inside its rect, and among new hits the lowest card on screen wins.
#A hit is {key, slot, gk, gid, rect}; {} is none.

signal hit_changed(hit: Dictionary)

#Share of the card height a seated card's lying frame fills from the base up.
const REST_HEIGHT_SHARE: float = 0.55

var spec: MapCardSpec = null
#Callable(world: Vector3) -> Variant: screen px, or null behind the camera.
var project: Callable = Callable()
#Ground y at an image point for cards without y; unset is the water plane.
var ground: Callable = Callable()
var _hit: Dictionary = {}


func hit() -> Dictionary:
	return _hit


#Screen rect of card c at its current hover growth; no area when a corner is behind the camera.
func rect_of(c: Dictionary) -> Rect2:
	if spec == null or not project.is_valid():
		return Rect2()
	var img: Vector2 = c["img"]
	var slot: int = int(c.get("slot", -1))
	var nb: int = int(c["nb"]) if c.has("nb") else MapData.lift_byte_at_img(img)
	var y: float = float(c["y"]) if c.has("y") else MapSpace.ground_y(ground, img)
	var base: Vector3 = MapSpace.img_to_world(img, y + lift_of(nb, spec.group_kind, slot + 1))
	var g: float = spec.grow(MapGroupState.get_channel(spec.group_kind, slot + 1, MapGroupState.CH_HIGHLIGHT))
	var share: float = REST_HEIGHT_SHARE if bool(c.get("seated", false)) else 1.0
	var yaw: float = deg_to_rad(spec.yaw_deg)
	var side: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw)) * spec.card_size.x * 0.5 * g
	var up: Vector3 = Vector3.UP * spec.card_size.y * g * share
	var r: Rect2 = Rect2()
	var first: bool = true
	for w: Vector3 in [base - side, base + side, base + up - side, base + up + side]:
		var at: Variant = project.call(w)
		if at == null:
			return Rect2()
		if first:
			r = Rect2(at as Vector2, Vector2.ZERO)
			first = false
		else:
			r = r.expand(at as Vector2)
	return r


#World rise of a card with nation byte nb in group gk, gid: the larger of the nation and group lift; islets never lift.
static func lift_of(nb: int, gk: int, gid: int) -> float:
	if (nb & ~MapData.NATION_MASK) != 0:
		return 0.0
	var nation: float = MapGroupState.get_channel(MapGroupState.Kind.NATION, nb & MapData.NATION_MASK, MapGroupState.CH_LIFT)
	return maxf(nation, MapGroupState.get_channel(gk, gid, MapGroupState.CH_LIFT)) * MapConst.LIFT


#Picks the card under at among cards and emits hit_changed when the hovered card changes.
func pick(cards: Array[Dictionary], at: Vector2) -> Dictionary:
	var next: Dictionary = {}
	var best_y: float = -INF
	for c: Dictionary in cards:
		var r: Rect2 = rect_of(c)
		if not r.has_area() or not r.grow(0.001).has_point(at):
			continue
		var h: Dictionary = _hit_of(c, r)
		if not _hit.is_empty() and _same(h["key"], _hit["key"]):
			next = h
			break
		if r.end.y > best_y:
			best_y = r.end.y
			next = h
	_set_hit(next)
	return _hit


func clear() -> void:
	_set_hit({})


func _hit_of(c: Dictionary, r: Rect2) -> Dictionary:
	var slot: int = int(c.get("slot", -1))
	return {"key": c.get("key", slot), "slot": slot, "gk": spec.group_kind, "gid": slot + 1, "rect": r}


func _set_hit(h: Dictionary) -> void:
	var was: Variant = _hit.get("key")
	_hit = h
	if not _same(h.get("key"), was):
		hit_changed.emit(h)


static func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b
