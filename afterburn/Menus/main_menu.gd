extends Node2D

@export var stats_label: Label
@export var stats_panel: PanelContainer
@export var leaderboard_panel: PanelContainer
@export var setting_panel: PanelContainer
@export var shop: CanvasLayer
@export var gadget_menu: OptionButton
@export var scores_label: RichTextLabel
@export var res_label: Label
@export var h_slider: HSlider
@export var credits: CanvasLayer
var reset_confirm_layer: CanvasLayer = null
var how_to_play_layer: CanvasLayer = null
var _htp_title_label: Label = null
var _htp_page_1: Control = null
var _htp_page_2: Control = null
var _htp_prev_button: Button = null
var _htp_next_button: Button = null
var _htp_page_label: Label = null
var _htp_current_page: int = 0
var _credits_title_label: Label = null
var _credits_page_1: Control = null
var _credits_page_2: Control = null
var _credits_prev_button: Button = null
var _credits_next_button: Button = null
var _credits_page_label: Label = null
var _credits_current_page: int = 0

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


func _ready() -> void:
	if h_slider:
		h_slider.value = get_window().content_scale_factor
	if res_label:
		res_label.text = "UI Scale: " + str(get_window().content_scale_factor) + "x"

	for item in DatabaseManager.unlocked_gadgets:
		_on_shop_bought(item)
	var chosen_display: String = DatabaseManager.GADGET_DISPLAY_NAMES.get(DatabaseManager.chosen_starting_gadget, "None")
	for i in range(gadget_menu.item_count):
		if gadget_menu.get_item_text(i) == chosen_display:
			gadget_menu.select(i)
			break

	_update_leaderboard_display()
	_setup_reset_unlocks_ui()
	_setup_how_to_play_ui()
	_setup_credits_ui()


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
	get_tree().change_scene_to_file("uid://grj0ewj21oh0")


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
	var gadget_id: String = item.to_lower()
	var display_name: String = DatabaseManager.GADGET_DISPLAY_NAMES.get(gadget_id, "")
	if display_name.is_empty():
		return

	# Prevent duplicate entries in GadgetMenu
	for i in range(gadget_menu.item_count):
		if gadget_menu.get_item_text(i) == display_name:
			return

	var item_id: int = DatabaseManager.GADGET_UNLOCK_ORDER.find(gadget_id) + 1
	gadget_menu.add_item(display_name, item_id)


func _on_gadget_menu_item_selected(index: int) -> void:
	var item_id: int = gadget_menu.get_item_id(index)
	if item_id > 0 and item_id <= DatabaseManager.GADGET_UNLOCK_ORDER.size():
		DatabaseManager.chosen_starting_gadget = DatabaseManager.GADGET_UNLOCK_ORDER[item_id - 1]
	else:
		DatabaseManager.chosen_starting_gadget = "None"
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

			var reset_unlocks_button := Button.new()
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


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ESC"):
		if how_to_play_layer and how_to_play_layer.visible:
			how_to_play_layer.hide()
		elif credits and credits.visible:
			credits.hide()


func _on_how_to_play_pressed() -> void:
	if how_to_play_layer:
		_show_how_to_play_page(0)
		how_to_play_layer.show()


func _on_how_to_play_close_pressed() -> void:
	if how_to_play_layer:
		how_to_play_layer.hide()


func _show_how_to_play_page(page_index: int) -> void:
	_htp_current_page = clampi(page_index, 0, 1)
	var on_first_page: bool = (_htp_current_page == 0)

	if _htp_page_1:
		_htp_page_1.visible = on_first_page
	if _htp_page_2:
		_htp_page_2.visible = not on_first_page
	if _htp_title_label:
		_htp_title_label.text = "HOW TO PLAY — CONTROLS & OBJECTIVE" if on_first_page else "HOW TO PLAY — GADGETS"
	if _htp_prev_button:
		_htp_prev_button.disabled = on_first_page
	if _htp_next_button:
		_htp_next_button.disabled = not on_first_page
	if _htp_page_label:
		_htp_page_label.text = "Page %d / 2" % (_htp_current_page + 1)


## Builds the 2-page How to Play overlay (Page 1: Controls & Objective, Page 2: Gadgets Table).
func _setup_how_to_play_ui() -> void:
	if how_to_play_layer != null:
		return

	how_to_play_layer = CanvasLayer.new()
	how_to_play_layer.name = "HowToPlayLayer"
	how_to_play_layer.layer = 15
	how_to_play_layer.visible = false
	add_child(how_to_play_layer)

	# Full-screen dimmed backdrop
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.0, 0.0, 0.0, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	how_to_play_layer.add_child(backdrop)

	# Centered modal window matching the main menu border style
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -460.0
	panel.offset_top = -270.0
	panel.offset_right = 460.0
	panel.offset_bottom = 270.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.05, 0.08, 0.96)
	panel_style.set_border_width_all(3)
	panel_style.border_color = Color(0.0, 0.8, 0.8, 1.0)
	panel_style.set_corner_radius_all(14)
	panel.add_theme_stylebox_override("panel", panel_style)
	how_to_play_layer.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(root_vbox)

	# Page Header
	_htp_title_label = Label.new()
	_htp_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_htp_title_label.add_theme_font_size_override("font_size", 28)
	_htp_title_label.add_theme_color_override("font_color", Color(0.0, 0.9, 0.9, 1.0))
	root_vbox.add_child(_htp_title_label)

	# --- PAGE 1: CONTROLS & OBJECTIVE ---
	_htp_page_1 = HBoxContainer.new()
	_htp_page_1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_htp_page_1.add_theme_constant_override("separation", 28)
	root_vbox.add_child(_htp_page_1)

	# Left Column: Controls
	var controls_vbox := VBoxContainer.new()
	controls_vbox.custom_minimum_size = Vector2(300, 0)
	controls_vbox.add_theme_constant_override("separation", 10)
	_htp_page_1.add_child(controls_vbox)

	var controls_header := Label.new()
	controls_header.text = "Controls"
	controls_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_header.add_theme_font_size_override("font_size", 24)
	controls_vbox.add_child(controls_header)

	var controls_grid := GridContainer.new()
	controls_grid.columns = 2
	controls_grid.add_theme_constant_override("h_separation", 8)
	controls_grid.add_theme_constant_override("v_separation", 8)
	controls_vbox.add_child(controls_grid)

	var controls_rows: Array[Array] = [
		["A", "Move Left"],
		["D", "Move Right"],
		["W", "Dash"],
		["S", "Slide"],
		["Space", "Jump"],
		["Shift", "Activate Gadget"],
		["Esc", "Pause"]
	]
	for pair in controls_rows:
		controls_grid.add_child(_make_htp_cell(pair[0], Color(0.0, 0.9, 0.9, 1.0), 18, Color(0.10, 0.12, 0.16, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 95.0))
		controls_grid.add_child(_make_htp_cell(pair[1], Color.WHITE, 18, Color(0.08, 0.08, 0.11, 1.0), HORIZONTAL_ALIGNMENT_LEFT, 0.0, 1.0))

	# Right Column: Objective
	var obj_vbox := VBoxContainer.new()
	obj_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	obj_vbox.add_theme_constant_override("separation", 12)
	_htp_page_1.add_child(obj_vbox)

	var obj_header := Label.new()
	obj_header.text = "Objective"
	obj_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	obj_header.add_theme_font_size_override("font_size", 24)
	obj_vbox.add_child(obj_header)

	var objective_lines: Array[String] = [
		"Using a rocket-powered skateboard, make it as far as you can in the streets with the most points.",
		"A power crystal will spawn every few seconds. Collecting these restores power to your rocket and recharges selected gadget usage.",
		"Dodge obstacles to avoid taking damage.",
		"Gadgets will spawn periodically. Collect these to assist you on your run.",
		"Scoring points earns you coins. Coins are used in the store to unlock permanent gadgets. However, each one comes with a trade-off."
	]
	for line in objective_lines:
		var lbl := Label.new()
		lbl.text = "• " + line
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 18)
		obj_vbox.add_child(lbl)

	# --- PAGE 2: GADGETS TABLE ---
	var page_2_scroll := ScrollContainer.new()
	page_2_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_2_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_htp_page_2 = page_2_scroll
	root_vbox.add_child(page_2_scroll)

	var gadget_table := GridContainer.new()
	gadget_table.columns = 5
	gadget_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gadget_table.add_theme_constant_override("h_separation", 4)
	gadget_table.add_theme_constant_override("v_separation", 4)
	page_2_scroll.add_child(gadget_table)

	# Table Header Row
	var header_bg := Color(0.12, 0.18, 0.22, 1.0)
	gadget_table.add_child(_make_htp_cell("Gadget", Color(0.0, 0.9, 0.9, 1.0), 16, header_bg, HORIZONTAL_ALIGNMENT_CENTER, 145.0))
	gadget_table.add_child(_make_htp_cell("Ability / Use", Color(0.0, 0.9, 0.9, 1.0), 16, header_bg, HORIZONTAL_ALIGNMENT_CENTER, 0.0, 1.45))
	gadget_table.add_child(_make_htp_cell("Trade-off (If Selected)", Color(1.0, 0.45, 0.45, 1.0), 16, header_bg, HORIZONTAL_ALIGNMENT_CENTER, 0.0, 1.0))
	gadget_table.add_child(_make_htp_cell("Crystals\n(Full)", Color(0.0, 0.9, 0.9, 1.0), 15, header_bg, HORIZONTAL_ALIGNMENT_CENTER, 90.0))
	gadget_table.add_child(_make_htp_cell("Partial\nCharge", Color(0.0, 0.9, 0.9, 1.0), 15, header_bg, HORIZONTAL_ALIGNMENT_CENTER, 85.0))

	# Gadget Data Rows
	var gadget_rows: Array[Dictionary] = [
		{
			"id": "pulse_wave",
			"name": "Pulse Wave",
			"use": "Destroys obstacles in front of the player. Destroyed obstacles have a small chance of spawning gadgets.",
			"nerf": "Receives 75% power from crystals instead of 100%.",
			"crystals": "6",
			"partial": false
		},
		{
			"id": "magnet",
			"name": "Magnet",
			"use": "Attracts items from adjacent lanes and nearby heights.",
			"nerf": "Power lasts 10% less time (18s instead of 20s).",
			"crystals": "5",
			"partial": true
		},
		{
			"id": "power_armor",
			"name": "Power Armor",
			"use": "Grants 4 hitpoints that protect the player from damage.",
			"nerf": "Damage to power is increased by 12%.",
			"crystals": "4",
			"partial": true
		},
		{
			"id": "hoverboard",
			"name": "Hoverboard",
			"use": "Jump higher, decelerate slower, and take less damage when out of power. Jumping reduces duration.",
			"nerf": "Base acceleration is increased by 40%.",
			"crystals": "5",
			"partial": true
		},
		{
			"id": "overdriven_rocket",
			"name": "Overdriven Rocket",
			"use": "Grants reserve power used after main power depletes. Cannot dash on reserve power. Can be stacked (+1 crystal cost per 2 stored).",
			"nerf": "Unstable rocket — keep it stable by retaining power... or else!",
			"crystals": "1+",
			"partial": false
		}
	]

	for i in range(gadget_rows.size()):
		var row: Dictionary = gadget_rows[i]
		var row_bg: Color = Color(0.08, 0.08, 0.11, 1.0) if i % 2 == 0 else Color(0.11, 0.11, 0.15, 1.0)
		var hex: String = DatabaseManager.GADGET_COLOR_HEX.get(row["id"], "#ffffff") if get_node_or_null("/root/DatabaseManager") else "#ffffff"
		var name_color: Color = Color.html(hex)
		var partial_enabled: bool = row["partial"]
		var partial_text: String = "Yes" if partial_enabled else "No"
		var partial_color: Color = Color(0.35, 0.95, 0.45, 1.0) if partial_enabled else Color(0.65, 0.65, 0.70, 1.0)

		gadget_table.add_child(_make_htp_cell(row["name"], name_color, 15, row_bg, HORIZONTAL_ALIGNMENT_CENTER, 145.0))
		gadget_table.add_child(_make_htp_cell(row["use"], Color.WHITE, 14, row_bg, HORIZONTAL_ALIGNMENT_LEFT, 0.0, 1.45))
		gadget_table.add_child(_make_htp_cell(row["nerf"], Color(1.0, 0.80, 0.80, 1.0), 14, row_bg, HORIZONTAL_ALIGNMENT_LEFT, 0.0, 1.0))
		gadget_table.add_child(_make_htp_cell(row["crystals"], Color(0.0, 0.9, 0.9, 1.0), 17, row_bg, HORIZONTAL_ALIGNMENT_CENTER, 90.0))
		gadget_table.add_child(_make_htp_cell(partial_text, partial_color, 15, row_bg, HORIZONTAL_ALIGNMENT_CENTER, 85.0))

	# --- FOOTER NAVIGATION ---
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root_vbox.add_child(footer)

	_htp_prev_button = _make_htp_button("< Controls & Objective")
	_htp_prev_button.pressed.connect(func(): _show_how_to_play_page(_htp_current_page - 1))
	footer.add_child(_htp_prev_button)

	_htp_page_label = Label.new()
	_htp_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_htp_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_htp_page_label.add_theme_font_size_override("font_size", 18)
	footer.add_child(_htp_page_label)

	_htp_next_button = _make_htp_button("Gadgets >")
	_htp_next_button.pressed.connect(func(): _show_how_to_play_page(_htp_current_page + 1))
	footer.add_child(_htp_next_button)

	var close_button := _make_htp_button("Close")
	close_button.custom_minimum_size = Vector2(110, 40)
	close_button.pressed.connect(_on_how_to_play_close_pressed)
	footer.add_child(close_button)

	_show_how_to_play_page(0)


## Helper creating a bordered, padded cell for the Controls and Gadgets tables.
func _make_htp_cell(text_value: String, text_color: Color, font_size: int, bg_color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, fixed_width: float = 0.0, stretch_ratio: float = 1.0) -> PanelContainer:
	var cell := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.set_border_width_all(1)
	style.border_color = Color(0.22, 0.35, 0.40, 0.9)
	style.set_corner_radius_all(4)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	cell.add_theme_stylebox_override("panel", style)

	if fixed_width > 0.0:
		cell.custom_minimum_size = Vector2(fixed_width, 0)
	else:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio = stretch_ratio

	var lbl := Label.new()
	lbl.text = text_value
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl.custom_minimum_size = Vector2(10, 0)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", text_color)
	cell.add_child(lbl)
	return cell


## Helper creating navigation buttons styled to match the main menu.
func _make_htp_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(160, 40)
	btn.add_theme_font_size_override("font_size", 18)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 1)
	normal.border_width_left = 5
	normal.border_width_top = 3
	normal.border_width_right = 5
	normal.border_color = Color(0, 0.8, 0.8, 1)
	normal.set_corner_radius_all(10)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = Color(0.776, 0.250, 0.453, 1)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.border_color = Color(0.705, 0.857, 0.590, 1)

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.border_color = Color(0.3, 0.3, 0.35, 0.6)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	return btn


func _on_credits_pressed() -> void:
	if not credits:
		return
	if credits.visible:
		credits.hide()
	else:
		_show_credits_page(0)
		credits.show()
		var backdrop := credits.get_node_or_null("CreditsBackdrop") as Control
		if backdrop:
			backdrop.grab_focus()


func _show_credits_page(page_index: int) -> void:
	_credits_current_page = clampi(page_index, 0, 1)
	var on_first_page: bool = (_credits_current_page == 0)

	if _credits_page_1:
		_credits_page_1.visible = on_first_page
	if _credits_page_2:
		_credits_page_2.visible = not on_first_page
	if _credits_title_label:
		_credits_title_label.text = "Credits" if on_first_page else "Sources Cited"
	if _credits_prev_button:
		_credits_prev_button.disabled = on_first_page
	if _credits_next_button:
		_credits_next_button.disabled = not on_first_page
	if _credits_page_label:
		_credits_page_label.text = "Page %d / 2" % (_credits_current_page + 1)


func _setup_credits_ui() -> void:
	if not credits:
		return

	# Match HowToPlayLayer so Credits renders above Menu, Stats, Leaderboard, Settings, and Shop
	credits.layer = 15

	# Full-screen dimmed backdrop behind PanelContainer that blocks mouse clicks & keyboard focus
	if not credits.has_node("CreditsBackdrop"):
		var backdrop := ColorRect.new()
		backdrop.name = "CreditsBackdrop"
		backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
		backdrop.color = Color(0.0, 0.0, 0.0, 0.78)
		backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
		backdrop.focus_mode = Control.FOCUS_ALL
		backdrop.focus_neighbor_left = NodePath(".")
		backdrop.focus_neighbor_right = NodePath(".")
		backdrop.focus_neighbor_top = NodePath(".")
		backdrop.focus_neighbor_bottom = NodePath(".")
		backdrop.focus_next = NodePath(".")
		backdrop.focus_previous = NodePath(".")
		credits.add_child(backdrop)
		credits.move_child(backdrop, 0)

	var credits_panel := get_node_or_null("Credits/PanelContainer") as PanelContainer
	if credits_panel:
		credits_panel.custom_minimum_size = Vector2(830, 485)

	var credits_vbox := get_node_or_null("Credits/PanelContainer/VBoxContainer2") as VBoxContainer
	if not credits_vbox or credits_vbox.has_node("CreditsPage1"):
		return

	credits_vbox.add_theme_constant_override("separation", 16)
	_credits_title_label = credits_vbox.get_node_or_null("Label") as Label

	# --- PAGE 1: CREDITS (existing scene nodes) ---
	_credits_page_1 = VBoxContainer.new()
	_credits_page_1.name = "CreditsPage1"
	_credits_page_1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_credits_page_1.add_theme_constant_override("separation", 16)
	credits_vbox.add_child(_credits_page_1)

	var credits_hbox := credits_vbox.get_node_or_null("HBoxContainer")
	if credits_hbox:
		credits_vbox.remove_child(credits_hbox)
		_credits_page_1.add_child(credits_hbox)

	var thanks_label := credits_vbox.get_node_or_null("Label2")
	if thanks_label:
		credits_vbox.remove_child(thanks_label)
		_credits_page_1.add_child(thanks_label)

	# --- PAGE 2: SOURCES CITED (empty for now) ---
	var page_2_scroll := ScrollContainer.new()
	page_2_scroll.name = "CreditsPage2"
	page_2_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_2_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_credits_page_2 = page_2_scroll
	credits_vbox.add_child(page_2_scroll)

	var sources_margin := MarginContainer.new()
	sources_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sources_margin.add_theme_constant_override("margin_left", 24)
	sources_margin.add_theme_constant_override("margin_right", 24)
	page_2_scroll.add_child(sources_margin)

	var sources_vbox := VBoxContainer.new()
	sources_vbox.name = "SourcesList"
	sources_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sources_vbox.add_theme_constant_override("separation", 10)
	sources_margin.add_child(sources_vbox)

	# --- FOOTER NAVIGATION ---
	var footer_margin := MarginContainer.new()
	footer_margin.name = "CloseFooter"
	footer_margin.add_theme_constant_override("margin_left", 20)
	footer_margin.add_theme_constant_override("margin_right", 20)
	footer_margin.add_theme_constant_override("margin_bottom", 16)
	credits_vbox.add_child(footer_margin)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	footer_margin.add_child(footer)

	_credits_prev_button = _make_htp_button("< Credits")
	_credits_prev_button.focus_mode = Control.FOCUS_NONE
	_credits_prev_button.pressed.connect(func(): _show_credits_page(_credits_current_page - 1))
	footer.add_child(_credits_prev_button)

	_credits_page_label = Label.new()
	_credits_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_credits_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits_page_label.add_theme_font_size_override("font_size", 18)
	footer.add_child(_credits_page_label)

	_credits_next_button = _make_htp_button("Sources Cited >")
	_credits_next_button.focus_mode = Control.FOCUS_NONE
	_credits_next_button.pressed.connect(func(): _show_credits_page(_credits_current_page + 1))
	footer.add_child(_credits_next_button)

	var close_button := _make_htp_button("Close")
	close_button.custom_minimum_size = Vector2(110, 40)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(_on_credits_close_pressed)
	footer.add_child(close_button)

	_show_credits_page(0)


func _on_credits_close_pressed() -> void:
	if credits:
		credits.hide()
