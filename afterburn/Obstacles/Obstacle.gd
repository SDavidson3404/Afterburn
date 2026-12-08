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

## Shared material cache so spawned obstacles reuse one material instead of allocating a new one each time.
static var _material_cache: Dictionary = {}


func _ready() -> void:
	if brighten_meshes:
		_apply_bright_material()


## Overrides child MeshInstance3D materials with a shared self-lit material.
func _apply_bright_material() -> void:
	var cache_key: String = "%s_%.3f" % [obstacle_color.to_html(true), emission_strength]
	var mat: StandardMaterial3D = _material_cache.get(cache_key)

	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_color = obstacle_color
		mat.emission_enabled = true
		mat.emission = obstacle_color
		mat.emission_energy_multiplier = emission_strength
		mat.roughness = 0.6
		_material_cache[cache_key] = mat

	for child in find_children("*", "MeshInstance3D", true, false):
		var mesh_node := child as MeshInstance3D
		if mesh_node:
			mesh_node.material_override = mat
