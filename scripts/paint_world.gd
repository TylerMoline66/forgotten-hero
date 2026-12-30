extends Node
## The living painted world's shared state (autoload "PaintWorld").
##
## Everything painted moves on one clock, so the whole frame animates as one
## painting. The mist slows that clock to half speed but never stops it
## (bible, Art direction, Dec 18): misted places feel sluggish, not frozen.
##
## Each frame this sets the global shader uniforms declared in project.godot:
##   paint_time  the painted world's clock (seconds, slowed by the mist)
##   paint_mist  0 = healthy, 1 = fully misted
##   paint_wind  the wind's direction on the ground (x, z)
##   paint_sun   the direction toward the sun, for the hero's painted edge
## and keeps the screen pass that pools color where shapes meet on the camera.
##
## Testing: M on the keyboard (or Back/Select on a controller) fades the mist
## in and out. P toggles the pooling pass, to compare the look and the cost.

const Toon = preload("res://scripts/toon.gd")

const MIST_PACE := 0.5      # how fast things move in full mist (never 0)
const MIST_FADE := 2.5      # seconds to fade fully in or out

var mist := 0.0
var mist_target := 0.0
var wind_angle := 0.65      # radians, on the ground plane
var sun: DirectionalLight3D
var environment: Environment

var _time := 0.0
var _post: MeshInstance3D
var _post_on := true
var _slowed: Array[Node] = []
var _env_base := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not InputMap.has_action("toggle_mist"):
		InputMap.add_action("toggle_mist")
		var k := InputEventKey.new()
		k.physical_keycode = KEY_M
		InputMap.action_add_event("toggle_mist", k)
		var b := InputEventJoypadButton.new()
		b.button_index = JOY_BUTTON_BACK
		InputMap.action_add_event("toggle_mist", b)


## How fast the world moves right now (1 healthy, 0.5 in full mist). Anything
## that animates on its own (particles, idle loops) can scale by this.
func pace() -> float:
	return lerpf(1.0, MIST_PACE, mist)


## Particles and players with a speed_scale move at the mist's pace.
func slow_with_mist(node: Node) -> void:
	_slowed.append(node)


## Called by the level once it has built its light and environment.
func attach(env: Environment, sun_light: DirectionalLight3D) -> void:
	environment = env
	sun = sun_light
	_env_base = {
		"fog_color": env.fog_light_color, "fog_density": env.fog_density,
		"saturation": env.adjustment_saturation, "sun_energy": sun_light.light_energy,
		"ambient": env.ambient_light_color,
	}


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mist"):
		mist_target = 0.0 if mist_target > 0.5 else 1.0
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
		_post_on = not _post_on
		if _post:
			_post.visible = _post_on


func _process(delta: float) -> void:
	mist = move_toward(mist, mist_target, delta / MIST_FADE)
	var p := pace()
	_time += delta * p
	# The wind wanders a little, slowly
	var a := wind_angle + sin(_time * 0.05) * 0.25
	RenderingServer.global_shader_parameter_set("paint_time", _time)
	RenderingServer.global_shader_parameter_set("paint_mist", mist)
	RenderingServer.global_shader_parameter_set("paint_wind", Vector2(cos(a), sin(a)))
	if is_instance_valid(sun):
		RenderingServer.global_shader_parameter_set("paint_sun", sun.global_transform.basis.z.normalized())
	for n in _slowed:
		if is_instance_valid(n):
			n.set("speed_scale", p)
	_update_environment()
	_keep_post_on_camera()


func _update_environment() -> void:
	if environment == null or _env_base.is_empty():
		return
	# A light grey-green hue, not darkness: a little more haze, a little less sun
	environment.fog_light_color = (_env_base.fog_color as Color).lerp(Color(0.76, 0.82, 0.76), mist)
	# thicker in the mist by the same amount everywhere (0.004 -> 0.007 in the
	# village scene), so the valley stays readable at a distance
	environment.fog_density = lerpf(_env_base.fog_density, _env_base.fog_density + 0.003, mist)
	environment.adjustment_saturation = lerpf(_env_base.saturation, 1.0, mist)
	environment.ambient_light_color = (_env_base.ambient as Color).lerp(Color(0.6, 0.64, 0.66), mist * 0.7)
	if is_instance_valid(sun):
		sun.light_energy = lerpf(_env_base.sun_energy, _env_base.sun_energy * 0.85, mist)


## The pooling pass is a full-screen quad that rides on whichever camera is
## current, so it works with the player's camera and any cutscene camera.
func _keep_post_on_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _post == null:
		_post = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		_post.mesh = q
		_post.material_override = Toon.post_material()
		_post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_post.extra_cull_margin = 16384.0
		_post.visible = _post_on
	if _post.get_parent() != cam:
		if _post.get_parent():
			_post.get_parent().remove_child(_post)
		cam.add_child(_post)
		_post.position = Vector3(0, 0, -1)
