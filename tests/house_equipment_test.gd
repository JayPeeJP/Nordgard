extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var house: FarmHouse
var cellar: FoodStorageStation
var rack: PreservationStation
var resident: VillageResident
var panel: ResidentDialogue
var path := "user://equipment_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func refresh() -> void:
	world = get_tree().current_scene as FarmWorld
	house = world.get_node("House")
	cellar = house.get_node("Interior/FoodStorage")
	rack = house.get_node("Interior/PreservationRack")
	resident = world.get_node("Village/Residents/Ingeborg")
	panel = world.hud.resident_dialogue


func clock(hour: int) -> void:
	GameTime.hour = hour
	GameTime.minute = 0
	GameTime.time_changed.emit(GameTime.day, hour, 0)


func visit(target: VillageResident) -> void:
	world.restore_location(FarmWorld.VILLAGE, target.global_position - FarmWorld.VILLAGE_ORIGIN + Vector2(0, 25))


func settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func press_interact() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.physical_keycode = KEY_E
	event.keycode = KEY_E
	event.pressed = false
	Input.parse_input_event(event)
	await settle()


func click_button(button: Button) -> void:
	await settle()
	var viewport := get_viewport()
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	viewport.push_input(motion, true)
	await get_tree().process_frame
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		viewport.push_input(event, true)
		await get_tree().process_frame
	await settle()


func write_data(data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh()
	await get_tree().process_frame
	var start := SaveManager.capture_state(world)
	check(start["house_equipment"] == {"cellar": false, "drying_rack": false}, "New game starts without optional equipment")
	check(not cellar.visible and not rack.visible and cellar.collision_layer == 0 and rack.collision_layer == 0, "Absent installations invisible and untargetable")
	check(house.get_node("Interior/Bed").visible and house.get_node("Interior/Stove").visible, "Bed and stove stay installed")
	world.player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter starting cabin")
	world.player.global_position = cellar.global_position
	Inventory.select_slot(4)
	check(not cellar.can_use() and FoodStorage.deposit_selected(1) == 0 and Inventory.get_amount("potato") == 5, "No cellar deposit before purchase")
	cellar.interact()
	check(not world.hud.get_node("FoodStoragePanel").visible, "No cellar UI before purchase")
	HouseClimate.restore_state({"indoor_temperature": 15.0, "player_inside": true, "fuel_minutes": 200, "condition": 75.0, "insulation": 60.0})
	world.player.global_position = rack.global_position
	check(not rack.can_use() and FoodPreservation.start_selected(1) == 0, "Lit stove does not unlock drying")
	rack.interact()
	check(not world.hud.get_node("PreservationPanel").visible, "No rack UI before purchase")
	check(not VillageSocial.buy_equipment(resident, HouseEquipment.RACK)["ok"], "Cannot buy remotely")
	world.player.global_position = house.inside_spawn.global_position
	check(house.toggle_door(), "Exit cabin")
	visit(resident)
	await settle()
	await press_interact()
	check(panel.visible and panel.equipment_tab.is_visible_in_tree(), "Actual E opens seller and equipment tab")
	check("Byttehandel" in panel.speech.text, "Greeting explains where to buy")
	await click_button(panel.trade_tab)
	check(panel.page == ResidentDialogue.Page.TRADE and panel.choice_buttons.size() == 5, "Real trade tab click shows equipment and ordinary trade")
	check(panel.choice_buttons[0].text.contains("Jordkjeller") and panel.choice_buttons[1].text.contains("Tørkestativ") and panel.choice_buttons[0].disabled and not panel.choice_buttons[1].disabled, "Both purchases first, with correct availability")
	check(panel.scroll.get_global_rect().has_point(panel.choice_buttons[0].get_global_rect().get_center()) and panel.scroll.get_global_rect().has_point(panel.choice_buttons[1].get_global_rect().get_center()), "Both equipment options visible without scrolling")
	await click_button(panel.equipment_tab)
	check(panel.page == ResidentDialogue.Page.EQUIPMENT and panel.choice_buttons.size() == 2 and panel.choice_buttons[0].disabled and not panel.choice_buttons[1].disabled, "Real equipment tab click shows correct prices and affordable rack")
	var wood := Inventory.get_amount("wood")
	var seller_wood := VillageSocial.stock_amount("ingeborg", "wood")
	check(not VillageSocial.buy_equipment(resident, HouseEquipment.CELLAR)["ok"] and Inventory.get_amount("wood") == wood, "Insufficient payment cannot unlock or spend")
	clock(12)
	visit(resident)
	check(not VillageSocial.buy_equipment(resident, HouseEquipment.RACK)["ok"], "Closed shop refuses purchase")
	clock(8)
	visit(resident)
	panel.open_for(resident)
	await click_button(panel.trade_tab)
	await click_button(panel.choice_buttons[1])
	check(HouseEquipment.has_equipment(HouseEquipment.RACK) and not HouseEquipment.has_equipment(HouseEquipment.CELLAR), "Buy only selected installation through UI")
	check(Inventory.get_amount("wood") == wood - 16 and VillageSocial.stock_amount("ingeborg", "wood") == seller_wood + 16, "Exact payment credited to seller")
	check(panel.choice_buttons[1].disabled and not VillageSocial.buy_equipment(resident, HouseEquipment.RACK)["ok"], "Duplicate purchase rejected")
	check(rack.visible and rack.collision_layer == 4 and not cellar.visible, "Only purchased equipment activated")
	check(SaveManager.save_game(path), "Save partially equipped farm")
	var partial := SaveManager.capture_state(world)
	check(await SaveManager.load_game(path), "Reload partial ownership")
	refresh()
	check(HouseEquipment.has_equipment(HouseEquipment.RACK) and not HouseEquipment.has_equipment(HouseEquipment.CELLAR) and rack.visible and not cellar.visible, "Only bought equipment restored")
	check(SaveManager.capture_state(world)["house_equipment"] == partial["house_equipment"], "Ownership round trip")
	var olav := world.get_node("Village/Residents/Olav") as VillageResident
	visit(olav)
	check(not VillageSocial.buy_equipment(olav, HouseEquipment.CELLAR)["ok"], "Only active equipment seller accepts orders")
	await settle()
	await press_interact()
	check(panel.resident == olav and panel.equipment_tab.is_visible_in_tree(), "Equipment tab visible with another resident")
	await click_button(panel.equipment_tab)
	check(panel.page == ResidentDialogue.Page.EQUIPMENT and panel.choice_buttons.size() == 2 and panel.choice_buttons[0].disabled and panel.choice_buttons[0].text.contains("Ingeborg"), "Other residents point to current seller")
	resident = world.get_node("Village/Residents/Ingeborg")
	visit(resident)
	Inventory.add_item("wood", 30)
	panel.open_for(resident)
	await click_button(panel.equipment_tab)
	await click_button(panel.choice_buttons[0])
	check(HouseEquipment.has_equipment(HouseEquipment.CELLAR), "Buy cellar through equipment tab after collecting wood")
	check(cellar.visible and cellar.collision_layer == 4 and rack.visible, "Both installations now available")
	world.restore_location(FarmWorld.FARM, house.outside_spawn.global_position)
	check(house.toggle_door(), "Return to house")
	world.player.global_position = cellar.global_position
	Inventory.select_slot(4)
	check(cellar.can_use() and FoodStorage.deposit_selected(2) == 2, "Purchased cellar works")
	world.player.global_position = rack.global_position
	check(rack.can_use() and FoodPreservation.start_selected(2) == 2, "Purchased rack works")
	var full := SaveManager.capture_state(world)
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	check(SaveManager.validate_state(full, template), "Valid current save with contents")
	var bad := full.duplicate(true)
	bad["house_equipment"]["cellar"] = false
	check(not SaveManager.validate_state(bad, template), "Reject food in unowned cellar")
	bad = full.duplicate(true)
	bad["house_equipment"]["drying_rack"] = false
	check(not SaveManager.validate_state(bad, template), "Reject contents in unowned rack")
	bad = full.duplicate(true)
	bad["house_equipment"]["cellar"] = 1
	check(not SaveManager.validate_state(bad, template), "Reject nonboolean ownership")
	bad = full.duplicate(true)
	bad.erase("house_equipment")
	check(not SaveManager.validate_state(bad, template), "Reject missing ownership")
	var legacy := full.duplicate(true)
	legacy["version"] = 14
	legacy.erase("house_equipment")
	check(SaveManager.validate_state(legacy, template), "Version 14 remains valid")
	write_data(legacy)
	check(await SaveManager.load_game(path), "Load pre-purchase save with food and partial drying")
	refresh()
	check(HouseEquipment.has_equipment(HouseEquipment.CELLAR) and HouseEquipment.has_equipment(HouseEquipment.RACK) and FoodStorage.capture_state() == full["food_storage"] and FoodPreservation.capture_state() == full["food_preservation"], "Legacy contents and both installations retained")
	check(VillageLife.capture_state() == full["village_life"], "Version 14 resident health and progress retained")
	check(await SaveManager.start_new_game(), "Start genuinely new game")
	refresh()
	check(not cellar.visible and not rack.visible and FoodStorage.get_total() == 0 and FoodPreservation.contents == null, "New game clears owned equipment and contents")
	# A v14 empty save still owned both installations, even without stored food.
	var empty_legacy := start.duplicate(true)
	empty_legacy["version"] = 14
	empty_legacy.erase("house_equipment")
	write_data(empty_legacy)
	check(await SaveManager.load_game(path), "Load empty older save")
	refresh()
	check(cellar.visible and rack.visible, "Empty installations kept for old players")
	check(await SaveManager.start_new_game(), "New farm for seller succession")
	refresh()
	var life := VillageLife.capture_state()
	life["ingeborg"]["health"] = 0.0
	life["ingeborg"]["death_day"] = GameTime.total_day
	life["ingeborg"]["death_cause"] = "Sult"
	VillageLife.restore_state(life)
	var successor := world.get_node("Village/Residents/Olav") as VillageResident
	visit(successor)
	successor.interact()
	check(VillageSocial.equipment_seller() == "olav" and panel.equipment_tab.visible, "Living successor sells equipment after landhandler dies")
	VillageSocial.add_stock_limited("olav", "wood", VillageSocial.STOCK_LIMIT)
	check(not VillageSocial.buy_equipment(successor, HouseEquipment.RACK)["ok"] and Inventory.get_amount("wood") == 20 and not HouseEquipment.has_equipment(HouseEquipment.RACK), "Full seller wood stock blocks payment and installation")
	VillageSocial.take_stock("olav", "wood", 20)
	check(VillageSocial.buy_equipment(successor, HouseEquipment.RACK)["ok"], "Successor can complete purchase when stock has room")
	template.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("HOUSE EQUIPMENT TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
