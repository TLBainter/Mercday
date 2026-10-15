extends SceneTree

#Checks that each kit part's built mesh box matches its part data and that a model's parts form one touching group.
#Run: godot --headless --path . --script res://Scripts/Tools/CheckKitContact.gd

const SCALES: Array[float] = [0.4, 1.0]
const FIDELITY_TOL: float = 0.02
const CONTACT_TOL: float = 0.02
const FOCUS: Array[String] = ["f_cactus", "f_prickly", "f_acacia", "f_zpine", "f_palm#0"]

var _atlas: PixelAtlas


func _init() -> void:
	_atlas = PixelAtlas.load_default()
	var checked: int = 0
	var parts_checked: int = 0
	var rotated: int = 0
	var empty: int = 0
	var fid_fail: Array[String] = []
	var disc: Array[String] = []
	var union_fail: Array[String] = []
	for id: String in PixelKitBuilder.ids():
		for v: int in range(-1, PixelKitBuilder.variant_count(StringName(id))):
			for s: float in SCALES:
				var m: PixelModel = PixelKitBuilder.build(StringName(id), &"buern", 0.4, v)
				if m == null:
					continue
				checked += 1
				var mid: String = String(m.id)
				var focus: bool = mid in FOCUS
				var boxes: Array = []
				for i: int in m.parts.size():
					var p: PixelPart = m.parts[i]
					parts_checked += 1
					var got: Variant = _part_aabb(m, p, s)
					boxes.append(got)
					if got == null:
						empty += 1
						fid_fail.append("EMPTY %s s=%.1f part %d kind=%s" % [mid, s, i, p.kind])
						continue
					var g: AABB = got
					if p.tilt != 0.0 or p.pitch != 0.0:
						rotated += 1
						if focus:
							print("FOCUS %s s=%.1f part %d kind=%s ROTATED tilt=%.3f pitch=%.3f got=%s" % [mid, s, i, p.kind,
								p.tilt, p.pitch, _fmt(g)])
						continue
					var e: AABB = _expected(m, p, s)
					var dmax: float = _diff(e, g)
					if dmax > FIDELITY_TOL:
						fid_fail.append("FID %s s=%.1f part %d kind=%s diff=%.3f exp=%s got=%s" % [mid, s, i, p.kind, dmax,
							_fmt(e), _fmt(g)])
					if focus:
						print("FOCUS %s s=%.1f part %d kind=%s diff=%.3f exp=%s got=%s" % [mid, s, i, p.kind, dmax, _fmt(e),
							_fmt(g)])
				var stray: Array[int] = _strays(boxes)
				if not stray.is_empty():
					disc.append("DISC %s s=%.1f parts=%d stray=%s" % [mid, s, m.parts.size(), str(stray)])
				if focus:
					print("FOCUS %s s=%.1f parts=%d connected=%s stray=%s" % [mid, s, m.parts.size(), str(stray.is_empty()),
						str(stray)])
				var full: ArrayMesh = _mesh_of(m, m.parts, s)
				var u: Variant = _union(boxes)
				if u != null and full.get_surface_count() > 0 and _diff(u, full.get_aabb()) > FIDELITY_TOL:
					union_fail.append("UNION %s s=%.1f union=%s full=%s" % [mid, s, _fmt(u), _fmt(full.get_aabb())])
	for line: String in fid_fail:
		print(line)
	for line: String in disc:
		print(line)
	for line: String in union_fail:
		print(line)
	print("SUMMARY models_checked=%d parts_checked=%d rotated_skipped=%d empty_parts=%d fidelity_failures=%d disconnected=%d union_mismatch=%d" % [
		checked, parts_checked, rotated, empty, fid_fail.size() - empty, disc.size(), union_fail.size()])
	quit()


func _mesh_of(m: PixelModel, parts: Array[PixelPart], s: float) -> ArrayMesh:
	var one: PixelModel = PixelModel.new()
	one.id = m.id
	one.W = m.W
	one.D = m.D
	one.parts = parts
	var b: PixelMeshBuilder = PixelMeshBuilder.new()
	b.begin(_atlas)
	return b.build(one, s)


func _part_aabb(m: PixelModel, p: PixelPart, s: float) -> Variant:
	var parts: Array[PixelPart] = [p]
	var mesh: ArrayMesh = _mesh_of(m, parts, s)
	if mesh.get_surface_count() == 0:
		return null
	return mesh.get_aabb()


func _expected(m: PixelModel, p0: PixelPart, s: float) -> AABB:
	var mw: float = m.W * s
	var x: float = p0.x * s
	var z: float = p0.z * s
	var y: float = p0.y * s
	var hw: float = p0.w * s / 2.0
	var hd: float = p0.d * s / 2.0
	var h: float = p0.h * s
	var y_lo: float = y
	var y_hi: float = y + h
	if p0.kind == &"lathe" and p0.prof.size() >= 4:
		var rmax: float = 0.0
		var tmin: float = INF
		var tmax: float = -INF
		for k: int in range(0, p0.prof.size() - 1, 2):
			tmin = minf(tmin, p0.prof[k])
			tmax = maxf(tmax, p0.prof[k])
			rmax = maxf(rmax, p0.prof[k + 1])
		hd = hw * rmax
		hw = hw * rmax
		y_lo = y + tmin * h
		y_hi = y + tmax * h
	var lo: Vector3 = Vector3(_wx(x - hw, mw), _wy(y_lo), _wz(z + hd))
	var hi: Vector3 = Vector3(_wx(x + hw, mw), _wy(y_hi), _wz(z - hd))
	if p0.kind == &"card":
		lo.z = _wz(z)
		hi.z = lo.z
	elif p0.kind == &"decal":
		lo.y = PixelPrimDecal.LIFT
		hi.y = PixelPrimDecal.LIFT
	return AABB(lo, hi - lo).abs()


func _wx(x: float, mw: float) -> float:
	return (x - mw / 2.0) * PixelPrim.K


func _wy(y: float) -> float:
	return y * PixelPrim.KY


func _wz(z: float) -> float:
	return -z * PixelPrim.K


func _diff(a: AABB, b: AABB) -> float:
	var d: float = 0.0
	for k: int in 3:
		d = maxf(d, absf(a.position[k] - b.position[k]))
		d = maxf(d, absf(a.end[k] - b.end[k]))
	return d


func _touch(a: AABB, b: AABB) -> bool:
	for k: int in 3:
		if a.position[k] > b.end[k] + CONTACT_TOL or b.position[k] > a.end[k] + CONTACT_TOL:
			return false
	return true


func _union(boxes: Array) -> Variant:
	var u: Variant = null
	for b: Variant in boxes:
		if b == null:
			continue
		u = b if u == null else (u as AABB).merge(b)
	return u


#Parts outside the largest touching group (empty parts count as stray).
func _strays(boxes: Array) -> Array[int]:
	var n: int = boxes.size()
	var comp: PackedInt32Array = PackedInt32Array()
	comp.resize(n)
	comp.fill(-1)
	var sizes: Array[int] = []
	for i: int in n:
		if comp[i] >= 0 or boxes[i] == null:
			continue
		var c: int = sizes.size()
		sizes.append(0)
		var stack: Array[int] = [i]
		comp[i] = c
		while not stack.is_empty():
			var a: int = stack.pop_back()
			sizes[c] += 1
			for j: int in n:
				if comp[j] < 0 and boxes[j] != null and _touch(boxes[a], boxes[j]):
					comp[j] = c
					stack.append(j)
	var best: int = 0
	for c: int in sizes.size():
		if sizes[c] > sizes[best]:
			best = c
	var out: Array[int] = []
	for i: int in n:
		if comp[i] != best:
			out.append(i)
	return out


func _fmt(b: AABB) -> String:
	return "[%.2f,%.2f,%.2f..%.2f,%.2f,%.2f]" % [b.position.x, b.position.y, b.position.z, b.end.x, b.end.y, b.end.z]
