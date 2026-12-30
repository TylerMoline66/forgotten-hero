extends RefCounted
## The game's look, shared by everything: a living painted world (bible, Art
## direction, decided Dec 18).
##
##   * Every surface is painted in visible brush strokes, and each element has
##     its own brushwork: earth heavy and blocky, water long and curling, air
##     light and sweeping (sky, grass in the wind), fire short and flickering.
##     It's kept quiet on purpose: something you notice after a few hours.
##   * Built things sit halfway between their own fine strokes and the land's
##     flowing ones (50/50 in stroke size, wind lean and motion), and move at
##     half the land's pace, so the frame animates as one painting.
##   * The world is never still: strokes lean and drift with the wind, foliage
##     and cloth sway. Everything runs on PaintWorld's clock, which the mist
##     slows to half speed (it never stops it).
##   * No outlines on the world. Shapes get deeper color where they meet
##     (pigment pooling at the edge of a wash), done on screen by post_material().
##   * The hero, other people and anything being bent get a soft, dark painted
##     edge of varied thickness that breaks where light hits them.
##   * Light still falls into bands with cool violet shadows and a warm rim,
##     but the bands are softer and the line between them is brushed.
##   * Mist: a light grey-green hue drains the color. The hero keeps most of his.
##
## The clock, mist level, wind and sun come from global shader uniforms that
## PaintWorld (paint_world.gd) sets each frame; they're declared in project.godot.

enum Brush { FIGURE, SKIN, BUILT, CLOTH, EARTH, GROUND, FOLIAGE, WATER, FIRE }

## Per-brush settings. size = stroke width in metres, length = length/width,
## paint = how much strokes vary in color, lean = how much they lean in the
## wind, pace = how fast they move (land 1.0, built 0.5), blocky/curl = shape,
## flow = how fast strokes travel along themselves, detail = brush strength
## (faces and hands ease off so expressions stay readable), sheen = how much a
## surface shines (each element its own: water most, then stone, leaves, skin,
## roof glaze; cloth and soil none), mirror = how much it reflects the world.
const LAND_SIZE := 0.5
const LAND_LENGTH := 3.6
const BUILT_OWN_SIZE := 0.1      # what a house's own refined stroke would be
const BUILT_OWN_LENGTH := 2.0
const BRUSHES := {
	Brush.FIGURE: {"size": 0.07, "length": 2.2, "paint": 0.07, "lean": 0.15, "pace": 0.5, "sheen": 0.08},
	Brush.SKIN: {"size": 0.06, "length": 1.6, "paint": 0.03, "lean": 0.0, "pace": 0.5, "detail": 0.35, "sheen": 0.14},
	# 50/50 between the house's own refined stroke and the land's flowing one
	Brush.BUILT: {"size": (BUILT_OWN_SIZE + LAND_SIZE) * 0.5, "length": (BUILT_OWN_LENGTH + LAND_LENGTH) * 0.5,
		"paint": 0.09, "lean": 0.5, "pace": 0.5, "sheen": 0.1},
	Brush.CLOTH: {"size": 0.16, "length": 2.6, "paint": 0.09, "lean": 0.5, "pace": 0.5},
	Brush.EARTH: {"size": 0.34, "length": 1.5, "paint": 0.11, "lean": 0.12, "pace": 0.5, "blocky": 1.0, "sheen": 0.22},
	Brush.GROUND: {"size": LAND_SIZE, "length": LAND_LENGTH, "paint": 0.1, "lean": 1.0, "pace": 1.0, "flow": 0.05},
	Brush.FOLIAGE: {"size": 0.2, "length": 1.4, "paint": 0.12, "lean": 1.0, "pace": 1.0, "sheen": 0.16},
	Brush.WATER: {"size": 0.3, "length": 6.0, "paint": 0.14, "lean": 0.6, "pace": 1.0, "curl": 0.9, "flow": 0.55, "sheen": 0.9, "mirror": 1.0},
	Brush.FIRE: {"size": 0.05, "length": 1.3, "paint": 0.16, "lean": 1.0, "pace": 6.0},
}

static var _paint_shader: Shader
static var _edge_shader: Shader
static var _cache := {}

const NOISE_LIB := """
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float hash13(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
"""

const PAINT_CODE := """
shader_type spatial;
render_mode cull_back;

global uniform float paint_time;
global uniform float paint_mist;
global uniform vec2 paint_wind;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 shade_color : source_color = vec4(0.36, 0.28, 0.6, 1.0);
uniform float rim_amount = 0.2;
uniform vec3 emission = vec3(0.0);
uniform float paint = 0.1;
uniform float stroke_size = 0.4;
uniform float stroke_length = 3.0;
uniform float lean = 1.0;
uniform float pace = 1.0;
uniform float blocky = 0.0;
uniform float curl = 0.0;
uniform float flow = 0.0;
uniform vec2 flow_dir = vec2(0.0);
uniform float detail = 1.0;
uniform float keep_color = 0.0;
uniform float sway = 0.0;
uniform float sway_height = 1.0;
uniform float sway_hang = 0.0;
// Shine, painted: a soft highlight shape, broken up by the strokes
uniform float sheen = 0.0;
// Reflection: 1 = the stream and the well mirror the sky and the street,
// smeared along the water's strokes
uniform float mirror = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;
varying float stroke_v;

#NOISE

void vertex() {
	if (sway > 0.0) {
		// Foliage and cloth move with the wind: more at the free end
		float y01 = clamp(VERTEX.y / sway_height + 0.5, 0.0, 1.0);
		float k = mix(y01, 1.0 - y01, sway_hang);
		vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float t = paint_time * pace;
		float ph = hash13(floor(o * 3.0)) * 6.283;
		float gust = 0.55 + 0.45 * sin(t * 0.7 + o.x * 0.11 + o.z * 0.07);
		float s = (sin(t * 1.9 + ph) * 0.6 + 0.4) * gust * sway * k;
		vec3 w = vec3(paint_wind.x, 0.0, paint_wind.y) * s + vec3(0.0, -abs(s) * 0.15, 0.0);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * w;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// One layer of strokes. q is in stroke space (x along the stroke, y across),
// already divided by the stroke size. Returns (tint -1..1, warmth -1..1, coverage).
vec3 strokes(vec2 q, float t, float len, float layer) {
	vec2 base = floor(q - 0.5);
	vec3 best = vec3(0.0);
	float best_rank = -1.0;
	for (int j = 0; j < 2; j++) {
		for (int i = 0; i < 2; i++) {
			vec2 cell = base + vec2(float(i), float(j));
			vec2 h = hash22(cell + layer * 17.0);
			vec2 c = cell + 0.5 + (h - 0.5) * 0.6;
			vec2 d = q - c;
			// strokes lean with the wind, each on its own beat
			float a = (h.x - 0.5) * 0.5 + sin(t * 1.3 + h.y * 6.283) * 0.18 * lean;
			if (blocky > 0.0) {
				a = mix(a, round(a / 0.392) * 0.392, blocky);
			}
			d = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * d;
			d.x *= len;
			d.y += curl * 0.35 * d.x * d.x * (h.y - 0.5) * 2.0;
			// shape: soft tapered ellipse, or a square-ended slab for earth
			vec2 e = vec2(d.x / (0.55 * len + 0.4), d.y / 0.38);
			float r = mix(length(e), max(abs(e.x) * 0.92, abs(e.y)), blocky);
			float cover = 1.0 - smoothstep(0.75, 1.0, r);
			float rank = cover * (0.5 + h.y);
			if (rank > best_rank) {
				best_rank = rank;
				best = vec3(h.x * 2.0 - 1.0, hash12(cell * 1.7 + 3.1 + layer) * 2.0 - 1.0, cover);
			}
		}
	}
	return best;
}

void fragment() {
	vec3 col = albedo.rgb;
	float t = paint_time * pace;
	vec3 an = abs(world_nrm);
	vec2 p;
	vec2 dir;
	// Lay the strokes on the plane the surface mostly faces. On the ground
	// they run with the wind; on walls they run sideways and lean with it.
	if (an.y > max(an.x, an.z)) {
		p = world_pos.xz;
		dir = paint_wind;
	} else if (an.x > an.z) {
		p = vec2(world_pos.z, world_pos.y);
		dir = vec2(1.0, paint_wind.y * 0.45 * lean);
	} else {
		p = world_pos.xy;
		dir = vec2(1.0, paint_wind.x * 0.45 * lean);
	}
	if (length(flow_dir) > 0.0 && an.y > 0.5) {
		dir = flow_dir;
	}
	dir = normalize(dir);
	vec2 q = vec2(dot(p, dir), dot(p, vec2(-dir.y, dir.x))) / stroke_size;
	// Mist: strokes get shorter and stop drifting (it's stagnant, not frozen)
	float len = stroke_length * mix(1.0, 0.6, paint_mist);
	q.x /= len;
	q.x -= t * flow * mix(1.0, 0.3, paint_mist);
	vec3 s1 = strokes(q, t, len, 0.0);
	vec3 s2 = strokes(q + vec2(0.37, 0.61), t, len, 1.0);
	vec3 s = s1.z >= s2.z ? s1 : s2;

	// Far away, strokes fade to an even wash instead of shimmering
	float fade = clamp(1.6 - length(fwidth(q)) * 2.2, 0.0, 1.0);
	float amt = paint * detail * fade * mix(1.0, 0.55, paint_mist);
	// a slow watercolor bloom under the strokes
	float wash = noise3(world_pos * 0.35) - 0.5;
	// bristle streaks along each stroke
	float bristle = fract(sin(floor(q.y * 9.0) * 91.7) * 4375.5) - 0.5;
	col *= 1.0 + (s.x * s.z + wash * 0.8) * amt * 1.6 + bristle * amt * 0.35 * s.z;
	col += s.y * s.z * vec3(0.22, 0.06, -0.12) * amt * 1.2;
	// light catches the odd stroke
	col += step(0.82, s.x * 0.5 + 0.5) * s.z * amt * 0.5 * vec3(1.0, 0.92, 0.75) * albedo.rgb;
	stroke_v = s.x * s.z * fade * detail;

	// Shine and reflection. Most surfaces are matte paper; only the elements
	// that shine get a highlight, and only water mirrors (the sky, plus
	// screen-space reflections of the street on Ultra). Strokes bend the reflection, so it smears like
	// paint instead of reading as a perfect mirror. The mist dulls both.
	float dull = mix(1.0, 0.45, paint_mist);
	SPECULAR = 0.7 * mirror * dull;
	ROUGHNESS = mix(1.0, 0.06 + abs(s.x) * 0.1, mirror * dull);
	if (mirror > 0.0) {
		// water takes on what it reflects: darken its own paint so the
		// reflected sky and street read on top of it
		col *= mix(1.0, 0.8, mirror * dull);
		METALLIC = 0.2 * mirror * dull;
		vec3 tilt = vec3(s.x * s.z, s.y * s.z * 0.6, 0.0) * 0.12 * mirror;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tilt.x, 0.0, tilt.y, 0.0)).xyz);
	}

	// Mist: a light grey-green hue drains the color. Not darkness.
	float m = paint_mist * (1.0 - keep_color);
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	vec3 haze = mix(vec3(l), vec3(0.66, 0.72, 0.66) * (0.35 + l * 0.75), 0.4);
	col = mix(col, haze, m * 0.5);

	ALBEDO = max(col, vec3(0.0));
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	rim = smoothstep(0.62, 0.74, rim) * rim_amount * (1.0 - m * 0.6);
	EMISSION = col * rim * vec3(1.0, 0.86, 0.66) + emission * (1.0 - m * 0.4);
}

void light() {
	// Soft painted bands, with the line between light and shadow brushed
	float ndl = dot(NORMAL, LIGHT) + stroke_v * 0.12;
	if (!LIGHT_IS_DIRECTIONAL) {
		// Lanterns and other local lights: a warm pool that fades with
		// distance, banded softly like the sun, nothing outside its reach
		float pool = ATTENUATION;
		float band = mix(0.35, 1.0, smoothstep(-0.1, 0.2, ndl));
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * pool * band;
	} else {
		float lit = smoothstep(-0.02, 0.14, ndl) * smoothstep(0.3, 0.7, ATTENUATION);
		float mid = smoothstep(-0.45, -0.28, ndl);
		float level = max(lit, mid * 0.5);
		vec3 tint = mix(shade_color.rgb, vec3(1.0), level);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * tint * mix(0.3, 1.0, level);
	}
	if (sheen > 0.0) {
		// A painted highlight: one soft-edged dab where the light glances
		// off, not a glossy gradient. Strokes nibble at its edge.
		vec3 h = normalize(LIGHT + VIEW);
		float g = pow(max(dot(NORMAL, h), 0.0), mix(24.0, 160.0, sheen));
		float dab = smoothstep(0.32, 0.5, g + stroke_v * 0.25);
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * dab * sheen * 0.45 * (1.0 - paint_mist * 0.6);
	}
}
"""

## The soft painted edge on people and on earth being bent: dark, varied in
## thickness like a brush, and it breaks where the sun hits.
const EDGE_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, fog_disabled;

global uniform vec3 paint_sun;
global uniform float paint_mist;

uniform vec4 edge_color : source_color = vec4(0.16, 0.1, 0.12, 1.0);
uniform float px = 2.5;
uniform bool radial = false;

#NOISE

void vertex() {
	vec3 dir = radial ? normalize(VERTEX + vec3(0.0001)) : NORMAL;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(dir, 0.0)).xyz);
	float n = noise3(wp * 7.0) * 0.65 + noise3(wp * 19.0) * 0.35;
	float w = px * (0.3 + 1.25 * n);
	w *= mix(1.0, 0.08, smoothstep(0.0, 0.55, dot(wn, paint_sun)));
	w *= 1.0 - 0.35 * paint_mist;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 vn = normalize((MODELVIEW_MATRIX * vec4(dir, 0.0)).xyz);
	vec2 off = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float l = length(off);
	if (l > 0.0001) {
		off /= l;
	}
	clip.xy += off * w * 2.0 / VIEWPORT_SIZE * clip.w * (VIEWPORT_SIZE.y / 900.0);
	POSITION = clip;
}

void fragment() {
	ALBEDO = edge_color.rgb;
}
"""

## Full-screen pass: deeper, richer color where shapes meet (no lines), and in
## the mist the edges soften into haze.
const POST_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

global uniform float paint_mist;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform float strength = 0.3;
uniform float radius = 1.6;

#NOISE

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 nrm(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = radius * (VIEWPORT_SIZE.y / 900.0) / VIEWPORT_SIZE;
	vec3 c = texture(screen_tex, uv).rgb;
	float dc = lin_depth(uv, INV_PROJECTION_MATRIX);
	vec2 o[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	float rise = 0.0;
	float bend = 0.0;
	vec3 nc = nrm(uv);
	for (int i = 0; i < 4; i++) {
		float dn = lin_depth(uv + o[i], INV_PROJECTION_MATRIX);
		// only pool on the nearer side, so nothing bleeds onto the sky behind
		rise += max(dn - dc, 0.0);
		bend += 1.0 - clamp(dot(nc, nrm(uv + o[i])), 0.0, 1.0);
	}
	float e = smoothstep(0.03, 0.2, rise / max(dc, 0.5)) + smoothstep(0.15, 0.9, bend);
	e = clamp(e, 0.0, 1.0);
	if (dc > 900.0) {
		e = 0.0;
	}
	// break it up like pigment, so it never reads as a drawn line
	vec2 sp = FRAGCOORD.xy / (VIEWPORT_SIZE.y / 900.0);
	float br = noise3(vec3(sp * 0.09, 1.0)) * 0.7 + noise3(vec3(sp * 0.33, 2.0)) * 0.3;
	e *= smoothstep(0.2, 0.75, br);
	float k = strength * mix(1.0, 0.5, paint_mist);
	vec3 deep = pow(max(c, vec3(0.0)), vec3(1.55)) * 0.92;
	vec3 col = mix(c, deep, e * k * 2.2);
	if (paint_mist > 0.01) {
		// edges dissolve into haze
		vec3 blur = vec3(0.0);
		for (int i = 0; i < 4; i++) {
			blur += texture(screen_tex, uv + o[i] * 2.5).rgb;
		}
		col = mix(col, blur * 0.25, paint_mist * 0.3);
	}
	ALBEDO = col;
}
"""

## Painted sky: the sweeping strokes of air, drifting with the wind.
const SKY_CODE := """
shader_type sky;

global uniform float paint_time;
global uniform float paint_mist;
global uniform vec2 paint_wind;

uniform vec4 top_color : source_color = vec4(0.14, 0.38, 0.86, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.98, 0.76, 0.5, 1.0);
uniform vec4 ground_color : source_color = vec4(0.98, 0.78, 0.55, 1.0);
uniform float paint = 0.07;

#NOISE

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 col = mix(horizon_color.rgb, top_color.rgb, smoothstep(0.0, 0.42, y));
	if (y < 0.0) {
		col = ground_color.rgb;
	}
	// long, light strokes swept across the dome
	vec2 uv = d.xz / (abs(y) + 0.22);
	vec2 w = normalize(paint_wind);
	vec2 q = vec2(dot(uv, w), dot(uv, vec2(-w.y, w.x)));
	q.x += paint_time * 0.02;
	float band = noise3(vec3(q.x * 0.35, q.y * 4.0, 0.0)) * 0.65 + noise3(vec3(q.x * 0.9, q.y * 11.0, 3.0)) * 0.35;
	float cloud = noise3(vec3(q * vec2(0.25, 1.1), paint_time * 0.01));
	col *= 1.0 + (band - 0.5) * paint * 2.0;
	col = mix(col, vec3(1.0, 0.95, 0.88), smoothstep(0.62, 0.85, cloud) * 0.35 * smoothstep(0.0, 0.25, y));
	// a soft sun
	float sun = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += LIGHT0_COLOR * (pow(sun, 600.0) * 2.0 + pow(sun, 12.0) * 0.18) * (1.0 - paint_mist * 0.6);
	// mist: a pale grey-green hue
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(0.72, 0.77, 0.72) * (0.55 + l * 0.5), paint_mist * 0.5);
	COLOR = col;
}
"""


## Painted dust and smoke with depth: each puff is a flat card shaded as if it
## were a ball (lit side toward the sun, violet on the shadow side, a warm rim
## against the light), with a ragged brushed edge, and it fades softly where
## it meets the ground instead of cutting a hard line into it. Many of them
## overlap into a cloud you read as having volume. Used by Feel.dust().
const PUFF_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded, fog_disabled;

global uniform vec3 paint_sun;
global uniform float paint_mist;

uniform vec4 albedo : source_color = vec4(0.75, 0.62, 0.48, 1.0);
uniform vec4 shade_color : source_color = vec4(0.42, 0.34, 0.58, 1.0);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying float seed;

#NOISE

void vertex() {
	// Face the camera: turn the card's corners to the camera's axes in the
	// world, then back into the particle's own space (keeps its size)
	vec3 off = mat3(INV_VIEW_MATRIX) * VERTEX * length(MODEL_MATRIX[0].xyz);
	VERTEX = inverse(mat3(MODEL_MATRIX)) * off;
	seed = INSTANCE_CUSTOM.x * 13.0 + MODEL_MATRIX[3].x * 3.1 + MODEL_MATRIX[3].z * 1.7;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	// ragged, brushed silhouette
	float ang = atan(c.y, c.x);
	float rag = noise3(vec3(cos(ang) * 2.2, sin(ang) * 2.2, seed)) * 0.35 + noise3(vec3(c * 5.0, seed + 4.0)) * 0.18;
	float r = length(c) + rag - 0.2;
	float shape = 1.0 - smoothstep(0.55, 0.78, r);
	if (shape <= 0.001) {
		discard;
	}
	// shade it like a ball: a fake normal from the card's position
	vec3 n_view = normalize(vec3(c * 0.9, sqrt(max(1.0 - dot(c, c) * 0.81, 0.05))));
	vec3 n = (INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz;
	float lit = smoothstep(-0.25, 0.45, dot(n, normalize(paint_sun)));
	vec3 col = mix(shade_color.rgb * albedo.rgb * 1.25, albedo.rgb * 1.12, lit);
	// a warm rim where the sun is behind the cloud
	float back = max(dot(-(INV_VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz, normalize(paint_sun)), 0.0);
	col += vec3(1.0, 0.82, 0.55) * smoothstep(0.35, 0.75, r) * back * 0.35;
	// mist: the grey-green hue
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	col = mix(col, vec3(0.66, 0.72, 0.66) * (0.35 + l * 0.75), paint_mist * 0.5);
	// soft where it meets the ground or a wall
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_z = -sv.z / sv.w;
	float soft = clamp((scene_z + VERTEX.z) / 0.6, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = shape * COLOR.a * soft * 0.85;
}
"""

static var _puff_shader: Shader


## Material for one dust or smoke puff (see PUFF_CODE).
static func puff_material(color: Color) -> ShaderMaterial:
	if _puff_shader == null:
		_puff_shader = Shader.new()
		_puff_shader.code = PUFF_CODE.replace("#NOISE", NOISE_LIB)
	var m := ShaderMaterial.new()
	m.shader = _puff_shader
	m.set_shader_parameter("albedo", color)
	# Draw after the color-pooling screen pass (priority 100). That pass
	# repaints the screen from a copy taken before see-through things are
	# drawn, so anything see-through drawn before it would vanish.
	m.render_priority = 120
	return m


static func _shaders() -> void:
	if _paint_shader != null:
		return
	_paint_shader = Shader.new()
	_paint_shader.code = PAINT_CODE.replace("#NOISE", NOISE_LIB)
	_edge_shader = Shader.new()
	_edge_shader.code = EDGE_CODE.replace("#NOISE", NOISE_LIB)


static func _apply_brush(m: ShaderMaterial, brush: int) -> void:
	var b: Dictionary = BRUSHES[brush]
	m.set_shader_parameter("stroke_size", b.get("size", 0.4))
	m.set_shader_parameter("stroke_length", b.get("length", 3.0))
	m.set_shader_parameter("paint", b.get("paint", 0.1))
	m.set_shader_parameter("lean", b.get("lean", 1.0))
	m.set_shader_parameter("pace", b.get("pace", 1.0))
	m.set_shader_parameter("blocky", b.get("blocky", 0.0))
	m.set_shader_parameter("curl", b.get("curl", 0.0))
	m.set_shader_parameter("flow", b.get("flow", 0.0))
	m.set_shader_parameter("detail", b.get("detail", 1.0))
	m.set_shader_parameter("sheen", b.get("sheen", 0.0))
	m.set_shader_parameter("mirror", b.get("mirror", 0.0))
	if brush == Brush.FIGURE or brush == Brush.SKIN:
		m.set_shader_parameter("keep_color", 0.8)


## A painted material for the world: no edge line. Materials with the same
## color and brush are shared.
static func world(color: Color, brush: int = Brush.BUILT, rim: bool = false) -> ShaderMaterial:
	var key := "%s|%d|%s" % [color.to_html(), brush, rim]
	if _cache.has(key):
		return _cache[key]
	_shaders()
	var m := ShaderMaterial.new()
	m.shader = _paint_shader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("rim_amount", 0.2 if rim else 0.0)
	_apply_brush(m, brush)
	_cache[key] = m
	return m


## A world material that sways in the wind (tree crowns, banners, bunting).
## `height` is the mesh's height; `hang` = true when it hangs from the top.
static func swaying(color: Color, brush: int, amount: float, height: float, hang: bool = false) -> ShaderMaterial:
	var m := world(color, brush).duplicate() as ShaderMaterial
	m.set_shader_parameter("sway", amount)
	m.set_shader_parameter("sway_height", height)
	m.set_shader_parameter("sway_hang", 1.0 if hang else 0.0)
	return m


## A painted material for people and things being bent. `outline` adds the
## soft painted edge; `width` sets how heavy it is.
static func mat(color: Color, outline: bool = true, width: float = 0.03, radial: bool = false, rim: bool = true, brush: int = Brush.FIGURE) -> ShaderMaterial:
	_shaders()
	var m := ShaderMaterial.new()
	m.shader = _paint_shader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("rim_amount", 0.2 if rim else 0.0)
	_apply_brush(m, brush)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = _edge_shader
		o.set_shader_parameter("px", clampf(1.2 + width * 50.0, 1.0, 3.6))
		o.set_shader_parameter("radial", radial)
		o.set_shader_parameter("edge_color", Color(0.17, 0.1, 0.13).lerp(color.darkened(0.72), 0.4))
		m.next_pass = o
	return m


## Earth: heavy, blocky strokes. With `edge`, it's earth the hero is bending.
static func earth(color: Color, edge: bool = false, width: float = 0.03, radial: bool = true) -> ShaderMaterial:
	if not edge:
		return world(color, Brush.EARTH, true)
	return mat(color, true, width, radial, true, Brush.EARTH)


## Same look, glowing (lanterns, the well water catching the sun). Lanterns
## get fire's short, flickering strokes.
static func glow(color: Color, strength: float = 1.2, brush: int = Brush.FIRE) -> ShaderMaterial:
	var m := world(color, brush).duplicate() as ShaderMaterial
	m.set_shader_parameter("emission", Vector3(color.r, color.g, color.b) * strength)
	return m


static func post_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = POST_CODE.replace("#NOISE", NOISE_LIB)
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 100
	return m


static func sky_material(top: Color, horizon: Color, ground: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SKY_CODE.replace("#NOISE", NOISE_LIB)
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("top_color", top)
	m.set_shader_parameter("horizon_color", horizon)
	m.set_shader_parameter("ground_color", ground)
	return m


## The painted shader's source, for earth_patch.gd, which swaps the color
## line for per-vertex soil color.
static func paint_code() -> String:
	return PAINT_CODE.replace("#NOISE", NOISE_LIB)


## A lumpy, faceted rock. Same seed = same rock.
static func rock_mesh(radius: float, seed_value: int, squash: Vector3 = Vector3.ONE) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 8
	sphere.rings = 5
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var disp := PackedVector3Array()
	disp.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var key := [roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0), seed_value]
		var h := float(absi(hash(key)) % 10007) / 10007.0
		disp[i] = v * (1.0 + (h - 0.5) * 0.45) * squash
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, idx.size(), 3):
		var a := disp[idx[t]]
		var b := disp[idx[t + 1]]
		var c := disp[idx[t + 2]]
		var n := (b - a).cross(c - a)
		if n.length() < 0.000001:
			continue
		n = n.normalized()
		if n.dot((a + b + c) / 3.0) < 0.0:
			n = -n
		st.set_normal(n)
		st.add_vertex(a)
		st.set_normal(n)
		st.add_vertex(b)
		st.set_normal(n)
		st.add_vertex(c)
	return st.commit()


## A tree crown with real shape: a dense sphere pushed out into leafy lumps,
## with smooth normals so light rolls over it. Earth stays faceted (rock_mesh);
## this is for soft, living things. Same seed = same crown; meshes are shared.
static var _crowns := {}

static func crown_mesh(radius: float, seed_value: int) -> ArrayMesh:
	var key := "%d|%d" % [roundi(radius * 100.0), seed_value % 8]
	if _crowns.has(key):
		return _crowns[key]
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 40
	sphere.rings = 20
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_value % 8
	noise.frequency = 0.85 / maxf(radius, 0.1)
	noise.fractal_octaves = 2
	for i in verts.size():
		var v := verts[i]
		var n := noise.get_noise_3dv(v)
		# lumps bulge out more than they dent in; the underside is flatter
		var bulge := 1.0 + maxf(n, -0.15) * 0.5
		if v.y < 0.0:
			bulge = lerpf(bulge, 0.92, clampf(-v.y / radius, 0.0, 1.0) * 0.6)
		verts[i] = v * bulge
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.generate_normals()
	var mesh := st.commit()
	_crowns[key] = mesh
	return mesh
