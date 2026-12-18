extends Node3D
## A long cloth scarf that trails from the neck and swings with movement.
## Simulated as a chain of points (verlet), drawn as flat cloth segments.
## Earth kingdom colors: saffron gold with green bands.

const Toon = preload("res://scripts/toon.gd")

const SEGMENTS := 9
const SEG_LEN := 0.13
const WIDTH := 0.17
const GRAVITY := Vector3(0, -9.0, 0)
const DAMPING := 0.94

var neck: Node3D          # the joint the scarf hangs from
var body: Node3D          # the character root, for facing and the body push
var gold := Color(1.0, 0.72, 0.12)
var band := Color(0.12, 0.55, 0.3)

var _p: PackedVector3Array = []
var _prev: PackedVector3Array = []
var _pieces: Array[MeshInstance3D] = []
var _time := 0.0


func _ready() -> void:
	top_level = true
	var start := _anchor()
	for i in SEGMENTS + 1:
		var p := start + _back() * SEG_LEN * i - Vector3(0, SEG_LEN * i * 0.5, 0)
		_p.append(p)
		_prev.append(p)
	var gold_mat := Toon.mat(gold, true, 0.02)
	var band_mat := Toon.mat(band, true, 0.02)
	for i in SEGMENTS:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(WIDTH * (1.0 - 0.25 * float(i) / SEGMENTS), SEG_LEN * 1.12, 0.022)
		mi.mesh = bm
		mi.material_override = band_mat if i % 3 == 2 else gold_mat
		add_child(mi)
		_pieces.append(mi)
	# A loop of the scarf wrapped around the neck
	var wrap := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.05
	torus.outer_radius = 0.095
	wrap.mesh = torus
	wrap.material_override = gold_mat
	neck.add_child(wrap)
	wrap.position = Vector3(0, 0.0, 0.005)
	wrap.scale = Vector3(1.0, 0.75, 1.05)


func _anchor() -> Vector3:
	return neck.to_global(Vector3(0, 0.01, 0.07))


func _back() -> Vector3:
	return body.global_transform.basis.z.normalized()


func _physics_process(delta: float) -> void:
	_time += delta
	var dt2 := delta * delta
	var wind := Vector3(sin(_time * 1.7) * 0.6, 0, cos(_time * 1.3) * 0.4)
	_p[0] = _anchor()
	_prev[0] = _p[0]
	for i in range(1, _p.size()):
		var v := (_p[i] - _prev[i]) * DAMPING
		_prev[i] = _p[i]
		_p[i] += v + (GRAVITY + wind) * dt2
	# Keep each link the right length
	for it in 4:
		for i in range(1, _p.size()):
			var d := _p[i] - _p[i - 1]
			var l := d.length()
			if l > 0.0001:
				var fix := d * (1.0 - SEG_LEN / l)
				if i == 1:
					_p[i] -= fix
				else:
					_p[i] -= fix * 0.5
					_p[i - 1] += fix * 0.5
		_p[0] = _anchor()
	# Don't let it pass through the body: keep it behind the back
	var back := _back()
	var center := body.global_position
	for i in range(1, _p.size()):
		var rel := _p[i] - center
		var behind := rel.dot(back)
		if behind < 0.17 and rel.y > 0.3 and rel.y < 1.6:
			_p[i] += back * (0.17 - behind)
		if _p[i].y < center.y + 0.05:
			_p[i].y = center.y + 0.05
	# Lay the cloth pieces along the chain
	var side := body.global_transform.basis.x.normalized()
	for i in SEGMENTS:
		var a := _p[i]
		var b := _p[i + 1]
		var y := (a - b)
		if y.length() < 0.0001:
			continue
		y = y.normalized()
		var z := side.cross(y).normalized()
		var x := y.cross(z).normalized()
		_pieces[i].global_transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
