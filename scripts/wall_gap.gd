extends StaticBody3D
## The hole in the east wall. Throw a stone into it and the earth seals it.

const Toon = preload("res://scripts/toon.gd")

var size := Vector3(0.6, 1.6, 1.4)
var _filled := false
var _ghost: MeshInstance3D
var _pulse := 0.0
var _ghost_mat: StandardMaterial3D


func _ready() -> void:
	collision_layer = 8  # only stones hit it; you can walk through the hole
	collision_mask = 0
	add_to_group("wall_gap")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	add_child(cs)
	_ghost = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size * 0.96
	_ghost.mesh = bm
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(1.0, 0.85, 0.45, 0.18)
	# drawn after the painted screen pass, or that pass paints over it
	_ghost_mat.render_priority = 120
	_ghost.material_override = _ghost_mat
	add_child(_ghost)


func _process(delta: float) -> void:
	if _filled:
		return
	_pulse += delta * 3.0
	_ghost_mat.albedo_color.a = 0.12 + 0.1 * (0.5 + 0.5 * sin(_pulse))


func fill() -> void:
	if _filled:
		return
	_filled = true
	remove_from_group("wall_gap")
	_ghost.queue_free()
	collision_layer = 1
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size * Vector3(1.0, 1.0, 0.98)
	mi.mesh = bm
	mi.material_override = Toon.earth(Color(0.6, 0.47, 0.35))
	add_child(mi)
	mi.scale = Vector3(1.3, 0.15, 1.0)
	mi.position.y = -size.y * 0.4
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "position:y", 0.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Feel.hitstop(0.08)
	Feel.shake(0.55)
	Feel.rumble(0.8, 1.0, 0.25)
	Sfx.play("thud", 0.8)
	Sfx.play("crack", 0.7, -4.0)
	Feel.dust(get_parent(), global_position, Color(0.72, 0.58, 0.42), 30)
	Quest.mark_wall_fixed()
