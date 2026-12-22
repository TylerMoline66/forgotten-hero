extends StaticBody3D
## A wooden training post wrapped in straw. Hit it as much as you like:
## it rocks back, sheds straw, and never breaks.

const Toon = preload("res://scripts/toon.gd")

var _top: Node3D
var _hits := 0
var _wobble: Tween


func _ready() -> void:
	collision_layer = 1 | 8
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 1.9
	cs.shape = shape
	cs.position.y = 0.95
	add_child(cs)
	# Base post
	_cyl(self, 0.12, 0.5, Vector3(0, 0.25, 0), Color(0.42, 0.28, 0.18))
	# The part that rocks when hit
	_top = Node3D.new()
	_top.position.y = 0.5
	add_child(_top)
	_cyl(_top, 0.11, 1.4, Vector3(0, 0.7, 0), Color(0.46, 0.31, 0.2))
	_cyl(_top, 0.26, 0.75, Vector3(0, 0.95, 0), Color(0.86, 0.74, 0.44))
	for y in [0.62, 0.95, 1.28]:
		_cyl(_top, 0.27, 0.05, Vector3(0, y, 0), Color(0.55, 0.36, 0.22), false)
	# Two arms to aim at
	var arm := _cyl(_top, 0.06, 0.9, Vector3(0, 1.12, 0), Color(0.46, 0.31, 0.2))
	arm.rotation.z = PI * 0.5


func take_hit(damage: int, dir: Vector3) -> void:
	_hits += 1
	if _wobble:
		_wobble.kill()
	var axis := Vector3.UP.cross(dir).normalized()
	var lean := 0.12 + 0.07 * damage
	_top.transform.basis = Basis(axis, lean)
	_wobble = create_tween()
	_wobble.tween_method(_set_wobble.bind(axis, lean), 0.0, 1.2, 1.2)
	Feel.dust(get_parent(), global_position + Vector3(0, 1.4, 0) - dir * 0.2, Color(0.9, 0.8, 0.5), 8 + damage * 4)


func _set_wobble(t: float, axis: Vector3, lean: float) -> void:
	_top.transform.basis = Basis(axis, lean * exp(-t * 5.0) * cos(t * 22.0))


func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, color: Color, outline: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.position = pos
	mi.material_override = Toon.world(color, Toon.Brush.BUILT, true)
	parent.add_child(mi)
	return mi
