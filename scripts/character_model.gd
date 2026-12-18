extends RefCounted
## Placeholder character with real proportions, sculpted from code:
## muscle-shaped limbs, a V-tapered torso, a human head (jaw, nose, brow,
## ears, eyes, hair), hands with fingers and a thumb, and shoes with soles.
## Replaced by the commissioned 3D model later.
##
## The joints are stored on the root as metadata ("joints"), so the animator
## can find them by name. Every joint rests at rotation (0, 0, 0) standing
## straight; animation is just rotating them.
##
## Rotation directions (the character faces -Z):
##   hip / shoulder  +x = swing forward      knee   -x = bend
##   elbow           +x = bend forearm up    spine  -x = lean forward
##   spine / neck    +y = twist to the left

const Toon = preload("res://scripts/toon.gd")
const OUTLINE := 0.026
const HIPS_HEIGHT := 0.93
const SEGS := 18


static func build(colors: Dictionary, height: float = 1.0, long_hair: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "Rig"
	var tunic: Color = colors.get("tunic", Color(0.18, 0.56, 0.42))
	var pants: Color = colors.get("pants", Color(0.24, 0.31, 0.49))
	var skin: Color = colors.get("skin", Color(0.9, 0.66, 0.47))
	var hair: Color = colors.get("hair", Color(0.17, 0.11, 0.1))
	var sash: Color = colors.get("sash", Color(0.91, 0.76, 0.29))
	var shoe: Color = colors.get("shoe", Color(0.36, 0.24, 0.16))
	var wrap: Color = colors.get("wrap", Color(0.86, 0.8, 0.68))
	var j := {}

	var hips := _pivot(root, "hips", Vector3(0, HIPS_HEIGHT, 0))
	j["hips"] = hips

	# --- legs -----------------------------------------------------------------
	for side in [-1, 1]:
		var s := "l" if side < 0 else "r"
		var hip := _pivot(hips, "hip_" + s, Vector3(0.095 * side, -0.02, 0))
		# Thigh: full at the top, quad bulge in front, tapering to the knee
		_add(hip, _lathe([
			[0.03, 0.105, 0.11, 0.0, 0.0],
			[-0.06, 0.112, 0.118, 0.0, -0.008],
			[-0.18, 0.1, 0.108, 0.0, -0.01],
			[-0.32, 0.082, 0.088, 0.0, -0.005],
			[-0.42, 0.07, 0.075, 0.0, 0.0],
			[-0.47, 0.066, 0.07, 0.0, 0.0],
		]), pants)
		var knee := _pivot(hip, "knee_" + s, Vector3(0, -0.44, 0))
		# Shin: calf muscle bulging at the back, narrowing to the ankle
		_add(knee, _lathe([
			[0.03, 0.066, 0.07, 0.0, 0.0],
			[-0.08, 0.072, 0.08, 0.0, 0.012],
			[-0.17, 0.064, 0.07, 0.0, 0.01],
			[-0.28, 0.05, 0.052, 0.0, 0.002],
			[-0.37, 0.046, 0.048, 0.0, 0.0],
		]), pants)
		# Wrapped cuff at the ankle, earth kingdom style
		_add(knee, _lathe([
			[-0.3, 0.054, 0.056, 0.0, 0.0],
			[-0.39, 0.05, 0.052, 0.0, 0.0],
		]), wrap)
		var ankle := _pivot(knee, "ankle_" + s, Vector3(0, -0.4, 0))
		_shoe(ankle, shoe)
		j["hip_" + s] = hip
		j["knee_" + s] = knee
		j["ankle_" + s] = ankle

	# --- torso ------------------------------------------------------------------
	var spine := _pivot(hips, "spine", Vector3.ZERO)
	j["spine"] = spine
	# Hips and seat in the trouser colour
	_add(spine, _lathe([
		[-0.14, 0.11, 0.09, 0.0, 0.01],
		[-0.08, 0.165, 0.115, 0.0, 0.01],
		[0.0, 0.17, 0.115, 0.0, 0.005],
		[0.06, 0.158, 0.105, 0.0, 0.0],
	]), pants)
	# Tunic: narrow waist widening to a broad chest and shoulders (V-taper)
	_add(spine, _lathe([
		[0.0, 0.168, 0.113, 0.0, 0.005],
		[0.12, 0.158, 0.106, 0.0, 0.0],
		[0.24, 0.178, 0.122, 0.0, -0.008],
		[0.34, 0.2, 0.13, 0.0, -0.014],
		[0.41, 0.205, 0.122, 0.0, -0.01],
		[0.46, 0.17, 0.105, 0.0, 0.0],
		[0.5, 0.1, 0.075, 0.0, 0.005],
		[0.52, 0.05, 0.05, 0.0, 0.005],
	]), tunic)
	# Sash
	_add(spine, _lathe([
		[0.02, 0.174, 0.118, 0.0, 0.005],
		[0.1, 0.168, 0.114, 0.0, 0.002],
	]), sash, Vector3.ZERO, false)
	var knot := _add(spine, _sphere(0.035), sash, Vector3(0.09, 0.05, -0.105), false)
	knot.scale = Vector3(1.0, 0.8, 0.6)

	# --- arms (bare: the sleeveless tunic shows the muscles) --------------------
	for side in [-1, 1]:
		var s := "l" if side < 0 else "r"
		var shoulder := _pivot(spine, "shoulder_" + s, Vector3(0.235 * side, 0.425, 0))
		# Deltoid cap
		var delt := _add(shoulder, _sphere(0.062), skin, Vector3(0.008 * side, -0.02, 0))
		delt.scale = Vector3(1.0, 1.05, 1.0)
		# Upper arm: biceps in front, triceps behind
		_add(shoulder, _lathe([
			[0.0, 0.058, 0.06, 0.0, 0.0],
			[-0.07, 0.058, 0.064, 0.0, -0.004],
			[-0.14, 0.055, 0.064, 0.0, -0.008],
			[-0.22, 0.047, 0.052, 0.0, -0.003],
			[-0.3, 0.041, 0.043, 0.0, 0.0],
		]), skin)
		var elbow := _pivot(shoulder, "elbow_" + s, Vector3(0, -0.29, 0))
		# Forearm: thick near the elbow, tapering to the wrist
		_add(elbow, _lathe([
			[0.02, 0.043, 0.044, 0.0, 0.0],
			[-0.05, 0.05, 0.047, 0.004 * side, 0.0],
			[-0.12, 0.043, 0.039, 0.0, 0.0],
			[-0.2, 0.031, 0.027, 0.0, 0.0],
			[-0.26, 0.027, 0.023, 0.0, 0.0],
		]), skin)
		# Wrist wraps
		_add(elbow, _lathe([
			[-0.18, 0.034, 0.03, 0.0, 0.0],
			[-0.255, 0.03, 0.026, 0.0, 0.0],
		]), wrap)
		j["hand_" + s] = _hand(elbow, side, skin)
		j["shoulder_" + s] = shoulder
		j["elbow_" + s] = elbow

	# --- head -------------------------------------------------------------------
	var neck := _pivot(spine, "neck", Vector3(0, 0.53, 0))
	j["neck"] = neck
	_add(neck, _lathe([
		[-0.06, 0.066, 0.06, 0.0, 0.005],
		[0.0, 0.056, 0.054, 0.0, 0.005],
		[0.07, 0.052, 0.052, 0.0, 0.012],
	]), skin)
	_head(neck, skin, hair, long_hair, colors.get("band", null))

	root.set_meta("joints", j)
	root.scale = Vector3.ONE * height
	return root


# --- parts ----------------------------------------------------------------------

static func _head(neck: Node3D, skin: Color, hair: Color, long_hair: bool, band) -> void:
	var head := _pivot(neck, "head", Vector3(0, 0.012, 0))
	# Skull and face, chin to crown: jaw, cheekbones, brow, cranium
	var head_rings := [
		[0.03, 0.026, 0.028, 0.0, -0.055],
		[0.05, 0.05, 0.05, 0.0, -0.04],
		[0.09, 0.066, 0.078, 0.0, -0.016],
		[0.13, 0.074, 0.09, 0.0, -0.004],
		[0.17, 0.078, 0.098, 0.0, 0.0],
		[0.21, 0.075, 0.096, 0.0, 0.006],
		[0.25, 0.06, 0.082, 0.0, 0.01],
		[0.28, 0.034, 0.048, 0.0, 0.012],
		[0.295, 0.006, 0.008, 0.0, 0.012],
	]
	_add(head, _lathe(head_rings), skin)
	# Nose, brow ridge, ears
	var bridge := _add(head, _sphere(0.016), skin, Vector3(0, 0.128, -0.092), false)
	bridge.scale = Vector3(0.8, 1.9, 1.0)
	bridge.rotation.x = -0.35
	var tip := _add(head, _sphere(0.015), skin.darkened(0.02), Vector3(0, 0.105, -0.1), false)
	tip.scale = Vector3(1.2, 0.95, 1.0)
	var brow := _add(head, _sphere(0.06), skin, Vector3(0, 0.162, -0.078), false)
	brow.scale = Vector3(1.1, 0.22, 0.45)
	for side in [-1, 1]:
		var ear := _add(head, _sphere(0.03), skin.darkened(0.04), Vector3(0.076 * side, 0.14, 0.008))
		ear.scale = Vector3(0.45, 1.15, 0.8)
		# Eyes: white, iris, and a brow line above
		var eye := _add(head, _sphere(0.013), Color(0.93, 0.91, 0.87), Vector3(0.032 * side, 0.145, -0.079), false)
		eye.scale = Vector3(1.0, 0.7, 0.55)
		var iris := _add(head, _sphere(0.0072), Color(0.2, 0.13, 0.08), Vector3(0.032 * side, 0.145, -0.0855), false)
		iris.scale = Vector3(1.0, 1.0, 0.5)
		var eyebrow := _add(head, _sphere(0.02), hair, Vector3(0.034 * side, 0.172, -0.088), false)
		eyebrow.scale = Vector3(1.3, 0.22, 0.3)
		eyebrow.rotation.z = -0.12 * side
	var mouth := _add(head, _sphere(0.02), skin.darkened(0.3), Vector3(0, 0.084, -0.09), false)
	mouth.scale = Vector3(0.9, 0.12, 0.25)
	# Hair: a shell over the crown and back of the head, with a fringe
	var hair_rings := []
	for r in head_rings.slice(3):
		hair_rings.append([r[0] + 0.006, r[1] * 1.09, r[2] * 1.09, 0.0, r[4] + 0.008])
	hair_rings[0] = [0.125, 0.079, 0.092, 0.0, 0.018]
	_add(head, _lathe(hair_rings), hair)
	var fringe := _add(head, _sphere(0.07), hair, Vector3(0.012, 0.215, -0.07))
	fringe.scale = Vector3(1.05, 0.38, 0.55)
	fringe.rotation.z = 0.15
	if long_hair:
		_add(head, _lathe([
			[-0.08, 0.05, 0.035, 0.0, 0.065],
			[0.05, 0.07, 0.05, 0.0, 0.06],
			[0.15, 0.08, 0.06, 0.0, 0.045],
		]), hair)
	if band != null:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.079
		torus.outer_radius = 0.093
		var b := _add(head, torus, band, Vector3(0, 0.205, 0.004), false)
		b.scale = Vector3(1.0, 1.0, 1.24)
		b.rotation.x = -0.14


## A hand hanging from the wrist: palm, four fingers, a thumb. Palm faces the body.
static func _hand(elbow: Node3D, side: int, skin: Color) -> Node3D:
	var hand := _pivot(elbow, "hand", Vector3(0, -0.265, 0))
	# Palm: a flattened rounded block, wider across the knuckles
	var palm := _add(hand, _sphere(0.045), skin, Vector3(0, -0.045, 0))
	palm.scale = Vector3(0.36, 1.0, 0.85)
	var knuckles := _add(hand, _sphere(0.04), skin, Vector3(0, -0.075, 0), false)
	knuckles.scale = Vector3(0.38, 0.45, 0.98)
	# Four fingers side by side, relaxed and slightly curled toward the palm
	var lengths := [0.058, 0.066, 0.062, 0.05]
	for i in 4:
		var f := _add(hand, _capsule(0.0078, lengths[i]), skin, Vector3(-0.003 * side, -0.078 - lengths[i] * 0.45, -0.022 + 0.0147 * i))
		f.rotation.z = 0.18 * side
	# Thumb, set on the front edge of the palm and angled across it
	var thumb := _add(hand, _capsule(0.0095, 0.05), skin, Vector3(-0.009 * side, -0.05, -0.036))
	thumb.rotation = Vector3(-0.45, 0, 0.3 * side)
	return hand


## A shoe: rounded upper, darker sole and toe cap, ankle collar, laces.
static func _shoe(ankle: Node3D, color: Color) -> void:
	var upper := _add(ankle, _capsule(0.05, 0.26), color, Vector3(0, -0.032, -0.048))
	upper.scale = Vector3(1.04, 1.0, 0.72)
	upper.rotation.x = PI * 0.5
	var toe := _add(ankle, _sphere(0.05), color.darkened(0.18), Vector3(0, -0.04, -0.14))
	toe.scale = Vector3(1.0, 0.62, 0.9)
	var sole := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.106, 0.022, 0.27)
	sole.mesh = sm
	sole.material_override = _mat(color.darkened(0.55), true)
	sole.position = Vector3(0, -0.06, -0.048)
	ankle.add_child(sole)
	_add(ankle, _lathe([[-0.01, 0.05, 0.054, 0.0, 0.0], [0.03, 0.047, 0.05, 0.0, 0.0]]), color)
	var laces := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.03, 0.006, 0.07)
	laces.mesh = lm
	laces.material_override = _mat(Color(0.85, 0.8, 0.7), false)
	laces.position = Vector3(0, 0.002, -0.085)
	laces.rotation.x = 0.35
	ankle.add_child(laces)


# --- helpers ----------------------------------------------------------------------

static func _pivot(parent: Node3D, pivot_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = pivot_name
	n.position = pos
	parent.add_child(n)
	return n


static func _add(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3 = Vector3.ZERO, outline: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _mat(color, outline)
	parent.add_child(mi)
	return mi


## The shared cel look, with a fine-but-bold ink line for characters.
static func _mat(color: Color, outline: bool) -> ShaderMaterial:
	return Toon.mat(color, outline, OUTLINE)


## A smooth body part spun around the vertical axis. Each ring is
## [height, width radius, depth radius, x offset, z offset]; the offsets let
## a ring sit off-centre, which is how the muscles bulge.
static func _lathe(rings: Array) -> ArrayMesh:
	var sorted := rings.duplicate()
	sorted.sort_custom(func(a, b): return a[0] < b[0])
	var pts: Array = []
	for r in sorted:
		var ring := PackedVector3Array()
		for i in SEGS:
			var a := TAU * float(i) / SEGS
			ring.append(Vector3(r[3] + cos(a) * r[1], r[0], r[4] + sin(a) * r[2]))
		pts.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for k in pts.size() - 1:
		var lo: PackedVector3Array = pts[k]
		var hi: PackedVector3Array = pts[k + 1]
		for i in SEGS:
			var i2 := (i + 1) % SEGS
			st.add_vertex(lo[i])
			st.add_vertex(lo[i2])
			st.add_vertex(hi[i])
			st.add_vertex(lo[i2])
			st.add_vertex(hi[i2])
			st.add_vertex(hi[i])
	# Close both ends
	var first: Array = sorted[0]
	var last: Array = sorted[sorted.size() - 1]
	var bottom := Vector3(first[3], first[0], first[4])
	var top := Vector3(last[3], last[0], last[4])
	var b_ring: PackedVector3Array = pts[0]
	var t_ring: PackedVector3Array = pts[pts.size() - 1]
	for i in SEGS:
		var i2 := (i + 1) % SEGS
		st.add_vertex(bottom)
		st.add_vertex(b_ring[i2])
		st.add_vertex(b_ring[i])
		st.add_vertex(top)
		st.add_vertex(t_ring[i])
		st.add_vertex(t_ring[i2])
	st.index()
	st.generate_normals()
	return st.commit()


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 12
	m.rings = 4
	return m


static func _sphere(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m
