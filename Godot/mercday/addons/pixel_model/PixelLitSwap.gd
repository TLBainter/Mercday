@tool
class_name PixelLitSwap extends RefCounted

#Kit-time lit swap of plain_white faces; the lock covers a preview build during a bake thread.

const NOLIT: String = "^(cy_|lm_cave|f_|p_|r_|w_|ice|gw_grate)"
const LUMA_MAX: float = 0.14
const THIN_MAX: float = 0.35
const UPRIGHT_MIN: float = 0.4
const FROM_ID: String = "plain_white"
const TO_ID: String = "lit_white"

static var _re: RegEx = null
static var _parts: int = 0
static var _kits: Dictionary = {}
static var _lock: Mutex = Mutex.new()


static func base_id(kit_id: String) -> String:
	return kit_id.get_slice("#", 0).get_slice("@", 0).get_slice(PixelKitRuins.POSE_SEP, 0)


static func excluded(kit_id: String) -> bool:
	_lock.lock()
	if _re == null:
		_re = RegEx.create_from_string(NOLIT)
	var hit: bool = _re.search(base_id(kit_id)) != null
	_lock.unlock()
	return hit


static func qualifies(p: PixelPart) -> bool:
	if not Color.html_is_valid(p.tint_color) or p.extra.get("fire", false):
		return false
	var c: Color = Color.html(p.tint_color)
	return 0.3 * c.r + 0.59 * c.g + 0.11 * c.b <= LUMA_MAX and minf(p.w, p.d) <= THIN_MAX and p.h >= UPRIGHT_MIN


static func apply(p: PixelPart, kit_id: String) -> PixelPart:
	if not qualifies(p) or excluded(kit_id):
		return p
	var faces: Array = []
	for f: Variant in p.tex:
		var t: Variant = p.tex[f]
		if t is Dictionary and str((t as Dictionary).get("id", "")) == FROM_ID and not (t as Dictionary).has("r"):
			faces.append(f)
	if faces.is_empty():
		return p
	var q: PixelPart = p.duplicate() as PixelPart
	q.tex = p.tex.duplicate(true)
	for f: Variant in faces:
		var e: Dictionary = q.tex[f]
		if e["id"] is StringName:
			e["id"] = StringName(TO_ID)
		else:
			e["id"] = TO_ID
	_lock.lock()
	_parts += 1
	_kits[kit_id] = true
	_lock.unlock()
	return q


static func reset_counts() -> void:
	_lock.lock()
	_parts = 0
	_kits.clear()
	_lock.unlock()


static func kit_count() -> int:
	return _kits.size()


static func part_count() -> int:
	return _parts


static func summary() -> String:
	return "lit swap: %d kits, %d parts" % [kit_count(), part_count()]
