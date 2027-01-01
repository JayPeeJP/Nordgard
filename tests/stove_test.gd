extends Node

var checks := 0
var failures := 0
var test_path := "user://stove_test_%s.json" % Time.get_ticks_usec()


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


func press_e() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle_physics()
	var house := farm.get_node("House") as FarmHouse
	var stove = house.get_node("Interior/Stove")
	var player := farm.get_node("Player") as CharacterBody2D
	var hud = farm.get_node("UI/ScreenUI/HUD")
	var wood_count := Inventory.get_amount("wood")
	var wood_minutes := HouseClimate.MINUTES_PER_WOOD
	var capacity := HouseClimate.MAX_FUEL_MINUTES
	check(wood_count > 4, "Starting inventory has test fuel")
	check(not HouseClimate.is_burning() and not stove.fire_glow.visible and not stove.flame.visible, "New stove is empty and unlit")
	check(hud.stove_label.text == "Vedovn: Slukket", "HUD reports unlit stove")

	# A stove must be used in person; the hidden body cannot accept fuel.
	Inventory.select_slot(6)
	stove.interact()
	check(Inventory.get_amount("wood") == wood_count and HouseClimate.fuel_minutes == 0, "Cannot fuel from outside")
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter house")
	stove.interact()
	check(Inventory.get_amount("wood") == wood_count and HouseClimate.fuel_minutes == 0, "Cannot fuel from far side of room")
	player.global_position = house.to_global(Vector2(62, -7))
	await settle_physics()
	var hit := player.move_and_collide(Vector2(0, -100))
	check(hit != null and hit.get_collider() == stove, "Stove has physical collision")
	await settle_physics()

	Inventory.select_slot(4)
	var potatoes := Inventory.get_amount("potato")
	await press_e()
	check(Inventory.get_amount("wood") == wood_count and Inventory.get_amount("potato") == potatoes, "Food is not consumed at stove")
	check(HouseClimate.fuel_minutes == 0 and hud.stove_status_label.text == "Velg ved i hotbaren.", "Wrong selection feedback")
	Inventory.select_slot(0)
	await press_e()
	check(HouseClimate.fuel_minutes == 0 and Inventory.get_amount("axe") == 1, "Tools cannot fuel stove")
	Inventory.select_slot(9)
	await press_e()
	check(HouseClimate.fuel_minutes == 0, "Empty selected slot cannot fuel stove")

	# Split stack verifies that fuel comes only from the selected hotbar slot.
	check(Inventory.add_item("wood", 1) == 0, "Second stack can be added")
	var original_stack := Inventory.slots[6].amount
	Inventory.select_slot(7)
	check(Inventory.get_selected_item() != null and Inventory.get_selected_item().item_id == "wood", "Second stack selected")
	await press_e()
	check(Inventory.slots[7] == null and Inventory.slots[6].amount == original_stack, "Last item in selected stack consumed without changing other stack")
	check(HouseClimate.fuel_minutes == wood_minutes and HouseClimate.is_burning(), "One log lights stove for four game hours")
	check(stove.fire_glow.visible and stove.flame.visible and hud.stove_label.text == "Vedovn: 4t 00m", "Burning art and HUD update")
	check(hud.stove_status_label.text == "Tente vedovnen.", "Lighting feedback")
	await press_e()
	check(Inventory.slots[6].amount == original_stack and HouseClimate.fuel_minutes == wood_minutes, "Empty selected stack does not silently take other wood")

	Inventory.select_slot(6)
	for i in range(3):
		await press_e()
	check(HouseClimate.fuel_minutes == capacity and Inventory.get_amount("wood") == wood_count - 3, "Three more logs fill stove")
	await press_e()
	check(HouseClimate.fuel_minutes == capacity and Inventory.get_amount("wood") == wood_count - 3, "Full stove rejects extra fuel without loss")
	check(hud.stove_status_label.text == "Vedovnen er full.", "Full stove feedback")
	# No partial log can be lost. One minute before a whole log fits, refuse;
	# exactly at the boundary, accept it and fill to capacity.
	HouseClimate.restore_state({"indoor_temperature": 10.0, "player_inside": true, "fuel_minutes": capacity - wood_minutes + 1})
	var wood_before_refill := Inventory.get_amount("wood")
	await press_e()
	check(Inventory.get_amount("wood") == wood_before_refill and HouseClimate.fuel_minutes == capacity - wood_minutes + 1, "Do not waste a log if only part fits")
	HouseClimate.simulate_minute(10.0)
	await press_e()
	check(Inventory.get_amount("wood") == wood_before_refill - 1 and HouseClimate.fuel_minutes == capacity, "Refill works exactly when a whole log fits")

	# Empty the inventory but keep the loaded fuel. No free replenishment.
	var remaining_wood := Inventory.get_amount("wood")
	check(Inventory.remove_item("wood", remaining_wood), "Remove unused wood for dry-fuel test")
	HouseClimate.restore_state({"indoor_temperature": -20.0, "player_inside": true, "fuel_minutes": wood_minutes})
	await press_e()
	check(HouseClimate.fuel_minutes == wood_minutes and hud.stove_status_label.text == "Du har ikke ved.", "No-wood interaction does not create fuel")
	Weather.current_temperature = -20.0
	Weather.target_temperature = -20.0
	Weather.current_weather = "Snøstorm"
	PlayerVitals.restore_state({"health": 100.0, "satiety": 80.0, "body_temperature": 36.0})
	GameTime.advance_minute()
	check(HouseClimate.fuel_minutes == wood_minutes - 1, "Actual game minute consumes exactly one fuel minute")
	check(is_equal_approx(HouseClimate.indoor_temperature, -20.0 + HouseClimate.STOVE_HEAT_PER_MINUTE), "Burning adds heat after normal heat loss")
	check(PlayerVitals.get_player_ambient_temperature() == HouseClimate.indoor_temperature, "Player receives newly calculated indoor temperature")
	check(hud.stove_label.text == "Vedovn: 3t 59m", "HUD countdown uses in-game minutes")
	var state_before_refresh := HouseClimate.capture_state()
	Weather.weather_changed.emit(Weather.current_weather, Weather.current_temperature)
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	check(HouseClimate.capture_state() == state_before_refresh, "HUD/weather refresh does not consume fuel")
	GameTime.set_test_time(true)
	GameTime.advance_minute()
	GameTime.set_test_time(false)
	check(HouseClimate.fuel_minutes == wood_minutes - 2, "Test time uses same fuel consumption per game minute")

	# In hard winter, steady firing raises the temperature from -20 C.
	HouseClimate.restore_state({"indoor_temperature": -20.0, "player_inside": true, "fuel_minutes": capacity})
	for i in range(2 * wood_minutes):
		HouseClimate.simulate_minute(-20.0, "Snøstorm")
	check(HouseClimate.indoor_temperature > 12.0 and HouseClimate.indoor_temperature < 25.0, "Eight hours of burning warms cabin in -20 C and blizzard")
	check(HouseClimate.fuel_minutes == capacity - 2 * wood_minutes, "Half the full fuel charge remains")
	PlayerVitals.restore_state({"health": 90.0, "satiety": 80.0, "body_temperature": 36.0})
	GameTime.advance_minute()
	check(PlayerVitals.body_temperature > 36.0, "Warm indoor air allows cold player to recover temperature")

	player.global_position = house.inside_spawn.global_position
	check(house.toggle_door(), "Exit while stove is burning")
	var before_exit_fuel := HouseClimate.fuel_minutes
	var before_exit_temp := HouseClimate.indoor_temperature
	GameTime.advance_minute()
	check(HouseClimate.fuel_minutes == before_exit_fuel - 1 and HouseClimate.indoor_temperature > before_exit_temp, "Stove keeps burning and warming house while outdoors")
	check(PlayerVitals.get_player_ambient_temperature() == -27.0, "Outdoor player receives no stove warmth")

	# Last minute produces heat, then the unheated room cools naturally.
	HouseClimate.restore_state({"indoor_temperature": 12.0, "player_inside": false, "fuel_minutes": 1})
	HouseClimate.simulate_minute(-20.0)
	check(HouseClimate.fuel_minutes == 0 and not HouseClimate.is_burning(), "Fuel burns out exactly at zero")
	check(is_equal_approx(HouseClimate.indoor_temperature, 12.0 + (-20.0 - 12.0) / HouseClimate.thermal_response_minutes + HouseClimate.STOVE_HEAT_PER_MINUTE), "Last fuel minute contributes heat")
	check(not stove.fire_glow.visible and not stove.flame.visible and hud.stove_label.text == "Vedovn: Slukket", "Extinction updates graphics and HUD")
	var hot_temp := HouseClimate.indoor_temperature
	HouseClimate.simulate_minute(-20.0)
	check(HouseClimate.indoor_temperature < hot_temp and HouseClimate.fuel_minutes == 0, "Extinguished stove cools, fuel never becomes negative")

	# Save exact burning state and outside position, then reload.
	HouseClimate.restore_state({"indoor_temperature": 14.5, "player_inside": false, "fuel_minutes": 313})
	check(SaveManager.save_game(test_path), "Save while stove burning outside")
	check(SaveManager._read_data(test_path)["house"]["fuel_minutes"] == 313, "Save stores exact remaining fuel")
	HouseClimate.simulate_minute(-20.0)
	check(await SaveManager.load_game(test_path), "Load burning stove")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	stove = house.get_node("Interior/Stove")
	player = farm.get_node("Player")
	hud = farm.get_node("UI/ScreenUI/HUD")
	check(HouseClimate.fuel_minutes == 313 and HouseClimate.indoor_temperature == 14.5 and not HouseClimate.player_inside, "Load restores burning fuel and heat without ticking")
	check(stove.fire_glow.visible and hud.stove_label.text == "Vedovn: 5t 13m", "Restored stove art and countdown")
	GameTime.advance_minute()
	check(HouseClimate.fuel_minutes == 312, "Fire continues normally after restore")
	check(Inventory.get_amount("wood") == 0, "Loading does not recreate consumed firewood")
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter warm house after loading")
	HouseClimate.restore_state({"indoor_temperature": 18.25, "player_inside": true, "fuel_minutes": 199})
	check(SaveManager.save_game(test_path), "Save burning stove from inside")
	var exact_position := player.global_position
	check(await SaveManager.load_game(test_path), "Reload burning stove inside")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	check(HouseClimate.player_inside and HouseClimate.fuel_minutes == 199 and HouseClimate.indoor_temperature == 18.25 and player.global_position.is_equal_approx(exact_position), "Indoor burning save restores exact state and position")

	# Invalid or missing fuel must not overwrite a running game.
	DirAccess.remove_absolute(test_path + ".bak")
	var state := SaveManager.capture_state(farm)
	for invalid_value in [-1, capacity + 1, 3.5, "240", true, null]:
		var invalid := state.duplicate(true)
		invalid["house"]["fuel_minutes"] = invalid_value
		write_json(invalid)
		check(not await SaveManager.load_game(test_path) and get_tree().current_scene == farm and HouseClimate.fuel_minutes == 199, "Reject malformed fuel value: %s" % str(invalid_value))
	var missing := state.duplicate(true)
	missing["house"].erase("fuel_minutes")
	write_json(missing)
	check(not await SaveManager.load_game(test_path), "Reject missing fuel in schema 6")

	# Prior version 3 preserves indoor temperature and presence without
	# inventing fuel. Only a position colliding with the new stove moves.
	var legacy := state.duplicate(true)
	legacy["version"] = 3
	legacy["house"].erase("fuel_minutes")
	legacy["house"].erase("condition")
	legacy["house"].erase("insulation")
	legacy["house"]["indoor_temperature"] = 9.75
	legacy["player_position"] = [exact_position.x, exact_position.y]
	write_json(legacy)
	check(await SaveManager.load_game(test_path), "Unchanged version 3 indoor save loads")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	check(HouseClimate.fuel_minutes == 0 and HouseClimate.indoor_temperature == 9.75 and HouseClimate.player_inside, "Version 3 starts unlit, preserves warmth and shelter")
	check(HouseClimate.house_condition == HouseClimate.START_CONDITION and HouseClimate.insulation == HouseClimate.START_INSULATION, "Version 3 receives starting house quality")
	check(player.global_position.is_equal_approx(exact_position), "Non-overlapping version 3 indoor position preserved")
	var old_stove_position := house.to_global(Vector2(62, -49))
	legacy["player_position"] = [old_stove_position.x, old_stove_position.y]
	write_json(legacy)
	check(await SaveManager.load_game(test_path), "Version 3 save overlapping new stove loads")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	check(HouseClimate.player_inside and player.global_position.is_equal_approx(house.inside_spawn.global_position), "Old player overlapping stove moved to safe indoor position")
	check(HouseClimate.fuel_minutes == 0 and HouseClimate.indoor_temperature == 9.75, "Migration never adds fuel or changes stored heat")
	check(SaveManager.save_game(test_path), "Version 3 upgrades on next save")
	check(SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path + ".bak")["version"] == 3, "Migrated schema and previous backup stored")
	legacy["house"]["player_inside"] = false
	legacy["player_position"] = [160.0, 200.0]
	write_json(legacy)
	check(await SaveManager.load_game(test_path), "Version 3 outside save loads")
	player = get_tree().current_scene.get_node("Player")
	check(not HouseClimate.player_inside and HouseClimate.fuel_minutes == 0 and player.global_position.is_equal_approx(Vector2(160, 200)), "Version 3 outside position is unchanged")

	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	print("STOVE TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)


func write_json(data: Dictionary) -> void:
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
