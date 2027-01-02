extends Node

var checks := 0
var failures := 0
var farm: FarmWorld
var path := "user://skills_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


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


func weather(kind: String = "Klart", temperature: float = 15.0) -> void:
	Weather.current_weather = kind
	Weather.current_temperature = temperature
	Weather.target_temperature = temperature
	Weather.weather_days_remaining = 2
	Weather.weather_changed.emit(kind, temperature)


func select_item(id: String) -> void:
	for i in range(Inventory.MAX_SLOTS):
		if Inventory.slots[i] != null and Inventory.slots[i].item.item_id == id:
			Inventory.select_slot(i)
			return
	check(false, "Missing item " + id)


func write_save(data: Dictionary, filename: String) -> void:
	var file := FileAccess.open(filename, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func run_tests() -> void:
	seed(42)
	get_window().size = Vector2i(1152, 648)
	farm = load(SaveManager.FARM_PATH).instantiate()
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await settle()
	var template := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	var panel: SkillsPanel = farm.hud.skills_panel
	check(PlayerSkills.SKILLS.size() == 7 and panel.skill_rows.size() == 7, "Seven skills")
	for id in PlayerSkills.SKILLS:
		check(PlayerSkills.level(id) == 1 and PlayerSkills.experience(id) == 0, "Fresh skill " + id)
	await key(KEY_K)
	check(panel.visible and get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "K opens panel within viewport")
	await key(KEY_ESCAPE)
	check(not panel.visible, "Esc closes skills")
	farm.hud.skills_button.pressed.emit()
	check(panel.visible, "HUD skills button opens panel")
	await key(KEY_B)
	check(not panel.visible and farm.get_node("Construction").is_active(), "Build replaces skills")
	await key(KEY_K)
	check(panel.visible and not farm.get_node("Construction").is_active(), "Skills cancels building")
	await key(KEY_E)
	check(not panel.visible, "E closes skills without world action")
	# An actual seed is consumed and a healthy crop is harvested.
	weather()
	var plot: FarmPlot = farm.get_node("FarmPlot")
	farm.player.global_position = plot.global_position + Vector2(0, 30)
	Inventory.select_slot(4)
	plot.interact()
	check(PlayerSkills.experience(PlayerSkills.FARMING) == 0 and plot.current_crop == null, "Cannot plant until tilled")
	plot.till_soil()
	plot.interact()
	check(plot.current_crop != null and PlayerSkills.experience(PlayerSkills.FARMING) == 2, "Plant gains XP once")
	check(farm.hud.skills_feedback.visible and "+2 XP" in farm.hud.skills_feedback.text, "XP feedback")
	plot.soil_moisture = 100.0
	plot.water()
	plot.drain()
	check(PlayerSkills.experience(PlayerSkills.FARMING) == 2, "Water and drainage cannot farm XP")
	var crop := plot.current_crop
	crop.state = Crop.State.READY
	crop.crop_health = 100
	check(crop.calculate_harvest() == crop.max_harvest, "Base crop yield")
	PlayerSkills.gain(PlayerSkills.FARMING, 398)
	check(PlayerSkills.level(PlayerSkills.FARMING) == 6 and crop.calculate_harvest() == crop.max_harvest + 1, "Level six healthy yield")
	crop.crop_health = 60
	check(crop.calculate_harvest() < crop.max_harvest, "Skill does not undo stress damage")
	crop.crop_health = 100
	var energy := PlayerRest.energy
	crop.harvest()
	check(PlayerSkills.experience(PlayerSkills.FARMING) == 408 and is_equal_approx(PlayerRest.energy, energy - PlayerRest.HARVEST_COST * 0.9), "Harvest gains XP and spends discounted energy")
	check(plot.current_crop == null and plot.soil_state == FarmPlot.SoilState.UNTILLED, "Harvest still requires tilling")
	var tree: FarmTree = farm.get_node("Tree")
	Inventory.select_slot(1)
	tree.take_hit()
	check(PlayerSkills.experience(PlayerSkills.FORESTRY) == 0, "Wrong tool earns nothing")
	Inventory.select_slot(0)
	tree.take_hit()
	tree.take_hit()
	check(PlayerSkills.experience(PlayerSkills.FORESTRY) == 0, "Partial tree earns nothing")
	tree.take_hit()
	tree.take_hit()
	check(PlayerSkills.experience(PlayerSkills.FORESTRY) == 8, "Completed tree earns XP only once")
	await settle()
	var woodlot: Woodlot = farm.get_node("Woodlot")
	farm.player.global_position = woodlot.global_position + Vector2(0, 30)
	PlayerSkills.gain(PlayerSkills.FORESTRY, 392)
	woodlot.interact()
	check(woodlot.get_remaining() == 5 and PlayerSkills.experience(PlayerSkills.FORESTRY) == 406, "Level six gathers three within wood quota")
	woodlot.interact()
	woodlot.interact()
	woodlot.interact()
	check(woodlot.get_remaining() == 0 and PlayerSkills.experience(PlayerSkills.FORESTRY) == 416, "Daily wood quota and exact XP")
	# Construction and animal care use existing material, proximity and care rules.
	Inventory.remove_item("wood", Inventory.get_amount("wood"))
	Inventory.add_item("wood", 20)
	Inventory.add_item("plank", 10)
	Inventory.add_item("oats", 8)
	var builder: FarmConstruction = farm.get_node("Construction")
	var coop_cell := Vector2i(8, 1)
	farm.player.global_position = Vector2(408, 155)
	check(builder.build_at("coop", coop_cell)["ok"] and PlayerSkills.experience(PlayerSkills.CRAFTING) == 6, "Paid construction awards crafting")
	check(not builder.build_at("coop", coop_cell)["ok"] and PlayerSkills.experience(PlayerSkills.CRAFTING) == 6, "Failed placement earns nothing")
	var coop: LivestockPen = builder.structures[coop_cell]
	farm.player.global_position = coop.global_position + Vector2(0, 30)
	check(coop.add_animal(), "Care fixture")
	coop.deposit_feed(2)
	coop.withdraw_feed()
	coop.deposit_feed(2)
	Inventory.select_slot(2)
	coop.fill_water()
	coop.fill_water()
	check(PlayerSkills.experience(PlayerSkills.HUSBANDRY) == 0 and coop.feed == 2 and coop.water > 0, "Feed transfers and refilling do not farm XP")
	GameTime.advance_day()
	weather()
	coop._on_day(GameTime.day)
	check(PlayerSkills.experience(PlayerSkills.HUSBANDRY) == 2 and coop.product_amount() == 1, "One daily care reward")
	check(coop.collect_products()["ok"] and PlayerSkills.experience(PlayerSkills.HUSBANDRY) == 3, "Collecting real product rewards XP")
	check(not coop.collect_products()["ok"] and PlayerSkills.experience(PlayerSkills.HUSBANDRY) == 3, "Empty collection earns nothing")
	# Summer sites, selected tools, time cost and attempts remain enforced.
	Inventory.remove_item("plank", Inventory.get_amount("plank"))
	Inventory.remove_item("oats", Inventory.get_amount("oats"))
	Inventory.remove_item("egg", Inventory.get_amount("egg"))
	Inventory.remove_item("carrot", Inventory.get_amount("carrot"))
	Inventory.remove_item("potato", Inventory.get_amount("potato"))
	Inventory.add_item("fishing_rod", 1)
	Inventory.add_item("hunting_gear", 1)
	GameTime.days_per_season = 1 # Day 2 is summer without skipping simulation days.
	GameTime.hour = 9
	GameTime.minute = 0
	weather()
	PlayerRest.energy = 100
	var fish: WildSite = farm.get_node("Wilderness/Fish")
	farm.restore_location(FarmWorld.WILDERNESS, fish.global_position - FarmWorld.WILDERNESS_ORIGIN + Vector2(0, 30))
	Inventory.select_slot(0)
	fish.interact()
	check(PlayerSkills.experience(PlayerSkills.FISHING) == 0 and fish.remaining() == 3, "Wrong fishing tool earns nothing")
	select_item("fishing_rod")
	PlayerSkills.gain(PlayerSkills.FISHING, 400)
	var start := GameTime.hour * 60 + GameTime.minute
	fish.interact()
	check(Inventory.get_amount("raw_fish") == 3 and fish.remaining() == 2 and PlayerSkills.experience(PlayerSkills.FISHING) == 406, "Experienced fishing adds yield but not attempts")
	check(GameTime.hour * 60 + GameTime.minute - start == 30, "Level six reduces fishing time to 30 minutes")
	var hunt: WildSite = farm.get_node("Wilderness/Hunt")
	farm.player.global_position = hunt.global_position + Vector2(0, 30)
	select_item("hunting_gear")
	hunt.interact()
	check(PlayerSkills.experience(PlayerSkills.HUNTING) == 10, "Hunt grants XP")
	var berries: WildSite = farm.get_node("Wilderness/Berries")
	farm.player.global_position = berries.global_position + Vector2(0, 30)
	berries.interact()
	check(PlayerSkills.experience(PlayerSkills.FORAGING) == 4, "Foraging grants XP")
	weather("Storm")
	berries.interact()
	check(PlayerSkills.experience(PlayerSkills.FORAGING) == 4, "Storm blocks XP and gathering")
	weather()
	check(PlayerSkills.gain(PlayerSkills.FISHING, 99999) == 774 and PlayerSkills.level(PlayerSkills.FISHING) == 10 and PlayerSkills.energy_saving(PlayerSkills.FISHING) == 18 and PlayerSkills.time_saving(PlayerSkills.FISHING) == 27, "Cap and bounded bonuses")
	check(PlayerSkills.gain(PlayerSkills.FISHING, 1) == 0 and PlayerSkills.gain("invalid", 1) == 0, "No growth beyond cap or unknown skills")
	# Save version 21 and reject malformed XP prior to replacing scene.
	var saved := SaveManager.capture_state(farm)
	var expected := PlayerSkills.capture_state()
	check(saved["version"] == 21 and saved["skills"] == expected and SaveManager.validate_state(saved, template), "Valid v21 save")
	for bad in [-1, 1.5, 1181, "40", true]:
		var malformed := saved.duplicate(true)
		malformed["skills"]["fishing"] = bad
		check(not SaveManager.validate_state(malformed, template), "Reject invalid XP: " + str(bad))
	var malformed := saved.duplicate(true)
	malformed["skills"].erase("fishing")
	check(not SaveManager.validate_state(malformed, template), "Reject missing skill")
	malformed["skills"]["unknown"] = 0
	check(not SaveManager.validate_state(malformed, template), "Reject unknown skill")
	check(SaveManager.save_game(path), "Save XP")
	PlayerSkills.reset_to_start()
	check(await SaveManager.load_game(path), "Load XP")
	farm = get_tree().current_scene
	check(PlayerSkills.capture_state() == expected, "XP saved exactly")
	await key(KEY_K)
	check(farm.hud.skills_panel.visible and "Maksnivå" in farm.hud.skills_panel.skill_rows["fishing"]["title"].text, "Loaded skills displayed")
	var legacy := saved.duplicate(true)
	legacy["version"] = 20
	legacy.erase("skills")
	check(SaveManager.validate_state(legacy, template), "Version 20 accepted")
	write_save(legacy, path + ".legacy")
	check(await SaveManager.load_game(path + ".legacy"), "Load version 20")
	check(PlayerSkills.experience(PlayerSkills.FISHING) == 0 and VillageEconomy.capture_state() == saved["economy"], "Migration resets skills only, preserves economy")
	PlayerSkills.gain(PlayerSkills.FARMING, 40)
	check(await SaveManager.start_new_game() and PlayerSkills.experience(PlayerSkills.FARMING) == 0, "New game resets XP")
	template.free()
	for filename in [path, path + ".bak", path + ".legacy"]:
		if FileAccess.file_exists(filename):
			DirAccess.remove_absolute(filename)
	print("PLAYER SKILLS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
