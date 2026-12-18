extends StaticBody3D
## A big stone in the field. Smash it with a thrown stone.

const Toon = preload("res://scripts/toon.gd")

var radius := 0.75
var _broken := false
var hp := 3
var _chunk_mat: Material


func _ready() -> void:
	collision_layer = 1 | 8
	collision_mask = 0
	add_to_group("breakable")
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius * 0.9
	cs.shape = sh
	cs.position.y = radius * 0.5
	add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Toon.rock_mesh(radius, randi() % 1000, Vector3(1.2, 0.8, 1.0))
	mi.material_override = Toon.mat(Color(0.52, 0.48, 0.42), true, 0.04, true)
	mi.position.y = radius * 0.5
	add_child(mi)
	_chunk_mat = Toon.mat(Color(0.52, 0.48, 0.42), true, 0.02, true)


## Punched: light hits chip it, a heavy (or the combo's finisher plus a jab) breaks it.
func take_hit(damage: int, dir: Vector3) -> void:
	if _broken:
		return
	hp -= damage
	if hp <= 0:
		shatter(dir)
		return
	Feel.dust(get_parent(), global_position + Vector3(0, radius * 0.6, 0), Color(0.62, 0.56, 0.48), 10)
	var mesh: Node3D = get_child(1)
	var tw := create_tween()
	mesh.position.x += dir.x * 0.08
	mesh.position.z += dir.z * 0.08
	tw.tween_property(mesh, "position", Vector3(0, radius * 0.5, 0), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func shatter(dir: Vector3) -> void:
	if _broken:
		return
	_broken = true
	remove_from_group("breakable")
	var center := global_position + Vector3(0, radius * 0.5, 0)
	Sfx.play("crack")
	Sfx.play("thud", 1.3, -6.0)
	Feel.dust(get_parent(), center, Color(0.62, 0.56, 0.48), 30)
	for i in 7:
		_spawn_chunk(center, dir, i)
	Quest.stone_cleared()
	queue_free()


func _spawn_chunk(center: Vector3, dir: Vector3, i: int) -> void:
	var b := RigidBody3D.new()
	b.collision_layer = 16
	b.collision_mask = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3.ONE * 0.25
	cs.shape = bs
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Toon.rock_mesh(0.18, i * 31 + 7)
	mi.material_override = _chunk_mat
	b.add_child(mi)
	get_parent().add_child(b)
	b.global_position = center + Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.5), randf_range(-0.4, 0.4))
	var push := dir * 3.0 + Vector3(randf_range(-2.0, 2.0), randf_range(2.0, 4.0), randf_range(-2.0, 2.0))
	b.apply_central_impulse(push * b.mass)
	b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	var tw := b.create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(mi, "scale", Vector3.ZERO, 0.5)
	tw.tween_callback(b.queue_free)
