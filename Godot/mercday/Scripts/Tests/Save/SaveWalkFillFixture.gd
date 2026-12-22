class_name SaveWalkFillFixture
extends RefCounted

var level: int = 1
var title: String = ""


func to_dict() -> Dictionary:
	return {"level": level, "title": title}


func from_dict(d: Dictionary) -> void:
	level = int(d.get("level", 1))
	title = str(d.get("title", ""))
