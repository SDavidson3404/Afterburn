## Pre-run Loadout interface script.
## Displays only unlocked gadgets (plus Standard Run) and initializes the player's equipped gadget.
class_name LoadoutUI
extends Control

@export_category("Node References")
## Reference to the main power manager node responsible for tracking run state.
@export var power_node: Node

# Panel Containers
@export var gadget_panel: PanelContainer

# Gadget Selection Controls
@export var gadget_option: OptionButton

## Filtered gadget IDs currently shown in the OptionButton ("None" + unlocked gadgets).
var _available_ids: Array[String] = []


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if has_node("CanvasLayer"):
		$CanvasLayer.show()
	show()

	# Remove focus traps on UI elements
	if gadget_option:
		gadget_option.focus_mode = Control.FOCUS_NONE

	# Populate dropdown with Standard Run + permanently unlocked gadgets only
	_available_ids.clear()
	gadget_option.clear()

	_available_ids.append("None")
	gadget_option.add_item("None (Standard Run)", 0)

	var db_mgr = get_node_or_null("/root/DatabaseManager")
	if db_mgr:
		for gid in DatabaseManager.GADGET_UNLOCK_ORDER:
			if db_mgr.is_gadget_unlocked(gid):
				_available_ids.append(gid)
				gadget_option.add_item(DatabaseManager.GADGET_DISPLAY_NAMES.get(gid, gid), _available_ids.size() - 1)

	# Select the gadget chosen in Main Menu Settings or used in the last run
	var target_id: String = db_mgr.chosen_starting_gadget if db_mgr else "None"
	var target_idx: int = _available_ids.find(target_id)
	gadget_option.selected = target_idx if target_idx != -1 else 0

	gadget_panel.show()


func _on_exit_menu_button_pressed() -> void:
	get_tree().change_scene_to_file("uid://lipxi2n8t1a2")


func _on_confirm_start_button_pressed() -> void:
	if not power_node:
		return

	# Free old gadget instance to prevent memory leaks
	if power_node.selected_gadget:
		power_node.selected_gadget.queue_free()
		power_node.selected_gadget = null

	var selected_idx: int = gadget_option.selected
	if selected_idx >= 0 and selected_idx < _available_ids.size():
		var gadget_id: String = _available_ids[selected_idx]
		if gadget_id != "None":
			var gadget_instance: GadgetBase = GadgetBase.create_by_id(gadget_id)
			if gadget_instance:
				power_node.add_child(gadget_instance)
				power_node.selected_gadget = gadget_instance


	# Capture mouse and start run
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if has_node("CanvasLayer"):
		$CanvasLayer.hide()
	hide()
	power_node.start_run()
