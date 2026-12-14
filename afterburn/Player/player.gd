extends Node3D
class_name Player

signal sliding # A signal for when sliding
signal dashing # A signal for when dashing

# Nodes of note
@onready var camera: Camera3D = $Body/Camera3D # The camera
@onready var score_label: Label = $Body/UI/ScoreLabel # The label which shows the score
@onready var row_squares: Node2D = $Body/UI/Row_Squares # The parent node of the row indicators
@onready var body: CharacterBody3D = $Body # The body of the player
@onready var collision_shape: CollisionShape3D = $Body/CollisionShape3D
@onready var invincible_indicator: MeshInstance2D = $"Body/UI/Invincible indicator" # An inidicator for when invincible
@onready var power_meter: ProgressBar = $"Body/UI/Power Meter" # The meter that shows the power
@onready var speed_label: Label = $Body/UI/SpeedLabel # The label that shows the speed
@onready var animation_player: AnimationPlayer = $Body/AnimationPlayer # The animation player
@onready var model: Node3D = get_node_or_null("Body/Main Character Placeholder")
@onready var afterburner: GPUParticles3D = $Body/FireParticles/GPUParticles3D
@export var power_node: Node # The node that controls the power of the skateboard
@export var Wall_Detection: Node3D # The script that detects when walls are hit
@export var game_over_screen: CanvasLayer
@export var power_meter_normal_color: Color = Color(0.95, 0.98, 1.0, 1.0)
@export var power_meter_low_color: Color = Color(1.0, 0.2, 0.2, 1.0)
@export var surge_flash_dark_color: Color = Color(0.45, 0.0, 0.0, 1.0)
@export var surge_flash_bright_color: Color = Color(1.0, 0.22, 0.18, 1.0)
@export var surge_flash_speed: float = 6.0 # Full dark -> bright -> dark cycles per second
@export var max_strafe_multiplier: float = 2.5 # Strafe speed multiplier when at max_speed

# Constants
const MIN_ROW_INDEX: int = -2 # The minimum row
const MAX_ROW_INDEX: int = 2 # The maximum row
const JUMP_VELOCITY: float = 7.0 # The velocity of the jump
const GRAVITY: float = 12.0 # The strength of gravity
const STRAFE_SPEED: float = 15.0  # The speed of strafing
const dash_multiplier: float = 2.0 # The multiplier to the speed when dashing
const POWER_METER_NORMAL_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)

# Regular variables
var current_speed: float = 15.0 # The speed of movement
var row_index: int = 0 # The current row
var current_row_offset: float = 0.0 # The offset of the current row
var score: int = 0 # The current score
var is_sliding: bool = false # A bool to show if you are currently sliding
var is_dashing: bool = false # A bool to show if you are starting dashing
var starting_run: bool = true # A bool to show if the run is starting
var is_currently_dashing: bool = false

# Dodge maneuver trackers
var is_jumping_maneuver: bool = false
var current_jump_dodge_count: int = 0
var current_slide_dodge_count: int = 0

# Dynamic stat multipliers overridden by gadgets (e.g., Hoverboard)
var jump_velocity_multiplier: float = 1.0
var gravity_multiplier: float = 1.0
var dash_decel_multiplier: float = 1.0
var dash_decel_rate: float = 0.0
var _hit_blink_tween: Tween = null
var _normal_fill_style: StyleBoxFlat = null
var _normal_bg_style: StyleBoxFlat = null
var _surge_flash_time: float = 0.0
var _surge_fill_style: StyleBoxFlat = null
var _surge_bg_style: StyleBoxFlat = null
var _active_score_popups: Array = []

## Runs when the scene is instanced or loaded in
func _ready() -> void:
	
	# Apply the power node's signals signals
	connect_signals()
	_center_row_squares()
	get_viewport().size_changed.connect(_center_row_squares)
	_setup_surge_meter_styles()
	
	if power_node:
		_update_power_meter_color(power_node.current_power)
	
	# Set the invincibility indicator to yellow and keep it hidden until active
	invincible_indicator.modulate = Color(0.843, 0.733, 0.0, 0.573)
	invincible_indicator.visible = false
	
	# Programmatically instantiate and attach GadgetUI node to player HUD
	var gadget_ui_script = load("res://UI/gadget_ui.gd")
	if gadget_ui_script and $Body/UI:
		var gadget_ui = Node2D.new()
		gadget_ui.set_script(gadget_ui_script)
		gadget_ui.name = "GadgetUI"
		gadget_ui.player = self
		gadget_ui.power_node = power_node
		$Body/UI.add_child(gadget_ui)
	
	# Capture the mouse
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Runs on input of any kind
func _input(event: InputEvent) -> void:
	
	# If the player clicks, set the mouse to capture
	if event.is_action_pressed("Click") and power_node and power_node.is_run_active: 
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	# If A is pressed, move left
	if event.is_action_pressed("A"): move_left()
	
	# If D is pressed, move right
	if event.is_action_pressed("D"): move_right()
	
	# If S is pressed and the player is not currently sliding and the player is on the floor, begin slide
	if event.is_action_pressed("S") and not is_sliding and body.is_on_floor(): 
		slide()
	
	# If W is pressed, the run is active, speed is below Mach 1, and power covers the scaled dash cost
	if event.is_action_pressed("W") and power_node and power_node.is_run_active:
		var dash_scale: float = power_node.get_dash_scale(dash_multiplier)
		var effective_dash_cost: float = power_node.get_effective_dash_cost(dash_multiplier)
		if dash_scale > 0.001 and power_node.current_power >= effective_dash_cost:
			# Set dashing to true and emit the dashing signal
			is_dashing = true
			is_currently_dashing = true
			dashing.emit()
	
	if event.is_action_pressed("Gadget"):
		if power_node and power_node.has_method("try_use_loadout_gadget"):
			power_node.try_use_loadout_gadget()
	
	# If ESC is pressed, set mouse to visible
	if event.is_action_pressed("ESC"): Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Moves the active row to the left one
func move_left() -> void:
	
	# If row is above the minimum, lower row
	if row_index > MIN_ROW_INDEX:
		row_index -= 1
		
		# Update the target row location
		update_target_row()

## Moves the active row to the right one
func move_right() -> void:
	
	# If row is less than the max, increase row
	if row_index < MAX_ROW_INDEX:
		row_index += 1
		
		# Update the target row location
		update_target_row()

## Function to update the target row
## Set current row location to the location of the current row1
func update_target_row() -> void: current_row_offset = int(row_index) * 3

## Scales strafe speed linearly with current_speed, from 1x at base_speed up to 2.5x at max_speed.
func _get_current_strafe_speed() -> float:
	if not power_node or power_node.max_speed <= power_node.base_speed:
		return STRAFE_SPEED
	var clamped_speed: float = clampf(current_speed, power_node.base_speed, power_node.max_speed)
	return remap(clamped_speed, power_node.base_speed, power_node.max_speed, STRAFE_SPEED, STRAFE_SPEED * max_strafe_multiplier)

## Runs 60 times a second
func _physics_process(delta: float) -> void:
	if not power_node or not power_node.is_run_active:
		return
	if power_node.current_speed == power_node.target_speed and not is_currently_dashing:
		afterburner.emitting = true
		change_afterburn_color(Color(1.0, 0.0, 0.0, 1.0))
	elif is_currently_dashing:
		afterburner.emitting = true
		change_afterburn_color(Color(0.0, 1.0, 1.0, 1.0))
	else:
		if DatabaseManager.chosen_starting_gadget == "overdriven_rocket":
			change_afterburn_color(Color(1.0, 1.0, 1.0, 1.0))
		elif power_node.is_coasting:
			afterburner.emitting = false
		else:
			afterburner.emitting = true
			change_afterburn_color(Color(0.0, 1.0, 1.0, 1.0))
	var afterburner_speed: float = remap(current_speed, 0.0, power_node.max_speed, .5, 5.0)
	@warning_ignore("narrowing_conversion")
	var afterburner_amount: int = remap(current_speed, 0.0, power_node.max_speed, 1, 60)
	afterburner.speed_scale = afterburner_speed
	afterburner.amount = afterburner_amount
	
	if model and model.has_method("play_anim") and not is_sliding:
		model.play_anim("Idle")
	# Set the power meter to reflect either Overdrive Surge damage buildup or suit power
	if power_meter:
		if power_node.is_overdrive_surge:
			_surge_flash_time += delta
			power_meter.max_value = power_node.overdrive_surge_max_health
			power_meter.value = clampf(power_node.overdrive_surge_max_health - power_node.overdrive_surge_health, 0.0, power_node.overdrive_surge_max_health)
			_apply_surge_meter_visuals()
		else:
			_surge_flash_time = 0.0
			_clear_surge_meter_visuals()
			power_meter.max_value = power_node.max_power
			power_meter.value = minf(power_node.current_power, power_node.max_power)
			_update_power_meter_color(power_node.current_power)
	
	# Update text to reflect current speed and score
	speed_label.text = ("SPEED(MPS): " + "%.1f" % current_speed)
	score_label.text = ("SCORE: " + DatabaseManager.format_number(DatabaseManager.display_score()))
	
	# Update the row squares
	update_row_square()
	
	# Set sideways movement to 0
	body.velocity.x = 0.0
	
	# If you are dashing, boost speed up to Mach 1 and scale return duration above half Mach 1
	if is_dashing:
		var capped_dash_speed: float = minf(power_node.current_speed * dash_multiplier, power_node.max_speed)
		body.velocity.z = -capped_dash_speed
		is_dashing = false
		var excess_speed: float = maxf(0.0, capped_dash_speed - power_node.current_speed)
		var dash_scale: float = power_node.get_dash_scale(dash_multiplier)
		if excess_speed > 0.0 and dash_scale > 0.001:
			var decel_duration: float = dash_scale / maxf(dash_decel_multiplier, 0.01)
			dash_decel_rate = excess_speed / maxf(decel_duration, 0.01)
		else:
			is_currently_dashing = false
			dash_decel_rate = 0.0
	
	# Otherwise if you are starting the run, set the initial velocity and note that it was set up
	elif starting_run:
		body.velocity.z = -power_node.current_speed
		starting_run = false
		dash_decel_rate = 0.0
	
	# If neither are true, change the speed towards the current speed in power
	else:
		var target_vel_z: float = -power_node.current_speed
		
		# Only use dash_decel_rate when actively decelerating from a dash
		if dash_decel_rate > 0.0 and body.velocity.z < target_vel_z:
			body.velocity.z = move_toward(body.velocity.z, target_vel_z, dash_decel_rate * delta)
			if is_equal_approx(body.velocity.z, target_vel_z) or body.velocity.z >= target_vel_z:
				dash_decel_rate = 0.0
		else:
			is_currently_dashing = false
			dash_decel_rate = 0.0
			body.velocity.z = move_toward(body.velocity.z, target_vel_z, 50.0 * delta)
	
	# Enforce strict Mach 1 forward velocity cap
	body.velocity.z = maxf(body.velocity.z, -power_node.max_speed)

	# Set the current speed to the forward velocity of the body
	current_speed = -body.velocity.z
	
	# move position of player to the current row and bring rows with body
	body.global_position.x = move_toward(body.global_position.x, current_row_offset, _get_current_strafe_speed() * delta)
	
	# Runs if space is pressed and you are on the floor
	if Input.is_action_just_pressed("Space") and body.is_on_floor():
		
		# If you are sliding, cancel it and immediately restore the upright hitbox
		if is_sliding:
			_end_slide()
		
		# Apply jump velocity and start jump maneuver
		body.velocity.y += (JUMP_VELOCITY * jump_velocity_multiplier)
		is_jumping_maneuver = true
		current_jump_dodge_count = 0

		# Deduct 10% total hoverboard duration on jump
		var hover_inst = get_node_or_null("HoverboardInstance")
		if hover_inst and hover_inst.has_method("on_jump"):
			hover_inst.on_jump()
	
	# Reset jump maneuver state upon touching floor
	if body.is_on_floor():
		if is_jumping_maneuver:
			is_jumping_maneuver = false
			current_jump_dodge_count = 0
	else:
		# If player is not on floor, apply gravity
		body.velocity.y -= (GRAVITY * gravity_multiplier) * delta
	
	# Move the body according to the set velocities and sweep for high-speed pickups
	var prev_body_pos: Vector3 = body.global_position
	body.move_and_slide()
	_check_swept_collectible_pickups(prev_body_pos, body.global_position)

## Sweeps the player's path between physics ticks so high speeds cannot tunnel past collectibles.
func _check_swept_collectible_pickups(prev_pos: Vector3, curr_pos: Vector3) -> void:
	const PICKUP_XZ_RADIUS: float = 1.3 # Collectible radius (0.8) + Player capsule radius (0.5)
	var pickup_y_half_height: float = 2.0 if is_sliding else 2.6 # Collectible half-height (1.6) + Player half-height

	for item in get_tree().get_nodes_in_group("Collectibles"):
		if not is_instance_valid(item) or item.is_queued_for_deletion() or not (item is Node3D):
			continue

		var item_pos: Vector3 = item.global_position
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(item_pos, prev_pos, curr_pos)

		var xz_dist: float = Vector2(closest.x - item_pos.x, closest.z - item_pos.z).length()
		var y_dist: float = absf(closest.y - item_pos.y)

		if xz_dist <= PICKUP_XZ_RADIUS and y_dist <= pickup_y_half_height:
			if item.has_method("_on_body_entered"):
				item._on_body_entered(body)

## Registers a dodge maneuver and awards compounding points (100, 200, 300...) per obstacle in current jump or slide.
func register_dodge(dodge_type: String) -> void:
	var points: int = 0
	if dodge_type == "jump":
		current_jump_dodge_count += 1
		points = current_jump_dodge_count * 100
	elif dodge_type == "slide":
		current_slide_dodge_count += 1
		points = current_slide_dodge_count * 100

	if points > 0 and get_node_or_null("/root/DatabaseManager"):
		DatabaseManager.add_dodge(dodge_type, points)

## Resets maneuver dodge multipliers if player hits an obstacle.
func cancel_dodge_maneuver() -> void:
	current_jump_dodge_count = 0
	current_slide_dodge_count = 0

## Keeps the lane position indicator centered near the bottom of the screen
func _center_row_squares() -> void:
	if not row_squares:
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	row_squares.position = Vector2(viewport_size.x * 0.5, viewport_size.y - 28.0)

## Updates the square representing the row you are in
func update_row_square():
	
	# For loop for children nodes of the row squares parent node
	for child in row_squares.get_children():
		
		# Get the number of the row by increasing the index by 3
		var row_num = row_index + 3
		
		# If the name matches the row you are in, then make the square white
		if child.name == ("Row" + str(row_num)):
			child.modulate = Color(1.0, 1.0, 1.0, 1.0)
		
		# Otherwise, make it black
		else: child.modulate = Color(0.0, 0.0, 0.0, 1.0)

## Connects the necessary signals to their respective methods
func connect_signals():
	power_node.invincibility_changed.connect(_on_power_invincibility_changed)
	power_node.power_changed.connect(_on_power_changed)
	power_node.game_over_triggered.connect(lose)
	Wall_Detection.Wall_Hit.connect(hit)
	animation_player.animation_finished.connect(_on_animation_finished)
	power_node.overdrive_surge_changed.connect(_on_overdrive_surge_changed)
	if get_node_or_null("/root/DatabaseManager"):
		if not DatabaseManager.points_awarded.is_connected(_on_points_awarded):
			DatabaseManager.points_awarded.connect(_on_points_awarded)

## Updates the power meter color when suit power changes
func _on_power_changed(current_power: float, _max_power: float) -> void:
	if power_node and power_node.is_overdrive_surge:
		return
	_update_power_meter_color(current_power)

func _update_power_meter_color(current_power: float) -> void:
	if not power_meter or not power_node or not _normal_fill_style or not _normal_bg_style:
		return
	power_meter.modulate = POWER_METER_NORMAL_COLOR
	var is_depleted: bool = current_power <= 0.0
	var effective_dash_cost: float = power_node.get_effective_dash_cost(dash_multiplier)
	var fill_color: Color = power_meter_low_color if (effective_dash_cost > 0.0 and current_power < effective_dash_cost) else power_meter_normal_color
	var outline_color: Color = power_meter_low_color if is_depleted else power_meter_normal_color

	_normal_fill_style.bg_color = fill_color
	_normal_fill_style.shadow_color = Color(fill_color.r, fill_color.g, fill_color.b, 0.0 if is_depleted else 0.35)
	_normal_bg_style.border_color = Color(outline_color.r, outline_color.g, outline_color.b, 0.90)

## Builds opaque, glowing StyleBoxFlat overrides for both normal power and Overdrive Surge
func _setup_surge_meter_styles() -> void:
	_normal_bg_style = StyleBoxFlat.new()
	_normal_bg_style.bg_color = Color(0.06, 0.08, 0.10, 0.85)
	_normal_bg_style.border_width_left = 2
	_normal_bg_style.border_width_top = 2
	_normal_bg_style.border_width_right = 2
	_normal_bg_style.border_width_bottom = 2
	_normal_bg_style.border_color = Color(power_meter_normal_color.r, power_meter_normal_color.g, power_meter_normal_color.b, 0.90)
	_normal_bg_style.set_corner_radius_all(4)

	_normal_fill_style = StyleBoxFlat.new()
	_normal_fill_style.bg_color = power_meter_normal_color
	_normal_fill_style.set_corner_radius_all(4)
	_normal_fill_style.shadow_size = 5
	_normal_fill_style.shadow_color = Color(power_meter_normal_color.r, power_meter_normal_color.g, power_meter_normal_color.b, 0.35)

	_surge_bg_style = StyleBoxFlat.new()
	_surge_bg_style.bg_color = Color(0.08, 0.0, 0.0, 0.85)
	_surge_bg_style.border_width_left = 2
	_surge_bg_style.border_width_top = 2
	_surge_bg_style.border_width_right = 2
	_surge_bg_style.border_width_bottom = 2
	_surge_bg_style.set_corner_radius_all(4)
	_surge_bg_style.shadow_size = 10

	_surge_fill_style = StyleBoxFlat.new()
	_surge_fill_style.set_corner_radius_all(4)
	_surge_fill_style.shadow_size = 14

	_clear_surge_meter_visuals()

## Applies the high-intensity flashing red fill, border, and glow during Overdrive Surge
func _apply_surge_meter_visuals() -> void:
	if not power_meter or not _surge_fill_style or not _surge_bg_style:
		return

	if power_meter.get_theme_stylebox("fill") != _surge_fill_style:
		power_meter.add_theme_stylebox_override("fill", _surge_fill_style)
	if power_meter.get_theme_stylebox("background") != _surge_bg_style:
		power_meter.add_theme_stylebox_override("background", _surge_bg_style)

	power_meter.modulate = POWER_METER_NORMAL_COLOR
	var flash_t: float = (cos(_surge_flash_time * surge_flash_speed * TAU) + 1.0) * 0.5
	var active_color: Color = surge_flash_dark_color.lerp(surge_flash_bright_color, flash_t)

	_surge_fill_style.bg_color = active_color
	_surge_fill_style.shadow_color = Color(1.0, 0.05, 0.05, lerpf(0.2, 0.95, flash_t))
	_surge_bg_style.border_color = active_color
	_surge_bg_style.shadow_color = Color(1.0, 0.0, 0.0, lerpf(0.1, 0.6, flash_t))

## Restores the bright normal Power Meter styling when not in Overdrive Surge
func _clear_surge_meter_visuals() -> void:
	if not power_meter or not _normal_fill_style or not _normal_bg_style:
		return
	if power_meter.get_theme_stylebox("fill") != _normal_fill_style:
		power_meter.add_theme_stylebox_override("fill", _normal_fill_style)
	if power_meter.get_theme_stylebox("background") != _normal_bg_style:
		power_meter.add_theme_stylebox_override("background", _normal_bg_style)

## Updates the single Power Meter bar when entering, taking damage in, or exiting Overdrive Surge
func _on_overdrive_surge_changed(is_active: bool, current_health: float, max_health: float) -> void:
	if not power_meter:
		return

	if not is_active:
		_surge_flash_time = 0.0
		_clear_surge_meter_visuals()
		power_meter.max_value = power_node.max_power if power_node else 100.0
		if power_node:
			power_meter.value = minf(power_node.current_power, power_meter.max_value)
			_update_power_meter_color(power_node.current_power)
		return

	power_meter.max_value = max_health
	power_meter.value = clampf(max_health - current_health, 0.0, max_health)
	_apply_surge_meter_visuals()

## Kept hidden because GadgetUI renders the yellow invincibility pie timer at this indicator's position
func _on_power_invincibility_changed(_is_invincible: bool) -> void:
	invincible_indicator.visible = false
	
## Time untill respawn
var time_left: int = 3

## Runs on losing the game
func lose() -> void:
	if not game_over_screen:
		game_over_screen = get_node_or_null("../GameOverScreen")
	if not game_over_screen:
		var go_packed := load("res://UI/game_over_screen.tscn") as PackedScene
		if go_packed:
			game_over_screen = go_packed.instantiate() as CanvasLayer
			get_tree().current_scene.add_child(game_over_screen)
	if game_over_screen and game_over_screen.has_method("show_game_over"):
		game_over_screen.show_game_over()

## Begins the sliding state
func slide() -> void:
	if model and "animation_player" in model and model.animation_player:
		model.animation_player.stop()
		
	# Emit the sliding signal and set that the player is sliding
	sliding.emit()
	is_sliding = true
	current_slide_dodge_count = 0
	
	# Play the hitbox and model slide animations
	animation_player.play("Slide")
	if model and model.has_method("play_anim"):
		model.play_anim("Slide")

## Resets slide state and restores upright hitbox when Slide finishes or is jump-canceled
func _end_slide() -> void:
	if animation_player.is_playing() and animation_player.current_animation == "Slide":
		animation_player.stop()
	if collision_shape:
		collision_shape.position = Vector3.ZERO
		collision_shape.rotation = Vector3.ZERO
	if model and "animation_player" in model and model.animation_player:
		if model.animation_player.current_animation == "Slide":
			model.animation_player.stop()
	is_sliding = false
	current_slide_dodge_count = 0

## Signal callback when Body's AnimationPlayer completes an animation
func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"Slide":
		_end_slide()

## Runs the hit blink effect independently without interrupting an active Slide
func hit() -> void:
	cancel_dodge_maneuver()
	_play_hit_blink()

## Blinks the player body using a dedicated Tween that always restores visibility
func _play_hit_blink() -> void:
	if _hit_blink_tween and _hit_blink_tween.is_valid():
		_hit_blink_tween.kill()
	body.visible = true

	_hit_blink_tween = create_tween()
	_hit_blink_tween.tween_callback(func(): body.visible = false)
	_hit_blink_tween.tween_interval(0.167)
	_hit_blink_tween.tween_callback(func(): body.visible = true)
	_hit_blink_tween.tween_interval(0.333)
	_hit_blink_tween.tween_callback(func(): body.visible = false)
	_hit_blink_tween.tween_interval(0.167)
	_hit_blink_tween.tween_callback(func(): body.visible = true)
	_hit_blink_tween.tween_interval(0.323)
	_hit_blink_tween.tween_callback(func(): body.visible = false)
	_hit_blink_tween.tween_interval(0.177)
	_hit_blink_tween.tween_callback(func(): body.visible = true)

func change_afterburn_color(color: Color) -> void:
	var material: StandardMaterial3D = afterburner.material_override
	material.emission = color
	material.albedo_color = color

## Spawns a color-coded "+ [points]" popup beside ScoreLabel that floats up and fades out.
func _on_points_awarded(points: int, source: String) -> void:
	if points <= 0 or not power_node or not power_node.is_run_active or not score_label:
		return

	var ui_parent := score_label.get_parent()
	if not ui_parent:
		return

	# Refresh ScoreLabel immediately so the popup aligns to the updated score width
	score_label.text = ("SCORE: " + DatabaseManager.format_number(DatabaseManager.display_score()))

	var popup := Label.new()
	popup.text = "+ %s" % DatabaseManager.format_number(points)
	popup.add_theme_font_size_override("font_size", 28)
	popup.add_theme_constant_override("outline_size", 4)
	popup.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))

	match source:
		"crystal":
			popup.add_theme_color_override("font_color", Color(0.0, 0.95, 1.0, 1.0))
		"gadget":
			popup.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2, 1.0))
		"dodge":
			popup.add_theme_color_override("font_color", Color(0.35, 1.0, 0.45, 1.0))
		_:
			popup.add_theme_color_override("font_color", Color.WHITE)

	ui_parent.add_child(popup)

	var start_x: float = score_label.position.x + score_label.get_combined_minimum_size().x + 14.0
	var start_y: float = score_label.position.y + 2.0
	popup.position = Vector2(start_x, start_y)

	# Push any still-fading popups rightward so rapid dodges + pickups never overlap
	var next_x: float = start_x + popup.get_combined_minimum_size().x + 12.0
	for i in range(_active_score_popups.size() - 1, -1, -1):
		var existing = _active_score_popups[i]
		if not is_instance_valid(existing):
			_active_score_popups.remove_at(i)
		else:
			if existing.position.x < next_x:
				existing.position.x = next_x
			next_x = existing.position.x + existing.get_combined_minimum_size().x + 12.0

	_active_score_popups.append(popup)

	var tween := create_tween().set_parallel(true)
	tween.tween_property(popup, "position:y", start_y - 14.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(popup, "modulate:a", 0.0, 0.60).set_delay(0.25)
	tween.chain().tween_callback(func():
		_active_score_popups.erase(popup)
		if is_instance_valid(popup):
			popup.queue_free()
	)
