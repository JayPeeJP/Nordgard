extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var woodlot: Woodlot
var path := "user://winter_planning_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func weather(kind: String, temperature := -12.0) -> void:
	Weather.current_weather = kind
	Weather.current_temperature = temperature
	Weather.target_temperature = temperature
	Weather.weather_days_remaining = 2
	Weather.weather_changed.emit(kind, temperature)


func run_tests() -> void:
	get_window().size = Vector2i(1152, 648)
	world = load(SaveManager.FARM_PATH).instantiate()
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	woodlot = world.get_node("Woodlot")
	await get_tree().process_frame
	var hud := world.hud
	check(not hud.winter_wood_label.visible and "5,8" in hud.food_usable_label.text, "Starting food estimate and hidden autumn warning")
	check(hud.food_winter_label.text == "Mat ved vinterstart: ~0,0 d", "Starting food expires before winter even in ordinary storage")
	var lots: Array[Dictionary] = [{"points": 96.0, "days": 3.0}, {"points": 24.0, "days": INF}, {"points": 48.0, "days": 1.0}]
	var result := WinterPlanning.food_days(lots)
	check(is_equal_approx(result.before_spoilage, 7.0) and is_equal_approx(result.usable, 4.0), "Earliest-expiring first, nonperishables last")
	check(lots[0].days == 3.0 and lots[0].points == 96.0, "Estimate never mutates food")
	check(is_equal_approx(WinterPlanning.food_days_at_winter_start(lots, 1.0), 5.0), "A lot expiring exactly at winter start is excluded")
	check(is_equal_approx(WinterPlanning.food_days_at_winter_start(lots, 3.0), 1.0), "Nonperishable lots survive a long wait")
	check(is_equal_approx(WinterPlanning.food_days_at_winter_start(lots, 0.5), 7.0) and lots[0].days == 3.0, "All unexpired lots counted without mutating them")
	# One lot of ten potatoes expires in one day in the hotbar.
	Inventory.slots[4] = InventorySlot.new(ItemDatabase.get_item("potato"), 10, [{"amount": 10, "freshness": 5760}])
	Inventory.slots[5] = null
	Inventory.select_slot(4)
	Inventory._notify_inventory_changed()
	check("4,2" in hud.food_reserve_label.text and "1,0" in hud.food_usable_label.text, "HUD distinguishes nominal reserve from expiry")
	HouseEquipment.restore_state({"cellar": true, "drying_rack": false})
	check(FoodStorage.deposit_selected(10) == 10, "Deposit same lot in cellar")
	check("4,2" in hud.food_reserve_label.text and "4,0" in hud.food_usable_label.text, "Cellar improves estimate without creating food")
	check(FoodStorage.withdraw("potato", 10) == 10 and "1,0" in hud.food_usable_label.text, "Transfer back restores carried estimate")
	var saved_freshness: int = Inventory.slots[4].food_batches[0].freshness
	for _i in range(60):
		GameTime.advance_minute()
	check(Inventory.slots[4].food_batches[0].freshness == saved_freshness - 240 and hud.food_usable_label.text.contains("1,0"), "Hourly refresh ages only through simulation")
	# At 20 days before winter, fresh potatoes can all be eaten now,
	# but only the cellar preserves them until winter starts.
	var old_slot: InventorySlot = Inventory.slots[4]
	GameTime.day = 65
	GameTime.total_day = 65
	GameTime.hour = 0
	GameTime.minute = 0
	check(is_equal_approx(WinterPlanning.days_until_winter_start(), 20.0), "Exact wait begins at the first minute of the day")
	GameTime.hour = 12
	check(is_equal_approx(WinterPlanning.days_until_winter_start(), 19.5), "Time of day affects winter forecast")
	GameTime.hour = 0
	Inventory.slots[4] = InventorySlot.new(ItemDatabase.get_item("potato"), 10)
	Inventory._notify_inventory_changed()
	check(hud.food_winter_label.text == "Mat ved vinterstart: ~0,0 d" and "4,2" in hud.food_usable_label.text, "Fresh carried potatoes cover current demand but not winter")
	var total_before: String = hud.food_reserve_label.text
	var usable_before: String = hud.food_usable_label.text
	check(FoodStorage.deposit_selected(10) == 10, "Store fresh potato lot")
	check(hud.food_reserve_label.text == total_before and hud.food_usable_label.text == usable_before and hud.food_winter_label.text == "Mat ved vinterstart: ~4,2 d", "Only winter stock forecast improves immediately")
	check(FoodStorage.withdraw("potato", 10) == 10 and hud.food_winter_label.text == "Mat ved vinterstart: ~0,0 d", "Withdrawal reverses winter forecast")
	Inventory.slots[4] = old_slot
	Inventory._notify_inventory_changed()
	await get_tree().process_frame
	check(get_viewport().get_visible_rect().encloses(hud.get_node("InventoryPanel").get_global_rect()), "Added autumn forecast fits the default window")
	# Last autumn day then transition into normal-length winter.
	GameTime.day = 84
	GameTime.total_day = 84
	weather("Klart", 5.0)
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	check(woodlot.get_daily_limit() == 8 and hud.winter_wood_label.visible and hud.winter_wood_label.text == "Vinterved: 20/84", "Autumn reserve target")
	GameTime.advance_day()
	weather("Klart")
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	check(GameTime.get_season() == "Vinter" and woodlot.get_daily_limit() == 4, "Winter halves ordinary gathering")
	check(hud.food_winter_label.text == "Mat ved vinterstart: –", "Past winter start is not presented as a future forecast")
	PlayerSkills.gain(PlayerSkills.FORESTRY, 400)
	world.player.global_position = woodlot.global_position + Vector2(0, 30)
	Inventory.select_slot(0)
	woodlot.interact()
	check(woodlot.get_remaining() == 1, "Experienced gathering uses same winter quota")
	weather("Snøstorm")
	check(woodlot.get_remaining() == 0 and woodlot.get_daily_limit() == 2, "Blizzard further reduces quota; no rollback")
	var wood := Inventory.get_amount("wood")
	woodlot.interact()
	check(Inventory.get_amount("wood") == wood, "No collection over reduced quota")
	weather("Klart")
	woodlot.interact()
	check(woodlot.get_remaining() == 0 and Inventory.get_amount("wood") == wood + 1, "Calm weather restores only unspent quota")
	check(hud.winter_wood_label.text == "Vinterved: 24/84", "Gathering refreshes reserve")
	await get_tree().process_frame
	check(get_viewport().get_visible_rect().encloses(hud.get_node("InventoryPanel").get_global_rect()), "Expanded HUD fits default window")
	# Pre-package-9 v21 saves can legitimately have collected eight on a
	# winter day. Preserve them; a new limit must not invalidate old saves.
	var snapshot := SaveManager.capture_state(world)
	snapshot["woodlot"]["collected"] = 8
	var template := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	check(SaveManager.validate_state(snapshot, template), "Old winter eight-wood save remains valid")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(snapshot))
	file.close()
	check(await SaveManager.load_game(path), "Load old same-version winter save")
	world = get_tree().current_scene
	woodlot = world.get_node("Woodlot")
	check(woodlot.get_remaining() == 0 and woodlot.collected_today == 8, "Old quota retained, not reset or increased")
	GameTime.advance_day()
	weather("Snøstorm")
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	check(woodlot.get_remaining() == 2 and WinterPlanning.wood_buffer_target() == 81, "Next day restores reduced quota and updates buffer")
	woodlot.interact()
	check(woodlot.get_remaining() == 0, "Experienced player still limited to two in blizzard")
	GameTime.day = 112
	GameTime.total_day = 112
	GameTime.advance_day()
	weather("Klart", 5.0)
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	check(GameTime.year == 2 and woodlot.get_daily_limit() == 8 and not world.hud.winter_wood_label.visible, "Spring restores full quota and clears winter target")
	check(world.hud.food_winter_label.text == "Mat ved vinterstart: ~0,0 d", "New year forecasts next winter")
	template.free()
	DirAccess.remove_absolute(path)
	print("WINTER PLANNING TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
