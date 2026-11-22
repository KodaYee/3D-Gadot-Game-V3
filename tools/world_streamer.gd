class_name WorldStreamer extends Node
## Loads / unloads WorldCell scenes around the player using background threads.
## Add ONE of these to your main scene and fill in `cells`.
## Build each chunk as its own scene with its origin at the cell's centre.

signal cell_loaded(id: StringName, node: Node3D)
signal cell_unloaded(id: StringName)

@export var cells: Array[WorldCell] = []
@export var target_group := &"player"
@export var check_interval := 0.25
## How many finished cells get added to the tree per frame (avoids hitches)
@export var instantiate_per_frame := 1

var _container := Node3D.new()
var _loaded := {}     # id -> Node3D
var _loading := {}    # id -> WorldCell
var _target: Node3D
var _timer := 0.0

func _ready() -> void:
	_container.name = "LoadedCells"
	add_child(_container)

func is_cell_loaded(id: StringName) -> bool:
	return _loaded.has(id)

func get_cell_node(id: StringName) -> Node3D:
	return _loaded.get(id)

func force_load(id: StringName) -> void:
	for c in cells:
		if c.id == id and not _loaded.has(id) and not _loading.has(id):
			_request(c)

func unload_all() -> void:
	for c in cells:
		if _loaded.has(c.id):
			_unload(c)

func _process(delta: float) -> void:
	_poll_loading()
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = check_interval
	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group(target_group) as Node3D
		if _target == null:
			return
	var tp := _target.global_position
	for c in cells:
		var d := tp.distance_to(c.center)
		if _loaded.has(c.id):
			if not c.always_loaded and d > c.unload_radius:
				_unload(c)
		elif not _loading.has(c.id):
			if c.always_loaded or d <= c.load_radius:
				_request(c)

func _request(c: WorldCell) -> void:
	if c.scene_path == "":
		return
	if ResourceLoader.load_threaded_request(c.scene_path) == OK:
		_loading[c.id] = c
	else:
		push_warning("WorldStreamer: cannot load '%s'" % c.scene_path)

func _poll_loading() -> void:
	if _loading.is_empty():
		return
	var budget := instantiate_per_frame
	var done: Array = []
	for id in _loading:
		var c: WorldCell = _loading[id]
		var status := ResourceLoader.load_threaded_get_status(c.scene_path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			if budget <= 0:
				continue
			budget -= 1
			_instantiate(c, ResourceLoader.load_threaded_get(c.scene_path) as PackedScene)
			done.append(id)
		elif status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			push_warning("WorldStreamer: failed to load '%s'" % c.scene_path)
			done.append(id)
	for id in done:
		_loading.erase(id)

func _instantiate(c: WorldCell, scene: PackedScene) -> void:
	if scene == null:
		return
	var n := scene.instantiate() as Node3D
	if n == null:
		push_warning("WorldStreamer: root of '%s' must be a Node3D" % c.scene_path)
		return
	n.name = String(c.id)
	n.position = c.center
	n.rotation_degrees = c.rotation_degrees
	_container.add_child(n)
	_loaded[c.id] = n
	cell_loaded.emit(c.id, n)

func _unload(c: WorldCell) -> void:
	var n: Node3D = _loaded[c.id]
	_loaded.erase(c.id)
	if is_instance_valid(n):
		n.queue_free()
	cell_unloaded.emit(c.id)
