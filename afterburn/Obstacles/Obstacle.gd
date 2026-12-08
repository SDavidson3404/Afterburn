extends Area3D
class_name Obstacle

@export_enum("Jump", "False", "Slide") var dodge_capabilities: String = "False" # An indicator for how to dodge
@export var Row_Count: int = 1 # The amount of rows that this takes up
@export_enum("Left", "Single", "Right") var direction_stretched: String = "Single" # The direction it stretches in
@export var possible_main_rows: Array[int]

@export_category("Visibility")
## Applies a self-lit material to all child meshes so obstacles stay clearly visible in dim street areas.
@export var brighten_meshes: bool = true
@export var emission_strength: float = 0.25
@export var obstacle_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var hit_color: Color = Color(1.0, 0.15, 0.15, 1.0)
@export var hit_emission_strength: float = 0.8

## Shared material cache so spawned obstacles reuse materials instead of allocating a new one each time.
static var _material_cache: Dictionary = {}


func _ready() -> void:
	if brighten_meshes:
		_apply_material(obstacle_color, emission_strength)


## Turns this obstacle red when collided with by the player.
func mark_hit() -> void:
	_apply_material(hit_color, hit_emission_strength)


## Overrides child MeshInstance3D materials with a shared self-lit material for the given color and strength.
func _apply_material(color: Color, strength: float) -> void:
	var cache_key: String = "%s_%.3f" % [color.to_html(true), strength]
	var mat: StandardMaterial3D = _material_cache.get(cache_key)

	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = strength
		mat.roughness = 0.6
		_material_cache[cache_key] = mat

	for child in find_children("*", "MeshInstance3D", true, false):
		var mesh_node := child as MeshInstance3D
		if mesh_node:
			mesh_node.material_override = mat
