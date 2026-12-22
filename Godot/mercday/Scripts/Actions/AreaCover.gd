class_name AreaCover

#Cover between an area's origin and the creatures it holds: an area reaches a member its origin can see.
#The origin is the actor, or the cells of a sphere placed away from the actor; the best sight over them counts.


#{"kind": "cells"} with the center cell for a sphere placed away from the actor, else {"kind": "actor"}.
static func origin_of(actor: Battler, shape: Dictionary, spec: Dictionary, center: Vector3i) -> Dictionary:
	if actor != null and (String(spec.get("area_from", "")) == "self" or String(shape.get("shape", "")) != "sphere"):
		return {"kind": "actor"}
	return {"kind": "cells", "cells": [center] as Array[Vector3i]}


static func reached(state: BattleState, actor: Battler, member: Battler, origin: Dictionary,
		through: bool, glass_blocks: bool) -> bool:
	if through or state == null or state.battlefield == null or member == actor:
		return true
	var sight: Dictionary = _sight(state, actor, member, origin)
	if not bool(sight.get("visible", false)):
		return false
	return not (glass_blocks and not (sight.get("windows", []) as Array).is_empty())


static func filter(state: BattleState, actor: Battler, members: Array[Battler], origin: Dictionary,
		through: bool, glass_blocks: bool) -> Array[Battler]:
	if through or state == null or state.battlefield == null:
		return members
	var out: Array[Battler] = []
	for b: Battler in members:
		if reached(state, actor, b, origin, through, glass_blocks):
			out.append(b)
	return out


#Window cells the sight to each member crosses.
static func windows_crossed(state: BattleState, actor: Battler, members: Array[Battler],
		origin: Dictionary) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	if state == null or state.battlefield == null:
		return out
	for b: Battler in members:
		if b == actor:
			continue
		for w: Vector3i in _sight(state, actor, b, origin).get("windows", []):
			if not out.has(w):
				out.append(w)
	return out


#"none" or "partial" for a reached member.
static func cover_of(state: BattleState, actor: Battler, member: Battler, origin: Dictionary,
		through: bool) -> String:
	if through or state == null or state.battlefield == null or member == actor:
		return "none"
	return "partial" if String(_sight(state, actor, member, origin).get("cover", "none")) == "partial" else "none"


static func _sight(state: BattleState, actor: Battler, member: Battler, origin: Dictionary) -> Dictionary:
	if String(origin.get("kind", "actor")) == "actor":
		return LineOfSight.check(state, actor, member)
	var best: Dictionary = {}
	for cell: Vector3i in origin.get("cells", []):
		var sight: Dictionary
		if cell.z == state.get_floor(member) and BattleFootprint.cells(state, member).has(Vector2i(cell.x, cell.y)):
			sight = {"visible": true, "cover": "none", "windows": [] as Array[Vector3i]}
		else:
			sight = LineOfSight.check_from(state, cell, 1, 1, member)
		if _rank(sight) > _rank(best):
			best = sight
	return best


static func _rank(sight: Dictionary) -> int:
	if sight.is_empty() or not bool(sight.get("visible", false)):
		return 0
	return 2 if String(sight.get("cover", "none")) == "none" else 1
