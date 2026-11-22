class_name WeaponComponent extends Node
## Piercer: melee (arm blade) + launcher (single / dual). All timing is code-driven, so it works
## with zero animations. The blade is a visible box that is also the collision shape; during an
## attack it sweeps a path (see AttackData) so you can see exactly what can be hit.

signal mode_changed(mode: Mode)
signal attack_started(attack_id: StringName)
signal attack_finished(attack_id: StringName)
signal hit_landed(target: Node, damage: float)
signal charge_changed(ratio: float)
signal charge_maxed
signal dual_charge_changed(ratio: float)
signal launcher_fired(dual: bool)
signal launcher_cooldown_changed(remaining: float, total: float)
signal launcher_ready

enum Mode { UNARMED, MELEE, LAUNCHER, LAUNCHER_DUAL }

@export_group("Piercer customisation")
## 0 = short blade (fast, weak)  ...  1 = long blade (slow, strong)
@export_range(0.0, 1.0) var blade_length := 0.5
@export var blade_min_length := 0.7
@export var blade_max_length := 1.8
@export var min_damage_scale := 0.6
@export var max_damage_scale := 1.6
@export var max_speed_scale := 1.15
@export var min_speed_scale := 0.85
## Right shoulder relative to the model (+Z forward, right = -X). Left is mirrored. Used to aim arm swings.
@export var shoulder_offset := Vector3(-0.3, 1.3, 0.1)
## While there are no attack animations, the arms swing along each AttackData path using IK.
## Turn off once your attack animations drive the arms; hit windows still come from AttackData.
@export var procedural_swings := true

@export_group("Melee attacks (leave empty for defaults)")
@export var slash_1: AttackData
@export var slash_2: AttackData
@export var air_slash: AttackData
@export var run_stab: AttackData
@export var flow_attack: AttackData
@export var charge_attack: AttackData
@export var plunge_attack: AttackData
@export var combo_window := 0.4
## Hold attack this long in air = plunge, in Flow = charge attack
@export var hold_threshold := 0.25
@export var charge_max_time := 1.5
@export var charge_max_damage_scale := 3.0
@export var plunge_speed := 60.0

@export_group("Launcher")
@export var launcher_damage := 40.0
## Base 60s. Lower while testing.
@export var launcher_cooldown := 60.0
@export var melee_cooldown_reduction := 4.0
@export var dual_hold_time := 5.0
@export var projectile_speed := 80.0
@export var aim_range := 150.0
@export_flags_3d_physics var aim_mask := 21
@export var laser_color := Color(1.0, 0.1, 0.1)

var mode := Mode.UNARMED
var aim_point := Vector3.ZERO

var _body: CharacterBody3D
var _movement: MovementComponent
var _camera: CameraComponent
var _blades: BladeComponent
var _ik: IKComponent
var _lock_on: LockOnComponent

var _attack: AttackData
var _attack_time := 0.0
var _combo_index := 0
var _combo_timer := 0.0
var _buffered := false
var _attack_held := false
var _attack_hold_time := 0.0
var _hold_decided := true
var _charging := false
var _charge_time := 0.0
var _charge_maxed := false
var _plunge_diving := false
var _atk_right := true
var _atk_left := true

var _cooldown := 0.0
var _dual_armed := false
var _dual_time := 0.0
var _prev_melee := false
var _lasers: Array[MeshInstance3D] = []
var _dots: Array[MeshInstance3D] = []

func _ready() -> void:
	if slash_1 == null:
		slash_1 = AttackData.make(&"slash_1", 12.0, 0.45, 0.12, 0.32, 5.0, 0.15, AttackData.Swing.ARC, -60.0, 70.0, 5.0, 0.0, 0.0, 0.3)
	if slash_2 == null:
		slash_2 = AttackData.make(&"slash_2", 14.0, 0.5, 0.14, 0.34, 5.0, 0.15, AttackData.Swing.ARC, 70.0, -60.0, 5.0, 0.0, 0.0, 0.3)
	if air_slash == null:
		air_slash = AttackData.make(&"air_slash", 16.0, 0.5, 0.05, 0.45, 0.0, 0.0, AttackData.Swing.ARC, 0.0, 360.0, 0.0, 0.0, 0.0, 1.0)
	if run_stab == null:
		run_stab = AttackData.make(&"run_stab", 18.0, 0.5, 0.1, 0.3, 16.0, 0.25, AttackData.Swing.THRUST, 0.0, 0.0, 0.0, 0.2, 1.2, 1.0)
	if flow_attack == null:
		flow_attack = AttackData.make(&"flow_attack", 25.0, 0.6, 0.05, 0.5, 38.0, 0.45, AttackData.Swing.THRUST, 0.0, 0.0, 0.0, 0.3, 1.6, 1.0)
	if charge_attack == null:
		charge_attack = AttackData.make(&"charge_attack", 45.0, 0.8, 0.0, 0.65, 42.0, 0.55, AttackData.Swing.ARC, 0.0, 720.0, 0.0, 0.0, 0.0, 0.0)
	if plunge_attack == null:
		plunge_attack = AttackData.make(&"plunge", 30.0, 0.45, 0.0, 0.3, 0.0, 0.0, AttackData.Swing.PLUNGE, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	slash_1.arm = AttackData.Arm.RIGHT if slash_1.arm == AttackData.Arm.BOTH else slash_1.arm
	for i in 2:
		var laser := _make_laser()
		_lasers.append(laser)
		_dots.append(laser.get_child(0) as MeshInstance3D)

func setup(body: CharacterBody3D, movement: MovementComponent, camera: CameraComponent, blades: BladeComponent, ik: IKComponent, lock_on: LockOnComponent) -> void:
	_body = body
	_movement = movement
	_camera = camera
	_blades = blades
	_ik = ik
	_lock_on = lock_on
	_blades.hit.connect(_on_blade_hit)
	_movement.landed.connect(_on_landed)

# ======================================================================
# Queries
# ======================================================================
func is_launcher_mode() -> bool:
	return mode == Mode.LAUNCHER or mode == Mode.LAUNCHER_DUAL

func get_damage_scale() -> float:
	return lerpf(min_damage_scale, max_damage_scale, blade_length)

## Movement penalty of a long blade (only while blades are out in melee mode)
func get_speed_scale() -> float:
	if mode != Mode.MELEE:
		return 1.0
	return lerpf(max_speed_scale, min_speed_scale, blade_length)

func get_cooldown_left() -> float:
	return _cooldown

func _busy() -> bool:
	return _attack != null or _charging

func _blade_len() -> float:
	return lerpf(blade_min_length, blade_max_length, blade_length)

# ======================================================================
# Input handlers
# ======================================================================
func toggle_blades() -> void:
	if _body == null or _busy() or is_launcher_mode():
		return
	_set_mode(Mode.UNARMED if mode == Mode.MELEE else Mode.MELEE)

func on_launcher_pressed() -> void:
	if _body == null or _busy():
		return
	if is_launcher_mode():
		_dual_armed = true
		_dual_time = 0.0
	else:
		_prev_melee = mode == Mode.MELEE
		_set_mode(Mode.LAUNCHER)

func on_launcher_released() -> void:
	if _dual_armed:
		_dual_armed = false
		dual_charge_changed.emit(0.0)
		_set_mode(Mode.MELEE if _prev_melee else Mode.UNARMED)

func on_attack_pressed() -> void:
	if _body == null:
		return
	if is_launcher_mode():
		_fire()
	elif mode == Mode.MELEE:
		_attack_held = true
		_attack_hold_time = 0.0
		_hold_decided = false
		if _movement.mode == MovementComponent.Mode.FLOW or not _movement.grounded:
			return  # decided on hold / release
		_try_ground_attack()

func on_attack_released() -> void:
	_attack_held = false
	if _charging:
		_release_charge()
		return
	if mode == Mode.MELEE and not _hold_decided:
		_hold_decided = true
		_tap_special()

func on_died() -> void:
	cancel_all()
	_set_mode(Mode.UNARMED)

func cancel_all() -> void:
	if _blades:
		_blades.set_hit_active(false, false)
	if _ik:
		_ik.clear_attack_pose()
	_attack = null
	_charging = false
	_plunge_diving = false
	_attack_held = false
	_dual_armed = false
	if _movement:
		_movement.stop_plunge()
		_movement.movement_scale = 1.0
	attack_finished.emit(&"")

# ======================================================================
# Ticks
# ======================================================================
func _physics_process(delta: float) -> void:
	if _body == null:
		return
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
		launcher_cooldown_changed.emit(_cooldown, launcher_cooldown)
		if _cooldown == 0.0:
			launcher_ready.emit()
			if is_launcher_mode() and _blades:
				_blades.restore()
	if _combo_timer > 0.0:
		_combo_timer -= delta
	if _dual_armed and mode == Mode.LAUNCHER:
		_dual_time += delta
		dual_charge_changed.emit(clampf(_dual_time / maxf(dual_hold_time, 0.01), 0.0, 1.0))
		if _dual_time >= dual_hold_time:
			_dual_armed = false
			dual_charge_changed.emit(0.0)
			_set_mode(Mode.LAUNCHER_DUAL)
	if mode == Mode.MELEE and _attack_held and not _hold_decided:
		_attack_hold_time += delta
		if _attack_hold_time >= hold_threshold:
			_hold_decided = true
			_hold_action()
	if _charging:
		_tick_charge(delta)
	_tick_attack(delta)

func _process(_delta: float) -> void:
	if _blades:
		_blades.set_length(_blade_len())
	_update_aim()

# ======================================================================
# Blade / arm helpers (model space: +Z forward, right = -X)
# ======================================================================
func _dir_from(yaw_deg: float, pitch_deg: float) -> Vector3:
	var a := deg_to_rad(yaw_deg)
	var p := deg_to_rad(pitch_deg)
	return Vector3(sin(a) * cos(p), sin(p), cos(a) * cos(p)).normalized()

func _swing_dir(d: AttackData, p: float) -> Vector3:
	match d.swing:
		AttackData.Swing.THRUST:
			return _dir_from(d.arc_start_deg, d.arc_pitch_deg)
		AttackData.Swing.PLUNGE:
			return Vector3.DOWN
	return _dir_from(lerpf(d.arc_start_deg, d.arc_end_deg, p), d.arc_pitch_deg)

func _drive_swing(d: AttackData, p: float, right_on: bool, left_on: bool) -> void:
	if not procedural_swings or _ik == null:
		return
	var dir := _swing_dir(d, p)
	var pull := lerpf(0.6, 0.0, p) if d.swing == AttackData.Swing.THRUST else 0.0
	var m := _movement.model
	var rt := m.to_global(shoulder_offset + dir * 3.0)
	var lt := m.to_global(Vector3(-shoulder_offset.x, shoulder_offset.y, shoulder_offset.z) + dir * 3.0)
	_ik.set_attack_pose(right_on, left_on, rt, lt, pull)

# ======================================================================
# Melee
# ======================================================================
func _try_ground_attack() -> void:
	_hold_decided = true
	if _attack != null:
		_buffered = true
		return
	if _movement.run_enabled and _movement.move_input.length() > 0.2:
		_start_attack(run_stab)
		return
	var idx := _combo_index if _combo_timer > 0.0 else 0
	_start_attack(slash_1 if idx % 2 == 0 else slash_2)
	_combo_index = idx + 1

func _tap_special() -> void:
	if _attack != null:
		return
	if _movement.mode == MovementComponent.Mode.FLOW:
		_start_attack(flow_attack)
	elif not _movement.grounded:
		_start_attack(air_slash)

func _hold_action() -> void:
	if _attack != null:
		return
	if _movement.mode == MovementComponent.Mode.FLOW:
		_begin_charge()
	elif not _movement.grounded:
		_begin_plunge()

func _start_attack(data: AttackData, damage_mult := 1.0) -> void:
	_attack = data
	_attack_time = 0.0
	_buffered = false
	_atk_right = data.arm != AttackData.Arm.LEFT
	_atk_left = data.arm != AttackData.Arm.RIGHT
	_blades.set_damage(data.damage * get_damage_scale() * damage_mult)
	_blades.set_hit_active(false, false)
	_movement.movement_scale = data.move_scale
	_movement.snap_face_to_input()
	if data.lunge_speed > 0.0:
		_movement.start_impulse(_movement.get_facing_vector() * data.lunge_speed, data.lunge_time)
	_drive_swing(data, 0.0, _atk_right, _atk_left)
	attack_started.emit(data.id)

func _tick_attack(delta: float) -> void:
	if _attack == null:
		return
	if _plunge_diving:
		_drive_swing(_attack, 1.0, _atk_right, _atk_left)
		_blades.set_hit_active(_atk_right, _atk_left)   # dive hurts too; landing resets the hit list
		return
	_attack_time += delta
	var window := maxf(_attack.hit_end - _attack.hit_start, 0.001)
	var p := clampf((_attack_time - _attack.hit_start) / window, 0.0, 1.0)
	_drive_swing(_attack, p, _atk_right, _atk_left)
	var live := _attack_time >= _attack.hit_start and _attack_time <= _attack.hit_end
	_blades.set_hit_active(_atk_right and live, _atk_left and live)
	if _attack_time >= _attack.duration:
		_finish_attack()

func _finish_attack() -> void:
	var id := _attack.id
	_blades.set_hit_active(false, false)
	if _ik:
		_ik.clear_attack_pose()
	_movement.movement_scale = 1.0
	_attack = null
	_combo_timer = combo_window
	attack_finished.emit(id)
	if _buffered:
		_buffered = false
		if _movement.grounded and mode == Mode.MELEE:
			_try_ground_attack()

func _begin_charge() -> void:
	_charging = true
	_charge_time = 0.0
	_charge_maxed = false
	_movement.movement_scale = 0.35
	attack_started.emit(&"charge_windup")
	charge_changed.emit(0.0)

func _tick_charge(delta: float) -> void:
	if _movement.mode != MovementComponent.Mode.FLOW:
		_charging = false
		_movement.movement_scale = 1.0
		charge_changed.emit(0.0)
		attack_finished.emit(&"charge_windup")
		return
	_charge_time += delta
	var r := clampf(_charge_time / maxf(charge_max_time, 0.01), 0.0, 1.0)
	charge_changed.emit(r)
	if r >= 1.0 and not _charge_maxed:
		_charge_maxed = true
		charge_maxed.emit()

func _release_charge() -> void:
	var r := clampf(_charge_time / maxf(charge_max_time, 0.01), 0.0, 1.0)
	_charging = false
	charge_changed.emit(0.0)
	_movement.movement_scale = 1.0
	_movement.end_flow(false)   # charge attack ends the supersprint
	_start_attack(charge_attack, lerpf(1.0, charge_max_damage_scale, r))

func _begin_plunge() -> void:
	_plunge_diving = true
	_start_attack(plunge_attack)
	_movement.start_plunge(plunge_speed)

func _on_landed() -> void:
	if _plunge_diving:
		_plunge_diving = false
		_attack_time = 0.0
		_blades.clear_hits()   # slam can hit again

func _on_blade_hit(hurtbox: HurtboxComponent, dmg: float, _right: bool) -> void:
	_cooldown = maxf(_cooldown - melee_cooldown_reduction, 0.0)
	hit_landed.emit(hurtbox.get_parent(), dmg)

# ======================================================================
# Launcher
# ======================================================================
func _fire() -> void:
	if _cooldown > 0.0:
		return
	var dual := mode == Mode.LAUNCHER_DUAL
	var sides: Array[bool] = [true]
	if dual:
		sides.append(false)
	var ex: Array[RID] = [_body.get_rid()]
	for right in sides:
		var o := _muzzle(right)
		var p := PiercerProjectile.new()
		p.damage = launcher_damage
		p.speed = projectile_speed
		p.collision_mask = aim_mask
		p.exclude = ex
		p.blade_length = _blades.get_length() if _blades else 1.2
		get_tree().current_scene.add_child(p)
		p.launch(o, aim_point - o, _body)
		if _blades:
			_blades.launch(right)
	if _ik:
		_ik.play_recoil(true, dual)
	_cooldown = launcher_cooldown
	launcher_fired.emit(dual)
	launcher_cooldown_changed.emit(_cooldown, launcher_cooldown)

func _muzzle(right: bool) -> Vector3:
	if _blades and _blades.has_blade(right):
		var tip := _blades.get_tip_position(right)
		if tip.is_finite():
			return tip
	if _ik:
		var hand := _ik.get_hand_position(right)
		if hand.is_finite():
			return hand + (aim_point - hand).normalized() * 0.45
	var side := _movement.get_facing_vector().cross(Vector3.UP) * (0.3 if right else -0.3)
	return _body.global_position + Vector3.UP * 1.3 + side + _movement.get_facing_vector() * 0.4

func _update_aim() -> void:
	if _body == null:
		return
	if not is_launcher_mode():
		for l in _lasers:
			l.visible = false
		if _ik:
			_ik.set_aim(false, false, Vector3.ZERO)
		return
	if _lock_on and _lock_on.has_target():
		aim_point = _lock_on.get_target_point()
	else:
		var ex: Array[RID] = [_body.get_rid()]
		aim_point = _camera.cast_aim_ray(aim_range, aim_mask, ex)["position"]
	var dual := mode == Mode.LAUNCHER_DUAL
	if _ik:
		_ik.set_aim(true, dual, aim_point)
	_set_laser(0, _laser_origin(true))
	if dual:
		_set_laser(1, _laser_origin(false))
	else:
		_lasers[1].visible = false

func _laser_origin(right: bool) -> Vector3:
	if _blades and _blades.is_launched(right) and _ik:
		var hand := _ik.get_hand_position(right)
		if hand.is_finite():
			return hand + (aim_point - hand).normalized() * 0.3
	return _muzzle(right)

func _set_laser(i: int, from: Vector3) -> void:
	var ex: Array[RID] = [_body.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(from, aim_point, aim_mask, ex)
	q.collide_with_areas = true
	var hit: Dictionary = _body.get_world_3d().direct_space_state.intersect_ray(q)
	var to: Vector3 = hit.position if not hit.is_empty() else aim_point
	var v := to - from
	var length := v.length()
	var laser := _lasers[i]
	if length < 0.05:
		laser.visible = false
		return
	var dir := v / length
	var q_rot := Quaternion(Vector3.UP, dir) if dir.dot(Vector3.UP) > -0.9999 else Quaternion(Vector3.RIGHT, PI)
	laser.visible = true
	(laser.mesh as CylinderMesh).height = length
	laser.global_transform = Transform3D(Basis(q_rot), from + v * 0.5)
	_dots[i].position = Vector3(0.0, length * 0.5, 0.0)

func _make_laser() -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = laser_color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.008
	cyl.radial_segments = 6
	cyl.rings = 1
	cyl.height = 1.0
	cyl.material = mat
	var laser := MeshInstance3D.new()
	laser.mesh = cyl
	laser.top_level = true
	laser.visible = false
	laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 0.05
	sphere.height = 0.1
	sphere.material = mat
	var dot := MeshInstance3D.new()
	dot.mesh = sphere
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	laser.add_child(dot)
	add_child(laser)
	return laser

func _set_mode(m: Mode) -> void:
	if m == mode:
		return
	var was_launcher := is_launcher_mode()
	mode = m
	if m != Mode.MELEE and (_attack != null or _charging):
		cancel_all()
	if _blades:
		if m == Mode.UNARMED:
			_blades.retract()
		else:
			_blades.extend()
		if was_launcher and not is_launcher_mode():
			_blades.restore()          # blades re-materialise when leaving launcher mode
		elif is_launcher_mode() and _cooldown > 0.0:
			_blades.hide_all()         # blades are still "missing" while the launcher recharges
		if m == Mode.LAUNCHER_DUAL:
			dual_charge_changed.emit(0.0)
	mode_changed.emit(m)
