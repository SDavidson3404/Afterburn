## Overdriven Rocket loadout gadget.
## Replaces zero-power coasting with a high-risk Overdrive Surge while granting a temporary fuel-free overcharged state when activated.
extends GadgetBase


func _init() -> void:
	gadget_name = "Overdriven Rocket"
	gadget_id = "overdriven_rocket"
	cooldown_crystals_required = 1


## Dynamic recharge cost: 1 crystal at 0-1 stored overdrives, +1 crystal for every 2 stored.
func get_cooldown_crystals_required(power_manager: Node) -> int:
	if not power_manager or not ("overdrive_rocket_timers" in power_manager):
		return 1
	var stored_count: int = power_manager.overdrive_rocket_timers.size()
	@warning_ignore("integer_division")
	return 1 + (stored_count / 2)


## Applies loadout passive trait: Enables Overdrive Surge mechanics in the power manager when suit fuel reaches zero.
func apply_loadout_nerf(power_manager: Node) -> void:
	if power_manager:
		power_manager.set("has_overdriven_rocket", true)


## Activates overcharged rocket state, suspending passive fuel drain for a timed window.
func activate_ability(_player: Node3D, power_manager: Node, _is_from_loadout: bool = false, _charges: int = -1) -> void:
	if power_manager and power_manager.has_method("activate_overdrive_rocket"):
		power_manager.activate_overdrive_rocket()
		AudioManager.play_sound(load("res://Sound Effects/Rocket.mp3"))
