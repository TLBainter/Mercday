extends RefCounted

#FrameAnalogy on synthetic drawings whose true sheet is known: identity, recolour, a head attachment, clothing,
#speed and confidence. Run with the frame-analogy-tests harness flag.

const BODY_ID: String = "MZ_M_SV_body_p01"
const CLOTHING_ID: String = "MZ_M_SV_Clothing2_p07"
const FRAME: Vector2i = CharacterPartsBuilder.FRAME
const GRID: Vector2i = CharacterPartsBuilder.GRID
const CELL: Vector2i = CharacterPartsBuilder.CELL
const SOLID_ALPHA: int = CharacterPartsBuilder.SOLID_ALPHA
const MAGENTA: Color = Color8(255, 0, 255, 255)
const BLOCK: Vector2i = Vector2i(3, 2)
const RECOLOUR_MAX: float = 0.03
const CLOTHING_BAND_MAX: float = 0.15
const SECONDS_MAX: float = 120.0
const IDENTITY_CONF_MIN: int = 253
const EXTRA_CONF8: int = 128
const IDLE_FRAMES: Array[int] = [1, 2]


static func run(_host: Node) -> bool:
	var res: Dictionary = {"pass": 0, "fail": 0}
	CharacterParts.reset()
	var pair: Array[Image] = CharacterParts.load_pair(BODY_ID)
	TestFixtures.check(res, "the reference body loads", not pair.is_empty(), BODY_ID)
	if pair.is_empty():
		return TestFixtures.summarize(res, "FRAME ANALOGY")
	var base: Image = pair[0]
	var identity: Dictionary = FrameAnalogy.derive(base, _frame(base, 0))
	_case_identity(res, base, identity)
	_case_speed(res, identity)
	_case_recolour(res, base)
	var attach: Dictionary = _case_attachment(res, base)
	_case_clothing(res, base)
	_case_confidence(res, base, identity, attach)
	return TestFixtures.summarize(res, "FRAME ANALOGY")


static func _case_identity(res: Dictionary, base: Image, result: Dictionary) -> void:
	var sheet: Image = result["sheet"]
	var bad: Array[String] = []
	for f: int in range(GRID.x * GRID.y):
		if _frame(sheet, f).get_data() != _frame(base, f).get_data():
			bad.append("frame %d" % f)
	TestFixtures.check(res, "identity: frame 0 of the reference reproduces every reference frame", bad.is_empty(),
		TestFixtures.detail(bad, GRID.x * GRID.y, "frames differ"))


static func _case_speed(res: Dictionary, result: Dictionary) -> void:
	var seconds: float = float(result["seconds"])
	TestFixtures.check(res, "speed: a full sheet derives in under %d s" % int(SECONDS_MAX), seconds < SECONDS_MAX,
		"%.1f s" % seconds)


static func _case_recolour(res: Dictionary, base: Image) -> void:
	var expected: Image = _rotated(base)
	var result: Dictionary = FrameAnalogy.derive(base, _frame(expected, 0))
	var rate: Vector2i = _mismatch(result["sheet"], expected, 1, GRID.x * GRID.y)
	var pct: float = 100.0 * rate.x / maxf(1.0, rate.y)
	TestFixtures.check(res, "recolour: rotated channels carry to frames 1..53 at most 3% mismatched",
		pct <= RECOLOUR_MAX * 100.0, "%d of %d solid pixels, %.2f%%, %.1f s" % [rate.x, rate.y, pct,
		float(result["seconds"])])


#Returns the attachment run for the confidence case.
static func _case_attachment(res: Dictionary, base: Image) -> Dictionary:
	var drawn: Image = _frame(base, 0)
	var top: Vector2i = _top_middle(drawn)
	for y: int in range(BLOCK.y):
		for x: int in range(BLOCK.x):
			drawn.set_pixel(top.x - 1 + x, top.y - BLOCK.y + y, MAGENTA)
	var result: Dictionary = FrameAnalogy.derive(base, drawn)
	var bad: Array[String] = []
	for f: int in IDLE_FRAMES:
		var spots: Array[Vector2i] = _magenta(_frame(result["sheet"], f))
		var want_top: int = _top_middle(_frame(base, f)).y
		var rows_ok: bool = not spots.is_empty()
		for s: Vector2i in spots:
			rows_ok = rows_ok and s.y >= want_top - BLOCK.y and s.y <= want_top - 1
		if spots.size() != BLOCK.x * BLOCK.y or not rows_ok:
			bad.append("frame %d: %d magenta at %s, top row %d" % [f, spots.size(), spots, want_top])
	TestFixtures.check(res, "attachment: a 3x2 block above the head rides the head in idle frames 1 and 2",
		bad.is_empty(), TestFixtures.detail(bad, IDLE_FRAMES.size(), "frames"))
	return result


static func _case_clothing(res: Dictionary, base: Image) -> void:
	var cloth: Array[Image] = CharacterParts.load_pair(CLOTHING_ID)
	if cloth.is_empty():
		TestFixtures.check(res, "clothing: the clothing part loads", false, CLOTHING_ID)
		return
	var expected: Image = base.duplicate() as Image
	expected.blend_rect(cloth[0], Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)
	var result: Dictionary = FrameAnalogy.derive(base, _frame(expected, 0))
	var band: Vector2i = _mismatch(result["sheet"], expected, 1, GRID.x)
	var all: Vector2i = _mismatch(result["sheet"], expected, 1, GRID.x * GRID.y)
	var band_pct: float = 100.0 * band.x / maxf(1.0, band.y)
	var all_pct: float = 100.0 * all.x / maxf(1.0, all.y)
	TestFixtures.check(res, "clothing: drawn clothing follows band 0 at most 15% mismatched",
		band_pct <= CLOTHING_BAND_MAX * 100.0, "band 0 %.2f%% (%d of %d), all frames %.2f%% (%d of %d), %.1f s"
		% [band_pct, band.x, band.y, all_pct, all.x, all.y, float(result["seconds"])])


static func _case_confidence(res: Dictionary, base: Image, identity: Dictionary, attach: Dictionary) -> void:
	var conf: Image = identity["confidence"]
	var low: int = 0
	var solid: int = 0
	for y: int in range(CELL.y):
		for x: int in range(CELL.x):
			if base.get_pixel(x, y).a8 < SOLID_ALPHA:
				continue
			solid += 1
			if conf.get_pixel(x, y).r8 < IDENTITY_CONF_MIN:
				low += 1
	TestFixtures.check(res, "confidence: every solid identity pixel is at least 0.99", low == 0,
		"%d of %d solid pixels below" % [low, solid])
	var bad: Array[String] = []
	var seen: int = 0
	for f: int in IDLE_FRAMES:
		var origin: Vector2i = _origin(f)
		for s: Vector2i in _magenta(_frame(attach["sheet"], f)):
			seen += 1
			var value: int = (attach["confidence"] as Image).get_pixelv(origin + s).r8
			if value != EXTRA_CONF8:
				bad.append("frame %d %s at %d" % [f, s, value])
	TestFixtures.check(res, "confidence: attachment extras read 0.5", seen > 0 and bad.is_empty(),
		TestFixtures.detail(bad, seen, "extras"))


#[mismatched, solid] over the solid pixels of expected in frames first..last-1.
static func _mismatch(sheet: Image, expected: Image, first: int, last: int) -> Vector2i:
	var miss: int = 0
	var solid: int = 0
	for f: int in range(first, last):
		var a: PackedByteArray = _frame(sheet, f).get_data()
		var b: PackedByteArray = _frame(expected, f).get_data()
		for i: int in range(0, b.size(), 4):
			if b[i + 3] < SOLID_ALPHA:
				continue
			solid += 1
			if a[i] != b[i] or a[i + 1] != b[i + 1] or a[i + 2] != b[i + 2] or a[i + 3] != b[i + 3]:
				miss += 1
	return Vector2i(miss, solid)


#The reference with r,g,b rotated to g,b,r on solid pixels.
static func _rotated(base: Image) -> Image:
	var out: Image = base.duplicate() as Image
	for y: int in range(CELL.y):
		for x: int in range(CELL.x):
			var c: Color = out.get_pixel(x, y)
			if c.a8 >= SOLID_ALPHA:
				out.set_pixel(x, y, Color8(c.g8, c.b8, c.r8, c.a8))
	return out


#The middle x and the y of the topmost solid row of a frame.
static func _top_middle(frame: Image) -> Vector2i:
	for y: int in range(FRAME.y):
		var lo: int = -1
		var hi: int = -1
		for x: int in range(FRAME.x):
			if frame.get_pixel(x, y).a8 >= SOLID_ALPHA:
				hi = x
				if lo < 0:
					lo = x
		if lo >= 0:
			return Vector2i(floori(float(lo + hi) / 2.0), y)
	return Vector2i(-1, -1)


static func _magenta(frame: Image) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(FRAME.y):
		for x: int in range(FRAME.x):
			if frame.get_pixel(x, y).to_rgba32() == MAGENTA.to_rgba32():
				out.append(Vector2i(x, y))
	return out


static func _origin(f: int) -> Vector2i:
	return Vector2i(f % GRID.x, floori(float(f) / GRID.x)) * FRAME


static func _frame(sheet: Image, f: int) -> Image:
	var out: Image = sheet.get_region(Rect2i(_origin(f), FRAME))
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	return out
