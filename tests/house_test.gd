extends Node

var checks := 0
var failures := 0
var test_path := "user://house_test_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func press_interact() -> void:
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


func settle_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle_physics()
	var house := farm.get_node("House") as FarmHouse
	var player := farm.get_node("Player") as CharacterBody2D
	var hud = farm.get_node("UI/ScreenUI/HUD")
	check(not HouseClimate.player_inside and house.exterior.visible and not house.interior.visible, "New farm starts outside with roof visible")
	check(hud.location_label.text == "Sted: Ute" and house.door_hint.text == "E: Gå inn", "Outside HUD and door prompt")
	check(not house.toggle_door(), "Cannot enter a house from far away")

	var original_time := GameTime.get_time_string()
	var original_inventory := Inventory.get_amount("potato")
	player.global_position = house.outside_spawn.global_position
	await settle_physics()
	var collision := player.move_and_collide(Vector2(0, -110))
	check(collision != null and not house.contains_interior_position(player.global_position), "Closed door physically blocks walking into house")
	await settle_physics()
	await press_interact()
	check(HouseClimate.player_inside, "Actual E input enters house")
	check(house.contains_interior_position(player.global_position) and player.global_position.is_equal_approx(house.inside_spawn.global_position), "Player placed safely inside")
	check(not house.exterior.visible and house.interior.visible, "Roof removed and interior shown")
	check(hud.location_label.text == "Sted: Inne" and house.door_hint.text == "E: Gå ut", "Indoor HUD and exit prompt")
	check(GameTime.get_time_string() == original_time and Inventory.get_amount("potato") == original_inventory, "Entry does not advance time or alter inventory")
	check(farm.get_node("FarmPlot") != null and farm.get_node("Tree") != null, "Farm remains loaded indoors")

	# Check back/side wall physics by moving within the room, and verify
	# the door cannot be used remotely from the far side of the room.
	await settle_physics()
	collision = player.move_and_collide(Vector2(0, -250))
	check(collision != null and house.contains_interior_position(player.global_position), "Back wall contains player")
	check(not house.toggle_door(), "Cannot exit through distant door")
	collision = player.move_and_collide(Vector2(-250, 0))
	check(collision != null and house.contains_interior_position(player.global_position), "Side wall contains player")
	player.global_position = house.inside_spawn.global_position
	await settle_physics()
	await press_interact()
	check(not HouseClimate.player_inside and player.global_position.is_equal_approx(house.outside_spawn.global_position), "Actual E input exits at outdoor marker")
	check(house.exterior.visible and not house.interior.visible and hud.location_label.text == "Sted: Ute", "Roof and outside HUD restored on exit")
	await settle_physics()
	await press_interact()
	check(HouseClimate.player_inside, "Door can be used again without scene reload")

	# Indoor air follows outdoor weather gradually, without a heat source.
	HouseClimate.restore_state({"indoor_temperature": 10.0, "player_inside": true})
	Weather.current_temperature = -20.0
	Weather.current_weather = "Snøstorm"
	check(PlayerVitals.get_player_ambient_temperature() == 10.0, "Sheltered player uses indoor air, not winter exposure")
	var previous := HouseClimate.indoor_temperature
	HouseClimate.simulate_minute(-20.0)
	check(HouseClimate.indoor_temperature < previous and HouseClimate.indoor_temperature > -20.0, "Unheated room cools gradually")
	check(is_equal_approx(HouseClimate.indoor_temperature, previous + (-20.0 - previous) / HouseClimate.thermal_response_minutes), "Thermal response uses game minutes")
	for i in range(3600):
		HouseClimate.simulate_minute(-20.0)
	check(HouseClimate.indoor_temperature < -19.0 and HouseClimate.indoor_temperature >= -20.0, "Unheated room eventually loses heat without artificial warmth")
	previous = HouseClimate.indoor_temperature
	HouseClimate.simulate_minute(20.0)
	check(HouseClimate.indoor_temperature > previous and HouseClimate.indoor_temperature < 20.0, "Room also warms gradually as outdoor weather improves")

	HouseClimate.restore_state({"indoor_temperature": 12.0, "player_inside": true})
	PlayerVitals.restore_state({"health": 90.0, "satiety": 70.0, "body_temperature": 36.0})
	var target_temperature := 12.0 + (-20.0 - 12.0) * HouseClimate.get_heat_loss_multiplier(Weather.current_weather) / HouseClimate.thermal_response_minutes
	GameTime.advance_minute()
	check(is_equal_approx(HouseClimate.indoor_temperature, target_temperature), "Actual game minute updates indoor temperature exactly once")
	check(PlayerVitals.body_temperature > 36.0, "Player warms indoors rather than cooling in the blizzard")
	check(is_equal_approx(PlayerVitals.satiety, 70.0 - PlayerVitals.SATIETY_LOSS_PER_DAY / 1440.0), "Hunger continues indoors")
	check("Hus:" in hud.indoor_temperature_label.text, "HUD displays house temperature")
	var state_before_refresh := HouseClimate.capture_state()
	var vitals_before_refresh := PlayerVitals.capture_state()
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	Weather.weather_changed.emit(Weather.current_weather, Weather.current_temperature)
	check(state_before_refresh == HouseClimate.capture_state() and vitals_before_refresh == PlayerVitals.capture_state(), "Refresh signals do not heat or cool the house or player")

	# Save indoors, then exit and change state. F9 restores the exact room
	# temperature, player position, roof, and the survival simulation input.
	player.global_position = house.inside_spawn.global_position + Vector2(-20, -15)
	HouseClimate.restore_state({"indoor_temperature": 8.75, "player_inside": true})
	PlayerVitals.restore_state({"health": 80.0, "satiety": 65.0, "body_temperature": 35.8})
	var saved_position := player.global_position
	check(SaveManager.save_game(test_path), "Save while inside")
	check(SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION, "Save uses house-aware schema version 15")
	player.global_position = house.inside_spawn.global_position
	await settle_physics()
	await press_interact()
	check(not HouseClimate.player_inside, "Exit before reloading")
	check(PlayerVitals.get_player_ambient_temperature() == -27.0, "Outdoor blizzard exposure returns on exit")
	var cold_body := PlayerVitals.body_temperature
	GameTime.advance_minute()
	check(PlayerVitals.body_temperature < cold_body, "Outdoor cold affects player again")
	check(await SaveManager.load_game(test_path), "Load inside save succeeds")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	hud = farm.get_node("UI/ScreenUI/HUD")
	check(HouseClimate.player_inside and is_equal_approx(HouseClimate.indoor_temperature, 8.75), "Indoor location and temperature restored")
	check(player.global_position.is_equal_approx(saved_position), "Exact indoor player position restored")
	check(house.interior.visible and not house.exterior.visible and hud.location_label.text == "Sted: Inne", "House rendering and HUD restore on load")
	check(is_equal_approx(PlayerVitals.body_temperature, 35.8) and PlayerVitals.satiety == 65.0, "Load does not apply a second survival minute")
	check(is_equal_approx(PlayerVitals.get_player_ambient_temperature(), 8.75), "Restored house supplies player ambient temperature")
	player.global_position = house.inside_spawn.global_position
	await settle_physics()
	await press_interact()
	check(not HouseClimate.player_inside, "Exit works after loading saved interior")
	check(SaveManager.save_game(test_path), "Save outside also succeeds")

	# Invalid data must be rejected without moving the current player.
	DirAccess.remove_absolute(test_path + ".bak")
	var invalid := SaveManager.capture_state(farm)
	invalid["house"]["indoor_temperature"] = 101.0
	write_json(invalid)
	check(not await SaveManager.load_game(test_path) and get_tree().current_scene == farm, "Invalid house temperature rejected")
	invalid = SaveManager.capture_state(farm)
	invalid["house"]["player_inside"] = true
	write_json(invalid)
	check(not await SaveManager.load_game(test_path) and not HouseClimate.player_inside, "Mismatched indoor flag rejected")

	# Version 2 saves have vitals but no building. An old player saved in
	# the footprint must be relocated, not trapped when the house is added.
	var legacy := SaveManager.capture_state(farm)
	legacy["version"] = 2
	legacy.erase("house")
	legacy["player_position"] = [house.global_position.x, house.global_position.y]
	legacy["vitals"] = {"health": 72.0, "satiety": 34.0, "body_temperature": 36.0}
	write_json(legacy)
	check(await SaveManager.load_game(test_path), "Version 2 save loads with new house")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	check(not HouseClimate.player_inside and player.global_position.is_equal_approx(house.outside_spawn.global_position), "Old position in house footprint safely relocated outside")
	check(PlayerVitals.health == 72.0 and PlayerVitals.satiety == 34.0 and PlayerVitals.body_temperature == 36.0, "Version 2 survival stats preserved")
	check(is_equal_approx(HouseClimate.indoor_temperature, Weather.current_temperature), "Legacy unheated cabin starts at current outside temperature")
	check(HouseClimate.fuel_minutes == 0, "Version 2 starts with an empty stove")
	check(HouseClimate.house_condition == HouseClimate.START_CONDITION and HouseClimate.insulation == HouseClimate.START_INSULATION, "Version 2 receives starting house quality")
	check(SaveManager.save_game(test_path), "Old save upgrades to version 15")
	check(SaveManager._read_data(test_path + ".bak")["version"] == 2, "Version 2 backup kept")
	await settle_physics()
	await press_interact()
	check(HouseClimate.player_inside, "Door remains usable after migrating old save")

	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	print("HOUSE TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)


func write_json(data: Dictionary) -> void:
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
