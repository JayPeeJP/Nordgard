extends Node

const ID := "ingeborg"
const COOP := Vector2i(8, 1)
var checks := 0
var failures := 0
var world: FarmWorld
var resident: VillageResident
var panel: ResidentDialogue
var market: LivestockMarket
var path := "user://economy_%s.json" % Time.get_ticks_usec()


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
	resident = world.get_node("Village/Residents/Ingeborg")
	panel = world.hud.resident_dialogue
	market = world.get_node("LivestockMarket")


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


func click(button: Button) -> void:
	await settle()
	if panel.scroll.is_ancestor_of(button):
		panel.scroll.ensure_control_visible(button)
	await settle()
	var point := button.get_global_rect().get_center()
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


func clock(hour: int, minute: int = 0) -> void:
	GameTime.hour = hour
	GameTime.minute = minute
	GameTime.time_changed.emit(GameTime.day, hour, minute)


func visit(target: VillageResident) -> void:
	clock(8)
	world.restore_location(FarmWorld.VILLAGE, target.global_position - FarmWorld.VILLAGE_ORIGIN + Vector2(0, 25))
	await settle()


func set_weather(temperature: float) -> void:
	Weather.current_weather = "Klart"
	Weather.current_temperature = temperature
	Weather.target_temperature = temperature
	Weather.weather_changed.emit("Klart", temperature)


func balance() -> int:
	var total := VillageEconomy.wallet
	for id in VillageEconomy.purses:
		total += VillageEconomy.purse(id)
	return total


func mode(buying: bool) -> void:
	panel.market_side.select(1 if buying else 0)
	panel.market_side.item_selected.emit(panel.market_side.selected)
	await settle()


func write_save(data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func run_tests() -> void:
	seed(2026)
	get_window().size = Vector2i(1152, 648)
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh()
	await settle()
	var template := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	check(VillageEconomy.wallet == 0 and VillageEconomy.purses == VillageEconomy.START_PURSES and Inventory.slots.size() == 10, "Starting wallet does not occupy a hotbar slot")
	check(world.hud.wallet_label.text == "Skilling: 0", "Wallet visible in HUD")
	check(not VillageEconomy.trade(resident, "wood", 1, false)["ok"], "Remote cash sale denied")
	var construction: FarmConstruction = world.get_node("Construction")
	Inventory.add_item("plank", 10)
	world.player.global_position = Vector2(408, 155)
	check(construction.build_at("coop", COOP)["ok"], "Build actual housing for cash-order test")
	var coop: LivestockPen = construction.structures[COOP]
	var chest_cell := Vector2i(9, 1)
	check(construction.build_at("chest", chest_cell)["ok"], "Build actual chest before v19 migration fixture")
	var chest: StorageChest = construction.structures[chest_cell]
	world.player.global_position = chest.global_position + Vector2(0, 30)
	await settle()
	check(chest.transfer(true, 6, 1) == 1, "Store starting wood in chest")
	var legacy := SaveManager.capture_state(world)
	legacy["version"] = 19
	legacy.erase("economy")
	check(SaveManager.validate_state(legacy, template), "Authentic v19 snapshot accepted")
	# Actual click to sell old potatoes. Coins and freshness are conserved.
	var potato := ItemDatabase.get_item("potato")
	Inventory.slots[4] = InventorySlot.new(potato, 5, [{"amount": 2, "freshness": 100}, {"amount": 3, "freshness": potato.full_freshness()}])
	Inventory._notify_inventory_changed()
	await visit(resident)
	await key(KEY_E)
	check(panel.visible, "Actual E opens landhandler")
	await click(panel.market_tab)
	check(panel.page == ResidentDialogue.Page.MARKET and panel.market_controls.visible and panel.market_goods["potato"].visible, "Actual market tab shows carried goods")
	check(get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "Market fits default viewport")
	check(not panel.market_goods["egg"].visible and panel.market_funds.text.contains("0 skilling"), "Hide unavailable sales; show funds")
	var before := balance()
	var cash_before := VillageEconomy.purse(ID)
	var price := VillageEconomy.unit_price(ID, "potato", false)
	var stock_before := VillageSocial.stock_amount(ID, "potato")
	panel.market_quantity.value = 2
	await settle()
	await click(panel.market_goods["potato"])
	check(VillageEconomy.wallet == price * 2 and VillageEconomy.purse(ID) == cash_before - price * 2 and balance() == before, "Actual sale transfers exact cash")
	check(Inventory.get_amount("potato") == 3 and VillageSocial.stock_amount(ID, "potato") == stock_before + 2, "Actual sale moves exact stock")
	var sold: InventorySlot = VillageSocial.residents[ID]["stock"]["potato"]
	check(sold.food_batches[0]["freshness"] == 100 and sold.food_batches[0]["amount"] == 2, "Exact aged lots reach NPC")
	check(world.hud.wallet_label.text == "Skilling: %d" % VillageEconomy.wallet and panel.market_funds.text.contains(str(VillageEconomy.wallet) + " skilling"), "Both wallet displays refresh")
	check(VillageSocial.trust(ID) == VillageSocial.START_TRUST + 1, "First cash trade awards existing daily trust")
	await mode(true)
	check(panel.market_equipment[HouseEquipment.RACK].visible and panel.market_orders["hen"].visible, "Cash orders visible under buy")
	check(panel.market_goods["potato"].disabled, "Unaffordable purchase disabled")
	# Sell a second lot to increase funds, then buy a real aged potato back.
	await mode(false)
	panel.market_quantity.value = 5
	await settle()
	await click(panel.market_goods["wood"])
	check(VillageSocial.trust(ID) == VillageSocial.START_TRUST + 1 and balance() == before, "Repeat sale cannot farm trust or mint coins")
	await mode(true)
	panel.market_quantity.value = 1
	await settle()
	var buy_price := VillageEconomy.unit_price(ID, "potato", true)
	var old_wallet := VillageEconomy.wallet
	check(buy_price > price and not panel.market_goods["potato"].disabled, "Buy price includes spread")
	await click(panel.market_goods["potato"])
	check(VillageEconomy.wallet == old_wallet - buy_price and balance() == before and Inventory.get_amount("potato") == 4, "Actual buy transfers money and real stock")
	check(Inventory.slots[4].food_batches[0]["freshness"] == 100, "Bought food retains its original age")
	# Quotes respond to stock, scarcity, season and trust.
	var prior_stock: Dictionary = VillageSocial.residents[ID]["stock"].duplicate()
	var prior_trust := VillageSocial.trust(ID)
	VillageSocial.residents[ID]["stock"].clear()
	set_weather(12.0)
	var scarce := VillageEconomy.unit_price(ID, "egg", false)
	VillageSocial.add_stock_limited(ID, "egg", 70)
	check(VillageEconomy.unit_price(ID, "egg", false) < scarce, "Scarcity raises sell price versus abundance")
	VillageSocial.residents[ID]["stock"].clear()
	var warm_wood := VillageEconomy.unit_price(ID, "wood", true)
	set_weather(-12.0)
	check(VillageEconomy.unit_price(ID, "wood", true) > warm_wood, "Cold raises demand for scarce wood")
	VillageSocial.residents[ID]["trust"] = VillageSocial.TRUSTED
	var trusted := VillageEconomy.unit_price(ID, "raw_game", true)
	VillageSocial.residents[ID]["trust"] = VillageSocial.START_TRUST
	check(trusted < VillageEconomy.unit_price(ID, "raw_game", true), "Trust gives cash buying discount")
	for item_id in VillageEconomy.PRICES:
		check(VillageEconomy.unit_price(ID, item_id, true) > VillageEconomy.unit_price(ID, item_id, false), "No immediate arbitrage: " + item_id)
	VillageSocial.residents[ID]["stock"] = prior_stock
	VillageSocial.residents[ID]["trust"] = prior_trust
	set_weather(14.0)
	# Each new production route gets a real sale; raw foods remain raw in stock.
	await key(KEY_ESCAPE)
	Inventory.slots[0] = null
	Inventory.slots[1] = null
	Inventory.slots[2] = null
	Inventory.slots[3] = null
	Inventory._notify_inventory_changed()
	var products := ["raw_fish", "raw_game", "egg", "wool", "wild_berries", "dried_fish"]
	for item_id in products:
		check(Inventory.add_item(item_id, 1) == 0, "Product fits: " + item_id)
		var coins := VillageEconomy.wallet
		check(VillageEconomy.trade(resident, item_id, 1, false)["ok"] and VillageEconomy.wallet > coins and VillageSocial.stock_amount(ID, item_id) == 1, "Real paid sale: " + item_id)
	check(balance() == before, "All product sales conserve coins")
	# Full/empty money and inventory protections, no partial mutation.
	var saved_purse := VillageEconomy.purse(ID)
	VillageEconomy.purses[ID] = 0
	var snapshot := VillageSocial.capture_state()
	check(not VillageEconomy.trade(resident, "wood", 1, false)["ok"] and VillageSocial.capture_state() == snapshot, "Empty NPC purse cannot buy")
	VillageEconomy.purses[ID] = VillageEconomy.MAX_PURSE
	var funds := VillageEconomy.wallet
	check(not VillageEconomy.trade(resident, "potato", 1, true)["ok"] and VillageSocial.capture_state() == snapshot and VillageEconomy.wallet == funds, "Full NPC purse rejects purchase without mutation")
	VillageEconomy.purses[ID] = saved_purse
	var original_hotbar := Inventory.slots.duplicate()
	for i in range(Inventory.MAX_SLOTS):
		Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item("axe"), 1)
	Inventory._notify_inventory_changed()
	VillageEconomy.wallet = 130
	check(not VillageEconomy.trade(resident, "potato", 1, true)["ok"] and VillageSocial.capture_state() == snapshot and VillageEconomy.wallet == 130, "Full hotbar rejects cash purchase atomically")
	Inventory.slots.assign(original_hotbar)
	Inventory._notify_inventory_changed()
	check(not VillageEconomy.trade(resident, "axe", 1, false)["ok"] and not VillageEconomy.trade(resident, "wood", 0, true)["ok"] and not VillageEconomy.trade(resident, "wood", 21, true)["ok"], "Invalid items and quantities rejected")
	# NPC's last reserves remain protected even with a rich player.
	VillageSocial.residents[ID]["stock"].clear()
	VillageSocial.add_stock_limited(ID, "potato", 2)
	VillageSocial.add_stock_limited(ID, "wood", 4)
	set_weather(-8.0)
	check(not VillageEconomy.trade(resident, "potato", 1, true)["ok"] and not VillageEconomy.trade(resident, "wood", 1, true)["ok"], "Protect vital NPC food and fuel")
	clock(12)
	await settle()
	check(not VillageEconomy.trade(resident, "wood", 1, false)["ok"], "Cash market closed during lunch")
	await visit(resident)
	# Cash purchases for installed services and animals share old limits.
	set_weather(14.0)
	VillageSocial.add_stock_limited(ID, "wood", 10)
	VillageEconomy.wallet = 130
	VillageEconomy.purses[ID] = 30
	var wood_before := Inventory.get_amount("wood")
	var service_total := balance()
	await key(KEY_E)
	await click(panel.market_tab)
	await mode(true)
	await click(panel.market_orders["hen"])
	check(coop.animals.size() == 1 and market.remaining("hen") == 1 and Inventory.get_amount("wood") == wood_before and balance() == service_total, "Actual skilling purchase delivers animal without wood payment")
	check(market.buy(resident, "hen")["ok"] and market.remaining("hen") == 0 and coop.animals.size() == 2, "Cash and barter use one shared quota")
	check(not market.buy(resident, "hen", true)["ok"], "Cannot bypass livestock quota with cash")
	await click(panel.market_orders["oats"])
	check(Inventory.get_amount("oats") == 8 and market.remaining("oats") == 1, "Cash seed/feed order")
	var rack_price := VillageEconomy.service_price(ID, HouseEquipment.OFFERS[HouseEquipment.RACK]["cost"])
	old_wallet = VillageEconomy.wallet
	await click(panel.market_equipment[HouseEquipment.RACK])
	check(HouseEquipment.has_equipment(HouseEquipment.RACK) and VillageEconomy.wallet == old_wallet - rack_price, "Cash installation paid exactly once")
	check(not VillageSocial.buy_equipment(resident, HouseEquipment.RACK, true)["ok"] and HouseEquipment.has_equipment(HouseEquipment.RACK), "Repeat equipment purchase rejected")
	await key(KEY_ESCAPE)
	# Raw market goods can become food, without resetting freshness or free wood.
	var raw := ItemDatabase.get_item("raw_fish")
	VillageSocial.add_stock_limited(ID, "raw_fish", 2, [{"amount": 2, "freshness": floori(raw.full_freshness() / 2.0)}])
	var fuel := VillageSocial.stock_amount(ID, "wood")
	VillageLife._cook_traded_food(ID)
	var cooked: InventorySlot = VillageSocial.residents[ID]["stock"]["cooked_fish"]
	check(VillageSocial.stock_amount(ID, "raw_fish") == 0 and cooked.amount == 2 and VillageSocial.stock_amount(ID, "wood") == fuel - 1, "NPC cooks real fish with real fuel")
	check(cooked.food_batches[0]["freshness"] == floori(ItemDatabase.get_item("cooked_fish").full_freshness() / 2.0), "Cooking preserves freshness fraction")
	VillageLife.lives[ID]["satiety"] = 50.0
	VillageSocial.residents[ID]["stock"].erase("potato")
	VillageLife._consume_food(ID)
	check(VillageSocial.stock_amount(ID, "cooked_fish") == 1 and VillageLife.lives[ID]["satiety"] == 74.0, "NPC consumes traded cooked fish")
	# External trade buys only real surplus once each seventh day.
	while GameTime.total_day < 7:
		GameTime.advance_day()
	VillageEconomy.purses[ID] = 0
	VillageSocial.add_stock_limited(ID, "wool", 8)
	VillageSocial.residents["olav"]["stock"].clear()
	VillageLife.lives["olav"]["last_work_day"] = GameTime.total_day
	VillageEconomy.purses["olav"] = 0
	clock(16, 59)
	GameTime.advance_minute()
	check(VillageEconomy.last_export_day == 7 and VillageSocial.stock_amount(ID, "wool") == 2 and VillageEconomy.purse(ID) == 6 * VillageEconomy.PRICES["wool"], "Actual clock exports six surplus units for coins")
	check(VillageEconomy.purse("olav") == 0, "No outside income without actual surplus")
	var export_state := VillageEconomy.capture_state()
	GameTime.minute_advanced.emit()
	check(VillageEconomy.capture_state() == export_state and VillageSocial.stock_amount(ID, "wool") == 2, "Duplicate minute cannot repeat export")
	# Save exact economics, village stock, livestock and installed equipment.
	world.restore_location(FarmWorld.FARM, Vector2(62, 57))
	var live := SaveManager.capture_state(world)
	check(live["version"] == SaveManager.SAVE_VERSION and SaveManager.validate_state(live, template), "Valid v20 economy snapshot")
	check(SaveManager.save_game(path), "Save economy")
	check(await SaveManager.load_game(path), "Load economy")
	refresh()
	check(VillageEconomy.capture_state() == export_state and world.hud.wallet_label.text == "Skilling: %d" % VillageEconomy.wallet, "Wallet, purses, export quota and HUD restored")
	check(VillageSocial.stock_amount(ID, "wool") == 2 and HouseEquipment.has_equipment(HouseEquipment.RACK) and market.remaining("hen") == 2, "Stock, installations and new-day quotas restored")
	var invalid := live.duplicate(true)
	invalid["economy"]["wallet"] = -1
	check(not SaveManager.validate_state(invalid, template), "Reject negative wallet")
	invalid = live.duplicate(true)
	invalid["economy"]["purses"][ID] = VillageEconomy.MAX_PURSE + 1
	check(not SaveManager.validate_state(invalid, template), "Reject oversized purse")
	invalid = live.duplicate(true)
	invalid["economy"]["last_export_day"] = 6
	check(not SaveManager.validate_state(invalid, template), "Reject impossible export day")
	invalid = live.duplicate(true)
	invalid["economy"]["purses"].erase("olav")
	check(not SaveManager.validate_state(invalid, template), "Reject missing NPC purse")
	invalid = live.duplicate(true)
	invalid.erase("economy")
	check(not SaveManager.validate_state(invalid, template), "Reject missing current economy")
	write_save(legacy)
	check(await SaveManager.load_game(path), "Load authentic v19")
	refresh()
	check(VillageEconomy.wallet == 0 and VillageEconomy.purses == VillageEconomy.START_PURSES and Inventory.get_amount("potato") == 5, "Migration retains items; initializes only economy")
	construction = world.get_node("Construction")
	chest = construction.structures.get(chest_cell)
	check(construction.structures.has(COOP) and is_instance_valid(chest) and chest.slots[0].amount == 1, "v19 migration retains existing housing and exact chest contents")
	await visit(resident)
	VillageLife._mark_dead(ID, "Sykdom")
	VillageLife.life_changed.emit(ID)
	check(not VillageEconomy.trade(resident, "wood", 1, false)["ok"] and VillageSocial.equipment_seller() == "olav", "Dead trader cannot trade; successor assumes village orders")
	check(await SaveManager.start_new_game(), "Start new economy")
	refresh()
	check(VillageEconomy.capture_state() == {"wallet": 0, "purses": VillageEconomy.START_PURSES, "last_export_day": 0}, "Fresh game resets economy")
	template.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("ECONOMY TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
