## Hoverboard loadout gadget.
## Trades accelerated track speed progression for boosted jump velocity, reduced dash drain, and extended coasting.
extends GadgetBase

@export_category("Ability Properties")
## Full active duration of the hoverboard buff in seconds.
@export var duration: float = 30.0

const SECONDS_PER_CHARGE: float = 6.0
const JUMP_DURATION_COST: float = 3.0


func _init() -> void:
	gadget_name = "Hoverboard"
	gadget_id = "hoverboard"
	cooldown_crystals_required = 5


## Applies loadout handicap: Increases overall run acceleration rate by 30%.
func apply_loadout_nerf(power_manager: Node) -> void:
	power_manager.speed_acceleration *= 1.30


## Triggers hoverboard with partial or full duration, or overrides an active loadout hoverboard on pickup.
func activate_ability(player: Node3D, power_manager: Node, is_from_loadout: bool = false, charges: int = -1) -> void:
	var target_duration: float = duration if (not is_from_loadout or charges <= 0) else minf(float(charges) * SECONDS_PER_CHARGE, duration)

	var existing = player.get_node_or_null("HoverboardInstance") as HoverboardInstance
	if existing and not existing.is_queued_for_deletion():
		if not is_from_loadout:
			if existing.is_from_loadout and power_manager and power_manager.selected_gadget and power_manager.selected_gadget.gadget_id == gadget_id:
				var leftover_charges: int = int(floor(existing.duration / SECONDS_PER_CHARGE))
				existing.pending_refund_charges = leftover_charges
				print("[HOVERBOARD OVERRIDE] Pickup overrode loadout Hoverboard (", "%.1f" % existing.duration, "s left) -> ", leftover_charges, " charges queued for refund.")
			existing.is_from_loadout = false
			existing.duration = duration
			existing.max_duration = duration
		else:
			existing.duration = target_duration
			existing.max_duration = duration
			existing.is_from_loadout = true
		return

	var hover_instance = HoverboardInstance.new()
	hover_instance.duration = target_duration
	hover_instance.max_duration = duration
	hover_instance.jump_cost = JUMP_DURATION_COST
	hover_instance.player = player
	hover_instance.power_manager = power_manager
	hover_instance.is_from_loadout = is_from_loadout
	hover_instance.name = "HoverboardInstance"
	player.add_child(hover_instance)


## Inner component node attached to the player to manage temporary hoverboard state and stat modifiers.
class HoverboardInstance extends Node:
	var duration: float = 30.0
	var max_duration: float = 30.0
	var jump_cost: float = 3.0
	var player: Node3D = null
	var power_manager: Node = null
	var is_from_loadout: bool = false
	var pending_refund_charges: int = 0
	var _is_ending: bool = false


	func _ready() -> void:
		# Apply active mobility buffs upon entering the scene tree
		if player:
			player.jump_velocity_multiplier = 2.0
			player.dash_decel_multiplier = 0.40

		if power_manager:
			power_manager.coasting_deceleration_multiplier = 0.40
			power_manager.coasting_crash_multiplier = 0.80
			power_manager.overdrive_surge_damage_multiplier = 0.60


	func _process(delta: float) -> void:
		if _is_ending:
			return
		duration -= delta
		if duration <= 0.0:
			_end_hoverboard()


	## Deducts a flat 3.0s whenever the player executes a jump.
	func on_jump() -> void:
		if _is_ending:
			return
		duration -= jump_cost
		if duration <= 0.0:
			_end_hoverboard()


	## Restores default stat multipliers, refunds queued loadout charges if any, and frees the instance.
	func _end_hoverboard() -> void:
		if _is_ending:
			return
		_is_ending = true

		if player:
			player.jump_velocity_multiplier = 1.0
			player.dash_decel_multiplier = 1.0

		if power_manager:
			power_manager.coasting_deceleration_multiplier = 1.0
			power_manager.coasting_crash_multiplier = 1.0
			power_manager.overdrive_surge_damage_multiplier = 1.0
			if pending_refund_charges > 0 and power_manager.has_method("refund_gadget_charges"):
				power_manager.refund_gadget_charges("hoverboard", pending_refund_charges)
				pending_refund_charges = 0

		queue_free()
