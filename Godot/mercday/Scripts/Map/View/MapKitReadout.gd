class_name MapKitReadout extends RefCounted
#Debug lookup of the baked foliage kit nearest an image px; searches the cursor chunk and its 8 neighbours.

const FOLIAGE_PATH: String = MapData.BAKED_DIR + "place_foliage.res"
const MAX_DIST: float = 40.0

#Settable for fixtures; the first nearest() call loads and chunk-sorts the bake when it is null.
var placements: MapPlacementSet = null
var _tried: bool = false


#{"model", "variant", "px", "dist"}, or empty when nothing lies within MAX_DIST px or there is no bake.
func nearest(img: Vector2) -> Dictionary:
	if not _ensure():
		return {}
	var cx: int = floori(img.x / MapConst.CHUNK_PX)
	var cy: int = floori(img.y / MapConst.CHUNK_PX)
	var best: int = -1
	var best_d: float = MAX_DIST
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var r: Vector2i = placements.range_of(Vector2i(cx + dx, cy + dy))
			for i: int in range(r.x, r.y):
				var p: Vector3 = placements.pos(i)
				var d: float = img.distance_to(Vector2(p.x, p.z))
				if d <= best_d:
					best_d = d
					best = i
	if best < 0:
		return {}
	var model: String = placements.model_of(best)
	var at: Vector3 = placements.pos(best)
	var variant: int = model.get_slice("#", 1).to_int() if model.contains("#") else -1
	return {"model": model, "variant": variant, "px": Vector2(at.x, at.z), "dist": best_d}


func _ensure() -> bool:
	if placements == null and not _tried:
		_tried = true
		if MapData.has_bake() and ResourceLoader.exists(FOLIAGE_PATH):
			var src: MapPlacementSet = load(FOLIAGE_PATH) as MapPlacementSet
			if src != null:
				placements = src.duplicate() as MapPlacementSet
	if placements == null:
		return false
	if placements.chunk_starts.is_empty():
		placements.sort_by_chunk()
	return true
