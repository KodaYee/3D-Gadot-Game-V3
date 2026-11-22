class_name IKComponent extends Node
## Finds the model's Skeleton3D and adds procedural modifiers to it (no manual setup):
##  - two-bone arm IK (launcher aim, attack swings, recoil, left-arm raise while charging dual)
##  - fists (fingers forced closed)
##  - spine / neck / head twist toward the lock-on target
## Bone names are matched by SUFFIX ("mixamorig1:RightArm" matches "RightArm").

@export var skeleton: Skeleton3D          # optional, auto-found under ModelPivot

@export_group("Bones (suffix match, comma = alternatives)")
@export var right_arm_bone := "RightArm,RightUpperArm"
@export var right_forearm_bone := "RightForeArm,RightLowerArm"
@export var right_hand_bone := "RightHand"
@export var left_arm_bone := "LeftArm,LeftUpperArm"
@export var left_forearm_bone := "LeftForeArm,LeftLowerArm"
@export var left_hand_bone := "LeftHand"
@export var spine_lower_bone := "Spine1,Chest"
@export var spine_upper_bone := "Spine2,UpperChest"
@export var neck_bone := "Neck"
@export var head_bone := "Head"

@export_group("Fists")
@export var fists_enabled := true
## Curl per finger segment (degrees)
@export var finger_curl_deg := Vector3(75.0, 90.0, 60.0)
@export var thumb_curl_deg := Vector3(15.0, 35.0, 35.0)
## Skeleton-space direction fingers curl toward in the rest pose (T-pose, palms down = DOWN).
## If fingers bend backwards, set Fist Curl Sign to -1.
@export var fist_curl_toward := Vector3.DOWN
@export var fist_curl_sign := 1.0

@export_group("Arm IK")
@export var blend_speed := 10.0
@export var attack_blend_speed := 25.0
## How far the arm folds at the peak of a launcher kick (0..0.9)
@export_range(0.0, 0.9) var recoil_pull := 0.55
@export var recoil_out_time := 0.06
@export var recoil_return_time := 0.35

@export_group("Lock-on twist")
@export var lock_on_max_twist_deg := 70.0

class ArmState extends RefCounted:
	var mod: BoneAimModifier
	var hand_idx := -1
	var weight := 0.0
	var aim := false
	var atk := false
	var atk_target := Vector3.ZERO
	var atk_pull := 0.0
	var charge := 0.0
	var recoil := 0.0
	var recoil_t := -1.0

var lock_active := false
var lock_point := Vector3.ZERO

var _model_pivot: Node3D
var _twists: Array[BoneAimModifier] = []
var _arms: Array[ArmState] = [ArmState.new(), ArmState.new()]   # 0 = right, 1 = left
var _aim_point := Vector3.ZERO
var _lock_w := 0.0

func setup(model_pivot: Node3D) -> void:
	_model_pivot = model_pivot
	if skeleton == null:
		var found := model_pivot.find_children("*", "Skeleton3D", true, false)
		if found.size() > 0:
			skeleton = found[0] as Skeleton3D
	if skeleton == null:
		push_warning("IKComponent: no Skeleton3D found under ModelPivot. IK disabled.")
		return
	if fists_enabled:
		_add_fists()
	var max_yaw := deg_to_rad(lock_on_max_twist_deg)
	_add_twist(spine_lower_bone, 0.2, max_yaw)
	_add_twist(spine_upper_bone, 0.3, max_yaw)
	_add_twist(neck_bone, 0.2, max_yaw)
	_add_twist(head_bone, 0.3, max_yaw)
	_setup_arm(_arms[0], right_arm_bone, right_forearm_bone, right_hand_bone)
	_setup_arm(_arms[1], left_arm_bone, left_forearm_bone, left_hand_bone)

# ---------------- API ----------------
func set_aim(right_on: bool, left_on: bool, point: Vector3) -> void:
	_arms[0].aim = right_on
	_arms[1].aim = left_on
	_aim_point = point

## Call every frame of a swing. Targets are world positions; pull folds the arm (0..0.9).
func set_attack_pose(right_on: bool, left_on: bool, right_target: Vector3, left_target: Vector3, pull: float) -> void:
	_arms[0].atk = right_on
	_arms[0].atk_target = right_target
	_arms[0].atk_pull = pull
	_arms[1].atk = left_on
	_arms[1].atk_target = left_target
	_arms[1].atk_pull = pull

func clear_attack_pose() -> void:
	_arms[0].atk = false
	_arms[1].atk = false

## 0..1: raises the left arm from the side toward the aim point (dual launcher charge)
func set_left_charge(ratio: float) -> void:
	_arms[1].charge = ratio

func play_recoil(right: bool, left: bool) -> void:
	if right:
		_arms[0].recoil_t = 0.0
	if left:
		_arms[1].recoil_t = 0.0

## World position of a hand bone, or Vector3.INF if unavailable
func get_hand_position(right: bool) -> Vector3:
	var a := _arms[0] if right else _arms[1]
	if skeleton == null or a.hand_idx < 0:
		return Vector3.INF
	return skeleton.to_global(skeleton.get_bone_global_pose(a.hand_idx).origin)

# ---------------- per frame ----------------
func _process(delta: float) -> void:
	if skeleton == null:
		return
	var k := 1.0 - exp(-blend_speed * delta)
	_lock_w = lerpf(_lock_w, 1.0 if lock_active else 0.0, k)
	var fwd := _model_pivot.global_basis.z
	for m in _twists:
		m.influence = _lock_w
		m.active = _lock_w > 0.01
		m.target_global = lock_point
		m.reference_forward = fwd
	_drive_arm(_arms[0], true, delta)
	_drive_arm(_arms[1], false, delta)

func _drive_arm(a: ArmState, is_right: bool, delta: float) -> void:
	if a.mod == null:
		return
	var active := false
	var target := Vector3.ZERO
	var pull := 0.0
	if a.atk:
		active = true
		target = a.atk_target
		pull = a.atk_pull
	elif a.aim:
		active = true
		target = _aim_point
	elif a.charge > 0.001:
		active = true
		var sh := skeleton.to_global(skeleton.get_bone_global_pose(a.mod.bone_index).origin)
		var aim_dir := (_aim_point - sh).normalized()
		target = sh + Vector3.DOWN.slerp(aim_dir, a.charge) * 3.0
	if a.recoil_t >= 0.0:
		a.recoil_t += delta
		if a.recoil_t < recoil_out_time:
			a.recoil = a.recoil_t / maxf(recoil_out_time, 0.001)
		elif a.recoil_t < recoil_out_time + recoil_return_time:
			a.recoil = 1.0 - smoothstep(0.0, 1.0, (a.recoil_t - recoil_out_time) / maxf(recoil_return_time, 0.001))
		else:
			a.recoil = 0.0
			a.recoil_t = -1.0
	var total_pull := clampf(pull + a.recoil * recoil_pull, 0.0, 0.9)
	var speed := attack_blend_speed if a.atk else blend_speed
	a.weight = lerpf(a.weight, 1.0 if active else 0.0, 1.0 - exp(-speed * delta))
	a.mod.influence = a.weight
	a.mod.active = a.weight > 0.01
	a.mod.target_global = target
	a.mod.recoil = total_pull
	a.mod.pole_global = _pole(is_right)

func _pole(is_right: bool) -> Vector3:
	var b := _model_pivot.global_basis
	var outward := -b.x if is_right else b.x     # model +X is the character's left
	return Vector3.DOWN + outward * 0.4 - b.z * 0.2

# ---------------- setup helpers ----------------
func _add_fists() -> void:
	var fm := FingerCurlModifier.new()
	fm.name = "Fists"
	# Godot humanoid names (retargeted) per finger segment; Mixamo names are <Side>Hand<Finger><1-4>
	var godot := {
		"Index": ["IndexProximal", "IndexIntermediate", "IndexDistal"],
		"Middle": ["MiddleProximal", "MiddleIntermediate", "MiddleDistal"],
		"Ring": ["RingProximal", "RingIntermediate", "RingDistal"],
		"Pinky": ["LittleProximal", "LittleIntermediate", "LittleDistal"],
		"Thumb": ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"],
	}
	for side in ["Right", "Left"]:
		for finger in godot:
			var curl := thumb_curl_deg if finger == "Thumb" else finger_curl_deg
			var names: Array = godot[finger]
			for seg in 3:
				var spec := "%sHand%s%d,%s%s" % [side, finger, seg + 1, side, names[seg]]
				var child_spec := "%sHand%s%d" % [side, finger, seg + 2]
				if seg < 2:
					child_spec += ",%s%s" % [side, names[seg + 1]]
				fm.add_bone(skeleton, _find_bone(spec), _find_bone(child_spec), curl[seg] * fist_curl_sign, fist_curl_toward)
	skeleton.add_child(fm)

func _add_twist(suffix: String, share: float, max_yaw: float) -> void:
	var idx := _find_bone(suffix)
	if idx < 0:
		push_warning("IKComponent: bone '%s' not found" % suffix)
		return
	var m := BoneAimModifier.new()
	m.name = "Twist_" + suffix
	m.mode = BoneAimModifier.Mode.YAW_TWIST
	m.bone_index = idx
	m.yaw_share = share
	m.max_yaw = max_yaw
	m.influence = 0.0
	m.active = false
	skeleton.add_child(m)
	_twists.append(m)

func _setup_arm(a: ArmState, arm: String, forearm: String, hand: String) -> void:
	var ai := _find_bone(arm)
	var fi := _find_bone(forearm)
	var hi := _find_bone(hand)
	a.hand_idx = hi
	if ai < 0 or fi < 0 or hi < 0:
		push_warning("IKComponent: arm bones '%s'/'%s'/'%s' not found" % [arm, forearm, hand])
		return
	var m := BoneAimModifier.new()
	m.name = "ArmIK_" + arm
	m.mode = BoneAimModifier.Mode.TWO_BONE
	m.bone_index = ai
	m.child_index = fi
	m.end_index = hi
	m.influence = 0.0
	m.active = false
	skeleton.add_child(m)
	a.mod = m

func _find_bone(spec: String) -> int:
	for alias in spec.split(","):
		var want := alias.strip_edges()
		if want == "":
			continue
		for i in skeleton.get_bone_count():
			if skeleton.get_bone_name(i).ends_with(want):
				return i
	return -1
