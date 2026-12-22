@tool
class_name MapLabelSet extends Resource

#Baked label records, one entry per index across every array. Order: nations, regions, then points.
#pos holds image px x, a level code in y and image px z. groups is kind << 8 | index, -1 for none.

enum Tier { NATION, REGION, CAPITAL, CITY, POI, WATER }

@export var keys: PackedStringArray = PackedStringArray()
@export var texts: PackedStringArray = PackedStringArray()
@export var leads: PackedStringArray = PackedStringArray()
@export var tiers: PackedByteArray = PackedByteArray()
@export var pos: PackedVector3Array = PackedVector3Array()
@export var groups: PackedInt32Array = PackedInt32Array()
@export var nations: PackedByteArray = PackedByteArray()
@export var regions: PackedInt32Array = PackedInt32Array()
@export var types: PackedStringArray = PackedStringArray()
@export var categories: PackedStringArray = PackedStringArray()
@export var bodies: PackedStringArray = PackedStringArray()


func count() -> int:
	return keys.size()


func of_tier(t: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in tiers.size():
		if tiers[i] == t:
			out.append(i)
	return out


#A set with its own copy of every array, so appending to it leaves this set as it is.
func copy() -> MapLabelSet:
	var out: MapLabelSet = MapLabelSet.new()
	out.keys = keys.duplicate()
	out.texts = texts.duplicate()
	out.leads = leads.duplicate()
	out.tiers = tiers.duplicate()
	out.pos = pos.duplicate()
	out.groups = groups.duplicate()
	out.nations = nations.duplicate()
	out.regions = regions.duplicate()
	out.types = types.duplicate()
	out.categories = categories.duplicate()
	out.bodies = bodies.duplicate()
	return out


#Index of the record with this key, -1 when absent.
func index_of_key(k: String) -> int:
	return keys.find(k)
