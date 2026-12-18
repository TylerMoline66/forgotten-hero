extends CharacterBody3D
## The young earthbender: third-person movement, over-the-shoulder camera,
## and the boulder loop (rip a stone from the ground -> throw -> rip the next).

const CharacterModel = preload("res://scripts/character_model.gd")
const EarthRock = preload("res://scripts/earth_rock.gd")
const EarthPatch = preload("res://scripts/earth_patch.gd")
const CharacterAnim = preload("res://scripts/character_anim.gd")
const Melee = preload("res://scripts/melee.gd")
const Scarf = preload("res://scripts/scarf.gd")
const HeroModel = preload("res://scripts/hero_model.gd")

# --- tuning -----------------------------------------------------------------
# false = use the old code-built capsule character instead of models/hero.glb
const USE_HERO_MODEL := true

const SPEED := 5.5
const AIM_SPEED_MULT := 0.55
const ACCEL := 12.0
const JUMP_VELOCITY := 5.2
const GRAVITY := 16.0
const STICK_LOOK_SPEED := 2.6
const MOUSE_SENS := 0.0025
const BASE_FOV := 70.0
const TALK_RANGE := 2.6
const AIM_SPRING := 2.4          # camera distance while aiming (LT)
const AIM_SHOULDER := 0.8        # how far right the camera sits while aiming

# --- the stomp: knee up, slam down, the earth answers ----------------------------
const STOMP_SLAM_TIME := 0.25    # when the foot hits the ground and the stone tears free
const STOMP_LOCK_AFTER := 0.12   # you stay planted this long after the slam

# Keyframes: [time, pose, ease]. "out" = burst then settle, "in" = accelerate into it.
const STOMP_KEYS := [
	[0.0, {}],
	# Lift: right knee high, arms coil down and back by the hips, gathering
	[0.15, {
		"hip_r": Vector3(1.45, 0, 0.1), "knee_r": Vector3(-1.7, 0, 0), "ankle_r": Vector3(0.4, 0, 0),
		"hip_l": Vector3(0.05, 0, 0), "knee_l": Vector3(-0.25, 0, 0), "ankle_l": Vector3(0.2, 0, 0),
		"spine": Vector3(0.05, 0, 0), "neck": Vector3(0.1, 0, 0),
		"shoulder_l": Vector3(-0.35, 0, -0.3), "elbow_l": Vector3(0.9, 0, 0),
		"shoulder_r": Vector3(-0.35, 0, 0.3), "elbow_r": Vector3(0.9, 0, 0),
		"hips_y": 0.02,
	}, "out"],
	# Peak: fully coiled, a beat of anticipation at the top
	[0.2, {
		"hip_r": Vector3(1.55, 0, 0.1), "knee_r": Vector3(-1.75, 0, 0), "ankle_r": Vector3(0.45, 0, 0),
		"hip_l": Vector3(0.05, 0, 0), "knee_l": Vector3(-0.3, 0, 0), "ankle_l": Vector3(0.22, 0, 0),
		"spine": Vector3(0.0, 0, 0), "neck": Vector3(0.15, 0, 0),
		"shoulder_l": Vector3(-0.55, 0, -0.35), "elbow_l": Vector3(1.15, 0, 0),
		"shoulder_r": Vector3(-0.55, 0, 0.35), "elbow_r": Vector3(1.15, 0, 0),
		"hips_y": 0.02,
	}],
	# SLAM: foot drives down into a deep wide stance, fists already heaving up
	[STOMP_SLAM_TIME, {
		"hip_r": Vector3(0.45, 0, 0.05), "knee_r": Vector3(-0.55, 0, 0), "ankle_r": Vector3(0.1, 0, 0),
		"hip_l": Vector3(-0.25, 0, -0.05), "knee_l": Vector3(-0.55, 0, 0), "ankle_l": Vector3(0.8, 0, 0),
		"spine": Vector3(-0.25, 0, 0), "neck": Vector3(0.1, 0, 0),
		"shoulder_l": Vector3(0.9, 0, -0.3), "elbow_l": Vector3(1.35, 0, 0),
		"shoulder_r": Vector3(0.9, 0, 0.3), "elbow_r": Vector3(1.35, 0, 0),
		"hips_y": -0.16,
	}, "in"],
	# HEAVE: arms drive overhead, chest lifts, eyes follow the stone up
	[0.38, {
		"hip_r": Vector3(0.45, 0, 0.05), "knee_r": Vector3(-0.45, 0, 0), "ankle_r": Vector3(0.0, 0, 0),
		"hip_l": Vector3(-0.25, 0, -0.05), "knee_l": Vector3(-0.45, 0, 0), "ankle_l": Vector3(0.7, 0, 0),
		"spine": Vector3(0.12, 0, 0), "neck": Vector3(-0.25, 0, 0),
		"shoulder_l": Vector3(2.4, 0, -0.35), "elbow_l": Vector3(0.45, 0, 0),
		"shoulder_r": Vector3(2.4, 0, 0.35), "elbow_r": Vector3(0.45, 0, 0),
		"hips_y": -0.09,
	}, "out"],
	# Bring it down into the holding guard
	[0.65, {
		"hip_r": Vector3(0.12, 0, 0.02), "knee_r": Vector3(-0.2, 0, 0), "ankle_r": Vector3(0.05, 0, 0),
		"hip_l": Vector3(-0.08, 0, -0.02), "knee_l": Vector3(-0.2, 0, 0), "ankle_l": Vector3(0.3, 0, 0),
		"spine": Vector3(-0.05, -0.15, 0), "neck": Vector3(0.0, 0, 0),
		"shoulder_l": Vector3(0.55, 0, -0.2), "elbow_l": Vector3(1.15, 0, 0),
		"shoulder_r": Vector3(1.35, 0, 0.25), "elbow_r": Vector3(0.35, 0, 0),
		"hips_y": -0.03,
	}],
]

# The palm strike (shotei): pull the hand back to the chest, then drive the open
# palm straight out, fingers up, and the stone launches off it.
const PALM_HIT_TIME := 0.12
const PALM := Vector3(0, 1.5708, 1.5708)   # wrist turned so the palm faces forward
const PALM_KEYS := [
	[0.0, {
		"shoulder_r": Vector3(1.95, 0, 0.75), "elbow_r": Vector3(0.5, 0, 0),
		"shoulder_l": Vector3(0.9, 0, -0.15), "elbow_l": Vector3(1.2, 0, 0),
		"spine": Vector3(0.04, -0.1, 0),
	}],
	# Chamber: palm drawn back by the chest, chest wound to the right, lead hand out
	[0.07, {
		"shoulder_r": Vector3(0.35, 0, 0.3), "elbow_r": Vector3(2.0, 0, 0), "hand_r": PALM,
		"shoulder_l": Vector3(1.2, 0, -0.1), "elbow_l": Vector3(0.6, 0, 0),
		"spine": Vector3(-0.05, -0.35, 0),
		"knee_l": Vector3(-0.2, 0, 0), "knee_r": Vector3(-0.2, 0, 0), "hips_y": -0.05,
	}, "out"],
	# Strike: arm locks straight, palm first, front stance, the other fist to the hip
	[PALM_HIT_TIME, {
		"shoulder_r": Vector3(1.5, 0, 0.08), "elbow_r": Vector3(0.02, 0, 0), "hand_r": PALM,
		"shoulder_l": Vector3(-0.45, 0, -0.15), "elbow_l": Vector3(1.7, 0, 0),
		"spine": Vector3(-0.15, 0.42, 0), "neck": Vector3(0.0, -0.35, 0),
		"hip_l": Vector3(0.5, 0, -0.03), "knee_l": Vector3(-0.62, 0, 0), "ankle_l": Vector3(0.12, 0, 0),
		"hip_r": Vector3(-0.4, 0, 0.03), "knee_r": Vector3(-0.06, 0, 0), "ankle_r": Vector3(0.46, 0, 0),
		"hips_y": -0.12,
	}, "out"],
	# Kime: hold the strike for a beat
	[0.22, {
		"shoulder_r": Vector3(1.5, 0, 0.08), "elbow_r": Vector3(0.02, 0, 0), "hand_r": PALM,
		"shoulder_l": Vector3(-0.45, 0, -0.15), "elbow_l": Vector3(1.7, 0, 0),
		"spine": Vector3(-0.15, 0.42, 0), "neck": Vector3(0.0, -0.35, 0),
		"hip_l": Vector3(0.5, 0, -0.03), "knee_l": Vector3(-0.62, 0, 0), "ankle_l": Vector3(0.12, 0, 0),
		"hip_r": Vector3(-0.4, 0, 0.03), "knee_r": Vector3(-0.06, 0, 0), "ankle_r": Vector3(0.46, 0, 0),
		"hips_y": -0.12,
	}],
	[0.48, {
		"shoulder_r": Vector3(0.3, 0, 0.1), "elbow_r": Vector3(0.4, 0, 0),
		"shoulder_l": Vector3(0.1, 0, -0.1), "elbow_l": Vector3(0.4, 0, 0),
		"spine": Vector3(0.0, 0.05, 0),
	}],
]

var yaw := 0.0
var pitch := -0.25

var visual: Node3D
var rock: EarthRock = null  # the stone you're raising or holding
var camera: Camera3D
var _cam_yaw: Node3D
var _cam_pitch: Node3D
var _spring: SpringArm3D
var _trauma := 0.0
var _facing := 0.0
var _nearest_npc: Node = null
var _pose_tween: Tween
var _fov_tween: Tween
var _anim: CharacterAnim
var _stomping := false
var _queued_throw := false
var melee: Melee
var _push := Vector3.ZERO
var _step_t := 0.0
var _striking := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)

	visual = _build_body()
	add_child(visual)
	_anim = CharacterAnim.new()
	add_child(_anim)
	_anim.setup(visual)
	_anim.max_speed = SPEED
	melee = Melee.new()
	add_child(melee)
	melee.setup(self, _anim, visual)
	# The rigged model has its own scarf; the placeholder gets the cloth one
	if not (visual is HeroModel):
		var scarf := Scarf.new()
		scarf.neck = visual.get_meta("joints")["neck"]
		scarf.body = visual
		add_child(scarf)
	_facing = yaw
	visual.rotation.y = _facing

	_build_camera()
	Feel.shake_requested.connect(_on_shake)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The rigged hero model (models/hero.glb), or the code-built placeholder if
## it's switched off or can't be loaded.
func _build_body() -> Node3D:
	if USE_HERO_MODEL:
		var hero := HeroModel.new()
		if hero.load_model():
			return hero
		hero.free()
		push_warning("Falling back to the placeholder character")
	return CharacterModel.build({
		"tunic": Color(0.08, 0.6, 0.42),
		"pants": Color(0.16, 0.26, 0.58),
		"skin": Color(0.93, 0.66, 0.45),
		"hair": Color(0.14, 0.09, 0.08),
		"sash": Color(1.0, 0.74, 0.16),
		"band": Color(0.86, 0.2, 0.14),
		"wrap": Color(0.95, 0.88, 0.7),
		"shoe": Color(0.45, 0.26, 0.14),
	})


func _build_camera() -> void:
	_cam_yaw = Node3D.new()
	_cam_yaw.top_level = true
	add_child(_cam_yaw)
	_cam_yaw.global_position = global_position
	_cam_pitch = Node3D.new()
	_cam_pitch.position = Vector3(0, 1.55, 0)
	_cam_yaw.add_child(_cam_pitch)
	_spring = SpringArm3D.new()
	_spring.spring_length = 4.0
	_spring.margin = 0.2
	_spring.collision_mask = 1
	_spring.position = Vector3(0.65, 0.1, 0)
	_cam_pitch.add_child(_spring)
	_spring.add_excluded_object(get_rid())
	camera = Camera3D.new()
	camera.fov = BASE_FOV
	camera.current = true
	_spring.add_child(camera)


func _unhandled_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= mm.relative.x * MOUSE_SENS
		pitch = clampf(pitch - mm.relative.y * MOUSE_SENS, -1.1, 0.6)
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	var talking: bool = Hud.is_dialogue_open()

	# Look
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	yaw -= look.x * STICK_LOOK_SPEED * delta
	pitch = clampf(pitch - look.y * STICK_LOOK_SPEED * 0.7 * delta, -1.1, 0.6)

	# Move
	var input := Vector2.ZERO
	var planted := _stomping or melee.busy
	if not talking and not planted:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)
	var aiming := rock != null and is_instance_valid(rock) and rock.is_held_or_rising()
	var speed := SPEED * (AIM_SPEED_MULT if aiming else 1.0) * (0.85 if melee.armored else 1.0)
	var blend := 1.0 - exp(-ACCEL * delta)
	velocity.x = lerpf(velocity.x, dir.x * speed, blend)
	velocity.z = lerpf(velocity.z, dir.z * speed, blend)
	# A short step forward with each punch
	if _push.length() > 0.01:
		velocity.x = _push.x
		velocity.z = _push.z
		_push = _push.lerp(Vector3.ZERO, 1.0 - exp(-14.0 * delta))
	if is_on_floor():
		if not talking and not planted and _nearest_npc == null and Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	# Face where you move, or where you aim while holding a stone
	if aiming or planted or Input.is_action_pressed("aim"):
		_facing = yaw
	elif dir.length() > 0.1:
		_facing = atan2(-dir.x, -dir.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, _facing, 1.0 - exp(-12.0 * delta))

	# Armored, every footstep thuds into the ground
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	if melee.armored and is_on_floor() and ground_speed > 1.0 and not planted:
		_step_t += ground_speed * delta
		if _step_t > 0.85:
			_step_t = 0.0
			Sfx.play("thud", randf_range(0.55, 0.7), -12.0)
			Feel.rumble(0.25, 0.1, 0.05)
			Feel.shake(0.04)
			Feel.dust(get_parent(), global_position + Vector3(0, 0.05, 0), Color(0.72, 0.58, 0.42), 4)
			var patch := EarthPatch.at(get_tree(), global_position)
			if patch != null:
				patch.call("thump", global_position, 0.6)

	# Feed the animator
	_anim.speed = Vector2(velocity.x, velocity.z).length()
	_anim.grounded = is_on_floor()
	_anim.holding = aiming

	# Bending and fighting
	if not talking:
		if Input.is_action_just_pressed("bend") and not melee.busy:
			_on_bend()
		if Input.is_action_just_pressed("armor") and not _stomping:
			melee.toggle_armor()
		for attack in ["light", "heavy"]:
			if Input.is_action_just_pressed(attack) and not _stomping:
				if aiming and rock.state == EarthRock.State.HELD:
					_on_bend()  # punching while holding a stone launches it
				elif not aiming:
					melee.call(attack)

	# Talking
	_update_nearest_npc()
	if Input.is_action_just_pressed("interact"):
		if talking:
			Hud.advance_dialogue()
		elif _nearest_npc != null:
			_nearest_npc.call("talk", self)

	Hud.show_crosshair(rock != null and is_instance_valid(rock) and rock.state == EarthRock.State.HELD)


func _process(delta: float) -> void:
	_cam_yaw.global_position = _cam_yaw.global_position.lerp(global_position, 1.0 - exp(-15.0 * delta))
	_cam_yaw.rotation.y = yaw
	_cam_pitch.rotation.x = pitch
	var aim_held := Input.is_action_pressed("aim")
	var k := 1.0 - exp(-10.0 * delta)
	_spring.spring_length = lerpf(_spring.spring_length, AIM_SPRING if aim_held else 4.0, k)
	_spring.position.x = lerpf(_spring.position.x, AIM_SHOULDER if aim_held else 0.65, k)
	var s := _trauma * _trauma
	camera.h_offset = randf_range(-1.0, 1.0) * 0.22 * s
	camera.v_offset = randf_range(-1.0, 1.0) * 0.22 * s
	_trauma = maxf(_trauma - delta * 1.8, 0.0)


func _on_bend() -> void:
	if rock == null or not is_instance_valid(rock):
		if _stomping:
			_queued_throw = true  # pressed again mid-stomp: throw as soon as it's up
			return
		if not is_on_floor():
			return  # you need your feet on the earth to bend it
		_start_stomp()
	elif rock.state == EarthRock.State.HELD:
		palm_strike()
	elif rock.state == EarthRock.State.RISING:
		rock.queue_throw = true


func _start_stomp() -> void:
	_stomping = true
	_queued_throw = false
	_anim.play(STOMP_KEYS, {STOMP_SLAM_TIME: _on_stomp_slam}, 0.04, 0.18)
	# The wind-up: the earth starts to groan as the knee comes up
	Sfx.play("gather", 1.0, -6.0)
	# The small vibration before the smack: a low buzz that builds as the knee
	# rises, and the ground where the stone will come up starts to tremble.
	Feel.rumble_build(STOMP_SLAM_TIME, 0.06, 0.4)
	Feel.shake(0.04)
	var spot := _ground_spawn_point()
	var patch := EarthPatch.at(get_tree(), spot)
	if patch != null:
		patch.call("tremor", spot, 1.1, STOMP_SLAM_TIME, 1.0)


## The foot hits the ground. Everything lands on this one frame.
func _on_stomp_slam() -> void:
	if not is_inside_tree():
		return
	var foot := global_position + forward() * 0.35 + right() * 0.25
	Sfx.play("stomp")
	Feel.shake(0.35)
	Feel.smack(1.0)
	Feel.dust(get_parent(), foot + Vector3(0, 0.05, 0), Color(0.72, 0.58, 0.42), 14)
	stomp()
	_fov_kick(4.0)
	rock = EarthRock.new()
	rock.player = self
	get_parent().add_child(rock)
	rock.raise_from_ground(_ground_spawn_point(), global_position.y)
	if _queued_throw:
		rock.queue_throw = true
		_queued_throw = false
	get_tree().create_timer(STOMP_LOCK_AFTER).timeout.connect(func() -> void: _stomping = false)


## Called by the stone once it leaves your hands, so you can raise the next one.
func on_rock_released(released: Node) -> void:
	if released == rock:
		rock = null


func _update_nearest_npc() -> void:
	var best: Node = null
	var best_d := TALK_RANGE
	for npc in get_tree().get_nodes_in_group("npc"):
		var d := global_position.distance_to((npc as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = npc
	_nearest_npc = best
	if best != null and not Hud.is_dialogue_open():
		Hud.show_prompt("Talk to %s   [A / Cross / E]" % best.get("display_name"))
	else:
		Hud.hide_prompt()


# --- helpers used by the stone ---------------------------------------------

func forward() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, yaw)


func right() -> Vector3:
	return Vector3(1, 0, 0).rotated(Vector3.UP, yaw)


## Where the stone floats while you hold it: up and out over the right
## shoulder, on a diagonal, so it never blocks the reticle.
## (Tune here: up, forward, right, in metres.)
const HOLD_UP := 1.8
const HOLD_FORWARD := 0.3
const HOLD_RIGHT := 1.2


func hold_point() -> Vector3:
	return global_position + Vector3(0, HOLD_UP, 0) + forward() * HOLD_FORWARD + right() * HOLD_RIGHT


## A quick step forward, used by punches.
func lunge_step(dist: float) -> void:
	_push = forward() * dist / 0.07


func _ground_spawn_point() -> Vector3:
	var p := global_position + forward() * 1.5 + right() * 0.4
	p.y = global_position.y - 0.7
	return p


## Aim at whatever is under the center of the screen.
func aim_direction(from: Vector3) -> Vector3:
	return (aim_point() - from).normalized()


## The point in the world under the center of the screen.
func aim_point() -> Vector3:
	var center := get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(center)
	var normal := camera.project_ray_normal(center)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + normal * 80.0, 1 | 8)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var target: Vector3 = origin + normal * 80.0
	if not hit.is_empty():
		target = hit["position"]
	return target


# --- body language ---------------------------------------------------------

## A quick squash of the whole body on the slam.
func stomp() -> void:
	_pose(Vector3(1.08, 0.9, 1.08), Vector3.ZERO, 0.06, 0.2)


func lunge() -> void:
	_pose(Vector3(0.97, 1.03, 1.03), forward() * 0.22, 0.05, 0.22)
	_fov_kick(6.0)


## Pull back and palm-strike the held stone out toward the reticle.
func palm_strike() -> void:
	if _striking or rock == null or not is_instance_valid(rock):
		return
	_striking = true
	rock.striking = true
	_anim.play(PALM_KEYS, {PALM_HIT_TIME: _on_palm_hit}, 0.02, 0.15)
	Sfx.play("whoosh", 1.5, -12.0)


func _on_palm_hit() -> void:
	_striking = false
	if rock == null or not is_instance_valid(rock) or rock.state != EarthRock.State.HELD:
		return
	Sfx.play("catch", 1.5, -2.0)
	Feel.hitstop(0.04)
	rock.throw(aim_direction(rock.global_position), aim_point())
	lunge()
	lunge_step(0.25)


## Where the stone waits to be struck: right in front of the palm.
func strike_point() -> Vector3:
	return global_position + Vector3(0, 1.38, 0) + forward() * 1.2 + right() * 0.2


func recoil() -> void:
	_pose(Vector3(1.08, 0.9, 1.08), -forward() * 0.22, 0.04, 0.25)
	_fov_kick(-3.0)


func _pose(scale_to: Vector3, offset: Vector3, hit_time: float, settle_time: float) -> void:
	if _pose_tween:
		_pose_tween.kill()
	visual.scale = scale_to
	visual.position = offset
	_pose_tween = create_tween().set_parallel(true)
	_pose_tween.tween_property(visual, "scale", Vector3.ONE, settle_time).set_delay(hit_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pose_tween.tween_property(visual, "position", Vector3.ZERO, settle_time).set_delay(hit_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _fov_kick(amount: float) -> void:
	if _fov_tween:
		_fov_tween.kill()
	camera.fov = BASE_FOV + amount
	_fov_tween = create_tween()
	_fov_tween.tween_property(camera, "fov", BASE_FOV, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)
