extends Node
## "Game feel" toolkit: hit-pause, camera shake, controller rumble, dust.
## Everything that makes a hit feel heavy goes through here.

signal shake_requested(amount: float)

var _hitstop_active := false


## Freeze the game for a split second on impact (the "crunch").
func hitstop(duration: float = 0.07, time_scale: float = 0.05) -> void:
	if _hitstop_active:
		return
	_hitstop_active = true
	Engine.time_scale = time_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop_active = false


## Add camera trauma (0..1). The camera turns this into shake.
func shake(amount: float) -> void:
	shake_requested.emit(amount)


## Rumble every connected controller.
func rumble(weak: float, strong: float, duration: float) -> void:
	for device in Input.get_connected_joypads():
		Input.start_joy_vibration(device, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)


## A one-shot puff of chunky dust.
func dust(parent: Node, pos: Vector3, color: Color, amount: int = 16) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.1
	m.height = 0.2
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.material = mat
	p.mesh = m
	p.amount = maxi(amount, 1)
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -7.0, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.7
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = curve
	p.emitting = false
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


## The small vibration before the smack: a low buzz on the light motor that
## builds while you wind up. Runs on real time, so hit-pause doesn't stretch it.
var _build_id := 0

func rumble_build(duration: float, from: float = 0.06, to: float = 0.35) -> void:
	_build_id += 1
	var id := _build_id
	var steps := maxi(int(duration / 0.04), 1)
	for s in steps:
		if id != _build_id:
			return  # the smack (or a newer build) took over
		var t := float(s) / steps
		rumble(lerpf(from, to, t * t), 0.0, 0.06)
		await get_tree().create_timer(0.04, true, false, true).timeout


## The smack: a hard spike on both motors, then a short low tail as the
## ground settles. `power` 0..1.
func smack(power: float = 1.0) -> void:
	_build_id += 1
	rumble(0.8 * power, 1.0 * power, 0.12)
	await get_tree().create_timer(0.12, true, false, true).timeout
	rumble(0.35 * power, 0.0, 0.22)
