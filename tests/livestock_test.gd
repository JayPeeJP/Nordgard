extends Node

const BENCH := Vector2i(8, 2)
const COOP := Vector2i(9, 2)
const BARN := Vector2i(11, 1)
const ID := "ingeborg"
var checks := 0
var failures := 0
var world: FarmWorld
var building: FarmConstruction
var market: LivestockMarket
var coop: LivestockPen
var barn: LivestockPen
var resident: VillageResident
var panel: ResidentDialogue
var animal_panel: LivestockPanel
var path := "user://livestock_%s.json" % Time.get_ticks_usec()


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
	market = world.get_node("LivestockMarket")
	resident = world.get_node("Village/Residents/Ingeborg")
	panel = world.hud.resident_dialogue
	animal_panel = world.hud.livestock_panel
	coop = building.structures.get(COOP) as LivestockPen
	barn = building.structures.get(BARN) as LivestockPen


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


func select_item(id: String) -> bool:
	for i in range(Inventory.MAX_SLOTS):
		var slot := Inventory.slots[i]
		if slot != null and slot.item.item_id == id:
			Inventory.select_slot(i)
			return true
	return false


func set_weather(weather: String, temperature: float) -> void:
	Weather.current_weather = weather
	Weather.current_temperature = temperature
	Weather.target_temperature = temperature
	Weather.weather_days_remaining = 2
	Weather.weather_changed.emit(weather, temperature)


func day(weather: String = "Klart", temperature: float = 14.0) -> void:
	set_weather(weather, temperature)
	GameTime.advance_day()
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)


func visit_seller() -> void:
	GameTime.hour = 8
	GameTime.minute = 0
	GameTime.time_changed.emit(GameTime.day, 8, 0)
	world.restore_location(FarmWorld.VILLAGE, resident.global_position - FarmWorld.VILLAGE_ORIGIN + Vector2(0, 25))
	await settle()


func at_pen(pen: LivestockPen) -> void:
	if world.location != FarmWorld.FARM:
		world.restore_location(FarmWorld.FARM, Vector2(408, 203))
	world.player.global_position = pen.global_position + Vector2(0, BuildCatalog.collision_size(pen.kind, false).y * 0.5 + 15)
	await settle()


func state_entry(data: Dictionary, kind: String) -> Dictionary:
	for entry in data["construction"]:
		if entry["kind"] == kind:
			return entry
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
	check(building.pens().is_empty() and not world.hud.livestock_summary.visible, "Fresh farm has no free animals or houses")
	for id in ["oats", "hay", "egg", "wool"]:
		check(ItemDatabase.get_item(id).icon != null, "Item registered with icon: " + id)
	check(not market.buy(resident, "hen")["ok"], "No remote animal orders")
	await visit_seller()
	await key(KEY_E)
	check(panel.visible, "Actual E opens landhandler")
	await click(panel.livestock_tab)
	check(panel.page == ResidentDialogue.Page.LIVESTOCK and panel.choice_buttons.size() == 5, "Actual livestock tab exposes all five offers")
	check(panel.choice_buttons[0].disabled and panel.choice_buttons[1].disabled, "Housing required before buying animals")
	check(get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "Trader dialogue fits viewport")
	await key(KEY_ESCAPE)
	world.restore_location(FarmWorld.FARM, Vector2(408, 203))
	Inventory.remove_item("potato", 5)
	Inventory.remove_item("carrot", 15)
	check(Inventory.add_item("wood", 35) == 0 and Inventory.add_item("plank", 40) == 0, "Test supplies fit actual hotbar")
	check(building.build_at("workbench", BENCH)["ok"], "Existing workbench built")
	var legacy := SaveManager.capture_state(world)
	legacy["version"] = 17
	legacy.erase("livestock_market")
	legacy["wilderness"].erase("hay")
	var template := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	check(SaveManager.validate_state(legacy, template), "True v17 construction and wilderness save still validates")
	var planks := Inventory.get_amount("plank")
	var build_panel: BuildPanel = world.hud.get_node("BuildPanel")
	await key(KEY_B)
	check(build_panel.menu.visible and get_viewport().get_visible_rect().encloses(build_panel.menu.get_global_rect()), "Extended building menu fits viewport")
	await click(build_panel.build_buttons["coop"])
	check(building.selection == "coop", "Actual coop choice selects placement")
	await click_point(building.get_global_transform_with_canvas() * BuildCatalog.center(COOP))
	coop = building.structures.get(COOP)
	check(is_instance_valid(coop) and coop.animals.is_empty() and Inventory.get_amount("plank") == planks - 6, "Mouse creates paid empty coop")
	if coop == null:
		push_error(str(building.placement_status("coop", COOP)))
		get_tree().quit(1)
		return
	await key(KEY_ESCAPE)
	world.player.global_position = Vector2(516, 190)
	await key(KEY_B)
	await click(build_panel.build_buttons["barn"])
	check(building.selection == "barn", "Actual barn choice selects placement")
	await click_point(building.get_global_transform_with_canvas() * BuildCatalog.center(BARN))
	barn = building.structures.get(BARN)
	check(is_instance_valid(barn) and barn.animals.is_empty() and Inventory.get_amount("plank") == planks - 18, "Mouse builds 2x2 paid barn")
	if barn == null:
		push_error(str(building.placement_status("barn", BARN)))
		get_tree().quit(1)
		return
	await key(KEY_ESCAPE)
	check(building.anchor_at(BARN + Vector2i.ONE) == BARN and not building.placement_status("fence", BARN + Vector2i.ONE)["ok"], "All four barn cells reserved")
	check(not building.placement_status("barn", Vector2i(22, 11))["ok"], "Large barn cannot extend off farm")
	check(world.hud.livestock_summary.visible, "Livestock overview appears after building")
	# Test physical barrier from below.
	world.player.global_position = barn.global_position + Vector2(0, 80)
	await settle()
	var collision := world.player.move_and_collide(Vector2(0, -70))
	check(collision != null and collision.get_collider() == barn, "Barn has real collision")
	await visit_seller()
	await key(KEY_E)
	await click(panel.livestock_tab)
	var wood_before := Inventory.get_amount("wood")
	var npc_wood := VillageSocial.stock_amount(ID, "wood")
	await click(panel.choice_buttons[0])
	check(coop.animals.size() == 1 and Inventory.get_amount("wood") == wood_before - 5 and VillageSocial.stock_amount(ID, "wood") == npc_wood + 5, "Actual trader purchase delivers hen and pays NPC")
	await click(panel.choice_buttons[0])
	check(coop.animals.size() == 2 and market.remaining("hen") == 0 and panel.choice_buttons[0].disabled, "Second hen and saved daily order cap")
	check(not market.buy(resident, "hen")["ok"], "Cannot exceed daily hen cap")
	await click(panel.choice_buttons[1])
	check(barn.animals.size() == 1 and market.remaining("sheep") == 0, "Actual sheep purchase delivered to barn")
	await click(panel.choice_buttons[2])
	check(Inventory.get_amount("oats") == 8, "Actual purchase of oats")
	check(market.buy(resident, "hay")["ok"] and Inventory.get_amount("hay") == 8, "Winter feed can be purchased")
	await key(KEY_ESCAPE)
	# Use existing crop interaction for new grain.
	world.restore_location(FarmWorld.FARM, Vector2(501, 265))
	var plot: FarmPlot = world.get_node("FarmPlot")
	world.player.global_position = plot.global_position + Vector2(0, 28)
	await settle()
	select_item("hoe")
	await key(KEY_E)
	select_item("oats")
	await key(KEY_E)
	check(is_instance_valid(plot.current_crop) and plot.current_crop.harvest_item_id == "oats" and Inventory.get_amount("oats") == 7, "Actual planting uses one oat seed")
	# Switch to sufficient saved feeding stock for the daily simulation.
	Inventory.add_item("oats", 25)
	Inventory.add_item("hay", 32)
	await at_pen(coop)
	select_item("axe")
	await key(KEY_E)
	check(animal_panel.visible and animal_panel.pen == coop, "Actual E opens coop care panel")
	check(get_viewport().get_visible_rect().encloses(animal_panel.get_global_rect()), "Care panel fits viewport")
	check(animal_panel.water_button.disabled, "Watering requires selected watering can")
	var feed_before := Inventory.get_amount("oats")
	await click(animal_panel.feed_batch)
	check(coop.feed == 10 and Inventory.get_amount("oats") == feed_before - 10, "Actual feed transfer to coop")
	await click(animal_panel.feed_all)
	check(coop.feed == feed_before and Inventory.get_amount("oats") == 0, "Store whole bag of remaining grain")
	select_item("watering_can")
	await settle()
	await click(animal_panel.water_button)
	check(coop.water == 9 and animal_panel.water_button.disabled, "Actual watering fills bounded trough")
	var insulation_planks := Inventory.get_amount("plank")
	await click(animal_panel.insulation_button)
	check(coop.insulated and Inventory.get_amount("plank") == insulation_planks - 4, "Actual winter insulation paid once")
	check(not coop.upgrade_insulation()["ok"], "Cannot pay twice to insulate")
	await key(KEY_ESCAPE)
	check(not building.remove_at(COOP)["ok"], "Cannot demolish occupied coop")
	await at_pen(barn)
	await key(KEY_E)
	check(animal_panel.pen == barn and animal_panel.visible, "Actual E opens barn with larger collision")
	await click(animal_panel.feed_batch)
	check(barn.feed == 10, "Sheep store hay")
	await click(animal_panel.feed_all)
	check(barn.feed == 40 and Inventory.get_amount("hay") == 0, "Store winter reserve")
	await click(animal_panel.water_button)
	check(barn.water == 6, "Sheep trough capacity")
	await click(animal_panel.insulation_button)
	check(barn.insulated, "Barn insulated")
	await key(KEY_ESCAPE)
	check(not building.remove_at(BARN + Vector2i.ONE)["ok"], "Cannot demolish occupied barn by secondary tile")
	# Daily processing persists while away. Sheep graze outside winter.
	var initial_feed := coop.feed
	var sheep_feed := barn.feed
	await visit_seller()
	day()
	check(coop.feed == initial_feed - 2 and coop.water == 7 and coop.product_amount() == 2, "Two well-tended hens produce and consume daily while away")
	check(barn.feed == sheep_feed and barn.water == 5 and barn.animals[0]["progress"] == 1, "Mild spring grazing, sheep progresses")
	var prior := coop.capture_livestock()
	Weather.weather_changed.emit("Klart", 14.0)
	GameTime.day_changed.emit(GameTime.day)
	check(coop.capture_livestock() == prior, "Duplicate day/weather signals cannot duplicate production")
	check(market.remaining("hen") == 2, "Market daily quota resets")
	check(market.buy(resident, "hen")["ok"] and coop.animals.size() == 3, "New day permits filling remaining hen slot")
	check(not market.buy(resident, "hen")["ok"], "Full housing blocks order")
	# Save actual v18 from village with animals, supplies, market use and products.
	var live := SaveManager.capture_state(world)
	check(SaveManager.validate_state(live, template), "Current livestock snapshot validates")
	check(SaveManager.save_game(path), "Save livestock farm while away")
	check(await SaveManager.load_game(path), "Load livestock save")
	refresh()
	check(world.location == FarmWorld.VILLAGE and coop != null and barn != null and coop.animals.size() == 3 and barn.animals.size() == 1, "Exact location, purchased animals and structures restored")
	check(JSON.stringify(state_entry(SaveManager.capture_state(world), "coop")["livestock"], "", true) == JSON.stringify(state_entry(live, "coop")["livestock"], "", true), "Exact individual health, feed, products, IDs and insulation")
	check(market.remaining("hen") == 1 and building.anchor_at(BARN + Vector2i.ONE) == BARN, "Market quota and footprint survive reload")
	var invalid := live.duplicate(true)
	state_entry(invalid, "coop")["livestock"]["feed"] = 999
	check(not SaveManager.validate_state(invalid, template), "Reject invalid pen feed")
	invalid = live.duplicate(true)
	state_entry(invalid, "coop")["livestock"]["animals"][1]["id"] = 1
	check(not SaveManager.validate_state(invalid, template), "Reject duplicate animal identity")
	invalid = live.duplicate(true)
	state_entry(invalid, "coop")["livestock"]["animals"][0]["health"] = 0
	check(not SaveManager.validate_state(invalid, template), "Reject living animal with zero health")
	invalid = live.duplicate(true)
	state_entry(invalid, "coop")["livestock"]["products"]["item_id"] = "raw_game"
	check(not SaveManager.validate_state(invalid, template), "Reject wrong product")
	invalid = live.duplicate(true)
	state_entry(invalid, "coop")["livestock"]["animals"][0]["progress"] = 2
	check(not SaveManager.validate_state(invalid, template), "Reject invalid progress")
	invalid = live.duplicate(true)
	invalid["livestock_market"]["used"]["hen"] = 3
	check(not SaveManager.validate_state(invalid, template), "Reject market quota overflow")
	invalid = live.duplicate(true)
	invalid["construction"].append({"kind": "fence", "cell": [BARN.x + 1, BARN.y + 1], "vertical": false, "opened": false})
	check(not SaveManager.validate_state(invalid, template), "Reject overlapping multi-cell construct in save")
	invalid = live.duplicate(true)
	invalid["wilderness"].erase("hay")
	check(not SaveManager.validate_state(invalid, template), "v18 requires hay quota")
	# Collect eggs with exact freshness, and eat using normal keyboard input.
	await at_pen(coop)
	await key(KEY_E)
	var freshness := int(coop.products.peek_batches(1)[0]["freshness"])
	var original_slots := Inventory.slots.duplicate()
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("axe"), 1)
	Inventory.inventory_changed.emit()
	check(not coop.collect_products()["ok"] and coop.product_amount() == 2, "Full hotbar cannot lose eggs")
	Inventory.slots.assign(original_slots)
	Inventory.inventory_changed.emit()
	await click(animal_panel.collect_button)
	check(Inventory.get_amount("egg") == 2 and coop.product_amount() == 0, "Collect real eggs")
	select_item("egg")
	check(int(Inventory.get_selected_slot().peek_batches(1)[0]["freshness"]) == freshness, "Collection preserves egg age")
	await key(KEY_ESCAPE)
	PlayerVitals.satiety = 45.0
	await key(KEY_F)
	check(Inventory.get_amount("egg") == 1 and PlayerVitals.satiety > 45.0, "Eggs edible through F")
	# An almost-spoiled fixture proves the minute clock ages uncollected eggs.
	coop.products = InventorySlot.new(ItemDatabase.get_item("egg"), 1, [{"amount": 1, "freshness": ItemData.CARRIED_DECAY}])
	GameTime.advance_minute()
	check(coop.products == null, "Uncollected eggs spoil on the actual minute signal")
	# A complete wool cycle, with daily water top-up.
	for i in range(4):
		await at_pen(barn)
		select_item("watering_can")
		barn.fill_water()
		await at_pen(coop)
		coop.fill_water()
		day()
	check(barn.product_amount() == 2, "Five cared-for days produce wool")
	await at_pen(barn)
	check(barn.collect_products()["ok"] and Inventory.get_amount("wool") == 2, "Collect wool into hotbar")
	await visit_seller()
	var old_wood := Inventory.get_amount("wood")
	check(market.buy(resident, "sell_wool")["ok"] and Inventory.get_amount("wood") == old_wood + 5 and VillageSocial.stock_amount(ID, "wool") == 2, "Wool sold to real village stock")
	check(SaveManager.validate_state(SaveManager.capture_state(world), template), "Village wool stock is valid in current saves")
	# Harvest matured oats using the actual Crop mechanism; re-tilling preserved.
	plot = world.get_node("FarmPlot")
	for i in range(5):
		await at_pen(coop)
		select_item("watering_can")
		coop.fill_water()
		await at_pen(barn)
		barn.fill_water()
		day("Klart", 14.0)
	check(plot.current_crop != null and plot.current_crop.state in [Crop.State.READY, Crop.State.OVERRIPE], "Grain ripens using normal daily crop simulation")
	world.restore_location(FarmWorld.FARM, plot.global_position + Vector2(0, 30))
	select_item("axe")
	await settle()
	await key(KEY_E)
	check(Inventory.get_amount("oats") > 0 and plot.soil_state == FarmPlot.SoilState.UNTILLED, "Actual oat harvest and hoe reset")
	await at_pen(coop)
	coop.deposit_feed(999)
	select_item("watering_can")
	coop.fill_water()
	# Hay is a seasonal gathering activity, not an unlimited winter source.
	var hay_site: WildSite = world.get_node("Wilderness/Hay")
	check(hay_site.daily_limit() == 0, "No hay harvest in spring")
	GameTime.day = GameTime.days_per_season
	GameTime.total_day = GameTime.day
	day("Klart", 18.0)
	set_weather("Klart", 18.0)
	world.restore_location(FarmWorld.WILDERNESS, hay_site.position + Vector2(0, 30))
	await settle()
	await key(KEY_E)
	check(Inventory.get_amount("hay") == 8 and hay_site.remaining() == 1, "Actual summer hay harvest")
	set_weather("Regn", 16.0)
	check(hay_site.daily_limit() == 0, "Rain prevents hay gathering")
	set_weather("Klart", 16.0)
	check(hay_site.remaining() == 1, "Weather cannot reset hay quota")
	var hay_save := SaveManager.capture_state(world)
	check(hay_save["wilderness"]["hay"]["used"] == 1 and SaveManager.validate_state(hay_save, template), "Hay quota included in a valid save")
	# Use actual daily simulation in winter: sheep no longer graze.
	GameTime.day = GameTime.days_per_season * 3 + 2
	GameTime.total_day = GameTime.day
	set_weather("Snø", -12.0)
	check(not LivestockCatalog.can_graze("sheep") and hay_site.daily_limit() == 0, "Winter disables grazing and hay harvest")
	await at_pen(barn)
	select_item("watering_can")
	barn.fill_water()
	var hay_before := barn.feed
	var sheep_health: int = barn.animals[0]["health"] if not barn.animals.is_empty() else 0
	day("Snø", -12.0)
	check(barn.feed == hay_before - 2 and not barn.animals.is_empty() and barn.animals[0]["health"] >= sheep_health, "Properly sheltered sheep survive winter and consume hay")
	# Neglect has real consequences, not just a warning.
	coop.feed = 0
	coop.water = 0
	var count := coop.animals.size()
	for i in range(5):
		day("Snø", -12.0)
	check(count > 0 and coop.animals.is_empty() and coop.deaths >= count, "Neglected chickens die")
	check(world.hud.livestock_summary.text.contains("Mistet"), "HUD reports losses")
	# Return to legacy v17 and ensure the new site/market start empty.
	write_save(legacy)
	check(await SaveManager.load_game(path), "Load real pre-livestock save")
	refresh()
	check(building.structures.size() == 1 and building.pens().is_empty() and market.capture_state() == {"day": 0, "used": {}}, "Legacy bench retained, animals not granted")
	hay_site = world.get_node("Wilderness/Hay")
	check(hay_site.last_day == 0 and hay_site.used_today == 0, "Legacy hay quota initializes cleanly")
	check(await SaveManager.start_new_game(), "New game after migration")
	refresh()
	check(building.structures.is_empty() and Inventory.get_amount("egg") == 0 and market.day == 0, "New game resets all animal state")
	template.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("LIVESTOCK TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
