## Central run state manager controlling player power economy, kinematic speed scaling, damage resolution pipelines, and gadget cooldown lifecycles.
extends Node

## Emitted when suit power level changes.
signal power_changed(current_power: float, max_power: float)

## Emitted when player invincibility status toggles on or off.
signal invincibility_changed(is_invincible: bool)

## Emitted when loadout gadget cooldown status or progress percentage updates.
signal gadget_cooldown_changed(cooldown_progress: float, is_ready: bool)

## Emitted when a run terminates, triggering game over UI and data saving.
signal game_over_triggered

## Emitted when Overdrive Surge state or remaining surge health changes.
signal overdrive_surge_changed(is_active: bool, current_health: float, max_health: float)

@export_category("Run Configuration")
## Maximum suit power meter capacity.
@export var max_power: float = 100.0

## Passive suit power drain rate per second during normal operation.
@export var power_drain_rate: float = 5.0

## Baseline forward movement speed at run start in meters per second.
@export var base_speed: float = 15.0

## Terminal forward movement velocity cap (Mach 1 equivalent in m/s).
@export var max_speed: float = 343.0

## Acceleration constant used in kinematic speed scaling calculations.
@export var speed_acceleration: float = 0.25

## Rate at which forward speed decays per second when power reaches zero.
@export var coasting_deceleration: float = 5.0

## Percentage of current_speed lost when hitting an obstacle while coasting (0.50 = 50%).
@export var coasting_crash_speed_percent: float = 0.50

## Minimum flat speed (m/s) lost when hitting an obstacle while coasting.
@export var coasting_crash_min_speed_loss: float = 20.0

## Maximum skateboard health capacity during Overdrive Surge.
@export var overdrive_surge_max_health: float = 100.0

## Base skateboard health lost per obstacle collision during Overdrive Surge (10.0 = 10%).
@export var overdrive_surge_hit_damage: float = 10.0

## Temporary invincibility duration granted when collecting crystals during speed catch-up.
@export var crystal_invincibility_duration: float = 3.0

## Suit power cost subtracted when executing a dash speed boost.
@export var dash_cost: int = 25

## Reference to the active Player node.
@export var player: Player

@export_category("Gadget Setup")
## Active GadgetBase instance equipped for the current run.
@export var selected_gadget: GadgetBase = null

# Multiplier modifiers dynamically altered by equipped gadgets
var crystal_power_yield: float = 1.0
var passive_drain_multiplier: float = 1.0
var obstacle_damage_multiplier: float = 1.0
var coasting_deceleration_multiplier: float = 1.0
var coasting_crash_multiplier: float = 1.0
var overdrive_surge_damage_multiplier: float = 1.0

# Cooldown tracking variables
var gadget_cooldown_progress: float = 0.0
var is_gadget_ready: bool = true
var gadget_crystals_collected: int = 0

## Overdriven Rocket state flags (overdrive_rocket_max_duration represents 25 fuel units)
var has_overdriven_rocket: bool = false
var is_overdrive_surge: bool = false
var overdrive_surge_health: float = 0.0
var is_overcharged: bool = false
var overdrive_rocket_timer: float = 0.0
var overdrive_rocket_max_duration: float = 25.0
var overdrive_rocket_timers: Array[float] = []

# Armor interception registry and runtime state trackers
var active_armor_layers: Array = []
var current_power: float = 100.0
var current_speed: float = 15.0
var target_speed: float = 15.0
var distance_traveled: float = 0.0
var is_run_active: bool = false
var is_coasting: bool = false
var is_invincible: bool = false
var invincibility_timer: float = 0.0
const INVINCIBILITY_END_SPEED_RATIO: float = 0.80
var invincibility_max_duration: float = 3.0
var invincibility_start_ratio: float = 0.0
var speed_recovery_timer: float = 0.0


## Resets all run variables, applies loadout gadget nerfs, and starts active gameplay.
func start_run() -> void:
	if get_node_or_null("/root/DatabaseManager"):
		DatabaseManager.reset_run_stats()
		if selected_gadget and selected_gadget.gadget_id != "base_gadget":
			DatabaseManager.chosen_starting_gadget = selected_gadget.gadget_id
		else:
			DatabaseManager.chosen_starting_gadget = "None"
		DatabaseManager.save_wallet()

	# Reset suit modifiers and overdrive states to baseline defaults
	is_overcharged = false
	overdrive_rocket_timer = 0.0
	overdrive_rocket_timers.clear()
	speed_acceleration = 0.25
	max_power = 100.0
	crystal_power_yield = 1.0
	passive_drain_multiplier = 1.0
	obstacle_damage_multiplier = 1.0
	coasting_deceleration_multiplier = 1.0
	coasting_crash_multiplier = 1.0
	overdrive_surge_damage_multiplier = 1.0
	has_overdriven_rocket = false
	is_overdrive_surge = false
	overdrive_surge_health = 0.0
	overdrive_surge_changed.emit(false, 0.0, overdrive_surge_max_health)
	active_armor_layers.clear()
	current_power = max_power
	current_speed = base_speed
	target_speed = base_speed
	distance_traveled = 0.0
	is_run_active = true
	is_coasting = false
	is_invincible = false
	invincibility_timer = 0.0
	invincibility_start_ratio = 0.0
	speed_recovery_timer = 0.0
	
	# Apply loadout handicaps and initialize cooldown state if a gadget is equipped
	if selected_gadget:
		selected_gadget.apply_loadout_nerf(self)
		gadget_crystals_collected = 0
		gadget_cooldown_progress = 0.0
		is_gadget_ready = true
		gadget_cooldown_changed.emit(0.0, true)
	
	# Emit the power changed signal
	power_changed.emit(current_power, max_power)
	
	# Bind player action signals to power drain callbacks
	if player:
		if not player.dashing.is_connected(dash):
			player.dashing.connect(dash)

# Runs when the next frame starts
func _process(delta: float) -> void:
	
	# If run isn't active, don't do anything
	if not is_run_active:
		return
	
	# Variable for if you are invincible this frame
	var was_invincible_this_frame: bool = is_invincible
	
	# Process invincibility expiration and speed catch-up logic
	if is_invincible:
		var speed_ratio: float = current_speed / target_speed if target_speed > 0.0 else 1.0
		if speed_ratio >= INVINCIBILITY_END_SPEED_RATIO:
			_set_invincible(false)
		else:
			invincibility_timer -= delta
			if invincibility_timer <= 0.0:
				_set_invincible(false)
	if speed_recovery_timer > 0.0:
		speed_recovery_timer = maxf(0.0, speed_recovery_timer - delta)
	
	# Track physical distance moved and update travel score
	var meters_moved: float = current_speed * delta
	distance_traveled += meters_moved
	
	# Update database manager
	if get_node_or_null("/root/DatabaseManager"):
		DatabaseManager.add_distance(meters_moved)
	
	# Kinematic target speed scaling equation: target_speed = sqrt(v_0^2 + 2 * a * d)
	target_speed = minf(sqrt((base_speed * base_speed) + (2.0 * speed_acceleration * distance_traveled)), max_speed)
	
	# State Machine Processing: Coasting vs Overdrive Surge vs Normal Operation
	if is_coasting:
		# Wait until any active dash deceleration finishes before decaying coasting speed
		if not player or (not player.is_dashing and player.dash_decel_rate <= 0.0):
			var active_coasting_rate: float = coasting_deceleration * coasting_deceleration_multiplier
			current_speed = maxf(0.0, current_speed - (active_coasting_rate * delta))
		if current_speed <= 0.0 and (not player or player.current_speed <= 0.0):
			end_run()
			
	elif is_overdrive_surge:
		# Overdrive Surge rapidly accelerates player toward top speed when fuel hits zero
		current_speed = move_toward(current_speed, max_speed, 50.0 * delta)
	
	else:
		if not was_invincible_this_frame:
			var drain_amount: float = power_drain_rate * passive_drain_multiplier * delta

			# Drain main suit power first, then spill any overflow into Overdriven Rocket stacks
			if current_power > 0.0:
				var previous_power: float = current_power
				current_power = maxf(0.0, current_power - drain_amount)
				drain_amount = maxf(0.0, drain_amount - previous_power)
				power_changed.emit(current_power, max_power)

			if drain_amount > 0.0 and is_overcharged:
				_drain_overdrive_stacks(drain_amount)

			if current_power <= 0.0 and not is_overcharged:
				_handle_zero_power()
		
		# Catch-up acceleration logic restoring player speed after obstacle collisions
		if current_speed < target_speed:
			if speed_recovery_timer > 0.0:
				var speed_gap: float = target_speed - current_speed
				var required_acceleration: float = speed_gap / maxf(speed_recovery_timer, delta)
				current_speed = minf(target_speed, current_speed + (required_acceleration * delta))
			else:
				var fallback_acceleration: float = maxf(1.0, speed_acceleration) * 10.0
				current_speed = minf(target_speed, current_speed + (fallback_acceleration * delta))
		else:
			current_speed = target_speed
			speed_recovery_timer = 0.0
			if is_invincible:
				_set_invincible(false)


## Triggers power refill and processes gadget cooldown reduction.
func collect_crystal() -> void:
	if not is_run_active:
		return

	current_power = clampf(current_power + (100.0 * crystal_power_yield), 0.0, max_power)

	# Refill active draining rocket timer
	if is_overcharged and not overdrive_rocket_timers.is_empty():
		overdrive_rocket_timers[0] = clampf(overdrive_rocket_timers[0] + (overdrive_rocket_max_duration * crystal_power_yield), 0.0, overdrive_rocket_max_duration)
		overdrive_rocket_timer = overdrive_rocket_timers[0]

	if is_overdrive_surge:
		is_overdrive_surge = false
		overdrive_surge_health = 0.0
		current_speed = target_speed
		overdrive_surge_changed.emit(false, 0.0, overdrive_surge_max_health)
		
	is_coasting = false

	# Grant catch-up invincibility if collecting a crystal while running below target speed
	var speed_ratio: float = current_speed / target_speed if target_speed > 0.0 else 1.0
	if current_speed < target_speed:
		if not has_overdriven_rocket and speed_ratio < INVINCIBILITY_END_SPEED_RATIO:
			_set_invincible(true, crystal_invincibility_duration)
		else:
			_set_invincible(false)
		speed_recovery_timer = crystal_invincibility_duration
	else:
		_set_invincible(false)
		speed_recovery_timer = 0.0

	power_changed.emit(current_power, max_power)

	# Reduce cooldown on crystal collection only when the selected gadget is not active
	if selected_gadget and not is_gadget_ready and is_at_target_speed():
		if _is_selected_gadget_active():
			return

		gadget_crystals_collected += 1
		_refresh_gadget_cooldown()


## Polymorphic helper querying whether the equipped gadget currently has an active state/buff.
func _is_selected_gadget_active() -> bool:
	if not selected_gadget:
		return false
	
	if selected_gadget.has_method("is_active"):
		return selected_gadget.is_active(player, self)
	
	match selected_gadget.gadget_id:
		"overdriven_rocket":
			# Returns false to allow re-activation while active and enable immediate cooldown charging
			return false
		"power_armor":
			return active_armor_layers.size() > 0
		"hoverboard":
			var hover = player.get_node_or_null("HoverboardInstance") if player else null
			return hover != null and not hover.is_queued_for_deletion()
		"magnet":
			var mag = player.get_node_or_null("MagnetInstance") if player else null
			return mag != null and not mag.is_queued_for_deletion()
			
	return false


## Toggles invincibility status and notifies connected listeners via signals.
func _set_invincible(enabled: bool, duration: float = 0.0) -> void:
	is_invincible = enabled
	invincibility_timer = duration if enabled else 0.0
	if enabled:
		invincibility_max_duration = maxf(0.001, duration)
		invincibility_start_ratio = current_speed / target_speed if target_speed > 0.0 else 0.0
	else:
		invincibility_start_ratio = 0.0
	invincibility_changed.emit(enabled)


## Returns remaining invincibility progress (1.0 -> 0.0) synced to the 80% target speed cutoff and timer cap.
func get_invincibility_remaining_ratio() -> float:
	if not is_invincible:
		return 0.0
	var speed_ratio: float = current_speed / target_speed if target_speed > 0.0 else 1.0
	var speed_span: float = maxf(0.001, INVINCIBILITY_END_SPEED_RATIO - invincibility_start_ratio)
	var speed_remaining: float = clampf((INVINCIBILITY_END_SPEED_RATIO - speed_ratio) / speed_span, 0.0, 1.0)
	var timer_remaining: float = clampf(invincibility_timer / maxf(0.001, invincibility_max_duration), 0.0, 1.0)
	return minf(speed_remaining, timer_remaining)


## Handles zero-power fuel exhaustion, triggering either Overdrive Surge or standard coasting.
func _handle_zero_power() -> void:
	if has_overdriven_rocket:
		if not is_overdrive_surge:
			is_overdrive_surge = true
			overdrive_surge_health = overdrive_surge_max_health
			overdrive_surge_changed.emit(true, overdrive_surge_health, overdrive_surge_max_health)
		if player and player.current_speed > current_speed:
			current_speed = player.current_speed
	else:
		is_coasting = true


## Reduces gadget cooldown progress ratio and emits UI update signals.
func reduce_gadget_cooldown(amount: float) -> void:
	gadget_cooldown_progress = maxf(0.0, gadget_cooldown_progress - amount)
	if gadget_cooldown_progress <= 0.001:
		is_gadget_ready = true
		gadget_cooldown_progress = 0.0
	gadget_cooldown_changed.emit(gadget_cooldown_progress, is_gadget_ready)


## Returns the current crystal requirement for the equipped gadget.
func _get_selected_gadget_crystals_required() -> int:
	if not selected_gadget:
		return 1
	if selected_gadget.has_method("get_cooldown_crystals_required"):
		return max(1, selected_gadget.get_cooldown_crystals_required(self))
	return max(1, selected_gadget.cooldown_crystals_required)


## Recalculates cooldown progress from collected crystals against the current requirement.
func _refresh_gadget_cooldown() -> void:
	if not is_run_active or not selected_gadget or is_gadget_ready:
		return
	var required: int = _get_selected_gadget_crystals_required()
	if gadget_crystals_collected >= required:
		is_gadget_ready = true
		gadget_cooldown_progress = 0.0
	else:
		is_gadget_ready = false
		gadget_cooldown_progress = clampf(1.0 - (float(gadget_crystals_collected) / float(required)), 0.0, 1.0)
	gadget_cooldown_changed.emit(gadget_cooldown_progress, is_gadget_ready)


## Refunds leftover charges back to the selected loadout gadget once an overriding pickup depletes.
func refund_gadget_charges(gadget_id: String, charges: int) -> void:
	if not is_run_active or charges <= 0 or not selected_gadget:
		return
	if selected_gadget.gadget_id != gadget_id:
		return
	gadget_crystals_collected += charges
	_refresh_gadget_cooldown()


## Polymorphically triggers equipped gadget active power if ready and sets initial cooldown state.
func try_use_loadout_gadget() -> void:
	if not selected_gadget or not is_run_active or not player:
		return

	# Prevent activation if armor or pickup instance of the same gadget is currently active
	if _is_selected_gadget_active():
		return

	# Partial-activation logic for Magnet (5), Hoverboard (5), and Power Armor (4)
	if selected_gadget.gadget_id in ["magnet", "hoverboard", "power_armor"]:
		var max_charges: int = max(1, selected_gadget.cooldown_crystals_required)
		var current_charges: int = max_charges if is_gadget_ready else clampi(int(round((1.0 - gadget_cooldown_progress) * float(max_charges))), 0, max_charges)
		if current_charges < 1:
			return

		selected_gadget.activate_ability(player, self, true, current_charges)

		is_gadget_ready = false
		gadget_crystals_collected = 0
		gadget_cooldown_progress = 1.0
		gadget_cooldown_changed.emit(1.0, false)
		return

	# Standard gadget activation (requires full cooldown readiness)
	if not is_gadget_ready:
		return

	selected_gadget.activate_ability(player, self, true)

	is_gadget_ready = false
	gadget_crystals_collected = 0
	gadget_cooldown_progress = 1.0
	gadget_cooldown_changed.emit(1.0, false)


## Engages overcharged rocket suit state and appends a new rocket stack to the queue (unlimited stacks).
func activate_overdrive_rocket() -> void:
	is_overcharged = true
	overdrive_rocket_timers.append(overdrive_rocket_max_duration)
	overdrive_rocket_timer = overdrive_rocket_timers[0]

	if is_overdrive_surge or is_coasting:
		var was_surge: bool = is_overdrive_surge
		is_overdrive_surge = false
		is_coasting = false
		if was_surge:
			overdrive_surge_health = 0.0
			overdrive_surge_changed.emit(false, 0.0, overdrive_surge_max_health)
		if current_speed < target_speed:
			speed_recovery_timer = crystal_invincibility_duration
			
	power_changed.emit(current_power, max_power)
	
	if selected_gadget and selected_gadget.gadget_id == "overdriven_rocket":
		_refresh_gadget_cooldown()


## Returns true if current forward speed matches current target speed threshold.
func is_at_target_speed() -> bool:
	return absf(current_speed - target_speed) < 0.5


## Calculates required player reaction window (3.0s down to 1.0s) based on target speed.
func get_reaction_time() -> float:
	var clamped_spd: float = clampf(target_speed, base_speed, max_speed)
	return remap(clamped_spd, base_speed, max_speed, 3.00, 1.00)


## Returns obstacle spawn distance ahead of player scaled to target velocity.
func get_current_spawn_distance() -> float:
	var clamped_spd: float = clampf(target_speed, base_speed, max_speed)
	return clamped_spd * get_reaction_time()


## Registers active Power Armor shield layer component with power manager.
func register_armor_layer(armor_node: Node) -> void:
	active_armor_layers.append(armor_node)


## Unregisters broken Power Armor shield layer.
func unregister_armor_layer(armor_node: Node) -> void:
	active_armor_layers.erase(armor_node)


## Drains the given fuel or damage amount across active Overdriven Rocket stacks.
## Returns any remaining amount left unabsorbed after all stacks deplete.
func _drain_overdrive_stacks(amount: float) -> float:
	var remaining: float = amount
	var previous_count: int = overdrive_rocket_timers.size()
	while remaining > 0.0 and not overdrive_rocket_timers.is_empty():
		if overdrive_rocket_timers[0] > remaining:
			overdrive_rocket_timers[0] -= remaining
			remaining = 0.0
		else:
			remaining -= overdrive_rocket_timers[0]
			overdrive_rocket_timers.pop_front()

	if overdrive_rocket_timers.is_empty():
		is_overcharged = false
		overdrive_rocket_timer = 0.0
	else:
		overdrive_rocket_timer = overdrive_rocket_timers[0]

	if overdrive_rocket_timers.size() != previous_count and selected_gadget and selected_gadget.gadget_id == "overdriven_rocket":
		_refresh_gadget_cooldown()

	return remaining


## Intercepts collision damage through active armor, overdrive rocket stacks, or suit power meter.
func obstacle_hit(damage: float = 25.0) -> void:
	if not is_run_active or is_invincible:
		return

	# Intercept hit if Power Armor shield layer is active
	if active_armor_layers.size() > 0:
		active_armor_layers[0].absorb_hit()
		return
		
	# Overdrive Surge reduces skateboard health by 10% per hit (6% with Hoverboard active)
	if is_overdrive_surge:
		var surge_damage: float = overdrive_surge_hit_damage * obstacle_damage_multiplier * overdrive_surge_damage_multiplier
		overdrive_surge_health = maxf(0.0, overdrive_surge_health - surge_damage)
		if overdrive_surge_health <= 0.001:
			overdrive_surge_health = 0.0
		overdrive_surge_changed.emit(true, overdrive_surge_health, overdrive_surge_max_health)
		if overdrive_surge_health <= 0.0:
			end_run()
		return

	# Coasting collision reduces speed by 50% of current_speed (min 20 m/s), scaled to 80% when Hoverboard is active
	if is_coasting:
		var speed_loss: float = maxf(current_speed * coasting_crash_speed_percent, coasting_crash_min_speed_loss) * coasting_crash_multiplier
		current_speed = maxf(0.0, current_speed - speed_loss)

		# Apply the slowdown immediately to the player body so high-speed impacts don't lag behind
		if player:
			player.dash_decel_rate = 0.0
			player.is_currently_dashing = false
			player.current_speed = current_speed
			if player.body:
				player.body.velocity.z = -current_speed

		if current_speed <= 0.0:
			end_run()
		return
	
	var total_damage: float = damage * obstacle_damage_multiplier
	var remaining_damage: float = total_damage

	# Deduct damage from main suit power first
	if current_power > 0.0:
		var absorbed_by_main: float = minf(current_power, remaining_damage)
		current_power = maxf(0.0, current_power - absorbed_by_main)
		remaining_damage -= absorbed_by_main
		power_changed.emit(current_power, max_power)

	# Spill any leftover damage into Overdriven Rocket stacks
	if remaining_damage > 0.0 and is_overcharged:
		remaining_damage = _drain_overdrive_stacks(remaining_damage)

	if current_power <= 0.0 and not is_overcharged:
		# Apply proportional speed loss for any unabsorbed damage past zero power (max 50%, or 40% with Hoverboard)
		if not has_overdriven_rocket and remaining_damage > 0.0:
			var overflow_ratio: float = clampf(remaining_damage / maxf(total_damage, 0.001), 0.0, 1.0)
			var speed_loss: float = current_speed * coasting_crash_speed_percent * overflow_ratio * coasting_crash_multiplier
			current_speed = maxf(0.0, current_speed - speed_loss)

			# Apply the slowdown immediately to the player body
			if player:
				player.dash_decel_rate = 0.0
				player.is_currently_dashing = false
				player.current_speed = current_speed
				if player.body:
					player.body.velocity.z = -current_speed

			if current_speed <= 0.0:
				end_run()
				return

		_handle_zero_power()


## Terminates active run, saves statistics and earned coins to SQLite, and optionally fires game over signal.
func end_run(emit_game_over: bool = true) -> void:
	if not is_run_active:
		return

	if get_node_or_null("/root/DatabaseManager"):
		DatabaseManager.save_run()
		DatabaseManager.add_coins()
		
	is_run_active = false
	is_coasting = false
	if is_overdrive_surge:
		is_overdrive_surge = false
		overdrive_surge_health = 0.0
		overdrive_surge_changed.emit(false, 0.0, overdrive_surge_max_health)
		
	is_invincible = false
	current_speed = 0.0
	if emit_game_over:
		game_over_triggered.emit()


## Returns a 0.0 -> 1.0 scale factor for dash cost and return duration.
## Full (1.0) at or below half of max_speed; decreases linearly to 0.0 at max_speed.
func get_dash_scale(multiplier: float = 2.0) -> float:
	if multiplier <= 1.0 or max_speed <= 0.0:
		return 0.0
	var half_max: float = max_speed / multiplier
	if current_speed <= half_max:
		return 1.0
	return clampf((max_speed - current_speed) / maxf(max_speed - half_max, 0.001), 0.0, 1.0)


## Returns the suit power required to dash at the current speed.
func get_effective_dash_cost(multiplier: float = 2.0) -> float:
	return float(dash_cost) * get_dash_scale(multiplier)


## Power drain callback invoked when player dashes.
func dash() -> void:
	var mult: float = player.dash_multiplier if player else 2.0
	var effective_cost: float = get_effective_dash_cost(mult)
	if effective_cost <= 0.0:
		return
	current_power = clampf(current_power - effective_cost, 0.0, max_power)
	power_changed.emit(current_power, max_power)
	if current_power <= 0.0 and not is_overcharged:
		_handle_zero_power()
