extends Node

var checks := 0
var failures := 0
var test_path := "user://food_storage_test_%s.json" % Time.get_ticks_usec()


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
	var station := house.get_node("Interior/FoodStorage") as FoodStorageStation
	var panel = farm.get_node("UI/ScreenUI/HUD/FoodStoragePanel")
	var hud = farm.get_node("UI/ScreenUI/HUD")
	var potato := ItemDatabase.get_item("potato")
	var carrot := ItemDatabase.get_item("carrot")
	check(potato.shelf_life_days == 14 and carrot.shelf_life_days == 7, "Distinct configurable shelf lives")
	check(not station.can_use() and not panel.visible, "Cellar cannot be opened outdoors")
	station.interact()
	check(not panel.visible, "Remote interaction ignored")
	GameTime.advance_minute()
	var aged := potato.full_freshness() - ItemData.CARRIED_DECAY
	check(Inventory.slots[4].food_batches[0]["freshness"] == aged, "Game minute ages carried food")
	Inventory.add_item("potato", 2)
	check(Inventory.slots[4].food_batches.size() == 2, "Fresh harvest retains older lot")
	check(Inventory.slots[4].food_batches[0]["amount"] == 5 and Inventory.slots[4].food_batches[1]["amount"] == 2, "Mixed quantities retain independent age")
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter house")
	player.global_position = station.global_position + Vector2(0, 30)
	await settle_physics()
	await press_key(KEY_E)
	check(panel.visible and station.can_use(), "Actual E opens cellar")
	check(panel.get_global_rect().position.x >= 0 and panel.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x and panel.get_global_rect().position.y >= 0 and panel.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y, "Cellar panel fits viewport")
	check(panel.deposit_one.disabled, "Tools cannot be deposited")
	check(panel.empty_label.visible and not panel.food_rows["potato"][0].get_parent().visible, "Empty storage hides empty food rows")
	await press_key(KEY_5)
	check(not panel.deposit_one.disabled and "Potet" in panel.selection_label.text, "Hotkey selects food with cellar open")
	check("14 d" in panel.shelf_life_label.text and "56 d" in panel.shelf_life_label.text, "Selected food previews longer cellar life")
	var fresh_forecast: String = hud.food_usable_label.text
	await click_button(panel.deposit_one)
	check(hud.food_usable_label.text == fresh_forecast and "Ingen forventet svinn" in hud.food_usable_label.tooltip_text, "No projected waste: fresh storage does not create extra food days")
	check(not panel.empty_label.visible and panel.food_rows["potato"][0].get_parent().visible and "56 d" in panel.status_label.text, "Deposit confirms shelf life and only stored food is listed")
	check(FoodStorage.get_total() == 1 and Inventory.get_amount("potato") == 6, "Click deposits one potato")
	if FoodStorage.get_total() != 1:
		finish()
		return
	check(FoodStorage.stored["potato"].food_batches[0]["freshness"] == aged, "Deposit preserves oldest freshness")
	await click_button(panel.deposit_all)
	check(FoodStorage.get_total() == 7 and Inventory.get_amount("potato") == 0, "Deposit selected stack only")
	check(FoodStorage.stored["potato"].food_batches.size() == 2, "Different ages stay separate in cellar")
	check("56 d" in panel.food_rows["potato"][0].text, "Cellar displays projected remaining days")
	GameTime.advance_minute()
	check(FoodStorage.stored["potato"].food_batches[0]["freshness"] == aged - ItemData.CELLAR_DECAY, "Cellar ages four times slower")
	await click_button(panel.food_rows["potato"][1])
	check(Inventory.get_amount("potato") == 1 and FoodStorage.get_total() == 6, "Click withdraws one")
	var carried: InventorySlot = Inventory.slots[4]
	check(carried.food_batches[0]["freshness"] == aged - ItemData.CELLAR_DECAY, "Withdrawal never refreshes food")
	await press_key(KEY_E)
	check(not panel.visible, "E closes cellar without reopening")
	await press_key(KEY_E)
	check(panel.visible, "Reopen cellar")
	await check_small_window_and_hud(panel, hud)
	player.global_position = house.inside_spawn.global_position
	await get_tree().process_frame
	check(not panel.visible, "Walking out of reach closes cellar")
	check(station.collision_layer == 4 and station.collision_mask == 0, "Hatch does not trap old player positions")

	# Most fragile old lots expire first; new lots stay edible/plantable.
	var short_lots := [{"amount": 2, "freshness": 4}, {"amount": 3, "freshness": 100}]
	Inventory.slots[4] = InventorySlot.new(potato, 5, short_lots)
	Inventory.select_slot(4)
	GameTime.advance_minute()
	check(Inventory.get_amount("potato") == 3 and Inventory.slots[4].food_batches[0]["freshness"] == 96, "Only the expired carried lot disappears")
	check(FoodStorage.stored["potato"].amount == 6, "Cellar survives and ages independently")
	PlayerVitals.restore_state({"health": 100.0, "satiety": 30.0, "body_temperature": 37.0})
	check(PlayerVitals.eat_selected_food(), "Remaining food is edible")
	check(Inventory.slots[4].amount == 2 and Inventory.slots[4].food_batches[0]["amount"] == 2, "Consumption removes exactly one from lot")
	FoodStorage.restore_state({"carrot": {"item_id": "carrot", "amount": 119, "food_batches": [{"amount": 1, "freshness": 1}, {"amount": 118, "freshness": 500}]}})
	Inventory.select_slot(5)
	var carrots_before := Inventory.get_amount("carrot")
	check(FoodStorage.deposit_selected(15) == 1, "Deposit respects capacity")
	check(FoodStorage.get_total() == 120 and Inventory.get_amount("carrot") == carrots_before - 1, "Partial deposit conserves quantity")
	check(FoodStorage.deposit_selected(1) == 0, "Full storage rejects without losing food")
	GameTime.advance_minute()
	check(FoodStorage.get_total() == 119, "Expired stored lot removed")
	check(FoodStorage.stored["carrot"].food_batches.size() == 2, "Fresh deposit survives")
	# Force a partial withdrawal into an almost full hotbar.
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("wood"), ItemDatabase.get_item("wood").max_stack)
	Inventory.slots[5] = InventorySlot.new(carrot, 19)
	var oldest: int = FoodStorage.stored["carrot"].food_batches[0]["freshness"]
	check(FoodStorage.withdraw("carrot", 5) == 1, "Partial withdrawal limited by free space")
	check(Inventory.slots[5].food_batches[0]["freshness"] == oldest and Inventory.get_amount("carrot") == 20, "Partial withdrawal preserves age")
	check(FoodStorage.withdraw("carrot", 5) == 0 and FoodStorage.get_total() == 118, "Full hotbar retains rest in cellar")

	# Ground food, including a partial pickup, has its own age.
	var drop := load(SaveManager.WORLD_ITEM_PATH).instantiate() as WorldItem
	drop.setup(carrot, 4, [{"amount": 1, "freshness": 16}, {"amount": 3, "freshness": 100}])
	farm.add_child(drop)
	drop.global_position = Vector2(300, 300)
	Weather.current_temperature = 25.0
	GameTime.advance_minute()
	check(drop.get_food_batches()[0]["freshness"] == 8, "Warm ground spoils food twice as fast")
	Inventory.remove_item("carrot", 1)
	drop.interact()
	check(drop.amount == 3 and Inventory.slots[5].food_batches[0]["freshness"] == 8, "Partial ground pickup transfers oldest exact age")
	GameTime.advance_minute()
	check(drop.get_food_batches()[0]["freshness"] == 84, "Remaining drop retains age")
	var expiring := load(SaveManager.WORLD_ITEM_PATH).instantiate() as WorldItem
	expiring.setup(carrot, 1, [{"amount": 1, "freshness": 1}])
	farm.add_child(expiring)
	GameTime.advance_minute()
	check(expiring.amount == 0 and expiring.is_queued_for_deletion(), "Expired ground food cannot be picked up")
	await get_tree().process_frame
	check(not is_instance_valid(expiring), "Expired ground object removed")
	# Verify save restores exact independent lot ages and cellar contents.
	var snapshot := SaveManager.capture_state(farm)
	check(SaveManager.save_game(test_path), "Save writes version 16")
	check(snapshot["version"] == SaveManager.SAVE_VERSION and snapshot["food_storage"].has("carrot"), "Save includes cellar")
	GameTime.advance_minute()
	FoodStorage.withdraw("carrot", 5)
	check(await SaveManager.load_game(test_path), "Load restores food and cellar")
	farm = get_tree().current_scene as Node2D
	check(JSON.stringify(SaveManager.capture_state(farm), "", true) == JSON.stringify(snapshot, "", true), "Exact entire farm and age round trip")
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	var bad := snapshot.duplicate(true)
	bad["inventory"]["slots"][5]["food_batches"][0]["freshness"] = 0
	check(not SaveManager.validate_state(bad, template), "Reject expired saved lots")
	bad = snapshot.duplicate(true)
	bad["food_storage"]["carrot"]["amount"] = 120
	check(not SaveManager.validate_state(bad, template), "Reject mismatched stored lots")
	bad = snapshot.duplicate(true)
	bad["world_items"][-1]["food_batches"] = []
	check(not SaveManager.validate_state(bad, template), "Reject missing ground freshness")
	bad = snapshot.duplicate(true)
	bad.erase("food_storage")
	check(not SaveManager.validate_state(bad, template), "Reject missing cellar in current save")
	var legacy := snapshot.duplicate(true)
	legacy["version"] = 6
	legacy.erase("food_storage")
	for slot in legacy["inventory"]["slots"]:
		if slot != null:
			slot.erase("food_batches")
	for entry in legacy["world_items"]:
		entry.erase("food_batches")
	legacy["house"]["indoor_temperature"] = 35.0
	check(SaveManager.validate_state(legacy, template), "Version 6 without shelf data remains valid")
	template.free()
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	check(await SaveManager.load_game(test_path), "Migrate version 6")
	check(FoodStorage.get_total() == 0 and Inventory.slots[5].food_batches[0]["freshness"] == carrot.full_freshness(), "Legacy food fresh and new cellar empty")
	check(HouseClimate.indoor_temperature == 35.0, "Version 6 legitimate heat not clamped again")
	farm = get_tree().current_scene as Node2D
	var found_fresh_drop := false
	for child in farm.get_children():
		if child is WorldItem and child.item_data.item_id == "carrot":
			found_fresh_drop = child.get_food_batches()[0]["freshness"] == carrot.full_freshness()
	check(found_fresh_drop, "Legacy ground food gets fresh default")
	check(SaveManager.save_game(test_path) and SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path + ".bak")["version"] == 6, "Upgrade keeps old save backup")
	finish()


func check_small_window_and_hud(panel, hud) -> void:
	# Preserve the main storage test's state while exercising the real GUI
	# against a near-expiry lot and then a list containing every food type.
	var original_slots := Inventory.slots.duplicate()
	var original_selected := Inventory.selected_slot_index
	var original_store := FoodStorage.capture_state()
	var original_size := get_window().size
	FoodStorage.restore_state({})
	Inventory.slots[4] = InventorySlot.new(ItemDatabase.get_item("potato"), 10, [{"amount": 10, "freshness": 5760}])
	Inventory.slots[5] = null
	Inventory.select_slot(4)
	Inventory._notify_inventory_changed()
	get_window().size = Vector2i(800, 450)
	await get_tree().process_frame
	await get_tree().process_frame
	check(get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "Cellar fits 800x450")
	check("4,2" in hud.food_reserve_label.text and "1,0" in hud.food_usable_label.text, "Old carried food predicts real loss")
	check("1 d" in panel.shelf_life_label.text and "4 d" in panel.shelf_life_label.text, "Old food previews actual remaining life")
	await click_button(panel.deposit_all)
	check(FoodStorage.get_total() == 10 and Inventory.get_amount("potato") == 0, "Real deposit moves aged food")
	check("4,2" in hud.food_reserve_label.text and "4,0" in hud.food_usable_label.text, "Real deposit immediately refreshes HUD forecast")
	await click_button(panel.food_rows["potato"][2])
	check(FoodStorage.get_total() == 0 and "1,0" in hud.food_usable_label.text, "Real withdrawal immediately refreshes HUD forecast")
	# Leave enough inventory capacity for a withdrawal from the last row.
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = null
	Inventory._notify_inventory_changed()
	var all_food := {}
	var last_id := ""
	for item_id in ItemDatabase.items:
		var item := ItemDatabase.get_item(item_id)
		if item.is_perishable():
			all_food[item_id] = InventorySlot.new(item, 1).snapshot()
			last_id = item_id
	FoodStorage.restore_state(all_food)
	get_window().size = Vector2i(640, 360)
	await get_tree().process_frame
	await get_tree().process_frame
	check(get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "Full cellar stays within resized 640x360 viewport")
	check(panel.get_global_rect().encloses(panel.close_button.get_global_rect()), "Close remains within panel")
	check(panel.scroll.get_v_scroll_bar().visible, "Long food list has a vertical scrollbar")
	var bottom_button: Button = panel.food_rows[last_id][1]
	panel.scroll.ensure_control_visible(bottom_button)
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.scroll.get_global_rect().encloses(bottom_button.get_global_rect()), "Last row reachable by scrolling")
	await click_button(bottom_button)
	check(not FoodStorage.stored.has(last_id) and Inventory.get_amount(last_id) == 1, "Last row can actually withdraw after scrolling")
	Inventory.slots = original_slots
	Inventory.select_slot(original_selected)
	Inventory._notify_inventory_changed()
	FoodStorage.restore_state(original_store)
	get_window().size = original_size
	await get_tree().process_frame
	await get_tree().process_frame


func finish() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(test_path + suffix)
	print("FOOD STORAGE TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
