extends Node3D
## The rocky field behind the kids' house, made of real voxel earth
## (Zylann's Voxel Tools). Unlike the spring-sheet version (earth_patch.gd),
## this earth can be carved in any direction: dig a crater, punch a hole into
## the side of the dirt mound, tunnel right through it.
##
## Needs the Voxel Tools add-on (see README). Without it, main.gd quietly uses
## earth_patch.gd instead, so the game always opens.
##
## All the voxel classes are reached by name at runtime (ClassDB), never typed
## in this file, so the script still loads in a Godot that doesn't have them.
##
## Same calls as earth_patch.gd: contains, height_at, tremor, crater, raise,
## trench, thump.

const Toon = preload("res://scripts/toon.gd")
const EarthPatch = preload("res://scripts/earth_patch.gd")

# --- tuning: change these and press F5 to feel the difference ---------------
const VOXEL := 0.25            # metres per voxel. 1.0 if the add-on misbehaves with scaling
const DEPTH := 4.0             # metres of earth below the surface
const HEADROOM := 5.0          # metres above the surface that can be filled (mounds)
const RIPPLE_SPEED := 6.0      # metres per second (shader)
const MOUND_AT := Vector3(-4.2, 0, -2.4)   # the dirt mound, relative to the field's centre
const MOUND_RADIUS := 2.0
const MOUND_HEIGHT := 1.6
const SOIL := Color(0.62, 0.38, 0.22)
const SOIL_TURNED := Color(0.4, 0.24, 0.14)
const SOIL_DEEP := Color(0.3, 0.18, 0.11)

var size := Vector2(14.0, 10.0)

var _terrain        # VoxelTerrain (untyped on purpose)
var _vt             # VoxelTool
var _mode_add := 0
var _mode_remove := 1
var _mat: ShaderMaterial
var _scars: Image
var _scar_tex: ImageTexture
var _scar_dirty := false
var _scar_fade_t := 0.0
var _ripples := PackedVector4Array()
var _ripple_i := 0
var _tremor_left := 0.0
var _mound_done := false
var _wait_t := 0.0


## True when the Voxel Tools add-on is installed and loaded.
static func available() -> bool:
	return ClassDB.class_exists("VoxelTerrain") and ClassDB.class_exists("VoxelMesherTransvoxel")


func _ready() -> void:
	add_to_group("earth_patch")
	_mode_add = ClassDB.class_get_integer_constant("VoxelTool", "MODE_ADD")
	_mode_remove = ClassDB.class_get_integer_constant("VoxelTool", "MODE_REMOVE")

	_scars = Image.create_empty(int(size.x / VOXEL), int(size.y / VOXEL), false, Image.FORMAT_R8)
	_scars.fill(Color.BLACK)
	_scar_tex = ImageTexture.create_from_image(_scars)
	_ripples.resize(8)
	_ripples.fill(Vector4(0, 0, -100.0, 0.0))
	_mat = _make_material()

	var gen = ClassDB.instantiate("VoxelGeneratorFlat")
	gen.height = 0.0
	var mesher = ClassDB.instantiate("VoxelMesherTransvoxel")
	_terrain = ClassDB.instantiate("VoxelTerrain")
	_terrain.generator = gen
	_terrain.mesher = mesher
	_terrain.material_override = _mat
	_terrain.generate_collisions = true
	_terrain.collision_layer = 1
	_terrain.collision_mask = 0
	_terrain.max_view_distance = 256
	# Only this field is earth: everything else stays the normal village ground.
	var vs := Vector3(size.x, DEPTH + HEADROOM, size.y) / VOXEL
	_terrain.bounds = AABB(Vector3(-vs.x * 0.5, -DEPTH / VOXEL, -vs.z * 0.5), vs)
	_terrain.scale = Vector3.ONE * VOXEL
	add_child(_terrain)

	# The terrain only builds (and only makes collision) near a viewer.
	var viewer = ClassDB.instantiate("VoxelViewer")
	viewer.view_distance = 256
	viewer.requires_collisions = true
	viewer.requires_visuals = true
	add_child(viewer)

	_vt = _terrain.get_voxel_tool()
	_vt.channel = ClassDB.class_get_integer_constant("VoxelBuffer", "CHANNEL_SDF")

	# Dark earth under the field, in case anything digs to the bottom
	var under := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, 0.2, size.y)
	under.mesh = bm
	under.material_override = Toon.mat(SOIL_DEEP, false)
	under.position = Vector3(0, -DEPTH - 0.1, 0)
	add_child(under)
	print("Forgotten Hero: the field is voxel earth (Voxel Tools found).")


# --- finding the field -----------------------------------------------------------

func contains(pos: Vector3) -> bool:
	var l := to_local(pos)
	return absf(l.x) < size.x * 0.5 and absf(l.z) < size.y * 0.5 and l.y > -DEPTH and l.y < HEADROOM


## World height of the ground under a point (top surface, by raycast).
func height_at(pos: Vector3) -> float:
	var from := Vector3(pos.x, global_position.y + HEADROOM, pos.z)
	var to := Vector3(pos.x, global_position.y - DEPTH, pos.z)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else global_position.y


# --- bending the earth ------------------------------------------------------------

## The small vibration before the smack: the ground under your foot trembles.
func tremor(pos: Vector3, radius: float, time: float, strength: float = 1.0) -> void:
	_tremor_left = time
	_mat.set_shader_parameter("tremor", Vector4(pos.x, pos.z, radius, strength))


## Tear out a bowl of earth. On flat ground it leaves a crater with a lip; on
## the side of the mound (pass the hit normal) it punches a hole inward, so
## throw after throw digs a tunnel.
func crater(pos: Vector3, radius: float, depth: float, chunks: int = 6, normal := Vector3.UP) -> void:
	if not _ready_to_edit():
		return
	normal = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	# A sphere that cuts a bowl exactly `radius` wide and `depth` deep
	var r := (radius * radius + depth * depth) / (2.0 * depth)
	var center := pos + normal * (r - depth)
	_sphere(center, r, _mode_remove)
	if normal.y > 0.7:
		# The thrown-up lip around the hole
		for i in 7:
			var a := TAU * i / 7.0 + randf_range(-0.2, 0.2)
			var p := pos + Vector3(cos(a), 0, sin(a)) * radius * 1.05
			_sphere(p + Vector3(0, -0.06, 0), radius * 0.28, _mode_add)
	_scar(pos, radius * 1.3, 1.0)
	_ripple(pos, depth * 0.9)
	EarthPatch.fling_clods(get_parent(), pos, pos.y, chunks, 5.0 + depth * 6.0)


## Push earth up: a mound or a low ridge.
func raise(pos: Vector3, radius: float, height: float) -> void:
	if not _ready_to_edit():
		return
	var r := (radius * radius + height * height) / (2.0 * height)
	_sphere(pos + Vector3(0, height - r, 0), r, _mode_add)
	_scar(pos, radius, 0.6)
	_ripple(pos, height * 0.5)


## A crack that runs out along the ground away from you, a bite at a time.
func trench(from: Vector3, dir: Vector3, length: float, width: float, depth: float) -> void:
	dir.y = 0.0
	dir = dir.normalized()
	var steps := int(ceil(length / (width * 0.6)))
	for s in steps:
		var t := float(s) / maxf(steps - 1, 1)
		var p := from + dir * length * t
		var d := depth * (1.0 - t * 0.6)
		get_tree().create_timer(s * 0.035).timeout.connect(func() -> void:
			if not is_inside_tree():
				return
			var g := Vector3(p.x, height_at(p), p.z)
			crater(g, width * (1.0 - t * 0.3), d, 2 if s % 2 == 0 else 0)
			Feel.dust(get_parent(), g + Vector3(0, 0.05, 0), SOIL.lerp(Color(0.8, 0.7, 0.55), 0.4), 6)
		)


## A heavy footfall: a ripple and a faint dent.
func thump(pos: Vector3, strength: float = 1.0) -> void:
	_ripple(pos, 0.12 * strength)
	_scar(pos, 0.5, 0.3 * strength)


# --- internals -------------------------------------------------------------------

func _ready_to_edit() -> bool:
	return _vt != null and _mound_done


func _sphere(world_center: Vector3, radius: float, mode: int) -> void:
	_vt.mode = mode
	_vt.do_sphere(_terrain.to_local(world_center), radius / VOXEL)


func _ripple(pos: Vector3, power: float) -> void:
	_ripples[_ripple_i] = Vector4(pos.x, pos.z, _now(), power)
	_ripple_i = (_ripple_i + 1) % _ripples.size()
	_mat.set_shader_parameter("ripples", _ripples)


func _scar(pos: Vector3, radius: float, amount: float) -> void:
	var l := to_local(pos)
	var cx := (l.x + size.x * 0.5) / VOXEL
	var cz := (l.z + size.y * 0.5) / VOXEL
	var rr := radius / VOXEL
	for z in range(maxi(0, int(cz - rr)), mini(_scars.get_height(), int(cz + rr) + 1)):
		for x in range(maxi(0, int(cx - rr)), mini(_scars.get_width(), int(cx + rr) + 1)):
			var d := Vector2(x - cx, z - cz).length() / rr
			if d < 1.0:
				var v := maxf(_scars.get_pixel(x, z).r, amount * (1.0 - d * d))
				_scars.set_pixel(x, z, Color(v, v, v))
	_scar_dirty = true


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(delta: float) -> void:
	_mat.set_shader_parameter("now", _now())
	if _tremor_left > 0.0:
		_tremor_left -= delta
		if _tremor_left <= 0.0:
			_mat.set_shader_parameter("tremor", Vector4.ZERO)
	# Build the dirt mound once the earth around it has loaded
	if not _mound_done and _vt != null:
		_wait_t += delta
		var box := AABB(_terrain.to_local(to_global(Vector3(-size.x, -DEPTH, -size.y) * 0.5)), Vector3(size.x, DEPTH + 1.0, size.y) / VOXEL)
		var editable: bool = _vt.is_area_editable(box) if _vt.has_method("is_area_editable") else _wait_t > 1.0
		if editable or _wait_t > 4.0:
			_mound_done = true
			var m := to_global(MOUND_AT)
			var r := (MOUND_RADIUS * MOUND_RADIUS + MOUND_HEIGHT * MOUND_HEIGHT) / (2.0 * MOUND_HEIGHT)
			_sphere(m + Vector3(0, MOUND_HEIGHT - r, 0), r, _mode_add)
	# Freshly turned earth slowly dries back to the field's color
	_scar_fade_t += delta
	if _scar_fade_t > 1.0:
		_scar_fade_t = 0.0
		var data := _scars.get_data()
		var any := false
		for i in data.size():
			if data[i] > 0:
				data[i] = maxi(0, data[i] - 5)
				any = true
		if any:
			_scars.set_data(_scars.get_width(), _scars.get_height(), false, Image.FORMAT_R8, data)
			_scar_dirty = true
	if _scar_dirty:
		_scar_dirty = false
		_scar_tex.update(_scars)


func _make_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("soil", SOIL)
	m.set_shader_parameter("soil_turned", SOIL_TURNED)
	m.set_shader_parameter("soil_deep", SOIL_DEEP)
	m.set_shader_parameter("scars", _scar_tex)
	m.set_shader_parameter("field_min", Vector2(global_position.x - size.x * 0.5, global_position.z - size.y * 0.5))
	m.set_shader_parameter("field_size", size)
	m.set_shader_parameter("ground_y", global_position.y)
	m.set_shader_parameter("inv_scale", 1.0 / VOXEL)
	m.set_shader_parameter("ripple_speed", RIPPLE_SPEED)
	m.set_shader_parameter("ripples", _ripples)
	m.set_shader_parameter("tremor", Vector4.ZERO)
	return m


## The game's painted cel look (toon.gd), with the soil color worked out per
## pixel (turned earth darker, deep earth darkest), and the ripples and the
## tremor done as a wobble on the surface, so the voxels never re-mesh for them.
const SHADER := """
shader_type spatial;
render_mode cull_back, specular_disabled;

uniform vec4 soil : source_color;
uniform vec4 soil_turned : source_color;
uniform vec4 soil_deep : source_color;
uniform vec4 shade_color : source_color = vec4(0.36, 0.28, 0.6, 1.0);
uniform float rim_amount = 0.2;
uniform float paint = 0.08;
uniform sampler2D scars : filter_linear, repeat_disable;
uniform vec2 field_min;
uniform vec2 field_size;
uniform float ground_y;
uniform float inv_scale = 4.0;
uniform float ripple_speed = 6.0;
uniform vec4 ripples[8];   // x, z, start time, power
uniform float now;
uniform vec4 tremor;       // x, z, radius, strength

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
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 r = ripples[i];
		float t = now - r.z;
		if (r.w > 0.0 && t >= 0.0 && t < 2.5) {
			float dist = distance(wp.xz, r.xy);
			float front = t * ripple_speed;
			d += r.w * sin((dist - front) * 4.0) * exp(-((dist - front) / 0.8) * ((dist - front) / 0.8)) * exp(-t * 2.5);
		}
	}
	if (tremor.w > 0.0) {
		float k = max(0.0, 1.0 - distance(wp.xz, tremor.xy) / tremor.z);
		d += tremor.w * k * (noise(vec3(wp.xz * 6.0, TIME * 40.0)) - 0.5) * 0.08;
	}
	// Only the open ground wobbles, not tunnel roofs or the top of the mound
	d *= clamp(1.0 - abs(wp.y - ground_y) / 0.8, 0.0, 1.0);
	VERTEX.y += d * inv_scale;
	world_pos = wp + vec3(0.0, d, 0.0);
}

void fragment() {
	float scar = texture(scars, (world_pos.xz - field_min) / field_size).r;
	vec3 base = mix(soil.rgb, soil_turned.rgb, scar);
	base = mix(base, soil_deep.rgb, clamp((ground_y - world_pos.y) / 0.8, 0.0, 1.0));
	float n = noise(world_pos * 1.6) * 0.6 + noise(world_pos * 5.1) * 0.4;
	vec3 col = base * (1.0 + (n - 0.5) * 2.0 * paint);
	ALBEDO = col;
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	rim = smoothstep(0.66, 0.72, rim) * rim_amount;
	EMISSION = col * rim * vec3(1.0, 0.86, 0.66);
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
