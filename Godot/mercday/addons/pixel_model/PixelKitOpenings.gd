@tool
class_name PixelKitOpenings extends RefCounted

#Door fit pass for building kits: window tile phase (u0) per wall face, plain patches over the window cells a door
#still touches, decor cards lifted off door planes and coplanar box faces pushed apart. Units are model units.

#Window cells per windowed wall texture (texel rects, top-left origin; rows match the light atlas). "plain" is a
#window-free texel of the same texture for the patch card; strip and shoji rows run the full tile width.
const WIN: Dictionary = {
	&"wall_window": {"tile": Vector2i(4, 5), "cells": [Rect2i(1, 1, 2, 2)], "phase": true, "plain": Rect2i(0, 1, 1, 1)},
	&"pise_wall": {"tile": Vector2i(8, 5), "cells": [Rect2i(1, 1, 1, 2), Rect2i(5, 1, 1, 2)], "phase": true,
		"plain": Rect2i(3, 3, 1, 1)},
	&"brick_red": {"tile": Vector2i(4, 8), "cells": [Rect2i(1, 3, 2, 2)], "phase": true, "plain": Rect2i(1, 5, 1, 1)},
	&"minaret_sebka": {"tile": Vector2i(3, 12), "cells": [Rect2i(1, 9, 1, 2)], "phase": true, "plain": Rect2i(1, 8, 1, 1)},
	&"strip_window": {"tile": Vector2i(4, 4), "cells": [Rect2i(0, 1, 4, 2)], "phase": false, "plain": Rect2i(0, 0, 1, 1)},
	&"shoji_wall": {"tile": Vector2i(4, 5), "cells": [Rect2i(1, 1, 3, 2)], "phase": false, "plain": Rect2i(1, 3, 1, 1)},
}
#Wall-surface card textures: a coplanar one sits behind the door instead of in front of it.
const SURFACE: PackedStringArray = ["wall_window", "pise_wall", "brick_red", "minaret_sebka", "strip_window",
	"shoji_wall", "clapboard", "plank_v", "stone_tile", "half_timber", "corrugated", "metal_panel", "stone_wall"]
const SIDES: PackedStringArray = ["front", "left", "right"]
const DOOR_DIST: float = 0.2
const PLANE_TOL: float = 0.045
const PATCH_GAP: float = 0.03
const DECOR_LIFT: float = 0.05
const SURFACE_DROP: float = 0.06
const PUSH: float = 0.03
const COPLANAR: float = 0.03
const EPS: float = 1e-4


static func fit(parts: Array[PixelPart]) -> void:
	var doors: Array[int] = _doors(parts)
	if not doors.is_empty():
		_lift_cards(parts, doors)
		_fit_windows(parts, doors)
	_push_coplanar(parts)


static func is_door(p: PixelPart) -> bool:
	if p.kind != &"card" or _rotated(p):
		return false
	var id: String = String(PixelPrim.tex_of(p, "front").get("id", ""))
	return id.begins_with("door_") or id.begins_with("gate_")


static func is_patch(p: PixelPart) -> bool:
	return p.kind == &"card" and bool(p.extra.get("patch", false))


static func card_rect(p: PixelPart) -> Rect2:
	return Rect2(p.x - p.w / 2.0, p.y, p.w, p.h)


#Door-facing windowed surface of a part: {"plane", "rect", "spec", "id"}; empty when the part has none.
static func surface_of(p: PixelPart) -> Dictionary:
	if _rotated(p) or not (p.kind == &"box" or p.kind == &"card"):
		return {}
	var t: Dictionary = PixelPrim.tex_of(p, "front")
	var id: StringName = StringName(String(t.get("id", "")))
	if t.has("r") or not WIN.has(id):
		return {}
	var plane: float = p.z - p.d / 2.0 if p.kind == &"box" else p.z
	return {"plane": plane, "rect": Rect2(p.x - p.w / 2.0, p.y, p.w, p.h), "spec": WIN[id], "id": id}


#Window instances on a face rect for a phase u0, clipped to the face.
static func windows(spec: Dictionary, face: Rect2, u0: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var tile: Vector2i = spec["tile"]
	var tw: float = float(tile.x)
	var th: float = float(tile.y)
	var n_hi: int = ceili((face.size.x + u0) / tw) + 1
	var m_hi: int = ceili(face.size.y / th) + 1
	for c: Rect2i in spec["cells"]:
		var vb: float = th - float(c.position.y + c.size.y)
		for n: int in range(-1, n_hi):
			var xa: float = face.position.x + float(n) * tw + float(c.position.x) - u0
			for m: int in range(0, m_hi):
				var ya: float = face.position.y + float(m) * th + vb
				var r: Rect2 = Rect2(xa, ya, float(c.size.x), float(c.size.y)).intersection(face)
				if _area(r) > EPS:
					out.append(r)
	return out


#Doors whose card lies within DOOR_DIST of the plane and overlaps the face rect.
static func doors_on(parts: Array[PixelPart], plane: float, face: Rect2) -> Array[int]:
	var out: Array[int] = []
	for j: int in parts.size():
		var q: PixelPart = parts[j]
		if is_door(q) and absf(q.z - plane) <= DOOR_DIST and _area(card_rect(q).intersection(face)) > EPS:
			out.append(j)
	return out


#Window area left under doors that no patch card covers, summed over every windowed surface.
static func uncovered_windows(parts: Array[PixelPart]) -> float:
	var total: float = 0.0
	for p: PixelPart in parts:
		var s: Dictionary = surface_of(p)
		if s.is_empty():
			continue
		var face: Rect2 = s["rect"]
		var u0: float = float(p.extra.get("u0_front", 0.0))
		for j: int in doors_on(parts, float(s["plane"]), face):
			var d: Rect2 = card_rect(parts[j])
			for win: Rect2 in windows(s["spec"], face, u0):
				var hit: Rect2 = win.intersection(d)
				if _area(hit) > EPS and not _patched(parts, float(s["plane"]), hit):
					total += _area(hit)
	return total


#Pairs of box side faces of different parts on one plane with overlapping rects after their push.
static func coplanar_faces(parts: Array[PixelPart]) -> int:
	var faces: Array[Dictionary] = _box_faces(parts)
	var n: int = 0
	for a: int in faces.size():
		for b: int in range(a + 1, faces.size()):
			var fa: Dictionary = faces[a]
			var fb: Dictionary = faces[b]
			if fa["part"] != fb["part"] and fa["face"] == fb["face"] and _overlaps(fa, fb) \
					and absf(_eff(fa) - _eff(fb)) < EPS:
				n += 1
	return n


#Non-door, non-patch cards coplanar with a door on an overlapping rect.
static func decor_conflicts(parts: Array[PixelPart]) -> int:
	var n: int = 0
	for p: PixelPart in parts:
		if p.kind != &"card" or is_door(p) or is_patch(p) or _rotated(p):
			continue
		for q: PixelPart in parts:
			if is_door(q) and absf(p.z - q.z) < COPLANAR and _area(card_rect(p).intersection(card_rect(q))) > EPS:
				n += 1
	return n


static func _doors(parts: Array[PixelPart]) -> Array[int]:
	var out: Array[int] = []
	for i: int in parts.size():
		if is_door(parts[i]):
			out.append(i)
	return out


static func _lift_cards(parts: Array[PixelPart], doors: Array[int]) -> void:
	for p: PixelPart in parts:
		if p.kind != &"card" or is_door(p) or _rotated(p):
			continue
		var lo: float = INF
		var hi: float = -INF
		for j: int in doors:
			var q: PixelPart = parts[j]
			if absf(p.z - q.z) <= PLANE_TOL and _area(card_rect(p).intersection(card_rect(q))) > EPS:
				lo = minf(lo, q.z)
				hi = maxf(hi, q.z)
		if lo == INF:
			continue
		var id: String = String(PixelPrim.tex_of(p, "front").get("id", ""))
		p.z = maxf(p.z, hi) + SURFACE_DROP if SURFACE.has(id) else minf(p.z, lo) - DECOR_LIFT


static func _fit_windows(parts: Array[PixelPart], doors: Array[int]) -> void:
	var before: Dictionary = {}
	for p: PixelPart in parts:
		var s: Dictionary = surface_of(p)
		if s.is_empty():
			continue
		var face: Rect2 = s["rect"]
		var near: Array[int] = doors_on(parts, float(s["plane"]), face)
		if near.is_empty():
			continue
		var spec: Dictionary = s["spec"]
		var u0: float = 0.0
		var best: float = _score(parts, near, spec, face, 0.0)
		if bool(spec["phase"]) and best > EPS:
			for k: int in range(1, (spec["tile"] as Vector2i).x * 2):
				var sc: float = _score(parts, near, spec, face, float(k) * 0.5)
				if sc < best - EPS:
					best = sc
					u0 = float(k) * 0.5
		if u0 != 0.0:
			_set_extra(p, "u0_front", u0)
		if best > EPS:
			_add_patches(p, s, near, u0, parts, before)
	if before.is_empty():
		return
	var out: Array[PixelPart] = []
	for i: int in parts.size():
		for q: PixelPart in before.get(i, []):
			out.append(q)
		out.append(parts[i])
	parts.assign(out)


static func _score(parts: Array[PixelPart], near: Array[int], spec: Dictionary, face: Rect2, u0: float) -> float:
	var s: float = 0.0
	var wins: Array[Rect2] = windows(spec, face, u0)
	for j: int in near:
		var d: Rect2 = card_rect(parts[j])
		for win: Rect2 in wins:
			s += _area(win.intersection(d))
	return s


static func _add_patches(p: PixelPart, s: Dictionary, near: Array[int], u0: float, parts: Array[PixelPart],
		before: Dictionary) -> void:
	var face: Rect2 = s["rect"]
	var plane: float = float(s["plane"])
	var seen: Array[Rect2] = []
	for j: int in near:
		var d: Rect2 = card_rect(parts[j])
		for win: Rect2 in windows(s["spec"], face, u0):
			var hit: Rect2 = win.intersection(d)
			if _area(hit) <= EPS:
				continue
			var bx: float = face.position.x - u0
			var by: float = face.position.y
			var x0: float = bx + floorf(hit.position.x - bx + EPS)
			var x1: float = bx + ceilf(hit.end.x - bx - EPS)
			var y0: float = by + floorf(hit.position.y - by + EPS)
			var y1: float = by + ceilf(hit.end.y - by - EPS)
			var r: Rect2 = Rect2(x0, y0, x1 - x0, y1 - y0).intersection(win)
			if _area(r) <= EPS or seen.has(r):
				continue
			seen.append(r)
			if not before.has(j):
				before[j] = []
			(before[j] as Array).append(_patch(p, s, r, plane - PATCH_GAP))


static func _patch(wall: PixelPart, s: Dictionary, r: Rect2, z: float) -> PixelPart:
	var id: StringName = s["id"]
	var t: Dictionary = PixelKitHelpers.tex("")
	if id != &"pise_wall":
		t = {"id": id, "sub": StringName(String(id) + "_plain"), "r": (s["spec"] as Dictionary)["plain"]}
	var tint: String = wall.tint_color if PixelPrim.tint_of(wall, "front") != Color.WHITE else ""
	var c: PixelPart = PixelKitBuildingHelpers.part(&"card", "kind,x,z,y,w,h,tint,tex",
		[r.get_center().x, z, r.position.y, r.size.x, r.size.y], tint, {"front": t})
	_set_extra(c, "patch", true)
	return c


static func _patched(parts: Array[PixelPart], plane: float, hit: Rect2) -> bool:
	for q: PixelPart in parts:
		if is_patch(q) and q.z < plane and plane - q.z <= DOOR_DIST and card_rect(q).grow(EPS).encloses(hit):
			return true
	return false


static func _push_coplanar(parts: Array[PixelPart]) -> void:
	var faces: Array[Dictionary] = _box_faces(parts)
	for a: int in faces.size():
		var fa: Dictionary = faces[a]
		var push: float = 0.0
		for b: int in a:
			var fb: Dictionary = faces[b]
			if fb["part"] != fa["part"] and fb["face"] == fa["face"] and absf(float(fb["plane"]) - float(fa["plane"])) < EPS \
					and _overlaps(fa, fb):
				push = maxf(push, float(fb["push"]) + PUSH)
		if push > 0.0:
			fa["push"] = push
			_set_extra(parts[int(fa["part"])], "push_" + String(fa["face"]), push)


#Box side faces in part order: plane coordinate along the outward normal axis, rect in the face plane, push.
static func _box_faces(parts: Array[PixelPart]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in parts.size():
		var p: PixelPart = parts[i]
		if p.kind != &"box" or _rotated(p):
			continue
		for f: String in SIDES:
			var plane: float = p.z - p.d / 2.0
			var r: Rect2 = Rect2(p.x - p.w / 2.0, p.y, p.w, p.h)
			if f != "front":
				plane = p.x - p.w / 2.0 if f == "left" else p.x + p.w / 2.0
				r = Rect2(p.z - p.d / 2.0, p.y, p.d, p.h)
			out.append({"part": i, "face": f, "plane": plane, "rect": r, "push": float(p.extra.get("push_" + f, 0.0))})
	return out


static func _eff(f: Dictionary) -> float:
	return float(f["plane"]) + float(f["push"]) * (1.0 if f["face"] == "right" else -1.0)


static func _overlaps(a: Dictionary, b: Dictionary) -> bool:
	return _area((a["rect"] as Rect2).intersection(b["rect"] as Rect2)) > EPS


static func _area(r: Rect2) -> float:
	return maxf(r.size.x, 0.0) * maxf(r.size.y, 0.0)


static func _rotated(p: PixelPart) -> bool:
	return p.tilt != 0.0 or p.pitch != 0.0


static func _set_extra(p: PixelPart, key: String, v: Variant) -> void:
	p.extra[key] = v
	if not p.js_keys.is_empty() and not p.js_keys.has(key):
		p.js_keys.append(key)
