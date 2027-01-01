extends Node

var checks := 0
var failures := 0
var test_path := "user://food_preservation_test_%s.json" % Time.get_ticks_usec()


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
	# This feature test starts with previously purchased installations.
	HouseEquipment.restore_state({HouseEquipment.CELLAR: true, HouseEquipment.RACK: true})
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle_physics()
	var house := farm.get_node("House") as FarmHouse
	var player := farm.get_node("Player") as CharacterBody2D
	var station := house.get_node("Interior/PreservationRack") as PreservationStation
	var stove := house.get_node("Interior/Stove") as StaticBody2D
	var panel = farm.get_node("UI/ScreenUI/HUD/PreservationPanel")
	var potato := ItemDatabase.get_item("potato")
	var carrot := ItemDatabase.get_item("carrot")
	var dried := ItemDatabase.get_item("dried_potato")
	var dried_carrot := ItemDatabase.get_item("dried_carrot")
	check(dried.preserved and dried_carrot.preserved and dried.is_edible() and dried_carrot.is_edible(), "Two new edible preserved items")
	check(dried.shelf_life_days == 60 and dried_carrot.shelf_life_days == 45, "Distinct longer shelf lives")
	check(dried.satiety_restore < potato.satiety_restore and dried_carrot.satiety_restore < carrot.satiety_restore, "Drying trades nutrition for shelf life")
	check(CropManager.get_crop_data_by_item_id(dried.item_id).is_empty(), "Dried food is not seed")
	check(not station.can_use() and not panel.visible, "Cannot open rack outdoors")
	station.interact()
	check(not panel.visible, "Outside interaction ignored")
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter house")
	player.global_position = station.global_position + Vector2(0, 33)
	await settle_physics()
	await press_key(KEY_E)
	check(panel.visible and station.can_use(), "E opens actual drying rack")
	check(panel.get_global_rect().position.x >= 0 and panel.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x and panel.get_global_rect().position.y >= 0 and panel.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y, "Drying panel fits viewport")
	await press_key(KEY_5)
	check(panel.start_one.disabled and FoodPreservation.start_selected(1) == 0 and Inventory.get_amount("potato") == 5, "Unlit stove prevents start without losing food")
	await press_key(KEY_E)
	check(not panel.visible, "E closes panel")
	player.global_position = stove.global_position + Vector2(0, 30)
	await settle_physics()
	await press_key(KEY_7)
	var before_wood := Inventory.get_amount("wood")
	await press_key(KEY_E)
	check(HouseClimate.is_burning() and Inventory.get_amount("wood") == before_wood - 1, "E at stove lights it, not rack")
	player.global_position = station.global_position + Vector2(0, 33)
	await settle_physics()
	await press_key(KEY_E)
	check(panel.visible, "Rack opens after lighting")
	check(panel.start_one.disabled, "Wood is not a drying recipe")
	var half := floori(float(potato.full_freshness()) / 2)
	Inventory.slots[4] = InventorySlot.new(potato, 5, [{"amount": 2, "freshness": half}, {"amount": 3, "freshness": potato.full_freshness()}])
	await press_key(KEY_5)
	check(not panel.start_batch.disabled and "Tørket potet" in panel.selection_label.text, "Selecting raw food enables recipe")
	await click_button(panel.start_batch)
	check(FoodPreservation.contents != null and Inventory.get_amount("potato") == 0, "Actual click moves selected batch to rack")
	if FoodPreservation.contents == null:
		finish()
		return
	check(FoodPreservation.contents.amount == 5 and FoodPreservation.contents.food_batches.size() == 2, "Mixed raw ages retained")
	check(FoodPreservation.contents.food_batches[0]["freshness"] == half, "No age reset at start")
	check(FoodPreservation.heated_minutes == 0 and not FoodPreservation.is_ready() and panel.collect_button.text == "Ta tilbake rå mat", "Can take raw food back")
	check(station.food_visual.visible and not station.ready_visual.visible, "Rack visibly has raw food")
	await press_key(KEY_6)
	check(panel.start_one.disabled and FoodPreservation.start_selected(1) == 0 and Inventory.get_amount("carrot") == 15, "Occupied rack rejects second recipe")
	HouseClimate.restore_state({"indoor_temperature": 12.0, "player_inside": true, "fuel_minutes": 1, "condition": 75.0, "insulation": 60.0})
	GameTime.advance_minute()
	check(FoodPreservation.heated_minutes == 1 and not HouseClimate.is_burning(), "Last fuel minute counts before extinguishing")
	check("På pause" in panel.rack_label.text, "Panel shows paused drying")
	for i in range(5):
		GameTime.advance_minute()
	check(FoodPreservation.heated_minutes == 1, "No progress without heat")
	check(FoodPreservation.contents.food_batches[0]["freshness"] == half - 6 * ItemData.CARRIED_DECAY, "Raw food still ages while paused")
	await press_key(KEY_E)
	await press_key(KEY_E)
	player.global_position = house.inside_spawn.global_position
	await get_tree().process_frame
	check(not panel.visible, "Walking away closes panel")
	Inventory.select_slot(5)
	check(FoodStorage.deposit_selected(2) == 2, "Existing cold storage works while drying")
	var paused := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path), "Save paused rack")
	GameTime.advance_minute()
	check(await SaveManager.load_game(test_path), "Load paused rack")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	station = house.get_node("Interior/PreservationRack")
	panel = farm.get_node("UI/ScreenUI/HUD/PreservationPanel")
	player = farm.get_node("Player")
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(paused, "", true), "Paused save round-trips without ageing or progress")
	check(not panel.visible and station.food_visual.visible, "Restored rack visible, menu closed")
	HouseClimate.restore_state({"indoor_temperature": 12.0, "player_inside": true, "fuel_minutes": 119, "condition": 75.0, "insulation": 60.0})
	for i in range(118):
		GameTime.advance_minute()
	check(FoodPreservation.heated_minutes == 119 and not FoodPreservation.is_ready(), "Not ready one heated minute early")
	GameTime.advance_minute()
	check(FoodPreservation.heated_minutes == 120 and FoodPreservation.is_ready() and not HouseClimate.is_burning(), "Exactly 120 heated minutes finishes even when fuel runs out")
	check(FoodPreservation.contents.item.item_id == "dried_potato" and FoodPreservation.contents.amount == 5, "One raw item converts to one dried item")
	var older := floori(float(half - 125 * ItemData.CARRIED_DECAY) * dried.full_freshness() / potato.full_freshness())
	var fresher := floori(float(potato.full_freshness() - 125 * ItemData.CARRIED_DECAY) * dried.full_freshness() / potato.full_freshness())
	check(FoodPreservation.contents.food_batches[0]["freshness"] == older and FoodPreservation.contents.food_batches[1]["freshness"] == fresher, "Exact fractional freshness conversion, no old food refresh")
	check(station.ready_visual.visible and HouseClimate.last_minute_was_burning, "Rack ready visual after final burning minute")
	GameTime.advance_minute()
	older -= ItemData.CARRIED_DECAY
	check(FoodPreservation.contents.food_batches[0]["freshness"] == older, "Ready food ages on rack")
	var ready_state := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path) and await SaveManager.load_game(test_path), "Save and load finished rack")
	farm = get_tree().current_scene as Node2D
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(ready_state, "", true), "Ready output and lot ages round-trip")

	# Partial collection never overwrites a full hotbar or resets freshness.
	# Verify the actual ready-menu controls, not only the domain method.
	house = farm.get_node("House")
	station = house.get_node("Interior/PreservationRack")
	panel = farm.get_node("UI/ScreenUI/HUD/PreservationPanel")
	player = farm.get_node("Player")
	player.global_position = station.global_position + Vector2(0, 33)
	await settle_physics()
	await press_key(KEY_E)
	check(panel.visible and panel.collect_button.text == "Hent tørket mat", "Ready menu presents collection")
	var wood := ItemDatabase.get_item("wood")
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(wood, wood.max_stack)
	Inventory.slots[4] = InventorySlot.new(dried, 19)
	Inventory.select_slot(4)
	await click_button(panel.collect_button)
	check(FoodPreservation.contents.amount == 4, "Actual partial pickup leaves rest on rack")
	check(Inventory.slots[4].food_batches[0]["freshness"] == older and Inventory.get_amount(dried.item_id) == 20, "Partial pickup retains exact oldest age")
	check(panel.collect_button.disabled and FoodPreservation.collect() == 0 and FoodPreservation.contents.amount == 4, "Full hotbar leaves output safe")
	Inventory.slots[9] = null
	Inventory.inventory_changed.emit()
	await click_button(panel.collect_button)
	check(FoodPreservation.contents == null and FoodPreservation.heated_minutes == 0, "Collect remainder resets empty rack")
	await press_key(KEY_E)
	check(Inventory.get_amount(dried.item_id) == 24, "No food duplicated or lost in collection")
	var hotbar = farm.get_node("UI/ScreenUI/HotbarArea/BottomContainer/CenterContainer/InventoryUi")
	check(hotbar.slot_uis[4].preserved_label.visible and hotbar.slot_uis[4].item_icon.modulate == dried.icon_tint, "Hotbar differentiates dried item")
	var plot := farm.get_node("FarmPlot") as FarmPlot
	plot.till_soil()
	plot.interact()
	check(plot.current_crop == null and Inventory.get_amount(dried.item_id) == 24, "Dried item cannot plant")
	PlayerVitals.restore_state({"health": 100.0, "satiety": 30.0, "body_temperature": 37.0})
	check(PlayerVitals.eat_selected_food() and PlayerVitals.satiety == 38.0, "Eat dried food via existing food system")
	check(FoodStorage.deposit_selected(2) == 2 and FoodStorage.stored.has(dried.item_id), "Dried output can enter cellar")
	check(FoodStorage.withdraw(dried.item_id, 1) == 1, "Dried output can be withdrawn")

	# Capacity, second recipe and pause/cancel handling.
	Inventory.slots[5] = InventorySlot.new(carrot, 15)
	Inventory.select_slot(5)
	HouseClimate.restore_state({"indoor_temperature": 10.0, "player_inside": true, "fuel_minutes": 120, "condition": 75.0, "insulation": 60.0})
	check(FoodPreservation.start_selected(30) == 10 and Inventory.get_amount("carrot") == 5, "Rack limited to ten per batch")
	GameTime.advance_minute()
	var raw_age: int = FoodPreservation.contents.food_batches[0]["freshness"]
	check(FoodPreservation.collect() == 10 and FoodPreservation.contents == null, "Return partly dried raw batch")
	check(Inventory.get_amount("carrot") == 15 and Inventory.slots[5].food_batches[0]["freshness"] == raw_age, "Raw return preserves age and quantity")
	check(FoodPreservation.start_selected(1) == 1, "Start second recipe")
	HouseClimate.restore_state({"indoor_temperature": 10.0, "player_inside": true, "fuel_minutes": 120, "condition": 75.0, "insulation": 60.0})
	for i in range(120):
		GameTime.advance_minute()
	check(FoodPreservation.is_ready() and FoodPreservation.contents.item.item_id == dried_carrot.item_id, "Carrots dry into correct item")
	FoodPreservation.restore_state({"contents": {"item_id": "carrot", "amount": 2, "food_batches": [{"amount": 1, "freshness": 4}, {"amount": 1, "freshness": 8}]}, "heated_minutes": 12})
	GameTime.advance_minute()
	check(FoodPreservation.contents.amount == 1 and FoodPreservation.heated_minutes == 12, "Only expired raw lot disappears while paused")
	GameTime.advance_minute()
	check(FoodPreservation.contents == null and FoodPreservation.heated_minutes == 0, "Spoiled rack clears progress")
	FoodPreservation.restore_state({"contents": {"item_id": dried_carrot.item_id, "amount": 1, "food_batches": [{"amount": 1, "freshness": 4}]}, "heated_minutes": 120})
	GameTime.advance_minute()
	check(FoodPreservation.contents == null, "Finished food can spoil on rack")

	# Validation rejects malformed states prior to replacing the farm.
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	var bad := paused.duplicate(true)
	bad.erase("food_preservation")
	check(not SaveManager.validate_state(bad, template), "Current schema requires rack")
	bad = paused.duplicate(true)
	bad["food_preservation"]["heated_minutes"] = 120
	check(not SaveManager.validate_state(bad, template), "Raw contents cannot claim completed progress")
	bad = paused.duplicate(true)
	bad["food_preservation"]["contents"]["amount"] = 11
	check(not SaveManager.validate_state(bad, template), "Reject rack beyond capacity")
	bad = paused.duplicate(true)
	bad["food_preservation"]["contents"]["food_batches"][0]["freshness"] = 0
	check(not SaveManager.validate_state(bad, template), "Reject expired saved rack lots")
	bad = ready_state.duplicate(true)
	bad["food_preservation"]["heated_minutes"] = 30
	check(not SaveManager.validate_state(bad, template), "Reject partially processed dried output")
	var legacy := paused.duplicate(true)
	legacy["version"] = 7
	legacy.erase("food_preservation")
	check(SaveManager.validate_state(legacy, template), "Version 7 remains supported")
	template.free()
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	check(await SaveManager.load_game(test_path), "Load version 7 with existing shelf life")
	farm = get_tree().current_scene as Node2D
	var migrated := SaveManager.capture_state(farm)
	check(FoodPreservation.contents == null and FoodPreservation.heated_minutes == 0, "Legacy rack starts empty")
	check(JSON.stringify(migrated["inventory"], "", true) == JSON.stringify(legacy["inventory"], "", true) and JSON.stringify(migrated["food_storage"], "", true) == JSON.stringify(legacy["food_storage"], "", true), "Version 7 preserves exact previous freshness")
	check(SaveManager.save_game(test_path) and SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path + ".bak")["version"] == 7, "Upgrade preserves v7 backup")
	finish()


func finish() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(test_path + suffix)
	print("PRESERVATION TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
