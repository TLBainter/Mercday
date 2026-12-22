shader_type spatial;
//Sea plane: palette colour of the cell under each fragment inside the map rect, flat water_color outside.
//Water cells read map_shore_dist (cells to the nearest land, bridge deck or building) for a foam rim and wave bands that
//roll toward the land; both show at every footprint. Motion comes from the MapWaterClock uniforms (wrapped offsets on a
//lattice that repeats every WATER_HASH_PERIOD cells) and, at MINIMAL, from the looping map_water_frame.
//Every lookup that shapes the sea samples at the centre of the WATER_GRID image px cell holding the fragment, and the
//noise, crest, band and foam tints round to WATER_POSTER levels with a per cell jitter, so the sea reads in square cells.
//The map_water_tide cycle surges the pattern, shallows, bands and foam toward land and back within WATER_TIDE_REACH shore
//cells; open sea past the reach keeps the wind drift.
//Tiers by map_water_quality:
//Minimal: rim and toward-land bands, a 24 frame loop that holds one tide cycle. Low: domain-warped drift noise that
//displaces the colour and shore lookups, windward crest shading, backwash bands and breaking shore foam. Average and High: 2
//noise octaves. Ultra: Average plus, on the WaterFine clipmap (water_fine 1), the vertex swell from the same drift noise,
//faded by footprint, shore and mesh step.
//Tiers by map_light_quality, at every water tier: Minimal: sun flecks lit by one noise slope along the sun. Low: flecks
//lit by the full noise slope. Average and High: plus the fresnel sky mix. Ultra: plus the slope shading toward the sun.
//At water MINIMAL the slope comes from the band crests and noise on a loop of map_water_frame, so the loop stays exact.
//Drift noise and crest colour cut out at the middle of the footprint fade; past WATER_FP_OFF or in the edge fade only rim
//and bands remain.
render_mode unshaded, depth_draw_opaque;

#include "res://Scripts/Map/Shaders/map_common.gdshaderinc"

global uniform sampler2D map_cell_index : filter_nearest;
global uniform sampler2D map_palette : filter_nearest;
global uniform sampler2D map_light_map : filter_nearest;
global uniform sampler2D map_nation_field : filter_linear;
global uniform sampler2D map_shore_dist : filter_nearest;
global uniform float map_water_cover;
//xy centre image px, z radius px, w state 0..1 of the roughest sea near the view; a radius of 0 covers the map.
global uniform vec4 map_sea_state;
global uniform vec4 map_fog;
uniform vec4 water_color = vec4(0.149, 0.243, 0.384, 1.0);
//1 on the WaterFine clipmap, which takes the vertex swell at water ULTRA; the outer plane stays flat.
instance uniform float water_fine : hint_range(0.0, 1.0) = 0.0;
//Camera target minus the clipmap centre in world units; MapWaterMesh.follow.
instance uniform vec2 water_focus = vec2(0.0);

//BakePalette empty and reserved slots never show on the sea.
const int PALETTE_EMPTY = 126;
const int PALETTE_RESERVED = 127;
const int WATER_INDEX_MIN = 128; //first palette index that is water

const int SHORE_DIST_MAX = 15; //mirrors BakeShoreDist.SHORE_DIST_MAX; larger texels are open sea
const float SHORE_OPEN = 16.0; //shore distance used for open sea
const float SHORE_COAST = 0.5; //shore distance on the coastline, halfway between a water and a land cell centre
const float WATER_HASH_PERIOD = 512.0; //mirrors MapConst.WATER_HASH_PERIOD; noise lattice repeat in cells
const int WATER_LOW_FRAMES = 24; //mirrors MapConst.WATER_LOW_FRAMES
const float WAVE_LEN = 6.0; //mirrors MapConst.WATER_WAVE_LEN; band spacing in cells
const float WAVE_SHARP = 3.0; //crest narrowing exponent
const float WAVE_FALLOFF = 6.0; //cells over which band strength falls to 1/e
const float WAVE_FADE_FROM = 12.0; //shore distance where bands start fading to none at SHORE_OPEN
const float WAVE_WARP = 0.4; //band phase wobble in cells
const float WAVE_WARP_SCALE = 1.0 / 20.0; //wobble noise cells per image px
const float WAVE_COAST_SCALE = 1.0 / 48.0; //band strength noise cells per image px along the coast
const float WAVE_BACK_SPEED = 0.5; //backwash speed as a share of the band speed
const float WAVE_BACK_GAIN = 0.5; //backwash strength as a share of the toward-land band
const float WAVE_BAND_MEAN = 0.3125; //mean crest value over one period, shown once bands are too fine to draw
const float WAVE_AA_FULL = 8.0; //screen px per band period where bands draw in full
const float WAVE_AA_MEAN = 4.0; //screen px per band period where bands become their mean
const float WATER_WAVE_TINT = 0.35; //band lightness swing at the shore
const float WATER_RIM_IN = 0.6; //shore distance where the rim is full
const float WATER_RIM_OUT = 1.2; //shore distance where the rim has faded out
const float WATER_RIM_MIX = 0.40; //rim foam mix
const float WATER_BREAK_IN = 1.2; //shore distance where breaking foam is full
const float WATER_BREAK_OUT = 1.8; //shore distance where breaking foam has faded out
const float WATER_TRAIL = 1.5; //breaking foam trail length behind a crest in cells
const float WATER_CHURN_SCALE = 1.0 / 6.0; //breaking foam noise cells per image px
const float WATER_FOAM_MAX = 0.85; //breaking foam mix at full strength
const vec3 WATER_FOAM_COLOR = vec3(0.86, 0.90, 0.92); //foam tint in sRGB
const float WATER_FP_FULL = 2.5; //image px per screen px where the drift noise is at full strength
const float WATER_FP_FAR = 6.0; //footprint where the drift noise colour has faded out and the lighting starts fading
const float WATER_FP_OFF = 8.0; //footprint past which drift noise and lighting are skipped
const float WATER_COVER_SHRINK = 0.6; //near band scale when the view is all water
const float WATER_NOISE_SCALE = 1.0 / 40.0; //drift noise cells per image px
const float WATER_GRID = 4.0; //sea cell size in image px; every shaping lookup samples at the cell centre
const float WATER_POSTER = 3.0; //tint levels per unit of the drift noise, crest, band and foam mixes
const float WATER_POSTER_DITHER = 0.8; //per sea cell jitter of the posterise threshold in levels
const float WATER_WARP_AMP = 0.6; //domain warp offset in drift noise cells
const float WATER_WARP_RIDE = 0.25; //first warp layer speed as a share of the drift, so the pattern drifts one way
const float WATER_REFRACT_PX = 4.0; //colour and shore lookup displacement in image px at full warp
const float WATER_FACE_GAIN = 1.5; //windward slope to face scale
const float WATER_FACE_TINT = 0.55; //face lightness swing near land
const float WATER_FACE_TINT_CALM = 0.25; //face lightness swing on open sea
const float WATER_CREST_LO = 0.60; //drift noise where the crest body starts
const float WATER_CREST_HI = 0.85; //drift noise where the crest body is full
const float WATER_CREST_LIGHT = 1.25; //crest body colour scale
const float WATER_CREST_MIX = 1.0; //crest body mix at full strength
const float WATER_CALM_FROM = 6.0; //shore distance where the sea starts calming
const float WATER_SLOPE_DRIFT = 12.0; //drift noise slope weight in the surface slope
const float WATER_SLOPE_BAND = 2.0; //band crest slope weight in the surface slope
const float WATER_SLOPE_EPS = WATER_GRID * WATER_NOISE_SCALE; //finite difference step: one sea cell in drift noise cells
const float WATER_LOW_ORBIT = 0.75; //radius in noise cells of the circle the MINIMAL slope noise runs once per loop
const float WATER_SHADE_MAX = 0.08; //slope shading lightness swing
const float WATER_FRESNEL_MAX = 0.35; //sky mix at a grazing view
const vec3 WATER_SUN = vec3(0.25, 0.57, -0.78); //world sun direction for flecks and shading
const float WATER_TIDE_AMP = 4.0; //tide surge in shore cells at the shore
const float WATER_TIDE_REACH = 15.0; //shore distance where the tide surge has fallen to none, at most SHORE_DIST_MAX
const float WATER_FLECK_SHINE = 8.0; //sun reflection exponent that scales the flecks
const float WATER_FLECK_SPEC_LO = 0.05; //sun reflection where flecks start to show
const float WATER_FLECK_SPEC_HI = 0.3; //sun reflection where flecks reach full gain
const float WATER_FLECK_CUT = 0.985; //sea cell hash above which a fleck lights
const float WATER_FLECK_GAIN = 1.0; //fleck mix toward white
const float WATER_LIFT = 0.3; //mirrors MapConst.WATER_LIFT; clipmap lift over the outer plane
const float WATER_STORM_SWELL = 1.6; //extra swell height multiple at full sea state
const float WATER_STORM_DARK = 0.35; //colour loss at full sea state
const float WATER_STORM_FACE = 1.4; //extra windward face shading at full sea state
const float WATER_CAP_SCALE = 1.0 / 40.0; //whitecap foam patch noise cells per image px
const vec2 WATER_CAP_STREAK = vec2(1.0 / 6.0, 1.0 / 30.0); //whitecap streak noise cells per image px across, along crests
const float WATER_CAP_PATCH = 1.0; //foam patch mix over the crest streaks
const float WATER_STORM_EDGE_SCALE = 1.0 / 90.0; //noise cells per image px breaking the sea state edge
const float WATER_STORM_EDGE_WARP = 0.6; //radius fraction the edge noise moves the sea state falloff
const float WATER_CAP_MAX = 1.0; //whitecap foam mix at full sea state
const float WATER_CAP_LIGHT = 1.1; //whitecap lightness gain on the water colour at the top level
const float WATER_CAP_WHITE = 0.55; //whitecap mix toward the foam tint at the top level, so caps keep the sea hue
const float WATER_CAP_FP_NEAR = 2.5; //footprint where whitecaps start fading with distance
const float WATER_CAP_FP_FAR = 8.0; //footprint where whitecaps are down to WATER_CAP_FAR_KEEP
const float WATER_CAP_FAR_KEEP = 0.5; //whitecap strength kept at a far footprint
const float WATER_CAP_HAZE_K = 0.0012; //mirrors map_weather_post haze_k; whitecap loss per world unit at full fog
const float WATER_CAP_FOG_LOSS = 0.5; //whitecap strength lost under full haze
const float WATER_HEIGHT = 3.0; //mirrors MapConst.WATER_HEIGHT; swell height at full drift noise
const float WATER_SWELL_FP_FULL = 1.0; //vertex footprint where the swell is full
const float WATER_SWELL_FP_OFF = 2.5; //vertex footprint where the swell has faded out
const float WATER_SWELL_SHORE_IN = 0.5; //shore distance where the swell starts
const float WATER_SWELL_SHORE_OUT = 3.0; //shore distance where the swell is full
const float WATER_SWELL_STEP_FULL = 8.0; //morphed mesh step where the swell is full
const float WATER_SWELL_STEP_OFF = 16.0; //morphed mesh step where the swell has faded out

varying vec2 v_img;
varying vec3 v_sun;

//Lattice coordinates wrap at WATER_HASH_PERIOD cells, so a whole period of offset leaves the noise unchanged.
float water_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(mod(floor(p), WATER_HASH_PERIOD)));
	uint h = (q.x * 1597334673u) ^ (q.y * 3812015801u);
	h = (h ^ (h >> 16u)) * 2246822519u;
	h ^= h >> 13u;
	return float(h) * (1.0 / 4294967295.0);
}

float water_value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = water_hash(i);
	float b = water_hash(i + vec2(1.0, 0.0));
	float c = water_hash(i + vec2(0.0, 1.0));
	float d = water_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

//Value noise 0..1 summed over 1 or 2 octaves.
float water_noise(vec2 p, int octaves) {
	float n = water_value(p);
	if (octaves < 2) {
		return n;
	}
	return (n + 0.5 * water_value(p * 2.0 + vec2(17.3, 9.1))) / 1.5;
}

//Drift noise cells at img before the domain warp; the pattern moves downwind as map_water_drift grows.
vec2 water_q(vec2 img) {
	return img * WATER_NOISE_SCALE - map_water_drift * 0.5;
}

float shore_texel(ivec2 t, ivec2 size) {
	float v = texelFetch(map_shore_dist, clamp(t, ivec2(0), size - ivec2(1)), 0).r * 255.0;
	return v > float(SHORE_DIST_MAX) + 0.5 ? SHORE_OPEN : v;
}

//Shore distance in cells, bilinear over the 4 nearest cell centres; grad gets its slope in cells per image px.
float shore_at(vec2 img, out vec2 grad) {
	ivec2 size = textureSize(map_shore_dist, 0);
	grad = vec2(0.0);
	if (size.x <= 1) {
		return SHORE_OPEN;
	}
	vec2 c = img * 0.5 - 0.5;
	ivec2 i = ivec2(floor(c));
	vec2 f = fract(c);
	float a = shore_texel(i, size);
	float b = shore_texel(i + ivec2(1, 0), size);
	float e = shore_texel(i + ivec2(0, 1), size);
	float d = shore_texel(i + ivec2(1, 1), size);
	grad = vec2(mix(b - a, d - e, f.y), mix(e - a, d - b, f.x)) * 0.5;
	return mix(mix(a, b, f.x), mix(e, d, f.x), f.y);
}

//Centre of the sea cell holding img.
vec2 water_cell(vec2 img) {
	return (floor(img / WATER_GRID) + 0.5) * WATER_GRID;
}

//v rounded to WATER_POSTER levels, the rounding threshold moved by d levels.
float water_poster(float v, float d) {
	return floor(v * WATER_POSTER + 0.5 + d) / WATER_POSTER;
}

//Sea cell index of the cell centre at; with ride the index follows the drift, so the cell moves with the pattern.
vec2 water_grid_index(vec2 at, vec2 drift, bool ride) {
	return floor((ride ? at - drift * 0.5 / WATER_NOISE_SCALE : at) / WATER_GRID);
}

//Posterise threshold jitter in levels of sea cell index c, so level edges break into single cells.
float water_dither(vec2 c) {
	return (water_hash(c + vec2(53.0, 7.0)) - 0.5) * WATER_POSTER_DITHER;
}

//Tide surge in shore cells at shore distance s for tide cycle t: full at the shore, none past the reach.
float tide_surge(float s, float t) {
	return WATER_TIDE_AMP * sin(TAU * t) * (1.0 - clamp(s / WATER_TIDE_REACH, 0.0, 1.0));
}

//Image px that move a sample seaward by the tide surge at shore distance s and shore gradient grad.
vec2 tide_shift(float s, vec2 grad, float t) {
	float len = length(grad);
	return len > 1.0e-4 ? grad / len * 2.0 * tide_surge(s, t) : vec2(0.0);
}

//img moved seaward by the tide surge, so the pattern sampled there rides toward the land and back.
vec2 tide_at(vec2 img, float t) {
	vec2 grad;
	float s = shore_at(img, grad);
	return img + tide_shift(s, grad, t);
}

//Domain-warped drift noise at the sea cell of img after the tide at cycle tide; warp gets the two warp samples and q the
//warped noise cell.
float drift_noise(vec2 img, vec2 drift, float tide, int octaves, out vec2 warp, out vec2 q) {
	img = tide_at(water_cell(img), tide);
	vec2 p = img * WATER_NOISE_SCALE;
	vec2 wd = drift * WATER_WARP_RIDE;
	warp = vec2(water_value(p * 0.5 - wd), water_value(p * 0.5 - wd * 0.5 + vec2(31.7, 11.3)));
	q = water_q(img) + WATER_WARP_AMP * (warp * 2.0 - 1.0);
	return water_noise(q, octaves);
}

//Sea state 0..1 at image px img; full near the centre and fading out over a noise broken edge, so no ring shows.
float sea_storm(vec2 img) {
	if (map_sea_state.w <= 0.0) {
		return 0.0;
	}
	if (map_sea_state.z <= 0.0) {
		return map_sea_state.w;
	}
	float r = length(img - map_sea_state.xy) / map_sea_state.z;
	r += (water_noise(img * WATER_STORM_EDGE_SCALE, 2) - 0.5) * WATER_STORM_EDGE_WARP;
	return map_sea_state.w * (1.0 - smoothstep(0.25, 1.0, r));
}

//Image px per screen px of the flat bent surface at img and world height y, as length(fwidth(img)) on a flat plane.
float flat_fp(vec2 img, float y, mat4 view_proj, vec2 viewport) {
	vec2 w = img - MAP_PAD;
	vec4 a = view_proj * vec4(planet_place(vec3(w.x, y, w.y)), 1.0);
	vec4 b = view_proj * vec4(planet_place(vec3(w.x + 1.0, y, w.y)), 1.0);
	vec4 c = view_proj * vec4(planet_place(vec3(w.x, y, w.y + 1.0)), 1.0);
	if (min(a.w, min(b.w, c.w)) <= 0.001) {
		return 1.0e6;
	}
	vec2 sa = a.xy / a.w * viewport * 0.5;
	mat2 m = mat2(b.xy / b.w * viewport * 0.5 - sa, c.xy / c.w * viewport * 0.5 - sa);
	if (abs(determinant(m)) < 1.0e-9) {
		return 1.0e6;
	}
	mat2 j = inverse(m);
	return length(abs(j[0]) + abs(j[1]));
}

void vertex() {
	float step_eff = 0.0;
	if (water_fine > 0.5) {
		//Odd grid vertices slide onto their lower even neighbour across the morph band, matching the next level's grid.
		vec2 rel = abs(VERTEX.xz - water_focus);
		float morph = clamp((max(rel.x, rel.y) - UV.y) / (UV2.x - UV.y), 0.0, 1.0);
		VERTEX.xz -= mod(VERTEX.xz / UV.x, 2.0) * UV.x * morph;
		step_eff = UV.x * (1.0 + morph);
	}
	v_img = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz + MAP_PAD;
	if (water_fine > 0.5) {
		VERTEX.y += WATER_LIFT;
		if (map_water_quality >= 4) {
			vec2 grad;
			float s = shore_at(v_img, grad);
			float fp = flat_fp(v_img, MODEL_MATRIX[3].y + WATER_LIFT, PROJECTION_MATRIX * VIEW_MATRIX, VIEWPORT_SIZE);
			float k = (1.0 - edge_fade(v_img)) * smoothstep(WATER_SWELL_SHORE_IN, WATER_SWELL_SHORE_OUT, s)
				* (1.0 - smoothstep(WATER_SWELL_FP_FULL, WATER_SWELL_FP_OFF, fp))
				* (1.0 - smoothstep(WATER_SWELL_STEP_FULL, WATER_SWELL_STEP_OFF, step_eff));
			if (k > 0.0) {
				vec2 warp;
				vec2 q;
				k *= 1.0 + WATER_STORM_SWELL * sea_storm(v_img);
				VERTEX.y += WATER_HEIGHT * drift_noise(v_img, map_water_drift, map_water_tide, 2, warp, q) * k;
			}
		}
	}
	vec3 ww = vec3(v_img.x - MAP_PAD.x, MODEL_MATRIX[3].y + VERTEX.y, v_img.y - MAP_PAD.y);
	VERTEX.y -= planet_drop(ww.xz);
	VERTEX += planet_lean(ww);
	NORMAL = planet_up(ww.xz);
	v_sun = normalize((VIEW_MATRIX * vec4(planet_tilt(normalize(WATER_SUN), ww.xz), 0.0)).xyz);
}

int cell_at(ivec2 cell, ivec2 cells) {
	return int(texelFetch(map_cell_index, clamp(cell, ivec2(0), cells - ivec2(1)), 0).r * 255.0 + 0.5);
}

ivec2 cell_of(vec2 img, ivec2 cells) {
	return clamp(ivec2(floor(img * 0.5)), ivec2(0), cells - ivec2(1));
}

float crest_of(float phase) {
	return pow(0.5 + 0.5 * cos(TAU * phase / WAVE_LEN), WAVE_SHARP);
}

//Crest slope per cell of phase.
float crest_slope(float phase) {
	float w = TAU / WAVE_LEN;
	float c = 0.5 + 0.5 * cos(w * phase);
	return -WAVE_SHARP * pow(c, WAVE_SHARP - 1.0) * 0.5 * sin(w * phase) * w;
}

//Noise slope in noise cells: both axes from light LOW, only along dir (one sample) at light MINIMAL.
vec2 noise_slope(vec2 q, float n, int octaves, vec2 dir) {
	if (map_light_quality >= 1) {
		float nx = water_noise(q + vec2(WATER_SLOPE_EPS, 0.0), octaves);
		float ny = water_noise(q + vec2(0.0, WATER_SLOPE_EPS), octaves);
		return (vec2(nx, ny) - n) / WATER_SLOPE_EPS;
	}
	return dir * (water_noise(q + dir * WATER_SLOPE_EPS, octaves) - n) / WATER_SLOPE_EPS;
}

//Fleck 0..1 of the sea cell holding at: the cell rides the drift, lights above a hash cutoff, winks on a hash of the
//cell and floor(phase * 3) and scales with spec, the sun reflection at that cell.
float water_fleck(vec2 at, vec2 drift, float phase, float spec) {
	vec2 cell = water_grid_index(at, drift, true);
	float on = step(WATER_FLECK_CUT, water_hash(cell));
	float wink = step(0.5, water_hash(cell + vec2(floor(phase * 3.0) * 37.0, 101.0)));
	return on * wink * WATER_FLECK_GAIN * smoothstep(WATER_FLECK_SPEC_LO, WATER_FLECK_SPEC_HI, spec);
}

void fragment() {
	vec3 col = water_color.rgb;
	//The clipmap takes its footprint from the flat surface, so a lifted triangle never changes it.
	float fp = water_fine > 0.5
		? flat_fp(v_img, MODEL_MATRIX[3].y + WATER_LIFT, PROJECTION_MATRIX * VIEW_MATRIX, VIEWPORT_SIZE)
		: length(fwidth(v_img));
	float fade = edge_fade(v_img);
	ivec2 cells = textureSize(map_cell_index, 0);
	bool inside = cells.x > 1 && all(greaterThanEqual(v_img, vec2(0.0))) && all(lessThan(v_img, MAP_IMG_SIZE));
	bool shown = map_show_color && fade <= 0.999;
	bool low = map_water_quality < 1;
	vec2 drift = low ? vec2(0.0) : map_water_drift;
	float phase = low ? float(map_water_frame) / float(WATER_LOW_FRAMES) * WAVE_LEN : map_water_phase;
	//At MINIMAL the tide runs once per loop, so frame 24 still draws as frame 0.
	float tide = low ? phase / WAVE_LEN : map_water_tide;
	vec2 at = water_cell(v_img);
	float near = 0.0;
	float lit = 0.0;
	if (shown && fp <= WATER_FP_OFF) {
		lit = 1.0 - smoothstep(WATER_FP_FAR, WATER_FP_OFF, fp);
		if (!low) {
			float budget = mix(1.0, WATER_COVER_SHRINK, map_water_cover);
			near = step(0.5, 1.0 - smoothstep(WATER_FP_FULL * budget, WATER_FP_FAR * budget, fp));
		}
	}
	vec2 img = at;
	int index = PALETTE_EMPTY;
	if (inside) {
		index = cell_at(cell_of(v_img, cells), cells);
	}
	float s = SHORE_OPEN;
	vec2 grad = vec2(0.0);
	if (shown && inside && index >= WATER_INDEX_MIN) {
		s = shore_at(at, grad);
	}
	//The palette lookup takes the tide surge too, so the shallows slide toward land and back; land is never picked.
	vec2 base = at;
	if (index >= WATER_INDEX_MIN && s < SHORE_OPEN) {
		vec2 tided = at + tide_shift(s, grad, tide);
		int moved = cell_at(cell_of(tided, cells), cells);
		if (moved >= WATER_INDEX_MIN) {
			base = tided;
			index = moved;
		}
	}
	vec2 sun_dir = normalize(WATER_SUN.xz);
	float n = 0.5;
	float face = 0.0;
	vec2 slope = vec2(0.0);
	if (lit > 0.0 && !low) {
		vec2 warp;
		vec2 q;
		int octaves = clamp(map_water_quality, 1, 2);
		n = drift_noise(v_img, drift, tide, octaves, warp, q);
		vec2 dn = noise_slope(q, n, octaves, sun_dir);
		float along = map_light_quality >= 1 ? dot(dn, map_wind_dir)
			: (water_noise(q + map_wind_dir * WATER_SLOPE_EPS, octaves) - n) / WATER_SLOPE_EPS;
		slope = dn * WATER_NOISE_SCALE * WATER_SLOPE_DRIFT;
		face = clamp(along * WATER_FACE_GAIN, -1.0, 1.0);
		//The lookup moves at most the distance to the coastline, so it fades to none there and never jumps.
		vec2 disp = (warp * 2.0 - 1.0) * WATER_REFRACT_PX * near;
		float reach = length(disp) * 0.5;
		disp *= clamp((s - SHORE_COAST) / max(reach, 0.001), 0.0, 1.0);
		if (index >= WATER_INDEX_MIN && reach > 0.0) {
			int moved = cell_at(cell_of(base + disp, cells), cells);
			if (moved >= WATER_INDEX_MIN) {
				img = at + disp;
				index = moved;
				s = shore_at(img, grad);
			}
		}
	} else if (lit > 0.0) {
		float turn = TAU * float(map_water_frame) / float(WATER_LOW_FRAMES);
		vec2 q = at * WATER_NOISE_SCALE + WATER_LOW_ORBIT * vec2(cos(turn), sin(turn));
		slope = noise_slope(q, water_value(q), 1, sun_dir) * WATER_NOISE_SCALE * WATER_SLOPE_DRIFT;
	}
	if (inside && index != PALETTE_EMPTY && index != PALETTE_RESERVED) {
		col = texelFetch(map_palette, ivec2(index, 0), 0).rgb;
	}
	if (!map_show_color) {
		col = MAP_NEUTRAL_WATER;
	}
	if (near > 0.0) {
		//Open sea far from land stays calmer than the coastal water.
		float calm = smoothstep(WATER_CALM_FROM, SHORE_OPEN, s);
		float tint = mix(WATER_FACE_TINT, WATER_FACE_TINT_CALM, calm);
		float d = water_dither(water_grid_index(at, drift, true));
		face = water_poster(face, d);
		float crest = water_poster(smoothstep(WATER_CREST_LO, WATER_CREST_HI, n), d);
		col *= 1.0 + face * tint * near;
		col = mix(col, col * WATER_CREST_LIGHT, crest * near * WATER_CREST_MIX);
	}
	float sea = low || !shown || index < WATER_INDEX_MIN ? 0.0 : sea_storm(at);
	if (sea > 0.0) {
		float storm = sea * lit;
		float d = water_dither(water_grid_index(at, drift, true));
		col *= 1.0 - WATER_STORM_DARK * storm;
		col *= 1.0 + water_poster(face, d) * WATER_STORM_FACE * storm;
		//Streaks run along the crests (across the wind) and only on the high drift noise; patches cover the sea at any
		//zoom, so the storm still reads where the drift noise is skipped.
		vec2 wind = length(map_wind_dir) > 0.001 ? normalize(map_wind_dir) : vec2(1.0, 0.0);
		vec2 w = vec2(dot(at, wind), dot(at, vec2(-wind.y, wind.x))) - vec2(phase * 0.5, 0.0);
		float streak = water_noise(w * WATER_CAP_STREAK - drift * 3.0, 2);
		float on_crest = smoothstep(mix(WATER_CREST_HI, WATER_CREST_LO, sea), WATER_CREST_HI, n) * lit;
		float cut = mix(0.8, 0.6, sea);
		float caps = smoothstep(cut, cut + 0.05, streak) * smoothstep(0.4, 0.6, on_crest);
		float blot = water_noise(at * WATER_CAP_SCALE - drift * 2.0 + vec2(phase * 0.2, 0.0), 2);
		cut = mix(0.9, 0.74, sea);
		caps = max(caps, smoothstep(cut, cut + 0.04, blot) * WATER_CAP_PATCH);
		//Caps fade with the footprint and the fog haze, and climb the water colour's own ramp before any foam tint.
		float far = smoothstep(WATER_CAP_FP_NEAR, WATER_CAP_FP_FAR, fp);
		float haze = 1.0 - exp(-length(VERTEX) * WATER_CAP_HAZE_K * map_fog.a);
		float keep = mix(1.0, WATER_CAP_FAR_KEEP, far) * (1.0 - WATER_CAP_FOG_LOSS * haze);
		float level = clamp(water_poster(caps * sea * WATER_CAP_MAX * keep, d), 0.0, 1.0);
		col = mix(col * (1.0 + WATER_CAP_LIGHT * level), WATER_FOAM_COLOR, WATER_CAP_WHITE * level * level);
	}
	float foam = 0.0;
	if (s < SHORE_OPEN) {
		s = max(s + tide_surge(s, tide), 0.0);
		float coast = water_value(at * WAVE_COAST_SCALE - drift * 0.125);
		float wobble = water_value(at * WAVE_WARP_SCALE - drift * 0.25 + vec2(5.3, 41.9)) * 2.0 - 1.0;
		float amp = exp(-s / WAVE_FALLOFF) * (0.7 + 0.3 * coast) * (1.0 - smoothstep(WAVE_FADE_FROM, SHORE_OPEN, s));
		float period_px = WAVE_LEN * 2.0 / max(fp, 0.0001);
		float blur = 1.0 - smoothstep(WAVE_AA_MEAN, WAVE_AA_FULL, period_px);
		float phase_in = s + phase + WAVE_WARP * wobble;
		float bands = mix(crest_of(phase_in), WAVE_BAND_MEAN, blur);
		float rim = (1.0 - smoothstep(WATER_RIM_IN, WATER_RIM_OUT, s)) * WATER_RIM_MIX;
		if (map_water_quality >= 1) {
			float phase_out = s - phase * WAVE_BACK_SPEED + WAVE_WARP * wobble + WAVE_LEN * 0.5;
			bands += mix(crest_of(phase_out), WAVE_BAND_MEAN, blur) * WAVE_BACK_GAIN;
			float trail = mix(exp(-fract(phase_in / WAVE_LEN) * WAVE_LEN / WATER_TRAIL), WATER_TRAIL / WAVE_LEN, blur);
			float churn = smoothstep(0.3, 0.7, water_noise(at * WATER_CHURN_SCALE - drift * 2.0, 2));
			float brk = (1.0 - smoothstep(WATER_BREAK_IN, WATER_BREAK_OUT, s)) * trail * churn * WATER_FOAM_MAX;
			rim = max(rim, brk);
		}
		float d = water_dither(water_grid_index(at, drift, false));
		float swing = water_poster(clamp(bands * amp, 0.0, 1.0), d);
		col = mix(col, WATER_FOAM_COLOR, swing * WATER_WAVE_TINT);
		foam = water_poster(rim, d);
		slope += grad * crest_slope(phase_in) * amp * (1.0 - blur) * WATER_SLOPE_BAND;
	}
	col = mix(col, WATER_FOAM_COLOR, foam);
	if (lit > 0.0 && map_light_quality >= 4) {
		float shade = -dot(slope, sun_dir);
		col += vec3(clamp(shade, -1.0, 1.0) * WATER_SHADE_MAX * lit);
	}
	col = day_night_at(clamp(col, vec3(0.0), vec3(1.0)), v_img);
	//View direction toward the sea cell centre, so the view terms hold across the cell.
	vec3 eye = normalize(-(VERTEX + mat3(VIEW_MATRIX) * vec3(at.x - v_img.x, 0.0, at.y - v_img.y)));
	if (lit > 0.0 && map_light_quality >= 2) {
		float f = pow(1.0 - clamp(dot(NORMAL, eye), 0.0, 1.0), 4.0);
		col = mix(col, sky_horizon_srgb(), f * WATER_FRESNEL_MAX * lit);
	}
	float day = map_daylight.g * (1.0 - map_night);
	if (lit > 0.0 && day > 0.0) {
		vec3 nrm = normalize(NORMAL + mat3(VIEW_MATRIX) * planet_tilt(vec3(-slope.x, 0.0, -slope.y), v_img - MAP_PAD));
		float spec = pow(max(dot(reflect(-eye, nrm), v_sun), 0.0), WATER_FLECK_SHINE);
		col = mix(col, vec3(1.0), water_fleck(at, drift, phase, spec) * day * lit);
	}
	ALBEDO = srgb_to_linear(mix(min(col, vec3(1.0)), sky_horizon_srgb(), fade));
}
