@tool
class_name PixelKitBuilder extends RefCounted

#Kit dispatch: ruins to PixelKitRuins, the rest to the tree, prop and water kits under one VR source per build.

const MODELS_DIR: String = "res://Resources/Map/Models"
const VARIANTS: int = 5
const BUILDING_VARIANTS: int = 2

#VR draws of the last build; 0 for a base build (VR is the constant 0.5).
static var last_r_calls: int = 0
#Guards the process-wide VR statics; the editor dock and a bake thread may build at once.
static var _lock: Mutex = Mutex.new()
#Building id to its C24 kit script, filled on first use.
static var _bkit: Dictionary = {}


static func ruin_ids() -> PackedStringArray:
	return PixelKitRuins.IDS.duplicate()


static func ids() -> PackedStringArray:
	var rest: Array[String] = PixelKitTrees.ids()
	rest.append_array(PixelKitProps.ids())
	rest.append_array(PixelKitWater.ids())
	rest.sort()
	var out: PackedStringArray = ruin_ids()
	out.append_array(PackedStringArray(rest))
	return out


static func building_ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray(_building_map().keys())
	out.sort()
	return out


static func _kits() -> Array[Script]:
	return [PixelKitBuern, PixelKitCores, PixelKitForts, PixelKitStylesA, PixelKitStylesB, PixelKitCivic, PixelKitTemples]


static func _ids_of(k: Script) -> PackedStringArray:
	match k:
		PixelKitBuern: return PixelKitBuern.ids()
		PixelKitCores: return PixelKitCores.ids()
		PixelKitForts: return PixelKitForts.ids()
		PixelKitStylesA: return PixelKitStylesA.ids()
		PixelKitStylesB: return PixelKitStylesB.ids()
		PixelKitCivic: return PixelKitCivic.ids()
		PixelKitTemples: return PixelKitTemples.ids()
	return PackedStringArray()


static func _build_with(k: Script, sid: String, style: StringName, rng: MapRng, v: int) -> PixelModel:
	match k:
		PixelKitBuern:
			return PixelKitBuern.build(sid, style, rng, v)
		PixelKitCores:
			return PixelKitCores.build(sid, style, rng, v)
		PixelKitForts:
			return PixelKitForts.build(sid, style, rng, v)
		PixelKitStylesA:
			return PixelKitStylesA.build(sid, style, rng, v)
		PixelKitStylesB:
			return PixelKitStylesB.build(sid, style, rng, v)
		PixelKitCivic:
			return PixelKitCivic.build(sid, style, rng, v)
		PixelKitTemples:
			return PixelKitTemples.build(sid, style, rng, v)
	return null


static func _building_map() -> Dictionary:
	if _bkit.is_empty():
		for k: Script in _kits():
			for bid: String in _ids_of(k):
				_bkit[bid] = k
	return _bkit


static func variant_count(id: StringName) -> int:
	if PixelKitTrees.TREES.has(String(id)):
		return VARIANTS
	if _building_map().has(String(id)):
		return BUILDING_VARIANTS
	return 0


static func build(id: StringName, style: StringName = &"buern", _r: float = 0.4, v: int = -1) -> PixelModel:
	_lock.lock()
	var m: PixelModel = _build_building(String(id), style, v) if _building_map().has(String(id)) else _build_locked(String(id), v)
	_lock.unlock()
	return m


static func _build_building(sid: String, style: StringName, v: int) -> PixelModel:
	last_r_calls = 0
	#ME:938 kit r never depends on the style, so "<id>@<style>" draws the same numbers as "<id>"
	var rng: MapRng = MapRng.mulberry32(MapRng.hstr(sid.get_slice("@", 0) + "#" + str(maxi(v, 0))))
	var m: PixelModel = _build_with(_bkit[sid] as Script, sid, style, rng, v)
	if m == null:
		push_error("PixelKitBuilder: building kit returned null for " + sid)
		return null
	m.id = StringName(sid if v < 0 else "%s#%d" % [sid, v])
	PixelKitOpenings.fit(m.parts)
	m.set_parts(m.parts)
	return m


static func _build_locked(sid: String, v: int) -> PixelModel:
	last_r_calls = 0
	if sid.begins_with("cy_"):
		return PixelKitRuins.build(StringName(sid))
	var tree: bool = PixelKitTrees.TREES.has(sid)
	if v >= 0:
		PixelKitHelpers.set_vr(MapRng.srng(v * 7919 + MapRng.hstr(sid)))
	else:
		PixelKitHelpers.set_vr(null)
	var m: PixelModel = null
	if tree:
		m = PixelKitTrees.build(sid)
	elif PixelKitProps.KITS.has(sid):
		m = PixelKitProps.build(sid)
	elif PixelKitWater.KITS.has(sid):
		m = PixelKitWater.build(sid)
	if m != null and tree and v >= 0:
		PixelKitTrees.vary_tree(m, v)
	last_r_calls = PixelKitHelpers.r_calls
	PixelKitHelpers.set_vr(null)
	if m == null:
		push_error("PixelKitBuilder: unknown id " + sid)
		return null
	m.id = StringName(sid if v < 0 or not tree else "%s#%d" % [sid, v])
	m.set_parts(m.parts)
	return m


static func build_one(id: StringName) -> PixelModel:
	return build(id)


#Writes <id>.tres and the tree variants <id>#<v>.tres; a file whose content_hash matches is left alone.
static func build_all(dir: String = MODELS_DIR) -> int:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var written: int = 0
	for sid: String in ids():
		for v: int in range(-1, variant_count(StringName(sid))):
			var m: PixelModel = build(StringName(sid), &"buern", 0.4, v)
			if m == null:
				continue
			var path: String = "%s/%s.tres" % [dir, String(m.id)]
			if ResourceLoader.exists(path):
				var old: PixelModel = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PixelModel
				if old != null and old.content_hash == m.content_hash:
					continue
			var err: Error = ResourceSaver.save(m, path)
			if err == OK:
				written += 1
			else:
				push_error("PixelKitBuilder: save failed %s (%d)" % [path, err])
	return written
