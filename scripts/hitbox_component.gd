class_name HitboxComponent extends Area3D
## The arm blade: a thin box that is BOTH the visible blade and the collision shape.
## WeaponComponent moves it (local to ModelPivot). Cyan = idle, red = currently able to hit.
## Each hurtbox is hit once per activation.

signal hit(hurtbox: HurtboxComponent, damage: float)

@export var damage := 10.0
@export var knockback := 6.0
@export var show_debug_visual := true
## Physics layers this hitbox can hit. 16 = layer 5 = enemy hurtboxes.
@export_flags_3d_physics var hit_mask := 16
var source: Node

var _active := false
var _red_time := 0.0
var _box := BoxShape3D.new()
var _shape := CollisionShape3D.new()
var _mesh := MeshInstance3D.new()
var _mesh_box := BoxMesh.new()
var _mat := StandardMaterial3D.new()
var _hit_list: Array[HurtboxComponent] = []

func _ready() -> void:
	collision_layer = 0
	collision_mask = hit_mask
	_shape.shape = _box
	add_child(_shape)
	_mat.emission_enabled = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mesh_box.material = _mat
	_mesh.mesh = _mesh_box
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.visible = show_debug_visual
	add_child(_mesh)
	_paint()
	set_blade(0.12, 1.0)
	monitorable = false
	monitoring = false
	visible = false

func set_blade(thickness: float, length: float) -> void:
	var size := Vector3(thickness, thickness, length)
	_box.size = size
	_mesh_box.size = size

func show_blade(on: bool) -> void:
	visible = on

func set_active(on: bool) -> void:
	if on == _active:
		return
	_active = on
	if on:
		_red_time = 0.2   # keep the debug box red long enough to see
	monitoring = on
	if on:
		_hit_list.clear()
	_paint()

func clear_hits() -> void:
	_hit_list.clear()

func _paint() -> void:
	var c := Color(1.0, 0.15, 0.1, 0.85) if (_active or _red_time > 0.0) else Color(0.3, 0.9, 1.0, 0.7)
	_mat.albedo_color = c
	_mat.emission = c

func _process(delta: float) -> void:
	if _red_time > 0.0:
		_red_time -= delta
		if _red_time <= 0.0:
			_paint()

func _physics_process(_delta: float) -> void:
	if not _active:
		return
	for a in get_overlapping_areas():
		if a is HurtboxComponent and not _hit_list.has(a):
			_hit_list.append(a)
			var dir: Vector3 = a.global_position - global_position
			if source is Node3D:
				dir = a.global_position - (source as Node3D).global_position
			dir.y = 0.0
			a.take_hit(damage, source, dir.normalized() * knockback)
			hit.emit(a, damage)
