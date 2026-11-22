class_name DebugHUD extends CanvasLayer
## Press F1 to show / hide. Shows the controls (from res://CONTROLS.txt) plus live state.

@export var show_hud := true

var _label := Label.new()
var _player: Player
var _controls_text := ""
var _flow := 0.0
var _t := 0.0

func _ready() -> void:
	layer = 100
	_label.position = Vector2(14, 10)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label)
	if FileAccess.file_exists("res://CONTROLS.txt"):
		_controls_text = FileAccess.get_file_as_string("res://CONTROLS.txt")
	else:
		_controls_text = "(put CONTROLS.txt in the project root)"

func setup(p: Player) -> void:
	_player = p
	p.input_component.flow_charge_changed.connect(func(r: float): _flow = r)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F1:
		show_hud = not show_hud

func _process(delta: float) -> void:
	_label.visible = show_hud
	_t += delta
	if not show_hud or _player == null or _t < 0.1:
		return
	_t = 0.0
	var m := _player.movement_component
	var w := _player.weapon_component
	var s := "[F1 hide]  speed %.1f m/s | run %s | %s | %s\n" % [m.get_horizontal_speed(), "ON" if m.run_enabled else "off", MovementComponent.Mode.keys()[m.mode], "ground" if m.grounded else "air"]
	s += "weapon %s | launcher cd %.1fs | dash cd %.1fs | lock %s | flow charge %d%%\n\n" % [WeaponComponent.Mode.keys()[w.mode], w.get_cooldown_left(), m.get_dash_cooldown_left(), "yes" if _player.lock_on_component.has_target() else "no", int(_flow * 100.0)]
	_label.text = s + _controls_text
