class_name SaveWalkVoidFixture
extends RefCounted

#A dict pair whose from_dict builds nothing.


func to_dict() -> Dictionary:
	return {}


static func from_dict(_d: Dictionary) -> void:
	pass
