shader_type sky;

#include "res://Scripts/Map/Shaders/map_sky_common.gdshaderinc"

global uniform float map_curve_k;

//Sine of the angle of d above the bent sea edge in its heading; d.y when flat; mirrors MapCamera.sky_dip.
float sky_elevation(vec3 d) {
	float l = length(d.xz);
	vec2 u = d.xz / max(l, 1e-6);
	vec2 a = map_sky_dip.xy;
	float dip = 2.0 * sqrt(max(map_curve_k * (map_sky_dip.z + map_curve_k * dot(a, a)), 0.0)) + 2.0 * map_curve_k * dot(a, u);
	return (d.y + dip * l) / sqrt(1.0 + dip * dip);
}

void sky() {
	COLOR = srgb_to_linear(sky_color_srgb(sky_elevation(EYEDIR)));
}
