extends Node3D
## The protagonist's rigged model (models/hero.glb), driven by the same
## procedural animation as the placeholder rig.
##
## character_anim.gd and melee.gd keep posing a set of invisible joints that
## rest at rotation (0, 0, 0) with every limb hanging straight down, exactly
## like character_model.gd's. Every frame this copies each joint's rotation
## onto the matching skeleton bone, so all the existing animations work
## unchanged even though the bones' own axes are different.
##
## The scarf bones hang off the neck as springy chains that swing with
## movement, settling back to the shape they were modelled in.

const Toon = preload("res://scripts/toon.gd")
const MODEL_PATH := "res://models/hero.glb"
const HIPS_HEIGHT := 0.93      # where character_anim.gd puts the hips
const OUTLINE := 0.026
const NO_OUTLINE := ["eye", "eye_white", "mouth"]
# Brushwork eases off on faces and hands so expressions stay readable.
const SKIN := ["skin", "eye", "eye_white", "mouth"]
# The model's palette, from blender/protagonist-v3/build_hero_v3.py (COL).
const PALETTE := {
	"skin": Color(0.80, 0.55, 0.38), "hair": Color(0.12, 0.08, 0.06),
	"tunic": Color(0.30, 0.44, 0.26), "tunic_trim": Color(0.55, 0.47, 0.30),
	"pants": Color(0.58, 0.47, 0.32), "patch_a": Color(0.42, 0.30, 0.22),
	"patch_b": Color(0.36, 0.40, 0.52), "patch_c": Color(0.62, 0.55, 0.40),
	"wrap": Color(0.84, 0.78, 0.64), "shoe": Color(0.30, 0.20, 0.13),
	"belt": Color(0.36, 0.25, 0.16), "saffron": Color(0.96, 0.62, 0.14),
	"scarf_green": Color(0.16, 0.42, 0.24), "eye": Color(0.07, 0.05, 0.05),
	"eye_white": Color(0.93, 0.90, 0.84), "mouth": Color(0.50, 0.25, 0.20),
}

# Animated joints and their parents, parents first.
const JOINTS := [
	["hips", ""], ["spine", "hips"], ["neck", "spine"], ["head", "neck"],
	["hip_l", "hips"], ["knee_l", "hip_l"], ["ankle_l", "knee_l"],
	["hip_r", "hips"], ["knee_r", "hip_r"], ["ankle_r", "knee_r"],
	["shoulder_l", "spine"], ["elbow_l", "shoulder_l"], ["hand_l", "elbow_l"],
	["shoulder_r", "spine"], ["elbow_r", "shoulder_r"], ["hand_r", "elbow_r"],
]
# Limb bones the placeholder rig treats as hanging straight down at rest.
# The model's arms rest a little out from the body, so these get straightened.
const STRAIGHT := ["hip_l", "knee_l", "hip_r", "knee_r",
	"shoulder_l", "elbow_l", "hand_l", "shoulder_r", "elbow_r", "hand_r"]

const SCARF_CHAINS := [
	["scarf_back_1", "scarf_back_2", "scarf_back_3", "scarf_back_4"],
	["scarf_front_1", "scarf_front_2"],
]
const SCARF_GRAVITY := Vector3(0, -9.0, 0)
const SCARF_DAMPING := 0.92
const SCARF_STIFFNESS := 6.0   # how hard the cloth pulls back to its modelled shape

var _skel: Skeleton3D
var _s := Transform3D.IDENTITY          # skeleton space -> this node's space
var _s_inv := Transform3D.IDENTITY
var _lift := 0.0
var _joints := {}                       # joint name -> invisible Node3D the animator poses
var _bone := {}                         # joint name -> bone index
var _rest := {}                         # joint name -> bone rest, in this node's space
var _fix := {}                          # joint name -> Basis that straightens the limb
var _chains: Array = []


## Loads and sets up the model. Returns false if it can't, so the caller can
## fall back to the placeholder rig.
func load_model() -> bool:
	if not ResourceLoader.exists(MODEL_PATH):
		push_warning("Hero model not found at " + MODEL_PATH)
		return false
	var scene := load(MODEL_PATH) as PackedScene
	if scene == null:
		return false
	var model := scene.instantiate() as Node3D
	add_child(model)
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		push_warning("Hero model has no skeleton")
		return false
	_skel = skels[0] as Skeleton3D
	_s = _to_here(_skel)
	_s_inv = _s.affine_inverse()
	if not _map_bones():
		return false
	_make_joints()
	_make_scarf()
	_toon(model)
	set_meta("joints", _joints)
	# Run after the animator has posed the joints this frame
	process_priority = 100
	return true


## Finds the bone for each joint. The character faces -Z, so their left is -X;
## if the model's "_l" bones sit on +X, the sides are swapped to match.
func _map_bones() -> bool:
	var mirror := false
	var hip_l := _skel.find_bone("hip_l")
	if hip_l >= 0:
		mirror = (_s * _skel.get_bone_global_rest(hip_l)).origin.x > 0.0
	for pair in JOINTS:
		var joint_name: String = pair[0]
		var bone_name := joint_name
		if mirror and joint_name.ends_with("_l"):
			bone_name = joint_name.trim_suffix("_l") + "_r"
		elif mirror and joint_name.ends_with("_r"):
			bone_name = joint_name.trim_suffix("_r") + "_l"
		var bi := _skel.find_bone(bone_name)
		if bi < 0:
			push_warning("Hero model is missing bone " + bone_name)
			return false
		_bone[joint_name] = bi
		_rest[joint_name] = _s * _skel.get_bone_global_rest(bi)
	return true


func _make_joints() -> void:
	var hips_rest: Transform3D = _rest["hips"]
	_lift = hips_rest.origin.y - HIPS_HEIGHT
	for pair in JOINTS:
		var joint_name: String = pair[0]
		var parent_name: String = pair[1]
		var n := Node3D.new()
		n.name = joint_name
		var here: Vector3 = (_rest[joint_name] as Transform3D).origin
		if parent_name == "":
			add_child(n)
			n.position = here - Vector3(0, _lift, 0)
		else:
			var parent: Node3D = _joints[parent_name]
			parent.add_child(n)
			var from: Vector3 = (_rest[parent_name] as Transform3D).origin
			# A straightened limb hangs its child straight below it
			n.position = Vector3(0, -from.distance_to(here), 0) if parent_name in STRAIGHT else here - from
		_joints[joint_name] = n
		var fix := Basis.IDENTITY
		if joint_name in STRAIGHT:
			var along := (_rest[joint_name] as Transform3D).basis.y.normalized()
			fix = Basis(Quaternion(along, Vector3.DOWN))
		_fix[joint_name] = fix


func _process(delta: float) -> void:
	if _skel == null:
		return
	var placed := {}   # bone index -> pose in skeleton space, as set this frame
	var here := {}     # joint name -> joint transform in this node's space
	for pair in JOINTS:
		var joint_name: String = pair[0]
		var parent_name: String = pair[1]
		var n: Node3D = _joints[joint_name]
		here[joint_name] = n.transform if parent_name == "" else (here[parent_name] as Transform3D) * n.transform
		var bi: int = _bone[joint_name]
		var rest: Transform3D = _rest[joint_name]
		var basis_here: Basis = (here[joint_name] as Transform3D).basis * (_fix[joint_name] as Basis) * rest.basis
		var target_basis := _s_inv.basis * basis_here
		var pb := _skel.get_bone_parent(bi)
		if pb < 0 or not placed.has(pb):
			# Root bone: follows the hips joint's position too (bob, crouch)
			var origin := _s_inv * ((here[joint_name] as Transform3D).origin + Vector3(0, _lift, 0))
			var parent_pose := Transform3D.IDENTITY if pb < 0 else _skel.get_bone_global_pose(pb)
			var local := parent_pose.affine_inverse() * Transform3D(target_basis, origin)
			_skel.set_bone_pose_rotation(bi, local.basis.get_rotation_quaternion())
			_skel.set_bone_pose_position(bi, local.origin)
			placed[bi] = parent_pose * Transform3D(Basis(local.basis.get_rotation_quaternion()), local.origin)
		else:
			var parent_pose: Transform3D = placed[pb]
			var q := (parent_pose.basis.orthonormalized().inverse() * target_basis).get_rotation_quaternion()
			_skel.set_bone_pose_rotation(bi, q)
			placed[bi] = parent_pose * Transform3D(Basis(q), _skel.get_bone_rest(bi).origin)
	_swing_scarf(placed, minf(delta, 1.0 / 30.0))


# --- scarf ------------------------------------------------------------------------

func _make_scarf() -> void:
	for names in SCARF_CHAINS:
		var bones: Array[int] = []
		for bone_name in names:
			var bi := _skel.find_bone(bone_name)
			if bi < 0:
				break
			bones.append(bi)
		if bones.is_empty():
			continue
		# Each bone's length is the gap to the next; the last copies the one before
		var lens: Array[float] = []
		for i in range(1, bones.size()):
			lens.append(_skel.get_bone_rest(bones[i]).origin.length())
		lens.append(lens[lens.size() - 1] if not lens.is_empty() else 0.12)
		_chains.append({"bones": bones, "lens": lens, "p": PackedVector3Array(), "prev": PackedVector3Array()})


## Verlet chain per scarf strip: each point falls and swings, is pulled back
## toward where the modelled scarf would be, then the bones are aimed along it.
func _swing_scarf(placed: Dictionary, dt: float) -> void:
	var skel_xf := _skel.global_transform
	var to_local := global_transform.affine_inverse()
	var pull := 1.0 - exp(-SCARF_STIFFNESS * dt)
	for chain in _chains:
		var bones: Array[int] = chain["bones"]
		var lens: Array[float] = chain["lens"]
		var parent_bone := _skel.get_bone_parent(bones[0])
		if not placed.has(parent_bone):
			continue
		# Where the scarf would hang if it were stiff, in world space
		var rigid := PackedVector3Array()
		var xf: Transform3D = placed[parent_bone]
		for i in bones.size():
			xf = xf * _skel.get_bone_rest(bones[i])
			rigid.append(skel_xf * xf.origin)
		rigid.append(skel_xf * (xf * Vector3(0, lens[lens.size() - 1], 0)))
		var p: PackedVector3Array = chain["p"]
		var prev: PackedVector3Array = chain["prev"]
		if p.size() != rigid.size():
			p = rigid.duplicate()
			prev = rigid.duplicate()
		p[0] = rigid[0]
		prev[0] = rigid[0]
		for i in range(1, p.size()):
			var v := (p[i] - prev[i]) * SCARF_DAMPING
			prev[i] = p[i]
			p[i] += v + SCARF_GRAVITY * dt * dt
			p[i] = p[i].lerp(rigid[i], pull)
		for it in 3:
			for i in range(1, p.size()):
				var d := p[i] - p[i - 1]
				var l := d.length()
				if l > 0.0001:
					p[i] = p[i - 1] + d * (lens[i - 1] / l)
			# Keep the back strip behind the body
			if bones.size() > 2:
				for i in range(1, p.size()):
					var loc := to_local * p[i]
					if loc.y > 0.3 and loc.y < 1.6 and loc.z < 0.14:
						loc.z = 0.14
						p[i] = global_transform * loc
		chain["p"] = p
		chain["prev"] = prev
		# Aim each bone at the next point
		var parent_pose: Transform3D = placed[parent_bone]
		var inv_skel := skel_xf.affine_inverse()
		for i in bones.size():
			var rest_local := _skel.get_bone_rest(bones[i])
			var stiff := parent_pose * rest_local
			var want := (inv_skel * p[i + 1]) - stiff.origin
			var along := stiff.basis.y.normalized()
			var aim := stiff.basis
			if want.length() > 0.0001 and along.dot(want.normalized()) < 0.9999:
				aim = Basis(Quaternion(along, want.normalized())) * stiff.basis
			var q := (parent_pose.basis.orthonormalized().inverse() * aim).get_rotation_quaternion()
			_skel.set_bone_pose_rotation(bones[i], q)
			parent_pose = parent_pose * Transform3D(Basis(q), rest_local.origin)


# --- look ---------------------------------------------------------------------------

## Swap the model's flat colors for the game's painted look and soft edge.
func _toon(model: Node) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			var color := Color.WHITE
			var mat_name := ""
			if m != null:
				mat_name = m.resource_name
				if m is BaseMaterial3D:
					color = (m as BaseMaterial3D).albedo_color
			# The .glb's colors come in black, so fall back to the model's own
			# palette (build_hero_v3.py) by material name.
			if color.get_luminance() < 0.01 and PALETTE.has(mat_name):
				color = PALETTE[mat_name]
			var brush := Toon.Brush.SKIN if mat_name in SKIN else Toon.Brush.FIGURE
			mi.set_surface_override_material(s, Toon.mat(color, not (mat_name in NO_OUTLINE), OUTLINE, false, true, brush))


## The transform from a node inside the model up to this node.
func _to_here(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
