extends Node

var checks := 0
var failures := 0
var test_path := "user://house_maintenance_test_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func settle_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func press_key(key: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame


func click_button(button: Button) -> void:
	# Inject local viewport GUI events, including pointer motion; the
	# headless display server has no OS mouse cursor.
	var viewport := get_viewport()
	var position := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	viewport.push_input(motion, true)
	await get_tree().process_frame
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.pressed = true
	viewport.push_input(event, true)
	await get_tree().process_frame
	event = InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	viewport.push_input(event, true)
	await get_tree().process_frame


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle_physics()
	var house := farm.get_node("House") as FarmHouse
	var station := house.get_node("MaintenanceStation") as HouseMaintenanceStation
	var player := farm.get_node("Player") as CharacterBody2D
	var panel = farm.get_node("UI/ScreenUI/HUD/MaintenancePanel")
	var starting_wood := Inventory.get_amount("wood")
	var starting_condition := HouseClimate.house_condition
	var starting_insulation := HouseClimate.insulation
	check(not panel.visible, "Maintenance panel starts hidden")
	check(station.collision_layer == 4 and station.collision_mask == 0, "Maintenance point does not obstruct old player positions")
	check(not station.can_use() and not station.repair() and not station.upgrade(), "Cannot use maintenance station remotely")
	station.interact()
	check(not panel.visible and Inventory.get_amount("wood") == starting_wood, "Remote interaction does not open menu or spend wood")

	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter house to test outside-only maintenance")
	station.interact()
	check(not panel.visible and not station.repair() and not station.upgrade(), "Cannot repair through wall from inside")
	check(house.toggle_door(), "Exit house")
	player.global_position = station.global_position + Vector2(0, 35)
	await settle_physics()
	check(station.can_use(), "Station usable at accessible front-right position")
	await press_key(KEY_E)
	check(panel.visible and panel.station == station, "Actual E opens maintenance menu")
	check(panel.condition_label.text == "Tilstand: 75,0 %" and panel.insulation_label.text == "Isolasjon: 60,0 %", "Panel displays current quality")
	check(panel.wood_label.text == "Ved tilgjengelig: " + str(starting_wood), "Panel shows available wood before purchase")
	check("3 ved" in panel.repair_button.text and "5 ved" in panel.upgrade_button.text, "Panel shows repair and upgrade prices")
	check(not panel.repair_button.disabled and not panel.upgrade_button.disabled, "Affordable actions enabled")
	check(panel.get_global_rect().position.x >= 0 and panel.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x and panel.get_global_rect().position.y >= 0 and panel.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y, "Maintenance menu fits viewport")
	check(panel.repair_button.has_focus(), "First available action receives keyboard focus")

	# Actual click purchases a repair, independently of active hotbar tool.
	Inventory.select_slot(0)
	var before_heat := HouseClimate.get_heat_loss_multiplier("Klart")
	await click_button(panel.repair_button)
	check(is_equal_approx(HouseClimate.house_condition, starting_condition + 15.0) and HouseClimate.insulation == starting_insulation, "Repair adds 15 condition without changing insulation")
	check(Inventory.get_amount("wood") == starting_wood - 3 and Inventory.get_amount("axe") == 1, "Repair spends exactly three wood, not tool")
	check(HouseClimate.get_heat_loss_multiplier("Klart") < before_heat, "Repair immediately reduces heat transfer")
	check(panel.status_label.visible and panel.status_label.text == "Huset er reparert.", "Repair feedback visible")
	check(panel.condition_label.text == "Tilstand: 90,0 %" and "2 ved" in panel.repair_button.text, "Panel updates condition and smaller final cost")
	check(panel.wood_label.text == "Ved tilgjengelig: " + str(starting_wood - 3), "Panel updates wood immediately")

	# Keyboard activation verifies accessible controls; final repair is prorated.
	panel.repair_button.grab_focus()
	await press_key(KEY_ENTER)
	check(HouseClimate.house_condition == 100.0 and Inventory.get_amount("wood") == starting_wood - 5, "Keyboard repair reaches 100% for prorated two wood")
	check(panel.repair_button.disabled and not station.repair(), "Full condition cannot be repaired or charged")
	check(Inventory.get_amount("wood") == starting_wood - 5, "Rejected repair leaves inventory unchanged")
	HouseClimate.simulate_minute(Weather.current_temperature, "Klart")
	check(HouseClimate.house_condition < 100.0 and HouseClimate.get_repair_cost() == 0 and panel.repair_button.disabled, "Tiny natural wear does not offer wasteful paid repair")

	# Upgrade is separate. Its benefit updates leakage, not condition,
	# temperature, fuel or time. It can be paid without selecting wood.
	var before_upgrade_condition := HouseClimate.house_condition
	var before_upgrade_temp := HouseClimate.indoor_temperature
	var before_upgrade_fuel := HouseClimate.fuel_minutes
	var before_time := GameTime.get_time_string()
	before_heat = HouseClimate.get_heat_loss_multiplier("Klart")
	await click_button(panel.upgrade_button)
	check(HouseClimate.insulation == 70.0 and HouseClimate.house_condition == before_upgrade_condition, "Upgrade adds 10 insulation and does not repair")
	check(Inventory.get_amount("wood") == starting_wood - 10, "Upgrade spends exactly five wood")
	check(HouseClimate.get_heat_loss_multiplier("Klart") < before_heat, "Upgrade immediately reduces heat transfer")
	check(HouseClimate.indoor_temperature == before_upgrade_temp and HouseClimate.fuel_minutes == before_upgrade_fuel and GameTime.get_time_string() == before_time, "Upgrades do not create heat, replenish fuel or advance time")
	check(panel.status_label.text == "Isolasjonen er forbedret." and panel.insulation_label.text == "Isolasjon: 70,0 %", "Upgrade feedback and quality shown")

	# Cost may span multiple wood stacks. Seed/tool slots are untouched.
	Inventory.remove_item("wood", Inventory.get_amount("wood"))
	var wood_item := ItemDatabase.get_item("wood")
	Inventory.slots[6] = InventorySlot.new(wood_item, 2)
	Inventory.slots[7] = InventorySlot.new(wood_item, 3)
	Inventory.inventory_changed.emit()
	check(Inventory.get_amount("wood") == 5 and not panel.upgrade_button.disabled, "Two small wood stacks cover upgrade cost")
	await click_button(panel.upgrade_button)
	check(HouseClimate.insulation == 80.0 and Inventory.get_amount("wood") == 0 and Inventory.slots[6] == null and Inventory.slots[7] == null, "Upgrade consumes across stacks without shifting slots")
	check(Inventory.get_amount("carrot") == 15 and Inventory.get_amount("axe") == 1, "Other resources unaffected")
	HouseClimate.set_house_condition(40.0)
	check(panel.repair_button.disabled and panel.upgrade_button.disabled, "Insufficient resources disable both buttons")
	check(not station.repair() and not station.upgrade(), "Cannot buy unaffordable action by bypassing button")
	check(HouseClimate.house_condition == 40.0 and HouseClimate.insulation == 80.0 and Inventory.get_amount("wood") == 0, "Failed transactions cannot change quality or inventory")

	# Partial final insulation gain, no overcharge or exceeding the maximum.
	Inventory.add_item("wood", 3)
	HouseClimate.set_insulation(95.0)
	check(HouseClimate.get_insulation_cost() == 3 and not panel.upgrade_button.disabled, "Final 5 pp upgrade is prorated to three wood")
	await click_button(panel.upgrade_button)
	check(HouseClimate.insulation == 100.0 and Inventory.get_amount("wood") == 0 and panel.upgrade_button.disabled, "Final paid upgrade reaches max")
	check(not station.upgrade() and Inventory.get_amount("wood") == 0, "No upgrade past max")

	# Closure behavior: E, Escape and walking away. No remote purchases.
	await press_key(KEY_E)
	check(not panel.visible and panel.station == null, "E closes menu without re-opening")
	await press_key(KEY_E)
	check(panel.visible, "E can reopen menu")
	await press_key(KEY_ESCAPE)
	check(not panel.visible, "Escape closes menu")
	await press_key(KEY_E)
	check(panel.visible, "Can reopen after Escape")
	Inventory.add_item("wood", 10)
	player.global_position = house.outside_spawn.global_position
	await settle_physics()
	check(not panel.visible and not station.can_use(), "Walking away closes menu")
	var before_remote_wood := Inventory.get_amount("wood")
	check(not station.repair() and Inventory.get_amount("wood") == before_remote_wood and HouseClimate.house_condition == 40.0, "Out-of-range purchase rejected")

	# Door behavior remains unchanged despite nearby maintenance target.
	await press_key(KEY_E)
	check(HouseClimate.player_inside and not panel.visible, "E at door still enters house, not maintenance")
	await settle_physics()
	await press_key(KEY_E)
	check(not HouseClimate.player_inside, "E at inside door still exits")

	# Actual repair and quality survive a save and restart, not the open menu.
	player.global_position = station.global_position + Vector2(0, 35)
	await settle_physics()
	await press_key(KEY_E)
	check(panel.visible and not panel.repair_button.disabled, "Return to station with new wood")
	await click_button(panel.repair_button)
	check(HouseClimate.house_condition == 55.0 and HouseClimate.insulation == 100.0 and Inventory.get_amount("wood") == before_remote_wood - 3, "Paid repair after returning works")
	var saved := HouseClimate.capture_state()
	var saved_wood := Inventory.get_amount("wood")
	var saved_pos := player.global_position
	check(SaveManager.save_game(test_path), "Save repaired and upgraded house")
	HouseClimate.set_house_condition(1.0)
	HouseClimate.set_insulation(1.0)
	check(await SaveManager.load_game(test_path), "Reload maintained house")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	station = house.get_node("MaintenanceStation")
	player = farm.get_node("Player")
	panel = farm.get_node("UI/ScreenUI/HUD/MaintenancePanel")
	check(is_equal_approx(HouseClimate.indoor_temperature, float(saved["indoor_temperature"])) and HouseClimate.house_condition == saved["condition"] and HouseClimate.insulation == saved["insulation"] and HouseClimate.fuel_minutes == saved["fuel_minutes"] and HouseClimate.player_inside == saved["player_inside"] and Inventory.get_amount("wood") == saved_wood, "Save restores temperature, quality, fuel and spent materials")
	check(player.global_position.is_equal_approx(saved_pos) and not panel.visible, "Save restores player position but not open menu")
	await settle_physics()
	await press_key(KEY_E)
	check(panel.visible and panel.condition_label.text == "Tilstand: 55,0 %" and panel.insulation_label.text == "Isolasjon: 100,0 %", "Restored station displays correct saved quality")
	check(panel.upgrade_button.disabled and not panel.repair_button.disabled, "Restored menu respects quality and remaining materials")
	await click_button(panel.close_button)
	check(not panel.visible, "Close button works after reload")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	print("MAINTENANCE TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)
