//Cyfrolaef mist density in world space, shared by the volume and tendril passes. The mask (MapCyfrolaefTable) holds
//the inside distance to the walled-area edge, source strength, distance to a wall piece and rise weighted strength; the
//ground image holds the land height smoothed fine and broad, and the highest land and source strength nearby. The
//mist floor rides on the broad ground, so it runs smooth over the terraces: the mist is densest at and under the floor,
//filling every hollow under it, and thins steadily upward to a top that rides on the noise, the depth greatest at the
//sources and in thick drifting patches and sinking toward the edge. The noise eats more of it the higher it climbs, so
//the top breaks into wisps. A colour field of three drifting scales swings the shade between near-black, deep and
//brighter purple and the hue between violet and deep purple, with thin glowing seams. Plume columns rise over each
//source row, widening and swaying as they climb, and ridged tongues of uneven height press against the walls under the
//wall top, with a denser band climbing the inner wall faces that thins with height and stops under the wall top. Past
//an open coast the spill image carries a thinner layer out over land past the edge only, never over the water and
//never past a wall. Two noise phases advected out from the
//sources and toward the edge blend so the flow never resets visibly.
#ifndef MAP_CYF_COMMON
#define MAP_CYF_COMMON

#include "res://Scripts/Map/Shaders/map_weather_common.gdshaderinc"

uniform sampler2D cyf_mask : filter_linear, repeat_disable;
uniform sampler2D cyf_ground : filter_linear, repeat_disable;
uniform sampler2D cyf_spill : filter_linear, repeat_disable;
//Lift byte per land block (MapData.block_lift): nation in bits 0..6, no lift in bit 7.
uniform sampler2D cyf_nation : filter_nearest, repeat_disable;
uniform sampler3D cyf_noise : filter_linear, repeat_enable;
uniform sampler3D cyf_cells : filter_linear, repeat_enable;
uniform vec3 cyf_tint = vec3(0.79, 0.7, 1.0);
uniform vec3 cyf_shadow = vec3(0.23, 0.16, 0.31);
uniform vec3 cyf_glow = vec3(0.64, 0.3, 1.0);
//Band Top (layer depth at full source), Thin Height, Pooling (share of a hollow's depth under the broad ground the
//layer top climbs), Density.
uniform vec4 cyf_band = vec4(16.0, 5.0, 0.5, 1.0);
//Source rows (MapCyfrolaefTable): xy start and zw end in image px, the end equal to the start for a point; x strength,
//y radius px, z rise, w 1 for a segment.
uniform vec4 cyf_src_ab[8];
uniform vec4 cyf_src_k[8];
uniform int cyf_src_n = 0;
//Base Density, Border Pressure, Border Width, Noise Scale.
uniform vec4 cyf_border = vec4(0.1, 0.9, 10.0, 90.0);
//Wind Drift px per s, flow px per s out from the sources, rise per s, use cells (0 or 1).
uniform vec4 cyf_flow = vec4(2.0, 6.0, 0.6, 0.0);
uniform float cyf_plume_h = 110.0;
//Wall Reach in image px, Wall Height in world units.
uniform vec2 cyf_wall = vec2(36.0, 12.0);
//Coast Density, Wall Climb, Climb Density, sea surface world y.
uniform vec4 cyf_coast = vec4(0.6, 0.75, 1.0, 12.0);
//Show fade written by MapCyfrolaefMist.
uniform float fade = 0.0;

const vec2 CYF_ORIGIN = vec2(560.0, 1160.0);
const vec2 CYF_SPAN = vec2(1520.0, 960.0);
//Wall distance in image px where the wall climb band is full and where it ends; least spill weight that shows.
const vec2 CYF_FACE = vec2(10.0, 48.0);
const float CYF_SPILL_MIN = 0.004;
const float CYF_FLOW_PERIOD = 8.0;
const vec2 CYF_WIND = vec2(0.8, -0.6);
//Coverage patch period in image px.
const float CYF_PATCH_PX = 1600.0;
//Rolling bank period in image px; the bank noise cut, the ease width over it and the cut drop at a full source.
const float CYF_BANK_PX = 210.0;
const vec3 CYF_BANK_CUT = vec3(0.5, 0.3, 0.2);
//Edge ease in image px where the nearest edge is a wall face.
const float CYF_WALL_EASE = 10.0;
//Thinning rate of the layer profile over its height share.
const float CYF_THIN = 2.2;
//World units under the layer floor the mist reaches before it fades out, inside the edge and in the coastal spill.
const vec2 CYF_UNDER = vec2(-60.0, -28.0);
const vec2 CYF_SPILL_UNDER = vec2(-9.0, -4.0);
//Spill fray: billow noise threshold at full and at no spill, the spill weight where it is full, and the threshold ease.
const vec4 CYF_FRAY = vec4(0.4, 0.85, 0.6, 0.15);
//Colour field periods in image px: broad, middle and fine.
const vec3 CYF_COLOUR_PX = vec3(520.0, 150.0, 46.0);
//World units the layer floor sits under the broad ground, so the densest mist lies in the ground and the surface
//already sits in the thinning part.
const float CYF_SINK = 5.0;
//Vertical squeeze of the billow noise, so the billows change over the layer height and the top breaks unevenly.
const float CYF_NOISE_RISE = 3.0;
//Open edge front wander period in image px.
const float CYF_FRONT_PX = 150.0;
//Least body share on a hilltop, reached HILL_RISE world units over the broad ground.
const float CYF_HILL = 0.12;
const float CYF_HILL_RISE = 10.0;
//Least and greatest share of the layer depth the top reaches as the noise runs low to high.
const vec2 CYF_TOP = vec2(0.2, 1.3);
//Noise threshold the mist survives at the foot and at the top of the layer.
const vec2 CYF_ERODE = vec2(0.3, 0.85);
//Plume density share, and the height and width share of a segment plume.
const float CYF_PLUME_GAIN = 1.0;
const float CYF_SEG_PLUME = 0.6;
//Plume column radius as a share of the source Radius at the foot and the top; image px between the columns along a
//segment; puff rise in world units per second, puff phase in radians per world unit of height, and the puff phase
//noise scale per image px, fine enough that the puffs break into lumps across a column rather than level bands.
const vec2 CYF_PLUME_R = vec2(0.12, 0.3);
//Column sway at its top as a share of the source Radius.
const float CYF_PLUME_SWAY = 0.12;
const float CYF_PLUME_COLS = 48.0;
const float CYF_PUFF_RISE = 6.0;
const float CYF_PUFF_FREQ = 0.12;
const float CYF_PUFF_PX = 0.12;
const int CYF_MAX_SOURCES = 8;
//Doublings of linear brightness under white the shade steps span; darker mist keeps its own shade.
const float CYF_SHADE_OCTAVES = 5.0;
//Block cells across one clump of the dither threshold, its share of per block grain, and the block brightness swing.
const float CYF_CLUMP = 3.0;
const float CYF_GRAIN = 0.35;
const float CYF_MOTTLE = 0.36;
//Share of its own colour the mist keeps however dark the sky.
const float CYF_SELF_LIT = 0.75;
//View lift: the most the layer stretches upward, the look point distance in world units from the walled-area bounds
//where it starts and where it is full, and the view pitch in degrees under which it is full and where it is gone.
const float CYF_LIFT_MAX = 18.0;
const vec2 CYF_LIFT_FAR = vec2(60.0, 460.0);
//Bounds in image px (low xy, high xy) of the mask texels inside the walled area.
const vec4 CYF_WALLED = vec4(912.0, 1328.0, 1976.0, 1848.0);
const vec2 CYF_LIFT_PITCH = vec2(38.0, 48.0);
//Inside distance in image px over which the view stretch eases in from the walled-area edge, so the spill past it
//keeps its height.
const float CYF_LIFT_EDGE = 24.0;
//Far bank: density at the ground at full lift, the world units over which it thins by e, the inside distance in image
//px over which it eases in from the edge, and its top in world units over the land; the lift shares over which its top
//rises and its density grows, and the density share the low billows keep with the billow noise band where they reach full.
const vec4 CYF_FAR = vec4(0.12, 100.0, 120.0, 360.0);
const vec2 CYF_FAR_EASE = vec2(0.1, 0.5);
const vec3 CYF_FAR_LUMP = vec3(0.3, 0.3, 0.7);

//Mask at img with R and B in image px, G and A in 0..1.
vec4 cyf_mask_at(vec2 img) {
	vec2 uv = (img - CYF_ORIGIN) / CYF_SPAN;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return vec4(0.0);
	}
	vec4 m = texture(cyf_mask, uv);
	return vec4(m.r * 255.0, m.g, m.b * 255.0, m.a);
}

//Share 0..1 of the spill that billow noise n keeps at spill weight s: the weak far reach survives only on the high
//billows, so the spill ends in ragged tongues and patches.
float cyf_spill_fray(float s, float n) {
	float thr = mix(CYF_FRAY.y, CYF_FRAY.x, smoothstep(0.0, CYF_FRAY.z, s));
	return smoothstep(thr - CYF_FRAY.w, thr + CYF_FRAY.w, n);
}

//Source strength (mask G) past which the mist runs on outside the walled edge, and where it is full there, so the
//rubble around a strong source past the edge keeps its mist.
const vec2 CYF_SRC_OUT = vec2(0.84, 0.96);

//Edge share 0..1 of the mist outside the walled edge at mask m and billow noise n: around the strongest sources only,
//frayed like the spill.
float cyf_src_out(vec4 m, float n) {
	if (m.g <= CYF_SRC_OUT.x) {
		return 0.0;
	}
	float k = smoothstep(CYF_SRC_OUT.x, CYF_SRC_OUT.y, m.g);
	return k * cyf_spill_fray(k, n);
}

//Coastal spill weight 0..1 at img; 0 outside the mask rect.
float cyf_spill_at(vec2 img) {
	vec2 uv = (img - CYF_ORIGIN) / CYF_SPAN;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return 0.0;
	}
	return texture(cyf_spill, uv).r;
}

//True where img lies on a land block, false over the sea and lakes, so no mist past the walled edge lies on water.
bool cyf_land(vec2 img) {
	if (!has_ground) {
		return true;
	}
	ivec2 size = textureSize(ground_level, 0);
	ivec2 block = clamp(ivec2(floor(img * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	return (int(texelFetch(ground_level, block, 0).r * 255.0 + 0.5) & 63) >= 2;
}

//World units the hover lift raises the land block under img: its nation's eased lift, none on an islet or the sea.
float cyf_lift_at(vec2 img) {
	if (!has_ground) {
		return 0.0;
	}
	ivec2 size = textureSize(cyf_nation, 0);
	ivec2 block = clamp(ivec2(floor(img * 0.5)), ivec2(0), max(size - ivec2(1), ivec2(0)));
	int b = int(texelFetch(cyf_nation, block, 0).r * 255.0 + 0.5);
	if (b >= 128 || (int(texelFetch(ground_level, block, 0).r * 255.0 + 0.5) & 63) < 2) {
		return 0.0;
	}
	return group_lift(KIND_NATION, b);
}

//Top y of the land block under img as drawn, the hover lift included.
float cyf_block_y(vec2 img) {
	return weather_ground_y(img) + cyf_lift_at(img);
}

//Smoothed ground at img: x fine and y broad world y, z the highest land y and w the highest source strength nearby;
//the land heights ride the hover lift of the block under img.
vec4 cyf_ground_at(vec2 img) {
	vec4 g = texture(cyf_ground, clamp((img - CYF_ORIGIN) / CYF_SPAN, vec2(0.0), vec2(1.0)));
	g.xyz += vec3(cyf_lift_at(img));
	return g;
}

//Flow at img in px per s: down the source gradient, turning toward the nearest edge as the edge nears, plus the wind
//drift, so the billows press out against the walls.
vec2 cyf_flow_at(vec2 img) {
	vec4 c = cyf_mask_at(img);
	vec4 dx = cyf_mask_at(img + vec2(12.0, 0.0)) - cyf_mask_at(img - vec2(12.0, 0.0));
	vec4 dz = cyf_mask_at(img + vec2(0.0, 12.0)) - cyf_mask_at(img - vec2(0.0, 12.0));
	vec2 g = vec2(dx.g, dz.g);
	vec2 r = vec2(dx.r, dz.r);
	vec2 out_dir = -g / max(length(g), 0.05);
	vec2 to_edge = -r / max(length(r), 8.0);
	float near = 1.0 - smoothstep(cyf_border.z * 0.2, cyf_border.z, c.r);
	return mix(out_dir, to_edge, near) * cyf_flow.y + CYF_WIND * cyf_flow.x;
}

//Low frequency coverage 0..1 at img and time t: thick and thin patches drifting with the wind.
float cyf_patch(vec2 img, float t) {
	vec2 q = (img + CYF_WIND * cyf_flow.x * t * 0.5) / CYF_PATCH_PX;
	float n = texture(cyf_noise, vec3(q.x, 0.37, q.y)).r;
	return clamp((n - 0.5) * 2.6 + 0.5, 0.0, 1.0);
}

//Rolling bank share 0..1 at img, h world units over the ground, source strength src and time t: mid scale noise
//drifting with the wind and rolling slowly over the height, cut so the layer breaks into banks and wisps with clear
//gaps between them; the cut eases lower toward the sources, so the mist there gathers thicker.
float cyf_banks(vec2 img, float h, float src, float t) {
	vec2 q = (img - CYF_WIND * cyf_flow.x * t * 1.5) / CYF_BANK_PX;
	float n = texture(cyf_noise, vec3(q.x, 0.19 + h * 0.012 + t * 0.003, q.y)).r;
	n = (n - 0.5) * 2.4 + 0.5;
	float cut = CYF_BANK_CUT.x - CYF_BANK_CUT.z * src;
	return smoothstep(cut, cut + CYF_BANK_CUT.y, n);
}

float cyf_noise_t(vec2 img, float h, vec2 flow, float rise, float t, bool detail) {
	float s = 1.0 / (cyf_border.w * 4.0);
	float ph1 = fract(t / CYF_FLOW_PERIOD);
	float ph2 = fract(t / CYF_FLOW_PERIOD + 0.5);
	float climb = t * cyf_flow.z * (0.3 + rise * 3.0);
	vec3 p = vec3(img.x, (h - climb) * CYF_NOISE_RISE, img.y) * s;
	vec3 warp = vec3(texture(cyf_noise, p * 0.31 + vec3(0.13, t * 0.002, 0.71)).r - 0.5, 0.0,
		texture(cyf_noise, p * 0.31 + vec3(0.57, 0.29, t * 0.002)).r - 0.5);
	p += warp * 0.55;
	vec3 o1 = vec3(flow.x, 0.0, flow.y) * (ph1 * CYF_FLOW_PERIOD * s);
	vec3 o2 = vec3(flow.x, 0.0, flow.y) * (ph2 * CYF_FLOW_PERIOD * s);
	float blend = abs(1.0 - 2.0 * ph1);
	float n = mix(texture(cyf_noise, p - o1).r, texture(cyf_noise, p - o2 + 0.37).r, blend);
	if (detail) {
		float d = mix(texture(cyf_noise, (p - o1) * 2.7 + 0.21).r, texture(cyf_noise, (p - o2) * 2.7 + 0.59).r, blend);
		n = n * 0.72 + d * 0.28;
		if (cyf_flow.w > 0.5) {
			float c = mix(texture(cyf_cells, (p - o1) * 1.7).r, texture(cyf_cells, (p - o2) * 1.7).r, blend);
			n = n * 0.75 + (1.0 - c) * 0.25;
		}
	}
	return clamp((n - 0.5) * 2.0 + 0.5, 0.0, 1.0);
}

float cyf_noise_at(vec2 img, float h, vec2 flow, float rise) {
	return cyf_noise_t(img, h, flow, rise, TIME, true);
}

//Share of the full mist height allowed at wall distance b px: none of it past the wall top at the face.
float cyf_wall_hold(float b) {
	return smoothstep(cyf_wall.x * 0.5, cyf_wall.x * 2.5, b);
}

//Share 0..1 of the nearest walled-area edge at mask m that is a wall face rather than open coast or cliff.
float cyf_walled(vec4 m) {
	return 1.0 - smoothstep(12.0, 60.0, m.b - m.r);
}

//Open edge front width share 0.15..1.85 at img, 1 on average: slow noise along the edge, so the front wanders.
float cyf_front(vec2 img) {
	vec2 q = img / CYF_FRONT_PX;
	float w = texture(cyf_noise, vec3(q.x, 0.71, q.y)).r * 0.65 + texture(cyf_noise, vec3(q.y, 0.43, q.x) * 2.3).r * 0.35;
	return 0.15 + 1.7 * clamp((w - 0.5) * 2.8 + 0.5, 0.0, 1.0);
}

//Edge ease 0..1 at mask m, front wander share front (cyf_front) and billow noise n: over CYF_WALL_EASE px where the
//nearest edge is a wall face, so the mist presses up to it, and over about Border Width where it is open coast or the
//gap past the wall ends, widened and narrowed by the front wander and the noise so the front frays and winds, eased in
//slowly so the mist thins out toward it, and narrower where a source lies near the edge.
float cyf_edge(vec4 m, float front, float n) {
	float open_w = cyf_border.z * (0.6 + 0.5 * front) * (0.6 + 0.8 * n) * (1.0 - 0.7 * m.g);
	float k = smoothstep(0.0, mix(open_w, CYF_WALL_EASE, cyf_walled(m)), m.r);
	return mix(k * k, k, cyf_walled(m));
}

//Wall climb band share 0..1 at wall distance b px: full at the face, gone CYF_FACE.y px off.
float cyf_wall_face(float b) {
	return 1.0 - smoothstep(CYF_FACE.x, CYF_FACE.y, b);
}

//Wall pressure 0..1 at wall distance b px: strongest at the face, gone past three Wall Reach.
float cyf_near_wall(float b) {
	return 1.0 - smoothstep(0.0, cyf_wall.x * 3.0, b);
}

//Layer floor world y at ground texel g: just under the broad ground, so terrace steps leave no line in the mist and
//the land under the broad ground lies in the dense foot of the layer.
float cyf_floor(vec4 g) {
	return g.y - CYF_SINK;
}

//Mist amount 0..1 at source strength src and coverage patch: the sources or the patchy base, cut back in thin patches.
float cyf_amount(float src, float patch) {
	return max(src, cyf_border.x * mix(0.1, 1.6, patch)) * mix(0.35, 1.0, patch);
}

//Layer depth over the level ground at amount amt, edge ease e and coverage patch.
float cyf_depth(float amt, float e, float patch) {
	return cyf_band.x * (0.2 + 0.8 * amt) * (0.7 + 0.6 * patch) * e;
}

//Extra layer depth in world units at ground texel g: Pooling of the depth of a hollow under the broad ground.
float cyf_pool(vec4 g) {
	return cyf_band.z * max(g.y - g.x, 0.0);
}

//Body share at ground texel g: 1 in hollows and on level land, down to CYF_HILL on a hilltop over the broad ground.
float cyf_hill(vec4 g) {
	return mix(1.0, CYF_HILL, smoothstep(4.0, CYF_HILL_RISE, g.x - g.y));
}

//Layer profile at u, the height over the floor as a share of the layer top: full at and under the floor, so the mist
//runs on into the ground with no line where it meets it, thinning steadily upward to none at the top.
float cyf_profile(float u) {
	float k = max(u, 0.0);
	return exp(-CYF_THIN * k) * (1.0 - smoothstep(0.45, 1.0, k));
}

//Share 0..1 of the mist billow noise n keeps at u, the height share of the layer: nearly all of it low, only the
//strongest billows near the top.
float cyf_erode(float n, float u) {
	float thr = mix(CYF_ERODE.x, CYF_ERODE.y, clamp(u, 0.0, 1.0));
	return smoothstep(thr - 0.1, thr + 0.2, n);
}

//Layer top in world units over the level ground at amount amt, edge ease e, coverage patch and billow noise n.
float cyf_top(float amt, float e, float patch, float n) {
	return cyf_depth(amt, e, patch) * mix(CYF_TOP.x, CYF_TOP.y, n) + cyf_band.y;
}

//Wall tongue top in world units at wall nearness near, ridged noise ridge and coverage patch: well under the wall top
//and uneven.
float cyf_tongue_top(float near, float ridge, float patch) {
	return cyf_wall.y * (0.25 + 0.5 * near) * (0.4 + 0.6 * ridge * (0.5 + 0.5 * patch));
}

//Layer top t in world units over the floor, eased toward Wall Height over the broad ground, so tall tops flatten out
//under the wall top while low ones keep their height.
float cyf_top_held(float t) {
	return t * inversesqrt(sqrt(1.0 + pow(t / (cyf_wall.y + CYF_SINK), 4.0)));
}

//Plume height of source row i in world units over the fine ground: Plume Height times its rise, less on a segment.
float cyf_plume_top(int i) {
	vec4 k = cyf_src_k[i];
	return cyf_plume_h * k.z * mix(1.0, CYF_SEG_PLUME, k.w);
}

//Image px offset from source row i to img.
vec2 cyf_source_off(int i, vec2 img) {
	vec4 ab = cyf_src_ab[i];
	vec2 p = img - ab.xy;
	vec2 ba = ab.zw - ab.xy;
	return p - ba * clamp(dot(p, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
}

//Plume share at img and hp world units over the fine ground at time t: the strongest of the source columns, each about
//an eighth of its Radius wide at the foot (narrower on a segment), widening, thinning and swaying as it climbs to its
//top. A segment breaks into a row of columns along its length, CYF_PLUME_COLS image px apart, and every column climbs
//in puffs that rise at CYF_PUFF_RISE world units per second.
float cyf_plume(vec2 img, float hp, float t) {
	float best = 0.0;
	for (int i = 0; i < CYF_MAX_SOURCES; i++) {
		if (i >= cyf_src_n) {
			break;
		}
		vec4 k = cyf_src_k[i];
		float top = cyf_plume_top(i);
		if (top < 1.0 || hp >= top) {
			continue;
		}
		float u = max(hp, 0.0) / top;
		float ph = float(i) * 2.1;
		vec2 sway = vec2(sin(hp * 0.05 - t * 0.4 + ph), cos(hp * 0.041 - t * 0.33 + ph * 1.3)) * k.y * CYF_PLUME_SWAY * u;
		vec2 off = cyf_source_off(i, img - sway);
		float r = k.y * mix(CYF_PLUME_R.x, CYF_PLUME_R.y, u) * mix(1.0, CYF_SEG_PLUME, k.w);
		float d2 = dot(off, off) / (r * r);
		if (d2 > 4.0) {
			continue;
		}
		float cols = mix(1.0, smoothstep(0.45, 0.62, weather_noise(img / CYF_PLUME_COLS + vec2(ph * 3.7, ph))), k.w);
		float puff = 0.5 + 0.5 * sin((hp - t * CYF_PUFF_RISE) * CYF_PUFF_FREQ + ph + weather_noise(img * CYF_PUFF_PX) * 6.0);
		best = max(best, k.x * cols * puff * exp(-d2) * (1.0 - 0.45 * u) * (1.0 - smoothstep(0.55, 1.0, u)));
	}
	return best;
}

//Density at mask m, ground texel g, world y in the ground frame, layer floor base (cyf_floor), spill weight s
//(cyf_spill_at), billow noise n, coverage patch, front wander share front, plume share pl and view stretch (cyf_view_lift),
//which stretches the layer heights over the floor; up returns the height
//share of the layer the point lies at (0 at the floor, 1 at the top or over it) and rise the share of the density the
//plumes give. The top rides on the noise and the
//noise erodes more of the mist the higher it lies, so the top breaks up; toward the walls ridged tongues of uneven
//height press at the face and a denser band climbs it, and nothing near a wall passes the wall top. Only the source
//plumes stand taller than Wall Height over the broad ground. Past the edge the spill thins the layer by Coast Density,
//the strongest sources keep a frayed layer (cyf_src_out), and both lay the floor on the fine ground or the sea surface,
//reaching only CYF_SPILL_UNDER under it, so the layer hugs the cliff and the water and no sheet hangs out over them.
float cyf_density(vec4 m, vec4 g, float y, float base, float s, float n, float patch, float front, float pl, float stretch,
		out float up, out float rise) {
	up = 1.0;
	rise = 0.0;
	float walled = 0.0;
	float e;
	vec2 reach = CYF_UNDER;
	if (m.r > 0.0) {
		walled = cyf_walled(m);
		base = mix(base, max(base, g.x - CYF_SINK), cyf_near_wall(m.b) * walled);
		e = max(cyf_edge(m, front, n), s * mix(cyf_coast.x, 1.0, smoothstep(0.0, cyf_border.z, m.r)));
	} else if (s <= CYF_SPILL_MIN && m.g <= CYF_SRC_OUT.x) {
		return 0.0;
	} else {
		e = max(cyf_coast.x * s * cyf_spill_fray(s, n), cyf_src_out(m, n));
		base = max(g.x, cyf_coast.w) - CYF_SINK;
		reach = CYF_SPILL_UNDER;
	}
	float under = smoothstep(reach.x, reach.y, y - base);
	float hf = (y - base) / stretch;
	float amt = cyf_amount(m.g, patch);
	float u = hf / cyf_top_held(cyf_top(amt, e, patch, n) + cyf_pool(g));
	up = clamp(u, 0.0, 1.0);
	float body = e * amt * cyf_hill(g) * cyf_profile(u) * cyf_erode(n, up);
	float near = cyf_near_wall(m.b);
	float ridge = 1.0 - abs(2.0 * n - 1.0);
	float pu = clamp(max(hf, 0.0) / cyf_tongue_top(near, ridge, patch), 0.0, 1.0);
	float press = cyf_border.y * near * walled * smoothstep(0.0, 4.0, m.r) * (1.0 - pu) * (1.0 - pu)
		* cyf_erode(n, 0.1 + 0.75 * pu);
	float hc = max(hf - CYF_SINK, 0.0) / max(cyf_wall.y * cyf_coast.y, 0.5);
	float climb = cyf_coast.z * cyf_wall_face(m.b) * walled * smoothstep(0.0, 4.0, m.r) * (1.0 - smoothstep(0.0, 1.0, hc))
		* cyf_erode(n, 0.2 + 0.5 * min(hc, 1.0));
	float plume = pl * e * smoothstep(0.25, 0.6, n) * CYF_PLUME_GAIN;
	float held = 1.0 - (1.0 - cyf_wall_hold(m.b)) * smoothstep(cyf_wall.y * 0.8, cyf_wall.y, hf);
	float cap = min(held, 1.0 - smoothstep(cyf_wall.y * 0.6, cyf_wall.y, hf - CYF_SINK));
	float layer = (body + press + climb) * cap;
	rise = plume * held / max(layer + plume * held, 1e-5);
	return (layer + plume * held) * cyf_band.w * under;
}

//Ray distances where the ray from eye along dir enters and leaves the walled-area rect in xz; x over y when it misses.
vec2 cyf_rect_span(vec3 eye, vec3 dir) {
	vec2 lo = CYF_ORIGIN - MAP_PAD;
	vec2 d = vec2(abs(dir.x) < 1e-5 ? 1e-5 : dir.x, abs(dir.z) < 1e-5 ? 1e-5 : dir.z);
	vec2 ta = (lo - eye.xz) / d;
	vec2 tb = (lo + CYF_SPAN - eye.xz) / d;
	return vec2(max(max(min(ta.x, tb.x), min(ta.y, tb.y)), 0.0), min(max(ta.x, tb.x), max(ta.y, tb.y)));
}

//Share 0..1 of the full view lift at view stretch (cyf_view_lift).
float cyf_lift_share(float stretch) {
	return clamp((stretch - 1.0) / (CYF_LIFT_MAX - 1.0), 0.0, 1.0);
}

//Highest world y the layer, the wall tongues or the far bank (cyf_far_bank) reach over ground texel g at view stretch
//(cyf_view_lift), from the highest land and source strength nearby: no more than Wall Height over it, stretched by it,
//or the far bank top once the view lifts. The plume columns stand over it (cyf_plume_span).
float cyf_layer_reach(vec4 g, float stretch) {
	float amt = max(g.w, cyf_border.x * 1.4);
	float land = max(g.z, g.y + 4.0);
	float layer = land + (min(cyf_top(amt, 1.0, 1.0, 1.0), cyf_wall.y) + CYF_SINK) * stretch - CYF_SINK;
	return max(layer, land + CYF_FAR.w * smoothstep(0.0, CYF_FAR_EASE.x, cyf_lift_share(stretch)));
}

//Far bank density at mask m, h world units over the broad ground, billow noise n and lift share (cyf_lift_share):
//a tall soft body over the walled area, densest at the ground and thinning upward over CYF_FAR.y, gone at CYF_FAR.w,
//easing in over CYF_FAR.z image px inside the edge, so seen from far out at a low pitch the mist builds up over the
//wall line while none stands past the walls. The billows show low down only, since the stretched noise runs in
//upright streaks higher up.
float cyf_far_bank(vec4 m, float h, float n, float share) {
	if (share <= 0.0 || m.r <= 0.0) {
		return 0.0;
	}
	float body = exp(-max(h, 0.0) / CYF_FAR.y) * (1.0 - smoothstep(CYF_FAR.w * 0.5, CYF_FAR.w, h));
	float lump = mix(CYF_FAR_LUMP.x, 1.0, smoothstep(CYF_FAR_LUMP.y, CYF_FAR_LUMP.z, n));
	lump = mix(lump, 1.0, smoothstep(0.0, CYF_FAR.y, h));
	return smoothstep(0.0, CYF_FAR_EASE.y, share) * CYF_FAR.x * smoothstep(0.0, CYF_FAR.z, m.r) * body * lump;
}

//Vertical stretch of the layer for a view looking along fwd at the look point map_curve.xy: 1 while the look point
//lies within CYF_LIFT_FAR.x of the walled-area bounds or the view looks steeply down, easing up to CYF_LIFT_MAX far
//out at a low pitch, so from far away the layer rises over the wall line rather than lying flat behind it.
float cyf_view_lift(vec3 fwd) {
	vec2 off = max(max(CYF_WALLED.xy - MAP_PAD - map_curve.xy, map_curve.xy - CYF_WALLED.zw + MAP_PAD), vec2(0.0));
	float pitch = degrees(asin(clamp(-fwd.y, 0.0, 1.0)));
	float low = 1.0 - smoothstep(CYF_LIFT_PITCH.x, CYF_LIFT_PITCH.y, pitch);
	return 1.0 + (CYF_LIFT_MAX - 1.0) * smoothstep(CYF_LIFT_FAR.x, CYF_LIFT_FAR.y, length(off)) * low;
}

//View stretch at mask m: the full stretch past CYF_LIFT_EDGE inside the walled area, none at its edge and past it.
float cyf_stretch_at(vec4 m, float stretch) {
	return 1.0 + (stretch - 1.0) * smoothstep(0.0, CYF_LIFT_EDGE, m.r);
}

float cyf_cross(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

//Nearest pass in xz of the ray from eye along dir to the point or segment of source row i: xy the nearest source
//point in world xz, z the ray distance there and w the xz distance between them.
vec4 cyf_source_pass(int i, vec3 eye, vec3 dir) {
	vec2 d = dir.xz;
	float dd = max(dot(d, d), 1e-6);
	vec2 a = cyf_src_ab[i].xy - MAP_PAD;
	vec2 ba = cyf_src_ab[i].zw - cyf_src_ab[i].xy;
	float cr = cyf_cross(d, ba);
	float s = abs(cr) > 1e-4 ? clamp(cyf_cross(d, eye.xz - a) / cr, 0.0, 1.0) : 0.5;
	vec2 q = a + ba * s;
	float tq = dot(q - eye.xz, d) / dd;
	return vec4(q, tq, length(eye.xz + d * tq - q));
}

//Ray distances [x, y] over which the ray from eye along dir passes through the plume columns, y_eye being the eye
//height in the ground frame: for each source the ray's nearest pass, widened to the column's reach with its sway and
//clipped between its foot and top. x > y where no column lies on the ray.
vec2 cyf_plume_span(vec3 eye, vec3 dir, float y_eye) {
	vec2 span = vec2(1e9, -1e9);
	float dd = max(dot(dir.xz, dir.xz), 1e-6);
	vec2 dn = dir.xz * inversesqrt(dd);
	for (int i = 0; i < CYF_MAX_SOURCES; i++) {
		if (i >= cyf_src_n) {
			break;
		}
		float top = cyf_plume_top(i);
		vec4 k = cyf_src_k[i];
		vec4 pass = cyf_source_pass(i, eye, dir);
		float r = k.y * (1.5 * CYF_PLUME_R.y * mix(1.0, CYF_SEG_PLUME, k.w) + CYF_PLUME_SWAY);
		if (top < 1.0 || k.x <= 0.0 || pass.w >= r || pass.z <= 0.0) {
			continue;
		}
		vec2 ba = cyf_src_ab[i].zw - cyf_src_ab[i].xy;
		float len = length(ba);
		float sn = len > 0.5 ? abs(cyf_cross(dn, ba / len)) : 1.0;
		float half_xz = min(sqrt(r * r - pass.w * pass.w) / max(sn, 0.05), 0.5 * len * sqrt(1.0 - sn * sn) + r);
		float half_t = half_xz * inversesqrt(dd);
		float foot = cyf_ground_at(pass.xy + MAP_PAD).x;
		float t0 = max(pass.z - half_t, (y_eye - foot - top) / -dir.y);
		float t1 = min(pass.z + half_t, (y_eye - foot) / -dir.y);
		if (t1 > t0) {
			span = vec2(min(span.x, t0), max(span.y, t1));
		}
	}
	return span;
}

//Share 0..1 of a plume column core the ray from eye along dir passes through before distance t_max, y_eye being the
//eye height in the ground frame: the strongest source at the ray's nearest pass, or at t_max where the ray meets the
//scene first, by the column width at that height.
float cyf_column_cover(vec3 eye, vec3 dir, float y_eye, float t_max) {
	float best = 0.0;
	for (int i = 0; i < CYF_MAX_SOURCES; i++) {
		if (i >= cyf_src_n) {
			break;
		}
		float top = cyf_plume_top(i);
		vec4 k = cyf_src_k[i];
		vec4 pass = cyf_source_pass(i, eye, dir);
		if (top < 1.0 || pass.z <= 0.0) {
			continue;
		}
		float t = min(pass.z, t_max);
		float u = max(y_eye + dir.y * t - cyf_ground_at(pass.xy + MAP_PAD).x, 0.0) / top;
		if (u >= 1.0) {
			continue;
		}
		vec2 off = eye.xz + dir.xz * t - pass.xy;
		float r = k.y * (mix(CYF_PLUME_R.x, CYF_PLUME_R.y, u) * mix(1.0, CYF_SEG_PLUME, k.w) + CYF_PLUME_SWAY * u);
		best = max(best, k.x * exp(-dot(off, off) / (r * r)) * (1.0 - smoothstep(0.55, 1.0, u)));
	}
	return best;
}

//Weather and nation graded day and night colour of c at img, without the flash; the mist gives off a faint light of its
//own, so at night and under dark skies it keeps CYF_SELF_LIT of its colour.
vec3 cyf_graded(vec3 c, vec2 img) {
	return max(weather_grade_at(c * map_daylight * mix(vec3(1.0), MAP_NIGHT_MUL, map_night), img), c * CYF_SELF_LIT);
}

//Colour field 0..1 at img, world height h over the ground and time t: x the shade, y the hue, z the glowing seams.
//Three world anchored noise scales drift at their own pace and heading and climb slowly, so the shades shift and
//curl as they pass at every zoom; the seams are the thin ridges of the middle scale where the shade runs high.
vec3 cyf_colour_at(vec2 img, float h, float t) {
	vec3 q = vec3(img.x, h * 3.0, img.y);
	vec3 d1 = vec3(CYF_WIND.x * 4.0, -2.0, CYF_WIND.y * 4.0) * t;
	vec3 d2 = vec3(-CYF_WIND.y * 6.0, -3.0, CYF_WIND.x * 6.0) * t;
	vec3 d3 = vec3(CYF_WIND.x * 9.0, -5.0, -CYF_WIND.y * 7.0) * t;
	float a1 = texture(cyf_noise, (q - d1) / CYF_COLOUR_PX.x).r;
	float a2 = texture(cyf_noise, (q - d2) / CYF_COLOUR_PX.y + vec3(0.31, 0.53, 0.17)).r;
	float a3 = texture(cyf_noise, (q - d3) / CYF_COLOUR_PX.z + vec3(0.67, 0.11, 0.43)).r;
	float b = texture(cyf_noise, (q - d2) / (CYF_COLOUR_PX.x * 0.6) + vec3(0.41, 0.17, 0.83)).r;
	float shade = clamp((a1 * 0.5 + a2 * 0.32 + a3 * 0.18 - 0.5) * 3.0 + 0.5, 0.0, 1.0);
	float ridge = 1.0 - abs(2.0 * a2 - 1.0);
	float seam = smoothstep(0.86, 0.97, ridge) * smoothstep(0.4, 0.75, a1 * 0.6 + a3 * 0.4);
	return vec3(shade, clamp((b - 0.5) * 2.6 + 0.5, 0.0, 1.0), seam);
}

//Mist colour from the graded dark and mid tints at light share light (0..1) and colour field cf: weighted to the
//near-black and middle tones, a brighter purple only where the field and the light both run high, the hue swinging
//from a cool violet to a deep purple and never toward magenta.
vec3 cyf_palette(vec3 dark, vec3 mid, float light, vec3 cf) {
	float v = clamp(0.1 + light * 0.5 + (cf.x - 0.5) * 1.6, 0.0, 1.0);
	vec3 c = mix(dark, mid, smoothstep(0.0, 0.8, v)) + mid * 0.4 * smoothstep(0.75, 1.0, v);
	return c * mix(vec3(0.82, 0.95, 1.15), vec3(1.05, 0.72, 0.92), cf.y);
}

//Glow share 0..1 of the colour field cf: the thin seams.
float cyf_colour_glow(vec3 cf) {
	return cf.z * (0.7 + 0.3 * cf.y);
}

//Dither threshold 0..1 of the whole block cell: value noise over CYF_CLUMP cells with a share of per block grain,
//stretched toward an even spread, so two levels meet in ragged clumps of blocks.
float cyf_dither(vec2 cell) {
	float v = mix(weather_noise(floor(cell) / CYF_CLUMP + 0.5), weather_hash(floor(cell) + 0.37), CYF_GRAIN);
	return clamp((v - 0.5) * 1.8 + 0.5, 0.0, 1.0);
}

//Brightness share of the whole block cell, about 1: slow block noise, so a broad sheet of one level breaks up.
float cyf_mottle(vec2 cell) {
	float v = weather_noise(floor(cell) / (CYF_CLUMP * 2.3) + vec2(17.3, 5.1)) * 0.7 + weather_hash(floor(cell) + 3.1) * 0.3;
	return 1.0 + (v - 0.5) * 2.0 * CYF_MOTTLE;
}

//v (0..1) cut to steps flat levels; across each step between two levels the dither threshold d picks the upper one by
//the share v has climbed. Under 1 step the value passes as is.
float cyf_steps(float v, float steps, float d) {
	if (steps < 1.0) {
		return v;
	}
	float f = max(v, 0.0) * steps;
	return (floor(f) + step(d, fract(f))) / steps;
}

//Linear colour c with its brightness cut to steps levels over CYF_SHADE_OCTAVES doublings under white and the hue
//kept, so dark and bright mist step alike; mist darker than the lowest level keeps its shade.
vec3 cyf_shade_steps(vec3 c, float steps, float d) {
	float lum = max(max(c.r, c.g), c.b);
	float v = 1.0 + log2(max(lum, 1e-6)) / CYF_SHADE_OCTAVES;
	if (steps < 1.0 || v <= 0.0) {
		return c;
	}
	float q = cyf_steps(min(v, 1.0), steps, d);
	return c * exp2((q - 1.0) * CYF_SHADE_OCTAVES) / lum;
}

//Lightning light at img: the flash colour by its world positioned strength.
vec3 cyf_flash(vec2 img) {
	return map_flash.rgb * min(flash_k_at(img), 1.5);
}

#endif
