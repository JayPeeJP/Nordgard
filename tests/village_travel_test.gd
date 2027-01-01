extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var player: CharacterBody2D
var house: FarmHouse
var plot: FarmPlot
var woodlot: Woodlot
var hud: Control
var test_path := "user://village_test_%s.json" % Time.get_ticks_usec()
var isolated := OS.get_environment("NORDGARD_VILLAGE_TEST_ISOLATED") == "1"


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func refresh_nodes() -> void:
	world = get_tree().current_scene as FarmWorld
	player = world.player
	house = world.get_node("House")
	plot = world.get_node("FarmPlot")
	woodlot = world.get_node("Woodlot")
	hud = world.hud


func settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func press_key(key: int) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame


func action_at(gate: Node2D) -> void:
	player.global_position = gate.global_position + Vector2(0, 31)
	await settle()
	await press_key(KEY_E)
	await settle()


func state_without_location() -> Dictionary:
	var snapshot := SaveManager.capture_state(world)
	snapshot.erase("location")
	snapshot.erase("player_position")
	return snapshot


func same_snapshot(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a, "", true) == JSON.stringify(b, "", true)


func write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func camera_sees_map(map_id: String) -> bool:
	var origin := FarmWorld.map_origin(map_id)
	# The camera maps the current map's origin to the viewport origin.
	return (get_viewport().get_canvas_transform() * origin).is_equal_approx(Vector2.ZERO) and world.map_camera.is_current()


func run_tests() -> void:
	# This feature test starts with previously purchased installations.
	HouseEquipment.restore_state({HouseEquipment.CELLAR: true, HouseEquipment.RACK: true})
	if isolated:
		if SaveManager.has_recovery_file():
			push_error("Isolated village test requires an empty user data folder.")
			get_tree().quit(1)
			return
		test_path = SaveManager.SAVE_PATH
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh_nodes()
	await settle()
	check(world.location == FarmWorld.FARM and camera_sees_map(FarmWorld.FARM), "Initial map and camera are the farm")
	check(world.get_node("Village") is Node2D and world.get_node("Village/TradingHouse") is StaticBody2D and world.get_node("Village/Smithy") is StaticBody2D and world.get_node("Village/AssemblyHouse") is StaticBody2D, "Separate village scene has the planned buildings")
	check(hud.location_label.text == "Sted: Ute" and world.get_node("VillageGate").collision_layer == 4, "Farm HUD and unobstructive sign")
	check(not world.try_travel(world.get_node("VillageGate")), "Cannot travel remotely")
	check(not world.try_travel(world.get_node("Village/FarmGate")), "Cannot use the other map's gate from the farm")

	# Prepare a living farm whose mutable state must keep simulating.
	Weather.current_weather = "Klart"
	Weather.current_temperature = 15.0
	Weather.target_temperature = 15.0
	Weather.weather_days_remaining = 3
	Inventory.select_slot(0)
	var tree := world.get_node("Tree") as FarmTree
	for _i in range(3):
		tree.take_hit()
	player.global_position = woodlot.global_position + Vector2(0, 33)
	woodlot.interact()
	check(woodlot.get_remaining() == 6 and tree.is_queued_for_deletion(), "Wood gathering and chopped tree before travel")
	var plot_id := plot.get_instance_id()
	var player_id := player.get_instance_id()
	Inventory.select_slot(1)
	plot.interact()
	Inventory.select_slot(4)
	plot.interact()
	check(plot.current_crop != null, "Crop planted before travel")
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter house for preparation")
	check(not world.try_travel(world.get_node("VillageGate")), "Travel cannot bypass the house door")
	player.global_position = house.to_global(Vector2(62, -7))
	# Wood may occupy multiple slots; choose the first one.
	for i in range(Inventory.slots.size()):
		if Inventory.slots[i] != null and Inventory.slots[i].item.item_id == "wood":
			Inventory.select_slot(i)
			break
	house.get_node("Interior/Stove").interact()
	check(HouseClimate.fuel_minutes == HouseClimate.MINUTES_PER_WOOD, "Stove lit")
	Inventory.select_slot(5)
	check(FoodStorage.deposit_selected(3) == 3 and FoodPreservation.start_selected(2) == 2, "Food stored and drying started")
	player.global_position = house.inside_spawn.global_position
	check(house.toggle_door(), "Return outdoors")
	GameTime.hour = 23
	GameTime.minute = 58
	var crop := plot.current_crop
	var crop_age := crop.get_crop_age()
	var cellar_freshness := int(FoodStorage.stored["carrot"].food_batches[0]["freshness"])
	var carried_freshness := int(Inventory.slots[5].food_batches[0]["freshness"])
	var before_fuel := HouseClimate.fuel_minutes
	var before_health := PlayerVitals.health
	var before_energy := PlayerRest.energy
	var before_satiety := PlayerVitals.satiety
	var before := state_without_location()
	var farm_snapshot := SaveManager.capture_state(world)

	# Real E key executes the gate. World tree and all farm objects remain
	# present, no scene change or duplicated avatar/inventory.
	await action_at(world.get_node("VillageGate"))
	check(world == get_tree().current_scene and world.location == FarmWorld.VILLAGE, "Actual E enters village without replacing the farm root")
	check(player_id == player.get_instance_id() and plot_id == plot.get_instance_id() and crop == plot.current_crop, "Exactly the same player and crop instances")
	check(player.global_position.is_equal_approx(FarmWorld.VILLAGE_ORIGIN + world.get_node("Village/Arrival").position) and camera_sees_map(FarmWorld.VILLAGE), "Village camera and safe arrival marker")
	check(hud.location_label.text == "Sted: Bygda" and not HouseClimate.player_inside, "Village HUD and outdoor survival")
	check(same_snapshot(before, state_without_location()), "Travel consumes no resources or extra game minutes")
	check(not world.has_node("Tree") and woodlot.get_remaining() == 6, "Chopped tree and quota stay unchanged")
	check(not world.try_travel(world.get_node("Village/FarmGate")), "Arrival does not bounce back immediately")
	check(not world.try_travel(world.get_node("VillageGate")), "Farm gate cannot remotely activate from the village")

	# Town buildings have collision, and the player cannot walk off the map.
	var trading := world.get_node("Village/TradingHouse") as StaticBody2D
	player.global_position = trading.global_position + Vector2(0, 95)
	var collision := player.move_and_collide(Vector2(0, -100))
	check(collision != null and collision.get_collider() == trading, "Village timber building physically blocks movement")
	player.global_position = FarmWorld.VILLAGE_ORIGIN + Vector2(1500, 900)
	world.constrain_player()
	check(FarmWorld.valid_local_position(world.local_player_position()), "Village map boundary prevents leaving by walking")
	player.global_position = FarmWorld.VILLAGE_ORIGIN + Vector2(FarmWorld.MAP_BOUNDS.end.x - 2, 490)
	Input.action_press("move_right")
	await settle()
	Input.action_release("move_right")
	check(FarmWorld.valid_local_position(world.local_player_position()) and player.velocity.x == 0, "Actual movement stops at village boundary")
	player.global_position = FarmWorld.VILLAGE_ORIGIN + Vector2(465.5, 448.25)

	# Actually cross midnight using regular game minutes while in the village.
	for _i in range(3):
		GameTime.advance_minute()
	check(GameTime.day == 2 and GameTime.hour == 0 and GameTime.minute == 1, "Clock crosses midnight in village")
	check(plot.current_crop == crop and crop.get_crop_age() == crop_age + 1 and plot.last_weather_day == 2, "Farm crop grows once while away")
	check(HouseClimate.fuel_minutes == before_fuel - 3 and FoodPreservation.heated_minutes == 3, "Stove burns and rack dries while away")
	check(int(FoodStorage.stored["carrot"].food_batches[0]["freshness"]) == cellar_freshness - 3 and int(Inventory.slots[5].food_batches[0]["freshness"]) == carried_freshness - 12, "Cellar and carried food continue aging")
	check(PlayerRest.energy < before_energy and PlayerVitals.satiety < before_satiety and PlayerVitals.health == before_health, "Normal survival simulation continues")
	check(woodlot.get_remaining() == woodlot.get_daily_limit(), "Wood quota renews on next day while away")

	var village_snapshot := SaveManager.capture_state(world)
	check(village_snapshot["version"] == SaveManager.SAVE_VERSION and village_snapshot["location"] == FarmWorld.VILLAGE and village_snapshot["player_position"] == [465.5, 448.25], "Village saves map ID and local coordinates")
	if isolated:
		await press_key(KEY_F5)
		check(FileAccess.file_exists(test_path), "Real F5 in village saves")
	else:
		check(SaveManager.save_game(test_path), "Save in village")
	check(SaveManager._read_data(test_path) == JSON.parse_string(JSON.stringify(village_snapshot)), "Saved snapshot contains farm and village state")
	await action_at(world.get_node("Village/FarmGate"))
	check(world.location == FarmWorld.FARM and camera_sees_map(FarmWorld.FARM), "Actual E returns to farm")
	check(player.global_position.is_equal_approx(world.get_node("FarmArrival").position) and hud.location_label.text == "Sted: Ute", "Farm return is safe and HUD follows")
	check(plot.get_instance_id() == plot_id and crop.get_crop_age() == crop_age + 1 and not world.has_node("Tree"), "Returning does not recreate farm objects")
	check(not world.try_travel(world.get_node("VillageGate")), "Farm arrival cannot instantly travel again")
	if isolated:
		await press_key(KEY_F9)
		await settle()
	else:
		check(await SaveManager.load_game(test_path), "Load village save from farm")
	refresh_nodes()
	check(world.location == FarmWorld.VILLAGE and camera_sees_map(FarmWorld.VILLAGE), "F9 restores village map")
	check(world.local_player_position().is_equal_approx(Vector2(465.5, 448.25)), "F9 restores exact village-local position")
	check(same_snapshot(village_snapshot, SaveManager.capture_state(world)), "Full village save reloaded exactly")

	# A malformed map or location cannot replace a live game.
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	var bad := village_snapshot.duplicate(true)
	bad.erase("location")
	check(not SaveManager.validate_state(bad, template), "Missing location is invalid")
	bad["location"] = "unknown"
	check(not SaveManager.validate_state(bad, template), "Unknown location rejected")
	bad["location"] = FarmWorld.VILLAGE
	bad["player_position"] = [4096, 0]
	check(not SaveManager.validate_state(bad, template), "Non-local village position rejected")
	bad["player_position"] = [465.5, 448.25]
	bad["house"]["player_inside"] = true
	check(not SaveManager.validate_state(bad, template), "Village save cannot claim farmhouse shelter")
	bad = village_snapshot.duplicate(true)
	bad["rest"] = {"energy": 80.0, "mode": 2, "duration_minutes": 480, "remaining_minutes": 400}
	check(not SaveManager.validate_state(bad, template), "Village save cannot claim active farmhouse sleep")
	var legacy := farm_snapshot.duplicate(true)
	legacy["version"] = 11
	legacy.erase("location")
	check(SaveManager.validate_state(legacy, template), "Version 11 farm saves remain supported")
	template.free()

	# Death and F5/F9 keep working at the village, not just on the farm.
	PlayerVitals.restore_state({"health": 0.005, "satiety": 0.0, "body_temperature": 37.0})
	GameTime.advance_minute()
	check(SurvivalFailure.dead and world.location == FarmWorld.VILLAGE and hud.get_node("DeathScreen").visible and GameTime.death_time_enabled, "Village death freezes the shared world and shows death menu")
	var dead_time := GameTime.minute
	player.global_position = world.get_node("Village/FarmGate").global_position + Vector2(0, 31)
	check(not world.try_travel(world.get_node("Village/FarmGate")), "Dead player cannot leave the village")
	GameTime.advance_minute()
	check(GameTime.minute == dead_time and not SaveManager.save_game(test_path), "Dead village save cannot overwrite live game")
	check(await SaveManager.load_game(test_path), "Recover live village save")
	refresh_nodes()
	check(not SurvivalFailure.dead and world.location == FarmWorld.VILLAGE and same_snapshot(village_snapshot, SaveManager.capture_state(world)), "Recovery restores village exactly")

	# Migrate an old woodlot save and an old off-map farm position.
	write_json(test_path, legacy)
	check(await SaveManager.load_game(test_path), "Version 11 farm migrates")
	refresh_nodes()
	check(world.location == FarmWorld.FARM and world.local_player_position().is_equal_approx(Vector2(farm_snapshot["player_position"][0], farm_snapshot["player_position"][1])) and woodlot.get_remaining() == 6, "Legacy farm position and quota preserved")
	legacy["player_position"] = [9000, 9000]
	write_json(test_path, legacy)
	check(await SaveManager.load_game(test_path), "Legacy out-of-bounds save is recoverable")
	refresh_nodes()
	check(world.location == FarmWorld.FARM and player.global_position.is_equal_approx(Vector2(62, 57)), "Legacy off-map spawn relocated safely")
	await action_at(world.get_node("VillageGate"))
	check(world.location == FarmWorld.VILLAGE, "Travel after legacy migration")
	check(await SaveManager.start_new_game(), "New game resets whole world from village")
	refresh_nodes()
	check(world.location == FarmWorld.FARM and camera_sees_map(FarmWorld.FARM) and player.global_position.is_equal_approx(Vector2(62, 57)) and world.has_node("Tree"), "Fresh farm and view restored")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path + suffix))
	print("VILLAGE TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
