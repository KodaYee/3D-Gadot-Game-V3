class_name BladeComponent extends Node
## The two arm blades. Each is mounted on a lower-arm bone (BoneAttachment3D), shaped like a long
## triangular prism with a pointed tip, with its flat face against the forearm and half embedded in it.
## Extend sequence (reversed on retract): small block protrudes -> back part shoots out -> blade shoots out.
## Each blade carries its own HitboxComponent, so hits follow the blade through whatever the arm does.

signal hit(hurtbox: HurtboxComponent, damage: float, right: bool)
signal extended
signal retracted

@export_group("Shape (meters)")
@export var blade_width := 0.07
@export var blade_height := 0.05
## Portion of the blade section that tapers to the point
@export_range(0.1, 0.95) var tip_fraction := 0.6
@export var block_length := 0.08
## Length of the back part as a fraction of total length
@export_range(0.05, 0.5) var back_fraction := 0.22
@export var blade_color := Color(0.08, 0.09, 0.11)

@export_group("Mount (lower-arm bones, suffix match, comma = alternatives)")
@export var right_forearm_bone := "RightForeArm,RightLowerArm"
@export var right_hand_bone := "RightHand"
@export var left_forearm_bone := "LeftForeArm,LeftLowerArm"
@export var left_hand_bone := "LeftHand"
## How far along the forearm (from the elbow) the blade starts. ~0.3 = embedded in the lower arm.
@export_range(0.0, 1.0) var mount_start := 0.3
## Bone-local direction the blade sits toward. If a blade sits on the wrong side of the arm, flip a sign below.
@export var side_axis := Vector3(0.0, 0.0, 1.0)
@export var side_offset := 0.045
@export var right_side_sign := 1.0
@export var left_side_sign := 1.0
@export var extend_time := 0.5

@export_group("Debug")
@export var show_hitboxes := false

class Rig extends RefCounted:
	var attach: BoneAttachment3D
	var pivot: Node3D
	var block: Node3D
	var back: Node3D
	var tip: Node3D
	var hitbox: HitboxComponent
	var axis := Vector3.UP
	var side := Vector3.BACK
	var forearm_len := 0.3
	var last_ws := -1.0
	var launched := false
	var right := true
	var want_hit := false

var skeleton: Skeleton3D
var _source: Node
var _rigs: Array[Rig] = []
var _length := 1.2
var _built_length := -1.0
var _progress := 0.0          # 0 = hidden, 1 = block, 2 = back part, 3 = fully extended
var _target := 0.0
var _mat := StandardMaterial3D.new()

func setup(sk: Skeleton3D, source: Node) -> void:
	skeleton = sk
	_source = source
	if skeleton == null:
		push_warning("BladeComponent: no skeleton, blades disabled.")
		return
	_mat.albedo_color = blade_color
	_mat.metallic = 0.85
	_mat.roughness = 0.35
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var r := _build_rig(right_forearm_bone, right_hand_bone, right_side_sign, true)
	var l := _build_rig(left_forearm_bone, left_hand_bone, left_side_sign, false)
	for x in [r, l]:
		if x != null:
			_rigs.append(x)

# ---------------- API ----------------
func extend() -> void:
	_target = 3.0

func retract() -> void:
	_target = 0.0

func is_extended() -> bool:
	return _progress >= 3.0

func set_length(meters: float) -> void:
	_length = maxf(meters, block_length + 0.2)

func get_length() -> float:
	return _length

func set_damage(dmg: float) -> void:
	for r in _rigs:
		r.hitbox.damage = dmg

func set_hit_active(right_on: bool, left_on: bool) -> void:
	for r in _rigs:
		r.want_hit = right_on if r.right else left_on

func clear_hits() -> void:
	for r in _rigs:
		r.hitbox.clear_hits()

## Blade leaves the arm (launcher). Hidden until restore().
func launch(right: bool) -> void:
	var r := _rig(right)
	if r:
		r.launched = true
		r.want_hit = false

func hide_all() -> void:
	for r in _rigs:
		r.launched = true
		r.want_hit = false

## Blades re-materialise (replays the extend animation if they should be out)
func restore() -> void:
	for r in _rigs:
		r.launched = false
	_progress = 0.0

func has_blade(right: bool) -> bool:
	return _rig(right) != null

func get_tip_position(right: bool) -> Vector3:
	var r := _rig(right)
	if r == null:
		return Vector3.INF
	return r.pivot.global_transform * Vector3(0.0, blade_height * 0.3, _length)

func is_launched(right: bool) -> bool:
	var r := _rig(right)
	return r != null and r.launched

# ---------------- per frame ----------------
func _process(delta: float) -> void:
	if _rigs.is_empty():
		return
	if not is_equal_approx(_length, _built_length):
		_rebuild_meshes()
	var prev := _progress
	_progress = move_toward(_progress, _target, 3.0 / maxf(extend_time, 0.05) * delta)
	for r in _rigs:
		_update_rig(r)
	if prev < 3.0 and _progress >= 3.0:
		extended.emit()
	if prev > 0.0 and _progress <= 0.0:
		retracted.emit()

func _update_rig(r: Rig) -> void:
	var ws := r.attach.global_basis.get_scale().x
	if ws > 0.00001 and not is_equal_approx(ws, r.last_ws):
		r.last_ws = ws
		var k := 1.0 / ws
		var basis := Basis(r.side.cross(r.axis).normalized(), r.side, r.axis).scaled(Vector3.ONE * k)
		r.pivot.transform = Transform3D(basis, r.axis * r.forearm_len * mount_start + r.side * side_offset * k)
	var p := 0.0 if r.launched else _progress
	r.pivot.visible = p > 0.0
	var a := block_length
	var b := _length * back_fraction
	r.block.visible = p > 0.0
	r.block.scale = Vector3(1.0, 1.0, clampf(p, 0.0, 1.0))
	var q2 := _ease(clampf(p - 1.0, 0.0, 1.0))
	r.back.visible = p > 1.0
	r.back.position.z = lerpf(0.0, a, q2)
	r.back.scale = Vector3(lerpf(0.88, 1.0, q2), lerpf(0.88, 1.0, q2), 1.0)
	var q3 := _ease(clampf(p - 2.0, 0.0, 1.0))
	r.tip.visible = p > 2.0
	r.tip.position.z = lerpf(a, a + b, q3)
	r.tip.scale = Vector3(lerpf(0.78, 1.0, q3), lerpf(0.78, 1.0, q3), 1.0)
	r.hitbox.set_active(r.want_hit and p >= 3.0)

func _ease(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)

func _rig(right: bool) -> Rig:
	for r in _rigs:
		if r.right == right:
			return r
	return null

# ---------------- building ----------------
func _build_rig(forearm: String, hand: String, side_sign: float, is_right: bool) -> Rig:
	var fi := _find_bone(forearm)
	var hi := _find_bone(hand)
	if fi < 0 or hi < 0:
		push_warning("BladeComponent: bones '%s' / '%s' not found. Bone names in this skeleton: %s" % [forearm, hand, _all_bone_names()])
		return null
	var r := Rig.new()
	r.right = is_right
	r.attach = BoneAttachment3D.new()
	r.attach.name = "BladeMount_" + ("R" if is_right else "L")
	skeleton.add_child(r.attach)
	r.attach.bone_name = skeleton.get_bone_name(fi)
	var hand_rest := skeleton.get_bone_rest(hi).origin
	r.forearm_len = hand_rest.length()
	r.axis = hand_rest.normalized()
	var s := side_axis - r.axis * side_axis.dot(r.axis)
	if s.length_squared() < 0.001:
		s = r.axis.cross(Vector3.RIGHT)
	r.side = s.normalized() * side_sign
	r.pivot = Node3D.new()
	r.attach.add_child(r.pivot)
	for n in ["block", "back", "tip"]:
		var h := Node3D.new()
		h.name = n
		r.pivot.add_child(h)
		r.set(n, h)
	r.hitbox = HitboxComponent.new()
	r.hitbox.show_debug_visual = show_hitboxes
	r.hitbox.source = _source
	r.pivot.add_child(r.hitbox)
	r.hitbox.visible = show_hitboxes
	r.hitbox.hit.connect(func(hb: HurtboxComponent, dmg: float): hit.emit(hb, dmg, is_right))
	return r

func _rebuild_meshes() -> void:
	_built_length = _length
	var a := block_length
	var b := _length * back_fraction
	var c := _length - a - b
	for r in _rigs:
		for holder in [r.block, r.back, r.tip]:
			for ch in holder.get_children():
				ch.queue_free()
		var box := BoxMesh.new()
		box.size = Vector3(blade_width, blade_height, a)
		box.material = _mat
		var mb := MeshInstance3D.new()
		mb.mesh = box
		mb.position = Vector3(0.0, blade_height * 0.5, a * 0.5)
		r.block.add_child(mb)
		var mk := MeshInstance3D.new()
		mk.mesh = make_prism(b, blade_width, blade_height, 0.0)
		mk.material_override = _mat
		r.back.add_child(mk)
		var mt := MeshInstance3D.new()
		mt.mesh = make_prism(c, blade_width, blade_height, c * tip_fraction)
		mt.material_override = _mat
		r.tip.add_child(mt)
		r.hitbox.set_blade(blade_width, _length)
		r.hitbox.position = Vector3(0.0, blade_height * 0.5, _length * 0.5)

func _all_bone_names() -> String:
	var names: PackedStringArray = []
	for i in skeleton.get_bone_count():
		names.append(skeleton.get_bone_name(i))
	return ", ".join(names)

func _find_bone(spec: String) -> int:
	for alias in spec.split(","):
		var want := alias.strip_edges()
		if want == "":
			continue
		for i in skeleton.get_bone_count():
			if skeleton.get_bone_name(i).ends_with(want):
				return i
	return -1

## Triangular prism along +Z (flat face on y = 0, ridge at y = h). tip_len > 0 tapers the end to a point.
static func make_prism(length: float, w: float, h: float, tip_len: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var hw := w * 0.5
	var z1 := length - tip_len
	var a0 := Vector3(-hw, 0.0, 0.0)
	var b0 := Vector3(hw, 0.0, 0.0)
	var c0 := Vector3(0.0, h, 0.0)
	var a1 := Vector3(-hw, 0.0, z1)
	var b1 := Vector3(hw, 0.0, z1)
	var c1 := Vector3(0.0, h, z1)
	_tri(st, a0, c0, b0)
	_quad(st, a0, b0, b1, a1)
	_quad(st, a0, a1, c1, c0)
	_quad(st, b0, c0, c1, b1)
	if tip_len > 0.001:
		var t := Vector3(0.0, h * 0.3, length)
		_tri(st, a1, b1, t)
		_tri(st, a1, t, c1)
		_tri(st, b1, c1, t)
	else:
		_tri(st, a1, b1, c1)
	st.generate_normals()
	return st.commit()

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_tri(st, a, b, c)
	_tri(st, a, c, d)
