// The valley's ground, painted like the rest of the game (scripts/toon.gd).
// Built on Terrain3D's minimum shader (addons/terrain_3d/extras/shaders), with
// the GROUND and EARTH brushes from toon.gd. If the brushwork in toon.gd
// changes, copy it here too.
//
// Color: the shader paints the land by itself (meadow green, golden patches,
// drier grass higher up, rock on steep faces, snow on the peaks). Anything
// painted with Terrain3D's Color brush in a color other than white shows on top,
// so roads and fields can be painted by hand in the editor.

shader_type spatial;
render_mode blend_mix,depth_draw_opaque,cull_back,specular_disabled,skip_vertex_transform;

// Defined Constants
#define MAX_REGIONS 1024 // Match Terrain3DMaterial.max_regions. Set to 64-256 for mobile

// Inline Functions
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    #define fma(a, b, c) ((a) * (b) + (c))
    #define dFdxCoarse(a) dFdx(a)
    #define dFdyCoarse(a) dFdy(a)
#endif

// Private uniforms
// Commented uniforms aren't needed for this shader, but are available for your own needs.
group_uniforms private;
uniform vec3 _target_pos = vec3(0.f);
uniform float _mesh_size = 48.f;
uniform float _subdiv = 1.f;
uniform uint _background_mode = 1u; // NONE = 0, FLAT = 1, NOISE = 2
uniform uint _mouse_layer = 0x80000000u; // Layer 32
uniform float _vertex_spacing = 1.0;
uniform float _vertex_density = 1.0; // = 1./_vertex_spacing
uniform float _region_size = 1024.0;
uniform float _region_texel_size = 0.0009765625; // = 1./region_size
uniform int _region_map_size = 32;
uniform int _region_map[1024];
//uniform vec2 _region_locations[MAX_REGIONS];
//uniform float _texture_normal_depth_array[32];
//uniform float _texture_ao_strength_array[32];
//uniform float _texture_ao_affect_array[32];
//uniform float _texture_roughness_mod_array[32];
//uniform float _texture_uv_scale_array[32];
//uniform vec2 _texture_detile_array[32];
//uniform vec4 _texture_color_array[32];
uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _control_maps : repeat_disable;
uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
//uniform highp sampler2DArray _texture_array_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
//uniform highp sampler2DArray _texture_array_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms;

// Public uniforms
group_uniforms general_uniforms;
uniform bool flat_terrain_normals = false;
group_uniforms;

// The living painted world's clock, mist and wind (PaintWorld sets these)
global uniform float paint_time;
global uniform float paint_mist;
global uniform vec2 paint_wind;

group_uniforms painted_land;
uniform vec4 meadow : source_color = vec4(0.38, 0.66, 0.24, 1.0);
uniform vec4 meadow_dark : source_color = vec4(0.28, 0.55, 0.2, 1.0);
uniform vec4 golden : source_color = vec4(0.78, 0.72, 0.32, 1.0);
uniform vec4 high_grass : source_color = vec4(0.6, 0.62, 0.3, 1.0);
uniform vec4 rock : source_color = vec4(0.78, 0.58, 0.44, 1.0);
uniform vec4 rock_band : source_color = vec4(0.9, 0.48, 0.24, 1.0);
uniform vec4 mountain : source_color = vec4(0.6, 0.56, 0.62, 1.0);
uniform vec4 snow : source_color = vec4(0.96, 0.94, 0.9, 1.0);
uniform vec4 shade_color : source_color = vec4(0.36, 0.28, 0.6, 1.0);
uniform float rock_from = 0.3;   // 1 - normal.y where grass gives way to rock
uniform float snow_line = 230.0;
group_uniforms;

group_uniforms brush;
// GROUND brush on the land, EARTH brush on rock (toon.gd BRUSHES)
uniform float paint = 0.1;
uniform float stroke_size = 0.5;
uniform float stroke_length = 3.6;
uniform float flow = 0.05;
uniform float rock_paint = 0.11;
uniform float rock_stroke_size = 0.34;
uniform float rock_stroke_length = 1.5;
group_uniforms;

varying float stroke_v;


// Varyings & Types
// Some are required for editor functions
varying vec3 v_vertex;
varying float v_vertex_xz_dist;
varying vec3 v_camera_pos;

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

const float lean = 1.0;
const float curl = 0.0;

// One layer of strokes. q is in stroke space (x along the stroke, y across),
// already divided by the stroke size. Returns (tint -1..1, warmth -1..1, coverage).
vec3 strokes(vec2 q, float t, float len, float layer, float blocky) {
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

////////////////////////
// Vertex
////////////////////////

// Takes in world space XZ (UV) coordinates
// Returns ivec3 with:
// XY: (0 to _region_size - 1) coordinates within a region
// Z: layer index used for texturearrays, -1 if not in a region
ivec3 get_index_coord(const vec2 uv) {
	vec2 r_uv = round(uv);
	ivec2 pos = ivec2(floor(r_uv * _region_texel_size)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	// clamped so the lookup never reads past the array (software GPUs crash on that)
	int map_val = _region_map[clamp(pos.y * _region_map_size + pos.x, 0, _region_map_size * _region_map_size - 1)];
	int raw_index = map_val - 1;
	// Real regions limited by max_regions
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	// Editor dummies are negative; keep them != -1 so the shader still sees a region
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	return ivec3(ivec2(mod(r_uv, _region_size)), layer_index);
}

// Takes in world space XZ (UV) and returns if the coordinate should be part of the NONE background.
bool is_none_bg(const vec2 uv) {
	ivec4 regions = ivec4(
		get_index_coord(uv - vec2(0.5, 0.0)).z,
		get_index_coord(uv - vec2(0.0, 0.5)).z,
		get_index_coord(uv + vec2(1.0, 0.0)).z,
		get_index_coord(uv + vec2(0.0, 1.0)).z);
	return any(equal(regions, ivec4(-1)));
}

float interpolated_height(vec2 pos) {
	const vec2 offsets = vec2(0, 1);
	vec2 index_id = floor(pos);
	ivec3 index[4];
	index[0] = get_index_coord(index_id + offsets.xy);
	index[1] = get_index_coord(index_id + offsets.yy);
	index[2] = get_index_coord(index_id + offsets.yx);
	index[3] = get_index_coord(index_id + offsets.xx);
	float h0 = texelFetch(_height_maps, index[0], 0).r;
	float h1 = texelFetch(_height_maps, index[1], 0).r;
	float h2 = texelFetch(_height_maps, index[2], 0).r;
	float h3 = texelFetch(_height_maps, index[3], 0).r;
	vec2 f = fract(pos);
	vec2 i = 1.0 - f;
	vec4 w = vec4(i.x * f.y, f.x * f.y, f.x * i.y, i.x * i.y);
	float h = h0 * w[0] + h1 * w[1] + h2 * w[2] + h3 * w[3];
	return h;
}

void vertex() {
	// Save Camera Position to varying for access in later functions
	v_camera_pos = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;

	// Get vertex of flat plane in world coordinates and set world UV
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Distance from target node to vertex on a flat plane
	v_vertex_xz_dist = length(v_vertex.xz - _target_pos.xz);

	// Geomorph vertex across clipmap LODs, set end and start for linear height interpolate
	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	// For LOD0 morph from a regular grid to an alternating grid to align with LOD1+
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ? // LOD0 or not
		// Shift from regular to symmetric
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) *
			round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
		// Symmetric shift
		vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	vec2 start_pos = v_vertex.xz * _vertex_density;
	vec2 end_pos = (v_vertex.xz - shift * scale) * _vertex_density;
	v_vertex.xz -= shift * scale * vertex_lerp;

	// UV coordinates in region space. 0-1 covers 1 region, 1-2 is the next region, etc.
	UV = v_vertex.xz * _vertex_density;

	// UV coordinates in region space + texel offset. Values are 0 to 1 within regions
	UV2 = fma(UV, vec2(_region_texel_size), vec2(0.5 * _region_texel_size));

	// Discard vertices for Holes. 1 lookup
	ivec3 v_region = get_index_coord(start_pos);
	uint control = floatBitsToUint(texelFetch(_control_maps, v_region, 0)).r;
	bool hole = bool(control >>2u & 0x1u);

	// Show holes to all cameras except mouse camera (on exactly 1 layer)
	if ( !(CAMERA_VISIBLE_LAYERS == _mouse_layer) &&
			(hole || (_background_mode == 0u && is_none_bg(UV)))) {
		v_vertex.x = 0. / 0.;
	} else {
		// Set final vertex height.
		float h;
		// This branch is static for each of the clipmap segments
		// Interpolated reads only occur where sub-texel values are required.
		if (scale < _vertex_spacing) {
			h = interpolated_height(UV);
		} else {
			ivec3 coord_a = get_index_coord(start_pos);
			ivec3 coord_b = get_index_coord(end_pos);
			h = mix(texelFetch(_height_maps, coord_a, 0).r,texelFetch(_height_maps, coord_b, 0).r,vertex_lerp);
		}
		v_vertex.y = h;
	}

	// Convert model space to view space w/ skip_vertex_transform render mode
	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	BINORMAL = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	TANGENT = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
}

////////////////////////
// Fragment
////////////////////////

void fragment() {
	// Recover UVs
	vec2 uv = UV;
	//vec2 uv2 = UV2;

	// Lookup offsets, ID and blend weight
	const vec3 offsets = vec3(0, 1, 2);
	vec2 index_id = floor(uv);
	vec2 weight = min(fract(uv), 1.0 - 1e-7);
	vec2 invert = 1.0 - weight;
	vec4 weights = vec4(
		invert.x * weight.y, // 0
		weight.x * weight.y, // 1
		weight.x * invert.y, // 2
		invert.x * invert.y  // 3
	);

	vec3 base_ddx = dFdxCoarse(v_vertex);
	vec3 base_ddy = dFdyCoarse(v_vertex);
	//vec4 base_derivatives = vec4(base_ddx.xz, base_ddy.xz);
	// Calculate the effective mipmap for regionspace, and if less than 0,
	// skip all extra lookups required for bilinear blend.
	float region_mip = log2(max(length(base_ddx.xz), length(base_ddy.xz)) * _vertex_density);
	bool bilerp = region_mip < 4.0;

	ivec3 index[4];
	// control map lookups, used for some normal lookups as well
	index[0] = get_index_coord(index_id + offsets.xy);
	index[1] = get_index_coord(index_id + offsets.yy);
	index[2] = get_index_coord(index_id + offsets.yx);
	index[3] = get_index_coord(index_id + offsets.xx);

	// Terrain normals
	vec3 index_normal[4];
	float h[4];
	// allows additional derivatives, eg world noise, brush previews etc
	float u = 0.0;
	float v = 0.0;

	// Re-use index[] for the first lookups, skipping some math. 3 lookups
	h[3] = texelFetch(_height_maps, index[3], 0).r; // 0 (0,0)
	h[2] = texelFetch(_height_maps, index[2], 0).r; // 1 (1,0)
	h[0] = texelFetch(_height_maps, index[0], 0).r; // 2 (0,1)
	index_normal[3] = normalize(vec3(h[3] - h[2] + u, _vertex_spacing, h[3] - h[0] + v));

	// Set flat world normal - overriden if bilerp is true
	vec3 w_normal = index_normal[3];

	// Branching smooth normals must be done seperatley for correct normals at all 4 index ids
	if (bilerp) {
		// 5 lookups
		// Fetch the additional required height values for smooth normals
		h[1] = texelFetch(_height_maps, index[1], 0).r; // 3 (1,1)
		float h_4 = texelFetch(_height_maps, get_index_coord(index_id + offsets.yz), 0).r; // 4 (1,2)
		float h_5 = texelFetch(_height_maps, get_index_coord(index_id + offsets.zy), 0).r; // 5 (2,1)
		float h_6 = texelFetch(_height_maps, get_index_coord(index_id + offsets.zx), 0).r; // 6 (2,0)
		float h_7 = texelFetch(_height_maps, get_index_coord(index_id + offsets.xz), 0).r; // 7 (0,2)

		// Calculate the normal for the remaining index ids.
		index_normal[0] = normalize(vec3(h[0] - h[1] + u, _vertex_spacing, h[0] - h_7 + v));
		index_normal[1] = normalize(vec3(h[1] - h_5 + u, _vertex_spacing, h[1] - h_4 + v));
		index_normal[2] = normalize(vec3(h[2] - h_6 + u, _vertex_spacing, h[2] - h[1] + v));

		// Set interpolated world normal
		w_normal =
			index_normal[0] * weights[0] +
			index_normal[1] * weights[1] +
			index_normal[2] * weights[2] +
			index_normal[3] * weights[3] ;
	}

	// Apply terrain normals
	vec3 w_tangent = normalize(cross(w_normal, vec3(0.0, 0.0, 1.0)));
	vec3 w_binormal = normalize(cross(w_normal, w_tangent));
	NORMAL = mat3(VIEW_MATRIX) * w_normal;
	TANGENT = mat3(VIEW_MATRIX) * w_tangent;
	BINORMAL = mat3(VIEW_MATRIX) * w_binormal;

	if (flat_terrain_normals) {
		NORMAL = normalize(cross(dFdyCoarse(VERTEX),dFdxCoarse(VERTEX)));
		TANGENT = normalize(cross(NORMAL, VIEW_MATRIX[2].xyz));
		BINORMAL = normalize(cross(NORMAL, TANGENT));
	}

	// --- Paint the land -------------------------------------------------------
	vec3 wp = v_vertex;
	float slope = 1.0 - w_normal.y;
	// meadow with darker and golden patches; drier grass higher up
	float patch = noise3(vec3(wp.xz * 0.018, 3.0)) * 0.65 + noise3(vec3(wp.xz * 0.06, 7.0)) * 0.35;
	vec3 col = mix(meadow_dark.rgb, meadow.rgb, smoothstep(0.3, 0.6, patch));
	col = mix(col, golden.rgb, smoothstep(0.62, 0.8, patch) * 0.8);
	col = mix(col, high_grass.rgb, smoothstep(25.0, 110.0, wp.y) * 0.7);
	// rock on steep faces, in layered sandstone bands
	float rk = smoothstep(rock_from, rock_from + 0.14, slope + (noise3(wp * 0.08) - 0.5) * 0.22);
	// layered sandstone bands, broken up so cliffs don't read as dunes
	float band = smoothstep(0.4, 0.7, noise3(vec3(wp.x * 0.02, wp.y * 0.3, wp.z * 0.02)));
	float tone = noise3(wp * 0.012);
	vec3 stone = mix(rock.rgb, rock_band.rgb, band * 0.45);
	stone = mix(stone, stone * vec3(0.72, 0.68, 0.74), smoothstep(0.45, 0.75, tone));
	stone = mix(stone, high_grass.rgb * 0.9, smoothstep(0.62, 0.8, noise3(wp * 0.035)) * 0.6);
	// high rock turns cooler, like distant mountains in a painting
	stone = mix(stone, mountain.rgb, smoothstep(70.0, 260.0, wp.y));
	col = mix(col, stone, rk);
	// snow on the peaks
	float sn = smoothstep(snow_line - 30.0, snow_line + 30.0, wp.y + noise3(wp * 0.03) * 50.0) * smoothstep(0.75, 0.45, slope);
	col = mix(col, snow.rgb, sn);

	// Hand-painted color from the editor wins over the land's own paint
	// (each texel counts as painted or not, so painted edges don't fade to white)
	vec3 cm = vec3(0.0);
	float painted = 0.0;
	for (int i = 0; i < 4; i++) {
		vec3 c = texelFetch(_color_maps, index[i], 0).rgb;
		float pw = (1.0 - smoothstep(0.95, 0.99, min(c.r, min(c.g, c.b)))) * weights[i];
		cm += c * pw;
		painted += pw;
	}
	col = mix(col, cm / max(painted, 1e-4), painted);

	// --- Brush strokes (toon.gd): GROUND on the land, EARTH (blocky) on rock --
	float size = mix(stroke_size, rock_stroke_size, rk);
	float slen = mix(stroke_length, rock_stroke_length, rk);
	float amt0 = mix(paint, rock_paint, rk);
	float t = paint_time;
	vec3 an = abs(w_normal);
	vec2 p;
	vec2 dir;
	if (an.y > max(an.x, an.z)) {
		p = wp.xz;
		dir = paint_wind;
	} else if (an.x > an.z) {
		p = vec2(wp.z, wp.y);
		dir = vec2(1.0, paint_wind.y * 0.45);
	} else {
		p = wp.xy;
		dir = vec2(1.0, paint_wind.x * 0.45);
	}
	dir = normalize(dir);
	vec2 q = vec2(dot(p, dir), dot(p, vec2(-dir.y, dir.x))) / size;
	float len = slen * mix(1.0, 0.6, paint_mist);
	q.x /= len;
	q.x -= t * flow * (1.0 - rk) * mix(1.0, 0.3, paint_mist);
	vec3 s1 = strokes(q, t, len, 0.0, rk);
	vec3 s2 = strokes(q + vec2(0.37, 0.61), t, len, 1.0, rk);
	vec3 st = s1.z >= s2.z ? s1 : s2;
	float fade = clamp(1.6 - length(fwidth(q)) * 2.2, 0.0, 1.0);
	float amt = amt0 * fade * mix(1.0, 0.55, paint_mist);
	float wash = noise3(wp * 0.35) - 0.5;
	// far off, a broad wash keeps the hills painterly where strokes fade
	float far_wash = (noise3(wp * 0.02) - 0.5) * (1.0 - fade) * 0.18;
	float bristle = fract(sin(floor(q.y * 9.0) * 91.7) * 4375.5) - 0.5;
	col *= 1.0 + (st.x * st.z + wash * 0.8) * amt * 1.6 + bristle * amt * 0.35 * st.z + far_wash;
	col += st.y * st.z * vec3(0.22, 0.06, -0.12) * amt * 1.2;
	col += step(0.82, st.x * 0.5 + 0.5) * st.z * amt * 0.5 * vec3(1.0, 0.92, 0.75) * col;
	stroke_v = st.x * st.z * fade;

	// Mist: a light grey-green hue drains the color. Not darkness.
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	vec3 haze = mix(vec3(l), vec3(0.66, 0.72, 0.66) * (0.35 + l * 0.75), 0.4);
	col = mix(col, haze, paint_mist * 0.5);

	ALBEDO = max(col, vec3(0.0));
	ROUGHNESS = 1.0;
}

void light() {
	// Soft painted bands, with the line between light and shadow brushed
	float ndl = dot(NORMAL, LIGHT) + stroke_v * 0.12;
	float lit = smoothstep(-0.02, 0.14, ndl) * smoothstep(0.3, 0.7, ATTENUATION);
	float mid = smoothstep(-0.45, -0.28, ndl);
	float level = max(lit, mid * 0.5);
	vec3 tint = mix(shade_color.rgb, vec3(1.0), level);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * tint * mix(0.3, 1.0, level);
}

