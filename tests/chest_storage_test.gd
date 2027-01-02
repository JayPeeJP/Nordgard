extends Node

const A := Vector2i(8, 1)
const B := Vector2i(9, 1)
var checks := 0
var failures := 0
var world: FarmWorld
var construction: FarmConstruction
var chest: StorageChest
var other: StorageChest
var panel: ChestPanel
var path := "user://chest_storage_%s.json" % Time.get_ticks_usec()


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
	construction = world.get_node("Construction")
	panel = world.hud.chest_panel
	chest = construction.structures.get(A)
	other = construction.structures.get(B)


func settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func key(code: int) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
	await settle()


func click_point(point: Vector2) -> void:
	await settle()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion, true)
	await get_tree().process_frame
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	await settle()


func click(button: Button) -> void:
	await click_point(button.get_global_rect().get_center())


func at(target: StorageChest) -> void:
	world.restore_location(FarmWorld.FARM, target.global_position + Vector2(0, 30))
	await settle()


func entry(snapshot: Dictionary, cell: Vector2i) -> Dictionary:
	for e in snapshot["construction"]:
		if e["cell"] == [cell.x, cell.y]:
			return e
	return {}


func write_save(data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func run_tests() -> void:
	seed(2026)
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh()
	await settle()
	var template := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	check(construction.chests().is_empty() and Inventory.slots.size() == 10, "No free chests and ten permanent hotbar slots")
	var legacy := SaveManager.capture_state(world)
	legacy["version"] = 18
	check(SaveManager.validate_state(legacy, template), "Actual v18 save remains valid")
	Inventory.add_item("plank", 8)
	world.player.global_position = Vector2(408, 155)
	await settle()
	var build_panel: BuildPanel = world.hud.get_node("BuildPanel")
	await key(KEY_B)
	check(build_panel.menu.visible and get_viewport().get_visible_rect().encloses(build_panel.menu.get_global_rect()), "Seven choices fit the viewport")
	await click(build_panel.build_buttons["chest"])
	check(construction.selection == "chest", "Actual chest choice")
	await click_point(construction.get_global_transform_with_canvas() * BuildCatalog.center(A))
	chest = construction.structures.get(A)
	check(is_instance_valid(chest) and Inventory.get_amount("plank") == 4, "Actual paid chest construction")
	if chest == null:
		get_tree().quit(1)
		return
	await click_point(construction.get_global_transform_with_canvas() * BuildCatalog.center(B))
	other = construction.structures.get(B)
	check(is_instance_valid(other) and Inventory.get_amount("plank") == 0 and not construction.placement_status("chest", A)["ok"], "Independent second chest and no overlap")
	if other == null:
		get_tree().quit(1)
		return
	await key(KEY_ESCAPE)
	check(chest.occupied_count() == 0 and other.occupied_count() == 0, "Both chests start empty")
	await at(chest)
	check(not construction.remove_at(Vector2i(0, 0))["ok"], "Cannot demolish arbitrary cells")
	var collision := world.player.move_and_collide(Vector2(0, -40))
	check(collision != null and collision.get_collider() == chest, "Chest has solid collision")
	await at(chest)
	await key(KEY_E)
	check(panel.visible and panel.chest == chest and panel.hotbar_buttons.size() == 10 and panel.chest_buttons.size() == 16, "Actual E opens correct storage panel")
	check(get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "Storage panel fits game window")
	# Store materials, use keyboard selection, preserve total reserve.
	var wood_reserve: String = world.hud.wood_reserve_label.text
	await key(KEY_7)
	check(panel.from_hotbar and panel.selected_index == 6, "Hotbar keyboard selects source")
	await click(panel.move_one)
	check(chest.slots[0].amount == 1 and Inventory.get_amount("wood") == 19, "Deposit one actual wood")
	await click(panel.move_stack)
	check(chest.slots[0].amount == 20 and Inventory.get_amount("wood") == 0 and world.hud.wood_reserve_label.text == wood_reserve, "Deposit stack merges, frees slot, preserves total reserve")
	check(other.occupied_count() == 0, "Second chest is independent")
	check(not construction.remove_at(A)["ok"], "Nonempty chest cannot be demolished")
	# Move tools without losing or duplicating the selected tool.
	await click(panel.hotbar_buttons[0])
	await click(panel.move_stack)
	check(Inventory.get_amount("axe") == 0 and chest.slots[1].item.item_id == "axe", "Can store a tool")
	await click(panel.chest_buttons[1])
	await click(panel.move_stack)
	check(Inventory.get_amount("axe") == 1 and chest.slots[1] == null, "Can retrieve stored tool")
	await key(KEY_1)
	check(ToolManager.get_selected_tool() == ToolManager.Tool.AXE, "Tool restored to active shortcut")
	await click(panel.hotbar_buttons[0])
	await click(panel.reorder_button)
	await click(panel.hotbar_buttons[6])
	check(Inventory.slots[0] == null and Inventory.slots[6].item.item_id == "axe" and ToolManager.get_selected_tool() == ToolManager.Tool.NONE, "Reorder moves tool to empty physical shortcut")
	await key(KEY_7)
	check(ToolManager.get_selected_tool() == ToolManager.Tool.AXE, "New shortcut activates moved tool")
	await click(panel.reorder_button)
	await click(panel.hotbar_buttons[1])
	check(Inventory.slots[1].item.item_id == "axe" and Inventory.slots[6].item.item_id == "hoe" and ToolManager.get_selected_tool() == ToolManager.Tool.HOE, "Occupied hotbar slots swap without destroying tools")
	# Precisely aged batches in same source stack.
	var potato := ItemDatabase.get_item("potato")
	Inventory.slots[4] = InventorySlot.new(potato, 5, [{"amount": 2, "freshness": 10}, {"amount": 3, "freshness": potato.full_freshness()}])
	Inventory._notify_inventory_changed()
	var food_reserve: String = world.hud.food_reserve_label.text
	await click(panel.hotbar_buttons[4])
	await click(panel.move_stack)
	check(Inventory.slots[4] == null and chest.slots[1].food_batches[0]["freshness"] == 10 and chest.slots[1].amount == 5, "Deposit preserves exact old and fresh lots")
	check(world.hud.food_reserve_label.text == food_reserve, "Chest food included in total reserve")
	await click(panel.chest_buttons[1])
	await click(panel.reorder_button)
	await click(panel.chest_buttons[15])
	check(chest.slots[1] == null and chest.slots[15].amount == 5, "Reorder chest to last slot")
	await click(panel.move_one)
	check(chest.slots[15].amount == 4 and Inventory.get_amount("potato") == 1, "Withdraw one from exact chest slot")
	var oldest := -1
	for slot in Inventory.slots:
		if slot != null and slot.item.item_id == "potato":
			oldest = int(slot.food_batches[0]["freshness"])
	check(oldest == 10, "Oldest food transfers without refresh")
	# Capacity is per stack, not loose aggregate; partial transfer keeps remainder.
	var wood := ItemDatabase.get_item("wood")
	for i in range(StorageChest.CAPACITY):
		if chest.slots[i] == null:
			chest.slots[i] = InventorySlot.new(wood, wood.max_stack)
	chest.slots[0] = InventorySlot.new(wood, wood.max_stack - 2)
	Inventory.add_item("wood", 5)
	var wood_index := -1
	for i in range(Inventory.MAX_SLOTS):
		if Inventory.slots[i] != null and Inventory.slots[i].item.item_id == "wood":
			wood_index = i
			break
	chest.changed.emit()
	check(chest.transfer(true, wood_index, 5) == 2 and Inventory.get_amount("wood") == 3 and chest.slots[0].amount == wood.max_stack, "Partial deposit into full chest conserves stock")
	check(chest.transfer(true, wood_index, 5) == 0 and Inventory.get_amount("wood") == 3, "Full chest rejects remaining deposit")
	var original := Inventory.slots.duplicate()
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("axe"), 1)
	Inventory._notify_inventory_changed()
	check(chest.transfer(false, 0, 20) == 0 and chest.slots[0].amount == wood.max_stack, "Full hotbar rejects withdrawal without losing items")
	Inventory.slots.assign(original)
	Inventory._notify_inventory_changed()
	check(chest.transfer(false, -1, 1) == 0 and chest.transfer(false, 16, 1) == 0 and chest.transfer(false, 0, -1) == 0, "Invalid requests do not mutate either inventory")
	await key(KEY_ESCAPE)
	check(not panel.visible, "Esc closes storage")
	await at(other)
	await key(KEY_E)
	check(panel.visible and panel.chest == other and other.occupied_count() == 0, "Second chest opens its own contents")
	world.restore_location(FarmWorld.VILLAGE, Vector2(100, 100))
	await settle()
	check(not panel.visible and chest.transfer(false, 0, 1) == 0, "Map travel closes panel and prevents remote transfer")
	GameTime.advance_minute()
	GameTime.advance_minute()
	GameTime.advance_minute()
	check(chest.slots[15].amount == 3 and chest.slots[15].food_batches[0]["freshness"] == potato.full_freshness() - 3 * ItemData.CARRIED_DECAY, "Food ages and spoils while player is away")
	var saved_food: String = world.hud.food_reserve_label.text
	var saved_wood: String = world.hud.wood_reserve_label.text
	var live := SaveManager.capture_state(world)
	check(live["version"] == SaveManager.SAVE_VERSION and SaveManager.validate_state(live, template), "Valid v19 chest save")
	check(SaveManager.save_game(path), "Save while away")
	check(await SaveManager.load_game(path), "Load actual chest save")
	refresh()
	check(world.location == FarmWorld.VILLAGE and not panel.visible and other.occupied_count() == 0, "Location, independent empty chest and closed UI restored")
	check(JSON.stringify(chest.capture_storage()) == JSON.stringify(entry(live, A)["storage"]), "Exact slot contents, order, and freshness restored")
	check(world.hud.food_reserve_label.text == saved_food and world.hud.wood_reserve_label.text == saved_wood, "Total reserves restored with storage")
	var invalid := live.duplicate(true)
	entry(invalid, A)["storage"].pop_back()
	check(not SaveManager.validate_state(invalid, template), "Reject incorrect number of slots")
	invalid = live.duplicate(true)
	entry(invalid, A)["storage"][0]["amount"] = wood.max_stack + 1
	check(not SaveManager.validate_state(invalid, template), "Reject oversized stack")
	invalid = live.duplicate(true)
	entry(invalid, A)["storage"][15]["food_batches"][0]["amount"] = 99
	check(not SaveManager.validate_state(invalid, template), "Reject invalid freshness lots")
	invalid = live.duplicate(true)
	entry(invalid, A)["storage"][0]["item_id"] = "unknown"
	check(not SaveManager.validate_state(invalid, template), "Reject unknown item")
	invalid = live.duplicate(true)
	invalid["version"] = 18
	check(not SaveManager.validate_state(invalid, template), "Reject pre-v19 chest")
	await at(other)
	await key(KEY_E)
	await key(KEY_B)
	check(not panel.visible and world.hud.get_node("BuildPanel").menu.visible, "B closes storage and opens construction")
	await key(KEY_ESCAPE)
	check(construction.remove_at(B)["ok"] and not construction.structures.has(B), "Empty chest can be demolished")
	await at(chest)
	await key(KEY_E)
	world.player.global_position = Vector2(800, 450)
	await settle()
	check(not panel.visible, "Walking away closes panel")
	write_save(legacy)
	check(await SaveManager.load_game(path), "Load authentic v18 save")
	refresh()
	check(construction.chests().is_empty() and Inventory.slots.size() == 10, "Old saves preserve hotbar without granting chests")
	check(await SaveManager.start_new_game(), "Start fresh")
	refresh()
	check(construction.chests().is_empty(), "Fresh game has no stale storage")
	template.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("CHEST STORAGE TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
