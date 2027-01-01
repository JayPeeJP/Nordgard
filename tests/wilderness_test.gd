extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var fish: WildSite
var berries: WildSite
var hunt: WildSite
var path := "user://wilderness_%s.json" % Time.get_ticks_usec()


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
	fish = world.get_node("Wilderness/Fish")
	berries = world.get_node("Wilderness/Berries")
	hunt = world.get_node("Wilderness/Hunt")


func settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func key(code: int) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
	await settle()


func click(control: Control) -> void:
	var point := control.get_global_rect().get_center()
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


func at(node: Node2D, offset := Vector2(0, 30)) -> void:
	world.player.global_position = node.global_position + offset
	await settle()


func select_item(id: String) -> bool:
	for i in range(Inventory.MAX_SLOTS):
		var slot := Inventory.slots[i]
		if slot != null and slot.item.item_id == id:
			Inventory.select_slot(i)
			return true
	return false


func time_minutes() -> int:
	return (GameTime.total_day - 1) * 1440 + GameTime.hour * 60 + GameTime.minute


func set_weather(weather: String, temperature: float) -> void:
	Weather.current_weather = weather
	Weather.current_temperature = temperature
	Weather.target_temperature = temperature
	Weather.weather_days_remaining = 2
	Weather.weather_changed.emit(weather, temperature)


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh()
	await settle()
	check(world.location == FarmWorld.FARM, "Starts at farm")
	for id in ["fishing_rod", "hunting_gear", "wild_berries", "raw_fish", "raw_game", "cooked_fish", "cooked_game", "dried_fish", "dried_game"]:
		check(ItemDatabase.get_item(id).icon != null, "%s icon exists" % id)
	var building: FarmConstruction = world.get_node("Construction")
	var panel: BuildPanel = world.hud.get_node("BuildPanel")
	check(not building.craft_item("fishing_rod")["ok"], "Fishing gear requires a workbench")
	world.player.global_position = Vector2(408, 203)
	check(building.build_at("workbench", Vector2i(8, 2))["ok"], "Construct workbench")
	world.player.global_position = BuildCatalog.center(Vector2i(8, 2)) + Vector2(0, 38)
	await settle()
	await key(KEY_E)
	check(panel.menu.visible and panel.recipe_selection.item_count == 3, "Actual E opens all three recipes")
	check(get_viewport().get_visible_rect().encloses(panel.menu.get_global_rect()), "Extended menu fits viewport")
	await click(panel.craft)
	await click(panel.craft)
	check(Inventory.get_amount("plank") == 4, "Plank crafting retained")
	panel.recipe_selection.select(1)
	panel.recipe_selection.item_selected.emit(1)
	await click(panel.craft)
	check(Inventory.get_amount("fishing_rod") == 1 and Inventory.get_amount("wood") == 5, "Fishing rod recipe paid")
	panel.recipe_selection.select(2)
	panel.recipe_selection.item_selected.emit(2)
	await click(panel.craft)
	check(Inventory.get_amount("hunting_gear") == 1 and Inventory.get_amount("plank") == 1, "Hunting gear recipe paid")
	await key(KEY_ESCAPE)
	check(not world.try_travel(world.get_node("WildernessGate")), "Cannot travel remotely")
	var legacy := SaveManager.capture_state(world)
	legacy["version"] = 16
	legacy.erase("wilderness")
	# Simulate an old v16 farm (without v17-only items).
	for i in range(Inventory.MAX_SLOTS):
		var entry = legacy["inventory"]["slots"][i]
		if entry != null and entry["item_id"] in ["fishing_rod", "hunting_gear"]:
			legacy["inventory"]["slots"][i] = null
	var template := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	check(SaveManager.validate_state(legacy, template), "Version 16 build save migrates")
	await at(world.get_node("WildernessGate"), Vector2(33, 0))
	await key(KEY_E)
	check(world.location == FarmWorld.WILDERNESS and world.hud.location_label.text == "Sted: Utmarka", "Actual E travels to wilderness")
	check((get_viewport().get_canvas_transform() * FarmWorld.WILDERNESS_ORIGIN).is_equal_approx(Vector2.ZERO), "Camera moved to wilderness")
	check(not world.hud.build_button.visible and not building.can_act(), "No farm construction in wilderness")
	await key(KEY_B)
	check(not panel.menu.visible, "B cannot build in wilderness")
	check(not world.try_travel(world.get_node("Village/FarmGate")), "Cannot bypass travel routes")
	# Free space for catches; the previous recipe payments were checked.
	Inventory.remove_item("plank", 1)
	Inventory.remove_item("carrot", Inventory.get_amount("carrot"))
	set_weather("Klart", 12.0)
	await at(berries)
	await key(KEY_E)
	check(Inventory.get_amount("wild_berries") == 0 and berries.remaining() == 0, "No spring berries")
	await at(fish, Vector2(0, 32))
	select_item("axe")
	var before := time_minutes()
	await key(KEY_E)
	check(Inventory.get_amount("raw_fish") == 0 and time_minutes() == before and fish.remaining() == 3, "Wrong tool does not spend time or quota")
	check(select_item("fishing_rod") and ToolManager.get_selected_tool() == ToolManager.Tool.FISHING_ROD, "New tool selection")
	var energy := PlayerRest.energy
	await key(KEY_E)
	check(Inventory.get_amount("raw_fish") == 2 and fish.remaining() == 2, "Actual E catches fish and spends one attempt")
	check(time_minutes() == before + 35 and PlayerRest.energy < energy, "Time and energy costs")
	check(not ItemDatabase.get_item("raw_fish").is_edible() and not ItemDatabase.get_item("raw_game").is_edible(), "Raw catches cannot be eaten")
	select_item("raw_fish")
	await key(KEY_F)
	check(Inventory.get_amount("raw_fish") == 2, "F rejects raw fish")
	select_item("fishing_rod")
	set_weather("Regn", 12.0)
	await key(KEY_E)
	check(Inventory.get_amount("raw_fish") == 3 and fish.remaining() == 0, "Rain reduces fishing limit and yield")
	before = time_minutes()
	await key(KEY_E)
	check(time_minutes() == before and Inventory.get_amount("raw_fish") == 3, "No unlimited fishing")
	set_weather("Klart", 12.0)
	# One remaining attempt after clearing weather, but an exhausted player cannot use it.
	PlayerRest.energy = 0.0
	await key(KEY_E)
	check(fish.remaining() == 1 and time_minutes() == before, "Exhaustion rejects action")
	PlayerRest.energy = 100.0
	await at(hunt)
	select_item("hunting_gear")
	await key(KEY_E)
	check(Inventory.get_amount("raw_game") == 1 and hunt.remaining() == 1, "Actual E hunting grants game")
	set_weather("Storm", 9.0)
	before = time_minutes()
	await key(KEY_E)
	check(hunt.remaining() == 0 and time_minutes() == before, "Storm closes hunting and fishing")
	set_weather("Klart", 12.0)
	check(hunt.remaining() == 1, "Weather reopening cannot reset spent quota")
	# All mutable state, map and quotas persist.
	var snapshot := SaveManager.capture_state(world)
	check(snapshot["wilderness"]["fish"]["used"] == 2 and snapshot["wilderness"]["hunt"]["used"] == 1, "Quotas saved")
	check(SaveManager.validate_state(snapshot, template), "Current wilderness snapshot validates")
	check(SaveManager.save_game(path), "Save in wilderness")
	check(await SaveManager.load_game(path), "Load in wilderness")
	refresh()
	check(world.location == FarmWorld.WILDERNESS and fish.remaining() == 1 and hunt.remaining() == 1 and Inventory.get_amount("raw_fish") == 3, "Exact map, catch and daily quotas restored")
	var malformed := snapshot.duplicate(true)
	malformed["wilderness"]["fish"]["used"] = 4
	check(not SaveManager.validate_state(malformed, template), "Reject excessive fishing quota")
	malformed = snapshot.duplicate(true)
	malformed["wilderness"]["berries"]["day"] = GameTime.total_day
	check(not SaveManager.validate_state(malformed, template), "Reject noncanonical empty quota")
	malformed = snapshot.duplicate(true)
	malformed.erase("wilderness")
	check(not SaveManager.validate_state(malformed, template), "Reject missing current wilderness state")
	# Full inventory does not spend any quota or time.
	var original := Inventory.slots.duplicate()
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("axe"), 1)
	Inventory.slots[0] = InventorySlot.new(ItemDatabase.get_item("fishing_rod"), 1)
	Inventory.select_slot(0)
	await at(fish, Vector2(0, 32))
	before = time_minutes()
	await key(KEY_E)
	check(fish.remaining() == 1 and time_minutes() == before, "Full hotbar rejects action without cost")
	Inventory.slots.assign(original)
	Inventory.inventory_changed.emit()
	# Calendar passes normally while the player is away.
	GameTime.advance_day()
	set_weather("Klart", 12.0)
	check(fish.remaining() == 3 and hunt.remaining() == 2, "New day resets quotas")
	GameTime.day = GameTime.days_per_season + 1
	GameTime.total_day = GameTime.day
	set_weather("Klart", 18.0)
	await at(berries)
	# Clear raw meat for one berry stack.
	Inventory.remove_item("raw_game", Inventory.get_amount("raw_game"))
	await key(KEY_E)
	check(Inventory.get_amount("wild_berries") == 3 and berries.remaining() == 1, "Summer produces berries without a tool")
	select_item("wild_berries")
	PlayerVitals.satiety = 55.0
	var satiety := PlayerVitals.satiety
	await key(KEY_F)
	check(Inventory.get_amount("wild_berries") == 2 and PlayerVitals.satiety > satiety, "Berries edible with F")
	GameTime.day = GameTime.days_per_season * 3 + 1
	GameTime.total_day = GameTime.day
	set_weather("Snø", -10.0)
	check(fish.daily_limit() == 0 and berries.daily_limit() == 0 and hunt.daily_limit() == 1, "Winter closes berries and fishing, limits hunting")
	set_weather("Snøstorm", -15.0)
	check(hunt.daily_limit() == 0, "Blizzard closes hunting")
	# Back to farm and cook using the existing stove and fuel mechanics.
	await at(world.get_node("Wilderness/FarmGate"), Vector2(35, 0))
	await key(KEY_E)
	check(world.location == FarmWorld.FARM and world.hud.build_button.visible, "Actual E returns to farm")
	var house: FarmHouse = world.get_node("House")
	world.player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter farmhouse")
	await at(house.get_node("Interior/Stove"), Vector2(-25, 0))
	select_item("raw_fish")
	before = time_minutes()
	await key(KEY_E)
	check(Inventory.get_amount("raw_fish") == 3 and time_minutes() == before, "Cold stove cannot cook")
	select_item("wood")
	await key(KEY_E)
	check(HouseClimate.is_burning(), "Existing stove still accepts wood")
	select_item("raw_fish")
	var old_freshness := int(Inventory.get_selected_slot().peek_batches(1)[0]["freshness"])
	var old_fuel := HouseClimate.fuel_minutes
	before = time_minutes()
	# Free one slot to receive cooked fish.
	Inventory.remove_item("wild_berries", Inventory.get_amount("wild_berries"))
	await key(KEY_E)
	check(Inventory.get_amount("cooked_fish") == 1 and Inventory.get_amount("raw_fish") == 2, "Actual E cooks selected fish")
	check(time_minutes() == before + HouseClimate.COOKING_MINUTES and HouseClimate.fuel_minutes == old_fuel - HouseClimate.COOKING_MINUTES, "Cooking advances time and consumes oven fuel")
	select_item("cooked_fish")
	var cooked_freshness := int(Inventory.get_selected_slot().peek_batches(1)[0]["freshness"])
	check(float(cooked_freshness) / ItemDatabase.get_item("cooked_fish").full_freshness() <= float(old_freshness) / ItemDatabase.get_item("raw_fish").full_freshness(), "Cooking does not reset relative age")
	PlayerVitals.satiety = 50.0
	await key(KEY_F)
	check(Inventory.get_amount("cooked_fish") == 0, "Cooked fish edible")
	check(Inventory.add_item("raw_game", 1) == 0, "Space for raw game")
	select_item("raw_game")
	await key(KEY_E)
	check(Inventory.get_amount("raw_game") == 0 and Inventory.get_amount("cooked_game") == 1, "Game cooks on stove")
	# Existing purchasable drying rack supports the new recipes.
	HouseEquipment.restore_state({HouseEquipment.RACK: true, HouseEquipment.CELLAR: true})
	select_item("raw_fish")
	check(FoodPreservation.start_selected(1) == 1, "Raw fish fits drying rack")
	HouseClimate.fuel_minutes = FoodPreservation.REQUIRED_HEAT_MINUTES
	for i in range(FoodPreservation.REQUIRED_HEAT_MINUTES):
		GameTime.advance_minute()
	check(FoodPreservation.is_ready() and FoodPreservation.contents.item.item_id == "dried_fish", "Fish dries with real stove and timer")
	check(ItemDatabase.get_item("dried_game").is_edible() and ItemDatabase.get_item("dried_game").shelf_life_days > ItemDatabase.get_item("cooked_game").shelf_life_days, "Dried game is long lasting food")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	check(await SaveManager.load_game(path), "Load actual v16 save")
	refresh()
	check(world.get_node("Construction").structures.size() == 1 and fish.last_day == 0 and hunt.last_day == 0, "Migration preserves building and initializes quotas")
	check(await SaveManager.start_new_game(), "New game after wilderness")
	refresh()
	check(world.location == FarmWorld.FARM and fish.last_day == 0 and Inventory.get_amount("hunting_gear") == 0, "Fresh game resets wilderness and equipment")
	template.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("WILDERNESS TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
