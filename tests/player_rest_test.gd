extends Node

var checks := 0
var failures := 0
var test_path := "user://player_rest_test_%s.json" % Time.get_ticks_usec()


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


func set_energy(value: float) -> void:
	var state := PlayerRest.default_state()
	state["energy"] = value
	PlayerRest.restore_state(state)


func set_conditions(temp: float, satiety: float, body: float = 37.0, fuel: int = 0) -> void:
	Weather.current_weather = "Klart"
	Weather.current_temperature = temp
	Weather.target_temperature = temp
	Weather.weather_days_remaining = 3
	HouseClimate.restore_state({"indoor_temperature": temp, "player_inside": true, "fuel_minutes": fuel, "condition": 75.0, "insulation": 60.0})
	PlayerVitals.restore_state({"health": 90.0, "satiety": satiety, "body_temperature": body})


func advance_minutes(count: int) -> void:
	for i in range(count):
		GameTime.advance_minute()


func run_tests() -> void:
	# This feature test starts with previously purchased installations.
	HouseEquipment.restore_state({HouseEquipment.CELLAR: true, HouseEquipment.RACK: true})
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle_physics()
	var house := farm.get_node("House") as FarmHouse
	var player := farm.get_node("Player") as CharacterBody2D
	var bed := house.get_node("Interior/Bed") as BedStation
	var hud = farm.get_node("UI/ScreenUI/HUD")
	var panel = hud.get_node("RestPanel")
	check(PlayerRest.energy == 100.0 and hud.energy_bar.value == 100.0, "New player and HUD fully rested")
	check(not PlayerRest.is_resting() and not GameTime.rest_time_enabled, "Normal clock at start")
	advance_minutes(60)
	check(is_equal_approx(PlayerRest.energy, 95.0), "Awake hour costs exactly 5 energy")
	check(not bed.can_use() and not PlayerRest.start(PlayerRest.Mode.SLEEPING, 480), "Cannot rest from outside")
	bed.interact()
	check(not panel.visible, "Outside bed interaction ignored")

	# Successful work costs energy; failed/no-op attempts do not.
	var tree := farm.get_node("Tree") as FarmTree
	Inventory.select_slot(1)
	tree.take_hit()
	check(is_equal_approx(PlayerRest.energy, 95.0), "Wrong tool does not cost energy")
	Inventory.select_slot(0)
	tree.take_hit()
	check(is_equal_approx(PlayerRest.energy, 93.5), "Successful tree hit costs energy")
	var plot := farm.get_node("FarmPlot") as FarmPlot
	plot.till_soil()
	check(is_equal_approx(PlayerRest.energy, 91.5), "Tilling costs energy")
	plot.till_soil()
	check(is_equal_approx(PlayerRest.energy, 91.5), "Already tilled plot costs nothing")
	plot.soil_moisture = 100.0
	plot.water()
	check(is_equal_approx(PlayerRest.energy, 91.5), "Water at full moisture costs nothing")
	plot.soil_moisture = 40.0
	plot.water()
	check(is_equal_approx(PlayerRest.energy, 91.0), "Effective watering costs energy")
	Inventory.select_slot(4)
	plot.interact()
	check(plot.current_crop != null and is_equal_approx(PlayerRest.energy, 90.5), "Planting costs energy")
	check(is_equal_approx(PlayerRest.get_speed_multiplier(), 1.0), "Healthy energy full movement speed")
	PlayerRest.spend_energy(1000.0)
	check(PlayerRest.energy == 0.0 and hud.energy_bar.value == 0.0 and "Utmattet" in hud.energy_label.text, "Energy bounded and HUD exhaustion warning")
	check(is_equal_approx(PlayerRest.get_speed_multiplier(), 0.55), "Exhaustion slows movement without immobilizing")
	player.global_position = Vector2(100, 55)
	Input.action_press("move_right")
	await settle_physics()
	var low_speed := player.velocity.length()
	Input.action_release("move_right")
	check(is_equal_approx(low_speed, 110.0), "Actual fatigued move speed 55 percent")
	set_energy(25.0)
	check(is_equal_approx(PlayerRest.get_speed_multiplier(), 1.0), "Movement normal at threshold")
	set_energy(12.5)
	check(is_equal_approx(PlayerRest.get_speed_multiplier(), 0.775), "Linear speed reduction")
	var previous_energy := PlayerRest.energy
	var repair_cost := HouseClimate.get_repair_cost()
	check(HouseClimate.repair_house(), "Successful maintenance transaction")
	check(is_equal_approx(PlayerRest.energy, previous_energy - repair_cost * PlayerRest.REPAIR_COST_PER_WOOD), "Repair uses energy proportionate to materials")

	# Real E opens the bed, and GUI button starts rest.
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter house")
	player.global_position = bed.global_position + Vector2(30, 0)
	await settle_physics()
	await press_key(KEY_E)
	check(panel.visible and bed.can_use(), "E opens actual bed")
	check(panel.get_global_rect().position.x >= 0 and panel.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x and panel.get_global_rect().position.y >= 0 and panel.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y, "Rest panel fits viewport")
	check(panel.morning_button.disabled, "Morning jump only available at night")
	check(bed.collision_layer == 4 and bed.collision_mask == 0, "Bed does not trap old save positions")
	set_energy(30.0)
	set_conditions(15.0, 80.0, 37.0, 120)
	Inventory.select_slot(4)
	check(FoodPreservation.start_selected(1) == 1, "Start drying before resting")
	var food_freshness: int = Inventory.slots[4].food_batches[0]["freshness"]
	var wood_count := Inventory.get_amount("wood")
	var carried_count := Inventory.get_amount("potato")
	var start_minute := GameTime.hour * 60 + GameTime.minute
	GameTime.set_test_time(true)
	await click_button(panel.rest_button)
	check(PlayerRest.mode == PlayerRest.Mode.RESTING and PlayerRest.remaining_minutes == 60, "Actual click starts one-hour rest")
	check(GameTime.rest_time_enabled and is_equal_approx(GameTime.get_minute_interval(), GameTime.REST_TIME_INTERVAL), "Rest acceleration overrides test mode")
	check(bed.rest_mark.visible and "Hviler" in hud.energy_label.text and panel.progress_bar.visible, "Rest HUD and bed progress visible")
	var stationary := player.global_position
	Input.action_press("move_right")
	await settle_physics()
	Input.action_release("move_right")
	check(player.global_position.is_equal_approx(stationary) and player.velocity == Vector2.ZERO, "Movement locked in bed")
	await press_key(KEY_F)
	check(Inventory.get_amount("potato") == carried_count, "Cannot eat while resting")
	await press_key(KEY_T)
	check(GameTime.test_time_enabled, "Test mode cannot toggle during rest")
	GameTime._process(GameTime.REST_TIME_INTERVAL * 2.1)
	check(PlayerRest.remaining_minutes == 58, "Accelerated clock advances actual game minutes")
	advance_minutes(58)
	check(not PlayerRest.is_resting() and not GameTime.rest_time_enabled and GameTime.hour * 60 + GameTime.minute == start_minute + 60, "Rest completes at exact elapsed time")
	check(is_equal_approx(PlayerRest.energy, 38.0), "Warm fed hour restores eight energy")
	check(is_equal_approx(PlayerVitals.satiety, 79.0), "Rest still consumes normal satiety")
	check(HouseClimate.fuel_minutes == 60 and Inventory.get_amount("wood") == wood_count, "Stove burns during rest without extra wood")
	check(FoodPreservation.heated_minutes == 60, "Food drying continues during rest")
	check(Inventory.slots[4].food_batches[0]["freshness"] == food_freshness - 60 * ItemData.CARRIED_DECAY, "Food ages during rest")
	check(is_equal_approx(GameTime.get_minute_interval(), GameTime.TEST_TIME_INTERVAL), "Previous speed mode restored")
	GameTime.set_test_time(false)
	check(panel.visible and not panel.progress_bar.visible and "ferdig" in panel.status_label.text, "Completion feedback and controls restored")

	# Cold and hunger reduce recovery; normal health risk remains.
	set_energy(30.0)
	set_conditions(-10.0, 20.0, 35.0)
	check(is_equal_approx(PlayerRest.get_recovery_multiplier(), 0.25), "Cold and hunger independently halve recovery")
	await click_button(panel.rest_button)
	advance_minutes(60)
	check(is_equal_approx(PlayerRest.energy, 32.0) and not PlayerRest.is_resting(), "Poor rest recovers only two energy")
	check(PlayerVitals.health < 90.0 and PlayerVitals.satiety < 20.0, "Cold damage and hunger continue during rest")
	set_conditions(15.0, 0.0)
	check(not PlayerRest.start(PlayerRest.Mode.SLEEPING, 480) and not PlayerRest.can_start(), "Critical starvation prevents starting sleep")
	set_conditions(15.0, 0.01)
	await click_button(panel.rest_button)
	check(PlayerRest.is_resting(), "Can start before critical starvation")
	GameTime.advance_minute()
	check(not PlayerRest.is_resting() and "utsultet" in panel.status_label.text, "Critical starvation wakes player immediately")

	# Cancellation and morning sleep across midnight with a live save.
	set_conditions(15.0, 100.0)
	set_energy(10.0)
	await click_button(panel.sleep_button)
	check(PlayerRest.mode == PlayerRest.Mode.SLEEPING and PlayerRest.remaining_minutes == 480, "Eight-hour sleep option")
	advance_minutes(12)
	var after_nap := PlayerRest.energy
	await press_key(KEY_ESCAPE)
	check(not PlayerRest.is_resting() and not panel.visible and is_equal_approx(PlayerRest.energy, after_nap), "Esc cancels without free remaining recovery")
	check(is_equal_approx(GameTime.get_minute_interval(), GameTime.real_seconds_per_game_minute), "Normal speed after cancellation")
	await press_key(KEY_E)
	GameTime.hour = 18
	GameTime.minute = 0
	check(PlayerRest.get_minutes_until_morning() == 720, "Evening sleep bounded to twelve hours")
	GameTime.hour = 5
	GameTime.minute = 59
	check(PlayerRest.get_minutes_until_morning() == 1, "One minute until morning is supported")
	GameTime.hour = 6
	GameTime.minute = 0
	check(PlayerRest.get_minutes_until_morning() == 0, "Morning option unavailable after 06:00")
	GameTime.hour = 23
	GameTime.minute = 30
	# Re-emit rest change so buttons reflect the new calendar time.
	set_energy(10.0)
	set_conditions(15.0, 100.0)
	check(PlayerRest.get_minutes_until_morning() == 390 and not panel.morning_button.disabled, "Morning sleep enabled and correct duration")
	var day_before := GameTime.total_day
	await click_button(panel.morning_button)
	check(PlayerRest.mode == PlayerRest.Mode.SLEEPING and PlayerRest.remaining_minutes == 390, "GUI starts exact sleep until 06:00")
	advance_minutes(45)
	check(GameTime.total_day == day_before + 1 and GameTime.hour == 0 and GameTime.minute == 15, "Sleep crosses midnight using normal calendar")
	check(plot.last_weather_day == GameTime.total_day and plot.current_crop.last_processed_day == GameTime.total_day, "Weather and planted crop processed at midnight")
	check(Weather.weather_days_remaining == 2, "Weather period advanced only once")
	var active := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path), "Save during active sleep")
	if not SaveManager._read_data(test_path).has("rest"):
		finish()
		return
	advance_minutes(5)
	PlayerRest.cancel()
	check(await SaveManager.load_game(test_path), "Load active sleep")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	bed = house.get_node("Interior/Bed")
	hud = farm.get_node("UI/ScreenUI/HUD")
	panel = hud.get_node("RestPanel")
	check(PlayerRest.is_resting() and PlayerRest.remaining_minutes == 345 and GameTime.rest_time_enabled, "Load resumes exact remaining sleep")
	check(panel.visible and panel.progress_bar.visible and bed.rest_mark.visible, "Loaded session automatically reopens progress")
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(active, "", true), "Active rest state round-trips exactly")
	advance_minutes(345)
	check(not PlayerRest.is_resting() and GameTime.hour == 6 and GameTime.minute == 0 and GameTime.total_day == day_before + 1, "Wakes exactly 06:00 after load")
	check(is_equal_approx(PlayerRest.energy, 91.25), "Full morning sleep restores exact warm energy")
	check(is_equal_approx(PlayerVitals.satiety, 93.5), "Night consumes food normally")
	check(not GameTime.rest_time_enabled and not panel.progress_bar.visible, "Progress and acceleration end")

	# A fully rested player may use bed to pass time without overfilling energy.
	set_energy(99.9)
	set_conditions(15.0, 100.0)
	check(PlayerRest.start(PlayerRest.Mode.RESTING, 60), "Can rest even near full energy")
	advance_minutes(2)
	check(PlayerRest.energy == PlayerRest.MAX_ENERGY, "Energy recovery caps at 100")
	PlayerRest.cancel()

	# The schema protects energy bounds, active session consistency and reach.
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	var bad := active.duplicate(true)
	bad["rest"]["energy"] = 101
	check(not SaveManager.validate_state(bad, template), "Reject invalid energy")
	bad = active.duplicate(true)
	bad["rest"]["remaining_minutes"] = 391
	check(not SaveManager.validate_state(bad, template), "Reject impossible remaining time")
	bad = active.duplicate(true)
	bad["rest"]["mode"] = 0
	check(not SaveManager.validate_state(bad, template), "Reject awake state with active progress")
	bad = active.duplicate(true)
	bad["player_position"] = [100, 50]
	bad["house"]["player_inside"] = false
	check(not SaveManager.validate_state(bad, template), "Reject sleep outside")
	bad = active.duplicate(true)
	bad["player_position"] = [house.inside_spawn.global_position.x, house.inside_spawn.global_position.y]
	check(not SaveManager.validate_state(bad, template), "Reject active session too far from bed")
	bad = active.duplicate(true)
	bad.erase("rest")
	check(not SaveManager.validate_state(bad, template), "Current schema requires rest")
	var legacy := active.duplicate(true)
	legacy["version"] = 8
	legacy.erase("rest")
	check(SaveManager.validate_state(legacy, template), "Version 8 is still supported")
	template.free()
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	check(await SaveManager.load_game(test_path), "Load version 8")
	farm = get_tree().current_scene as Node2D
	var migrated := SaveManager.capture_state(farm)
	check(PlayerRest.energy == 100.0 and not PlayerRest.is_resting() and not GameTime.rest_time_enabled, "Old save defaults to fully rested, awake")
	check(JSON.stringify(migrated["food_preservation"], "", true) == JSON.stringify(legacy["food_preservation"], "", true) and JSON.stringify(migrated["food_storage"], "", true) == JSON.stringify(legacy["food_storage"], "", true), "Prior food state preserved")
	check(SaveManager.save_game(test_path) and SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path + ".bak")["version"] == 8, "Upgrade keeps version 8 backup")
	finish()


func finish() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(test_path + suffix)
	print("REST TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
