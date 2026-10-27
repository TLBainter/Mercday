class_name KitProbe
#Kit model and mesh builds shared by the kit debug tools, at the baked palette and kit scale, and the part box points.

const PALETTE: StringName = &"buern"
const KIT_SCALE: float = 0.4


#A label is "id" or "id#variant".
static func model(label: String) -> PixelModel:
	return build(label.get_slice("#", 0), int(label.get_slice("#", 1)) if label.contains("#") else -1)


static func build(id: String, variant: int) -> PixelModel:
	return PixelKitBuilder.build(StringName(id), PALETTE, KIT_SCALE, variant)


#A null atlas loads the default one.
static func mesh(m: PixelModel, s: float = 1.0, atlas: PixelAtlas = null) -> ArrayMesh:
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(atlas if atlas != null else PixelAtlas.load_default())
	return b.build(m, s)


#A point in kit mesh space (PixelPrim frame) from part units already multiplied by the kit scale; mw is the scaled W.
static func kit_point(x: float, y: float, z: float, mw: float) -> Vector3:
	return Vector3((x - mw / 2.0) * PixelPrim.K, y * PixelPrim.KY, -z * PixelPrim.K)


#The 8 part box corners in kit mesh space at kit scale s; rotation is not applied.
static func part_corners(m: PixelModel, p: PixelPart, s: float) -> Array[Vector3]:
	var mw: float = m.W * s
	var out: Array[Vector3] = []
	for x: float in [p.x - p.w / 2.0, p.x + p.w / 2.0]:
		for y: float in [p.y, p.y + p.h]:
			for z: float in [p.z - p.d / 2.0, p.z + p.d / 2.0]:
				out.append(kit_point(x * s, y * s, z * s, mw))
	return out
