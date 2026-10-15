extends SceneTree

#Dumps one kit mesh quad by quad: face code, y range, corners, UVs, CUSTOM1 rect halves and COLOR tint.
#Run: godot --headless --path . --script res://Scripts/Tools/DumpKitMesh.gd -- f_cactus


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var label: String = args[0] if args.size() > 0 else "f_cactus"
	var id: String = label.get_slice("#", 0)
	var v: int = int(label.get_slice("#", 1)) if label.contains("#") else -1
	var m: PixelModel = PixelKitBuilder.build(StringName(id), &"buern", 0.4, v)
	if m == null:
		print("DUMP %s no kit" % label)
		quit(1)
		return
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(PixelAtlas.load_default())
	var mesh: ArrayMesh = b.build(m, 1.0)
	if mesh == null or mesh.get_surface_count() == 0:
		print("DUMP %s empty mesh" % label)
		quit(1)
		return
	var a: Array = mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var c0: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
	var c1: PackedByteArray = a[Mesh.ARRAY_CUSTOM1]
	print("DUMP %s parts=%d verts=%d c0=%d c1=%d" % [label, m.parts.size(), pos.size(), c0.size(), c1.size()])
	for base: int in range(0, pos.size(), 4):
		var q: int = base >> 2
		var lo: float = INF
		var hi: float = -INF
		var corners: PackedStringArray = PackedStringArray()
		var uvs: PackedStringArray = PackedStringArray()
		var rects: PackedStringArray = PackedStringArray()
		var cols: PackedStringArray = PackedStringArray()
		for k: int in 4:
			var i: int = base + k
			lo = minf(lo, pos[i].y)
			hi = maxf(hi, pos[i].y)
			corners.append("(%.2f,%.2f,%.2f)" % [pos[i].x, pos[i].y, pos[i].z])
			uvs.append("(%.3f,%.3f)" % [uv[i].x, uv[i].y])
			rects.append(_rect(c1, i))
			cols.append(col[i].to_html(true))
		var face: int = c0[base * 4 + 3] & 7 if c0.size() >= (base + 1) * 4 else -1
		print("Q%d face=%d y=%.2f..%.2f P=%s UV=%s C1=%s COL=%s" % [q, face, lo, hi, " ".join(corners),
			" ".join(uvs), " ".join(rects), " ".join(cols)])
	quit(0)


func _rect(c1: PackedByteArray, i: int) -> String:
	if c1.size() >= (i + 1) * 8:
		return "[%s %s %s %s|%s]" % [c1.decode_half(i * 8), c1.decode_half(i * 8 + 2), c1.decode_half(i * 8 + 4),
			c1.decode_half(i * 8 + 6), c1.slice(i * 8, i * 8 + 8).hex_encode()]
	if c1.size() >= (i + 1) * 4:
		return c1.slice(i * 4, i * 4 + 4).hex_encode()
	return "-"
