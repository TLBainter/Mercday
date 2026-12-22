class_name SaveWalkPairFixture
extends RefCounted

var level: int = 1
var title: String = ""


func to_dict() -> Dictionary:
	return {"level": level, "title": title}


static func from_dict(d: Dictionary) -> SaveWalkPairFixture:
	var out := SaveWalkPairFixture.new()
	out.level = int(d.get("level", 1))
	out.title = str(d.get("title", ""))
	return out
