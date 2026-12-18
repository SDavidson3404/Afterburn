extends Node3D

@export var gadget_scene: PackedScene
@export var power_mgr: Node
@export var target_body: Node3D

@export var min_spawn_time_gap: float = 16.0
@export var max_spawn_time_gap: float = 20.0

@export var lane_width: float = 3.0
@export var total_lanes: int = 5

var _active_gadget: Node3D = null
var _distance_traveled_since_spawn: float = 0.0
var _target_distance_for_next_spawn: float = 0.0

func _ready() -> void:
	if power_mgr:
		_target_distance_for_next_spawn = _calculate_next_spawn_distance()

func _get_player_body() -> Node3D:
	if not target_body:
		return null
	var body_node = target_body.get("body")
	return body_node as Node3D if body_node else target_body

func _physics_process(delta: float) -> void:
	# Halt spawner process while sitting in menus or when run is inactive
	if power_mgr == null or not power_mgr.get("is_run_active"):
		return

	var body := _get_player_body()
	if body == null:
		return

	# Monitor active gadget position; ignore if already queued for collection/deletion
	if is_instance_valid(_active_gadget):
		if _active_gadget.is_queued_for_deletion():
			return

		var relative_z: float = body.to_local(_active_gadget.global_position).z
		if relative_z > 5.0:
			_active_gadget.queue_free()
			_reset_cooldown_and_calculate_next()
		return

	if _target_distance_for_next_spawn <= 0.0:
		_target_distance_for_next_spawn = _calculate_next_spawn_distance()

	# Track travel distance while lane is clear using actual player body velocity
	if _active_gadget == null:
		var current_speed: float = 15.0
		if "current_speed" in body:
			current_speed = body.current_speed
		elif "current_speed" in power_mgr:
			current_speed = power_mgr.current_speed

		_distance_traveled_since_spawn += current_speed * delta

		if _distance_traveled_since_spawn >= _target_distance_for_next_spawn:
			_spawn_gadget()

func _spawn_gadget() -> void:
	if gadget_scene == null or power_mgr == null or target_body == null:
		return

	var body := _get_player_body()
	if not body:
		return

	var gadget_instance = gadget_scene.instantiate() as Node3D
	gadget_instance.set_meta("spawner", self)
	get_parent().add_child(gadget_instance)

	var spawn_distance_ahead: float = power_mgr.get_current_spawn_distance() if power_mgr.has_method("get_current_spawn_distance") else 45.0

	var spawn_pos: Vector3 = body.global_position
	spawn_pos += -body.global_transform.basis.z * spawn_distance_ahead
	spawn_pos.x = power_mgr.pick_safe_lane_x(spawn_pos.z, total_lanes, lane_width) if power_mgr.has_method("pick_safe_lane_x") else 0.0
	spawn_pos.y = 1.8 # Uniform height ensuring slide & jump pickup consistency

	gadget_instance.global_position = spawn_pos
	_active_gadget = gadget_instance

	gadget_instance.tree_exited.connect(_on_gadget_tree_exited)

func on_gadget_collected() -> void:
	_reset_cooldown_and_calculate_next()

func _on_gadget_tree_exited() -> void:
	_reset_cooldown_and_calculate_next()

func _reset_cooldown_and_calculate_next() -> void:
	if is_instance_valid(_active_gadget) and _active_gadget.tree_exited.is_connected(_on_gadget_tree_exited):
		_active_gadget.tree_exited.disconnect(_on_gadget_tree_exited)
	_active_gadget = null
	_distance_traveled_since_spawn = 0.0
	_target_distance_for_next_spawn = _calculate_next_spawn_distance()

func _calculate_next_spawn_distance() -> float:
	if power_mgr == null:
		return 0.0
	var current_target_speed: float = power_mgr.target_speed if "target_speed" in power_mgr else 15.0
	var time_gap: float = randf_range(min_spawn_time_gap, max_spawn_time_gap)
	var reaction_time: float = power_mgr.get_reaction_time() if power_mgr.has_method("get_reaction_time") else 3.0
	
	# Subtract reaction_time so the gadget arrives at the player within the 16-20s window
	var travel_time: float = maxf(0.1, time_gap - reaction_time)
	return current_target_speed * travel_time

## Picks a random lane X offset at spawn_z that does not overlap any tall Wall obstacle.
func _pick_safe_lane_x(spawn_z: float) -> float:
	var candidate_lanes: Array[int] = []
	for i in range(total_lanes):
		candidate_lanes.append(i)
	candidate_lanes.shuffle()

	@warning_ignore("integer_division")
	var half_lanes: int = total_lanes / 2
	for lane in candidate_lanes:
		var x_offset: float = (lane - half_lanes) * lane_width
		if not _is_blocked_by_wall(x_offset, spawn_z):
			return x_offset

	return (candidate_lanes[0] - half_lanes) * lane_width


## Returns true if a Wall (dodge_capabilities == "False") occupies the given lane and Z range.
func _is_blocked_by_wall(x_pos: float, z_pos: float) -> bool:
	const WALL_Z_CLEARANCE: float = 3.0 # Wall half-depth (1.5) + pickup/player clearance (1.5)

	for obs in get_tree().get_nodes_in_group("Obstacles"):
		if not is_instance_valid(obs) or obs.is_queued_for_deletion():
			continue
		if obs is Obstacle and obs.dodge_capabilities == "False":
			if absf(obs.global_position.z - z_pos) <= WALL_Z_CLEARANCE:
				var min_x: float = obs.global_position.x - (lane_width * 0.5)
				var max_x: float = obs.global_position.x + (lane_width * 0.5)
				if obs.direction_stretched == "Right":
					max_x += (obs.Row_Count - 1) * lane_width
				elif obs.direction_stretched == "Left":
					min_x -= (obs.Row_Count - 1) * lane_width
				if x_pos >= min_x and x_pos <= max_x:
					return true
	return false
