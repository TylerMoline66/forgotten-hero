extends Node
## Procedural animation for the placeholder rig: walk cycle, idle breathing,
## jump tuck, holding a stone, and keyframed actions (the stomp, the throw).
## Everything is joint rotations computed in code, so there are no animation
## files to manage. Real mocap or hand-keyed animation replaces this later.
##
## Layers, bottom to top:
##   1. locomotion (idle <-> walk, by speed)
##   2. air pose (when not on the ground)
##   3. hold pose (right arm up to a floating stone)
##   4. the current action (stomp, throw), with its own fade in and out

const STRIDE := 1.7          # metres per full walk cycle; bigger = slower legs
const HIPS_HEIGHT := 0.93

var speed := 0.0             # set by the owner every frame (horizontal m/s)
var max_speed := 5.5
var grounded := true
var holding := false
var guarding := false

var _j: Dictionary = {}
var _phase := 0.0
var _breath := 0.0
var _walk_w := 0.0
var _air_w := 0.0
var _hold_w := 0.0
var _guard_w := 0.0

var _keys: Array = []
var _events: Dictionary = {}
var _fired: Dictionary = {}
var _t := 0.0
var _len := 0.0
var _fade_in := 0.05
var _fade_out := 0.15

# Karate guard while armored: lead hand out front, rear fist chambered.
const GUARD_POSE := {
	"shoulder_l": Vector3(1.15, 0, -0.08), "elbow_l": Vector3(0.85, 0, 0),
	"shoulder_r": Vector3(0.55, 0, 0.25), "elbow_r": Vector3(1.95, 0, 0),
	"spine": Vector3(-0.08, 0.12, 0),
}

# Right arm raised, holding the stone up over the shoulder; left in a guard.
const HOLD_POSE := {
	"shoulder_r": Vector3(1.95, 0.0, 0.75), "elbow_r": Vector3(0.3, 0, 0),
	"shoulder_l": Vector3(0.9, 0.0, -0.15), "elbow_l": Vector3(1.2, 0, 0),
	"spine": Vector3(0.04, -0.1, 0),
}


func setup(rig: Node3D) -> void:
	_j = rig.get_meta("joints")


## Play a keyframed action. keys = [[time, pose, ease], ...]; events = {time: Callable}.
func play(keys: Array, events: Dictionary = {}, fade_in: float = 0.05, fade_out: float = 0.15) -> void:
	_keys = keys
	_events = events
	_fired = {}
	_t = 0.0
	_len = keys[keys.size() - 1][0]
	_fade_in = fade_in
	_fade_out = fade_out


func is_playing() -> bool:
	return not _keys.is_empty()


func _process(delta: float) -> void:
	if _j.is_empty():
		return
	var k := 1.0 - exp(-10.0 * delta)
	_walk_w = lerpf(_walk_w, clampf(speed / max_speed, 0.0, 1.0), k)
	_air_w = lerpf(_air_w, 0.0 if grounded else 1.0, 1.0 - exp(-12.0 * delta))
	_hold_w = lerpf(_hold_w, 1.0 if holding else 0.0, 1.0 - exp(-14.0 * delta))
	_guard_w = lerpf(_guard_w, 1.0 if guarding and not holding else 0.0, 1.0 - exp(-12.0 * delta))
	_phase = fmod(_phase + speed / STRIDE * TAU * delta, TAU)
	_breath += delta

	var pose := _locomotion()
	pose = _blend(pose, _air_pose(), _air_w, false)
	pose = _blend(pose, GUARD_POSE, _guard_w, true)
	pose = _blend(pose, HOLD_POSE, _hold_w, true)

	if not _keys.is_empty():
		_t += delta
		for time in _events:
			if _t >= time and not _fired.has(time):
				_fired[time] = true
				(_events[time] as Callable).call()
		var w := clampf(_t / maxf(_fade_in, 0.001), 0.0, 1.0)
		w = minf(w, clampf((_len - _t) / maxf(_fade_out, 0.001), 0.0, 1.0))
		if _t >= _len:
			_keys = []
		else:
			pose = _blend(pose, _sample(_t), w, true)

	_apply(pose)


# --- layers -------------------------------------------------------------------

func _locomotion() -> Dictionary:
	var s := sin(_phase)
	var c := cos(_phase)
	var w := _walk_w
	var amp := 0.75 * w
	var idle := 1.0 - w
	var breath := sin(_breath * 2.2)
	var p := {}
	p["hip_l"] = Vector3(s * amp, 0, 0)
	p["hip_r"] = Vector3(-s * amp, 0, 0)
	# Knee bends while the leg swings forward, straightens as the foot lands
	p["knee_l"] = Vector3(-(0.08 + 1.1 * maxf(0.0, c)) * w, 0, 0)
	p["knee_r"] = Vector3(-(0.08 + 1.1 * maxf(0.0, -c)) * w, 0, 0)
	p["ankle_l"] = -(p["hip_l"] + p["knee_l"]) * 0.7
	p["ankle_r"] = -(p["hip_r"] + p["knee_r"]) * 0.7
	# Arms swing opposite the legs
	p["shoulder_l"] = Vector3(-s * amp * 0.8, 0, -0.08 - 0.04 * idle)
	p["shoulder_r"] = Vector3(s * amp * 0.8, 0, 0.08 + 0.04 * idle)
	p["elbow_l"] = Vector3(0.2 + 0.35 * w + 0.03 * breath * idle, 0, 0)
	p["elbow_r"] = Vector3(0.2 + 0.35 * w + 0.03 * breath * idle, 0, 0)
	# Lean into the walk, twist the chest against the hips
	p["spine"] = Vector3(-0.12 * w + 0.02 * breath * idle, s * 0.12 * w, 0)
	p["neck"] = Vector3(0.08 * w, -s * 0.1 * w, 0)
	# Bob down on each footfall, gentle breathing when still
	p["hips_y"] = 0.035 * w * cos(2.0 * _phase) - 0.02 * w + 0.008 * breath * idle
	return p


func _air_pose() -> Dictionary:
	return {
		"hip_l": Vector3(0.9, 0, -0.05), "knee_l": Vector3(-1.2, 0, 0), "ankle_l": Vector3(0.3, 0, 0),
		"hip_r": Vector3(0.3, 0, 0.05), "knee_r": Vector3(-0.6, 0, 0), "ankle_r": Vector3(0.2, 0, 0),
		"shoulder_l": Vector3(0.4, 0, -0.5), "elbow_l": Vector3(0.6, 0, 0),
		"shoulder_r": Vector3(0.4, 0, 0.5), "elbow_r": Vector3(0.6, 0, 0),
		"spine": Vector3(-0.1, 0, 0), "hips_y": 0.0,
	}


# --- keyframes ----------------------------------------------------------------

func _sample(t: float) -> Dictionary:
	var a: Array = _keys[0]
	var b: Array = _keys[0]
	for i in range(_keys.size() - 1):
		if t >= _keys[i][0] and t <= _keys[i + 1][0]:
			a = _keys[i]
			b = _keys[i + 1]
			break
	var span: float = b[0] - a[0]
	var x := 1.0 if span <= 0.0 else clampf((t - a[0]) / span, 0.0, 1.0)
	var ease_mode: String = b[2] if b.size() > 2 else ""
	match ease_mode:
		"in":  # accelerate into the end: slams
			x = x * x * x
		"out":  # burst then settle: lifts and punches
			x = 1.0 - pow(1.0 - x, 3.0)
		_:
			x = x * x * (3.0 - 2.0 * x)
	var pa: Dictionary = a[1]
	var pb: Dictionary = b[1]
	var out := {}
	for key in pa.keys() + pb.keys():
		if out.has(key):
			continue
		var va = pa.get(key, Vector3.ZERO if key != "hips_y" else 0.0)
		var vb = pb.get(key, Vector3.ZERO if key != "hips_y" else 0.0)
		out[key] = lerp(va, vb, x)
	return out


func _blend(base: Dictionary, over: Dictionary, w: float, only_over_keys: bool) -> Dictionary:
	if w <= 0.001:
		return base
	var out := base.duplicate()
	var keys := over.keys() if only_over_keys else (base.keys() + over.keys())
	for key in keys:
		var zero = 0.0 if key == "hips_y" else Vector3.ZERO
		out[key] = lerp(base.get(key, zero), over.get(key, base.get(key, zero)), w)
	return out


func _apply(p: Dictionary) -> void:
	for joint_name in _j:
		var n: Node3D = _j[joint_name]
		if joint_name == "hips":
			n.position.y = HIPS_HEIGHT + float(p.get("hips_y", 0.0))
			continue
		n.rotation = p.get(joint_name, Vector3.ZERO)
