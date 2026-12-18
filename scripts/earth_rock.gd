extends Node3D
## One stone ripped out of the earth.
##
##   RISING --> HELD --bend--> FLYING --hit--> LANDED --> crumbles back into the ground
##
## No recall: an earthbender doesn't call stones back, they tear a fresh one
## out of the ground. So the big "payoff" moment is the RISE, built to feel
## like the earth answering you: stomp, freeze-frame, crater, debris, the
## stone bursting up past your hand and snapping into place.

const Toon = preload("res://scripts/toon.gd")
const EarthPatch = preload("res://scripts/earth_patch.gd")

enum State { RISING, HELD, FLYING, LANDED, GONE }

# --- tuning: change these and press F5 to feel the difference ---------------
const RADIUS := 0.42
const RISE_TIME := 0.2           # how fast it bursts up to your hand
const RISE_OVERSHOOT := 2.6      # how far past your hand it pops before settling
const THROW_SPEED := 32.0
const FLY_GRAVITY := 5.0
const LINGER_TIME := 1.4
# The throw's curve. Each element has its own: water bends most, then air,
# earth just a little, fire flies straight. These are earth's.
# Every throw bends a random way: right, left, up, down or anything between.
const CURVE_BEND := 0.04         # how far it bows, as a fraction of the throw distance
const CURVE_MAX := 1.4           # never bow more than this many metres         # how long a landed stone stays before crumbling
const ROCK_COLOR := Color(0.55, 0.42, 0.31)
const DUST_COLOR := Color(0.72, 0.58, 0.42)
const CRATER_COLOR := Color(0.32, 0.23, 0.16)

var state: State = State.RISING
var player: Node3D
var queue_throw := false
var striking := false   # the palm is coming: move in front of it
var velocity := Vector3.ZERO

var _mesh: MeshInstance3D
var _t := 0.0
var _start := Vector3.ZERO
var _spin_axis := Vector3.RIGHT
var _flight_time := 0.0
var _on_path := false
var _path_a := Vector3.ZERO
var _path_c := Vector3.ZERO
var _path_b := Vector3.ZERO
var _path_len := 1.0
var _path_t := 0.0


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	_mesh.mesh = Toon.rock_mesh(RADIUS, randi() % 1000)
	_mesh.material_override = Toon.mat(ROCK_COLOR, true, 0.035, true)
	add_child(_mesh)


func is_held_or_rising() -> bool:
	return state == State.HELD or state == State.RISING


# --- the rise ---------------------------------------------------------------

func raise_from_ground(at: Vector3, ground_y: float) -> void:
	_start = at
	global_position = at
	_t = 0.0
	state = State.RISING
	_spin_axis = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
	var ground := Vector3(at.x, ground_y + 0.03, at.z)
	var patch := EarthPatch.at(get_tree(), ground)
	if patch != null:
		ground.y = patch.call("height_at", ground) + 0.03
	# The crunch: everything lands on the same frame.
	Feel.hitstop(0.05, 0.04)
	Feel.shake(0.3)
	Sfx.play("raise", 0.9)
	Sfx.play("thud", 0.65, -2.0)
	Sfx.play("crack", 0.9, -4.0)
	Feel.dust(get_parent(), ground, DUST_COLOR, 30)
	if patch != null:
		# Real ground: the stone tears out a crater that stays
		patch.call("crater", ground, 0.75, 0.32, 7)
	else:
		_spawn_crater(ground)
	_spawn_debris(ground)


func _spawn_crater(ground: Vector3) -> void:
	var crater := Node3D.new()
	get_parent().add_child(crater)
	crater.global_position = ground
	var hole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 0.75
	cm.height = 0.04
	hole.mesh = cm
	hole.material_override = Toon.mat(CRATER_COLOR, false)
	crater.add_child(hole)
	# Broken lip of earth around the hole
	for i in 7:
		var a := TAU * float(i) / 7.0 + randf_range(-0.2, 0.2)
		var chunk := MeshInstance3D.new()
		chunk.mesh = Toon.rock_mesh(randf_range(0.14, 0.22), randi() % 1000, Vector3(1.0, 0.6, 1.0))
		chunk.material_override = Toon.mat(DUST_COLOR.darkened(0.25), true, 0.015, true)
		chunk.position = Vector3(cos(a) * 0.85, 0.05, sin(a) * 0.85)
		chunk.rotation = Vector3(randf_range(-0.5, 0.5), randf(), randf_range(-0.5, 0.5))
		crater.add_child(chunk)
	crater.scale = Vector3(0.3, 1.0, 0.3)
	var tw := crater.create_tween()
	tw.tween_property(crater, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.5)
	tw.tween_property(crater, "scale", Vector3(0.01, 0.01, 0.01), 0.6)
	tw.tween_callback(crater.queue_free)


func _spawn_debris(ground: Vector3) -> void:
	var p := CPUParticles3D.new()
	var m := BoxMesh.new()
	m.size = Vector3.ONE * 0.09
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ROCK_COLOR.darkened(0.15)
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.material = mat
	p.mesh = m
	p.amount = 22
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 8.0
	p.gravity = Vector3(0, -20.0, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	p.emitting = false
	get_parent().add_child(p)
	p.global_position = ground
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


# --- throw ------------------------------------------------------------------

## Throw toward a point. The stone bows out to the right of the aim line and
## hooks back in, landing exactly where you aimed.
func throw(dir: Vector3, target = null) -> void:
	velocity = dir * THROW_SPEED
	state = State.FLYING
	_flight_time = 0.0
	var tgt: Vector3 = target if target != null else global_position + dir * 40.0
	var d := global_position.distance_to(tgt)
	_on_path = d > 2.0
	if _on_path:
		var side := dir.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
		var up := side.cross(dir).normalized()
		var angle := randf() * TAU
		var bend := side * cos(angle) + up * sin(angle)
		if bend.y < 0.0:
			bend.y *= 0.5  # downward bends are gentler so they don't dig into the ground
		_path_a = global_position
		_path_b = tgt
		var mid := (_path_a + _path_b) * 0.5
		_path_c = mid + bend * minf(d * CURVE_BEND * 2.0, CURVE_MAX * 2.0)
		_path_c.y = maxf(_path_c.y, mid.y - 0.5)
		_path_len = 0.0
		var prev := _path_a
		for i in range(1, 11):
			var p := _bezier(float(i) / 10.0)
			_path_len += prev.distance_to(p)
			prev = p
		_path_t = 0.0
	var axis := Vector3.UP.cross(dir)
	_spin_axis = axis.normalized() if axis.length() > 0.01 else Vector3.RIGHT
	Feel.shake(0.2)
	Feel.rumble(0.25, 0.65, 0.12)
	Sfx.play("whoosh", 1.2)
	player.call("on_rock_released", self)


# --- per-frame ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	match state:
		State.RISING:
			_t += delta / RISE_TIME
			var target: Vector3 = player.call("hold_point")
			var e := _ease_out_back(minf(_t, 1.0))
			global_position = _start.lerp(target, e)
			rotate(_spin_axis, 12.0 * delta)
			# Stretch on the way up, squash when it snaps into place
			_mesh.scale = Vector3(0.85, 1.25, 0.85) if _t < 0.6 else Vector3.ONE
			if _t >= 1.0:
				_settle()
		State.HELD:
			var bob := Vector3(0, sin(Time.get_ticks_msec() * 0.004) * 0.06, 0)
			var hp: Vector3 = player.call("strike_point") if striking else player.call("hold_point") + bob
			global_position = global_position.lerp(hp, 1.0 - exp(-(30.0 if striking else 20.0) * delta))
			rotate(_spin_axis, 0.8 * delta)
		State.FLYING:
			_fly(delta)


func _settle() -> void:
	state = State.HELD
	_mesh.scale = Vector3(1.2, 0.8, 1.2)
	var tw := create_tween()
	tw.tween_property(_mesh, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Feel.shake(0.15)
	Feel.rumble(0.3, 0.4, 0.08)
	Sfx.play("catch", 1.2, -4.0)
	if queue_throw:
		queue_throw = false
		player.call("palm_strike")


func _fly(delta: float) -> void:
	_flight_time += delta
	var from := global_position
	var to: Vector3
	if _on_path:
		_path_t += THROW_SPEED * delta / maxf(_path_len, 0.01)
		if _path_t >= 1.0:
			# Past the aim point: carry on with the curve's final direction
			_on_path = false
			to = _path_b
			velocity = (_path_b - _path_c).normalized() * THROW_SPEED
		else:
			to = _bezier(_path_t)
			velocity = (to - from) / maxf(delta, 0.0001)
	else:
		velocity.y -= FLY_GRAVITY * delta * (1.0 + _flight_time * 2.0)
		to = from + velocity * delta
	var motion := to - from
	if motion.length() < 0.0001:
		return
	var q := PhysicsRayQueryParameters3D.create(from, to + motion.normalized() * RADIUS, 1 | 8)
	q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		rotate(_spin_axis, 14.0 * delta)
		if global_position.y < -30.0 or _flight_time > 6.0:
			queue_free()
		return
	var col: Object = hit["collider"]
	if col.is_in_group("breakable"):
		col.call("shatter", velocity.normalized())
		Feel.hitstop(0.05)
		Feel.shake(0.35)
		Feel.rumble(0.5, 0.8, 0.15)
		velocity *= 0.7
		global_position = to
		return
	if col.is_in_group("wall_gap"):
		col.call("fill")
		state = State.GONE
		queue_free()
		return
	_impact(hit["position"], hit["normal"])


func _impact(pos: Vector3, normal: Vector3) -> void:
	global_position = pos + normal * RADIUS * 0.55
	velocity = Vector3.ZERO
	state = State.LANDED
	var k := clampf(1.0 - pos.distance_to(player.global_position) / 40.0, 0.3, 1.0)
	Feel.hitstop(0.07)
	Feel.shake(0.5 * k)
	Feel.smack(k)
	var patch := EarthPatch.at(get_tree(), pos)
	if patch != null:
		patch.call("crater", pos, 0.55, 0.18, 4, normal)
	Sfx.play("thud")
	Sfx.play("crack", 0.8, -6.0)
	Feel.dust(get_parent(), pos, DUST_COLOR, 26)
	_mesh.scale = Vector3(1.25, 0.75, 1.25)
	var tw := create_tween()
	tw.tween_property(_mesh, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(LINGER_TIME)
	tw.tween_callback(_crumble)


## The stone sinks back into the earth it came from.
func _crumble() -> void:
	state = State.GONE
	Feel.dust(get_parent(), global_position, DUST_COLOR, 12)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_mesh, "scale", Vector3(1.3, 0.05, 1.3), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "global_position:y", global_position.y - RADIUS, 0.4)
	tw.chain().tween_callback(queue_free)


# --- math ---------------------------------------------------------------------

func _bezier(t: float) -> Vector3:
	return _path_a.lerp(_path_c, t).lerp(_path_c.lerp(_path_b, t), t)


func _ease_out_back(x: float) -> float:
	var c1 := RISE_OVERSHOOT
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)
