extends StaticBody3D
## One patch of ground that really moves: the rocky field behind the kids' house.
##
## The ground here is a soft sheet of points on springs. Every point wants to
## sit at its "rest" height, and pulls on its neighbours, so a hit sends a
## ripple out through the dirt before it settles. Bending changes the rest
## shape itself: a stomp leaves a real crater, a hammer fist cracks a trench
## that runs away from you, and a landed stone leaves a dent. The scars stay.
## The earth remembers what you did to it.
##
## No plugins: plain Godot. Collision follows the shape, so you can stand in
## the crater you just tore open.

const Toon = preload("res://scripts/toon.gd")

# --- tuning: change these and press F5 to feel the difference ---------------
const CELL := 0.25            # metres between points (smaller = smoother, slower)
const COL_CELL := 0.5         # metres between collision points
const STIFF := 140.0          # how hard each point springs back to its shape
const SPREAD := 380.0         # how hard neighbours pull each other (ripple speed)
const DAMP := 7.0             # how fast the wobble dies away
const MIN_H := -0.85          # deepest a crater can go
const MAX_H := 1.2            # highest the earth can be pushed up
const EDGE := 1.0             # metres at the border that stay pinned to the grass
const FURROW := 0.06          # height of the tilled rows
const SETTLE_TIME := 2.5      # seconds the sheet keeps simulating after a hit
const SOIL := Color(0.62, 0.38, 0.22)
const SOIL_TURNED := Color(0.4, 0.24, 0.14)   # freshly torn-up earth
const SOIL_DEEP := Color(0.3, 0.18, 0.11)
const CHUNK_COLOR := Color(0.5, 0.36, 0.24)

var size := Vector2(14.0, 10.0)

var _nx := 0
var _nz := 0
var _rest := PackedFloat32Array()    # the shape it settles to
var _h := PackedFloat32Array()       # where each point is now
var _v := PackedFloat32Array()       # how fast it's moving
var _turned := PackedFloat32Array()  # 0..1, how freshly torn the soil is
var _mask := PackedFloat32Array()    # 0 at the pinned border, 1 inside
var _active := 0.0
var _tremors: Array = []             # [local_pos, radius, time_left, strength]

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
	_rest.resize(n)
	_h.resize(n)
	_v.resize(n)
	_turned.resize(n)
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
			_rest[i] = FURROW * pow(row, 3.0) * m
			_h[i] = _rest[i]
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
	sh.code = Toon.paint_code().replace("vec3 col = albedo.rgb", "vec3 col = pow(COLOR.rgb, vec3(2.2))")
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

## The small vibration before the smack: the ground under your foot trembles.
func tremor(pos: Vector3, radius: float, time: float, strength: float = 1.0) -> void:
	_tremors.append([to_local(pos), radius, time, strength])
	_wake(time + 0.5)


## Punch the earth down: a bowl with a thrown-up rim, a ripple, flying clods.
func crater(pos: Vector3, radius: float, depth: float, chunks: int = 6, _normal := Vector3.UP) -> void:
	var c := to_local(pos)
	_edit(c, radius * 1.6, func(r: float, i: int) -> void:
		var t := r / radius
		var bowl := -depth * maxf(0.0, 1.0 - t * t)
		var rim := depth * 0.45 * exp(-pow((t - 1.1) / 0.25, 2.0))
		_rest[i] = clampf(_rest[i] + (bowl + rim) * _mask[i], MIN_H, MAX_H)
		_v[i] -= depth * 9.0 * maxf(0.0, 1.0 - t) * _mask[i]
		if t < 1.25:
			_turned[i] = maxf(_turned[i], 1.0 - maxf(0.0, t - 0.8) * 2.0)
	)
	_ripple(c, radius, depth * 6.0)
	_fling(pos, chunks, 5.0 + depth * 6.0)


## Push the earth up: a mound or a low ridge.
func raise(pos: Vector3, radius: float, height: float) -> void:
	var c := to_local(pos)
	_edit(c, radius, func(r: float, i: int) -> void:
		var t := r / radius
		var bump := height * (0.5 + 0.5 * cos(PI * minf(t, 1.0)))
		_rest[i] = clampf(_rest[i] + bump * _mask[i], MIN_H, MAX_H)
		_v[i] += height * 8.0 * (1.0 - t) * _mask[i]
		_turned[i] = maxf(_turned[i], 0.6 * (1.0 - t))
	)
	_ripple(c, radius, height * 4.0)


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


## A heavy footfall or a landing: a shove and a ripple, a shallow dent.
func thump(pos: Vector3, strength: float = 1.0) -> void:
	var c := to_local(pos)
	_edit(c, 0.7, func(r: float, i: int) -> void:
		var t := r / 0.7
		_rest[i] = clampf(_rest[i] - 0.03 * strength * (1.0 - t) * _mask[i], MIN_H, MAX_H)
		_v[i] -= 1.2 * strength * (1.0 - t) * _mask[i]
	)
	_ripple(c, 0.5, 0.8 * strength)


# --- internals ------------------------------------------------------------------

func _edit(c: Vector3, radius: float, fn: Callable) -> void:
	var half := Vector2(size.x * 0.5, size.y * 0.5)
	var x0 := maxi(0, int(floor((c.x - radius + half.x) / CELL)))
	var x1 := mini(_nx - 1, int(ceil((c.x + radius + half.x) / CELL)))
	var z0 := maxi(0, int(floor((c.z - radius + half.y) / CELL)))
	var z1 := mini(_nz - 1, int(ceil((c.z + radius + half.y) / CELL)))
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var r := Vector2(x * CELL - half.x - c.x, z * CELL - half.y - c.z).length()
			if r <= radius:
				fn.call(r, z * _nx + x)
	_wake(SETTLE_TIME)


## A ring kicked outward: this is what makes the hit travel through the ground.
func _ripple(c: Vector3, radius: float, power: float) -> void:
	var ring := radius + 0.6
	_edit(c, ring + 0.5, func(r: float, i: int) -> void:
		var k := exp(-pow((r - ring) / 0.35, 2.0))
		_v[i] += power * k * _mask[i]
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
	_shake_tremors(delta)
	_step(delta)
	_rebuild_mesh()
	_col_timer -= delta
	if _col_timer <= 0.0:
		_col_timer = 0.05
		_rebuild_collision()
	if _active <= 0.0:
		# Settle exactly onto the rest shape so nothing keeps creeping
		for i in _h.size():
			_h[i] = _rest[i]
			_v[i] = 0.0
		_rebuild_mesh()
		_rebuild_collision()


func _shake_tremors(delta: float) -> void:
	for tr in _tremors:
		tr[2] -= delta
		var c: Vector3 = tr[0]
		var rad: float = tr[1]
		var s: float = tr[3]
		_edit(c, rad, func(r: float, i: int) -> void:
			_v[i] += randf_range(-1.0, 1.0) * 0.9 * s * (1.0 - r / rad) * _mask[i]
		)
	_tremors = _tremors.filter(func(tr: Array) -> bool: return tr[2] > 0.0)


func _step(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	var damp := exp(-DAMP * dt)
	var nx := _nx
	for z in range(1, _nz - 1):
		var row := z * nx
		for x in range(1, nx - 1):
			var i := row + x
			var h := _h[i]
			var lap := _h[i - 1] + _h[i + 1] + _h[i - nx] + _h[i + nx] - 4.0 * h
			var acc := STIFF * (_rest[i] - h) + SPREAD * lap
			var v := (_v[i] + acc * dt) * damp
			_v[i] = v * _mask[i]
			_h[i] = clampf(h + _v[i] * dt, MIN_H, MAX_H)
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
			var h := _h[i]
			verts[i] = Vector3(x * CELL - half.x, h, z * CELL - half.y)
			var hl := _h[i - 1] if x > 0 else h
			var hr := _h[i + 1] if x < _nx - 1 else h
			var hd := _h[i - _nx] if z > 0 else h
			var hu := _h[i + _nx] if z < _nz - 1 else h
			norms[i] = Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
			var c := SOIL.lerp(SOIL_TURNED, _turned[i])
			c = c.lerp(SOIL_DEEP, clampf(-h / 0.6, 0.0, 1.0))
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
