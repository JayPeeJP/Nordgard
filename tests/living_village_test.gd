extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var merchant: VillageResident
var smith: VillageResident
var farmer: VillageResident
var panel: ResidentDialogue
var path := "user://living_village_%s.json" % Time.get_ticks_usec()
const ID := "ingeborg"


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
	merchant = world.get_node("Village/Residents/Ingeborg")
	smith = world.get_node("Village/Residents/Olav")
	farmer = world.get_node("Village/Residents/Sigrid")
	panel = world.hud.resident_dialogue


func set_weather(temperature: float, weather: String) -> void:
	Weather.current_temperature = temperature
	Weather.target_temperature = temperature
	Weather.current_weather = weather


func clock(hour: int, minute: int = 0) -> void:
	GameTime.hour = hour
	GameTime.minute = minute
	GameTime.time_changed.emit(GameTime.day, hour, minute)


func tick(hour: int) -> void:
	clock(hour - 1, 59)
	GameTime.advance_minute()


func settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func press_e() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	Input.parse_input_event(event)
	await settle()


func approach(person: VillageResident) -> void:
	world.restore_location(FarmWorld.VILLAGE, person.global_position - FarmWorld.VILLAGE_ORIGIN + Vector2(0, 28))
	await settle()


func snapshot() -> String:
	return JSON.stringify(SaveManager.capture_state(world), "", true)


func slot_for(id: String) -> InventorySlot:
	for slot in Inventory.slots:
		if slot != null and slot.item.item_id == id:
			return slot
	return null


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
	check(VillageLife.live_count() == 3 and VillageLife.is_alive(ID), "All three start alive")
	check(VillageLife.lives[ID]["health"] == 100.0 and VillageLife.lives[ID]["satiety"] == 90.0, "Independent initial health and satiety")
	check(world.hud.village_button.text.contains("3/3"), "Village HUD available from farm")
	check(not VillageLife.accept_request(merchant, "food")["ok"] and not VillageLife.deliver(merchant, "potato")["ok"], "No remote quests")

	var state: Dictionary = VillageLife.lives[ID]
	var stock: Dictionary = VillageSocial.residents[ID]["stock"]
	# Actual clock food consumption takes the oldest existing lot.
	stock["potato"] = InventorySlot.new(ItemDatabase.get_item("potato"), 3, [{"amount": 3, "freshness": 100}])
	state["satiety"] = 74.0
	set_weather(12.0, "Klart")
	tick(9)
	check(VillageSocial.stock_amount(ID, "potato") == 2 and state["satiety"] == 83.0, "Hourly hunger and actual meal consumption")
	check((stock["potato"] as InventorySlot).food_batches[0]["freshness"] == 99, "Food consumption and cellar aging share stock")
	stock["wood"] = InventorySlot.new(ItemDatabase.get_item("wood"), 2)
	state["home_temperature"] = 0.0
	state["fuel_hours"] = 0
	set_weather(-12.0, "Klart")
	tick(10)
	check(VillageSocial.stock_amount(ID, "wood") == 1 and state["fuel_hours"] == 5 and state["home_temperature"] == 3.0, "Burn real wood and warm house for six hours")
	tick(11)
	check(VillageSocial.stock_amount(ID, "wood") == 1 and state["fuel_hours"] == 4 and state["home_temperature"] == 6.0, "Existing fuel burns without consuming another log")

	# Work takes place away from player, once per game day, and production
	# consumes raw goods and fuel when preserving surplus.
	set_weather(16.0, "Klart")
	var before_sigrid := VillageSocial.food_points("sigrid")
	var before_wood := VillageSocial.stock_amount("olav", "wood")
	var player_wood := Inventory.get_amount("wood")
	tick(17)
	check(VillageLife.lives["sigrid"]["last_work_day"] == GameTime.total_day and VillageSocial.food_points("sigrid") > before_sigrid, "Farmer produces actual food")
	check(VillageSocial.stock_amount("olav", "wood") >= before_wood, "Smith gathers wood")
	check(Inventory.get_amount("wood") == player_wood, "NPC production never changes player inventory")
	var produced := JSON.stringify(VillageSocial.capture_state(), "", true)
	VillageLife._work("sigrid")
	check(JSON.stringify(VillageSocial.capture_state(), "", true) == produced, "Work cannot repeat on same day")
	var raw_before := VillageSocial.stock_amount("sigrid", "potato") + VillageSocial.stock_amount("sigrid", "carrot")
	var dried_before := VillageSocial.stock_amount("sigrid", "dried_potato") + VillageSocial.stock_amount("sigrid", "dried_carrot")
	VillageSocial.residents["sigrid"]["stock"]["wood"] = InventorySlot.new(ItemDatabase.get_item("wood"), 20)
	VillageLife._preserve("sigrid")
	check(VillageSocial.stock_amount("sigrid", "potato") + VillageSocial.stock_amount("sigrid", "carrot") == raw_before - 4, "Preservation uses four real raw foods")
	check(VillageSocial.stock_amount("sigrid", "dried_potato") + VillageSocial.stock_amount("sigrid", "dried_carrot") == dried_before + 4 and VillageSocial.stock_amount("sigrid", "wood") == 19, "Preservation output and wood cost")

	# Neighbor sharing conserves inventory and existing freshness.
	VillageSocial.residents["olav"]["stock"].clear()
	var donor: Dictionary = VillageSocial.residents["sigrid"]["stock"]
	donor.clear()
	donor["potato"] = InventorySlot.new(ItemDatabase.get_item("potato"), 20, [{"amount": 20, "freshness": 900}])
	donor["wood"] = InventorySlot.new(ItemDatabase.get_item("wood"), 20)
	stock.clear()
	var combined_before := VillageSocial.food_points(ID) + VillageSocial.food_points("olav") + VillageSocial.food_points("sigrid")
	var wood_combined := VillageSocial.stock_amount(ID, "wood") + VillageSocial.stock_amount("olav", "wood") + VillageSocial.stock_amount("sigrid", "wood")
	VillageLife._share_surplus()
	check(VillageSocial.food_points(ID) > 0 and VillageSocial.food_points("olav") > 0, "Actual neighbor surplus supplies needy residents")
	check(VillageSocial.food_points(ID) + VillageSocial.food_points("olav") + VillageSocial.food_points("sigrid") == combined_before and VillageSocial.stock_amount(ID, "wood") + VillageSocial.stock_amount("olav", "wood") + VillageSocial.stock_amount("sigrid", "wood") == wood_combined, "Neighbor aid conserves resources")
	check((stock["potato"] as InventorySlot).food_batches[0]["freshness"] == 900, "Neighbor aid preserves freshness")

	# Quest generation depends on shortages, and actual deliveries support the
	# same living stock. Use the help tab and partial delivery.
	stock.clear()
	state["satiety"] = 30.0
	state["home_temperature"] = 2.0
	state["fuel_hours"] = 0
	set_weather(-8.0, "Klart")
	clock(8)
	await approach(merchant)
	await press_e()
	check(panel.visible and panel.life_label.text.contains("Trenger hjelp"), "Dialogue displays needs and vitals")
	stock["potato"] = InventorySlot.new(ItemDatabase.get_item("potato"), 2)
	var refused := VillageSocial.trade_status(merchant, 0)
	check(not refused["ok"] and refused["reason"].contains("beholde"), "Resident refuses to sell last food reserve")
	stock.clear()
	panel.help_tab.pressed.emit()
	check(panel.page == ResidentDialogue.Page.HELP and not panel.choice_buttons[0].disabled and not panel.choice_buttons[1].disabled, "Live food and wood requests offered")
	check(not VillageLife.deliver(merchant, "carrot")["ok"], "Accept before delivery")
	panel.choice_buttons[0].pressed.emit()
	panel.choice_buttons[1].pressed.emit()
	check(state["requests"]["food"]["active"] and state["requests"]["wood"]["active"], "Two independent accepted requests")
	var available := Inventory.get_amount("potato")
	Inventory.remove_item("potato", available - 1)
	slot_for("potato").food_batches = [{"amount": 1, "freshness": 111}]
	panel.choice_buttons[3].pressed.emit()
	check(Inventory.get_amount("potato") == 0 and state["requests"]["food"]["progress"] == 10 and state["requests"]["food"]["active"], "Partial food delivery counts actual satiety points")
	check((stock["potato"] as InventorySlot).food_batches[0]["freshness"] == 111, "Request transfer preserves batch freshness")
	var before_trust := VillageSocial.trust(ID)
	var carrots := Inventory.get_amount("carrot")
	panel.choice_buttons[4].pressed.emit()
	check(Inventory.get_amount("carrot") == carrots - 3 and not state["requests"]["food"]["active"] and state["requests"]["food"]["last_completed_day"] == GameTime.total_day, "Mixed food completes accepted request")
	check(VillageSocial.trust(ID) == before_trust + VillageLife.HELP_TRUST, "Completion earns trust exactly once")
	before_trust = VillageSocial.trust(ID)
	player_wood = Inventory.get_amount("wood")
	panel.choice_buttons[2].pressed.emit()
	check(Inventory.get_amount("wood") == player_wood - 4 and VillageSocial.stock_amount(ID, "wood") == 4 and not state["requests"]["wood"]["active"], "Wood request transfers exactly four wood")
	check(VillageSocial.trust(ID) == before_trust + VillageLife.HELP_TRUST, "Independent wood reward")
	var unchanged := snapshot()
	check(not VillageLife.accept_request(merchant, "food")["ok"] and not VillageLife.deliver(merchant, "carrot")["ok"] and snapshot() == unchanged, "No duplicate completion/reward")
	panel.close_panel()
	tick(9)
	check(state["fuel_hours"] > 0 and VillageSocial.stock_amount(ID, "wood") == 3 and state["satiety"] > 30, "Delivered supplies are consumed for warmth and meals")
	check(VillageLife.is_alive(ID), "Aid keeps resident alive")

	# Work and mutual aid can resolve an accepted request, without rewarding
	# the player for resources they did not deliver.
	clock(8)
	await approach(smith)
	VillageSocial.residents["olav"]["stock"].clear()
	check(VillageLife.accept_request(smith, "food")["ok"], "Accept needy neighbor request")
	before_trust = VillageSocial.trust("olav")
	VillageSocial.add_stock_limited("olav", "potato", 10)
	VillageLife._resolve_requests("olav")
	check(not VillageLife.lives["olav"]["requests"]["food"]["active"] and VillageLife.request_text("olav", "food").contains("løst av bygda") and VillageSocial.trust("olav") == before_trust, "Autonomous resolution has no player reward")

	# Switch to a short calendar and advance through its real season changes.
	GameTime.days_per_season = 1
	for _i in range(3):
		GameTime.advance_day()
	check(GameTime.get_season() == "Vinter", "Real calendar winter")
	set_weather(-15.0, "Klart")
	var winter_stock: Dictionary = VillageSocial.residents["olav"]["stock"]
	winter_stock.clear()
	VillageLife._work("olav")
	check(VillageSocial.food_points("olav") == 0 and VillageSocial.stock_amount("olav", "wood") > 0 and VillageSocial.stock_amount("olav", "wood") < 6, "No winter crop production; reduced winter wood gathering")
	var winter_wood := VillageSocial.stock_amount("olav", "wood")
	VillageLife._work("olav")
	check(VillageSocial.stock_amount("olav", "wood") == winter_wood, "Winter production once per day")

	# Severe deprivation changes sickness and health and causes a lasting
	# death. Other residents and the player remain active.
	clock(8)
	await approach(farmer)
	var farm_state: Dictionary = VillageLife.lives["sigrid"]
	VillageSocial.residents["sigrid"]["stock"].clear()
	check(VillageLife.accept_request(farmer, "food")["ok"], "Active request before death")
	farm_state["health"] = 0.5
	farm_state["satiety"] = 0.0
	farm_state["body_temperature"] = 31.0
	farm_state["home_temperature"] = -18.0
	farm_state["illness"] = 70.0
	farm_state["fuel_hours"] = 0
	set_weather(-22.0, "Snøstorm")
	await press_e()
	check(panel.visible, "Can speak with ill resident before death")
	tick(9)
	await settle()
	check(not VillageLife.is_alive("sigrid") and farm_state["death_day"] == GameTime.total_day and farm_state["death_cause"] == "Sult og kulde", "Cold and hunger cause permanent death")
	check(VillageLife.live_count() == 2 and not SurvivalFailure.dead, "NPC death does not end the player game")
	check(not farmer.visible and farmer.collision_layer == 0 and not farmer.can_use() and not panel.visible, "Dead resident vanishes and dialogue closes")
	check(not farm_state["requests"]["food"]["active"] and not VillageLife.deliver(farmer, "potato")["ok"], "Dead resident quest fails and deliveries blocked")
	check(not VillageSocial.trade(farmer, 0)["ok"] and not VillageSocial.give_gift(farmer, "wood")["ok"], "No barter or gifts to dead resident")
	VillageLife._work("sigrid")
	check(VillageSocial.food_points("sigrid") == 0, "Dead resident stops production")
	clock(10)
	await approach(merchant)
	await press_e()
	panel.choice_buttons[1].pressed.emit()
	check(panel.speech.text.contains("Vi savner Sigrid"), "Survivors acknowledge death")
	panel.close_panel()
	world.hud.village_button.pressed.emit()
	check(world.hud.village_overview.visible and world.hud.village_overview.labels["sigrid"].text.contains("Død") and world.hud.village_button.text.contains("2/3"), "Village overview records death")
	world.hud.village_overview.close_panel()

	# Persist an independent partial quest and death. Legacy v13 retains
	# the social ledger while initializing new life data.
	# Create an explicit partial quest to verify progress and the consumed lot
	# survive loading (the player can deliver only one potato).
	VillageSocial.residents[ID]["stock"].clear()
	check(VillageLife.accept_request(merchant, "food")["ok"], "New day permits a new shortage request")
	Inventory.add_item("potato", 1)
	check(VillageLife.deliver(merchant, "potato")["ok"] and VillageLife.lives[ID]["requests"]["food"]["progress"] == 10, "Partial quest progress before saving")
	check(SaveManager.save_game(path), "Save v16 with resident life data")
	var saved := SaveManager.capture_state(world)
	var json := snapshot()
	check(saved["version"] == SaveManager.SAVE_VERSION and saved["village_life"]["sigrid"]["death_day"] == GameTime.total_day, "Save includes death state")
	VillageLife.reset_to_start()
	check(await SaveManager.load_game(path), "Load v16 village state")
	refresh()
	await settle()
	check(snapshot() == json and not VillageLife.is_alive("sigrid") and not farmer.visible, "Save-load preserves exact death, resources, vitals and progress")
	check(VillageLife.lives[ID]["requests"]["food"]["active"] and VillageLife.lives[ID]["requests"]["food"]["progress"] == 10, "Partial quest remains active after loading")
	var template := load(SaveManager.FARM_PATH).instantiate() as Node
	var bad := saved.duplicate(true)
	bad["village_life"]["sigrid"]["death_day"] = 0
	check(not SaveManager.validate_state(bad, template), "Invalid death marker rejected")
	bad = saved.duplicate(true)
	bad["village_life"][ID]["health"] = 101
	check(not SaveManager.validate_state(bad, template), "Invalid health rejected")
	bad = saved.duplicate(true)
	bad["village_life"][ID]["requests"]["food"]["progress"] = 999
	check(not SaveManager.validate_state(bad, template), "Invalid progress rejected")
	bad = saved.duplicate(true)
	bad["village_life"]["sigrid"]["requests"]["food"]["active"] = true
	check(not SaveManager.validate_state(bad, template), "Dead resident active quest rejected")
	var legacy := saved.duplicate(true)
	legacy["version"] = 13
	legacy.erase("village_life")
	check(SaveManager.validate_state(legacy, template), "Version 13 save validated")
	template.free()
	write_data(legacy)
	check(await SaveManager.load_game(path), "Legacy v13 loads")
	refresh()
	check(VillageLife.live_count() == 3 and VillageSocial.trust(ID) == saved["village_social"][ID]["trust"] and VillageSocial.capture_state() == saved["village_social"], "Migration initializes new life but retains trust and stock")
	check(await SaveManager.start_new_game(), "New game resets village")
	refresh()
	check(VillageLife.live_count() == 3 and VillageSocial.trust(ID) == VillageSocial.START_TRUST and VillageLife.lives[ID]["last_work_day"] == 0, "New game clears deaths, requests and work history")
	# Controlled deprivation scenario: start both residents with full health,
	# isolate their hourly survival from work/neighbor production and use
	# identical cold conditions. The supplied person survives while the
	# unsupported person develops sickness and eventually dies.
	var deprived: Dictionary = VillageLife.lives["olav"]
	var supplied: Dictionary = VillageLife.lives[ID]
	VillageSocial.residents["olav"]["stock"].clear()
	VillageSocial.residents[ID]["stock"].clear()
	VillageSocial.add_stock_limited(ID, "wood", 60)
	VillageSocial.add_stock_limited(ID, "potato", 50)
	var sickness_observed := false
	var damage_observed := false
	for day_index in range(10):
		GameTime.advance_day()
		set_weather(-12.0, "Klart")
		for h in range(24):
			GameTime.hour = h
			if VillageLife.is_alive("olav"):
				VillageLife._simulate_hour("olav")
				sickness_observed = sickness_observed or deprived["illness"] >= 50.0
				damage_observed = damage_observed or deprived["health"] < 100.0
			if VillageLife.is_alive(ID):
				VillageLife._simulate_hour(ID)
	check(damage_observed and sickness_observed and not VillageLife.is_alive("olav"), "Sustained cold and hunger develop illness and kill from full health")
	check(VillageLife.is_alive(ID) and supplied["health"] > 80.0 and supplied["illness"] < 50.0, "Sufficient supplies protect a resident under the same cold")
	supplied["illness"] = 60.0
	supplied["satiety"] = 90.0
	supplied["home_temperature"] = 20.0
	supplied["body_temperature"] = 37.0
	set_weather(15.0, "Klart")
	VillageSocial.add_stock_limited(ID, "potato", 10)
	for h in range(24):
		GameTime.hour = h
		VillageLife._simulate_hour(ID)
	check(supplied["illness"] < 50.0 and VillageLife.is_alive(ID), "Illness can recover with food and warmth")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("LIVING VILLAGE TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
