extends Node

var checks := 0
var failures := 0
var test_path := "user://gameplay_fixes_test_%s.json" % Time.get_ticks_usec()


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


func set_house(temperature: float, fuel: int, condition: float = 100.0, insulation: float = 100.0) -> void:
	HouseClimate.restore_state({
		"indoor_temperature": temperature,
		"fuel_minutes": fuel,
		"condition": condition,
		"insulation": insulation,
		"player_inside": false
	})


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle_physics()

	# Full heat in a cold room, gradual taper above 22 C, no added heat
	# at/above 30 C. There must be no artificial cooling of hot weather.
	check(is_equal_approx(HouseClimate.get_effective_stove_heat(10.0), HouseClimate.STOVE_HEAT_PER_MINUTE), "Cold room receives full heating")
	check(is_equal_approx(HouseClimate.get_effective_stove_heat(22.0), HouseClimate.STOVE_HEAT_PER_MINUTE), "Full output at taper start")
	check(is_equal_approx(HouseClimate.get_effective_stove_heat(26.0), HouseClimate.STOVE_HEAT_PER_MINUTE * 0.5), "Output tapers smoothly")
	check(HouseClimate.get_effective_stove_heat(30.0) == 0.0 and HouseClimate.get_effective_stove_heat(45.0) == 0.0, "No added heat at or above stove ceiling")
	check(HouseClimate.get_effective_stove_heat(29.999) <= 0.001001, "Heat cannot overshoot ceiling in final step")
	for weather_temperature in [-25.0, 10.0, 28.0, 30.0]:
		set_house(10.0, HouseClimate.MAX_FUEL_MINUTES)
		var peak := HouseClimate.indoor_temperature
		for i in range(6 * HouseClimate.MAX_FUEL_MINUTES):
			# Refill test fixture only, so multiple days of continuous
			# firing stress the upper bound at maximum house quality.
			if HouseClimate.fuel_minutes == 0:
				HouseClimate.fuel_minutes = HouseClimate.MAX_FUEL_MINUTES
			HouseClimate.simulate_minute(weather_temperature, "Klart")
			peak = maxf(peak, HouseClimate.indoor_temperature)
		check(peak <= 30.0001, "Continuous firing never exceeds 30 C at outside %s C" % weather_temperature)
		check(HouseClimate.indoor_temperature > 18.0, "Continuous firing still heats at outside %s C" % weather_temperature)
	set_house(30.0, 50)
	HouseClimate.simulate_minute(30.0, "Klart")
	check(HouseClimate.fuel_minutes == 49 and HouseClimate.indoor_temperature == 30.0, "Fuel still burns at ceiling, no free preservation")
	set_house(35.0, 50)
	HouseClimate.simulate_minute(35.0, "Klart")
	check(HouseClimate.indoor_temperature == 35.0 and HouseClimate.fuel_minutes == 49, "Hot outdoor air is not artificially clamped")
	set_house(40.0, 50)
	HouseClimate.simulate_minute(10.0, "Klart")
	check(HouseClimate.indoor_temperature < 40.0 and HouseClimate.indoor_temperature > 30.0, "Previously overheated house cools naturally without added stove heat")

	# Save compatibility: older overheating is normalized without losing fuel
	# or quality. Version 6 retains legitimate ambient warmth above 30 C.
	set_house(90.0, 400, 87.5, 95.0)
	Weather.current_temperature = -10.0
	Weather.target_temperature = -10.0
	Weather.current_weather = "Klart"
	var old := SaveManager.capture_state(farm)
	old["version"] = 5
	write_json(old)
	check(await SaveManager.load_game(test_path), "Overheated version 5 save loads")
	farm = get_tree().current_scene as Node2D
	check(HouseClimate.indoor_temperature == 30.0 and HouseClimate.fuel_minutes == 400, "Old artificial overheating normalized while fuel preserved")
	check(HouseClimate.house_condition == 87.5 and HouseClimate.insulation == 95.0, "Version 5 quality preserved")
	GameTime.advance_minute()
	check(HouseClimate.indoor_temperature < 30.0 and HouseClimate.fuel_minutes == 399, "Clamped previous house cools/burns normally")
	old["weather"]["temperature"] = 35.0
	old["weather"]["target_temperature"] = 35.0
	old["house"]["indoor_temperature"] = 90.0
	write_json(old)
	check(await SaveManager.load_game(test_path), "Overheated legacy save with hot ambient loads")
	farm = get_tree().current_scene as Node2D
	check(HouseClimate.indoor_temperature == 35.0, "Migration respects outdoor heat above stove limit")
	check(SaveManager.save_game(test_path), "Migrated save uses bounded heating version")
	check(SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path + ".bak")["version"] == 5, "Previous version 5 save retained")
	check(await SaveManager.load_game(test_path) and HouseClimate.indoor_temperature == 35.0, "New save retains legitimate high ambient temperature")
	farm = get_tree().current_scene as Node2D
	var invalid := old.duplicate(true)
	invalid["house"].erase("condition")
	DirAccess.remove_absolute(test_path + ".bak")
	write_json(invalid)
	check(not await SaveManager.load_game(test_path), "Version 5 still requires valid condition")

	# Actual E interaction: crop removal must force a new hoe pass.
	var plot := farm.get_node("FarmPlot") as FarmPlot
	var other := farm.get_node("FarmPlot2") as FarmPlot
	var player := farm.get_node("Player") as CharacterBody2D
	player.global_position = plot.global_position + Vector2(-42, 0)
	await settle_physics()
	GameTime.total_day = 20
	GameTime.day = 20
	plot.soil_moisture = 62.5
	Inventory.select_slot(1)
	await press_e()
	check(plot.soil_state == FarmPlot.SoilState.TILLED, "Actual E with hoe prepares plot")
	Inventory.select_slot(5)
	await press_e()
	check(plot.current_crop != null, "Actual E plants carrot after tilling")
	if plot.current_crop == null:
		finish()
		return
	other.till_soil()
	other.interact()
	check(other.current_crop != null and other.soil_state == FarmPlot.SoilState.TILLED, "Independent plot planted")
	await press_e()
	check(plot.current_crop != null and plot.soil_state == FarmPlot.SoilState.TILLED, "Premature harvest leaves growing crop and till state unchanged")
	var carrot_count := Inventory.get_amount("carrot")
	plot.current_crop.state = Crop.State.READY
	var amount := plot.current_crop.calculate_harvest()
	var old_weather_day := plot.last_weather_day
	await press_e()
	check(plot.current_crop == null and Inventory.get_amount("carrot") == carrot_count + amount, "Actual E harvests crop normally")
	check(plot.soil_state == FarmPlot.SoilState.UNTILLED and plot.get_node("Sprite2D").self_modulate == Color.WHITE, "Harvest restores unprepared soil and visual")
	check(plot.soil_moisture == 62.5 and plot.last_weather_day == old_weather_day, "Harvest preserves moisture and weather history")
	check(other.current_crop != null and other.soil_state == FarmPlot.SoilState.TILLED, "Harvest does not affect other planted soil")
	carrot_count = Inventory.get_amount("carrot")
	await press_e()
	check(plot.current_crop == null and Inventory.get_amount("carrot") == carrot_count, "Attempt to replant without hoe cannot spend seed")
	Inventory.select_slot(2)
	await press_e()
	check(plot.soil_moisture == 62.5, "Unprepared soil cannot be watered")
	Inventory.select_slot(1)
	await press_e()
	check(plot.soil_state == FarmPlot.SoilState.TILLED and plot.get_node("Sprite2D").self_modulate != Color.WHITE, "Hoe prepares and updates plot visual again")
	Inventory.select_slot(5)
	await press_e()
	check(plot.current_crop != null and Inventory.get_amount("carrot") == carrot_count - 1, "Second sow succeeds only after hoe")
	if plot.current_crop == null:
		finish()
		return

	# Every removal path must reset the soil, including overripe and no yield.
	plot.current_crop.planted_day = GameTime.total_day - plot.current_crop.days_to_grow - plot.current_crop.harvest_window
	plot.current_crop.update_growth_stage()
	check(plot.current_crop.state == Crop.State.OVERRIPE, "Overripe fixture valid")
	await press_e()
	check(plot.current_crop == null and plot.soil_state == FarmPlot.SoilState.UNTILLED, "Overripe harvest requires retilling")
	for state in [Crop.State.READY, Crop.State.DEAD, Crop.State.ROTTEN]:
		plot.till_soil()
		plot.interact()
		check(plot.current_crop != null, "Plant another crop for removal case")
		if plot.current_crop == null:
			finish()
			return
		plot.current_crop.state = state
		plot.current_crop.crop_health = 0.0
		var before_count := Inventory.get_amount("carrot")
		plot.interact()
		check(plot.current_crop == null and plot.soil_state == FarmPlot.SoilState.UNTILLED and Inventory.get_amount("carrot") == before_count, "Zero yield/dead/rotten removal resets soil: " + str(state))
		await get_tree().process_frame
	check(plot.soil_moisture == 62.5, "All removal paths preserve moisture")

	# Save/load the harvested plot; it remains empty/unprepared and cannot
	# be planted untilled after a restart.
	check(SaveManager.save_game(test_path), "Save harvested soil")
	check(await SaveManager.load_game(test_path), "Reload harvested soil")
	farm = get_tree().current_scene as Node2D
	plot = farm.get_node("FarmPlot")
	check(plot.current_crop == null and plot.soil_state == FarmPlot.SoilState.UNTILLED, "Reload preserves unprepared empty soil")
	check(plot.soil_moisture == 62.5 and plot.get_node("Sprite2D").self_modulate == Color.WHITE, "Reload preserves moisture and untilled visual")
	Inventory.select_slot(5)
	carrot_count = Inventory.get_amount("carrot")
	plot.interact()
	check(plot.current_crop == null and Inventory.get_amount("carrot") == carrot_count, "Reload cannot bypass retill rule")
	plot.till_soil()
	plot.interact()
	check(plot.current_crop != null and Inventory.get_amount("carrot") == carrot_count - 1, "Reload plot can be tilled and replanted")
	finish()


func write_json(data: Dictionary) -> void:
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func finish() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	print("GAMEPLAY FIX TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)
