class_name EventLine extends RefCounted

#One parsed event line: the face, the text segments with their glitch kind, and the input the line asks for.

var face: int = 2
var segments: Array[Dictionary] = []
var choices: PackedStringArray = PackedStringArray()
var pick: StringName = &""
var type_var: StringName = &""
var type_rule: String = ""
var click: StringName = &""


func plain() -> String:
	var out: String = ""
	for segment: Dictionary in segments:
		out += String(segment["text"])
	return out
