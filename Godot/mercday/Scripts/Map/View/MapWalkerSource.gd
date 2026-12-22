class_name MapWalkerSource extends RefCounted
#MapCardLayer cards from party poses that carry members: one card per member, keyed by its uid and drawn in the atlas
#slot of that uid. A camped party eases onto a ring round its fire and sits there facing it; a party stopped at its
#target stands still and breathes.

#Radius in image px of the seat ring round a party fire; five seated cards on it do not overlap on screen from ZOOM_MIN
#to ZOOM_MAX.
const RING_PX: float = 6.5 * MapCardSpec.WALKER_SCALE

#Slot per member uid; null leaves every card without a slot (drawn by nothing).
var atlas: MapCardAtlas = null
#World y of a card: (img: Vector2, kind: StringName) -> float; unset leaves y to the card layer ground.
var y_of: Callable = Callable()
var _cards: Array[Dictionary] = []
var _drawn: Array[Dictionary] = []
var _pose_of: Dictionary = {}
var _held: Dictionary = {}


#Cards of the last build.
func cards() -> Array[Dictionary]:
	return _cards


#The pose whose member carries card key in the last build; {} for none.
func pose_of(key: Variant) -> Dictionary:
	return _pose_of.get(key, {})


#The pose of the party whose drawn card (one with a slot) pick picks under at, with the card gk, gid, key and slot; {} none.
func hit(pick: MapCardPicker, at: Vector2) -> Dictionary:
	if pick == null:
		return {}
	var h: Dictionary = pick.pick(_drawn, at)
	if h.is_empty():
		return {}
	var p: Dictionary = pose_of(h.get("key"))
	if p.is_empty():
		return {}
	return p.merged({"gk": h["gk"], "gid": h["gid"], "key": h["key"], "slot": h["slot"]}, true)


#Cards of every pose; fires maps a pose id to the fire (image px) of its camp. A card off a seat takes the nearest of
#these fires within twice RING_PX as its fire. Slots of uids left out are released.
func build(poses: Array[Dictionary], fires: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var drawn: Array[Dictionary] = []
	var seen: Dictionary = {}
	_pose_of.clear()
	for p: Dictionary in poses:
		var kind: StringName = StringName(p.get("kind", &"foot"))
		for c: Dictionary in cards_of(p, fires.get(int(p.get("id", -1)))):
			if not c.has("camp"):
				var near: Variant = nearest_fire(c["img"], fires)
				if near is Vector2:
					c["fire"] = near
			if y_of.is_valid():
				c["y"] = float(y_of.call(c["img"], kind))
			var key: int = int(c["key"])
			var slot: int = atlas.acquire(key) if atlas != null else -1
			if slot >= 0:
				_held[key] = true
				drawn.append(c)
			c["slot"] = slot
			seen[key] = true
			_pose_of[key] = p
			out.append(c)
	for key: Variant in _held.keys():
		if not seen.has(key):
			atlas.release(key)
			_held.erase(key)
	_cards = out
	_drawn = drawn
	return out


#Cards of pose p without slots: key, img, heading, moving, still, and seated and camp once the party sits on its ring.
static func cards_of(p: Dictionary, fire: Variant = null) -> Array[Dictionary]:
	var members: PackedVector3Array = p.get("members", PackedVector3Array())
	var uids: PackedInt32Array = p.get("uids", PackedInt32Array())
	var moving: bool = bool(p.get("moving", false))
	var camped: bool = fire is Vector2 and not moving
	var ck: float = clampf(float(p.get("camp_k", 0.0)), 0.0, 1.0) if camped else 0.0
	var still: bool = not moving and int(p.get("state", -1)) == MapVehicleConst.State.AT_TARGET
	var n: int = mini(members.size(), uids.size())
	var out: Array[Dictionary] = []
	for i: int in n:
		var m: Vector3 = members[i]
		var c: Dictionary = {"key": uids[i], "img": Vector2(m.x, m.y), "heading": m.z, "moving": moving, "still": still}
		if ck > 0.0:
			var f: Vector2 = fire
			var seat: Vector2 = seat_of(f, i, n, float(p.get("heading", 0.0)))
			c["img"] = Vector2(m.x, m.y).lerp(seat, ck)
			c["heading"] = lerp_angle(m.z, (f - seat).angle(), ck)
			c["seated"] = ck >= 1.0
			if ck >= 1.0:
				c["camp"] = f
		out.append(c)
	return out


#The fire of fires (any key to image px) nearest img and closer than twice RING_PX; null for none.
static func nearest_fire(img: Vector2, fires: Dictionary) -> Variant:
	var best: Variant = null
	var reach: float = 2.0 * RING_PX
	for f: Variant in fires.values():
		if f is Vector2 and img.distance_to(f) < reach:
			reach = img.distance_to(f)
			best = f
	return best


#Seat i of n on the ring round fire, the first one toward heading.
static func seat_of(fire: Vector2, i: int, n: int, heading: float) -> Vector2:
	return fire + Vector2.from_angle(heading + TAU * float(i) / float(maxi(n, 1))) * RING_PX
