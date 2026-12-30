extends Node3D
## The rocky field behind the kids' house, made of real voxel earth
## (Zylann's Voxel Tools, in addons/zylann.voxel). Unlike the heightmap version
## (earth_patch.gd), this earth can be carved in any direction: dig a crater,
## punch a hole into the side of the dirt mound, tunnel right through it.
##
## It's heavy earth, not water, same rules as earth_patch.gd. It never ripples
## or wobbles. A hit tears the ground open in one go: a bowl with square
## notches broken out of it, blocky slabs heaved up around the lip (capped, so
## repeated hits dig deeper instead of piling up hills), and the slabs around
## it hop once and land dead. Before the smack the ground rattles in little
## blocks. Broken ground is lit flat per face, like split rock. The scars stay.
##
## main.gd uses this when the add-on is present (V switches to the other earth
## to compare). All voxel classes are reached by name (ClassDB), never typed
## here, so the script still loads in a Godot without the add-on.
##
## Same calls as earth_patch.gd: contains, height_at, tremor, crater, raise,
## trench, thump.

const Toon = preload("res://scripts/toon.gd")
const EarthPatch = preload("res://scripts/earth_patch.gd")

# --- tuning: change these and press F5 to feel the difference ---------------
const VOXEL := 0.25            # metres per voxel (smaller = finer, slower)
const DEPTH := 4.0             # metres of earth below the surface
const HEADROOM := 5.0          # metres above the surface that can be filled (mounds)
const SLAB := 0.45             # metres: size of the slabs the ground breaks into
const GRAVITY := 30.0          # how hard hopping slabs fall back (more = heavier)
const RIM_CAP := 0.4           # highest a lip can pile above the untouched field
const NOTCHES := 3             # square bites broken out of each crater
const LIP_SLABS := 6           # slabs heaved up around each crater
const MOUND_AT := Vector3(-4.2, 0, -2.4)   # the dirt mound, relative to the field's centre
const MOUND_RADIUS := 2.0
const MOUND_HEIGHT := 1.6
const SOIL := Color(0.62, 0.38, 0.22)
const SOIL_TURNED := Color(0.4, 0.24, 0.14)
const SOIL_DEEP := Color(0.3, 0.18, 0.11)

## False = use the heightmap earth even when Voxel Tools is installed.
## main.gd flips it with V and reloads the level.
static var enabled := true

var size := Vector2(14.0, 10.0)

var _terrain        # VoxelTerrain (untyped on purpose)
var _vt             # VoxelTool
var _mode_add := 0
var _mode_remove := 1
var _mat: ShaderMaterial
var _scars: Image                   # r: freshly turned (dries back), g: broken (stays)
var _scar_tex: ImageTexture
var _scar_dirty := false
var _scar_fade_t := 0.0
var _jolts := PackedVector4Array()       # x, z, start time, kick
var _jolt_size := PackedVector4Array()   # inner radius, outer radius, seed, 0
var _jolt_i := 0
var _mound_done := false
var _wait_t := 0.0


## True when the Voxel Tools add-on is installed and loaded.
static func available() -> bool:
	return ClassDB.class_exists("VoxelTerrain") and ClassDB.class_exists("VoxelMesherTransvoxel")


func _ready() -> void:
	add_to_group("earth_patch")
	_mode_add = ClassDB.class_get_integer_constant("VoxelTool", "MODE_ADD")
	_mode_remove = ClassDB.class_get_integer_constant("VoxelTool", "MODE_REMOVE")

	_scars = Image.create_empty(int(size.x / VOXEL), int(size.y / VOXEL), false, Image.FORMAT_RG8)
	_scars.fill(Color.BLACK)
	_scar_tex = ImageTexture.create_from_image(_scars)
	_jolts.resize(8)
	_jolts.fill(Vector4(0, 0, -100.0, 0.0))
	_jolt_size.resize(8)
	_jolt_size.fill(Vector4(0, 1, 0, 0))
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
	under.material_override = Toon.earth(SOIL_DEEP)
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

## The small vibration before the smack: the ground under the knee rattles in
## little blocks, building until the foot comes down. Nothing flows.
func tremor(pos: Vector3, radius: float, time: float, strength: float = 1.0) -> void:
	_mat.set_shader_parameter("tremor", Vector4(pos.x, pos.z, radius, strength))
	_mat.set_shader_parameter("tremor_time", Vector2(_now(), maxf(time, 0.01)))


## Tear the earth open: a jagged bowl, slabs heaved up around the lip, the
## ground around it jolts, and clods fly. On the side of the mound (pass the
## hit normal) it punches a hole inward, so throw after throw digs a tunnel.
func crater(pos: Vector3, radius: float, depth: float, chunks: int = 6, normal := Vector3.UP) -> void:
	if not _ready_to_edit():
		return
	normal = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	# A sphere that cuts a bowl exactly `radius` wide and `depth` deep
	var r := (radius * radius + depth * depth) / (2.0 * depth)
	_vt.mode = _mode_remove
	_vt.do_sphere(_terrain.to_local(pos + normal * (r - depth)), r / VOXEL)
	if normal.y > 0.7:
		# Square bites broken out of the bowl's edge, so it reads as split rock
		for i in NOTCHES:
			var a := randf() * TAU
			var p := pos + Vector3(cos(a), 0, sin(a)) * radius * randf_range(0.5, 0.9)
			var w := VOXEL * randf_range(0.8, 1.6)
			_box(p, Vector2(w, w * randf_range(0.7, 1.4)), pos.y - depth * randf_range(0.4, 0.8), pos.y + 0.3, _mode_remove)
		# Broken slabs heaved up around the lip. Capped: a lip already at
		# RIM_CAP gets no more, so hitting one spot digs deeper, not taller.
		var cap := global_position.y + RIM_CAP
		var a0 := randf() * TAU
		for i in LIP_SLABS:
			var a := a0 + TAU * i / LIP_SLABS + randf_range(-0.3, 0.3)
			var p := pos + Vector3(cos(a), 0, sin(a)) * radius * randf_range(1.0, 1.25)
			var top := height_at(p)
			var h := minf(depth * randf_range(0.35, 0.8), cap - top)
			if h < VOXEL * 0.4:
				continue
			var w := VOXEL * randf_range(1.0, 1.8)
			_box(p, Vector2(w, w * randf_range(0.6, 1.3)), top - VOXEL, top + h, _mode_add)
	_scar(pos, radius * 1.4, 1.0, 1.0)
	_jolt(pos, radius * 1.2, radius * 2.4, clampf(depth * 4.5, 0.4, 1.6))
	EarthPatch.fling_clods(get_parent(), pos, pos.y, chunks, 5.0 + depth * 6.0)


## Push the earth up: a broken outcrop of stacked slabs, not a smooth dome.
func raise(pos: Vector3, radius: float, height: float) -> void:
	if not _ready_to_edit():
		return
	var top := height_at(pos)
	_box(pos, Vector2(radius, radius) * 0.7, top - VOXEL, top + height, _mode_add)
	for i in 4:
		var a := TAU * i / 4.0 + randf_range(-0.4, 0.4)
		var p := pos + Vector3(cos(a), 0, sin(a)) * radius * 0.6
		_box(p, Vector2(radius, radius) * randf_range(0.35, 0.5), top - VOXEL, top + height * randf_range(0.3, 0.75), _mode_add)
	_scar(pos, radius * 1.2, 0.6, 1.0)
	_jolt(pos, radius, radius * 2.0, clampf(height * 3.0, 0.3, 1.2))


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


## A heavy footfall or a landing: the slabs underfoot jump and land, and the
## ground there cracks a little.
func thump(pos: Vector3, strength: float = 1.0) -> void:
	_jolt(pos, 0.3, 1.0, 0.35 * strength)
	_scar(pos, 0.5, 0.2 * strength, 0.5 * strength)


# --- internals -------------------------------------------------------------------

func _ready_to_edit() -> bool:
	return _vt != null and _mound_done


## A voxel box around a world point: half-size `half` on the ground, from
## world height y0 to y1.
func _box(center: Vector3, half: Vector2, y0: float, y1: float, mode: int) -> void:
	var a: Vector3 = _terrain.to_local(Vector3(center.x - half.x, y0, center.z - half.y))
	var b: Vector3 = _terrain.to_local(Vector3(center.x + half.x, y1, center.z + half.y))
	var lo := Vector3i(roundi(minf(a.x, b.x)), roundi(minf(a.y, b.y)), roundi(minf(a.z, b.z)))
	var hi := Vector3i(roundi(maxf(a.x, b.x)), roundi(maxf(a.y, b.y)), roundi(maxf(a.z, b.z)))
	hi = hi.max(lo + Vector3i.ONE)
	_vt.mode = mode
	_vt.do_box(lo, hi)


## The ground around a hit jumps once and lands hard, slab by slab (shader).
func _jolt(pos: Vector3, inner: float, outer: float, kick: float) -> void:
	_jolts[_jolt_i] = Vector4(pos.x, pos.z, _now(), kick)
	_jolt_size[_jolt_i] = Vector4(inner, outer, float(randi() % 997), 0.0)
	_jolt_i = (_jolt_i + 1) % _jolts.size()
	_mat.set_shader_parameter("jolts", _jolts)
	_mat.set_shader_parameter("jolt_size", _jolt_size)


## Marks soil as freshly turned (darker, dries back) and broken (faceted, stays).
func _scar(pos: Vector3, radius: float, turned: float, broken: float) -> void:
	var l := to_local(pos)
	var cx := (l.x + size.x * 0.5) / VOXEL
	var cz := (l.z + size.y * 0.5) / VOXEL
	var rr := radius / VOXEL
	for z in range(maxi(0, int(cz - rr)), mini(_scars.get_height(), int(cz + rr) + 1)):
		for x in range(maxi(0, int(cx - rr)), mini(_scars.get_width(), int(cx + rr) + 1)):
			var d := Vector2(x - cx, z - cz).length() / rr
			if d < 1.0:
				var old := _scars.get_pixel(x, z)
				var k := 1.0 - d * d
				_scars.set_pixel(x, z, Color(maxf(old.r, turned * k), maxf(old.g, minf(1.0, broken * k * 2.0)), 0.0))
	_scar_dirty = true


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(delta: float) -> void:
	_mat.set_shader_parameter("now", _now())
	# Build the dirt mound once the earth around it has loaded
	if not _mound_done and _vt != null:
		_wait_t += delta
		var box := AABB(_terrain.to_local(to_global(Vector3(-size.x, -DEPTH, -size.y) * 0.5)), Vector3(size.x, DEPTH + 1.0, size.y) / VOXEL)
		var editable: bool = _vt.is_area_editable(box) if _vt.has_method("is_area_editable") else _wait_t > 1.0
		if editable or _wait_t > 4.0:
			_mound_done = true
			var m := to_global(MOUND_AT)
			var r := (MOUND_RADIUS * MOUND_RADIUS + MOUND_HEIGHT * MOUND_HEIGHT) / (2.0 * MOUND_HEIGHT)
			_vt.mode = _mode_add
			_vt.do_sphere(_terrain.to_local(m + Vector3(0, MOUND_HEIGHT - r, 0)), r / VOXEL)
	# Freshly turned earth slowly dries back to the field's color. Cracks stay.
	_scar_fade_t += delta
	if _scar_fade_t > 1.0:
		_scar_fade_t = 0.0
		var data := _scars.get_data()
		var any := false
		for i in range(0, data.size(), 2):
			if data[i] > 0:
				data[i] = maxi(0, data[i] - 5)
				any = true
		if any:
			_scars.set_data(_scars.get_width(), _scars.get_height(), false, Image.FORMAT_RG8, data)
			_scar_dirty = true
	if _scar_dirty:
		_scar_dirty = false
		_scar_tex.update(_scars)


## The game's painted shader (toon.gd, earth brush), with three additions:
## soil color worked out per pixel (turned earth darker, deep earth darkest),
## broken ground lit flat per face, and the jolt and tremor done as a
## slab-by-slab offset on the open ground, so the voxels never re-mesh for them.
func _make_material() -> ShaderMaterial:
	var code := Toon.paint_code()
	code = code.replace("varying float stroke_v;\n", "varying float stroke_v;\n" + SHADER_UNIFORMS)
	code = code.replace("\tworld_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n", SHADER_VERTEX + "\tworld_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n")
	code = code.replace("\tvec3 col = albedo.rgb;\n", SHADER_FRAGMENT)
	var sh := Shader.new()
	sh.code = code
	var m := Toon.earth(SOIL).duplicate() as ShaderMaterial
	m.shader = sh
	m.set_shader_parameter("soil_turned", SOIL_TURNED)
	m.set_shader_parameter("soil_deep", SOIL_DEEP)
	m.set_shader_parameter("scars", _scar_tex)
	m.set_shader_parameter("field_min", Vector2(global_position.x - size.x * 0.5, global_position.z - size.y * 0.5))
	m.set_shader_parameter("field_size", size)
	m.set_shader_parameter("ground_y", global_position.y)
	m.set_shader_parameter("inv_scale", 1.0 / VOXEL)
	m.set_shader_parameter("slab", SLAB)
	m.set_shader_parameter("gravity", GRAVITY)
	m.set_shader_parameter("jolts", _jolts)
	m.set_shader_parameter("jolt_size", _jolt_size)
	m.set_shader_parameter("tremor", Vector4.ZERO)
	m.set_shader_parameter("tremor_time", Vector2(-100.0, 0.01))
	return m


const SHADER_UNIFORMS := """
uniform vec4 soil_turned : source_color;
uniform vec4 soil_deep : source_color;
uniform sampler2D scars : filter_linear, repeat_disable;   // r turned, g broken
uniform vec2 field_min;
uniform vec2 field_size;
uniform float ground_y;
uniform float inv_scale = 4.0;
uniform float now;
uniform float slab = 0.45;
uniform float gravity = 30.0;
uniform vec4 jolts[8];       // x, z, start time, kick
uniform vec4 jolt_size[8];   // inner, outer, seed, 0
uniform vec4 tremor;         // x, z, radius, strength
uniform vec2 tremor_time;    // start, length
"""

const SHADER_VERTEX := """
	{
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		// Only the open ground moves, not tunnel roofs, walls or the mound top
		float open = clamp(1.0 - abs(wp.y - ground_y) / 0.8, 0.0, 1.0) * smoothstep(0.3, 0.6, wn.y);
		if (open > 0.0) {
			vec2 cell = floor(wp.xz / slab);
			float d = 0.0;
			for (int i = 0; i < 8; i++) {
				vec4 j = jolts[i];
				float t = now - j.z;
				if (j.w > 0.0 && t >= 0.0 && t < 0.4) {
					vec4 s = jolt_size[i];
					float f = 1.0 - clamp((distance(wp.xz, j.xy) - s.x) / max(s.y - s.x, 0.01), 0.0, 1.0);
					// each slab is thrown once and falls back; it lands, no bounce
					float v0 = j.w * f * (0.4 + 0.9 * hash12(cell + s.z));
					d += max(0.0, v0 * t - 0.5 * gravity * t * t);
				}
			}
			float tt = now - tremor_time.x;
			if (tremor.w > 0.0 && tt >= 0.0 && tt < tremor_time.y) {
				float k = max(0.0, 1.0 - distance(wp.xz, tremor.xy) / tremor.z);
				float build = clamp(tt / tremor_time.y, 0.2, 1.0);
				float beat = floor(now * 30.0);
				d += (hash12(cell * 1.37 + beat) - 0.5) * 2.0 * 0.022 * tremor.w * build * k;
			}
			VERTEX.y += d * open * inv_scale;
		}
	}
"""

const SHADER_FRAGMENT := """
	vec2 sc = texture(scars, (world_pos.xz - field_min) / field_size).rg;
	float below = ground_y - world_pos.y;
	vec3 col = mix(albedo.rgb, soil_turned.rgb, sc.r);
	col = mix(col, soil_deep.rgb, clamp((below - 0.05) / 0.6, 0.0, 1.0));
	// Broken ground is lit flat per face, so it reads as split rock
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(facet, NORMAL) < 0.0) { facet = -facet; }
	NORMAL = normalize(mix(NORMAL, facet, max(sc.g, step(0.1, below))));
"""
