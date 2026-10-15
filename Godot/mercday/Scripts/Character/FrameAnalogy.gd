class_name FrameAnalogy
extends RefCounted

#Derives a full battler sheet from one drawn frame 0 by pixel analogy against a reference body sheet:
#reference frame 0 A, drawn frame 0 A', reference frame N B, output frame N B'.

const FRAME: Vector2i = CharacterPartsBuilder.FRAME
const GRID: Vector2i = CharacterPartsBuilder.GRID
const CELL: Vector2i = CharacterPartsBuilder.CELL
const SOLID_ALPHA: int = CharacterPartsBuilder.SOLID_ALPHA
#Frame side 64 as a shift and a mask, so a frame-local index splits into x and y without division.
const SIDE: int = 64
const SIDE_BITS: int = 6
const SIDE_MASK: int = 63
const PIXELS: int = SIDE * SIDE
#Frames are padded by PATCH on every side so a 5x5 neighbourhood never leaves its array.
const PATCH: int = 2
const PAD_W: int = SIDE + PATCH * 2
const COHERENCE: float = 0.5
#The centre pixel's squared difference counts this many times, so a match keeps the centre colour when it can.
const CENTRE_WEIGHT: int = 256
#An exact patch scores 0; about eight pixels off by 80 per channel score 1.
const ERROR_SCALE: float = 200000.0
const LOW_CONF: float = 0.5
const ATTACH_RADIUS: int = 6
const EXTRA_CONF: float = 0.5
const NO_LIMIT: int = 1 << 60

static var _patch_offs: PackedInt32Array = []


#{"sheet": CELL RGBA8, "confidence": CELL L8, "mean_error", "low", "seconds"}; drawn0 is 64x64 or a CELL.
static func derive(base: Image, drawn0: Image, radius: int = 10) -> Dictionary:
	var started: int = Time.get_ticks_usec()
	var ref: Image = _rgba8(base)
	var drawn_img: Image = drawn0.get_region(Rect2i(Vector2i.ZERO, FRAME)) if drawn0.get_size() == CELL else drawn0
	var drawn: PackedByteArray = _rgba8(drawn_img).get_data()
	var ref_data: PackedByteArray = ref.get_data()
	var sheet: Image = Image.create_empty(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
	var confidence: Image = Image.create_empty(CELL.x, CELL.y, false, Image.FORMAT_L8)
	_build_patch_offsets()
	var window: PackedInt32Array = _window_offsets(radius)
	var a_raw: PackedByteArray = _frame_bytes(ref_data, Vector2i.ZERO)
	var a_pad: PackedInt32Array = _padded(a_raw)
	var d_pad: PackedInt32Array = _padded(drawn)
	var a_solid: PackedByteArray = _solid(a_raw)
	var extras: PackedInt32Array = _extras(a_solid, drawn)
	var conf0: PackedByteArray = PackedByteArray()
	conf0.resize(PIXELS)
	for p: int in range(PIXELS):
		conf0[p] = 255 if drawn[p * 4 + 3] > 0 else 0
	_put(sheet, confidence, 0, drawn, conf0)
	var error_sum: float = 0.0
	var matched: int = 0
	var low: int = 0
	for f: int in range(1, GRID.x * GRID.y):
		var origin: Vector2i = Vector2i(f % GRID.x, floori(float(f) / GRID.x)) * FRAME
		var b_raw: PackedByteArray = _frame_bytes(ref_data, origin)
		var b_solid: PackedByteArray = _solid(b_raw)
		var found: Array[PackedInt32Array] = _match_frame(_padded(b_raw), b_solid, a_pad, a_solid, window)
		var q_of: PackedInt32Array = found[0]
		var e_of: PackedInt32Array = found[1]
		var out: PackedByteArray = b_raw.duplicate()
		var conf: PackedByteArray = PackedByteArray()
		conf.resize(PIXELS)
		for p: int in range(PIXELS):
			var q: int = q_of[p]
			if b_solid[p] == 0 or q < 0:
				continue
			var changed: bool = false
			for c: int in range(4):
				if drawn[q * 4 + c] != a_raw[q * 4 + c]:
					changed = true
			if changed:
				for c: int in range(4):
					out[p * 4 + c] = drawn[q * 4 + c]
			var value: float = 1.0
			if not _same_patch(a_pad, d_pad, _pad_index(q)):
				value = 1.0 - minf(1.0, float(e_of[p]) / ERROR_SCALE)
			conf[p] = roundi(value * 255.0)
			error_sum += float(e_of[p])
			matched += 1
			if value < LOW_CONF:
				low += 1
		_paint_extras(extras, q_of, e_of, b_solid, drawn, out, conf)
		_put(sheet, confidence, f, out, conf)
	return {"sheet": sheet, "confidence": confidence, "mean_error": error_sum / maxf(1.0, float(matched)),
		"low": low, "seconds": float(Time.get_ticks_usec() - started) / 1000000.0}


#Frames 0..8 of band 0, then column 0 of bands 1..5, side by side and scaled up with nearest sampling.
static func review_strip(sheet: Image, scale: int = 4) -> Image:
	var src: Image = _rgba8(sheet)
	var frames: Array[int] = []
	for f: int in range(GRID.x):
		frames.append(f)
	for band: int in range(1, GRID.y):
		frames.append(band * GRID.x)
	var strip: Image = Image.create_empty(FRAME.x * frames.size(), FRAME.y, false, Image.FORMAT_RGBA8)
	for i: int in range(frames.size()):
		var origin: Vector2i = Vector2i(frames[i] % GRID.x, floori(float(frames[i]) / GRID.x)) * FRAME
		strip.blit_rect(src, Rect2i(origin, FRAME), Vector2i(i * FRAME.x, 0))
	strip.resize(strip.get_width() * scale, strip.get_height() * scale, Image.INTERPOLATE_NEAREST)
	return strip


#Best A pixel per solid B pixel: [match index or -1, raw patch error], both frame-local and PIXELS long.
static func _match_frame(b_pad: PackedInt32Array, b_solid: PackedByteArray, a_pad: PackedInt32Array,
		a_solid: PackedByteArray, window: PackedInt32Array) -> Array[PackedInt32Array]:
	var q_of: PackedInt32Array = PackedInt32Array()
	q_of.resize(PIXELS)
	q_of.fill(-1)
	var e_of: PackedInt32Array = PackedInt32Array()
	e_of.resize(PIXELS)
	for p: int in range(PIXELS):
		if b_solid[p] == 0:
			continue
		var x: int = p & SIDE_MASK
		var y: int = p >> SIDE_BITS
		var pb: int = _pad_index(p)
		var best: float = INF
		var best_q: int = -1
		var best_e: int = 0
		var coherent: PackedInt32Array = []
		if x > 0 and q_of[p - 1] >= 0 and (q_of[p - 1] & SIDE_MASK) < SIDE_MASK:
			coherent.append(q_of[p - 1] + 1)
		if y > 0 and q_of[p - SIDE] >= 0 and q_of[p - SIDE] + SIDE < PIXELS:
			coherent.append(q_of[p - SIDE] + SIDE)
		for q: int in coherent:
			if a_solid[q] == 0:
				continue
			var limit: int = NO_LIMIT if best == INF else int(best / COHERENCE)
			var e: int = _patch_error(b_pad, pb, a_pad, _pad_index(q), limit)
			if float(e) * COHERENCE < best:
				best = float(e) * COHERENCE
				best_q = q
				best_e = e
		for k: int in range(0, window.size(), 2):
			if best == 0.0:
				break
			var qx: int = x + window[k]
			var qy: int = y + window[k + 1]
			if qx < 0 or qy < 0 or qx >= SIDE or qy >= SIDE:
				continue
			var q: int = (qy << SIDE_BITS) + qx
			if a_solid[q] == 0:
				continue
			var e: int = _patch_error(b_pad, pb, a_pad, _pad_index(q), NO_LIMIT if best == INF else int(best))
			if float(e) < best:
				best = float(e)
				best_q = q
				best_e = e
		#No solid A pixel inside the window: the whole of frame 0 is searched instead.
		if best_q < 0:
			for q: int in range(PIXELS):
				if a_solid[q] == 0:
					continue
				var e: int = _patch_error(b_pad, pb, a_pad, _pad_index(q), NO_LIMIT if best == INF else int(best))
				if float(e) < best:
					best = float(e)
					best_q = q
					best_e = e
		q_of[p] = best_q
		e_of[p] = best_e
	return [q_of, e_of]


#Squared RGBA difference over the 5x5 neighbourhood, centre first; stops once the sum passes limit.
static func _patch_error(b: PackedInt32Array, pb: int, a: PackedInt32Array, qa: int, limit: int) -> int:
	var total: int = 0
	var weight: int = CENTRE_WEIGHT
	for off: int in _patch_offs:
		var i: int = pb + off
		var j: int = qa + off
		var d0: int = b[i] - a[j]
		var d1: int = b[i + 1] - a[j + 1]
		var d2: int = b[i + 2] - a[j + 2]
		var d3: int = b[i + 3] - a[j + 3]
		total += weight * (d0 * d0 + d1 * d1 + d2 * d2 + d3 * d3)
		weight = 1
		if total > limit:
			return total
	return total


static func _same_patch(a: PackedInt32Array, d: PackedInt32Array, qa: int) -> bool:
	for off: int in _patch_offs:
		for c: int in range(4):
			if a[qa + off + c] != d[qa + off + c]:
				return false
	return true


#Pairs [extra, anchor] of frame-local indices: A' pixels solid where A is not, with their nearest solid A pixel.
static func _extras(a_solid: PackedByteArray, drawn: PackedByteArray) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for e: int in range(PIXELS):
		if a_solid[e] == 1 or drawn[e * 4 + 3] < SOLID_ALPHA:
			continue
		var ex: int = e & SIDE_MASK
		var ey: int = e >> SIDE_BITS
		var best_d: int = ATTACH_RADIUS * ATTACH_RADIUS + 1
		var anchor: int = -1
		for dy: int in range(-ATTACH_RADIUS, ATTACH_RADIUS + 1):
			for dx: int in range(-ATTACH_RADIUS, ATTACH_RADIUS + 1):
				var ax: int = ex + dx
				var ay: int = ey + dy
				var d: int = dx * dx + dy * dy
				if ax < 0 or ay < 0 or ax >= SIDE or ay >= SIDE or d >= best_d:
					continue
				if a_solid[(ay << SIDE_BITS) + ax] == 1:
					best_d = d
					anchor = (ay << SIDE_BITS) + ax
		if anchor >= 0:
			out.append(e)
			out.append(anchor)
	return out


#Paints each extra at its anchor's best B pixel plus the extra's offset, onto transparent output pixels only.
static func _paint_extras(extras: PackedInt32Array, q_of: PackedInt32Array, e_of: PackedInt32Array,
		b_solid: PackedByteArray, drawn: PackedByteArray, out: PackedByteArray, conf: PackedByteArray) -> void:
	if extras.is_empty():
		return
	var inv: PackedInt32Array = PackedInt32Array()
	inv.resize(PIXELS)
	inv.fill(-1)
	for p: int in range(PIXELS):
		var q: int = q_of[p]
		if b_solid[p] == 1 and q >= 0 and (inv[q] < 0 or e_of[p] < e_of[inv[q]]):
			inv[q] = p
	for k: int in range(0, extras.size(), 2):
		var e: int = extras[k]
		var a: int = extras[k + 1]
		var p: int = inv[a]
		if p < 0:
			continue
		var tx: int = (p & SIDE_MASK) + (e & SIDE_MASK) - (a & SIDE_MASK)
		var ty: int = (p >> SIDE_BITS) + (e >> SIDE_BITS) - (a >> SIDE_BITS)
		if tx < 0 or ty < 0 or tx >= SIDE or ty >= SIDE:
			continue
		var t: int = (ty << SIDE_BITS) + tx
		if out[t * 4 + 3] >= SOLID_ALPHA:
			continue
		for c: int in range(4):
			out[t * 4 + c] = drawn[e * 4 + c]
		conf[t] = roundi(EXTRA_CONF * 255.0)


static func _put(sheet: Image, confidence: Image, f: int, rgba: PackedByteArray, conf: PackedByteArray) -> void:
	var origin: Vector2i = Vector2i(f % GRID.x, floori(float(f) / GRID.x)) * FRAME
	var frame: Image = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RGBA8, rgba)
	sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, FRAME), origin)
	var grey: Image = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_L8, conf)
	confidence.blit_rect(grey, Rect2i(Vector2i.ZERO, FRAME), origin)


#One 64x64 frame of an RGBA8 CELL as raw bytes.
static func _frame_bytes(data: PackedByteArray, origin: Vector2i) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for y: int in range(SIDE):
		var start: int = ((origin.y + y) * CELL.x + origin.x) * 4
		out.append_array(data.slice(start, start + SIDE * 4))
	return out


#Frame channels on a PAD_W square; padding and non-solid pixels read (0,0,0,0).
static func _padded(raw: PackedByteArray) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(PAD_W * PAD_W * 4)
	for p: int in range(PIXELS):
		if raw[p * 4 + 3] < SOLID_ALPHA:
			continue
		var i: int = _pad_index(p)
		for c: int in range(4):
			out[i + c] = raw[p * 4 + c]
	return out


static func _solid(raw: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(PIXELS)
	for p: int in range(PIXELS):
		out[p] = 1 if raw[p * 4 + 3] >= SOLID_ALPHA else 0
	return out


static func _pad_index(p: int) -> int:
	return (((p >> SIDE_BITS) + PATCH) * PAD_W + (p & SIDE_MASK) + PATCH) * 4


static func _build_patch_offsets() -> void:
	if not _patch_offs.is_empty():
		return
	var order: Array[Vector3i] = []
	for dy: int in range(-PATCH, PATCH + 1):
		for dx: int in range(-PATCH, PATCH + 1):
			order.append(Vector3i(dx * dx + dy * dy, dy, dx))
	order.sort()
	for o: Vector3i in order:
		_patch_offs.append((o.y * PAD_W + o.z) * 4)


#Window offsets as dx, dy pairs, nearest first so ties keep the closest candidate.
static func _window_offsets(radius: int) -> PackedInt32Array:
	var order: Array[Vector3i] = []
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			order.append(Vector3i(dx * dx + dy * dy, dy, dx))
	order.sort()
	var out: PackedInt32Array = []
	for o: Vector3i in order:
		out.append(o.z)
		out.append(o.y)
	return out


static func _rgba8(img: Image) -> Image:
	var out: Image = img.duplicate() as Image
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	return out
