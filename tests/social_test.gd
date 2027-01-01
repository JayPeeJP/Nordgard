extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var resident: VillageResident
var panel: ResidentDialogue
var path := "user://social_%s.json" % Time.get_ticks_usec()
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
	resident = world.get_node("Village/Residents/Ingeborg")
	panel = world.hud.resident_dialogue


func clock(hour: int, minute: int) -> void:
	GameTime.hour = hour
	GameTime.minute = minute
	GameTime.time_changed.emit(GameTime.day, hour, minute)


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
	Input.parse_input_event(event)
	await settle()


func snapshot() -> String:
	return JSON.stringify(SaveManager.capture_state(world), "", true)


func write_data(data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func slot_for(id: String) -> InventorySlot:
	for slot in Inventory.slots:
		if slot != null and slot.item.item_id == id:
			return slot
	return null


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh()
	await settle()
	check(VillageSocial.residents.size() == 3 and VillageSocial.trust(ID) == 25, "Independent resident ledgers and initial trust")
	check(VillageSocial.stock_amount(ID, "potato") == 16 and VillageSocial.stock_amount("sigrid", "potato") == 20, "Separate starting stock")
	check(not VillageSocial.trade(resident, 0)["ok"] and not VillageSocial.give_gift(resident, "wood")["ok"], "No remote exchange from farm")

	world.restore_location(FarmWorld.VILLAGE, Vector2(390, 338))
	await settle()
	await key(KEY_E)
	check(panel.visible and panel.resident == resident and panel.title_label.text.contains("Ingeborg"), "Actual E opens dialogue with resident identity")
	check(panel.speech.text.begins_with(resident.profile.greeting) and panel.info_label.text.contains("25/100"), "Initial greeting and trust presented")
	panel.choice_buttons[0].pressed.emit()
	check(panel.speech.text == resident.profile.dialogue["work"], "Work response uses profile")
	Weather.current_weather = "Regn"
	Weather.current_temperature = 7.0
	panel.choice_buttons[2].pressed.emit()
	check(panel.speech.text.contains("regn") and panel.speech.text.contains("7 °C") and panel.speech.text.contains("vår"), "Weather dialogue reacts to current weather")
	panel.choice_buttons[3].pressed.emit()
	check(panel.speech.text.contains("84 dager til vinteren"), "Season-aware winter dialogue")
	panel.choice_buttons[4].pressed.emit()
	check(VillageSocial.trust(ID) == 27 and panel.choice_buttons[4].disabled and panel.choice_buttons[5].disabled, "Helpful answer updates trust and disables repeat choices")
	VillageSocial.choose_intention(resident, false)
	check(VillageSocial.trust(ID) == 27 and VillageSocial.trust("olav") == 25, "Choices once per resident per day")

	# Trade from the actual panel; move the exact old food lot instead of
	# refreshing it on transfer.
	var stock: Dictionary = VillageSocial.residents[ID]["stock"]
	var old_potatoes: InventorySlot = stock["potato"]
	old_potatoes.food_batches = [{"amount": 16, "freshness": 17}]
	panel.trade_tab.pressed.emit()
	check(panel.page == ResidentDialogue.Page.TRADE and panel.choice_buttons.size() == 5 and panel.choice_buttons[2].text.contains("Gi 4"), "Trade tab shows resident-specific exchange")
	var wood := Inventory.get_amount("wood")
	var potatoes := Inventory.get_amount("potato")
	panel.choice_buttons[2].pressed.emit()
	check(Inventory.get_amount("wood") == wood - 4 and Inventory.get_amount("potato") == potatoes + 2, "Real UI trade transfers full quantities")
	check(VillageSocial.stock_amount(ID, "wood") == 28 and VillageSocial.stock_amount(ID, "potato") == 14, "Trade transfers goods into and out of finite NPC stock")
	check(slot_for("potato").food_batches[0] == {"amount": 2, "freshness": 17}, "Purchased food keeps exact remaining freshness")
	check(VillageSocial.trust(ID) == 28 and panel.status_label.text.contains("+1"), "First completed trade increases trust")
	panel.choice_buttons[2].pressed.emit()
	check(VillageSocial.trust(ID) == 28 and VillageSocial.stock_amount(ID, "potato") == 12, "Repeat trade permitted without repeated trust")
	var carrot_slot := slot_for("carrot")
	carrot_slot.food_batches = [{"amount": carrot_slot.amount, "freshness": 10}]
	Inventory.select_slot(Inventory.slots.find(carrot_slot))
	var carrots := Inventory.get_amount("carrot")
	panel.choice_buttons[3].pressed.emit()
	check(Inventory.get_amount("carrot") == carrots - 3 and (stock["carrot"] as InventorySlot).food_batches[0] == {"amount": 3, "freshness": 10}, "Sold food enters seller's stock with original freshness")

	panel.gift_tab.pressed.emit()
	check(panel.page == ResidentDialogue.Page.GIFT and panel.choice_buttons.size() == 5, "Gift tab offers supported goods")
	var before_gift := Inventory.get_amount("carrot")
	panel.choice_buttons[2].pressed.emit()
	check(Inventory.get_amount("carrot") == before_gift - 1 and VillageSocial.trust(ID) == 32 and panel.choice_buttons[2].disabled, "Gift transfers one selected good and awards four trust")
	check((stock["carrot"] as InventorySlot).food_batches[0] == {"amount": 4, "freshness": 10}, "Gift does not refresh food")
	var unchanged := snapshot()
	check(not VillageSocial.give_gift(resident, "wood")["ok"] and snapshot() == unchanged, "Second gift same day cannot consume or award anything")
	check(not VillageSocial.give_gift(resident, "axe")["ok"], "Essential tools cannot be gifted")
	await key(KEY_ESCAPE)
	check(not panel.visible, "Escape closes dialogue")
	await key(KEY_E)
	check(panel.visible, "E reopens dialogue")
	await key(KEY_E)
	check(not panel.visible, "E closes dialogue without reopening same frame")

	# A failed exchange must not change either inventory, even if payment
	# could have been removed. Emptying one slot may allow a legal exchange.
	var previous: Array[InventorySlot] = []
	for slot in Inventory.slots:
		previous.append(null if slot == null else InventorySlot.new(slot.item, slot.amount, slot.food_batches))
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("axe"), 1)
	Inventory.slots[9] = InventorySlot.new(ItemDatabase.get_item("wood"), 5)
	Inventory.select_slot(9)
	unchanged = snapshot()
	check(not VillageSocial.trade(resident, 0)["ok"] and snapshot() == unchanged, "Full inventory rejects trade atomically")
	Inventory.slots[9] = InventorySlot.new(ItemDatabase.get_item("wood"), 4)
	check(VillageSocial.trade(resident, 0)["ok"] and Inventory.slots[9].item.item_id == "potato" and Inventory.slots[9].amount == 2, "Payment can free the slot needed for purchased goods")
	Inventory.slots.assign(previous)
	Inventory.select_slot(0)
	Inventory.inventory_changed.emit()
	unchanged = snapshot()
	check(not VillageSocial.trade(resident, -1)["ok"] and not VillageSocial.trade(resident, 999)["ok"] and snapshot() == unchanged, "Invalid offer indexes do not mutate")

	# Trust tiers and stock capacity / stock depletion.
	VillageSocial.residents[ID]["trust"] = 49
	check(VillageSocial.offer_details(ID, 0)["cost"] == 4, "Normal price below trusted threshold")
	GameTime.advance_day()
	check(VillageSocial.can_choose(ID), "Daily action quota resets on new total day")
	check(VillageSocial.give_gift(resident, "wood")["ok"] and VillageSocial.trust(ID) == 53 and VillageSocial.offer_details(ID, 0)["cost"] == 3, "Gift crosses trust threshold and makes price cheaper")
	check(VillageSocial.choose_intention(resident, false).contains("forstår") and VillageSocial.trust(ID) == 51, "Unhelpful choice reduces trust once on new day")
	check(VillageSocial.offer_details("sigrid", 0)["cost"] == 3 and VillageSocial.trust("sigrid") == 25, "Other resident's relationship and prices unchanged")
	check(VillageSocial.greeting(ID).contains("igjen"), "Trusted resident greets player differently")
	var potato_stock: InventorySlot = stock["potato"]
	potato_stock.take(potato_stock.amount - 1)
	unchanged = snapshot()
	check(not VillageSocial.trade(resident, 0)["ok"] and snapshot() == unchanged, "Out-of-stock exchange is atomic")
	stock["potato"] = InventorySlot.new(ItemDatabase.get_item("potato"), 2)
	stock["wood"] = InventorySlot.new(ItemDatabase.get_item("wood"), VillageSocial.STOCK_LIMIT)
	unchanged = snapshot()
	check(not VillageSocial.trade(resident, 0)["ok"] and snapshot() == unchanged, "Stock cap cannot be exceeded")
	stock["wood"] = InventorySlot.new(ItemDatabase.get_item("wood"), 24)

	# Schedule and reach guard all service operations; panel closes on travel,
	# night, death, or when the player moves away.
	clock(12, 0)
	world.player.global_position = resident.global_position + Vector2(0, 28)
	await settle()
	await key(KEY_E)
	check(panel.visible, "Residents can converse at break")
	panel.trade_tab.pressed.emit()
	check(panel.choice_buttons[2].disabled and panel.choice_buttons[2].text.contains("arbeidstiden"), "Trade only during work hours")
	unchanged = snapshot()
	check(not VillageSocial.trade(resident, 1)["ok"] and snapshot() == unchanged, "Service rejects trade outside work hours")
	world.player.global_position += Vector2(200, 0)
	await settle()
	check(not panel.visible and not VillageSocial.give_gift(resident, "wood")["ok"], "Walking away closes panel and prevents remote actions")
	clock(8, 0)
	world.player.global_position = resident.global_position + Vector2(0, 28)
	await settle()
	await key(KEY_E)
	clock(21, 0)
	await settle()
	check(not panel.visible and not resident.can_use(), "Night closes conversation")
	clock(8, 0)
	world.player.global_position = resident.global_position + Vector2(0, 28)
	await settle()
	await key(KEY_E)
	world.restore_location(FarmWorld.FARM, Vector2(62, 57))
	check(not panel.visible, "Travel clears dialog")

	# Merchant food ticks even off-map, retaining remaining batches.
	var older: InventorySlot = stock["carrot"]
	older.food_batches = [{"amount": older.amount, "freshness": 1}]
	GameTime.advance_minute()
	check(VillageSocial.stock_amount(ID, "carrot") == 0, "Merchant stock spoils while player is elsewhere")
	var saved := SaveManager.capture_state(world)
	check(saved["version"] == SaveManager.SAVE_VERSION and saved["village_social"][ID]["trust"] == 51, "Save includes social ledger and trust")
	check(SaveManager.save_game(path), "Write v15 save")
	var serialized := snapshot()
	VillageSocial.reset_to_start()
	check(await SaveManager.load_game(path), "Load v15 save")
	refresh()
	check(snapshot() == serialized and VillageSocial.trust(ID) == 51 and VillageSocial.stock_amount(ID, "carrot") == 0, "Trust, stocks, freshness and quotas restored exactly")
	check(VillageSocial.residents[ID]["last_gift_day"] == GameTime.total_day and not VillageSocial.can_choose(ID), "Daily quotas persisted")
	var template := load(SaveManager.FARM_PATH).instantiate() as Node
	var bad := saved.duplicate(true)
	bad["village_social"].erase("olav")
	check(not SaveManager.validate_state(bad, template), "Missing resident rejected")
	bad = saved.duplicate(true)
	bad["village_social"][ID]["trust"] = 101
	check(not SaveManager.validate_state(bad, template), "Out of bounds trust rejected")
	bad = saved.duplicate(true)
	bad["village_social"][ID]["last_gift_day"] = GameTime.total_day + 1
	check(not SaveManager.validate_state(bad, template), "Future quota day rejected")
	bad = saved.duplicate(true)
	bad["village_social"][ID]["stock"]["wood"]["amount"] = VillageSocial.STOCK_LIMIT + 1
	check(not SaveManager.validate_state(bad, template), "Oversized stock rejected")
	bad = saved.duplicate(true)
	bad["village_social"][ID]["stock"]["potato"]["food_batches"][0]["freshness"] = 0
	check(not SaveManager.validate_state(bad, template), "Expired or malformed stock batch rejected")
	bad = saved.duplicate(true)
	bad["village_social"][ID]["stock"]["axe"] = {"item_id": "axe", "amount": 1, "food_batches": []}
	check(not SaveManager.validate_state(bad, template), "Unexpected NPC stock goods rejected")
	var legacy := saved.duplicate(true)
	legacy["version"] = 12
	legacy.erase("village_social")
	legacy["location"] = FarmWorld.VILLAGE
	legacy["player_position"] = [400, 338]
	check(SaveManager.validate_state(legacy, template), "v12 village saves still accepted")
	template.free()
	write_data(legacy)
	check(await SaveManager.load_game(path), "Load legacy village save")
	refresh()
	check(world.location == FarmWorld.VILLAGE and world.local_player_position().is_equal_approx(Vector2(400, 338)), "Legacy location and position retained")
	check(VillageSocial.trust(ID) == 25 and VillageSocial.stock_amount(ID, "potato") == 16, "Legacy save initializes social data")
	await settle()
	await key(KEY_E)
	check(panel.visible, "Dialogue works after legacy migration")
	SurvivalFailure.dead = true
	SurvivalFailure.state_changed.emit()
	check(not panel.visible and not VillageSocial.trade(resident, 0)["ok"], "Death closes panel and blocks exchange")
	SurvivalFailure.dead = false
	check(await SaveManager.start_new_game(), "New game resets social state")
	refresh()
	check(VillageSocial.trust(ID) == 25 and VillageSocial.stock_amount(ID, "wood") == 24 and VillageSocial.can_choose(ID) and world.location == FarmWorld.FARM, "Fresh game has independent starting ledgers")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("SOCIAL TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
