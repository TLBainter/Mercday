@tool
class_name PaletteFolds extends RefCounted

#Folds near-identical palette rows: a base row joins the first earlier fold whose representative differs by at
#most threshold in every channel at x = 0, 16, ..., 240. Custom rows are one fold each, after the base folds.

const SAMPLE_STEP: int = 16
const WIDTH: int = PaletteRamp.WIDTH


static func groups(group: String, threshold: int = 12) -> Array[PackedInt32Array]:
	var folds: Array[PackedInt32Array] = []
	var reps: Array[PackedInt32Array] = []
	for row: int in range(CharacterParts.base_rows(group)):
		var samples: PackedInt32Array = _samples(CharacterParts.palette_row(group, row))
		var joined: bool = false
		for i: int in range(reps.size()):
			if _max_diff(reps[i], samples) <= threshold:
				folds[i].append(row)
				joined = true
				break
		if not joined:
			reps.append(samples)
			folds.append(PackedInt32Array([row]))
	for row: int in range(CharacterParts.base_rows(group), CharacterParts.palette_rows(group)):
		folds.append(PackedInt32Array([row]))
	return folds


static func _samples(line: Image) -> PackedInt32Array:
	var out := PackedInt32Array()
	if line == null or line.is_empty():
		return out
	for x: int in range(0, WIDTH, SAMPLE_STEP):
		var c: Color = line.get_pixel(mini(x, line.get_width() - 1), 0)
		out.append_array([c.r8, c.g8, c.b8])
	return out


static func _max_diff(a: PackedInt32Array, b: PackedInt32Array) -> int:
	if a.size() != b.size():
		return 255
	var worst: int = 0
	for i: int in range(a.size()):
		worst = maxi(worst, absi(a[i] - b[i]))
	return worst
