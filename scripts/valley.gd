extends Node3D
## The home valley: the first region, a walkable landscape around the village
## (Terrain3D). The village itself stays exactly as main.gd builds it, flat at
## height 0; this adds the land around it.
##
## Layout (a first walkable version, proposal; follows the approved valley
## art test in art-direction/living-valley-v3):
##   north   the valley climbs to a mountain wall and one tall peak. A track
##           follows the stream up to the pool it starts from.
##   west    past the stream and the old shrine hill, farm terraces climb the
##           hillside, each row edged with old boundary stones.
##   east    beyond the orchard, forested slopes and a sandstone butte.
##   south   the road leaves by the festival stage, passes a knoll with an
##           overlook (the tribute stone), and bends south-east to a gate.
##           Beyond it, on its hill, the city where the festival is held.
##
## The land is sculpted in terrain/valley (open scenes/valley_terrain.tscn
## and use Terrain3D's brushes). terrain/valley_layout.json holds the
## stream's course and landmark spots from the first build.
##
## Without the Terrain3D add-on, main.gd falls back to the flat village.

const Toon = preload("res://scripts/toon.gd")
const Brush = Toon.Brush

const LEAF := Color(0.3, 0.64, 0.28)
const PINE := Color(0.16, 0.42, 0.26)
const AUTUMN := [Color(0.95, 0.6, 0.16), Color(0.88, 0.72, 0.22)]
const WOOD := Color(0.52, 0.31, 0.17)
const WATER := Color(0.16, 0.66, 0.76)
const STONE := Color(0.72, 0.67, 0.6)
# Old stone, greyer than anything the village built (like the shrine)
const WORN := Color(0.6, 0.6, 0.66)
const ROOF_GREEN := Color(0.22, 0.56, 0.34)
const PLASTER := Color(0.95, 0.82, 0.62)
const CLOTH_RED := Color(0.92, 0.22, 0.2)

# Where the village sits (kept clear of trees and props)
const VILLAGE := Rect2(-66, -58, 114, 110)
# The walkable area; the mountains beyond it are scenery
const WALK := 360.0

var terrain: Node3D
var _layout := {}
var _trunks: StaticBody3D


static func available() -> bool:
	return ClassDB.class_exists("Terrain3D") and ResourceLoader.exists("res://scenes/valley_terrain.tscn")


func _ready() -> void:
	terrain = load("res://scenes/valley_terrain.tscn").instantiate()
	add_child(terrain)
	var f := FileAccess.open("res://terrain/valley_layout.json", FileAccess.READ)
	if f:
		_layout = JSON.parse_string(f.get_as_text())
	_trunks = StaticBody3D.new()
	_trunks.collision_layer = 1
	_trunks.collision_mask = 0
	add_child(_trunks)
	_stream()
	_forests()
	_terrace_stones()
	_overlook()
	_north_pool()
	_road_gate()
	_city()
	_bounds()
	print("Valley: Terrain3D found, the village sits in the home valley")


## Ground height at a spot (the terrain's own data, sculpted edits included).
func height_at(x: float, z: float) -> float:
	var h: float = terrain.get("data").call("get_height", Vector3(x, 0, z))
	return 0.0 if is_nan(h) else h


func normal_at(x: float, z: float) -> Vector3:
	var n: Vector3 = terrain.get("data").call("get_normal", Vector3(x, 0, z))
	return Vector3.UP if not n.is_finite() else n


# --- the stream beyond the village --------------------------------------------

## A ribbon of water down its bed, north and south of the village. main.gd
## draws the stream through the village (x = -34, z -48 to 44).
func _stream() -> void:
	var pts: Array = _layout.get("river", [])
	var north: Array[Vector3] = []
	var south: Array[Vector3] = []
	for p in pts:
		var v := Vector3(p[0], p[1], p[2])
		if v.z < 0.0:
			north.append(v)
		else:
			south.append(v)
	north.append(Vector3(-34, 0.03, -47.5))
	south.push_front(Vector3(-34, 0.03, 43.5))
	var mat := Toon.world(WATER, Brush.WATER).duplicate() as ShaderMaterial
	mat.set_shader_parameter("flow_dir", Vector2(0.0, 1.0))
	for line in [north, south]:
		if line.size() < 2:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = _ribbon(line, 5.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		# A few river stones along the banks
		for i in range(0, line.size(), 3):
			var c: Vector3 = line[i]
			for side: float in [-1.0, 1.0]:
				var x := c.x + side * randf_range(2.6, 3.6)
				var r := MeshInstance3D.new()
				r.mesh = Toon.rock_mesh(randf_range(0.3, 0.7), i * 5 + int(side), Vector3(1.3, 0.6, 1.0))
				r.material_override = Toon.earth(STONE.darkened(randf_range(0.0, 0.15)))
				add_child(r)
				r.position = Vector3(x, height_at(x, c.z) + 0.05, c.z + randf_range(-1.0, 1.0))


func _ribbon(line: Array[Vector3], width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var side := Vector3(-dir.z, 0, dir.x) * width * 0.5
		var a0 := a - side
		var a1 := a + side
		var b0 := b - side
		var b1 := b + side
		for v in [a0, b0, a1, a1, b0, b1]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()


# --- trees ------------------------------------------------------------------------

## Pine forest on the eastern and northern slopes, broadleaf trees (some
## turning gold) scattered over the meadows. One draw call per kind.
func _forests() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pines: Array[Transform3D] = []
	var broad := [[], [], []]  # green, autumn orange, autumn gold
	var tries := 0
	while tries < 9000:
		tries += 1
		var x := rng.randf_range(-WALK - 60.0, WALK + 60.0)
		var z := rng.randf_range(-WALK - 60.0, WALK + 60.0)
		if VILLAGE.has_point(Vector2(x, z)):
			continue
		var h := height_at(x, z)
		var n := normal_at(x, z)
		if n.y < 0.8 or h > 170.0:
			continue  # no trees on cliffs or up on the peaks
		if _near_path(x, z, 6.0) or _near_stream(x, z, 6.0):
			continue
		var cl: Array = _layout.get("city", [215, 415])
		if Vector2(x - cl[0], z - cl[1]).length() < 70.0:
			continue  # the city's hill
		# Forest: thick on the east and north-east slopes, thinner elsewhere
		var east := clampf((x - 70.0) / 80.0, 0.0, 1.0)
		var north := clampf((-z - 200.0) / 80.0, 0.0, 1.0)
		var slope_band := clampf((h - 6.0) / 20.0, 0.0, 1.0) * clampf((150.0 - h) / 40.0, 0.0, 1.0)
		var dense := maxf(east, north) * slope_band
		var r := rng.randf()
		if r < dense * 0.85 and pines.size() < 1400:
			var s := rng.randf_range(0.8, 1.5)
			pines.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(s, s * rng.randf_range(0.9, 1.3), s)), Vector3(x, h - 0.2, z)))
			_trunk(x, h, z, 0.35 * s)
		elif r > 0.985 - dense * 0.05:
			var s2 := rng.randf_range(0.9, 1.4)
			var kind := 0 if rng.randf() < 0.6 else (1 if rng.randf() < 0.5 else 2)
			broad[kind].append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * s2), Vector3(x, h - 0.1, z)))
			_trunk(x, h, z, 0.3 * s2)

	_multimesh(_pine_mesh(), Toon.swaying(PINE, Brush.FOLIAGE, 0.05, 7.0), pines)
	_multimesh(_pine_trunk_mesh(), Toon.world(WOOD.darkened(0.15)), pines)
	var leaf_colors := [LEAF, AUTUMN[0], AUTUMN[1]]
	for k in 3:
		_multimesh(_broad_mesh(), Toon.swaying(leaf_colors[k], Brush.FOLIAGE, 0.08, 4.0), broad[k])
		_multimesh(_broad_trunk_mesh(), Toon.world(WOOD), broad[k])


func _trunk(x: float, h: float, z: float, r: float) -> void:
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = 4.0
	cs.shape = shape
	cs.position = Vector3(x, h + 2.0, z)
	_trunks.add_child(cs)


func _multimesh(mesh: Mesh, mat: Material, xforms: Array) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _pine_mesh() -> Mesh:
	# Three stacked cones, like a painted fir
	var st := SurfaceTool.new()
	for tier in 3:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 2.0 - tier * 0.45
		cm.height = 3.4 - tier * 0.5
		cm.radial_segments = 8
		cm.rings = 1
		st.append_from(cm, 0, Transform3D(Basis(), Vector3(0, 2.6 + tier * 1.6, 0)))
	return st.commit()


func _pine_trunk_mesh() -> Mesh:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.18
	cm.bottom_radius = 0.28
	cm.height = 2.4
	cm.radial_segments = 6
	var st := SurfaceTool.new()
	st.append_from(cm, 0, Transform3D(Basis(), Vector3(0, 1.2, 0)))
	return st.commit()


func _broad_mesh() -> Mesh:
	var st := SurfaceTool.new()
	for c in [[Vector3(0, 3.6, 0), 1.7], [Vector3(0.9, 3.1, 0.4), 1.2], [Vector3(-0.8, 3.2, -0.5), 1.1]]:
		var sm := SphereMesh.new()
		sm.radius = c[1]
		sm.height = c[1] * 1.7
		sm.radial_segments = 10
		sm.rings = 6
		st.append_from(sm, 0, Transform3D(Basis(), c[0]))
	return st.commit()


func _broad_trunk_mesh() -> Mesh:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16
	cm.bottom_radius = 0.24
	cm.height = 2.8
	cm.radial_segments = 6
	var st := SurfaceTool.new()
	st.append_from(cm, 0, Transform3D(Basis(), Vector3(0, 1.4, 0)))
	return st.commit()


func _near_path(x: float, z: float, d: float) -> bool:
	for pts in _layout.get("paths", []):
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b).distance_to(Vector2(x, z)) < d:
				return true
	return false


func _near_stream(x: float, z: float, d: float) -> bool:
	for p in _layout.get("river", []):
		if absf(p[2] - z) < 4.0 and absf(p[0] - x) < d:
			return true
	return false


# --- landmarks (placeholder shapes) -------------------------------------------------

## Proposal: old boundary stones along the farm terraces, each with a fresh
## offering at its foot. Nobody remembers why they leave them (bible: the earth
## region's tribute and land rituals continue, though no one remembers why).
func _terrace_stones() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 18:
		var x := rng.randf_range(-200.0, -125.0)
		var z := rng.randf_range(-140.0, 30.0)
		var h := height_at(x, z)
		if normal_at(x, z).y < 0.95:
			continue
		_standing_stone(Vector3(x, h, z), rng.randf_range(1.0, 1.6), i, i % 3 == 0)


func _standing_stone(at: Vector3, height: float, seed_value: int, offering: bool) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, height, 0.4)
	cs.shape = shape
	cs.position.y = height * 0.5
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, height, 0.4)
	mi.mesh = bm
	mi.material_override = Toon.world(WORN, Brush.EARTH)
	mi.position.y = height * 0.5 - 0.1
	mi.rotation.z = (float(seed_value % 5) - 2.0) * 0.04
	sb.add_child(mi)
	add_child(sb)
	sb.position = at
	sb.rotation.y = float(seed_value) * 1.3
	if offering:
		_offering(at + sb.basis.z * 0.55)


## A small clay bowl of fruit: someone keeps leaving these.
func _offering(at: Vector3) -> void:
	var bowl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.14
	cm.height = 0.14
	bowl.mesh = cm
	bowl.material_override = Toon.world(Color(0.82, 0.45, 0.25))
	add_child(bowl)
	bowl.position = at + Vector3(0, 0.07, 0)
	for i in 3:
		var fruit := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.08
		sm.height = 0.16
		fruit.mesh = sm
		fruit.material_override = Toon.world(Color(1.0, 0.5, 0.1))
		add_child(fruit)
		var a := TAU * i / 3.0
		fruit.position = at + Vector3(cos(a) * 0.08, 0.18, sin(a) * 0.08)


## The overlook: the flat rocky top of the knoll south-east of the village,
## looking north over the village and up the valley to the peak. An ancient
## carved stone stands there, worn smooth; the offering bowl is fresh.
func _overlook() -> void:
	var o: Array = _layout.get("overlook", [48, 168])
	var x: float = o[0]
	var z: float = o[1]
	var h := height_at(x, z)
	var base := Vector3(x, h, z)
	_standing_stone(base + Vector3(0, 0, -2.5), 3.4, 3, false)
	_offering(base + Vector3(0.3, 0, -1.7))
	# A ring of low worn stones, half sunk
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var r := MeshInstance3D.new()
		r.mesh = Toon.rock_mesh(0.55, 40 + i, Vector3(1.0, 0.7, 1.0))
		r.material_override = Toon.earth(WORN.darkened(0.05 * (i % 3)))
		add_child(r)
		var px := x + cos(a) * 6.0
		var pz := z + sin(a) * 6.0
		r.position = Vector3(px, height_at(px, pz) + 0.1, pz)
	# A bench someone built to sit and look
	var bench := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 0.15, 0.5)
	bench.mesh = bm
	bench.material_override = Toon.world(WOOD.lightened(0.08))
	add_child(bench)
	bench.position = base + Vector3(2.5, 0.5, -1.0)
	for sx in [-0.9, 0.9]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.12, 0.45, 0.4)
		leg.mesh = lm
		leg.material_override = Toon.world(WOOD.darkened(0.1))
		add_child(leg)
		leg.position = base + Vector3(2.5 + sx, 0.22, -1.0)


## Where the stream starts: a clear pool under the north wall.
func _north_pool() -> void:
	var pts: Array = _layout.get("river", [])
	if pts.is_empty():
		return
	var p: Array = pts[0]
	var c := Vector3(p[0], p[1], p[2] - 4.0)  # the pool's centre (the first point is just south of it)
	var pool := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 8.0
	cm.bottom_radius = 8.0
	cm.height = 0.05
	cm.radial_segments = 20
	pool.mesh = cm
	pool.material_override = Toon.world(WATER.darkened(0.05), Brush.WATER)
	add_child(pool)
	pool.position = Vector3(c.x, height_at(c.x + 9.0, c.z) - 0.25, c.z)
	for i in 12:
		var a := TAU * i / 12.0
		var r := MeshInstance3D.new()
		r.mesh = Toon.rock_mesh(randf_range(0.8, 1.6), 60 + i, Vector3(1.2, 0.7, 1.0))
		r.material_override = Toon.earth(STONE.darkened(randf_range(0.0, 0.2)))
		add_child(r)
		var px := c.x + cos(a) * 9.5
		var pz := c.z + sin(a) * 9.5
		r.position = Vector3(px, height_at(px, pz) - 0.2, pz)


## The end of the road for now: a painted gate at the valley mouth.
## The city road carries on beyond it (Day 3).
func _road_gate() -> void:
	var road: Array = _layout.get("road", [])
	if road.size() < 2:
		return
	var a: Array = road[road.size() - 2]
	var b: Array = road[road.size() - 1]
	var c := Vector3(b[0], 0, b[1])
	var dir := Vector3(b[0] - a[0], 0, b[1] - a[1]).normalized()
	var h := height_at(c.x, c.z)
	var gate := Node3D.new()
	add_child(gate)
	gate.position = Vector3(c.x, h, c.z)
	gate.look_at(gate.position + dir, Vector3.UP)
	for sx in [-2.4, 2.4]:
		_part(gate, Vector3(0.4, 4.6, 0.4), Vector3(sx, 2.3, 0), CLOTH_RED.darkened(0.1), true)
	_part(gate, Vector3(6.4, 0.35, 0.6), Vector3(0, 4.4, 0), CLOTH_RED.darkened(0.15), false)
	_part(gate, Vector3(7.4, 0.3, 1.1), Vector3(0, 4.85, 0), ROOF_GREEN, false)
	_part(gate, Vector3(1.4, 0.7, 0.08), Vector3(0, 3.7, 0.3), Color(0.98, 0.9, 0.7), false)


func _part(parent: Node3D, size: Vector3, pos: Vector3, color: Color, collide: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Toon.world(color)
	mi.position = pos
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		sb.position = pos
		parent.add_child(sb)


## The city where the festival is held, on its hill beyond the valley mouth.
## Scenery only, and a placeholder: walls, roofs and a few towers.
func _city() -> void:
	var cl: Array = _layout.get("city", [215, 415])
	var c := Vector3(cl[0], 0, cl[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var city := Node3D.new()
	add_child(city)
	city.position = Vector3(c.x, height_at(c.x, c.z) - 1.0, c.z)
	# Outer wall
	for i in 16:
		var a := TAU * i / 16.0
		var wall_pos := Vector3(cos(a) * 46.0, 4.0, sin(a) * 34.0)
		var w := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(19.0, 10.0, 3.0)
		w.mesh = bm
		w.material_override = Toon.world(STONE.lightened(0.05), Brush.BUILT)
		city.add_child(w)
		w.position = wall_pos
		w.rotation.y = -a + PI * 0.5
	# Houses and halls climbing the hill, a palace and towers on top
	for i in 60:
		var r := sqrt(rng.randf()) * 38.0
		var a := rng.randf() * TAU
		var p := Vector3(cos(a) * r, 0, sin(a) * r * 0.75)
		var rise := (1.0 - r / 38.0) * 16.0
		var size := Vector3(rng.randf_range(5, 10), rng.randf_range(4, 7), rng.randf_range(5, 9))
		_part(city, size, p + Vector3(0, rise + size.y * 0.5, 0), PLASTER.darkened(rng.randf() * 0.12), false)
		_part(city, Vector3(size.x + 1.2, 1.6, size.z + 1.2), p + Vector3(0, rise + size.y + 0.8, 0), ROOF_GREEN.darkened(rng.randf() * 0.1), false)
	for t in [Vector3(0, 0, 0), Vector3(14, 0, -6), Vector3(-12, 0, 5)]:
		var th := 34.0 if t == Vector3.ZERO else 24.0
		_part(city, Vector3(7, th, 7), t + Vector3(0, 16.0 + th * 0.5, 0), PLASTER.lightened(0.05), false)
		_part(city, Vector3(10, 2.4, 10), t + Vector3(0, 16.0 + th + 1.2, 0), ROOF_GREEN, false)
		_part(city, Vector3(1.0, 6.0, 0.1), t + Vector3(0, 16.0 + th + 4.0, 0), CLOTH_RED, false)


## Invisible walls at the edge of the walkable valley. The mountains beyond
## are too steep to climb anyway; these are the backstop.
func _bounds() -> void:
	for data in [
		[Vector3(0, 0, -WALK), Vector3(WALK * 2.0, 600, 2)],
		[Vector3(0, 0, WALK), Vector3(WALK * 2.0, 600, 2)],
		[Vector3(-WALK, 0, 0), Vector3(2, 600, WALK * 2.0)],
		[Vector3(WALK, 0, 0), Vector3(2, 600, WALK * 2.0)],
	]:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = data[1]
		cs.shape = bs
		sb.add_child(cs)
		add_child(sb)
		sb.position = data[0]
