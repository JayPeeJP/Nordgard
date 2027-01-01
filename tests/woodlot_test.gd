extends Node

var checks := 0
var failures := 0
var farm: Node2D
var player: CharacterBody2D
var woodlot: Woodlot
var hud: Control
var test_path := "user://woodlot_test_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func refresh_nodes() -> void:
	farm = get_tree().current_scene as Node2D
	player = farm.get_node("Player")
	woodlot = farm.get_node("Woodlot")
	hud = farm.get_node("UI/ScreenUI/HUD")


func press_interact() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame


func weather_as(type: String) -> void:
	Weather.current_weather = type
	Weather.weather_changed.emit(type, Weather.current_temperature)


func run_tests() -> void:
	var initial := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(initial)
	get_tree().current_scene = initial
	refresh_nodes()
	weather_as("Klart")
	check(woodlot.get_remaining() == 8 and "8/8" in woodlot.status.text, "New woodlot offers eight wood")
	check(hud.winter_label.text == "Vinter om 84 d" and "5,8" in hud.food_reserve_label.text and "3,3" in hud.wood_reserve_label.text, "Starting reserves and season countdown visible")
	var initial_wood := Inventory.get_amount("wood")
	player.global_position = woodlot.global_position + Vector2(0, 90)
	woodlot.interact()
	check(Inventory.get_amount("wood") == initial_wood, "Remote gathering refused")
	player.global_position = woodlot.global_position + Vector2(0, 32)
	Inventory.select_slot(1)
	await press_interact()
	check(woodlot.get_remaining() == 8 and "Velg øks" in woodlot.status.text, "Real E action with wrong tool rejected")
	Inventory.select_slot(0)
	var energy := PlayerRest.energy
	await press_interact()
	check(Inventory.get_amount("wood") == initial_wood + 2 and woodlot.get_remaining() == 6, "Real E action collects two wood")
	check(is_equal_approx(PlayerRest.energy, energy - PlayerRest.TREE_HIT_COST), "Gathering costs energy")
	check("Sanket 2" in woodlot.status.text and "3,7" in hud.wood_reserve_label.text, "Feedback and reserve HUD refreshed")
	check(SaveManager.save_game(test_path), "Save partly used daily quota")
	var snapshot := SaveManager.capture_state(farm)
	check(snapshot["version"] == SaveManager.SAVE_VERSION and snapshot["woodlot"] == {"day": 1, "collected": 2}, "Quota included in v15")
	for _i in range(5):
		woodlot.interact()
	check(woodlot.get_remaining() == 0 and Inventory.get_amount("wood") == initial_wood + 8, "Daily cap cannot be bypassed by repeated interaction")
	energy = PlayerRest.energy
	woodlot.interact()
	check(PlayerRest.energy == energy and "Kom tilbake" in woodlot.status.text, "Exhausted woodlot spends no energy")
	check(await SaveManager.load_game(test_path), "Load partly used quota")
	refresh_nodes()
	check(woodlot.get_remaining() == 6 and Inventory.get_amount("wood") == initial_wood + 2 and "6/8" in woodlot.status.text, "Save/load restores wood and quota exactly")
	weather_as("Snøstorm")
	check(woodlot.get_remaining() == 2 and "2/4" in woodlot.status.text, "Snowstorm halves daily gathering limit")
	woodlot.interact()
	check(woodlot.get_remaining() == 0 and Inventory.get_amount("wood") == initial_wood + 4, "Retains already gathered wood under storm limit")
	GameTime.advance_day()
	weather_as("Storm")
	check(woodlot.get_remaining() == 4 and "4/4" in woodlot.status.text, "Next day replenishes storm quota")
	woodlot.interact()
	woodlot.interact()
	check(woodlot.get_remaining() == 0 and Inventory.get_amount("wood") == initial_wood + 8, "Storm quota independently enforced")
	GameTime.advance_day()
	weather_as("Klart")
	check(woodlot.get_remaining() == 8, "Clear day restores full quota")
	Inventory.add_item("wood", 999)
	var full := Inventory.get_amount("wood")
	energy = PlayerRest.energy
	woodlot.interact()
	check(woodlot.get_remaining() == 8 and Inventory.get_amount("wood") == full and energy == PlayerRest.energy, "Full inventory never wastes wood quota or energy")
	Inventory.remove_item("wood", 1)
	woodlot.interact()
	check(Inventory.get_amount("wood") == full and woodlot.get_remaining() == 7, "Partial inventory space consumes only one quota unit")
	# Validate malformed data before replacing the farm.
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	var malformed := snapshot.duplicate(true)
	malformed.erase("woodlot")
	check(not SaveManager.validate_state(malformed, template), "Missing quota rejected")
	malformed["woodlot"] = {"day": 1, "collected": 9}
	check(not SaveManager.validate_state(malformed, template), "Excess quota rejected")
	malformed["woodlot"] = {"day": 2, "collected": 1}
	check(not SaveManager.validate_state(malformed, template), "Future quota rejected")
	malformed["woodlot"] = {"day": 0, "collected": 2}
	check(not SaveManager.validate_state(malformed, template), "Invalid zero day rejected")
	var legacy := snapshot.duplicate(true)
	legacy["version"] = 10
	legacy.erase("woodlot")
	check(SaveManager.validate_state(legacy, template), "Version 10 without woodlot remains compatible")
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	template.free()
	check(await SaveManager.load_game(test_path), "Legacy farm loads")
	refresh_nodes()
	check(woodlot.get_remaining() == 8 and Inventory.get_amount("wood") == initial_wood + 2, "Migrated farm has unused woodland without extra inventory")
	woodlot.interact()
	check(woodlot.get_remaining() == 6, "Gather after legacy migration")
	# Same inventory/cellar food points, independent of storage location.
	Inventory.select_slot(4)
	var reserve_text: String = hud.food_reserve_label.text
	FoodStorage.deposit_selected(3)
	check(hud.food_reserve_label.text == reserve_text, "Moving food into cellar does not change total food estimate")
	FoodStorage.withdraw("potato", 1)
	check(hud.food_reserve_label.text == reserve_text, "Withdrawing food does not double count")
	# Verify no interaction after death, and no replenishment from a stopped clock.
	PlayerVitals.restore_state({"health": 0.0, "satiety": 20.0, "body_temperature": 34.0})
	var old_remaining := woodlot.get_remaining()
	var old_wood := Inventory.get_amount("wood")
	Inventory.select_slot(0)
	woodlot.interact()
	GameTime.advance_day()
	check(SurvivalFailure.dead and woodlot.get_remaining() == old_remaining and Inventory.get_amount("wood") == old_wood, "Death freezes woodland quota and actions")
	check(await SaveManager.start_new_game(), "New farm resets woodlot")
	refresh_nodes()
	check(not SurvivalFailure.dead and woodlot.get_remaining() == woodlot.get_daily_limit() and woodlot.capture_state() == {"day": 0, "collected": 0}, "Fresh run has full quota")
	# Use real E and the previously unused shovel to manage excess water.
	var plot := farm.get_node("FarmPlot") as FarmPlot
	player.global_position = plot.global_position + Vector2(-42, 0)
	plot.soil_moisture = 95
	Inventory.select_slot(3)
	energy = PlayerRest.energy
	await press_interact()
	check(plot.soil_moisture == 95 and PlayerRest.energy == energy, "Unprepared soil cannot be drained")
	Inventory.select_slot(1)
	await press_interact()
	Inventory.select_slot(4)
	await press_interact()
	check(plot.current_crop != null, "Plant crop before drainage")
	var crop := plot.current_crop
	crop.crop_health = 80
	crop.wet_stress_days = 2
	Inventory.select_slot(3)
	energy = PlayerRest.energy
	await press_interact()
	check(plot.soil_moisture == 75 and is_equal_approx(PlayerRest.energy, energy - PlayerRest.DRAIN_COST), "Shovel drains twenty moisture and costs energy")
	check(crop.crop_health == 80 and crop.wet_stress_days == 2, "Drainage does not heal previous crop damage or reset stress")
	await press_interact()
	check(plot.soil_moisture == 65, "Drainage stops at safe minimum")
	energy = PlayerRest.energy
	await press_interact()
	check(plot.soil_moisture == 65 and PlayerRest.energy == energy, "Safe moisture and energy preserved by no-op shovel")
	weather_as("Regn")
	Weather.current_temperature = 12
	Weather.target_temperature = 12
	Weather.weather_days_remaining = 3
	GameTime.advance_day()
	check(plot.soil_moisture == 85 and crop.crop_health == 80 and crop.wet_stress_days == 0, "Next ordinary rainy day remains within safe range")
	check(await SaveManager.start_new_game(), "Reset before harsh winter fixture")
	refresh_nodes()
	# A winter without preparations still kills; this fixture starts on the
	# first winter day with a cold house and no heat, then uses normal minutes.
	GameTime.day = 85
	GameTime.total_day = 85
	Weather.current_temperature = -18.0
	Weather.target_temperature = -18.0
	weather_as("Snøstorm")
	Weather.weather_days_remaining = 28
	HouseClimate.restore_state(HouseClimate.default_state(-18.0))
	var house := farm.get_node("House") as FarmHouse
	player.global_position = house.outside_spawn.global_position
	house.toggle_door()
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	check(hud.winter_label.text == "Vinter: 28 d igjen", "Winter days left displayed")
	for _i in range(3 * 1440):
		if SurvivalFailure.dead:
			break
		GameTime.advance_minute()
	check(SurvivalFailure.dead and "kulde" in SurvivalFailure.cause.to_lower() and GameTime.year == 1, "Unheated severe winter ends in death from cold")
	check(GameTime.death_time_enabled, "Winter death freezes clock")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path + suffix))
	print("WOODLOT TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
