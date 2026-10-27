class_name CharacterFixtures

#Constants and helpers the character suites share: the parts index, RGBA reads, bake space frames and part checks.

const BODY_GENDERS: Array[String] = ["F", "M", "K"]
const GROUPS: Array[String] = ["skin", "hair", "eyes", "common"]
#Raw part sheets and frames (part space); bake output (bake space) sits HEADROOM rows lower in a taller frame.
const PART_CELL: Vector2i = Vector2i(576, 384)
const PART_FRAME: Vector2i = Vector2i(64, 64)
const FRAME_SIZE: Vector2i = CharacterBaker.FRAME_SIZE
const HEADROOM_SHIFT: Vector2i = Vector2i(0, CharacterBaker.HEADROOM)
const FAMILY_SEEDS: int = 50
const GOB_BODY: String = "GOB_K_SV_body_p01"


static func index_parts() -> Array:
	return CharacterParts.index().get("parts", []) as Array


static func rgba(c: Color) -> Vector4i:
	return Vector4i(c.r8, c.g8, c.b8, c.a8)


static func rgba8(img: Image) -> Image:
	var out: Image = img.duplicate() as Image
	if out.get_format() != Image.FORMAT_RGBA8:
		out.convert(Image.FORMAT_RGBA8)
	return out


#Frame 0 of a part space sheet as it lands in bake space: HEADROOM transparent rows above the 64x64 frame.
static func bake_space(img: Image) -> Image:
	var out: Image = Image.create_empty(FRAME_SIZE.x, FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	out.blit_rect(rgba8(img), Rect2i(Vector2i.ZERO, PART_FRAME), HEADROOM_SHIFT)
	return out


static func has_part(list: Array[Dictionary], id: String) -> bool:
	return list.any(func(p: Dictionary) -> bool: return String(p.get("id", "")) == id)


#True when every id loads; otherwise a failed check names the missing ids. With always the check also runs on a pass.
static func require_parts(res: Dictionary, label: String, ids: Array, always: bool = false) -> bool:
	var missing: Array[String] = []
	for id: Variant in ids:
		if CharacterParts.load_pair(String(id)).is_empty():
			missing.append(String(id))
	if always or not missing.is_empty():
		TestFixtures.check(res, label, missing.is_empty(), ", ".join(missing))
	return missing.is_empty()
