@tool
class_name GroundKitTable extends RefCounted

#Every ground clump kit in one float texture that map_ground reads by VERTEX_ID: row slot - 1 is one kit, texel 2j its
#vertex j position and 2j + 1 that vertex colour. A kind draws through one template mesh with as many quads as its
#largest variant and no vertex data; the quads a smaller variant leaves unused read zeros and collapse to a point.


#Table row + 1 of a kind variant; 0 is left for parts drawn from their own mesh.
static func slot(kind: String, v: int) -> int:
	return int(BakeGroundCover.GKI[kind]) * GroundCoverMeshes.VARIANTS + v + 1


#Quad index order every clump kit uses: per quad b = 4q, triangles (b, b+1, b+2) and (b+2, b+1, b+3).
static func quads(n: int) -> PackedInt32Array:
	var idx: PackedInt32Array = PackedInt32Array()
	for q: int in n:
		var b: int = q * 4
		idx.append_array([b, b + 1, b + 2, b + 2, b + 1, b + 3])
	return idx


#Template for the kits of one kind; null when a kit is not whole quads in that index order.
static func template(kits: Array) -> ArrayMesh:
	var n: int = 0
	for kit: Mesh in kits:
		var a: Array = kit.surface_get_arrays(0)
		var vs: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if vs % 4 != 0 or a[Mesh.ARRAY_INDEX] != quads(vs / 4):
			return null
		n = maxi(n, vs / 4)
	if n == 0:
		return null
	var pos: PackedVector3Array = PackedVector3Array()
	pos.resize(n * 4)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_INDEX] = quads(n)
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


#Table texture of the kits keyed "g/<kind>/<v>"; rows without a kit stay zero.
static func table(kits: Dictionary) -> ImageTexture:
	var rows: Dictionary = {}
	var width: int = 2
	for kind: String in BakeGroundCover.GKI:
		for v: int in GroundCoverMeshes.VARIANTS:
			var kit: Mesh = kits.get("g/%s/%d" % [kind, v]) as Mesh
			if kit != null:
				rows[slot(kind, v) - 1] = kit.surface_get_arrays(0)
				width = maxi(width, 2 * (rows[slot(kind, v) - 1][Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	var img: Image = Image.create_empty(width, BakeGroundCover.GKI.size() * GroundCoverMeshes.VARIANTS, false,
		Image.FORMAT_RGBAF)
	for r: int in rows:
		var a: Array = rows[r]
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var cols: Variant = a[Mesh.ARRAY_COLOR]
		for j: int in vs.size():
			img.set_pixel(2 * j, r, Color(vs[j].x, vs[j].y, vs[j].z, 1.0))
			img.set_pixel(2 * j + 1, r, (cols as PackedColorArray)[j] if cols is PackedColorArray else Color.WHITE)
	return ImageTexture.create_from_image(img)
