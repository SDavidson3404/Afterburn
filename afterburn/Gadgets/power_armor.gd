## Power Armor loadout gadget.
## Trades increased collision damage for a multi-hit protective shield layer that absorbs obstacle impacts.
extends GadgetBase

@export_category("Armor Configuration")
## Maximum number of obstacle hits the armor shield can absorb before breaking.
@export var max_hits: int = 4


func _init() -> void:
	gadget_name = "Power Armor"
	gadget_id = "power_armor"
	cooldown_crystals_required = 4


## Applies loadout handicap: Increases base obstacle collision damage by 20%.
func apply_loadout_nerf(power_manager: Node) -> void:
	power_manager.obstacle_damage_multiplier = 1.2


## Activates power armor shield with partial or full hits, or overrides an active loadout armor on pickup.
func activate_ability(player: Node3D, power_manager: Node, is_from_loadout: bool = false, charges: int = -1) -> void:
	var target_hits: int = max_hits if (not is_from_loadout or charges <= 0) else clampi(charges, 1, max_hits)

	var existing = player.get_node_or_null("PowerArmorInstance") as PowerArmorInstance
	if existing and not existing.is_queued_for_deletion():
		if not is_from_loadout:
			if existing.is_from_loadout and power_manager and power_manager.selected_gadget and power_manager.selected_gadget.gadget_id == gadget_id:
				existing.pending_refund_charges = existing.hits_remaining
				print("[POWER ARMOR OVERRIDE] Pickup overrode loadout Power Armor (", existing.hits_remaining, " hits left) -> ", existing.pending_refund_charges, " charges queued for refund.")
			existing.is_from_loadout = false
			existing.hits_remaining = max_hits
			existing.max_hits = max_hits
		else:
			existing.hits_remaining = target_hits
			existing.max_hits = max_hits
			existing.is_from_loadout = true
		return

	var active_armor = PowerArmorInstance.new()
	active_armor.max_hits = max_hits
	active_armor.hits_remaining = target_hits
	active_armor.power_manager = power_manager
	active_armor.is_from_loadout = is_from_loadout
	active_armor.name = "PowerArmorInstance"
	player.add_child(active_armor)


## Inner component node attached to the player that intercepts obstacle damage.
class PowerArmorInstance extends Node:
	## Remaining hits the armor shield can absorb.
	var hits_remaining: int = 4

	## Maximum hit capacity used for HUD segments and recharges.
	var max_hits: int = 4

	## Reference to the main power manager node.
	var power_manager: Node = null

	## Whether this armor instance was created via loadout gadget activation.
	var is_from_loadout: bool = false

	## Leftover loadout hits to refund as charges once an overriding pickup breaks.
	var pending_refund_charges: int = 0

	var _is_broken: bool = false


	func _ready() -> void:
		# Register shield layer with power manager to intercept incoming collision damage
		if power_manager and power_manager.has_method("register_armor_layer"):
			power_manager.register_armor_layer(self)


	## Decrements armor durability when hit. Returns true if the armor breaks on this hit.
	func absorb_hit() -> bool:
		if _is_broken:
			return true
		hits_remaining -= 1

		if hits_remaining <= 0:
			_break_armor()
			return true
		return false


	## Unregisters shield layer, refunds queued loadout charges if any, and frees the instance.
	func _break_armor() -> void:
		if _is_broken:
			return
		_is_broken = true

		if power_manager and power_manager.has_method("unregister_armor_layer"):
			power_manager.unregister_armor_layer(self)
		if pending_refund_charges > 0 and power_manager and power_manager.has_method("refund_gadget_charges"):
			power_manager.refund_gadget_charges("power_armor", pending_refund_charges)
			pending_refund_charges = 0
		queue_free()
