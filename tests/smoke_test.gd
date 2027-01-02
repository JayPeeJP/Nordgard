extends Node2D

var checks: int = 0
var failures: int = 0


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func run_tests() -> void:
	var farm := load("res://scenes/world/farm.tscn").instantiate() as Node2D
	add_child(farm)
	await get_tree().process_frame
	var hud = farm.get_node("UI/ScreenUI/HUD")
	var hotbar = farm.get_node("UI/ScreenUI/HotbarArea/BottomContainer/CenterContainer/InventoryUi")
	var plot = farm.get_node("FarmPlot")
	var other_plot = farm.get_node("FarmPlot2")

	check(Inventory.slots.size() == 10, "Ten fixed slots")
	check(hotbar.slot_uis.size() == 10, "Ten hotbar UI slots")
	for name_ in ["TitleLabel", "WoodLabel", "PotatoLabel", "CarrotLabel", "ToolLabel", "CropLabel"]:
		check(not hud.has_node("InventoryPanel/MarginContainer/VBoxContainer/" + name_), "No duplicate HUD: " + name_)
	check(hotbar.slot_uis[6].amount_label.text == str(Inventory.get_amount("wood")), "Wood count remains in hotbar")
	check("Drener jord" in hotbar.slot_uis[3].tooltip_text, "Shovel action remains discoverable")
	check(Inventory.get_selected_item().item_id == "axe", "Initial axe selection")
	var panel := hud.get_node("InventoryPanel") as Control
	check(panel.get_global_rect().end.x <= get_viewport_rect().size.x and panel.get_global_rect().position.x >= 0, "HUD fits within viewport")
	var input := InputEventKey.new()
	input.physical_keycode = KEY_6
	input.pressed = true
	Input.parse_input_event(input)
	await get_tree().process_frame
	check(Inventory.selected_slot_index == 5, "Keyboard shortcut selects sixth slot")
	input.pressed = false
	Input.parse_input_event(input)
	Inventory.select_slot(0)
	check(ToolManager.get_selected_tool() == ToolManager.Tool.AXE, "Initial tool matches slot")
	check(Inventory.remove_item("potato", 5), "Remove whole potato stack")
	check(Inventory.slots[4] == null and Inventory.slots[5].item.item_id == "carrot", "Empty stack does not shift hotbar")
	check(Inventory.add_item("potato", 3) == 0 and Inventory.slots[4].item.item_id == "potato", "Reuse empty slot")
	Inventory.select_slot(5)
	check(hotbar.slot_uis[5].selection_border.visible and hotbar.slot_uis[5].tooltip_text.begins_with("Gulrot"), "Hotbar follows selected carrot")
	Inventory.select_slot(4)
	check(hotbar.slot_uis[4].selection_border.visible and not hotbar.slot_uis[5].selection_border.visible and hotbar.slot_uis[4].tooltip_text.begins_with("Potet"), "Hotbar follows selected potato")
	Inventory.select_slot(9)
	check(hotbar.slot_uis[9].selection_border.visible and hotbar.slot_uis[9].item_icon.texture == null, "Empty slot has selection but no item icon")
	check(ToolManager.get_selected_tool() == ToolManager.Tool.NONE, "Empty slot clears tool")
	Inventory.select_slot(1)
	plot.interact()
	other_plot.interact()
	check(plot.soil_state == plot.SoilState.TILLED, "Hoe tills soil")
	Inventory.select_slot(6)
	plot.interact()
	check(plot.current_crop == null, "Wood cannot be planted")
	Inventory.select_slot(5)
	plot.interact()
	check(plot.current_crop != null, "Carrot planted")
	if plot.current_crop == null:
		finish()
		return
	var carrot: Crop = plot.current_crop
	check(carrot.harvest_item_id == "carrot" and Inventory.get_amount("carrot") == 14, "Plant correct item and consume exactly one")
	Inventory.select_slot(4)
	other_plot.interact()
	check(other_plot.current_crop != null and other_plot.current_crop.harvest_item_id == "potato", "Potato planted independently")

	Weather.current_weather = "Regn"
	Weather.current_temperature = 10.0
	next_weather_day()
	check(is_equal_approx(plot.soil_moisture, 90.0), "Rain affects soil")
	check(carrot.wet_stress_days == 1, "Crop reads today's moisture")
	Weather.weather_changed.emit(Weather.current_weather, Weather.current_temperature)
	check(is_equal_approx(plot.soil_moisture, 90.0) and carrot.wet_stress_days == 1, "Daily update is idempotent")
	next_weather_day()
	next_weather_day()
	check(is_equal_approx(carrot.crop_health, 90.0), "Third wet day damages plant exactly once")
	Weather.current_weather = "Klart"
	for i in range(2):
		plot.soil_moisture = 70.0
		next_weather_day()
	check(carrot.state == Crop.State.MATURE, "Carrot has mature stage at age five")
	plot.soil_moisture = 70.0
	next_weather_day()
	check(carrot.state == Crop.State.READY, "Carrot ready after six days regardless of weather damage")

	# Fill every slot and force a harvest onto the ground.
	Inventory.add_item("wood", 1000)
	check(Inventory.get_available_capacity("carrot") == 6, "Capacity accounts for existing partial stack")
	check(Inventory.add_item("carrot", 6) == 0, "Fill partial carrot stack")
	check(Inventory.get_available_capacity("carrot") == 0, "No capacity when full")
	var expected_yield: int = carrot.calculate_harvest()
	carrot.harvest()
	var drop: WorldItem = null
	for child in get_children():
		if child is WorldItem and child.item_data.item_id == "carrot":
			drop = child
	check(plot.current_crop == null, "Harvest clears plot")
	check(drop != null, "Overflow harvest creates ground item")
	if drop != null:
		check(drop.amount == expected_yield and drop.sprite.texture != null, "Overflow preserves amount and icon")
		drop.interact()
		check(drop.amount == expected_yield and not drop.is_queued_for_deletion(), "Full inventory leaves item on ground")
		var player = farm.get_node("Player")
		var next_plot = farm.get_node("FarmPlot6")
		player.global_position = next_plot.global_position + Vector2(34, 0)
		drop.global_position = next_plot.global_position + Vector2(30, 0)
		Inventory.select_slot(1)
		await get_tree().physics_frame
		await get_tree().physics_frame
		player.interact()
		check(next_plot.soil_state == next_plot.SoilState.TILLED, "Uncollectable ground item does not block farm interaction")
		Inventory.remove_item("carrot", 2)
		drop.interact()
		check(drop.amount == expected_yield - 2, "Partial pickup preserves remainder")
		Inventory.remove_item("carrot", 10)
		drop.interact()
		check(drop.is_queued_for_deletion(), "Fully collected item is removed")
	await get_tree().process_frame

	# Check overripe yield, rot and clearing a second crop.
	var potato: Crop = other_plot.current_crop
	potato.crop_health = 100.0
	potato.planted_day = GameTime.total_day - potato.days_to_grow - potato.harvest_window
	potato.update_growth_stage()
	check(potato.state == Crop.State.OVERRIPE and potato.calculate_harvest() == potato.max_harvest - 1, "First overripe day loses one")
	potato.planted_day -= 1
	potato.update_growth_stage()
	check(potato.calculate_harvest() == potato.max_harvest - 2, "Second overripe day loses another")
	potato.planted_day -= 1
	potato.update_growth_stage()
	check(potato.state == Crop.State.ROTTEN, "Crop rots after overripe window")
	potato.interact()
	check(other_plot.current_crop == null, "Rotten crop can be cleared")

	# Verify that changing season invalidates the previous weather period.
	GameTime.day = GameTime.days_per_season * 3
	Weather.weather_days_remaining = 99
	GameTime.advance_day()
	check(GameTime.get_season() == "Vinter", "Season transitions to winter")
	check(Weather.weather_days_remaining < 99, "Old weather period reset at season change")
	GameTime.day = GameTime.days_per_season * 4
	var old_year := GameTime.year
	var old_total := GameTime.total_day
	GameTime.advance_day()
	check(GameTime.year == old_year + 1 and GameTime.day == 1 and GameTime.total_day == old_total + 1, "Year rollover preserves total days")

	finish()


func next_weather_day() -> void:
	GameTime.total_day += 1
	Weather.weather_changed.emit(Weather.current_weather, Weather.current_temperature)


func finish() -> void:
	print("SMOKE TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)
