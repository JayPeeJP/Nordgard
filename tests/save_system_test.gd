extends Node

# Tests always use an isolated temporary filename, never the player's save.
var test_path := "user://save_system_test_%s.json" % Time.get_ticks_usec()
var checks := 0
var failures := 0


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func run_tests() -> void:
	# The test runner remains outside current_scene when the farm reloads.
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await get_tree().process_frame

	# Optional two-process test. Use an isolated user-data directory when
	# running these modes, as documented in docs/save-system.md.
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0] == "--restart-write":
		await restart_write(farm)
		return
	elif args.size() == 1 and args[0] == "--restart-read":
		await restart_read()
		return

	var f5 := InputEventKey.new()
	f5.physical_keycode = KEY_F5
	f5.pressed = true
	var f9 := InputEventKey.new()
	f9.physical_keycode = KEY_F9
	f9.pressed = true
	check(f5.is_action_pressed("save_game"), "F5 mapped to save")
	check(f9.is_action_pressed("load_game"), "F9 mapped to load")

	check(not await SaveManager.load_game(test_path), "Missing save handled")
	check(get_tree().current_scene == farm, "Missing save does not replace current scene")

	GameTime.day = 12
	GameTime.total_day = 12
	GameTime.hour = 18
	GameTime.minute = 27
	Weather.current_weather = "Regn"
	Weather.current_temperature = 12.5
	Weather.target_temperature = 15.25
	Weather.weather_days_remaining = 3

	var player := farm.get_node("Player") as CharacterBody2D
	player.global_position = Vector2(150.5, 100.25)
	var plot := farm.get_node("FarmPlot") as FarmPlot
	var second := farm.get_node("FarmPlot2") as FarmPlot
	var third := farm.get_node("FarmPlot3") as FarmPlot
	for child in farm.get_children():
		if child is FarmPlot:
			child.last_weather_day = GameTime.total_day
	Inventory.select_slot(1)
	plot.interact()
	second.interact()
	third.interact()
	Inventory.select_slot(4)
	plot.interact()
	second.interact()
	Inventory.select_slot(5)
	third.interact()
	if plot.current_crop == null or second.current_crop == null or third.current_crop == null:
		check(false, "Crop setup")
		finish()
		return
	var potato: Crop = plot.current_crop
	potato.planted_day = 8
	potato.last_processed_day = 12
	potato.state = Crop.State.YOUNG
	potato.crop_health = 65.0
	potato.dry_stress_days = 2
	potato.wet_stress_days = 0
	plot.soil_moisture = 24.5
	potato.update_visual()
	second.current_crop.state = Crop.State.DEAD
	second.current_crop.crop_health = 0.0
	second.soil_moisture = 95.0
	third.current_crop.planted_day = 6
	third.current_crop.state = Crop.State.READY
	third.current_crop.harvest()
	check(third.current_crop == null, "Harvested plot empty before save")

	# Chop one tree completely, damage a second one and collect default drop.
	Inventory.select_slot(0)
	var tree := farm.get_node("Tree") as FarmTree
	tree.take_hit()
	tree.take_hit()
	tree.take_hit()
	var tree2 := farm.get_node("Tree2") as FarmTree
	tree2.take_hit()
	var preplaced := farm.get_node("WorldItem") as WorldItem
	preplaced.interact()
	var drop := load(SaveManager.WORLD_ITEM_PATH).instantiate() as WorldItem
	drop.setup(ItemDatabase.get_item("carrot"), 17)
	farm.add_child(drop)
	drop.global_position = Vector2(290, 220)
	Inventory.remove_item("hoe", 1)
	Inventory.select_slot(5)
	# Save while queue_free is still pending: picked-up items and cut trees
	# must not reappear when reloading.
	PlayerVitals.restore_state({"health": 82.5, "satiety": 42.0, "body_temperature": 35.25})
	var expected := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path), "Save to disk")
	check(FileAccess.file_exists(test_path), "Save file exists")
	check(not FileAccess.file_exists(test_path + ".tmp"), "Temporary file cleaned")

	# Change state substantially before loading.
	player.global_position = Vector2(500, 500)
	GameTime.hour = 3
	Weather.current_weather = "Klart"
	PlayerVitals.restore_state(PlayerVitals.default_state())
	Inventory.add_item("hoe", 1)
	Inventory.select_slot(0)
	plot.soil_moisture = 100
	potato.crop_health = 1.0
	second.current_crop.clear_crop()
	tree2.take_hit()
	drop.amount = 3
	await get_tree().process_frame

	check(await SaveManager.load_game(test_path), "Load succeeds")
	farm = get_tree().current_scene as Node2D
	player = farm.get_node("Player")
	plot = farm.get_node("FarmPlot")
	second = farm.get_node("FarmPlot2")
	third = farm.get_node("FarmPlot3")
	check(player.global_position.is_equal_approx(Vector2(150.5, 100.25)), "Player position restored")
	check(GameTime.day == 12 and GameTime.total_day == 12 and GameTime.hour == 18 and GameTime.minute == 27, "Calendar and time restored exactly")
	check(not GameTime.is_processing(), "Previous clock processing state preserved")
	check(PlayerVitals.health == 82.5 and PlayerVitals.satiety == 42.0 and PlayerVitals.body_temperature == 35.25, "Vitals restored exactly without an extra minute")
	check(Weather.current_weather == "Regn" and is_equal_approx(Weather.current_temperature, 12.5) and is_equal_approx(Weather.target_temperature, 15.25) and Weather.weather_days_remaining == 3, "Weather period restored exactly")
	check(Inventory.selected_slot_index == 5 and ToolManager.get_selected_tool() == ToolManager.Tool.NONE, "Selection and tool restored")
	check(Inventory.slots[1] == null and Inventory.slots[5].item.item_id == "carrot", "Empty slot and occupied slot restored")
	check(Inventory.get_amount("carrot") == 18, "No seed consumed during restoration")
	check(plot.soil_state == FarmPlot.SoilState.TILLED and is_equal_approx(plot.soil_moisture, 24.5), "Soil state and moisture restored")
	check(plot.current_crop != null and plot.current_crop.harvest_item_id == "potato", "Correct crop restored")
	if plot.current_crop == null or second.current_crop == null:
		check(false, "Crops missing after load")
		finish()
		return
	potato = plot.current_crop
	check(potato.state == Crop.State.YOUNG and potato.get_crop_age() == 4 and potato.planted_day == 8, "Growth stage and age restored")
	check(potato.crop_health == 65.0 and potato.dry_stress_days == 2 and potato.wet_stress_days == 0, "Crop health and stress restored")
	check(second.current_crop.state == Crop.State.DEAD, "Dead crop restored")
	check(third.current_crop == null and third.soil_state == FarmPlot.SoilState.UNTILLED, "Harvested plot remains empty and unprepared")
	check(farm.get_node_or_null("Tree") == null, "Chopped tree remains gone")
	check(farm.get_node("Tree2").health == 2, "Partially chopped tree restored")
	var ground_items: Array[WorldItem] = []
	for child in farm.get_children():
		if child is WorldItem:
			ground_items.append(child)
	check(ground_items.size() == 1, "Collected default drop not duplicated")
	if ground_items.size() == 1:
		check(ground_items[0].item_data.item_id == "carrot" and ground_items[0].amount == 17 and ground_items[0].global_position.is_equal_approx(Vector2(290, 220)), "Exact ground item restored")
	var hud = farm.get_node("UI/ScreenUI/HUD")
	var hotbar = farm.get_node("UI/ScreenUI/HotbarArea/BottomContainer/CenterContainer/InventoryUi")
	check(hotbar.slot_uis[5].selection_border.visible and hotbar.slot_uis[5].tooltip_text.begins_with("Gulrot") and hud.save_status_label.text == "Spillet er lastet.", "Hotbar and HUD reflect restored state")
	check(hud.health_bar.value == 82.5 and hud.satiety_bar.value == 42.0, "HUD reflects saved vitals")
	var restored := SaveManager.capture_state(farm)
	check(JSON.stringify(expected, "", true) == JSON.stringify(restored, "", true), "Complete saved state round-trips")
	GameTime.advance_day()
	check(GameTime.total_day == 13 and potato.last_processed_day == 13 and plot.last_weather_day == 13, "Normal daily simulation resumes")
	check(is_equal_approx(plot.soil_moisture, 44.5), "Next day's weather applied exactly once")

	# Save again twice to ensure existing backup can be replaced.
	check(SaveManager.save_game(test_path), "Second save creates backup")
	check(FileAccess.file_exists(test_path + ".bak"), "Backup exists")
	GameTime.hour = 7
	check(SaveManager.save_game(test_path), "Third save replaces backup")
	check(FileAccess.file_exists(test_path + ".bak"), "Backup survives replacement")
	var backup_data := SaveManager._read_data(test_path + ".bak")
	check(int(backup_data["time"]["hour"]) == 18, "Backup contains previous successful save")
	var corrupt := FileAccess.open(test_path, FileAccess.WRITE)
	corrupt.store_string("{invalid")
	corrupt.close()
	check(await SaveManager.load_game(test_path), "Corrupt primary recovers backup")
	check(GameTime.hour == 18 and GameTime.total_day == 13, "Backup restores previous game")
	farm = get_tree().current_scene as Node2D
	check(SaveManager.save_game(test_path), "Save after backup recovery succeeds")
	check(not SaveManager._read_data(test_path + ".bak").is_empty(), "A corrupt primary does not replace the valid backup")
	corrupt = FileAccess.open(test_path, FileAccess.WRITE)
	corrupt.store_string("{invalid")
	corrupt.close()
	DirAccess.remove_absolute(test_path + ".bak")
	check(not await SaveManager.load_game(test_path), "Corrupt save without backup safely rejected")
	check(get_tree().current_scene == farm and GameTime.total_day == 13, "Failed load leaves game unchanged")
	var invalid_vitals := SaveManager.capture_state(farm)
	invalid_vitals["vitals"]["health"] = 101.0
	write_json(invalid_vitals)
	check(not await SaveManager.load_game(test_path), "Out-of-range vitals rejected")
	check(get_tree().current_scene == farm and PlayerVitals.health == 82.5, "Invalid vitals do not mutate current game")

	# A version 1 save has no survival stats, but retains the actual farm.
	var legacy := SaveManager.capture_state(farm)
	legacy["version"] = 1
	legacy.erase("vitals")
	legacy.erase("house")
	write_json(legacy)
	check(await SaveManager.load_game(test_path), "Previous version 1 save still loads")
	farm = get_tree().current_scene as Node2D
	check(PlayerVitals.capture_state() == PlayerVitals.default_state(), "Legacy save starts with full vitals")
	check(GameTime.total_day == 13 and Inventory.get_amount("carrot") == 18 and farm.get_node("FarmPlot").current_crop != null, "Legacy farm progress preserved")
	check(SaveManager.save_game(test_path), "Saving legacy game upgrades format")
	check(SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path)["vitals"] is Dictionary and SaveManager._read_data(test_path)["house"] is Dictionary, "Upgraded save contains vitals and house")
	check(SaveManager._read_data(test_path + ".bak")["version"] == 1, "Legacy file retained as backup")
	check(HouseClimate.fuel_minutes == 0, "Version 1 starts with an empty stove")
	check(HouseClimate.house_condition == HouseClimate.START_CONDITION and HouseClimate.insulation == HouseClimate.START_INSULATION, "Version 1 receives starting house quality")
	corrupt = FileAccess.open(test_path, FileAccess.WRITE)
	corrupt.store_string("{invalid")
	corrupt.close()
	PlayerVitals.restore_state({"health": 50.0, "satiety": 20.0, "body_temperature": 34.0})
	check(await SaveManager.load_game(test_path), "Legacy backup can still be recovered")
	farm = get_tree().current_scene as Node2D
	check(PlayerVitals.capture_state() == PlayerVitals.default_state() and GameTime.total_day == 13, "Legacy backup restores default vitals and calendar")
	DirAccess.remove_absolute(test_path + ".bak")

	var invalid := SaveManager.capture_state(farm)
	invalid["inventory"]["slots"][0] = {"item_id": "invalid_item", "amount": 1}
	write_json(invalid)
	check(not await SaveManager.load_game(test_path), "Unknown item rejected")
	check(get_tree().current_scene == farm, "Invalid item does not replace farm")
	invalid = SaveManager.capture_state(farm)
	invalid["version"] = 99
	write_json(invalid)
	check(not await SaveManager.load_game(test_path), "Unsupported save version rejected")
	check(get_tree().current_scene == farm, "Unsupported version leaves game intact")
	check(not SaveManager.save_game(test_path), "Unsupported save version is not overwritten")
	check(SaveManager._read_data(test_path)["version"] == 99, "Unsupported version file preserved")
	finish()


func restart_write(farm: Node2D) -> void:
	# This explicitly exercises the same keyboard action as a player.
	# Never overwrite a pre-existing save, even if isolation was forgotten.
	if FileAccess.file_exists(SaveManager.SAVE_PATH) or FileAccess.file_exists(SaveManager.SAVE_PATH + ".bak"):
		check(false, "Restart writer requires an empty, isolated user-data directory")
		finish()
		return
	HouseEquipment.install(HouseEquipment.CELLAR)
	PlayerVitals.restore_state({"health": 70.0, "satiety": 30.0, "body_temperature": 36.0})
	var house := farm.get_node("House") as FarmHouse
	var player := farm.get_node("Player") as CharacterBody2D
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter house before restart save")
	player.global_position = house.inside_spawn.global_position + Vector2(-30, -15)
	HouseClimate.restore_state({"indoor_temperature": 9.5, "player_inside": true, "fuel_minutes": 337, "condition": 42.5, "insulation": 81.5})
	GameTime.day = 15
	GameTime.total_day = 15
	GameTime.hour = 13
	Weather.current_weather = "Regn"
	for plot in farm.get_children():
		if plot is FarmPlot:
			plot.last_weather_day = GameTime.total_day
	Inventory.select_slot(1)
	farm.get_node("FarmPlot").interact()
	Inventory.select_slot(5)
	farm.get_node("FarmPlot").interact()
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F5
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	check(FileAccess.file_exists(SaveManager.SAVE_PATH), "F5 writes save to disk")
	finish()


func restart_read() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F9
	event.pressed = true
	Input.parse_input_event(event)
	# Scene change is asynchronous; wait for the new farm and its HUD.
	for i in range(10):
		await get_tree().process_frame
	var farm := get_tree().current_scene
	var plot := farm.get_node("FarmPlot") as FarmPlot
	var house := farm.get_node("House") as FarmHouse
	check(farm.get_node("Player").global_position.is_equal_approx(house.inside_spawn.global_position + Vector2(-30, -15)), "F9 restores player inside in a fresh process")
	check(HouseEquipment.has_equipment(HouseEquipment.CELLAR) and not HouseEquipment.has_equipment(HouseEquipment.RACK), "Ownership persists across process restart")
	check(HouseClimate.player_inside and HouseClimate.indoor_temperature == 9.5 and house.interior.visible, "House state persists across process restart")
	check(HouseClimate.fuel_minutes == 337 and house.get_node("Interior/Stove/FireGlow").visible, "Burning stove state persists across process restart")
	check(HouseClimate.house_condition == 42.5 and HouseClimate.insulation == 81.5, "House quality persists across process restart")
	check(GameTime.total_day == 15 and GameTime.hour == 13, "Calendar persists across process restart")
	check(Weather.current_weather == "Regn", "Weather persists across process restart")
	check(PlayerVitals.health == 70.0 and PlayerVitals.satiety == 30.0 and PlayerVitals.body_temperature == 36.0, "Vitals persist across process restart")
	check(Inventory.get_amount("carrot") == 14 and Inventory.selected_slot_index == 5, "Inventory persists across process restart")
	check(plot.current_crop != null and plot.current_crop.harvest_item_id == "carrot", "Crop persists across process restart")
	finish()


func write_json(data: Dictionary) -> void:
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func finish() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	print("SAVE TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)
