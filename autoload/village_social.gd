extends Node

signal resident_changed(resident_id: String)

const START_TRUST := 25
const TRUSTED := 50
const MAX_TRUST := 100
const STOCK_LIMIT := 200 # per item
const GOODS := ["wood", "potato", "carrot", "dried_potato", "dried_carrot"]
const LEGACY_STOCK_GOODS := GOODS + ["wool"]
const FOOD_STOCK_GOODS := GOODS + ["wild_berries", "egg", "cooked_fish", "cooked_game", "dried_fish", "dried_game"]
const STOCK_GOODS := FOOD_STOCK_GOODS + ["wool", "plank", "raw_fish", "raw_game", "oats", "hay"]
const DAY_FIELDS := ["last_choice_day", "last_gift_day", "last_trade_day"]
const PROFILES := {
	"ingeborg": preload("res://data/residents/ingeborg.tres"),
	"olav": preload("res://data/residents/olav.tres"),
	"sigrid": preload("res://data/residents/sigrid.tres")
}
var residents: Dictionary = {}


func _ready() -> void:
	reset_to_start()
	GameTime.minute_advanced.connect(_age_stock)


func reset_to_start() -> void:
	residents.clear()
	for id in PROFILES:
		var profile: ResidentProfile = PROFILES[id]
		var stock := {}
		for item_id in profile.starting_stock:
			stock[item_id] = InventorySlot.new(ItemDatabase.get_item(item_id), int(profile.starting_stock[item_id]))
		residents[id] = {"trust": START_TRUST, "last_choice_day": 0, "last_gift_day": 0, "last_trade_day": 0, "stock": stock}
		resident_changed.emit(id)


func trust(id: String) -> int:
	return int(residents[id]["trust"]) if residents.has(id) else 0


func trust_label(id: String) -> String:
	var value := trust(id)
	if value >= 75:
		return "Nær"
	if value >= TRUSTED:
		return "Tillitsfull"
	if value < 15:
		return "Mistenksom"
	return "Bekjent" if value >= 35 else "Ukjent"


func stock_amount(id: String, item_id: String) -> int:
	if not residents.has(id):
		return 0
	var slot: InventorySlot = residents[id]["stock"].get(item_id)
	return slot.amount if slot != null else 0


func stock_days(id: String, item_id: String) -> int:
	var slot: InventorySlot = residents[id]["stock"].get(item_id) if residents.has(id) else null
	return slot.remaining_days(ItemData.CARRIED_DECAY) if slot != null else 0


func _valid_resident(resident: Node) -> bool:
	return is_instance_valid(resident) and resident is VillageResident and resident.can_use() and PROFILES.has(resident.profile.resident_id)


func _award(id: String, field: String, delta: int) -> bool:
	if residents[id][field] == GameTime.total_day:
		return false
	residents[id][field] = GameTime.total_day
	residents[id]["trust"] = clampi(trust(id) + delta, 0, MAX_TRUST)
	return true


func can_choose(id: String) -> bool:
	return residents.has(id) and residents[id]["last_choice_day"] != GameTime.total_day


func choose_intention(resident: Node, helpful: bool) -> String:
	if not _valid_resident(resident):
		return "Du er for langt unna."
	var id: String = resident.profile.resident_id
	if not _award(id, "last_choice_day", 2 if helpful else -2):
		return "Vi har snakket om dette i dag."
	resident_changed.emit(id)
	return "Det setter jeg pris på. Vi trenger hverandre her." if helpful else "Jeg forstår. Men her i bygda trenger vi hverandre."


func greeting(id: String) -> String:
	var profile: ResidentProfile = PROFILES[id]
	if trust(id) >= TRUSTED:
		return "Så godt å se deg igjen! " + profile.greeting
	if trust(id) < 15:
		return "Hva vil du meg?"
	return profile.greeting


func dialogue_line(id: String, topic: String) -> String:
	var profile: ResidentProfile = PROFILES[id]
	var context := ""
	if topic == "weather":
		context = "Det er %s, %d °C og %s. " % [GameTime.get_season().to_lower(), roundi(Weather.current_temperature), Weather.current_weather.to_lower()]
	elif topic == "winter":
		if GameTime.get_season() == "Vinter":
			context = "Nå er vinteren her. "
		else:
			context = "Det er %d dager til vinteren. " % (GameTime.days_per_season * 3 + 1 - GameTime.day)
	return context + str(profile.dialogue.get(topic, profile.greeting))


func offer_details(id: String, index: int) -> Dictionary:
	if not PROFILES.has(id):
		return {}
	var offers: Array = PROFILES[id].trade_offers
	if index < 0 or index >= offers.size():
		return {}
	var offer: Dictionary = offers[index].duplicate()
	offer["cost"] = int(offer["trusted_cost"] if trust(id) >= TRUSTED else offer["cost"])
	return offer


func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _plan_trade(resident: Node, index: int) -> Dictionary:
	if not _valid_resident(resident):
		return _failure("Du er for langt unna.")
	if resident.activity != VillageResident.Activity.WORK:
		return _failure("Byttehandel er åpen i arbeidstiden.")
	var id: String = resident.profile.resident_id
	var offer := offer_details(id, index)
	if offer.is_empty():
		return _failure("Ukjent bytte.")
	var give: String = offer["give"]
	var receive: String = offer["receive"]
	var cost: int = offer["cost"]
	var quantity: int = offer["amount"]
	var stock: Dictionary = residents[id]["stock"]
	var source: InventorySlot = stock.get(receive)
	if source == null or source.amount < quantity:
		return _failure("Utsolgt.")
	# Protect the last day's supply. Payment in food is counted too.
	var receiving_item := ItemDatabase.get_item(receive)
	var giving_item := ItemDatabase.get_item(give)
	var food_after := food_points(id) + cost * roundi(giving_item.satiety_restore) - quantity * roundi(receiving_item.satiety_restore)
	if receiving_item.is_edible() and food_after < 24 and food_after < food_points(id):
		return _failure("Jeg må beholde nok mat til meg selv.")
	if receive == "wood" and (Weather.current_temperature < 8.0 or GameTime.get_season() == "Vinter") and source.amount - quantity < 4:
		return _failure("Jeg trenger veden til å holde varmen.")
	if stock_amount(id, give) + cost > STOCK_LIMIT:
		return _failure("NPCens lager er fullt.")
	if not Inventory.has_item(give, cost):
		return _failure("Du har ikke nok varer.")
	var plan := Inventory.plan_exchange(give, cost, receive, quantity, source.peek_batches(quantity))
	if plan.is_empty():
		return _failure("Ikke nok plass i hurtiglinjen.")
	return {"ok": true, "reason": "", "offer": offer, "plan": plan}


func trade_status(resident: Node, index: int) -> Dictionary:
	var result := _plan_trade(resident, index)
	return {"ok": result["ok"], "reason": result["reason"]}


func trade(resident: Node, index: int) -> Dictionary:
	var result := _plan_trade(resident, index)
	if not result["ok"]:
		return result
	var id: String = resident.profile.resident_id
	var offer: Dictionary = result["offer"]
	var plan: Dictionary = result["plan"]
	var stock: Dictionary = residents[id]["stock"]
	var source: InventorySlot = stock[offer["receive"]]
	source.take(int(offer["amount"]))
	if source.is_empty():
		stock.erase(offer["receive"])
	_add_stock(id, offer["give"], int(offer["cost"]), plan["outgoing_batches"])
	var before := trust(id)
	_award(id, "last_trade_day", 1)
	var gained := trust(id) - before
	Inventory.apply_exchange(plan)
	resident_changed.emit(id)
	return {"ok": true, "reason": "Byttet gjennomført. +%d tillit." % gained if gained > 0 else "Byttet gjennomført."}


func gift_status(resident: Node, item_id: String) -> Dictionary:
	if not _valid_resident(resident):
		return _failure("Du er for langt unna.")
	var id: String = resident.profile.resident_id
	if item_id not in GOODS:
		return _failure("Dette kan ikke gis som gave.")
	if residents[id]["last_gift_day"] == GameTime.total_day:
		return _failure("Du har allerede gitt en gave i dag.")
	if stock_amount(id, item_id) >= STOCK_LIMIT:
		return _failure("NPCens lager er fullt.")
	if not Inventory.has_item(item_id):
		return _failure("Du har ikke varen.")
	return {"ok": true, "reason": ""}


func give_gift(resident: Node, item_id: String) -> Dictionary:
	var result := gift_status(resident, item_id)
	if not result["ok"]:
		return result
	var plan := Inventory.plan_exchange(item_id, 1)
	if plan.is_empty():
		return _failure("Varen er ikke tilgjengelig.")
	var id: String = resident.profile.resident_id
	_add_stock(id, item_id, 1, plan["outgoing_batches"])
	var before := trust(id)
	_award(id, "last_gift_day", 4)
	var gained := trust(id) - before
	Inventory.apply_exchange(plan)
	resident_changed.emit(id)
	return {"ok": true, "reason": "Takk for gaven! +%d tillit." % gained if gained > 0 else "Takk for gaven!"}


func _add_stock(id: String, item_id: String, amount: int, batches: Array) -> void:
	var stock: Dictionary = residents[id]["stock"]
	if not stock.has(item_id):
		stock[item_id] = InventorySlot.new(ItemDatabase.get_item(item_id))
	(stock[item_id] as InventorySlot).add(amount, batches)


func _age_stock() -> void:
	for id in residents:
		var stock: Dictionary = residents[id]["stock"]
		var changed := false
		for item_id in stock.keys():
			var slot: InventorySlot = stock[item_id]
			if not slot.item.is_perishable():
				continue
			var days := slot.remaining_days()
			var spoiled := slot.age(ItemData.CELLAR_DECAY)
			changed = changed or spoiled > 0 or days != slot.remaining_days()
			if slot.is_empty():
				stock.erase(item_id)
		if changed:
			resident_changed.emit(id)


func capture_state() -> Dictionary:
	var result := {}
	for id in residents:
		var state: Dictionary = residents[id]
		var entry := {"trust": trust(id), "stock": {}}
		for field in DAY_FIELDS:
			entry[field] = state[field]
		for item_id in state["stock"]:
			entry["stock"][item_id] = (state["stock"][item_id] as InventorySlot).snapshot()
		result[id] = entry
	return result


# SaveManager validates all entries and batches first.
func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		reset_to_start()
		return
	residents.clear()
	for id in PROFILES:
		var entry: Dictionary = data[id]
		var state := {"trust": int(entry["trust"]), "stock": {}}
		for field in DAY_FIELDS:
			state[field] = int(entry[field])
		for item_id in entry["stock"]:
			var slot: Dictionary = entry["stock"][item_id]
			state["stock"][item_id] = InventorySlot.new(ItemDatabase.get_item(item_id), int(slot["amount"]), slot["food_batches"])
		residents[id] = state
		resident_changed.emit(id)


# Shared reserve/transfer primitives for the living village. These use the
# same slots and freshness batches as player barter, not a parallel supply.
func food_points(id: String) -> int:
	var result := 0
	if not residents.has(id):
		return result
	for slot: InventorySlot in residents[id]["stock"].values():
		if slot.item.is_edible():
			result += slot.amount * roundi(slot.item.satiety_restore)
	return result


func add_stock_limited(id: String, item_id: String, quantity: int, batches: Array = []) -> int:
	var count := clampi(quantity, 0, STOCK_LIMIT - stock_amount(id, item_id))
	if count <= 0:
		return 0
	# Trim supplied batches if capacity clipped the requested transfer.
	var actual := batches
	if not batches.is_empty() and count < quantity:
		var incoming := InventorySlot.new(ItemDatabase.get_item(item_id), quantity, batches)
		actual = incoming.take(count)
	_add_stock(id, item_id, count, actual)
	return count


func take_stock(id: String, item_id: String, quantity: int) -> Array[Dictionary]:
	var stock: Dictionary = residents[id]["stock"]
	var slot: InventorySlot = stock.get(item_id)
	if slot == null:
		return []
	var lots := slot.take(quantity)
	if slot.is_empty():
		stock.erase(item_id)
	return lots


func oldest_food(id: String, eligible: Array = FOOD_STOCK_GOODS) -> String:
	var oldest := ""
	var freshness := INF
	for item_id in eligible:
		var slot: InventorySlot = residents[id]["stock"].get(item_id)
		if slot == null or not slot.item.is_edible() or slot.food_batches.is_empty():
			continue
		var remaining := float(slot.food_batches[0]["freshness"])
		if remaining < freshness:
			freshness = remaining
			oldest = item_id
	return oldest


# The landhandler sells installation services rather than inventory items.
# If she dies, the next living resident takes over these essential orders.
func equipment_seller() -> String:
	for id in ["ingeborg", "olav", "sigrid"]:
		if VillageLife.is_alive(id):
			return id
	return ""


func equipment_status(resident: Node, id: String, cash: bool = false) -> Dictionary:
	if not _valid_resident(resident):
		return _failure("Du er for langt unna.")
	var seller := equipment_seller()
	if seller.is_empty():
		return _failure("Ingen i bygda kan ta imot bestillinger lenger.")
	if resident.profile.resident_id != seller:
		return _failure("Bestilles hos %s." % PROFILES[seller].display_name)
	if not HouseEquipment.OFFERS.has(id):
		return _failure("Ukjent utstyr.")
	if HouseEquipment.has_equipment(id):
		return _failure("Allerede montert hjemme.")
	if resident.activity != VillageResident.Activity.WORK:
		return _failure("Bestill i arbeidstiden.")
	var cost: int = HouseEquipment.OFFERS[id]["cost"]
	if cash:
		return VillageEconomy.payment_status(seller, VillageEconomy.service_price(seller, cost))
	if not Inventory.has_item("wood", cost):
		return _failure("Du har ikke nok ved.")
	if stock_amount(resident.profile.resident_id, "wood") + cost > STOCK_LIMIT:
		return _failure("Vedlageret mitt er fullt. Kom tilbake senere.")
	return {"ok": true, "reason": ""}


func buy_equipment(resident: Node, id: String, cash: bool = false) -> Dictionary:
	var result := equipment_status(resident, id, cash)
	if not result["ok"]:
		return result
	var cost: int = HouseEquipment.OFFERS[id]["cost"]
	var seller: String = resident.profile.resident_id
	if cash:
		VillageEconomy.apply_payment(seller, VillageEconomy.service_price(seller, cost))
		_award(seller, "last_trade_day", 1)
		HouseEquipment.install(id)
		resident_changed.emit(seller)
		VillageEconomy.changed.emit()
		return {"ok": true, "reason": "%s er montert hjemme på gården." % HouseEquipment.OFFERS[id]["name"]}
	var plan := Inventory.plan_exchange("wood", cost)
	if plan.is_empty():
		return _failure("Du har ikke nok ved.")
	_add_stock(seller, "wood", cost, [])
	_award(seller, "last_trade_day", 1)
	HouseEquipment.install(id)
	Inventory.apply_exchange(plan)
	resident_changed.emit(seller)
	return {"ok": true, "reason": "%s er montert hjemme på gården." % HouseEquipment.OFFERS[id]["name"]}

# The livestock order service checks stock and payment before committing.
# Keep received wool and wood in the existing village stock ledger.
func record_livestock_trade(id: String, give_id: String, cost: int, receive_wood: int = 0) -> void:
	if receive_wood > 0:
		take_stock(id, "wood", receive_wood)
	_add_stock(id, give_id, cost, [])
	_award(id, "last_trade_day", 1)
	resident_changed.emit(id)
