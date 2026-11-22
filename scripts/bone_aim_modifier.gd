class_name BoneAimModifier extends SkeletonModifier3D
## Procedural IK modifier (needs Godot 4.3+ SkeletonModifier3D). Created by IKComponent.
##  TWO_BONE : arm IK. Upper arm + forearm reach toward target_global (straight when far).
##             `recoil` (0..1) shortens the reach so the elbow folds back (launcher kick, thrust wind-up).
##  YAW_TWIST: twists a bone about world-up toward target_global, clamped (spine / neck / head).
## Blend with the built-in `influence` property.

enum Mode { TWO_BONE, YAW_TWIST }

var mode := Mode.TWO_BONE
var bone_index := -1       # TWO_BONE: upper arm
var child_index := -1      # TWO_BONE: forearm
var end_index := -1        # TWO_BONE: hand
var target_global := Vector3.ZERO
var pole_global := Vector3.DOWN     # direction the elbow bends toward (world space)
var recoil := 0.0
var reference_forward := Vector3.BACK
var yaw_share := 1.0
var max_yaw := deg_to_rad(80.0)

var _last_usec := 0

func _process_modification() -> void:
	_apply()

func _process_modification_with_delta(_delta: float) -> void:
	_apply()

func _apply() -> void:
	# some engine versions call both virtuals in one dispatch; only run once
	var now := Time.get_ticks_usec()
	if now - _last_usec < 300:
		return
	_last_usec = now
	var sk := get_skeleton()
	if sk == null or bone_index < 0:
		return
	if mode == Mode.TWO_BONE:
		_two_bone(sk)
	else:
		_yaw_twist(sk)

func _two_bone(sk: Skeleton3D) -> void:
	if child_index < 0 or end_index < 0:
		return
	var gp_u := sk.get_bone_global_pose(bone_index)
	var s := gp_u.origin
	var l1 := sk.get_bone_rest(child_index).origin.length()
	var l2 := sk.get_bone_rest(end_index).origin.length()
	var total := l1 + l2
	var to := sk.to_local(target_global) - s
	var dist := to.length()
	if dist < 0.0001 or total < 0.0001:
		return
	var dir := to / dist
	var d := minf(dist, minf(total * (1.0 - clampf(recoil, 0.0, 0.9)), total * 0.9995))
	d = maxf(d, total * 0.15)
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(1.0 - cos_a * cos_a, 0.0))
	var pole := (sk.global_transform.basis.inverse() * pole_global).normalized()
	var perp := pole - dir * pole.dot(dir)
	if perp.length_squared() < 0.0001:
		perp = dir.cross(Vector3.RIGHT)
	perp = perp.normalized()
	var elbow := s + dir * (l1 * cos_a) + perp * (l1 * sin_a)
	var tip := s + dir * d
	# upper arm points at the elbow
	var axis_u := sk.get_bone_rest(child_index).origin.normalized()
	var cur_u := (gp_u.basis * axis_u).normalized()
	var q_u := _arc(cur_u, (elbow - s).normalized())
	sk.set_bone_global_pose(bone_index, Transform3D(Basis(q_u) * gp_u.basis, s))
	# forearm points from the elbow to the hand target
	var gp_l := sk.get_bone_global_pose(child_index)
	var axis_l := sk.get_bone_rest(end_index).origin.normalized()
	var cur_l := (gp_l.basis * axis_l).normalized()
	var q_l := _arc(cur_l, (tip - elbow).normalized())
	sk.set_bone_global_pose(child_index, Transform3D(Basis(q_l) * gp_l.basis, gp_l.origin))

func _yaw_twist(sk: Skeleton3D) -> void:
	var to := target_global - sk.global_position
	to.y = 0.0
	var f := reference_forward
	f.y = 0.0
	if to.length_squared() < 0.01 or f.length_squared() < 0.01:
		return
	var err := f.normalized().signed_angle_to(to.normalized(), Vector3.UP)
	var twist := clampf(err, -max_yaw, max_yaw) * yaw_share
	var up_local := (sk.global_transform.basis.inverse() * Vector3.UP).normalized()
	var gp := sk.get_bone_global_pose(bone_index)
	sk.set_bone_global_pose(bone_index, Transform3D(Basis(up_local, twist) * gp.basis, gp.origin))

static func _arc(a: Vector3, b: Vector3) -> Quaternion:
	if a.dot(b) < -0.9999:
		var axis := a.cross(Vector3.UP)
		if axis.length_squared() < 0.001:
			axis = a.cross(Vector3.RIGHT)
		return Quaternion(axis.normalized(), PI)
	return Quaternion(a, b)
