class_name MapLabelCover extends RefCounted

#One keyed cover on a MapLabels: put moves it to the labels and rect it is given, clear takes it off.

var _by: StringName
var _alpha: float
var _blocks_pointer: bool
var _labels: MapLabels = null

func _init(by: StringName, alpha: float = 0.0, blocks_pointer: bool = false) -> void:
	_by = by
	_alpha = alpha
	_blocks_pointer = blocks_pointer

#A rect without area clears the cover; labels other than the held ones lose it first.
func put(labels: MapLabels, rect: Rect2) -> void:
	if labels != _labels:
		clear()
	_labels = labels
	if labels != null and rect.has_area():
		labels.set_cover(rect, _by, _alpha, _blocks_pointer)
	elif labels != null:
		labels.set_cover(Rect2(), _by)

func clear() -> void:
	if _labels != null and is_instance_valid(_labels):
		_labels.set_cover(Rect2(), _by)
	_labels = null
