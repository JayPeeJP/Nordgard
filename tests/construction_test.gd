extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var building: FarmConstruction
var panel: BuildPanel
var path := "user://construction_%s.json" % Time.get_ticks_usec()
const BENCH := Vector2i(8, 2)
const FENCE := Vector2i(9, 2)
const GATE := Vector2i(10, 2)
const PLOT := Vector2i(8, 3)


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func refresh() -> void:
	world = get_tree().current_scene as FarmWorld
	building = world.get_node("Construction")
	panel = world.hud.get_node("BuildPanel")


func settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func key(code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	await settle()


func click(point: Vector2) -> void:
	await settle()
	var viewport := get_viewport()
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


func click_button(button: Button) -> void:
	await click(button.get_global_rect().get_center())


func place(cell: Vector2i) -> void:
	await click(building.get_global_transform_with_canvas() * BuildCatalog.center(cell))


func snapshot() -> Dictionary:
	return SaveManager.capture_state(world)


func write_data(data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh()
	await settle()
	check(building.structures.is_empty() and ItemDatabase.get_item("plank").icon != null, "New farm empty and plank registered")
	var start := snapshot()
	check(start["construction"] == [], "Current save starts with no constructions")
	check(not building.craft_planks()["ok"] and Inventory.get_amount("wood") == 20, "Workbench required for crafting")
	world.player.global_position = Vector2(408, 203)
	await key(KEY_B)
	check(panel.menu.visible and panel.craft.disabled, "Actual B opens building menu, craft locked")
	check(get_viewport().get_visible_rect().encloses(panel.menu.get_global_rect()), "Menu fits viewport")
	await click_button(panel.build_buttons["workbench"])
	check(building.selection == "workbench" and panel.placement.visible and not panel.menu.visible, "Actual choice opens placement")
	var energy := PlayerRest.energy
	await place(BENCH)
	check(building.structures.has(BENCH) and Inventory.get_amount("wood") == 12, "Mouse builds bench and charges eight wood")
	check(PlayerRest.energy == energy - 2 and building.structures[BENCH] is BuildPiece, "Build spends energy and creates real body")
	await place(BENCH)
	check(Inventory.get_amount("wood") == 12 and building.structures.size() == 1, "Duplicate cell rejected")
	check(not building.build_at("workbench", Vector2i(16, 7))["ok"], "House footprint blocked")
	check(not building.build_at("workbench", Vector2i(11, 9))["ok"], "Gate access blocked")
	check(not building.build_at("workbench", Vector2i(10, 4))["ok"], "Static crop fields blocked")
	check(not building.build_at("workbench", Vector2i(-1, 2))["ok"], "Outside map rejected")
	check(not building.build_at("workbench", Vector2i(20, 2))["ok"], "Remote build rejected")
	check(not building.build_at("workbench", BuildCatalog.cell_at(world.player.global_position + Vector2(0, 14)))["ok"], "Cannot build on player")
	check(not building.build_at("fence", FENCE)["ok"] and Inventory.get_amount("wood") == 12, "Cannot build with missing planks")
	var old_energy := PlayerRest.energy
	PlayerRest.energy = 0
	check(not building.build_at("workbench", FENCE)["ok"] and Inventory.get_amount("wood") == 12, "Exhausted player cannot buy a structure")
	PlayerRest.energy = old_energy
	await key(KEY_ESCAPE)
	check(not building.is_active() and not panel.placement.visible, "Escape cancels placement")
	# Actual E near bench opens crafting. Player can stand beside the bench.
	world.player.global_position = BuildCatalog.center(BENCH) + Vector2(0, 38)
	await settle()
	await key(KEY_E)
	check(panel.menu.visible and not panel.craft.disabled, "Actual E at workbench enables recipe")
	for i in range(4):
		await click_button(panel.craft)
	check(Inventory.get_amount("wood") == 4 and Inventory.get_amount("plank") == 8, "Four actual craft actions pay and produce exact totals")
	await click_button(panel.build_buttons["fence"])
	await key(KEY_R)
	check(building.vertical, "R rotates fence preview")
	world.player.global_position = Vector2(408, 203)
	await place(FENCE)
	check(building.structures.has(FENCE) and building.structures[FENCE].vertical and Inventory.get_amount("plank") == 6, "Rotated fence built for two planks")
	world.player.global_position = BuildCatalog.center(FENCE) + Vector2(36, -14)
	await settle()
	var collision := world.player.move_and_collide(Vector2(-72, 0))
	check(collision != null and collision.get_collider() == building.structures[FENCE], "Fence actually blocks player movement")
	world.player.global_position = Vector2(408, 203)
	await key(KEY_B)
	await key(KEY_B)
	await click_button(panel.build_buttons["gate"])
	await place(GATE)
	check(building.structures.has(GATE) and not building.structures[GATE].opened and building.structures[GATE].collision_layer == 5, "Gate built closed and solid")
	world.player.global_position = BuildCatalog.center(GATE) + Vector2(0, -52)
	await settle()
	collision = world.player.move_and_collide(Vector2(0, 72))
	check(collision != null and collision.get_collider() == building.structures[GATE], "Closed gate actually blocks movement")
	await key(KEY_ESCAPE)
	world.player.global_position = BuildCatalog.center(GATE) + Vector2(0, 27)
	await settle()
	await key(KEY_E)
	check(building.structures[GATE].opened and building.structures[GATE].collision_layer == 4, "Real E opens gate and removes movement collision")
	world.player.global_position = BuildCatalog.center(GATE) + Vector2(0, -52)
	await settle()
	collision = world.player.move_and_collide(Vector2(0, 72))
	check(collision == null, "Player walks through the open gate")
	world.player.global_position = BuildCatalog.center(GATE) - Vector2(0, 14)
	check(not building.toggle_gate(GATE)["ok"] and building.structures[GATE].opened, "Gate cannot close onto player")
	world.player.global_position = BuildCatalog.center(GATE) + Vector2(0, 27)
	check(building.toggle_gate(GATE)["ok"] and building.structures[GATE].collision_layer == 5, "Gate closes when clear")
	check(building.toggle_gate(GATE)["ok"], "Open gate for save")
	world.player.global_position = Vector2(408, 223)
	await key(KEY_B)
	await click_button(panel.build_buttons["plot"])
	await place(PLOT)
	check(building.structures.has(PLOT) and building.structures[PLOT] is FarmPlot and Inventory.get_amount("plank") == 0, "Player builds usable farm plot")
	await key(KEY_ESCAPE)
	var plot: FarmPlot = building.structures[PLOT]
	world.player.global_position = plot.global_position + Vector2(0, 34)
	await settle()
	Inventory.select_slot(1)
	await key(KEY_E)
	check(plot.soil_state == FarmPlot.SoilState.TILLED, "Real hoe tills built plot")
	Inventory.select_slot(4)
	await key(KEY_E)
	check(is_instance_valid(plot.current_crop) and plot.current_crop.harvest_item_id == "potato", "Real planting uses existing crop system")
	check(not building.remove_at(PLOT)["ok"], "Cannot demolish planted plot")
	Weather.current_weather = "Regn"
	Weather.current_temperature = 12.0
	GameTime.day += 1
	GameTime.total_day += 1
	Weather.weather_changed.emit("Regn", 12.0)
	check(plot.last_weather_day == GameTime.total_day and plot.current_crop.get_crop_age() == 1, "Built plot receives real weather and growth")
	var data := snapshot()
	var template := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	check(SaveManager.validate_state(data, template), "Valid built farm snapshot")
	check(SaveManager.save_game(path), "Save crafted materials, buildings and crop")
	var before_inventory := JSON.stringify(data["inventory"], "", true)
	var before_build := JSON.stringify(data["construction"], "", true)
	check(await SaveManager.load_game(path), "Reload developed farm")
	refresh()
	check(JSON.stringify(snapshot()["construction"], "", true) == before_build and JSON.stringify(snapshot()["inventory"], "", true) == before_inventory, "Exact buildings, crop, gate rotation/state and inventory round trip")
	check(building.structures[GATE].opened and building.structures[GATE].collision_layer == 4 and building.structures[FENCE].vertical, "Loaded physical state matches saved rotation and gate")
	plot = building.structures[PLOT]
	check(is_instance_valid(plot.current_crop) and plot.current_crop.get_crop_age() == 1, "Dynamic crop survives load")
	# Reject invalid construction data without changing the current scene.
	var invalid := data.duplicate(true)
	invalid["construction"].append(invalid["construction"][0])
	check(not SaveManager.validate_state(invalid, template), "Duplicate stored cell rejected")
	invalid = data.duplicate(true)
	invalid["construction"][0]["cell"] = [16, 7]
	check(not SaveManager.validate_state(invalid, template), "Construction on house rejected")
	invalid = data.duplicate(true)
	invalid["construction"][0]["kind"] = "unknown"
	check(not SaveManager.validate_state(invalid, template), "Unknown building rejected")
	invalid = data.duplicate(true)
	invalid["construction"][0]["opened"] = true
	check(not SaveManager.validate_state(invalid, template), "Only gates can open")
	invalid = data.duplicate(true)
	invalid["construction"][3]["plot"]["soil_moisture"] = 150
	check(not SaveManager.validate_state(invalid, template), "Dynamic plot state validated")
	invalid = data.duplicate(true)
	invalid["player_position"] = [408, 109]
	check(not SaveManager.validate_state(invalid, template), "Reject player overlapping solid saved structure")
	# Harvest already planted field and then remove it with refund.
	plot.current_crop.state = Crop.State.READY
	plot.current_crop.harvest()
	check(plot.current_crop == null and plot.soil_state == FarmPlot.SoilState.UNTILLED, "Built plot harvest resets soil")
	check(building.remove_at(PLOT)["ok"] and not building.structures.has(PLOT) and Inventory.get_amount("plank") == 1, "Remove empty field with partial refund")
	check(not building.remove_at(PLOT)["ok"], "Cannot duplicate refund")
	# Full bag: crafted output must fail without consuming wood.
	var original_slots := Inventory.slots.duplicate()
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("axe"), 1)
	Inventory.slots[0] = InventorySlot.new(ItemDatabase.get_item("wood"), 3)
	world.player.global_position = BuildCatalog.center(BENCH) + Vector2(0, 40)
	check(not building.craft_planks()["ok"] and Inventory.get_amount("wood") == 3, "Full hotbar refuses craft without payment")
	Inventory.slots[0] = InventorySlot.new(ItemDatabase.get_item("wood"), 2)
	check(building.craft_planks()["ok"] and Inventory.get_amount("plank") == 2 and Inventory.get_amount("wood") == 0, "Craft succeeds if payment frees a slot")
	Inventory.slots.assign(original_slots)
	Inventory.inventory_changed.emit()
	# Removing a fence from a full hotbar drops overflow rather than losing it.
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("axe"), 1)
	world.player.global_position = BuildCatalog.center(FENCE) + Vector2(0, 46)
	var drops_before := 0
	for child in world.get_children():
		if child is WorldItem:
			drops_before += 1
	check(building.remove_at(FENCE)["ok"], "Demolish with no free inventory")
	var refunded := false
	var drops_after := 0
	for child in world.get_children():
		if child is WorldItem:
			drops_after += 1
			refunded = refunded or (child.item_data.item_id == "plank" and child.amount == 1)
	check(refunded and drops_after == drops_before + 1, "Overflow refund appears as real collectible")
	Inventory.slots.assign(original_slots)
	Inventory.inventory_changed.emit()
	# Buildings cannot be bought or placed in the village or inside.
	world.restore_location(FarmWorld.VILLAGE, Vector2(390, 338))
	await key(KEY_B)
	check(not building.is_active() and not building.build_at("workbench", BENCH)["ok"], "Village cannot enter build mode")
	world.restore_location(FarmWorld.FARM, world.get_node("House").outside_spawn.global_position)
	check(world.get_node("House").toggle_door(), "Enter house")
	await key(KEY_B)
	check(not building.is_active() and not building.craft_planks()["ok"], "Indoor building and crafting blocked")
	var legacy := start.duplicate(true)
	legacy["version"] = 15
	legacy.erase("construction")
	legacy["house_equipment"]["cellar"] = true
	check(SaveManager.validate_state(legacy, template), "Version 15 still valid")
	write_data(legacy)
	check(await SaveManager.load_game(path), "Load old save")
	refresh()
	check(building.structures.is_empty() and HouseEquipment.has_equipment(HouseEquipment.CELLAR) and not HouseEquipment.has_equipment(HouseEquipment.RACK), "Legacy equipment ownership preserved exactly, no free construction")
	check(await SaveManager.start_new_game(), "New game after construction")
	refresh()
	check(building.structures.is_empty() and Inventory.get_amount("plank") == 0 and not building.is_active(), "New game clears constructions and materials")
	template.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("CONSTRUCTION TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
