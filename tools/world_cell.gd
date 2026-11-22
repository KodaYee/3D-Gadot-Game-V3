class_name WorldCell extends Resource
## One streamable chunk of the world.

@export var id: StringName = &"cell_0"
@export_file("*.tscn", "*.scn") var scene_path := ""
## Where the chunk scene's origin is placed in the world
@export var center := Vector3.ZERO
@export var rotation_degrees := Vector3.ZERO
## Loads when the player is closer than this
@export var load_radius := 150.0
## Unloads when the player is farther than this (keep > load_radius so it doesn't flicker)
@export var unload_radius := 200.0
## Always loaded (spawn area, shell, sky, ...)
@export var always_loaded := false
