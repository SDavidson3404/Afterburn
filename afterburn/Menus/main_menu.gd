extends Node2D

@onready var stats_label: Label = %StatsLabel
@onready var stats_panel: PanelContainer = %StatsPanel
@onready var leaderboard_panel: PanelContainer = $Leaderboard/LeaderboardPanel
@onready var setting_panel: PanelContainer = $Settings/SettingPanel
@onready var shop: CanvasLayer = $Shop
@onready var gadget_menu: OptionButton = $Settings/SettingPanel/VBoxContainer/GadgetMenu
@onready var scores_label: RichTextLabel = $Leaderboard/LeaderboardPanel/VBoxContainer/Scores
@onready var res_label: Label = $Settings/SettingPanel/VBoxContainer/ResLabel
@onready var h_slider: HSlider = $Settings/SettingPanel/VBoxContainer/HSlider
var reset_unlocks_button: Button = null
var reset_confirm_layer: CanvasLayer = null

const PLACE_NAMES: Array[String] = [
	"1st Place:",
	"2nd Place:",
	"3rd Place:",
	"4th Place:",
	"5th Place:",
	"6th Place:",
	"7th Place:",
	"8th Place:",
	"9th Place:",
	"10th Place:"
]

const DISPLAY_TO_ID: Dictionary = {
	"None": "None",
	"Pulse Wave": "pulse_wave",
	"Magnet": "magnet",
	"Power Armor": "power_armor",
	"Hoverboard": "hoverboard",
	"Overdriven Rocket": "overdriven_rocket"
}


func _ready() -> void:
	if h_slider:
		h_slider.value = get_window().content_scale_factor
	if res_label:
		res_label.text = "UI Scale: " + str(get_window().content_scale_factor) + "x"

	for item in DatabaseManager.unlocked_gadgets:
		_on_shop_bought(item)
	for i in range(gadget_menu.item_count):
		var item_text: String = gadget_menu.get_item_text(i)
		if DISPLAY_TO_ID.get(item_text, "None") == DatabaseManager.chosen_starting_gadget or item_text == DatabaseManager.chosen_starting_gadget:
			gadget_menu.select(i)

	_update_leaderboard_display()
	_setup_reset_unlocks_ui()


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_stats_pressed() -> void:
	_update_lifetime_stats_display()
	if stats_panel.visible:
		stats_panel.hide()
	else:
		stats_panel.show()


func _update_lifetime_stats_display() -> void:
	if not stats_label:
		return

	if get_node_or_null("/root/DatabaseManager"):
		var stats: Dictionary = DatabaseManager.lifetime_stats()
		if stats.is_empty():
			stats_label.text = "No lifetime stats found."
			return

		stats_label.text = (
			"Total Runs: %s\n" % DatabaseManager.format_number(stats.get("total_runs", 0)) +
			"High Score: %s\n" % DatabaseManager.format_number(stats.get("high_score", 0)) +
			"Lifetime Score: %s\n" % DatabaseManager.format_number(stats.get("total_lifetime_score", 0)) +
			"Max Distance: %sm\n" % DatabaseManager.format_number(stats.get("max_distance", 0)) +
			"Total Distance: %sm\n" % DatabaseManager.format_number(stats.get("total_distance", 0)) +
			"Max Crystals: %s\n" % DatabaseManager.format_number(stats.get("max_crystals", 0)) +
			"Total Crystals: %s\n" % DatabaseManager.format_number(stats.get("total_crystals", 0)) +
			"Max Dodges: %s\n" % DatabaseManager.format_number(stats.get("max_dodges", 0)) +
			"Total Dodges: %s\n" % DatabaseManager.format_number(stats.get("total_dodges", 0)) +
			"Gadgets Collected: %s" % DatabaseManager.format_number(stats.get("total_gadgets", 0))
		)
	else:
		stats_label.text = "Database not connected."


func _on_start_game_pressed() -> void:
	get_tree().change_scene_to_file("res://Core Files/testing_ground.tscn")


func _on_leaderboard_pressed() -> void:
	_update_leaderboard_display()
	if leaderboard_panel.visible:
		leaderboard_panel.hide()
	else:
		leaderboard_panel.show()


## Populates the Top 10 leaderboard RichTextLabel with player names, scores, and gadget-colored dashes.
func _update_leaderboard_display() -> void:
	if not scores_label:
		return

	var entries: Array = []
	if get_node_or_null("/root/DatabaseManager"):
		entries = DatabaseManager.get_top_leaderboard(10)

	var lines: PackedStringArray = []
	for i in range(10):
		var place_title: String = PLACE_NAMES[i]
		if i < entries.size():
			var entry: Dictionary = entries[i]
			var raw_name: String = str(entry.get("player_name", "PLAYER")).replace("[", "(").replace("]", ")")
			var score_str: String = DatabaseManager.format_number(int(entry.get("score", 0)))
			var gadget_key: String = str(entry.get("starting_gadget", "None"))
			var colored_dash: String = DatabaseManager.get_gadget_dash_bbcode(gadget_key)
			
			lines.append("%s %s%s (%s)" % [place_title, colored_dash, raw_name, score_str])
		else:
			lines.append("%s ---" % place_title)

	scores_label.text = "\n".join(lines)


func _on_settings_pressed() -> void:
	if setting_panel.visible:
		setting_panel.hide()
	else:
		setting_panel.show()


func _on_shop_pressed() -> void:
	if shop.visible:
		shop.hide()
	else:
		if shop.has_method("refresh_shop_ui"):
			shop.refresh_shop_ui()
		shop.show()


func _on_shop_bought(item: String) -> void:
	var display_name: String = ""
	var item_id: int = 0
	match item.to_lower():
		"pulse_wave":
			display_name = "Pulse Wave"
			item_id = 1
		"magnet":
			display_name = "Magnet"
			item_id = 2
		"power_armor":
			display_name = "Power Armor"
			item_id = 3
		"hoverboard":
			display_name = "Hoverboard"
			item_id = 4
		"overdriven_rocket":
			display_name = "Overdriven Rocket"
			item_id = 5

	if display_name.is_empty():
		return

	# Prevent duplicate entries in GadgetMenu
	for i in range(gadget_menu.item_count):
		if gadget_menu.get_item_text(i) == display_name:
			return

	gadget_menu.add_item(display_name, item_id)


func _on_gadget_menu_item_selected(index: int) -> void:
	var selected_text: String = gadget_menu.get_item_text(index)
	DatabaseManager.chosen_starting_gadget = DISPLAY_TO_ID.get(selected_text, "None")
	DatabaseManager.save_wallet()


func _on_h_slider_value_changed(value: float) -> void:
	if res_label:
		res_label.text = "UI Scale: " + str(value) + "x"
	get_window().content_scale_factor = value


## Centers all Settings controls, adds the Reset Unlocks button under GadgetMenu, and builds the "Are you sure?" popup.
func _setup_reset_unlocks_ui() -> void:
	var settings_vbox := get_node_or_null("Settings/SettingPanel/VBoxContainer") as VBoxContainer
	if settings_vbox:
		# Center the entire stack vertically inside SettingPanel
		settings_vbox.alignment = BoxContainer.ALIGNMENT_CENTER

		# Center text on existing Settings labels and dropdown
		if res_label:
			res_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

		var gadget_label := settings_vbox.get_node_or_null("GadgetLabel") as Label
		if gadget_label:
			gadget_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

		if gadget_menu:
			gadget_menu.alignment = HORIZONTAL_ALIGNMENT_CENTER

		if not settings_vbox.has_node("ResetUnlocksButton"):
			var spacer := Control.new()
			spacer.name = "ResetSpacer"
			spacer.custom_minimum_size = Vector2(0, 10)
			settings_vbox.add_child(spacer)

			reset_unlocks_button = Button.new()
			reset_unlocks_button.name = "ResetUnlocksButton"
			reset_unlocks_button.text = "Reset Unlocks"
			reset_unlocks_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
			reset_unlocks_button.custom_minimum_size = Vector2(0, 42)
			reset_unlocks_button.add_theme_font_size_override("font_size", 28)
			reset_unlocks_button.pressed.connect(_on_reset_unlocks_pressed)
			settings_vbox.add_child(reset_unlocks_button)

	if reset_confirm_layer != null:
		return

	reset_confirm_layer = CanvasLayer.new()
	reset_confirm_layer.name = "ResetConfirmLayer"
	reset_confirm_layer.layer = 20
	reset_confirm_layer.visible = false
	add_child(reset_confirm_layer)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.0, 0.0, 0.0, 0.65)
	reset_confirm_layer.add_child(backdrop)

	var confirm_panel := PanelContainer.new()
	confirm_panel.set_anchors_preset(Control.PRESET_CENTER)
	confirm_panel.offset_left = -150.0
	confirm_panel.offset_top = -80.0
	confirm_panel.offset_right = 150.0
	confirm_panel.offset_bottom = 80.0
	confirm_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	confirm_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	reset_confirm_layer.add_child(confirm_panel)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(280, 140)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	confirm_panel.add_child(vbox)

	var title_label := Label.new()
	title_label.text = "Are you sure?"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 26)
	vbox.add_child(title_label)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 20)
	vbox.add_child(hbox)

	var yes_button := Button.new()
	yes_button.text = "YES"
	yes_button.custom_minimum_size = Vector2(100, 45)
	yes_button.add_theme_font_size_override("font_size", 20)
	yes_button.pressed.connect(_on_reset_confirm_yes_pressed)
	hbox.add_child(yes_button)

	var no_button := Button.new()
	no_button.text = "NO"
	no_button.custom_minimum_size = Vector2(100, 45)
	no_button.add_theme_font_size_override("font_size", 20)
	no_button.pressed.connect(_on_reset_confirm_no_pressed)
	hbox.add_child(no_button)


func _on_reset_unlocks_pressed() -> void:
	if reset_confirm_layer:
		reset_confirm_layer.show()


func _on_reset_confirm_no_pressed() -> void:
	if reset_confirm_layer:
		reset_confirm_layer.hide()


func _on_reset_confirm_yes_pressed() -> void:
	if get_node_or_null("/root/DatabaseManager"):
		DatabaseManager.reset_unlocks_and_coins()

	# Reset Starting Gadget dropdown back to "None" only
	if gadget_menu:
		gadget_menu.clear()
		gadget_menu.add_item("None", 0)
		gadget_menu.select(0)

	# Refresh Shop UI immediately in case it is currently open
	if shop and shop.has_method("refresh_shop_ui"):
		shop.refresh_shop_ui()

	if reset_confirm_layer:
		reset_confirm_layer.hide()
