extends RefCounted
## The game's look, shared by everything: a painted, cartoon cel shader with
## heavy ink outlines.
##
##   * Light falls into hard bands (lit, mid-tone, shadow) instead of smooth shading.
##   * Shadows are tinted cool violet instead of going grey, so colors stay rich.
##   * A soft painted variation runs across every surface, like brushwork.
##   * A warm rim light picks out silhouettes.
##   * Ink lines are drawn a constant thickness on screen, so they stay bold
##     at any distance.

static var _cel_shader: Shader
static var _outline_shader: Shader

const CEL_CODE := """
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 shade_color : source_color = vec4(0.36, 0.28, 0.6, 1.0);
uniform float rim_amount = 0.2;
uniform float paint = 0.08;
uniform vec3 emission = vec3(0.0);

varying vec3 world_pos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = noise(world_pos * 1.6) * 0.6 + noise(world_pos * 5.1) * 0.4;
	vec3 col = albedo.rgb * (1.0 + (n - 0.5) * 2.0 * paint);
	ALBEDO = col;
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	rim = smoothstep(0.66, 0.72, rim) * rim_amount;
	EMISSION = col * rim * vec3(1.0, 0.86, 0.66) + emission;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.02, 0.06, ndl) * smoothstep(0.45, 0.55, ATTENUATION);
	float mid = smoothstep(-0.38, -0.34, ndl);
	float level = max(lit, mid * 0.5);
	vec3 tint = mix(shade_color.rgb, vec3(1.0), level);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * tint * mix(0.3, 1.0, level);
}
"""

const OUTLINE_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.1, 0.06, 0.05, 1.0);
uniform float px = 3.0;
uniform bool radial = false;

void vertex() {
	vec3 dir = radial ? normalize(VERTEX + vec3(0.0001)) : NORMAL;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 vn = normalize((MODELVIEW_MATRIX * vec4(dir, 0.0)).xyz);
	vec2 off = (PROJECTION_MATRIX * vec4(vn, 0.0)).xy;
	float l = length(off);
	if (l > 0.0001) {
		off /= l;
	}
	clip.xy += off * px * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
"""


## A cel-shaded material. `width` sets how heavy the ink line is.
static func mat(color: Color, outline: bool = true, width: float = 0.03, radial: bool = false, rim: bool = true) -> ShaderMaterial:
	if _cel_shader == null:
		_cel_shader = Shader.new()
		_cel_shader.code = CEL_CODE
		_outline_shader = Shader.new()
		_outline_shader.code = OUTLINE_CODE
	var m := ShaderMaterial.new()
	m.shader = _cel_shader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("rim_amount", 0.2 if rim else 0.0)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = _outline_shader
		o.set_shader_parameter("px", clampf(1.8 + width * 60.0, 1.5, 5.0))
		o.set_shader_parameter("radial", radial)
		o.set_shader_parameter("outline_color", Color(0.1, 0.06, 0.05).lerp(color.darkened(0.85), 0.25))
		m.next_pass = o
	return m


## Same look, glowing (lanterns, the well water catching the sun).
static func glow(color: Color, strength: float = 1.2) -> ShaderMaterial:
	var m := mat(color, false)
	m.set_shader_parameter("emission", Vector3(color.r, color.g, color.b) * strength)
	return m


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
