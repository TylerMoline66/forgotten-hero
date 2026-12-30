extends StaticBody3D
## One patch of ground that really moves: the rocky field behind the kids' house.
##
## This is heavy earth, not water. It never ripples, wobbles or springs back.
## When you bend it, it breaks: the ground snaps to its new shape in a tenth of
## a second and stops dead. A stomp tears a jagged bowl with broken slabs
## heaved up around the lip, a hammer fist cracks a trench that runs away from
## you, a landed stone leaves a dent. Broken ground is drawn with hard facets,
## like split rock. Before the smack, the ground under the knee rattles in
## small blocks (the tremor), and a hit makes the slabs around it hop and land.
## The scars stay. The earth remembers what you did to it.
##
## No plugins: plain Godot. Collision follows the shape, so you can stand in
## the crater you just tore open.

const Toon = preload("res://scripts/toon.gd")

# --- tuning: change these and press F5 to feel the difference ---------------
const CELL := 0.25            # metres between points (smaller = smoother, slower)
const COL_CELL := 0.5         # metres between collision points
const SNAP := 30.0            # how fast broken earth reaches its new shape (higher = harder snap)
const SLAB := 0.45            # metres: size of the slabs the ground breaks into
const GRAVITY := 30.0         # how hard hopping slabs fall back (more = heavier)
const RIM_CAP := 0.4          # highest a lip can pile above the untouched field
const MIN_H := -0.85          # deepest a crater can go
const MAX_H := 1.2            # highest the earth can be pushed up
const EDGE := 1.0             # metres at the border that stay pinned to the grass
const FURROW := 0.06          # height of the tilled rows
const SETTLE_TIME := 0.6      # seconds the ground keeps moving after a hit
const SOIL := Color(0.62, 0.38, 0.22)
const SOIL_TURNED := Color(0.4, 0.24, 0.14)   # freshly torn-up earth
const SOIL_DEEP := Color(0.3, 0.18, 0.11)
const CHUNK_COLOR := Color(0.5, 0.36, 0.24)

var size := Vector2(14.0, 10.0)

var _nx := 0
var _nz := 0
var _base := PackedFloat32Array()    # the untouched field
var _rest := PackedFloat32Array()    # the shape it has been broken into
var _h := PackedFloat32Array()       # where each point is now
var _hop := PackedFloat32Array()     # slabs thrown up by a hit, falling back
var _hop_v := PackedFloat32Array()
var _jit := PackedFloat32Array()     # the tremor's rattle (looks only)
var _turned := PackedFloat32Array()  # 0..1, how freshly torn the soil is
var _broken := PackedFloat32Array()  # 0..1, how cracked: broken ground is faceted
var _mask := PackedFloat32Array()    # 0 at the pinned border, 1 inside
var _active := 0.0
var _tremors: Array = []             # [local_pos, radius, time_left, strength, total_time]
var _tick := 0

var _mi: MeshInstance3D
var _mesh := ArrayMesh.new()
var _indices := PackedInt32Array()
var _shape := HeightMapShape3D.new()
var _col_nx := 0
var _col_nz := 0
var _col_timer := 0.0


func _ready() -> void:
	add_to_group("earth_patch")
	collision_layer = 1
	collision_mask = 0
	_nx = int(round(size.x / CELL)) + 1
	_nz = int(round(size.y / CELL)) + 1
	var n := _nx * _nz
	_base.resize(n)
	_rest.resize(n)
	_h.resize(n)
	_hop.resize(n)
	_hop_v.resize(n)
	_jit.resize(n)
	_turned.resize(n)
	_broken.resize(n)
	_mask.resize(n)
	for z in _nz:
		for x in _nx:
			var i := z * _nx + x
			var lx := x * CELL
			var lz := z * CELL
			var edge_d := minf(minf(lx, size.x - lx), minf(lz, size.y - lz))
			var m := clampf(edge_d / EDGE, 0.0, 1.0)
			m = m * m * (3.0 - 2.0 * m)
			_mask[i] = m
			# Tilled rows running east-west, a row every 2 m
			var row := 0.5 + 0.5 * cos(lz / 2.0 * TAU)
			_base[i] = FURROW * pow(row, 3.0) * m
			_rest[i] = _base[i]
			_h[i] = _base[i]
	# Triangles never change, only heights do
	for z in _nz - 1:
		for x in _nx - 1:
			var a := z * _nx + x
			var b := a + 1
			var c := a + _nx
			var d := c + 1
			_indices.append_array([a, b, c, b, d, c])

	_mi = MeshInstance3D.new()
	_mi.mesh = _mesh
	var mat := Toon.earth(SOIL).duplicate() as ShaderMaterial
	var sh := Shader.new()
	# Same painted cel look, but the color comes from each point (turned soil is darker)
	# Broken ground (COLOR.a) is lit flat per triangle, so it reads as split rock.
	sh.code = Toon.paint_code().replace("vec3 col = albedo.rgb", "vec3 col = pow(COLOR.rgb, vec3(2.2))").replace(
		"void fragment() {\n",
		"void fragment() {\n\tvec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));\n"
		+ "\tif (dot(facet, NORMAL) < 0.0) { facet = -facet; }\n"
		+ "\tNORMAL = normalize(mix(NORMAL, facet, COLOR.a));\n")
	mat.shader = sh
	mat.set_shader_parameter("rim_amount", 0.2)
	_mi.material_override = mat
	add_child(_mi)

	_col_nx = int(round(size.x / COL_CELL)) + 1
	_col_nz = int(round(size.y / COL_CELL)) + 1
	_shape.map_width = _col_nx
	_shape.map_depth = _col_nz
	var cs := CollisionShape3D.new()
	cs.shape = _shape
	# The heightmap is centred and 1 unit per point; scale it (evenly) to COL_CELL.
	cs.scale = Vector3.ONE * COL_CELL
	add_child(cs)

	# Dark soil under the patch, so a deep crater never shows the void
	var under := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, 0.2, size.y)
	under.mesh = bm
	under.material_override = Toon.earth(SOIL_DEEP)
	under.position = Vector3(0, MIN_H - 0.15, 0)
	add_child(under)

	_rebuild_mesh()
	_rebuild_collision()


# --- finding the patch --------------------------------------------------------

## The earth patch under a world position, or null.
static func at(tree: SceneTree, pos: Vector3) -> Node:
	for p in tree.get_nodes_in_group("earth_patch"):
		if p.call("contains", pos):
			return p
	return null


func contains(pos: Vector3) -> bool:
	var l := to_local(pos)
	return absf(l.x) < size.x * 0.5 and absf(l.z) < size.y * 0.5 and l.y > MIN_H - 1.0 and l.y < 3.0


## World height of the ground right now.
func height_at(pos: Vector3) -> float:
	var l := to_local(pos)
	var gx := clampf((l.x + size.x * 0.5) / CELL, 0.0, _nx - 1.001)
	var gz := clampf((l.z + size.y * 0.5) / CELL, 0.0, _nz - 1.001)
	var x0 := int(gx)
	var z0 := int(gz)
	var fx := gx - x0
	var fz := gz - z0
	var i := z0 * _nx + x0
	var top := lerpf(_h[i], _h[i + 1], fx)
	var bot := lerpf(_h[i + _nx], _h[i + _nx + 1], fx)
	return global_position.y + lerpf(top, bot, fz)


# --- bending the earth ---------------------------------------------------------

## The small vibration before the smack: the ground under the knee rattles in
## little blocks, building until the foot comes down. Nothing flows.
func tremor(pos: Vector3, radius: float, time: float, strength: float = 1.0) -> void:
	_tremors.append([to_local(pos), radius, time, strength, maxf(time, 0.01)])
	_wake(time + 0.05)


## Punch the earth down: a jagged bowl, broken slabs heaved up around the lip,
## the ground around it jolts, and clods fly.
func crater(pos: Vector3, radius: float, depth: float, chunks: int = 6, _normal := Vector3.UP) -> void:
	var c := to_local(pos)
	var seed_value := randi()
	_edit(c, radius * 1.6, func(r: float, i: int, lx: float, lz: float) -> void:
		var t := r / radius
		var a := _slab(lx, lz, seed_value)
		var b := _slab(lx, lz, seed_value + 1)
		var bowl := -depth * maxf(0.0, 1.0 - t * t) * (0.7 + 0.6 * a)
		var lip := depth * 0.5 * exp(-pow((t - 1.1) / 0.25, 2.0)) * (0.2 + 1.3 * b)
		_reshape(i, (bowl + lip) * _mask[i])
		if t < 1.35:
			_turned[i] = maxf(_turned[i], 1.0 - maxf(0.0, t - 0.8) * 2.0)
			_broken[i] = 1.0
	)
	_jolt(c, radius * 1.2, radius * 2.4, clampf(depth * 4.5, 0.4, 1.6), seed_value)
	_fling(pos, chunks, 5.0 + depth * 6.0)


## Push the earth up: a broken mound or a low ridge.
func raise(pos: Vector3, radius: float, height: float) -> void:
	var c := to_local(pos)
	var seed_value := randi()
	_edit(c, radius, func(r: float, i: int, lx: float, lz: float) -> void:
		var t := r / radius
		var bump := height * (0.5 + 0.5 * cos(PI * minf(t, 1.0))) * (0.75 + 0.5 * _slab(lx, lz, seed_value))
		_rest[i] = clampf(_rest[i] + bump * _mask[i], MIN_H, MAX_H)
		_turned[i] = maxf(_turned[i], 0.6 * (1.0 - t))
		_broken[i] = maxf(_broken[i], clampf(2.0 * (1.0 - t), 0.0, 1.0))
	)
	_jolt(c, radius, radius * 2.0, clampf(height * 3.0, 0.3, 1.2), seed_value)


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
			crater(p, width * (1.0 - t * 0.3), d, 2 if s % 2 == 0 else 0)
			Feel.dust(get_parent(), Vector3(p.x, height_at(p) + 0.05, p.z), SOIL.lerp(Color(0.8, 0.7, 0.55), 0.4), 6)
		)


## A heavy footfall or a landing: a shallow print pressed in, a small jolt.
func thump(pos: Vector3, strength: float = 1.0) -> void:
	var c := to_local(pos)
	_edit(c, 0.6, func(r: float, i: int, _lx: float, _lz: float) -> void:
		var t := r / 0.6
		_rest[i] = maxf(_rest[i] - 0.025 * strength * (1.0 - t) * _mask[i], MIN_H)
		_broken[i] = maxf(_broken[i], 0.5 * (1.0 - t))
	)
	_jolt(c, 0.3, 1.0, 0.35 * strength, randi())


# --- internals ------------------------------------------------------------------

## Calls fn(r, i, local_x, local_z) for every point within radius of c.
func _edit(c: Vector3, radius: float, fn: Callable) -> void:
	var half := Vector2(size.x * 0.5, size.y * 0.5)
	var x0 := maxi(0, int(floor((c.x - radius + half.x) / CELL)))
	var x1 := mini(_nx - 1, int(ceil((c.x + radius + half.x) / CELL)))
	var z0 := maxi(0, int(floor((c.z - radius + half.y) / CELL)))
	var z1 := mini(_nz - 1, int(ceil((c.z + radius + half.y) / CELL)))
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var lx := x * CELL - half.x
			var lz := z * CELL - half.y
			var r := Vector2(lx - c.x, lz - c.z).length()
			if r <= radius:
				fn.call(r, z * _nx + x, lx, lz)
	_wake(SETTLE_TIME)


## Moves a point's shape by dh, but lips can't pile up into hills when you hit
## the same spot again and again.
func _reshape(i: int, dh: float) -> void:
	var h := _rest[i] + dh
	if dh > 0.0:
		h = minf(h, maxf(_rest[i], _base[i] + RIM_CAP))
	_rest[i] = clampf(h, MIN_H, MAX_H)


## 0..1, the same for every point on one slab of ground.
func _slab(lx: float, lz: float, seed_value: int) -> float:
	var key := [int(floor(lx / SLAB)), int(floor(lz / SLAB)), seed_value]
	return float(absi(hash(key)) % 1009) / 1009.0


## The ground around a hit jumps once and lands hard, slab by slab.
## This replaces the old ripple: nothing travels, it all goes at once.
func _jolt(c: Vector3, inner: float, outer: float, kick: float, seed_value: int) -> void:
	_edit(c, outer, func(r: float, i: int, lx: float, lz: float) -> void:
		var f := 1.0 - clampf((r - inner) / maxf(outer - inner, 0.01), 0.0, 1.0)
		if f <= 0.0:
			return
		var k := kick * f * (0.4 + 0.9 * _slab(lx, lz, seed_value + 7)) * _mask[i]
		_hop_v[i] = maxf(_hop_v[i], k)
	)

## Real clods of earth thrown out by the hit. Jolt handles the tumbling.
func _fling(pos: Vector3, count: int, power: float) -> void:
	fling_clods(get_parent(), pos, height_at(pos), count, power)


## Shared with the voxel field.
static func fling_clods(parent: Node, pos: Vector3, ground_y: float, count: int, power: float) -> void:
	for n in count:
		var b := RigidBody3D.new()
		b.collision_layer = 16   # nobody walks into them; they only land on the world
		b.collision_mask = 1
		b.mass = 2.0
		var r := randf_range(0.08, 0.17)
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = r * 0.8
		cs.shape = sp
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = Toon.rock_mesh(r, randi() % 1000, Vector3(1.0, 0.7, 1.0))
		mi.material_override = Toon.earth(CHUNK_COLOR.darkened(randf_range(0.0, 0.3)), true, 0.012)
		b.add_child(mi)
		parent.add_child(b)
		var a := randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		b.global_position = Vector3(pos.x, ground_y + 0.15, pos.z) + out * randf_range(0.2, 0.6)
		b.linear_velocity = out * randf_range(1.5, 3.5) + Vector3.UP * randf_range(0.6, 1.0) * power
		b.angular_velocity = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
		# Lie there a moment, then sink back into the soil
		var tw := b.create_tween()
		tw.tween_interval(randf_range(2.0, 3.0))
		tw.tween_callback(func() -> void: b.freeze = true)
		tw.tween_property(mi, "scale", Vector3(1.2, 0.05, 1.2), 0.35)
		tw.tween_callback(b.queue_free)


func _wake(t: float) -> void:
	_active = maxf(_active, t)


func _physics_process(delta: float) -> void:
	if _active <= 0.0:
		return
	_active -= delta
	_tick += 1
	_shake_tremors(delta)
	_step(delta)
	_rebuild_mesh()
	_col_timer -= delta
	if _col_timer <= 0.0:
		_col_timer = 0.05
		_rebuild_collision()
	if _active <= 0.0:
		# Land exactly on the broken shape so nothing keeps creeping
		for i in _h.size():
			_h[i] = _rest[i]
			_hop[i] = 0.0
			_hop_v[i] = 0.0
			_jit[i] = 0.0
		_rebuild_mesh()
		_rebuild_collision()


## The rattle: each slab jumps to a new tiny offset a few times a second,
## growing as the knee rises. Blocks knocking together, not a wave.
func _shake_tremors(delta: float) -> void:
	_jit.fill(0.0)
	if _tremors.is_empty():
		return
	var beat := _tick / 2   # a new rattle every other physics frame
	for tr in _tremors:
		tr[2] -= delta
		var c: Vector3 = tr[0]
		var rad: float = tr[1]
		var s: float = tr[3]
		var build := clampf(1.0 - tr[2] / tr[4], 0.2, 1.0)
		_edit(c, rad, func(r: float, i: int, lx: float, lz: float) -> void:
			var amp := 0.022 * s * build * (1.0 - r / rad) * _mask[i]
			_jit[i] += (_slab(lx, lz, beat) - 0.5) * 2.0 * amp
			_broken[i] = maxf(_broken[i], 0.35 * (1.0 - r / rad))
		)
	_tremors = _tremors.filter(func(tr: Array) -> bool: return tr[2] > 0.0)


func _step(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	# Snap toward the new shape: fast at first, then it stops dead. No overshoot.
	var k := 1.0 - exp(-SNAP * dt)
	for i in _h.size():
		var h := _h[i]
		var target := _rest[i]
		if h != target:
			h += (target - h) * k
			if absf(target - h) < 0.002:
				h = target
			_h[i] = h
		# Hopping slabs fall back and land without a bounce
		if _hop_v[i] != 0.0 or _hop[i] > 0.0:
			var v := _hop_v[i] - GRAVITY * dt
			var o := _hop[i] + v * dt
			if o <= 0.0:
				o = 0.0
				v = 0.0
			_hop[i] = o
			_hop_v[i] = v
	# Freshly turned earth slowly dries back to the field's color
	for i in _turned.size():
		if _turned[i] > 0.0:
			_turned[i] = maxf(0.0, _turned[i] - dt * 0.02)


func _rebuild_mesh() -> void:
	var n := _nx * _nz
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n)
	norms.resize(n)
	cols.resize(n)
	var half := Vector2(size.x * 0.5, size.y * 0.5)
	for z in _nz:
		for x in _nx:
			var i := z * _nx + x
			var h := _h[i] + _hop[i] + _jit[i]
			verts[i] = Vector3(x * CELL - half.x, h, z * CELL - half.y)
			var hl := _h[i - 1] if x > 0 else h
			var hr := _h[i + 1] if x < _nx - 1 else h
			var hd := _h[i - _nx] if z > 0 else h
			var hu := _h[i + _nx] if z < _nz - 1 else h
			norms[i] = Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			var c := SOIL.lerp(SOIL_TURNED, _turned[i])
			c = c.lerp(SOIL_DEEP, clampf(-h / 0.6, 0.0, 1.0))
			c.a = _broken[i]
			cols[i] = c
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = _indices
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _rebuild_collision() -> void:
	var data := PackedFloat32Array()
	data.resize(_col_nx * _col_nz)
	var half := Vector2(size.x * 0.5, size.y * 0.5)
	var origin := global_position
	for z in _col_nz:
		for x in _col_nx:
			var w := origin + Vector3(x * COL_CELL - half.x, 0, z * COL_CELL - half.y)
			# Heights are in the shape's scaled units
			data[z * _col_nx + x] = (height_at(w) - origin.y) / COL_CELL
	_shape.map_data = data
