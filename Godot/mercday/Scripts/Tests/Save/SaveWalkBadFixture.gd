class_name SaveWalkBadFixture
extends RefCounted

const SAVE_SKIP: Array[StringName] = [&"gone"]

var on_done: Callable
var picture: Image
var size: int
var input: MapCameraInput
var hooks: Array[Callable] = []
var events: Array[Signal] = []
var handles: Array[RID] = []
@export var pictures: Array[Texture2D] = []
var by_name: Dictionary[String, Texture2D] = {}


func _init(start: int) -> void:
	size = start
