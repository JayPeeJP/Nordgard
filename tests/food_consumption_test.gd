extends Node

var checks := 0
var failures := 0
var test_path := "user://food_consumption_test_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func set_satiety(amount: float) -> void:
	PlayerVitals.restore_state({"health": 100.0, "satiety": amount, "body_temperature": 37.0})


func send_key(pressed: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	await get_tree().process_frame


func run_tests() -> void:
	# Runner remains outside the farm so SaveManager can reload the scene.
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await get_tree().process_frame

	var potato: ItemData = ItemDatabase.get_item("potato")
	var carrot: ItemData = ItemDatabase.get_item("carrot")
	check(potato.is_edible() and potato.satiety_restore == 10.0, "Potato has data-defined nutrition")
	check(carrot.is_edible() and carrot.satiety_restore == 6.0, "Carrot has data-defined nutrition")
	check(not ItemDatabase.get_item("wood").is_edible() and not ItemDatabase.get_item("axe").is_edible(), "Wood and tools are not food")
	var invalid_food := ItemData.new()
	invalid_food.item_type = ItemData.ItemType.FOOD
	check(not invalid_food.is_edible(), "Food without positive nutrition cannot be eaten")
	invalid_food.satiety_restore = INF
	check(not invalid_food.is_edible(), "Invalid nutrition cannot be eaten")
	invalid_food.item_type = ItemData.ItemType.RESOURCE
	invalid_food.satiety_restore = 20.0
	check(not invalid_food.is_edible(), "Non-food nutrition field does not make the item edible")

	var hud = farm.get_node("UI/ScreenUI/HUD")
	var hotbar = farm.get_node("UI/ScreenUI/HotbarArea/BottomContainer/CenterContainer/InventoryUi")
	check("Mat:" in hotbar.slot_uis[4].tooltip_text and "F" in hotbar.slot_uis[4].tooltip_text, "Food tooltip includes nutrition and shortcut")
	Inventory.select_slot(4)
	check("Spis potet" in hud.food_hint_label.text, "HUD names selected food")
	set_satiety(100.0)
	var potato_count := Inventory.get_amount("potato")
	check(not PlayerVitals.eat_selected_food() and Inventory.get_amount("potato") == potato_count, "Full player cannot waste food")
	check(hud.food_status_label.visible and "mett" in hud.food_status_label.text, "Full-player feedback shown")
	set_satiety(99.5)
	check(not PlayerVitals.eat_selected_food() and Inventory.get_amount("potato") == potato_count, "Near-full player cannot waste food")
	set_satiety(20.0)
	Inventory.select_slot(0)
	check(not PlayerVitals.eat_selected_food() and Inventory.get_amount("axe") == 1, "Axe cannot be consumed")
	Inventory.select_slot(6)
	check(not PlayerVitals.eat_selected_food() and Inventory.get_amount("wood") == 20, "Wood cannot be consumed")
	Inventory.select_slot(9)
	check(not PlayerVitals.eat_selected_food() and PlayerVitals.satiety == 20.0, "Empty slot does not change satiety")
	check("Velg en matvare" in hud.food_status_label.text, "Invalid selection feedback")
	check(not Inventory.remove_selected_item(1), "Removing from an empty selected slot fails")
	Inventory.select_slot(4)
	check(not Inventory.remove_selected_item(0) and not Inventory.remove_selected_item(99), "Invalid selected removal is rejected")
	check(Inventory.get_amount("potato") == potato_count, "Failed operations preserve potato count")

	var f := InputEventKey.new()
	f.physical_keycode = KEY_F
	f.pressed = true
	check(f.is_action_pressed("eat_food"), "F mapped to eating")
	await send_key(true)
	check(PlayerVitals.satiety == 30.0 and Inventory.get_amount("potato") == potato_count - 1, "Actual F press eats exactly one potato")
	check(hud.satiety_bar.value == 30.0 and hotbar.slot_uis[4].amount_label.text == "4", "HUD satiety and hotbar count update")
	check("Spiste potet" in hud.food_status_label.text and "+10" in hud.food_status_label.text, "Success feedback shows the actual gain")
	check(not PlayerVitals.get_warnings().has("Sulten"), "Satiation clears hunger warning")
	await send_key(true, true)
	check(PlayerVitals.satiety == 30.0 and Inventory.get_amount("potato") == potato_count - 1, "Holding F does not trigger key-repeat consumption")
	await send_key(false)
	Inventory.select_slot(5)
	var carrot_count := Inventory.get_amount("carrot")
	check("Spis gulrot" in hud.food_hint_label.text, "HUD switches food with selected slot")
	await send_key(true)
	await send_key(false)
	check(PlayerVitals.satiety == 36.0 and Inventory.get_amount("carrot") == carrot_count - 1, "Carrot has its own nutrition value")
	set_satiety(97.0)
	check(PlayerVitals.eat_selected_food() and PlayerVitals.satiety == 100.0, "Food gain clamps to 100")
	check("+3 metthet" in hud.food_status_label.text, "Feedback reports actual capped gain")
	check(not hud.food_feedback_timer.is_stopped(), "Food feedback timer starts")
	hud.food_feedback_timer.timeout.emit()
	check(not hud.food_status_label.visible, "Feedback clears when its timer expires")

	# Eating prevents starvation damage but is not an instant health potion.
	PlayerVitals.restore_state({"health": 50.0, "satiety": 0.0, "body_temperature": 37.0})
	check(PlayerVitals.eat_selected_food(), "Starving player can eat")
	check(PlayerVitals.health == 50.0, "Food does not instantly heal")
	PlayerVitals.simulate_minute(15.0)
	check(PlayerVitals.health == 50.0 and PlayerVitals.satiety > 0.0, "Eating stops starvation damage")
	PlayerVitals.restore_state({"health": 50.0, "satiety": 58.0, "body_temperature": 37.0})
	check(PlayerVitals.eat_selected_food(), "Food can raise satiety above recovery threshold")
	PlayerVitals.simulate_minute(15.0)
	check(PlayerVitals.health > 50.0, "Fed comfortable player recovers gradually")

	# Create a duplicate potato stack; eating from the second must leave
	# the first stack and all other hotbar positions unchanged.
	check(Inventory.add_item("potato", 20) == 0, "Additional potatoes fit")
	check(Inventory.slots[4].amount == 20 and Inventory.slots[7].item.item_id == "potato", "Two potato stacks created")
	var second_amount := Inventory.slots[7].amount
	Inventory.select_slot(7)
	check(not Inventory.remove_selected_item(second_amount + 1), "Selected removal cannot spill into another stack")
	set_satiety(0.0)
	for i in range(second_amount):
		check(PlayerVitals.eat_selected_food(), "Eat from selected secondary stack")
	check(Inventory.slots[4].amount == 20, "First stack untouched")
	check(Inventory.slots[7] == null and Inventory.slots[5].item.item_id == "carrot" and Inventory.slots[6].item.item_id == "wood", "Empty food stack stays empty without shifting other items")
	check(Inventory.selected_slot_index == 7 and Inventory.get_selected_item() == null, "Selection stays at depleted slot")
	check(hotbar.slot_uis[7].item_icon.texture == null, "Hotbar clears depleted food icon")

	# Food items are still seeds via CropManager. Planting affects inventory
	# but does not change the player's satiety.
	var plot := farm.get_node("FarmPlot") as FarmPlot
	var other := farm.get_node("FarmPlot2") as FarmPlot
	Inventory.select_slot(1)
	plot.interact()
	other.interact()
	Inventory.select_slot(4)
	var before_satiety := PlayerVitals.satiety
	potato_count = Inventory.get_amount("potato")
	plot.interact()
	check(plot.current_crop != null and plot.current_crop.harvest_item_id == "potato", "Edible potato remains plantable")
	check(Inventory.get_amount("potato") == potato_count - 1 and PlayerVitals.satiety == before_satiety, "Planting consumes seed but not food")
	Inventory.select_slot(5)
	carrot_count = Inventory.get_amount("carrot")
	other.interact()
	check(other.current_crop != null and other.current_crop.harvest_item_id == "carrot", "Edible carrot remains plantable")
	check(Inventory.get_amount("carrot") == carrot_count - 1, "Carrot planting consumes one")
	# Harvested crops use the same food resources, no separate item IDs.
	if plot.current_crop != null:
		plot.current_crop.state = Crop.State.READY
		var amount := plot.current_crop.calculate_harvest()
		potato_count = Inventory.get_amount("potato")
		plot.interact()
		check(Inventory.get_amount("potato") == potato_count + amount and plot.current_crop == null, "Harvested potatoes enter inventory")
		Inventory.select_slot(4)
		set_satiety(0.0)
		check(PlayerVitals.eat_selected_food() and PlayerVitals.satiety == 10.0, "Harvested potato can be eaten")
	else:
		check(false, "Harvest setup failed")

	# An ordinary save stores exactly the new quantity and the satiety
	# which resulted from consuming food. Loading does not eat again.
	var saved_potatoes := Inventory.get_amount("potato")
	var saved_satiety := PlayerVitals.satiety
	check(SaveManager.save_game(test_path), "Save after eating succeeds")
	PlayerVitals.eat_selected_food()
	check(PlayerVitals.satiety > saved_satiety, "Make unsaved food change")
	check(await SaveManager.load_game(test_path), "Reload after eating succeeds")
	check(Inventory.get_amount("potato") == saved_potatoes and PlayerVitals.satiety == saved_satiety, "Food consumption and satiety persist exactly")
	check(get_tree().current_scene.get_node("FarmPlot2").current_crop != null, "Food save preserves planted carrot")
	check(SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION, "Current save schema stores food consumption")

	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	print("FOOD TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)
