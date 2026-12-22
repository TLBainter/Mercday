class_name MapInstancePack extends RefCounted
#16-float MultiMesh instance rows (TRANSFORM_3D with custom data): a 3x4 basis and origin, then the custom colour.

#o is the world origin; h the yaw about up (0 faces image +x); s.x scales local x and z, s.y scales local y;
#pitch is about local z, front up when positive; roll about local x, top toward local +z when positive.
#Custom r carries nb / 255 (the nation byte); g, b and a come from custom.
static func pose16(o: Vector3, h: float, s: Vector2, pitch: float, roll: float, nb: int, custom: Color) -> PackedFloat32Array:
	var c: float = cos(h)
	var sn: float = sin(h)
	var cp: float = cos(pitch)
	var sp: float = sin(pitch)
	var cr: float = cos(roll)
	var sr: float = sin(roll)
	var yv: Vector3 = Vector3(-c * sp, cp, -sn * sp)
	var zv: Vector3 = Vector3(-sn, 0.0, c)
	var ya: Vector3 = (yv * cr + zv * sr) * s.y
	var za: Vector3 = (zv * cr - yv * sr) * s.x
	return PackedFloat32Array([c * cp * s.x, ya.x, za.x, o.x, sp * s.x, ya.y, za.y, o.y,
			sn * cp * s.x, ya.z, za.z, o.z, float(nb) / 255.0, custom.g, custom.b, custom.a])
