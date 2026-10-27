extends Node

#Mercs that left the party and may be hired again.
#Memory only; nothing is written to disk.

var _pool: Array[MercenaryData] = []
#Mercs held by kidnappers: {"merc", "contract_type", "location", "stamp", "crew", "crew_source", "kind"}.
var _captives: Array[Dictionary] = []


func add(merc: MercenaryData) -> void:
	if merc == null or _pool.has(merc):
		return
	_pool.append(merc)


func list() -> Array[MercenaryData]:
	var out: Array[MercenaryData] = []
	out.assign(_pool)
	return out


func count() -> int:
	return _pool.size()


#Index of the entry with this uid, or -1. Captive entries are dictionaries holding the merc under "merc".
static func _index_of_uid(entries: Array, merc_uid: int, is_record: bool) -> int:
	for i: int in range(entries.size()):
		var merc: MercenaryData = entries[i]["merc"] if is_record else entries[i]
		if merc.merc_uid == merc_uid:
			return i
	return -1


#Removes and returns the pooled merc with this uid; null when none is pooled.
func take(merc_uid: int) -> MercenaryData:
	var at := _index_of_uid(_pool, merc_uid, false)
	if at < 0:
		return null
	var merc := _pool[at]
	_pool.remove_at(at)
	return merc


#crew holds the captors kept for a later rescue; crew_source is the Enemy cell they were built from.
func add_captive(merc: MercenaryData, contract_type: String, location: String, stamp: String,
		crew: Array = [], crew_source: String = "") -> void:
	if merc == null:
		return
	RestSystem.idle_break(merc)
	for entry: Dictionary in _captives:
		if entry["merc"] == merc:
			return
		if merc.merc_uid > 0 and (entry["merc"] as MercenaryData).merc_uid == merc.merc_uid:
			return
	var held: Array[MercenaryData] = []
	for member: Variant in crew:
		if member is MercenaryData and member != merc and not held.has(member):
			held.append(member)
	_captives.append(make_record(merc, "kidnapped", contract_type, location, stamp, held, crew_source))


#One captive record; rescue setup reads records of this shape from the pool and from the captive list.
func make_record(merc: MercenaryData, kind: String, contract_type: String, location: String, stamp: String,
		crew: Array[MercenaryData], crew_source: String) -> Dictionary:
	return {
		"merc": merc,
		"kind": kind,
		"contract_type": contract_type,
		"location": location,
		"stamp": stamp,
		"crew": crew,
		"crew_source": crew_source,
	}


func captives() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(_captives)
	return out


#The held record for this uid; {} when nobody with that uid is held.
func captive_record(merc_uid: int) -> Dictionary:
	var at := _index_of_uid(_captives, merc_uid, true)
	return _captives[at] if at >= 0 else {}


#Removes and returns the captive with this uid; null when none is held.
func take_captive(merc_uid: int) -> MercenaryData:
	var at := _index_of_uid(_captives, merc_uid, true)
	if at < 0:
		return null
	var merc: MercenaryData = _captives[at]["merc"]
	_captives.remove_at(at)
	return merc


func clear() -> void:
	_pool.clear()
	_captives.clear()
