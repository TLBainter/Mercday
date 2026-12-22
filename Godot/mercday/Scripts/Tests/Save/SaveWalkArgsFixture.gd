class_name SaveWalkArgsFixture
extends RefCounted

#An instance pair whose constructor needs an argument.

var level: int = 0


func _init(start: int) -> void:
	level = start


func to_dict() -> Dictionary:
	return {"level": level}


func from_dict(d: Dictionary) -> void:
	level = int(d.get("level", 0))
