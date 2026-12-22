class_name MonsterFootprint

#The footprint circle in paces a monster of a given Size covers.

#[highest Size, paces] in rising order; a Size above the last bound takes the last paces.
const BANDS: Array[Vector2i] = [Vector2i(6, 1), Vector2i(9, 2), Vector2i(12, 3), Vector2i(15, 4), Vector2i(20, 6),
	Vector2i(25, 8), Vector2i(30, 10)]


static func paces(size: int) -> int:
	for band: Vector2i in BANDS:
		if size <= band.x:
			return band.y
	return BANDS[BANDS.size() - 1].y
