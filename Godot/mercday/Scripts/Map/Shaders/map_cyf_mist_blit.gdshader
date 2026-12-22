shader_type spatial;
//Lays the reduced-resolution Cyfrolaef mist over the map from the back faces of the mist box in square blocks of
//block_px image px on the land block grid, stacked in block_px rows down from the block ground over cliff faces and up
//the scene above it: each block reads the mist viewport once where its centre meets the screen, so the whole block
//takes one colour and the blocks stay put as the camera moves. A pixel on a land block edge belongs to the higher block,
//whose face stands there, so a cliff face never mixes the cells of both sides; a face reads the mist on the ground at
//its foot, blended over three taps along the face, so the whole face takes the colour of the layer it rises from,
//thinning smoothly up the face. Block tops ride the hover lift. The mist viewport holds premultiplied colour, so the
//filtered texel is divided back by its alpha. On level ground the block alpha and brightness are cut to alpha_steps
//and shade_steps flat levels, two levels meeting in ragged clumps of blocks (cyf_dither), and a slow block mottle
//swings the brightness so no broad sheet holds one level; faces taller than STEP_RISE keep both unstepped, so no face
//shows stripes or stair steps, and lower terrace steps take the stepped blocks of the ground around them. That viewport
//marches to the block ground, so where the scene stands above it (buildings, props) the mist thins by the share of the
//layer below the scene top. Land outside the mist with none of it in front keeps none (front_keep), and
//land beside a nearer wall or tower silhouette thins (side_keep), so the mist carried past a wall leaves no strip.
//Where the view ray passes through a plume column core in front of the scene the mist is kept whole, so a column
//stands over the walls and the land behind it; seen from far out, the layer stretched by cyf_view_lift is kept where
//the ray passes through it over the walled area in front of land or sky outside it (over_keep), so it shows over the
//wall line.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

#include "res://Scripts/Map/Shaders/map_cyf_common.gdshaderinc"

uniform sampler2D mist_tex : filter_linear, repeat_disable;
//Block edge in image px; 0 reads the mist at every pixel.
uniform float block_px = 2.0;
uniform float alpha_steps = 4.0;
uniform float shade_steps = 6.0;

//Alpha the alpha steps span: the mist volume's thickest cap.
const float ALPHA_TOP = 0.45;
//Image px in front of a raised face where its wall side is read, and the step of the inside distance slope there.
const float FACE_PROBE = 6.0;
const float FACE_SLOPE = 4.0;
//Inside distance in image px past which a face is too far in for the wall rule.
const vec2 FACE_INNER = vec2(40.0, 80.0);
//World units over the block top past which a face counts as a wall, tower or building face; world units over the
//ground where the mist on such a face near the edge thins and where it ends.
const float SCENE_RISE = 1.0;
const vec2 SCENE_FOOT = vec2(1.5, 5.0);
//Screen px to each side where a nearer wall or tower silhouette is looked for, the view depth in world units it must
//stand in front by, and the wall distance in image px within which such a silhouette stands.
const float SIDE_PX = 2.5;
const float SIDE_GAP = 3.0;
const float SIDE_WALL = 30.0;
//Image px toward the camera where the walled area or the spill is looked for in front of land outside both, and the
//least inside distance in image px that counts as the walled area.
const vec3 FRONT_PX = vec3(6.0, 16.0, 32.0);
const float FRONT_INSIDE = 2.0;
//Share of a land block from its edge within which a pixel lies on that edge, and the world units two block tops must
//differ by for a face to stand there.
const float EDGE_SHARE = 0.08;
const float FACE_DEPTH = 0.05;
//Image px out from a face to where the mist at its foot is read, and the spread in blocks of the two side taps along
//the face blended with it.
const float FACE_STEP = 2.0;
const float FACE_SPREAD = 1.5;
//World units nearer than a foot tap the scene may stand at that tap's screen point before the tap counts as hidden, so
//a narrow face seen edge on does not read the mist over the land that hides its foot.
const float FOOT_HIDDEN = 1.5;
//Share of the layer reach over its foot where the mist on a land face thins and where it ends.
const vec2 FACE_FADE = vec2(0.1, 0.5);
//Inside distance in image px at a land face foot past which the face keeps its mist; a face whose foot lies outside
//the walled area, such as a sea cliff, keeps none.
const float FACE_INSIDE = 8.0;
//World units a land face may rise over its foot and still take the stepped blocks of the ground around it, so a low
//terrace step does not draw a smooth band across the blocks. A steep land pixel the edge test misses on a taller face
//is drawn as that face, so a narrow face seen edge on matches the faces beside it.
const float STEP_RISE = 3.0;
//Plume column core share (cyf_column_cover) over which the mist in front of the scene is kept whole.
const vec2 COLUMN_COVER = vec2(0.1, 0.45);
//Points on the view ray tested for the stretched layer in front of land or sky outside the walled area, the inside
//distance in image px and the world units under the layer reach over which such a point is kept in full, and the view
//stretch at which that mist is kept in full.
const int OVER_SAMPLES = 8;
const vec2 OVER_EASE = vec2(8.0, 12.0);
const float OVER_LIFT = 2.0;

//Moves o along axis off the land block edge img lies on to the higher block beside it, whose face stands there; where
//y lies under that block's top, nb gains the face's level outward normal and foot the top of the lower block.
void face_side(vec2 img, vec2 axis, float y, inout vec2 o, inout vec2 nb, inout float foot) {
	float g = dot(img, axis) * 0.5;
	float edge = round(g);
	if (abs(g - edge) >= EDGE_SHARE) {
		return;
	}
	vec2 at = img + axis * (edge * 2.0 - dot(img, axis));
	float y0 = cyf_block_y(at - axis * 0.5);
	float y1 = cyf_block_y(at + axis * 0.5);
	if (abs(y0 - y1) < FACE_DEPTH) {
		return;
	}
	float side = y1 > y0 ? 1.0 : -1.0;
	o += axis * (edge * 2.0 + side * 0.5 - dot(img, axis));
	if (y < max(y0, y1) - FACE_DEPTH) {
		nb -= axis * side;
		foot = max(foot, min(y0, y1));
	}
}

//1 where the walled area, or land under the coastal spill or the mist around a strong source (CYF_SRC_OUT), lies at
//img or up to FRONT_PX.z image px from it toward the camera along toward, else 0: land outside them all with nothing
//of the mist in front of it, such as the foot and outer face of a wall, keeps none of the mist the reduced view
//carries over from the far side of the wall.
float front_keep(vec2 img, vec2 toward) {
	for (int i = 0; i < 4; i++) {
		vec2 q = img + toward * (i == 0 ? 0.0 : FRONT_PX[i - 1]);
		vec4 m = cyf_mask_at(q);
		if (m.r > FRONT_INSIDE || ((m.g > CYF_SRC_OUT.x || cyf_spill_at(q) > CYF_SPILL_MIN) && cyf_land(q))) {
			return 1.0;
		}
	}
	return 0.0;
}

//Share 0..1 of the mist in front of land or sky outside the walled area at view stretch (cyf_view_lift): the most of
//OVER_SAMPLES points on the ray from eye along dir to the scene t_scene world units off, inside the walled-area rect,
//that lie over the walled area and under the layer reach before the ray meets the block ground; at returns the image
//px of the first such point and its height in world units over the block ground there.
float over_keep(vec3 eye, vec3 dir, float t_scene, float stretch, out vec3 at) {
	at = vec3(0.0);
	vec2 span = cyf_rect_span(eye, dir);
	float t0 = span.x;
	float t1 = min(span.y, t_scene);
	if (t1 <= t0) {
		return 0.0;
	}
	float dt = (t1 - t0) / float(OVER_SAMPLES);
	float best = 0.0;
	for (int i = 0; i < OVER_SAMPLES; i++) {
		float t = t0 + (float(i) + 0.5) * dt;
		vec3 q = planet_unplace(eye + dir * t);
		vec2 xz = q.xz;
		vec2 img = xz + MAP_PAD;
		float y = q.y;
		if (y < cyf_block_y(img)) {
			break;
		}
		vec4 m = cyf_mask_at(img);
		if (m.r <= FRONT_INSIDE) {
			continue;
		}
		float k = smoothstep(FRONT_INSIDE, FRONT_INSIDE + OVER_EASE.x, m.r)
			* smoothstep(0.0, OVER_EASE.y, cyf_layer_reach(cyf_ground_at(img), cyf_stretch_at(m, stretch)) - y);
		if (k > 0.0 && best <= 0.0) {
			at = vec3(img, y - cyf_block_y(img));
		}
		best = max(best, k);
	}
	return best;
}

//Share 0..1 of the mist kept at screen uv suv, z world units deep, beside the silhouettes of nearer walls and towers:
//a sliver of land seen between two of them keeps none, and land just past the side of one thins, so no strip of mist
//runs down a side edge. step_uv is one screen px across.
float side_keep(vec2 suv, float z, float step_uv, mat4 inv_proj, mat4 inv_view) {
	vec2 near = vec2(0.0);
	for (int i = 0; i < 4; i++) {
		float side = i < 2 ? -1.0 : 1.0;
		float k = float(1 + i % 2);
		vec2 uv = suv + vec2(side * k * SIDE_PX * step_uv, 0.0);
		vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
		if (-v.z / v.w < z - SIDE_GAP) {
			vec3 q = (inv_view * vec4(v.xyz / v.w, 1.0)).xyz;
			vec3 qu = planet_unplace(q);
			vec2 qi = qu.xz + MAP_PAD;
			if (qu.y > cyf_block_y(qi) + SCENE_RISE && cyf_mask_at(qi).b < SIDE_WALL) {
				float w = k > 1.5 ? 0.5 : 1.0;
				near = side < 0.0 ? vec2(max(near.x, w), near.y) : vec2(near.x, max(near.y, w));
			}
		}
	}
	return min(near.x, near.y) > 0.0 ? 0.0 : 1.0 - max(near.x, near.y);
}

//Share 0..1 of the mist a steep face with level normal nh keeps at img, h world units over the ground: near a wall only
//a face turned into the walled area keeps it, so tower sides and the outer faces of the walls stay clear; farther in
//every face keeps it. A wall, tower or building face (scene) near the edge keeps only a low band at its foot, past the
//wall ends as well, so no tower face carries the mist up.
float face_keep(vec2 img, vec2 nh, float h, bool scene) {
	vec2 f = img + nh * FACE_PROBE;
	vec4 m = cyf_mask_at(f);
	float inner = 1.0 - smoothstep(FACE_INNER.x, FACE_INNER.y, m.r);
	float wall = (scene ? 1.0 : cyf_walled(m)) * inner;
	if (wall <= 0.0) {
		return 1.0;
	}
	vec2 g = vec2(cyf_mask_at(f + vec2(FACE_SLOPE, 0.0)).r - cyf_mask_at(f - vec2(FACE_SLOPE, 0.0)).r,
		cyf_mask_at(f + vec2(0.0, FACE_SLOPE)).r - cyf_mask_at(f - vec2(0.0, FACE_SLOPE)).r);
	float inward = length(g) > 0.5 ? smoothstep(0.45, 0.85, dot(nh, normalize(g))) : 0.0;
	if (scene) {
		inward *= 1.0 - smoothstep(SCENE_FOOT.x, SCENE_FOOT.y, h);
	}
	return mix(1.0, inward, wall);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 p = (INV_VIEW_MATRIX * vec4(vp.xyz / vp.w, 1.0)).xyz;
	vec3 nrm = cross(dFdx(p), dFdy(p));
	nrm *= sign(dot(nrm, INV_VIEW_MATRIX[3].xyz - p));
	vec3 pu = planet_unplace(p);
	vec3 nl = planet_untilt(nrm, pu.xz);
	float yg = pu.y;
	vec2 nb = vec2(0.0);
	float foot = MAP_LAND_MIN_Y;
	vec2 img = pu.xz + MAP_PAD;
	vec2 owned = img;
	face_side(img, vec2(1.0, 0.0), yg, owned, nb, foot);
	face_side(img, vec2(0.0, 1.0), yg, owned, nb, foot);
	img = owned;
	bool face = dot(nb, nb) > 0.0;
	float level = length(nl.xz);
	bool steep = !face && level > 0.7 * length(nl);
	vec2 nh = steep ? nl.xz / level : normalize(nb + vec2(0.0001));
	float rise_top = face ? cyf_block_y(img) : max(cyf_block_y(img), cyf_block_y(img - nh * 1.5));
	if (steep && yg <= rise_top + SCENE_RISE) {
		float below = cyf_block_y(img + nh * FACE_STEP);
		if (rise_top - below > STEP_RISE) {
			face = true;
			steep = false;
			nb = nh;
			foot = below;
		}
	}
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec2 back = planet_untilt(eye - p, pu.xz).xz;
	float keep = front_keep(img, back / max(length(back), 0.001));
	float stretch = cyf_view_lift(-INV_VIEW_MATRIX[2].xyz);
	float over = 0.0;
	vec3 over_at = vec3(img, 0.0);
	if (keep <= 0.0 && stretch > 1.001) {
		over = over_keep(eye, normalize(p - eye), length(p - eye), stretch, over_at) * smoothstep(1.0, OVER_LIFT, stretch);
	}
	if (over > 0.0) {
		face = false;
		steep = false;
		keep = over;
	}
	vec2 cell = img;
	vec2 uv = SCREEN_UV;
	if (over > 0.0) {
		cell = floor(vec2(over_at.x, over_at.y + over_at.z) / max(block_px, 1.0));
	} else if (block_px > 0.0) {
		cell = floor(img / block_px);
		vec2 at = (cell + 0.5) * block_px;
		vec3 c = vec3(at.x - MAP_PAD.x, 0.0, at.y - MAP_PAD.y);
		float top = cyf_block_y(at);
		float row = floor((top - yg) / block_px + 0.25);
		cell += vec2(row, -row);
		c.y = top - row * block_px;
		c = planet_place(c);
		vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(c, 1.0));
		uv = clip.xy / clip.w * 0.5 + 0.5;
	}
	float column = smoothstep(COLUMN_COVER.x, COLUMN_COVER.y,
		cyf_column_cover(eye, normalize(p - eye), eye.y + (pu.y - p.y), length(p - eye)));
	vec4 m = vec4(0.0);
	if (face && column <= 0.0) {
		vec2 nf = normalize(nb);
		vec2 along = vec2(-nf.y, nf.x) * max(block_px, 1.0) * FACE_SPREAD;
		for (int i = 0; i < 3; i++) {
			vec2 xz = img + nf * FACE_STEP + along * float(i - 1) - MAP_PAD;
			vec4 vw = VIEW_MATRIX * vec4(planet_place(vec3(xz.x, foot, xz.y)), 1.0);
			vec4 clip = PROJECTION_MATRIX * vw;
			vec2 tuv = clip.xy / clip.w * 0.5 + 0.5;
			vec4 sv = INV_PROJECTION_MATRIX * vec4(tuv * 2.0 - 1.0, texture(depth_tex, tuv).r, 1.0);
			float shown = step(-vw.z - FOOT_HIDDEN, -sv.z / sv.w);
			m += texture(mist_tex, tuv) * (i == 1 ? 0.5 : 0.25) * shown;
		}
	} else {
		m = texture(mist_tex, uv);
	}
	if (m.a <= 0.002) {
		discard;
	}
	float ground = face ? foot : cyf_block_y(img);
	float h = yg - ground;
	bool low = over <= 0.0;
	bool upright = face && rise_top - foot > STEP_RISE;
	bool land_face = face || (steep && yg <= rise_top + SCENE_RISE);
	if (land_face) {
		vec2 ahead = img + nh * FACE_STEP;
		keep *= smoothstep(0.0, face ? FACE_INSIDE : FRONT_INSIDE, cyf_mask_at(ahead).r);
		keep *= step(cyf_block_y(ahead), yg + FACE_DEPTH);
	}
	if (h > 0.5 && keep > 0.0 && over <= 0.0) {
		float reach = max(cyf_layer_reach(cyf_ground_at(img), cyf_stretch_at(cyf_mask_at(img), stretch)) - ground, 1.0);
		keep *= pow(clamp(1.0 - h / reach, 0.0, 1.0), 2.0);
		low = face;
		if (face) {
			keep *= face_keep(img, nh, h, false) * (1.0 - smoothstep(FACE_FADE.x, FACE_FADE.y, h / reach));
		} else if (steep) {
			low = land_face;
			upright = true;
			keep *= face_keep(img, nh, h, !low);
		}
	}
	if (low && keep > 0.0) {
		keep *= side_keep(SCREEN_UV, -vp.z / vp.w, 1.0 / VIEWPORT_SIZE.x, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	}
	keep = max(keep, column);
	if (upright && column <= 0.0) {
		float a = m.a * keep;
		if (a <= 0.002) {
			discard;
		}
		ALBEDO = m.rgb / m.a;
		ALPHA = min(a, 1.0);
	} else {
		float a = cyf_steps(m.a * keep / ALPHA_TOP, alpha_steps, cyf_dither(cell)) * ALPHA_TOP;
		if (a <= 0.002) {
			discard;
		}
		ALBEDO = cyf_shade_steps(m.rgb / m.a * cyf_mottle(cell), shade_steps, cyf_dither(cell + vec2(41.0, 23.0)));
		ALPHA = min(a, 1.0);
	}
}
