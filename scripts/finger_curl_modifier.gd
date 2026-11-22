class_name FingerCurlModifier extends SkeletonModifier3D
## Forces finger bones into a fist every frame (overrides finger tracks in animations, so no jiggle).
## The curl axis is worked out from the rest pose: fingers bend toward `curl_toward` (skeleton space).

var _entries: Array = []   # [bone_idx, rest_rotation, axis_local, angle_radians]

func add_bone(sk: Skeleton3D, idx: int, child_idx: int, angle_deg: float, curl_toward: Vector3) -> void:
	if idx < 0:
		return
	var grest := sk.get_bone_global_rest(idx)
	var d: Vector3
	if child_idx >= 0:
		d = (grest.basis * sk.get_bone_rest(child_idx).origin).normalized()
	else:
		# no tip bone (Godot humanoid): use the direction this bone points away from its parent
		var par := sk.get_bone_parent(idx)
		var pb := sk.get_bone_global_rest(par).basis if par >= 0 else Basis.IDENTITY
		d = (pb * sk.get_bone_rest(idx).origin).normalized()
	var a_skel := d.cross(curl_toward)
	if a_skel.length_squared() < 0.0001:
		return
	var a_local := (grest.basis.inverse() * a_skel.normalized()).normalized()
	var rest_q := sk.get_bone_rest(idx).basis.get_rotation_quaternion()
	_entries.append([idx, rest_q, a_local, deg_to_rad(angle_deg)])

func _process_modification() -> void:
	_apply()

func _process_modification_with_delta(_delta: float) -> void:
	_apply()

func _apply() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for e in _entries:
		sk.set_bone_pose_rotation(e[0], (e[1] as Quaternion) * Quaternion(e[2], e[3]))
