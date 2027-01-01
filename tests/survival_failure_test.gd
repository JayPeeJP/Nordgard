extends Node

var checks := 0
var failures := 0
var test_path := "user://survival_failure_test_%s.json" % Time.get_ticks_usec()
var isolated := OS.get_environment("NORDGARD_DEATH_TEST_ISOLATED") == "1"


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
	await get_tree().process_frame
	await get_tree().process_frame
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


func get_overlay(farm: Node) -> Control:
	return farm.get_node("UI/ScreenUI/HUD/DeathScreen")


func write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func fatal_conditions(temperature: float, body: float, satiety: float) -> void:
	Weather.current_weather = "Klart"
	Weather.current_temperature = temperature
	Weather.target_temperature = temperature
	Weather.weather_days_remaining = 3
	PlayerVitals.restore_state({"health": 0.005, "satiety": satiety, "body_temperature": body})


func save_text(path: String) -> String:
	return FileAccess.get_file_as_string(path)


func run_tests() -> void:
	if isolated:
		# The optional real F5/F9 GUI test requires a clean isolated user dir.
		# Refuse to touch a pre-existing save even if the flag was set.
		if SaveManager.has_recovery_file():
			push_error("Isolated death test needs an empty user-data directory.")
			get_tree().quit(1)
			return
		test_path = SaveManager.SAVE_PATH
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle_physics()
	var player := farm.get_node("Player") as CharacterBody2D
	var house := farm.get_node("House") as FarmHouse
	var overlay = get_overlay(farm)
	check(not SurvivalFailure.dead and not overlay.visible, "New game begins alive without overlay")
	check(not GameTime.death_time_enabled and PlayerVitals.health == 100.0, "Normal clock and health")

	if isolated:
		fatal_conditions(15.0, 37.0, 0.0)
		GameTime.advance_minute()
		check(SurvivalFailure.dead and overlay.visible and overlay.load_button.disabled and "Ingen tidligere" in overlay.status_label.text, "No-save death offers a new farm instead of unavailable recovery")
		await click_button(overlay.new_button)
		check(overlay.confirm_container.visible and SurvivalFailure.dead, "No-save restart requires explicit confirmation")
		await click_button(overlay.confirm_button)
		await settle_physics()
		farm = get_tree().current_scene as Node2D
		player = farm.get_node("Player")
		house = farm.get_node("House")
		overlay = get_overlay(farm)
		check(not SurvivalFailure.dead and not SaveManager.has_recovery_file(), "Starting fresh without a save does not create one")

	HouseEquipment.restore_state({HouseEquipment.CELLAR: true, HouseEquipment.RACK: true})
	# Save two different live farm states for primary and backup recovery.
	Inventory.select_slot(0)
	var tree := farm.get_node("Tree") as FarmTree
	tree.take_hit()
	var plot := farm.get_node("FarmPlot") as FarmPlot
	plot.till_soil()
	Inventory.select_slot(4)
	plot.interact()
	check(plot.current_crop != null, "Plant progress before saving")
	check(FoodStorage.deposit_selected(2) == 2, "Cellar progress")
	var backup_state := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path), "First live save")
	Inventory.select_slot(0)
	tree.take_hit()
	Inventory.add_item("wood", 4)
	var primary_state := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path), "Second live save")
	var primary_bytes := save_text(test_path)
	var backup_bytes := save_text(test_path + ".bak")
	check(not primary_bytes.is_empty() and not backup_bytes.is_empty(), "Primary and backup both written")

	# Fatal combined damage: a rapid-clock frame must stop at the lethal
	# minute rather than continuing through the rest of its accumulated time.
	var events := [0]
	SurvivalFailure.state_changed.connect(func() -> void:
		if SurvivalFailure.dead:
			events[0] += 1
	)
	fatal_conditions(-15.0, 34.0, 0.0)
	var before_minute := GameTime.hour * 60 + GameTime.minute
	GameTime.set_test_time(true)
	GameTime._process(1.0)
	check(SurvivalFailure.dead and PlayerVitals.health == 0.0, "Lethal survival damage enters death state")
	check("sult" in SurvivalFailure.cause.to_lower() and "kulde" in SurvivalFailure.cause.to_lower(), "Combined actual cause recorded")
	check(GameTime.hour * 60 + GameTime.minute == before_minute + 1, "Rapid clock stops exactly on lethal minute")
	check(GameTime.death_time_enabled and not GameTime.test_time_enabled, "Death freezes clock and disables test mode")
	check(overlay.visible and "Sult" in overlay.cause_label.text and GameTime.get_time_string() in overlay.date_label.text, "Death overlay shows cause and date")
	var panel_rect: Rect2 = overlay.get_node("Center/Panel").get_global_rect()
	check(panel_rect.position.x >= 0 and panel_rect.end.x <= get_viewport().get_visible_rect().size.x and panel_rect.position.y >= 0 and panel_rect.end.y <= get_viewport().get_visible_rect().size.y, "Modal fits viewport")
	check(events[0] == 1 and player.velocity == Vector2.ZERO, "Death emitted once and player stopped")
	var dead_state := SaveManager.capture_state(farm)
	GameTime.advance_minute()
	GameTime.advance_day()
	GameTime._process(10.0)
	GameTime.set_process(true)
	await settle_physics()
	GameTime.set_process(false)
	PlayerVitals.simulate_minute(15.0)
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(dead_state, "", true), "All simulation state frozen after terminal minute")
	check(events[0] == 1, "No repeat death notifications")
	var old_position := player.global_position
	var old_selection := Inventory.selected_slot_index
	Input.action_press("move_right")
	await settle_physics()
	Input.action_release("move_right")
	await press_key(KEY_1)
	await press_key(KEY_E)
	await press_key(KEY_F)
	await press_key(KEY_T)
	check(player.global_position.is_equal_approx(old_position) and Inventory.selected_slot_index == old_selection, "Dead player cannot move, change hotbar or interact")
	check(not PlayerVitals.eat_selected_food() and not GameTime.test_time_enabled, "Cannot eat or enable test speed")
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(dead_state, "", true), "No state mutation from blocked input")
	check(not SaveManager.save_game(test_path), "Saving dead game rejected")
	if isolated:
		await press_key(KEY_F5)
	check(save_text(test_path) == primary_bytes and save_text(test_path + ".bak") == backup_bytes, "F5/rejected save leaves both files intact")
	check(not await SaveManager.load_game(test_path + ".missing"), "Missing save cannot revive player")
	check(SurvivalFailure.dead and overlay.visible and GameTime.death_time_enabled, "Failed load keeps death state")
	check("Ingen lagret" in overlay.status_label.text, "Failed load feedback displayed in death menu")

	if isolated:
		check(not overlay.load_button.disabled, "Load recovery button enabled")
		await click_button(overlay.load_button)
		await settle_physics()
	else:
		check(await SaveManager.load_game(test_path), "Load primary after death")
	farm = get_tree().current_scene as Node2D
	player = farm.get_node("Player")
	house = farm.get_node("House")
	overlay = get_overlay(farm)
	check(not SurvivalFailure.dead and not overlay.visible and not GameTime.death_time_enabled, "Recovery unlocks farm and hides overlay")
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(primary_state, "", true), "Primary recovery restores exact saved state")
	check(not GameTime.test_time_enabled, "Recovery does not accidentally fast-forward")
	Input.action_press("move_right")
	var alive_position := player.global_position
	await settle_physics()
	Input.action_release("move_right")
	check(not player.global_position.is_equal_approx(alive_position), "Movement works after recovery")

	# Heat-only death followed by backup recovery when primary is corrupt.
	fatal_conditions(45.0, 39.5, 80.0)
	GameTime.advance_minute()
	check(SurvivalFailure.dead and "overoppheting" in SurvivalFailure.cause.to_lower(), "Heat death recognized")
	var corrupt := FileAccess.open(test_path, FileAccess.WRITE)
	corrupt.store_string("not json")
	corrupt.close()
	if isolated:
		await press_key(KEY_F9)
		await settle_physics()
	else:
		check(await SaveManager.load_game(test_path), "Load backup after corrupt primary")
	farm = get_tree().current_scene as Node2D
	player = farm.get_node("Player")
	house = farm.get_node("House")
	overlay = get_overlay(farm)
	check(not SurvivalFailure.dead and JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(backup_state, "", true), "Backup recovery restores previous farm")

	# A live active sleep can be saved, death during sleep cancels it, and
	# loading that save restores the remaining session instead of waking early.
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter farmhouse")
	var bed := house.get_node("Interior/Bed") as BedStation
	player.global_position = bed.global_position + Vector2(30, 0)
	await settle_physics()
	Weather.current_weather = "Klart"
	Weather.current_temperature = 15.0
	Weather.target_temperature = 15.0
	HouseClimate.restore_state({"indoor_temperature": 15.0, "player_inside": true, "fuel_minutes": 200, "condition": 52.0, "insulation": 82.0})
	PlayerVitals.restore_state({"health": 90.0, "satiety": 90.0, "body_temperature": 37.0})
	Inventory.select_slot(5)
	check(FoodPreservation.start_selected(2) == 2, "Start drying before sleep")
	check(PlayerRest.start(PlayerRest.Mode.SLEEPING, 480), "Sleep session started")
	GameTime.advance_minute()
	var sleep_state := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path), "Save live active sleep")
	fatal_conditions(15.0, 37.0, 0.005)
	GameTime.advance_minute()
	check(SurvivalFailure.dead and SurvivalFailure.cause.to_lower() == "sult", "Death from starvation during sleep")
	check(not PlayerRest.is_resting() and not GameTime.rest_time_enabled and GameTime.death_time_enabled, "Death cancels sleep and freezes clock")
	var rest_panel = farm.get_node("UI/ScreenUI/HUD/RestPanel")
	check(not rest_panel.visible and overlay.visible, "Death menu replaces rest menu")
	check(await SaveManager.load_game(test_path), "Restore a live sleeping save after death")
	farm = get_tree().current_scene as Node2D
	player = farm.get_node("Player")
	house = farm.get_node("House")
	overlay = get_overlay(farm)
	rest_panel = farm.get_node("UI/ScreenUI/HUD/RestPanel")
	check(not SurvivalFailure.dead and PlayerRest.is_resting() and GameTime.rest_time_enabled and rest_panel.visible and not overlay.visible, "Active sleep resumes correctly after recovery")
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(sleep_state, "", true), "Sleep recovery preserves exact player and world state")
	PlayerRest.cancel()
	rest_panel.close_panel()

	# New game is explicitly confirmed. Save files survive unmodified.
	var live_bytes := save_text(test_path)
	var surviving_backup := save_text(test_path + ".bak")
	# Change all relevant session state and kill by cold only.
	GameTime.days_per_season = 2
	GameTime.year = 2
	GameTime.day = 4
	GameTime.total_day = 12
	GameTime.hour = 22
	GameTime.minute = 30
	HouseClimate.restore_state({"indoor_temperature": -15.0, "player_inside": true, "fuel_minutes": 50, "condition": 20.0, "insulation": 95.0})
	fatal_conditions(-15.0, 34.0, 80.0)
	GameTime.advance_minute()
	check(SurvivalFailure.dead and SurvivalFailure.cause.to_lower() == "kulde", "Cold-only death recognized")
	await click_button(overlay.new_button)
	check(overlay.confirm_container.visible and SurvivalFailure.dead, "New farm requires confirmation")
	await click_button(overlay.cancel_button)
	check(not overlay.confirm_container.visible and SurvivalFailure.dead, "Cancel confirms no restart")
	await click_button(overlay.new_button)
	await click_button(overlay.confirm_button)
	await settle_physics()
	farm = get_tree().current_scene as Node2D
	overlay = get_overlay(farm)
	player = farm.get_node("Player")
	check(not SurvivalFailure.dead and not overlay.visible and not GameTime.death_time_enabled, "Confirmed new game recovers playable farm")
	check(GameTime.year == 1 and GameTime.day == 1 and GameTime.total_day == 1 and GameTime.hour == 8 and GameTime.minute == 0 and GameTime.days_per_season == 28, "New game resets date and season length")
	check(PlayerVitals.health == 100.0 and PlayerVitals.satiety == 100.0 and PlayerVitals.body_temperature == 37.0 and PlayerRest.energy == 100.0 and not PlayerRest.is_resting(), "New player starts healthy and rested")
	check(Inventory.get_amount("wood") == 20 and Inventory.get_amount("potato") == 5 and Inventory.get_amount("carrot") == 15 and Inventory.selected_slot_index == 0 and Inventory.get_amount("axe") == 1, "Starting inventory restored without duplication")
	check(FoodStorage.get_total() == 0 and FoodPreservation.contents == null and FoodPreservation.heated_minutes == 0, "New farm has no stored food")
	check(HouseClimate.fuel_minutes == 0 and not HouseClimate.player_inside and HouseClimate.house_condition == 75.0 and HouseClimate.insulation == 60.0, "House quality and fuel reset")
	check(farm.get_node("Tree").health == 3 and farm.get_node("FarmPlot").current_crop == null and farm.get_node("FarmPlot").soil_state == FarmPlot.SoilState.UNTILLED, "World starts with fresh trees and plots")
	check(farm.get_node("FarmPlot").last_weather_day == 1 and farm.get_node("FarmPlot").soil_moisture == 70.0, "Fresh plot not prematurely aged")
	check(player.global_position.is_equal_approx(Vector2(62, 57)) and Weather.weather_days_remaining > 0, "Spawn and new weather initialized")
	check(save_text(test_path) == live_bytes and save_text(test_path + ".bak") == surviving_backup, "New game does not delete or overwrite saved files")

	# Pre-death versions allowed playable zero health. Recover once without
	# touching other progress, while refusing zero health in the new schema.
	var legacy := primary_state.duplicate(true)
	legacy["version"] = 9
	legacy["vitals"]["health"] = 0.0
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	check(SaveManager.validate_state(legacy, template), "Legacy zero-health save is supported")
	var invalid := legacy.duplicate(true)
	invalid["version"] = 10
	check(not SaveManager.validate_state(invalid, template), "Version 10 rejects dead saves")
	template.free()
	write_json(test_path, legacy)
	check(await SaveManager.load_game(test_path), "Load legacy zero-health farm")
	farm = get_tree().current_scene as Node2D
	var migrated := SaveManager.capture_state(farm)
	check(PlayerVitals.health == SaveManager.LEGACY_ZERO_HEALTH_RECOVERY and not SurvivalFailure.dead, "Legacy player gets one-time recovery")
	check(JSON.stringify(migrated["food_storage"], "", true) == JSON.stringify(legacy["food_storage"], "", true) and JSON.stringify(migrated["plots"], "", true) == JSON.stringify(legacy["plots"], "", true), "Legacy recovery preserves farm and food")
	check(SaveManager.save_game(test_path) and SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path + ".bak")["version"] == 9, "Upgrade keeps legacy backup")
	finish()


func finish() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(test_path + suffix)
	print("DEATH TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
