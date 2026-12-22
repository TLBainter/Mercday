class_name GameSession
extends RefCounted

#The request the next game scene reads: a new game, a load of one slot, or dev (neither).

static var _mode: StringName = &"dev"
static var _slot: String = ""


static func request_new() -> void:
	_mode = &"new"
	_slot = ""


#An empty slot is ignored.
static func request_load(slot: String) -> void:
	if slot == "":
		return
	_mode = &"load"
	_slot = slot


#The pending request as {mode, slot}; it stays in place.
static func peek() -> Dictionary:
	return {"mode": _mode, "slot": _slot}


#The pending request as {mode, slot}; the next one reads dev with an empty slot.
static func take() -> Dictionary:
	var request: Dictionary = peek()
	_mode = &"dev"
	_slot = ""
	return request
