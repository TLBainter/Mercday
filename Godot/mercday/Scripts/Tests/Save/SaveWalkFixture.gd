class_name SaveWalkFixture
extends RefCounted

const SAVE_SKIP: Array[StringName] = [&"on_done", &"cache"]

var count: int = 0
var ratio: float = 0.0
var tag: StringName = &""
var names: Array[String] = []
var lookup: Dictionary[StringName, int] = {}
var child: SaveWalkFixture
var friends: Array[SaveWalkFixture] = []
var rng: RandomNumberGenerator
var row: Object
var merc: MercenaryData
var on_done: Callable
var cache: Image
