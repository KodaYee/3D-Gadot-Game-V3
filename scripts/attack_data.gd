class_name AttackData extends Resource
## One melee attack. Until you have attack animations the attack is shown as the arm blade
## sweeping along a path; the blade's hitbox follows that exact path.

enum Swing { ARC, THRUST, PLUNGE }
enum Arm { RIGHT, LEFT, BOTH }

@export var id: StringName = &"slash_1"
@export var damage := 12.0
@export var duration := 0.45
@export var hit_start := 0.1
@export var hit_end := 0.3
@export var lunge_speed := 5.0
@export var lunge_time := 0.15
## 0..1 how much walking is allowed during the attack
@export var move_scale := 0.3
@export var swing := Swing.ARC
## Which blade can hit (and swings, when procedural swings are on)
@export var arm := Arm.BOTH
@export_group("Arc / Thrust direction")
## Yaw in degrees: 0 = straight ahead, + = toward the character's left. ARC sweeps start -> end.
@export var arc_start_deg := -60.0
@export var arc_end_deg := 70.0
@export var arc_pitch_deg := 0.0
@export_group("Thrust")
## Distance of the blade base from the shoulder at the start / end of the swing
@export var thrust_start := 0.2
@export var thrust_end := 1.4

static func make(p_id: StringName, p_damage: float, p_duration: float, p_hit_start: float, p_hit_end: float, p_lunge: float, p_lunge_time: float, p_swing: Swing, p_a0: float, p_a1: float, p_pitch: float, p_t0: float, p_t1: float, p_move_scale: float) -> AttackData:
	var a := AttackData.new()
	a.id = p_id
	a.damage = p_damage
	a.duration = p_duration
	a.hit_start = p_hit_start
	a.hit_end = p_hit_end
	a.lunge_speed = p_lunge
	a.lunge_time = p_lunge_time
	a.swing = p_swing
	a.arc_start_deg = p_a0
	a.arc_end_deg = p_a1
	a.arc_pitch_deg = p_pitch
	a.thrust_start = p_t0
	a.thrust_end = p_t1
	a.move_scale = p_move_scale
	return a
