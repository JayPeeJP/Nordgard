extends Node

signal changed

# Fictional gameplay prices, in skilling. Coins are a wallet, not items.
const PRICES := {
	"wood": 4, "plank": 5, "potato": 4, "carrot": 3, "dried_potato": 7, "dried_carrot": 5,
	"wild_berries": 3, "raw_fish": 8, "raw_game": 11, "cooked_fish": 11, "cooked_game": 14,
	"dried_fish": 13, "dried_game": 16, "egg": 7, "wool": 12, "oats": 2, "hay": 2
}
const START_PURSES := {"ingeborg": 60, "olav": 45, "sigrid": 50}
const MAX_PURSE := 250
const MAX_WALLET := 1000000
const MAX_QUANTITY := 20
const EXPORT_INTERVAL := 7
const EXPORT_LIMIT := 6

var wallet := 0
var purses: Dictionary = {}
var last_export_day := 0


func _ready() -> void:
	reset_to_start()
	# VillageLife's daily work and neighbor aid run first.
	GameTime.minute_advanced.connect(_on_minute)


func reset_to_start() -> void:
	wallet = 0
	purses = START_PURSES.duplicate()
	last_export_day = 0
	changed.emit()


func purse(id: String) -> int:
	return int(purses.get(id, 0))


# Individual stock, local food/fuel need, season and trust influence price.
# The buy/sell spread is deliberately wider than the full price variation:
# acquiring and immediately reselling the same article cannot create coins.
func demand(id: String, item_id: String) -> float:
	var stock := VillageSocial.stock_amount(id, item_id)
	var pressure := lerpf(1.2, 0.8, clampf(float(stock) / 40.0, 0.0, 1.0))
	var item := ItemDatabase.get_item(item_id)
	if item == null:
		return 1.0
	if item.is_edible() or item_id in ["raw_fish", "raw_game"]:
		if VillageSocial.food_points(id) < VillageLife.FOOD_PER_DAY * 2:
			pressure += 0.2
		elif GameTime.get_season() == "Vinter":
			pressure += 0.1
	elif item_id == "wood" and stock < 12 and (Weather.current_temperature < 8.0 or GameTime.get_season() == "Vinter"):
		pressure += 0.2
	return clampf(pressure, 0.8, 1.4)


func unit_price(id: String, item_id: String, buying: bool) -> int:
	if not PRICES.has(item_id) or not purses.has(id):
		return 0
	var base: int = PRICES[item_id]
	var pressure := demand(id, item_id)
	var trusted := VillageSocial.trust(id) >= VillageSocial.TRUSTED
	if buying:
		return maxi(2, ceili(base * 1.4 * pressure * (0.9 if trusted else 1.0)))
	return maxi(1, floori(base * 0.6 * pressure * (1.1 if trusted else 1.0)))


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func access_status(resident: Node) -> Dictionary:
	if not VillageSocial._valid_resident(resident) or not VillageLife.is_alive(resident.profile.resident_id):
		return _fail("Gå nærmere en levende innbygger.")
	if resident.activity != VillageResident.Activity.WORK:
		return _fail("Handelen er åpen i arbeidstiden.")
	return {"ok": true, "reason": ""}


func payment_status(seller: String, cost: int) -> Dictionary:
	if not purses.has(seller) or cost <= 0:
		return _fail("Ugyldig betaling.")
	if wallet < cost:
		return _fail("Du har ikke nok skilling.")
	if purse(seller) + cost > MAX_PURSE:
		return _fail("Pengekassen er full. Selg noen varer først.")
	return {"ok": true, "reason": ""}


func service_price(id: String, wood_cost: int) -> int:
	return maxi(1, ceili(wood_cost * 4.0 * (0.9 if VillageSocial.trust(id) >= VillageSocial.TRUSTED else 1.0)))


# Service callers check payment and the actual installation/order before use.
# No signal is sent mid-transaction; observers see the complete result.
func apply_payment(seller: String, cost: int) -> void:
	wallet -= cost
	purses[seller] = purse(seller) + cost


func _plan(resident: Node, item_id: String, quantity: int, buying: bool) -> Dictionary:
	var access := access_status(resident)
	if not access["ok"]:
		return access
	if not PRICES.has(item_id) or quantity < 1 or quantity > MAX_QUANTITY:
		return _fail("Ugyldig vare eller mengde.")
	var id: String = resident.profile.resident_id
	var total := quantity * unit_price(id, item_id, buying)
	if buying:
		if VillageSocial.stock_amount(id, item_id) < quantity:
			return _fail("Ikke nok på lager.")
		var item := ItemDatabase.get_item(item_id)
		if item.is_edible() and VillageSocial.food_points(id) - quantity * roundi(item.satiety_restore) < VillageLife.FOOD_PER_DAY:
			return _fail("Jeg trenger maten selv.")
		if item_id in ["raw_fish", "raw_game"] and VillageSocial.food_points(id) < VillageLife.FOOD_PER_DAY:
			return _fail("Jeg trenger råvarene til matlaging.")
		if item_id == "wood" and (Weather.current_temperature < 8.0 or GameTime.get_season() == "Vinter") and VillageSocial.stock_amount(id, item_id) - quantity < VillageLife.WOOD_TARGET:
			return _fail("Jeg trenger veden selv.")
		var payment := payment_status(id, total)
		if not payment["ok"]:
			return payment
		if Inventory.get_available_capacity(item_id) < quantity:
			return _fail("Ikke nok plass i hurtiglinjen.")
		return {"ok": true, "reason": "", "total": total, "id": id}
	if Inventory.get_amount(item_id) < quantity:
		return _fail("Du har ikke nok av varen.")
	if VillageSocial.stock_amount(id, item_id) + quantity > VillageSocial.STOCK_LIMIT:
		return _fail("Varelageret er fullt.")
	if purse(id) < total:
		return _fail("Jeg har ikke nok skilling.")
	if wallet + total > MAX_WALLET:
		return _fail("Pengepungen er full.")
	var plan := Inventory.plan_exchange(item_id, quantity)
	if plan.is_empty():
		return _fail("Varen er ikke tilgjengelig.")
	return {"ok": true, "reason": "", "total": total, "id": id, "plan": plan}


func trade_status(resident: Node, item_id: String, quantity: int, buying: bool) -> Dictionary:
	var plan := _plan(resident, item_id, quantity, buying)
	return {"ok": plan["ok"], "reason": plan["reason"]}


func trade(resident: Node, item_id: String, quantity: int, buying: bool) -> Dictionary:
	var result := _plan(resident, item_id, quantity, buying)
	if not result["ok"]:
		return result
	var id: String = result["id"]
	var total: int = result["total"]
	if buying:
		var batches := VillageSocial.take_stock(id, item_id, quantity)
		apply_payment(id, total)
		VillageSocial._award(id, "last_trade_day", 1)
		# Capacity was checked synchronously; not a partial purchase.
		Inventory.add_item(item_id, quantity, batches)
	else:
		var plan: Dictionary = result["plan"]
		VillageSocial.add_stock_limited(id, item_id, quantity, plan["outgoing_batches"])
		purses[id] = purse(id) - total
		wallet += total
		VillageSocial._award(id, "last_trade_day", 1)
		Inventory.apply_exchange(plan)
	VillageSocial.resident_changed.emit(id)
	changed.emit()
	return {"ok": true, "reason": "%s %d × %s for %d skilling." % ["Kjøpte" if buying else "Solgte", quantity, ItemDatabase.get_item(item_id).display_name.to_lower(), total]}


# Weekly outside trade sells actual surplus to passing traders. No free
# money refill: no stock removed means no payment. Essential reserves and
# dead residents are protected, and a full purse blocks exports.
func _on_minute() -> void:
	if GameTime.hour != 17 or GameTime.minute != 0 or GameTime.total_day % EXPORT_INTERVAL != 0 or last_export_day == GameTime.total_day:
		return
	last_export_day = GameTime.total_day
	for id in VillageSocial.PROFILES:
		if not VillageLife.is_alive(id):
			continue
		var sold := 0
		# Non-essential products first; then only substantial food/fuel surpluses.
		for item_id in ["wool", "plank", "oats", "hay", "wood", "dried_potato", "dried_carrot", "dried_fish", "dried_game", "potato", "carrot", "egg", "wild_berries", "cooked_fish", "cooked_game"]:
			var price: int = PRICES[item_id]
			var item := ItemDatabase.get_item(item_id)
			while sold < EXPORT_LIMIT and purse(id) + price <= MAX_PURSE and VillageSocial.stock_amount(id, item_id) > 0:
				if item_id == "wood" and VillageSocial.stock_amount(id, item_id) <= 48:
					break
				if item.is_edible() and VillageSocial.food_points(id) - roundi(item.satiety_restore) < VillageLife.FOOD_PER_DAY * 7:
					break
				VillageSocial.take_stock(id, item_id, 1)
				purses[id] = purse(id) + price
				sold += 1
			if sold >= EXPORT_LIMIT:
				break
		if sold > 0:
			VillageSocial.resident_changed.emit(id)
	changed.emit()


func capture_state() -> Dictionary:
	return {"wallet": wallet, "purses": purses.duplicate(), "last_export_day": last_export_day}


func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		reset_to_start()
		return
	wallet = int(data["wallet"])
	purses.clear()
	for id in START_PURSES:
		purses[id] = int(data["purses"][id])
	last_export_day = int(data["last_export_day"])
	changed.emit()
