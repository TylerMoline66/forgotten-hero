extends Node3D
## Grass that moves: tufts of painted blades that lean with the wind, with
## gusts rolling across the field like long sweeping strokes (air's brushwork).
## Built as one MultiMesh per 12 m square so far squares are skipped, and
## tufts shrink away with distance so there's no pop. It all runs on
## PaintWorld's clock, so the mist slows it to half speed.

const CHUNK := 12.0
const DENSITY := 4.0          # tufts per square metre
const VIEW_RANGE := 30.0      # tufts are fully gone by here

var area := Rect2(-50, -50, 100, 100)    # x, z
var holes: Array = []                    # Rect2s (x, z) to leave bare
var base_color := Color(0.27, 0.52, 0.19)
var tip_color := Color(0.62, 0.8, 0.32)

const GRASS_CODE := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;

global uniform float paint_time;
global uniform float paint_mist;
global uniform vec2 paint_wind;

uniform vec4 base_color : source_color;
uniform vec4 tip_color : source_color;
uniform vec4 shade_color : source_color = vec4(0.36, 0.28, 0.6, 1.0);
uniform float view_range = 34.0;

varying float tip;
varying float tint;
varying float crest;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	tip = UV.y;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	tint = hash12(o.xz * 3.1);
	// gusts roll across the field in the wind's direction
	float phase = dot(o.xz, paint_wind) * 0.3 - paint_time * 1.5;
	crest = sin(phase) * 0.5 + 0.5;
	crest = crest * crest;
	float bend = (0.25 + 0.75 * crest) * 0.22 + sin(paint_time * 4.7 + tint * 40.0) * 0.025;
	bend *= tip * tip;
	vec3 w = vec3(paint_wind.x * bend, -bend * 0.35, paint_wind.y * bend);
	// tufts shrink away into the distance instead of popping
	float d = length(o - CAMERA_POSITION_WORLD);
	float keep = 1.0 - smoothstep(view_range * 0.7, view_range, d);
	VERTEX = VERTEX * keep + inverse(mat3(MODEL_MATRIX)) * w * keep;
}

void fragment() {
	vec3 col = mix(base_color.rgb, tip_color.rgb, tip);
	col *= 0.88 + tint * 0.24;
	// the passing gust catches the light, like a sweeping stroke
	col *= 1.0 + crest * 0.14 * tip;
	float l = dot(col, vec3(0.3, 0.59, 0.11));
	vec3 haze = mix(vec3(l), vec3(0.66, 0.72, 0.66) * (0.35 + l * 0.75), 0.4);
	col = mix(col, haze, paint_mist * 0.5);
	ALBEDO = col;
	// lit like the ground it grows from
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (!LIGHT_IS_DIRECTIONAL) {
		// lantern light: a warm pool that fades out within its reach
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * 0.8;
	} else {
		float lit = smoothstep(-0.02, 0.14, ndl) * smoothstep(0.3, 0.7, ATTENUATION);
		float level = max(lit, 0.5 * smoothstep(-0.45, -0.28, ndl));
		vec3 t = mix(shade_color.rgb, vec3(1.0), level);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * t * mix(0.3, 1.0, level);
	}
}
"""


func _ready() -> void:
	var sh := Shader.new()
	sh.code = GRASS_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("base_color", base_color)
	mat.set_shader_parameter("tip_color", tip_color)
	mat.set_shader_parameter("view_range", VIEW_RANGE)
	var tuft := _tuft_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cx := int(ceil(area.size.x / CHUNK))
	var cz := int(ceil(area.size.y / CHUNK))
	for ix in cx:
		for iz in cz:
			var chunk := Rect2(area.position.x + ix * CHUNK, area.position.y + iz * CHUNK, CHUNK, CHUNK)
			var near: Array = []
			for h in holes:
				if (h as Rect2).intersects(chunk):
					near.append(h)
			var xforms: Array[Transform3D] = []
			var n := int(CHUNK * CHUNK * DENSITY)
			for i in n:
				var p := Vector2(chunk.position.x + rng.randf() * CHUNK, chunk.position.y + rng.randf() * CHUNK)
				var bare := false
				for h in near:
					if (h as Rect2).has_point(p):
						bare = true
						break
				if bare:
					continue
				var s := rng.randf_range(0.7, 1.3)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.25), s))
				xforms.append(Transform3D(b, Vector3(p.x - chunk.get_center().x, 0.0, p.y - chunk.get_center().y)))
			if xforms.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tuft
			mm.instance_count = xforms.size()
			for i in xforms.size():
				mm.set_instance_transform(i, xforms[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = VIEW_RANGE + CHUNK * 0.75
			mmi.extra_cull_margin = 0.6
			add_child(mmi)
			mmi.position = Vector3(chunk.get_center().x, 0.0, chunk.get_center().y)


## Seven tapered blades fanned out from one root. UV.y runs 0 at the root to 1
## at the tip, for color and bending.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.05
		var root := out * rng.randf_range(0.0, 0.06)
		var h := rng.randf_range(0.25, 0.5)
		var tipp := root + out * rng.randf_range(0.06, 0.16) + Vector3(0, h, 0)
		for v in [[root - side, 0.0], [root + side, 0.0], [tipp, 1.0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, v[1]))
			st.add_vertex(v[0])
	return st.commit()
