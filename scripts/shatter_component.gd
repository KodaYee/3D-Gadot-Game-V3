class_name ShatterComponent extends Node
## Death effect: the glass body shatters into physics shards that fly with the killing hit's velocity,
## plus a blood spray in the character's tertiary colour. No death animation needed.

@export var tertiary_color := Color(0.2, 0.9, 1.0)
@export var shard_count := 36
## Shard size range (meters)
@export var shard_size := Vector2(0.06, 0.2)
## Fraction of the hit velocity given to shards
@export var velocity_scale := 0.7
@export var max_hit_speed := 25.0
@export var spread_speed := 3.0
@export var shard_lifetime := 6.0
@export var body_height := 1.8
@export var blood_amount := 140
@export var blood_lifetime := 1.4

func shatter(origin: Vector3, hit_velocity: Vector3) -> void:
	var root := get_tree().current_scene
	var v := hit_velocity.limit_length(max_hit_speed)
	if v.length() < 0.5:
		v = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * 3.0
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(tertiary_color.r, tertiary_color.g, tertiary_color.b, 0.55).lerp(Color(0.85, 0.95, 1.0, 0.55), 0.6)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.1
	glass.emission_enabled = true
	glass.emission = tertiary_color
	glass.emission_energy_multiplier = 0.4
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in shard_count:
		var size := Vector3(randf_range(shard_size.x, shard_size.y), randf_range(shard_size.x, shard_size.y), randf_range(shard_size.x, shard_size.y) * 0.5)
		var rb := RigidBody3D.new()
		rb.collision_layer = 32
		rb.collision_mask = 1
		rb.mass = 0.2
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		rb.add_child(cs)
		var mi := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = size
		prism.material = glass
		mi.mesh = prism
		rb.add_child(mi)
		root.add_child(rb)
		rb.global_position = origin + Vector3(randf_range(-0.25, 0.25), randf_range(0.1, body_height), randf_range(-0.25, 0.25))
		rb.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var rnd := Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 1.0), randf_range(-1.0, 1.0)).normalized()
		rb.linear_velocity = v * velocity_scale * randf_range(0.6, 1.4) + rnd * spread_speed + Vector3.UP * 2.0
		rb.angular_velocity = Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
		get_tree().create_timer(shard_lifetime).timeout.connect(rb.queue_free)
	_spray_blood(root, origin, v)

func _spray_blood(root: Node, origin: Vector3, v: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = blood_amount
	p.lifetime = blood_lifetime
	p.explosiveness = 0.95
	p.direction = (v.normalized() + Vector3.UP * 0.4).normalized()
	p.spread = 40.0
	p.initial_velocity_min = 2.0 + v.length() * 0.1
	p.initial_velocity_max = 6.0 + v.length() * 0.4
	p.gravity = Vector3(0.0, -12.0, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var sphere := SphereMesh.new()
	sphere.radius = 0.03
	sphere.height = 0.06
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tertiary_color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material = mat
	p.mesh = sphere
	root.add_child(p)
	p.global_position = origin + Vector3.UP * 1.0
	p.emitting = true
	p.finished.connect(p.queue_free)
