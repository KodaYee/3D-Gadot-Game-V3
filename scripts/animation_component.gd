class_name AnimationComponent extends Node
## Drop-in animation slots: drag Animation resources onto the "Anim ..." slots in the inspector.
## Empty slots are skipped, so the game runs with zero animations.
##
## The AnimationTree is built in code:
##   BlendTree
##     loco  (state machine, whole body)
##        locomotion = BlendSpace1D by speed: idle -> walk -> jog -> run
##        strafe_walk / strafe_jog / strafe_run = BlendSpace2D (forward/back/left/right), used in lock-on + launcher aim
##        flow, jump, fall, double_jump, land, charge_jump, dash, air_dash, attacks, death
##     upper (state machine, UPPER BODY ONLY) = blades_out / launcher_aim / launcher_dual / (optional attacks)
##     upper_blend = Blend2 with a bone filter: legs keep the loco animation, spine and up use the upper animation
## Even with no upper animations, the arms still aim procedurally via IKComponent.

signal tree_built

@export var model_root: Node3D                   # optional, auto = first Node3D under ModelPivot
@export var blend_time := 0.15
@export var blend_smoothing := 12.0

@export_group("Import helper")
## Drag AnimationLibrary files here (FBX imported with "Import As: AnimationLibrary").
## Name each file after its slot (jog.fbx, strafe_walk_left.fbx, ...). The first animation inside is used.
## Slots filled by hand below win over libraries.
@export var animation_libraries: Array[AnimationLibrary] = []

@export_group("Landing")
## 0 = use the land animation's own length
@export var land_time := 0.0
## Landing while moving faster than this (or with the stick pushed) plays the land roll
@export var land_roll_min_speed := 4.0

@export_group("Upper body layer")
## Bones from this one upward (suffix match) are driven by the upper layer
@export var upper_body_root_bone := "Spine"
@export var upper_blend_speed := 10.0
## Play slash_1 / slash_2 / run_stab only on the upper body so legs keep moving
@export var attacks_on_upper_body := false

@export_group("Locomotion")
@export var anim_idle: Animation
@export var anim_walk: Animation
@export var anim_jog: Animation
@export var anim_run: Animation
@export var anim_flow: Animation

@export_group("Strafe walk (lock-on / aim)")
@export var anim_strafe_walk_forward: Animation
@export var anim_strafe_walk_back: Animation
@export var anim_strafe_walk_left: Animation
@export var anim_strafe_walk_right: Animation

@export_group("Strafe jog")
@export var anim_strafe_jog_forward: Animation
@export var anim_strafe_jog_back: Animation
@export var anim_strafe_jog_left: Animation
@export var anim_strafe_jog_right: Animation

@export_group("Strafe run")
@export var anim_strafe_run_forward: Animation
@export var anim_strafe_run_back: Animation
@export var anim_strafe_run_left: Animation
@export var anim_strafe_run_right: Animation

@export_group("Air / Movement actions")
@export var anim_jump: Animation
@export var anim_fall: Animation
@export var anim_double_jump: Animation
@export var anim_land: Animation
@export var anim_land_roll: Animation
@export var anim_charge_jump: Animation
@export var anim_dash: Animation
@export var anim_air_dash: Animation

@export_group("Melee (full body)")
@export var anim_slash_1: Animation
@export var anim_slash_2: Animation
@export var anim_air_slash: Animation
@export var anim_run_stab: Animation
@export var anim_flow_attack: Animation
@export var anim_charge_windup: Animation
@export var anim_charge_attack: Animation
@export var anim_plunge: Animation

@export_group("Upper body poses (layered over legs)")
@export var anim_upper_blades_out: Animation
@export var anim_upper_launcher_aim: Animation
@export var anim_upper_launcher_dual: Animation

@export_group("Other")
@export var anim_death: Animation

const SLOTS: Array[StringName] = [
	&"idle", &"walk", &"jog", &"run", &"flow",
	&"strafe_walk_forward", &"strafe_walk_back", &"strafe_walk_left", &"strafe_walk_right",
	&"strafe_jog_forward", &"strafe_jog_back", &"strafe_jog_left", &"strafe_jog_right",
	&"strafe_run_forward", &"strafe_run_back", &"strafe_run_left", &"strafe_run_right",
	&"jump", &"fall", &"double_jump", &"land", &"land_roll", &"charge_jump", &"dash", &"air_dash",
	&"slash_1", &"slash_2", &"air_slash", &"run_stab", &"flow_attack",
	&"charge_windup", &"charge_attack", &"plunge", &"death",
	&"upper_blades_out", &"upper_launcher_aim", &"upper_launcher_dual",
]
const LOOPING: Array[StringName] = [
	&"idle", &"walk", &"jog", &"run", &"flow",
	&"strafe_walk_forward", &"strafe_walk_back", &"strafe_walk_left", &"strafe_walk_right",
	&"strafe_jog_forward", &"strafe_jog_back", &"strafe_jog_left", &"strafe_jog_right",
	&"strafe_run_forward", &"strafe_run_back", &"strafe_run_left", &"strafe_run_right",
	&"fall", &"charge_jump", &"plunge",
	&"upper_blades_out", &"upper_launcher_aim", &"upper_launcher_dual",
]
const SINGLE_STATES: Array[StringName] = [
	&"flow", &"jump", &"fall", &"double_jump", &"land", &"land_roll", &"charge_jump", &"dash", &"air_dash",
	&"slash_1", &"slash_2", &"air_slash", &"run_stab", &"flow_attack",
	&"charge_windup", &"charge_attack", &"plunge", &"death",
]
const UPPER_ATTACKS: Array[StringName] = [&"slash_1", &"slash_2", &"run_stab"]
const LOCO := "parameters/loco/"

var _body: CharacterBody3D
var _movement: MovementComponent
var _player: AnimationPlayer
var _tree: AnimationTree
var _loco_pb: AnimationNodeStateMachinePlayback
var _upper_pb: AnimationNodeStateMachinePlayback
var _states := {}
var _upper_states := {}
var _current: StringName = &""
var _upper_current: StringName = &""
var _action: StringName = &""
var _upper_action: StringName = &""
var _weapon_mode := 0
var _dead := false
var _dash_in_air := false
var _double_jumped := false
var _restart_pending := false
var _land_timer := 0.0
var _land_state: StringName = &"land"
var _loco := 0.0
var _strafe_dir := Vector2(0.0, 1.0)
var _tier := 0
var _upper_w := 0.0

func setup(body: CharacterBody3D, movement: MovementComponent, model_pivot: Node3D) -> void:
	_body = body
	_movement = movement
	if model_root == null:
		for c in model_pivot.get_children():
			if c is Node3D and not c is Area3D:
				model_root = c
				break
	_movement.dashed.connect(func(in_air: bool): _dash_in_air = in_air)
	_movement.jumped.connect(_on_jumped)
	_movement.landed.connect(_on_landed)
	_player = AnimationPlayer.new()
	_player.name = "AnimationPlayer"
	add_child(_player)
	_register_animations()
	_build_tree()

# ---------------- public API (Player glue) ----------------
func set_weapon_mode(m: int) -> void:
	_weapon_mode = m

func play_action(id: StringName) -> void:
	if _loco_pb == null:
		return
	if attacks_on_upper_body and UPPER_ATTACKS.has(id) and _upper_states.has(id):
		_upper_action = id
		_upper_current = id
		_upper_pb.start(id, true)
		return
	if not _states.has(id):
		return
	_action = id
	if _loco_pb.get_current_node() == id:
		_loco_pb.start(id, true)
	else:
		_loco_pb.travel(id)
	_current = id

func end_action(id: StringName = &"") -> void:
	if id == &"" or id == _action:
		_action = &""
	if id == &"" or id == _upper_action:
		_upper_action = &""

func play_death() -> void:
	_dead = true
	_action = &""
	_upper_action = &""

func clear_death() -> void:
	_dead = false
	_action = &""
	_current = &""
	if _loco_pb and _states.has(&"locomotion"):
		_loco_pb.start(&"locomotion")

# ---------------- setup ----------------
func _register_animations() -> void:
	var lib: AnimationLibrary
	if _player.has_animation_library(&""):
		lib = _player.get_animation_library(&"")
	else:
		lib = AnimationLibrary.new()
		_player.add_animation_library(&"", lib)
	var found := _gather_animations()
	for slot in found:
		var c := (found[slot] as Animation).duplicate() as Animation
		c.loop_mode = Animation.LOOP_LINEAR if LOOPING.has(slot) else Animation.LOOP_NONE
		lib.add_animation(slot, c)

func _gather_animations() -> Dictionary:
	var found := {}
	for slot in SLOTS:
		var a := get("anim_" + String(slot)) as Animation
		if a != null:
			found[slot] = a
	for al in animation_libraries:
		if al == null:
			continue
		var names := al.get_animation_list()
		if names.is_empty():
			continue
		var file_slot := StringName(al.resource_path.get_file().get_basename().to_lower().replace(" ", "_").replace("-", "_"))
		var chosen_slot: StringName = &""
		var chosen: Animation = null
		if SLOTS.has(file_slot):
			chosen_slot = file_slot
			chosen = al.get_animation(names[0])
		else:
			for n in names:
				var guess := StringName(String(n).to_lower())
				if SLOTS.has(guess):
					chosen_slot = guess
					chosen = al.get_animation(n)
					break
		if chosen == null:
			push_warning("AnimationComponent: library '%s' does not match any slot name" % al.resource_path)
			continue
		if not found.has(chosen_slot):
			found[chosen_slot] = chosen
	return found

func _anim_node(anim_name: StringName) -> AnimationNodeAnimation:
	if not _player.has_animation(anim_name):
		return null
	var n := AnimationNodeAnimation.new()
	n.animation = anim_name
	return n

func _build_tree() -> void:
	if model_root == null or _player.get_animation_list().is_empty():
		return   # nothing to animate yet
	var loco_sm := AnimationNodeStateMachine.new()

	var loco := AnimationNodeBlendSpace1D.new()
	loco.min_space = 0.0
	loco.max_space = _movement.get_run_speed() + 1.0
	for pair in [[&"idle", 0.0], [&"walk", _movement.walk_speed], [&"jog", _movement.jog_speed], [&"run", _movement.get_run_speed()]]:
		var n := _anim_node(pair[0])
		if n:
			loco.add_blend_point(n, pair[1])
	if loco.get_blend_point_count() > 0:
		_add_state(loco_sm, _states, &"locomotion", loco)

	for tier in ["walk", "jog", "run"]:
		var bs := _make_strafe(tier)
		if bs:
			_add_state(loco_sm, _states, StringName("strafe_" + tier), bs)

	for s in SINGLE_STATES:
		var n := _anim_node(s)
		if n:
			_add_state(loco_sm, _states, s, n)
	if _states.is_empty():
		return
	_connect_all(loco_sm, _states)

	var bt := AnimationNodeBlendTree.new()
	bt.add_node(&"loco", loco_sm, Vector2(0, 0))
	var upper_sm := _build_upper()
	var b2 := AnimationNodeBlend2.new()
	if upper_sm != null and _filter_upper_body(b2):
		bt.add_node(&"upper", upper_sm, Vector2(0, 200))
		bt.add_node(&"upper_blend", b2, Vector2(300, 0))
		bt.connect_node(&"upper_blend", 0, &"loco")
		bt.connect_node(&"upper_blend", 1, &"upper")
		bt.connect_node(&"output", 0, &"upper_blend")
	else:
		_upper_states.clear()
		bt.connect_node(&"output", 0, &"loco")

	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	_tree.tree_root = bt
	add_child(_tree)
	_tree.root_node = _tree.get_path_to(model_root)
	_tree.anim_player = _tree.get_path_to(_player)
	_player.root_node = _player.get_path_to(model_root)
	_tree.active = true
	_loco_pb = _tree.get("parameters/loco/playback") as AnimationNodeStateMachinePlayback
	var first: StringName = &"locomotion" if _states.has(&"locomotion") else _states.keys()[0]
	_loco_pb.start(first)
	_current = first
	if not _upper_states.is_empty():
		_upper_pb = _tree.get("parameters/upper/playback") as AnimationNodeStateMachinePlayback
		_upper_current = _upper_states.keys()[0]
		_upper_pb.start(_upper_current)
	tree_built.emit()

func _make_strafe(tier: String) -> AnimationNodeBlendSpace2D:
	var bs := AnimationNodeBlendSpace2D.new()
	bs.min_space = Vector2(-1.0, -1.0)
	bs.max_space = Vector2(1.0, 1.0)
	var orders := {"walk": ["walk", "jog", "run"], "jog": ["jog", "walk", "run"], "run": ["run", "jog", "walk"]}
	var dirs := {"forward": Vector2(0, 1), "back": Vector2(0, -1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}
	for d in dirs:
		var n: AnimationNodeAnimation = null
		for t in orders[tier]:
			n = _anim_node(StringName("strafe_%s_%s" % [t, d]))
			if n:
				break
		if n == null and d == "forward":
			n = _anim_node(StringName(tier))
		if n:
			bs.add_blend_point(n, dirs[d])
	return bs if bs.get_blend_point_count() >= 3 else null

func _build_upper() -> AnimationNodeStateMachine:
	var sm := AnimationNodeStateMachine.new()
	for pair in [[&"blades_out", &"upper_blades_out"], [&"launcher_aim", &"upper_launcher_aim"], [&"launcher_dual", &"upper_launcher_dual"]]:
		var n := _anim_node(pair[1])
		if n:
			_add_state(sm, _upper_states, pair[0], n)
	if attacks_on_upper_body:
		for a in UPPER_ATTACKS:
			var n := _anim_node(a)
			if n:
				_add_state(sm, _upper_states, a, n)
	if _upper_states.is_empty():
		return null
	_connect_all(sm, _upper_states)
	return sm

## Only tracks of Spine and everything above it are blended in from the upper layer
func _filter_upper_body(b2: AnimationNodeBlend2) -> bool:
	var found := model_root.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return false
	var sk := found[0] as Skeleton3D
	var spine := -1
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).ends_with(upper_body_root_bone):
			spine = i
			break
	if spine < 0:
		push_warning("AnimationComponent: bone '%s' not found, upper layer disabled" % upper_body_root_bone)
		return false
	var base := str(model_root.get_path_to(sk))
	b2.filter_enabled = true
	for i in sk.get_bone_count():
		var j := i
		while j >= 0:
			if j == spine:
				b2.set_filter_path(NodePath(base + ":" + sk.get_bone_name(i)), true)
				break
			j = sk.get_bone_parent(j)
	return true

func _add_state(sm: AnimationNodeStateMachine, registry: Dictionary, state_name: StringName, node: AnimationRootNode) -> void:
	sm.add_node(state_name, node)
	registry[state_name] = true

func _connect_all(sm: AnimationNodeStateMachine, registry: Dictionary) -> void:
	var names := registry.keys()
	for a in names:
		for b in names:
			if a != b:
				var t := AnimationNodeStateMachineTransition.new()
				t.xfade_time = blend_time
				t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
				sm.add_transition(a, b, t)

# ---------------- runtime ----------------
func _on_jumped(kind: StringName) -> void:
	_double_jumped = kind == &"double_jump"
	_restart_pending = true

func _on_landed() -> void:
	_double_jumped = false
	var moving := _movement.get_horizontal_speed() > land_roll_min_speed or _movement.move_input.length() > 0.3
	var st: StringName = &"land_roll" if (moving and _states.has(&"land_roll")) else &"land"
	if not _states.has(st):
		return
	_land_state = st
	if land_time > 0.0:
		_land_timer = land_time
	else:
		_land_timer = clampf(_player.get_animation(st).length, 0.05, 2.0)

func _process(delta: float) -> void:
	if _tree == null or _loco_pb == null:
		return
	if _land_timer > 0.0:
		_land_timer -= delta
	var k := 1.0 - exp(-blend_smoothing * delta)
	var spd := _movement.get_horizontal_speed()
	_loco = lerpf(_loco, spd, k)
	var lv := _movement.get_local_velocity()
	var l1 := absf(lv.x) + absf(lv.y)
	if l1 > 0.3:
		_strafe_dir = _strafe_dir.lerp(lv / l1, k)
	_update_tier(spd)
	if _states.has(&"locomotion"):
		_tree.set(LOCO + "locomotion/blend_position", _loco)
	for t in ["walk", "jog", "run"]:
		if _states.has(StringName("strafe_" + t)):
			_tree.set(LOCO + "strafe_%s/blend_position" % t, _strafe_dir)

	var want := _desired_state()
	if not _states.has(want):
		want = &"locomotion"
	if _restart_pending and (want == &"jump" or want == &"double_jump"):
		_restart_pending = false
		if _current == want:
			_loco_pb.start(want, true)
		else:
			_loco_pb.travel(want)
		_current = want
	elif want != _current and _states.has(want):
		_current = want
		_loco_pb.travel(want)
	_update_upper(delta)

func _update_upper(delta: float) -> void:
	if _upper_pb == null:
		return
	var us := _desired_upper()
	var full_body := _movement.mode != MovementComponent.Mode.NORMAL or _dead or (_action != &"" and not UPPER_ATTACKS.has(_action))
	var target := 1.0 if (us != &"" and not full_body) else 0.0
	_upper_w = lerpf(_upper_w, target, 1.0 - exp(-upper_blend_speed * delta))
	_tree.set("parameters/upper_blend/blend_amount", _upper_w)
	if us != &"" and us != _upper_current:
		_upper_current = us
		_upper_pb.travel(us)

func _desired_upper() -> StringName:
	if _upper_action != &"":
		return _upper_action
	match _weapon_mode:
		3:
			if _upper_states.has(&"launcher_dual"):
				return &"launcher_dual"
			if _upper_states.has(&"launcher_aim"):
				return &"launcher_aim"
		2:
			if _upper_states.has(&"launcher_aim"):
				return &"launcher_aim"
		1:
			if _upper_states.has(&"blades_out"):
				return &"blades_out"
	return &""

func _update_tier(spd: float) -> void:
	var up1 := (_movement.walk_speed + _movement.jog_speed) * 0.5
	var up2 := (_movement.jog_speed + _movement.get_run_speed()) * 0.5
	if _tier == 0 and spd > up1 + 0.3:
		_tier = 1
	elif _tier == 1:
		if spd > up2 + 0.3:
			_tier = 2
		elif spd < up1 - 0.3:
			_tier = 0
	elif _tier == 2 and spd < up2 - 0.3:
		_tier = 1

func _strafe_state() -> StringName:
	var names := ["strafe_walk", "strafe_jog", "strafe_run"]
	for idx in [_tier, 1, 0, 2]:
		if _states.has(StringName(names[idx])):
			return StringName(names[idx])
	return &"locomotion"

func _desired_state() -> StringName:
	if _dead:
		return &"death"
	if _action != &"":
		return _action
	match _movement.mode:
		MovementComponent.Mode.DASH:
			return &"air_dash" if (_dash_in_air and _states.has(&"air_dash")) else &"dash"
		MovementComponent.Mode.FLOW:
			return &"flow"
	if _movement.is_charging_jump():
		return &"charge_jump"
	if not _movement.grounded:
		if _double_jumped and _states.has(&"double_jump"):
			return &"double_jump"
		if _body.velocity.y > 0.5 or not _states.has(&"fall"):
			return &"jump"
		return &"fall"
	if _land_timer > 0.0:
		return _land_state
	if _movement.strafing and _movement.get_horizontal_speed() > 0.3:
		return _strafe_state()
	return &"locomotion"
