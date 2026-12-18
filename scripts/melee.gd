extends Node
## Earth melee, built on karate: stone armor, a three-hit light combo and a
## heavy hammer fist.
##
##   RB ... armor up / down. Sink into a horse stance, fists chambered at the
##          hips, and the earth tears free and crawls up your legs and arms.
##   X .... light combo: reverse punch, lunge punch, front kick.
##   Y .... heavy: both fists overhead, then a straight-armed hammer fist.
##
## Every strike snaps to full extension and holds for a beat (kime) before
## returning to guard. Pressing X or Y unarmored armors you up first.

const Toon = preload("res://scripts/toon.gd")
const EarthPatch = preload("res://scripts/earth_patch.gd")

# --- tuning ---------------------------------------------------------------------
const LIGHT_DAMAGE := 1
const HEAVY_DAMAGE := 3
const PUNCH_REACH := 1.25          # metres in front of you the punch lands
const KICK_REACH := 1.35
const HEAVY_REACH := 1.3
const STRIKE_RADIUS := 0.6
const HEAVY_RADIUS := 1.1
const COMBO_WINDOW := 0.5          # seconds after a strike to keep the combo going
const ROCK_COLOR := Color(0.55, 0.42, 0.31)
const DUST := Color(0.72, 0.58, 0.42)

# --- poses --------------------------------------------------------------------
# Karate guard: lead (left) hand out, rear fist chambered by the chest.
const GUARD := {
	"shoulder_l": Vector3(1.15, 0, -0.08), "elbow_l": Vector3(0.85, 0, 0),
	"shoulder_r": Vector3(0.55, 0, 0.25), "elbow_r": Vector3(1.95, 0, 0),
	"spine": Vector3(-0.08, 0.12, 0),
}

# Front stance (zenkutsu-dachi), left foot forward: deep front knee, straight back leg.
const FRONT_L := {
	"hip_l": Vector3(0.5, 0, -0.03), "knee_l": Vector3(-0.62, 0, 0), "ankle_l": Vector3(0.12, 0, 0),
	"hip_r": Vector3(-0.4, 0, 0.03), "knee_r": Vector3(-0.06, 0, 0), "ankle_r": Vector3(0.46, 0, 0),
	"hips_y": -0.13,
}

const FRONT_R := {
	"hip_r": Vector3(0.5, 0, 0.03), "knee_r": Vector3(-0.62, 0, 0), "ankle_r": Vector3(0.12, 0, 0),
	"hip_l": Vector3(-0.4, 0, -0.03), "knee_l": Vector3(-0.06, 0, 0), "ankle_l": Vector3(0.46, 0, 0),
	"hips_y": -0.13,
}

# Horse stance (kiba-dachi): low, knees out, rooted to the ground.
const HORSE := {
	"hip_l": Vector3(0.35, 0, -0.2), "knee_l": Vector3(-0.75, 0, 0), "ankle_l": Vector3(0.4, 0, 0.2),
	"hip_r": Vector3(0.35, 0, 0.2), "knee_r": Vector3(-0.75, 0, 0), "ankle_r": Vector3(0.4, 0, -0.2),
	"hips_y": -0.2,
}

var player: CharacterBody3D
var anim: Node
var armored := false
var busy := false               # true while a strike is playing: you're planted

var _joints: Dictionary
var _chunks: Array[Node3D] = []
var _combo := 0
var _queued := ""
var _since_swing := 99.0
var _swing_end := 0.0
var _rock_mat: Material


static func _pose(parts: Array) -> Dictionary:
	var out := {}
	for p in parts:
		out.merge(p, true)
	return out


func setup(p: CharacterBody3D, a: Node, rig: Node3D) -> void:
	player = p
	anim = a
	_joints = rig.get_meta("joints")
	_rock_mat = Toon.mat(ROCK_COLOR, true, 0.012, true)


func _process(delta: float) -> void:
	_since_swing += delta
	if busy and _since_swing >= _swing_end:
		busy = false
		if _queued != "":
			var q := _queued
			_queued = ""
			if q == "light":
				light()
			else:
				heavy()
	if not busy and _since_swing > COMBO_WINDOW + _swing_end:
		_combo = 0
	anim.set("guarding", armored and not busy)


# --- armor ------------------------------------------------------------------------

func toggle_armor() -> void:
	if busy:
		return
	if armored:
		_armor_down()
	else:
		_armor_up()


func _armor_up() -> void:
	armored = true
	var chamber := {
		"shoulder_l": Vector3(-0.45, 0, -0.2), "elbow_l": Vector3(1.75, 0, 0),
		"shoulder_r": Vector3(-0.45, 0, 0.2), "elbow_r": Vector3(1.75, 0, 0),
		"spine": Vector3(0.05, 0, 0), "neck": Vector3(0.1, 0, 0),
	}
	var lift := {
		"shoulder_l": Vector3(0.95, 0, -0.3), "elbow_l": Vector3(1.0, 0, 0),
		"shoulder_r": Vector3(0.95, 0, 0.3), "elbow_r": Vector3(1.0, 0, 0),
		"spine": Vector3(0.0, 0, 0), "neck": Vector3(0.0, 0, 0),
	}
	var keys := [
		[0.0, {}],
		# Drop into a horse stance, fists chambered at the hips
		[0.18, _pose([HORSE, chamber]), "in"],
		# Palms rise slowly, lifting the earth up with them
		[0.55, _pose([HORSE, lift])],
		# Clench, and snap up into guard
		[0.68, _pose([{"hips_y": -0.05}, GUARD]), "out"],
		[0.85, GUARD],
	]
	_start_swing(keys, {0.18: _on_armor_root, 0.2: _launch_leg_chunks, 0.32: _launch_arm_chunks, 0.68: _on_armor_lock}, 0.8)


## The stance hits the ground.
func _on_armor_root() -> void:
	var patch := EarthPatch.at(get_tree(), player.global_position)
	if patch != null:
		patch.call("thump", player.global_position, 1.6)
	Sfx.play("stomp", 1.25, -3.0)
	Sfx.play("gather", 0.8, -4.0)
	Feel.shake(0.25)
	Feel.rumble(0.7, 0.6, 0.18)
	var pos := player.global_position + Vector3(0, 0.05, 0)
	for i in 6:
		var a := TAU * i / 6.0
		Feel.dust(player.get_parent(), pos + Vector3(cos(a), 0, sin(a)) * 0.7, DUST, 6)


const LEG_SPOTS := [
	["knee_l", Vector3(0, -0.06, -0.04), 0.06], ["knee_l", Vector3(0.02, -0.16, -0.035), 0.055],
	["knee_l", Vector3(-0.02, -0.26, -0.03), 0.05], ["knee_l", Vector3(0, -0.34, -0.02), 0.05],
	["knee_r", Vector3(0, -0.06, -0.04), 0.06], ["knee_r", Vector3(-0.02, -0.16, -0.035), 0.055],
	["knee_r", Vector3(0.02, -0.26, -0.03), 0.05], ["knee_r", Vector3(0, -0.34, -0.02), 0.05],
]

const ARM_SPOTS := [
	["elbow_l", Vector3(0, -0.08, 0), 0.05], ["elbow_l", Vector3(0.02, -0.16, -0.02), 0.05],
	["elbow_l", Vector3(-0.02, -0.21, 0.02), 0.048], ["elbow_l", Vector3(0, -0.31, 0), 0.07],
	["elbow_l", Vector3(0, -0.36, -0.025), 0.055],
	["elbow_r", Vector3(0, -0.08, 0), 0.05], ["elbow_r", Vector3(-0.02, -0.16, -0.02), 0.05],
	["elbow_r", Vector3(0.02, -0.21, 0.02), 0.048], ["elbow_r", Vector3(0, -0.31, 0), 0.07],
	["elbow_r", Vector3(0, -0.36, -0.025), 0.055],
]


func _launch_leg_chunks() -> void:
	for i in LEG_SPOTS.size():
		_launch_chunk(LEG_SPOTS[i], i * 0.022, 0.16, i)


func _launch_arm_chunks() -> void:
	for i in ARM_SPOTS.size():
		_launch_chunk(ARM_SPOTS[i], i * 0.022, 0.24, 20 + i)


## Tear a chunk out of the ground and send it up the body to its spot.
func _launch_chunk(spot: Array, delay: float, duration: float, seed_value: int) -> void:
	var joint: Node3D = _joints[spot[0]]
	var target: Vector3 = spot[1]
	var c := MeshInstance3D.new()
	c.mesh = Toon.rock_mesh(spot[2], 40 + seed_value, Vector3(1.0, 1.25, 1.0))
	c.material_override = _rock_mat
	player.get_parent().add_child(c)
	var a := randf() * TAU
	var start := player.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(0.5, 0.9) + Vector3(0, 0.02, 0)
	c.global_position = start
	c.scale = Vector3.ONE * 0.3
	c.visible = false
	_chunks.append(c)
	var tw := c.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(_reveal_chunk.bind(c, start))
	tw.tween_method(_fly_chunk.bind(c, start, joint, target), 0.0, 1.0, duration)
	tw.tween_callback(_attach_chunk.bind(c, joint, target))


func _reveal_chunk(c: Node3D, start: Vector3) -> void:
	c.visible = true
	Feel.dust(player.get_parent(), start, DUST, 3)


func _fly_chunk(t: float, c: Node3D, start: Vector3, joint: Node3D, target: Vector3) -> void:
	if not is_instance_valid(joint):
		return
	var end := joint.to_global(target)
	var e := t * t * (3.0 - 2.0 * t)
	c.global_position = start.lerp(end, e) + Vector3.UP * sin(PI * t) * 0.25
	c.scale = Vector3.ONE * lerpf(0.3, 1.0, t)
	c.rotate_y(0.3)


## The chunk locks onto the limb with a small crunch.
func _attach_chunk(c: Node3D, joint: Node3D, target: Vector3) -> void:
	if not is_instance_valid(c) or not armored:
		if is_instance_valid(c):
			c.queue_free()
		return
	c.get_parent().remove_child(c)
	joint.add_child(c)
	c.position = target
	c.rotation = Vector3(randf(), randf(), randf())
	c.scale = Vector3.ONE * 1.15
	c.create_tween().tween_property(c, "scale", Vector3.ONE, 0.08)
	Sfx.play("thud", randf_range(1.5, 1.9), -14.0)
	Feel.rumble(0.35, 0.15, 0.04)


func _on_armor_lock() -> void:
	Sfx.play("catch", 0.9, -4.0)
	Sfx.play("crack", 1.4, -8.0)
	Feel.shake(0.12)
	Feel.rumble(0.5, 0.6, 0.1)


func _armor_down() -> void:
	armored = false
	Sfx.play("crack", 1.1, -4.0)
	Sfx.play("thud", 1.6, -10.0)
	Feel.rumble(0.3, 0.0, 0.12)
	for c in _chunks:
		if not is_instance_valid(c):
			continue
		var g := c.global_position
		c.top_level = true
		c.global_position = g
		var ground := player.global_position.y + 0.03
		var tw := c.create_tween()
		tw.tween_property(c, "global_position:y", ground, randf_range(0.18, 0.32)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void: Feel.dust(player.get_parent(), c.global_position, DUST, 3))
		tw.tween_property(c, "scale", Vector3.ZERO, 0.35).set_delay(0.3)
		tw.tween_callback(c.queue_free)
	_chunks.clear()


# --- attacks ----------------------------------------------------------------------

## X: reverse punch, lunge punch, front kick.
func light() -> void:
	if busy:
		if _since_swing > _swing_end * 0.35:
			_queued = "light"
		return
	if not armored:
		_armor_up()
		_queued = "light"
		return
	match _combo % 3:
		0:
			_strike_anim(_reverse_punch(), 0.08, LIGHT_DAMAGE, PUNCH_REACH, 1.3, STRIKE_RADIUS, 0.45, false, 0.36)
		1:
			_strike_anim(_lunge_punch(), 0.08, LIGHT_DAMAGE, PUNCH_REACH, 1.3, STRIKE_RADIUS, 0.5, false, 0.36)
		2:
			_strike_anim(_front_kick(), 0.15, LIGHT_DAMAGE + 1, KICK_REACH, 0.9, STRIKE_RADIUS, 0.25, false, 0.52)
	_combo += 1


## Y: overhead, then a straight-armed hammer fist in a deep stance.
func heavy() -> void:
	if busy:
		if _since_swing > _swing_end * 0.35:
			_queued = "heavy"
		return
	if not armored:
		_armor_up()
		_queued = "heavy"
		return
	_combo = 0
	Sfx.play("gather", 1.3, -8.0)
	Feel.rumble_build(0.34, 0.05, 0.45)  # the vibration while the fists go up
	var overhead := {
		"shoulder_l": Vector3(2.95, 0, -0.22), "elbow_l": Vector3(0.25, 0, 0),
		"shoulder_r": Vector3(2.95, 0, 0.22), "elbow_r": Vector3(0.25, 0, 0),
		"spine": Vector3(0.25, 0, 0), "neck": Vector3(-0.12, 0, 0), "hips_y": 0.04,
	}
	var hammer := {
		"shoulder_l": Vector3(0.8, 0, -0.1), "elbow_l": Vector3(0.04, 0, 0),
		"shoulder_r": Vector3(0.8, 0, 0.1), "elbow_r": Vector3(0.04, 0, 0),
		"spine": Vector3(-0.5, 0, 0), "neck": Vector3(0.32, 0, 0),
	}
	var deep := FRONT_R.duplicate()
	deep["hips_y"] = -0.2
	var keys := [
		[0.0, GUARD],
		[0.26, overhead, "out"],
		[0.34, _pose([deep, hammer]), "in"],
		[0.5, _pose([deep, hammer])],
		[0.85, GUARD],
	]
	_start_swing(keys, {0.34: func() -> void: _strike(HEAVY_DAMAGE, HEAVY_REACH, 0.7, HEAVY_RADIUS, true)}, 0.78)
	get_tree().create_timer(0.26).timeout.connect(func() -> void: player.call("lunge_step", 0.55))


func _strike_anim(keys: Array, hit_t: float, damage: int, reach: float, height: float, radius: float, step: float, big: bool, length: float) -> void:
	_start_swing(keys, {hit_t: func() -> void: _strike(damage, reach, height, radius, big)}, length)
	player.call("lunge_step", step)
	Sfx.play("whoosh", 1.7 if not big else 1.3, -8.0)


func _reverse_punch() -> Array:
	var strike := _pose([FRONT_L, {
		"shoulder_r": Vector3(1.58, 0, 0.0), "elbow_r": Vector3(0.0, 0, 0),
		"shoulder_l": Vector3(-0.5, 0, -0.15), "elbow_l": Vector3(1.7, 0, 0),
		"spine": Vector3(-0.15, 0.5, 0), "neck": Vector3(0.05, -0.45, 0),
	}])
	return [[0.0, GUARD], [0.08, strike, "out"], [0.17, strike], [0.4, GUARD]]


func _lunge_punch() -> Array:
	var strike := _pose([FRONT_L, {
		"shoulder_l": Vector3(1.58, 0, 0.0), "elbow_l": Vector3(0.0, 0, 0),
		"shoulder_r": Vector3(-0.5, 0, 0.15), "elbow_r": Vector3(1.7, 0, 0),
		"spine": Vector3(-0.15, -0.35, 0), "neck": Vector3(0.05, 0.3, 0),
	}])
	strike["hips_y"] = -0.16
	return [[0.0, GUARD], [0.08, strike, "out"], [0.17, strike], [0.4, GUARD]]


func _front_kick() -> Array:
	var arms := {
		"shoulder_l": Vector3(0.9, 0, -0.15), "elbow_l": Vector3(1.4, 0, 0),
		"shoulder_r": Vector3(0.6, 0, 0.2), "elbow_r": Vector3(1.9, 0, 0),
	}
	var chamber := _pose([arms, {
		"hip_r": Vector3(1.5, 0, 0), "knee_r": Vector3(-1.95, 0, 0), "ankle_r": Vector3(0.5, 0, 0),
		"hip_l": Vector3(-0.05, 0, 0), "knee_l": Vector3(-0.28, 0, 0), "ankle_l": Vector3(0.3, 0, 0),
		"spine": Vector3(0.1, 0, 0), "hips_y": 0.0,
	}])
	var snap := _pose([arms, {
		"hip_r": Vector3(1.55, 0, 0), "knee_r": Vector3(-0.04, 0, 0), "ankle_r": Vector3(-0.45, 0, 0),
		"hip_l": Vector3(-0.08, 0, 0), "knee_l": Vector3(-0.3, 0, 0), "ankle_l": Vector3(0.35, 0, 0),
		"spine": Vector3(0.24, 0, 0), "hips_y": 0.0,
	}])
	return [[0.0, GUARD], [0.07, chamber, "out"], [0.15, snap, "out"], [0.24, snap], [0.34, chamber], [0.56, GUARD]]


func _start_swing(keys: Array, events: Dictionary, length: float) -> void:
	busy = true
	_since_swing = 0.0
	_swing_end = length
	anim.call("play", keys, events, 0.03, 0.12)


## The moment of contact: check for anything in front of you and hit it.
func _strike(damage: int, reach: float, height: float, radius: float, big: bool) -> void:
	var fwd: Vector3 = player.call("forward")
	var center: Vector3 = player.global_position + fwd * reach + Vector3(0, height, 0)
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	q.shape = sphere
	q.transform = Transform3D(Basis(), center)
	q.collision_mask = 8
	q.exclude = [player.get_rid()]
	var hits := player.get_world_3d().direct_space_state.intersect_shape(q, 8)
	var landed := false
	for h in hits:
		var col: Object = h["collider"]
		if col != null and col.has_method("take_hit"):
			col.call("take_hit", damage, fwd)
			landed = true
	# Kime: a tiny shudder of focus at full extension, hit or miss
	Feel.rumble(0.25, 0.2, 0.05)
	if big:
		Sfx.play("stomp", 1.15, -2.0)
		Feel.dust(player.get_parent(), player.global_position + fwd * 1.1 + Vector3(0, 0.05, 0), DUST, 24)
		Feel.shake(0.45)
		Feel.smack(1.0)
		Feel.hitstop(0.08)
		# The hammer fist cracks the ground open, and the crack runs away from you
		var hit_ground: Vector3 = player.global_position + fwd * 1.1
		var patch := EarthPatch.at(get_tree(), hit_ground)
		if patch != null:
			patch.call("trench", hit_ground, fwd, 3.2, 0.5, 0.26)
	if landed:
		Sfx.play("thud", 1.2 if not big else 0.9)
		Sfx.play("crack", 1.3, -6.0)
		Feel.shake(0.22)
		Feel.rumble(0.6, 0.8, 0.1)
		Feel.hitstop(0.05)
