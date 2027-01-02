class_name LivestockMarket
extends Node

signal changed

var day := 0
var used: Dictionary = {}


func _ready() -> void:
	GameTime.day_changed.connect(func(_day: int) -> void: changed.emit())


func remaining(id: String) -> int:
	if not LivestockCatalog.MARKET_OFFERS.has(id):
		return 0
	return int(LivestockCatalog.MARKET_OFFERS[id]["limit"]) - (int(used.get(id, 0)) if day == GameTime.total_day else 0)


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func order_status(resident: Node, id: String, cash: bool = false) -> Dictionary:
	var result := _plan_order(resident, id, cash)
	return {"ok": result["ok"], "reason": result["reason"]}


func _plan_order(resident: Node, id: String, cash: bool = false) -> Dictionary:
	if not VillageSocial._valid_resident(resident):
		return _fail("Gå nærmere landhandleren.")
	if not LivestockCatalog.MARKET_OFFERS.has(id):
		return _fail("Ukjent bestilling.")
	var seller := VillageSocial.equipment_seller()
	if resident.profile.resident_id != seller:
		return _fail("Bestilles hos %s." % VillageSocial.PROFILES[seller].display_name if not seller.is_empty() else "Ingen selger tilgjengelig.")
	if resident.activity != VillageResident.Activity.WORK:
		return _fail("Bestill i arbeidstiden.")
	if remaining(id) <= 0:
		return _fail("Dagens kvote er brukt opp.")
	var offer: Dictionary = LivestockCatalog.MARKET_OFFERS[id]
	var pen: LivestockPen = null
	if LivestockCatalog.SPECIES.has(id):
		pen = get_parent().get_node("Construction").first_available_pen(id)
		if pen == null:
			return _fail("Du trenger ledig plass i %s." % ("hønsehuset" if id == "hen" else "sauefjøset"))
	var give: String = offer["give"]
	var cost: int = offer["cost"]
	if cash:
		if id == "sell_wool":
			return _fail("Selg ull under vanlig handel.")
		var cash_cost := VillageEconomy.service_price(seller, cost)
		var payment := VillageEconomy.payment_status(seller, cash_cost)
		if not payment["ok"]:
			return payment
		if offer["receive"] != "" and Inventory.get_available_capacity(offer["receive"]) < int(offer["amount"]):
			return _fail("Ikke plass i hurtiglinjen.")
		return {"ok": true, "reason": "", "pen": pen, "seller": seller, "offer": offer, "cash_cost": cash_cost}
	if VillageSocial.stock_amount(seller, give) + cost > VillageSocial.STOCK_LIMIT:
		return _fail("Lageret mitt er fullt.")
	var receive: String = offer["receive"]
	var quantity: int = offer["amount"] if receive != "" else 0
	if receive == "wood":
		var after := VillageSocial.stock_amount(seller, "wood") - quantity
		if after < 0:
			return _fail("Jeg har ikke nok ved.")
		if after < 4 and (Weather.current_temperature < 8.0 or GameTime.get_season() == "Vinter"):
			return _fail("Jeg trenger veden selv.")
	if not Inventory.has_item(give, cost):
		return _fail("Du har ikke nok %s." % ItemDatabase.get_item(give).display_name.to_lower())
	var plan := Inventory.plan_exchange(give, cost, receive, quantity)
	if plan.is_empty():
		return _fail("Ikke plass i hurtiglinjen.")
	return {"ok": true, "reason": "", "pen": pen, "plan": plan, "seller": seller, "offer": offer}


func buy(resident: Node, id: String, cash: bool = false) -> Dictionary:
	var result := _plan_order(resident, id, cash)
	if not result["ok"]:
		return result
	var pen: LivestockPen = result["pen"]
	if pen != null and not pen.add_animal():
		return _fail("Dyrebygget er fullt.")
	if day != GameTime.total_day:
		day = GameTime.total_day
		used.clear()
	used[id] = int(used.get(id, 0)) + 1
	var offer: Dictionary = result["offer"]
	if cash:
		VillageEconomy.apply_payment(result["seller"], result["cash_cost"])
		VillageSocial._award(result["seller"], "last_trade_day", 1)
		if offer["receive"] != "":
			Inventory.add_item(offer["receive"], offer["amount"])
		VillageSocial.resident_changed.emit(result["seller"])
		VillageEconomy.changed.emit()
	else:
		VillageSocial.record_livestock_trade(result["seller"], offer["give"], offer["cost"], offer["amount"] if offer["receive"] == "wood" else 0)
		Inventory.apply_exchange(result["plan"])
	changed.emit()
	if pen != null:
		return {"ok": true, "reason": "%s er levert til gården." % LivestockCatalog.SPECIES[id]["name"]}
	return {"ok": true, "reason": "Byttet er gjennomført."}


func capture_state() -> Dictionary:
	return {"day": day, "used": used.duplicate()} if day == GameTime.total_day and not used.is_empty() else {"day": 0, "used": {}}


func restore_state(data: Dictionary) -> void:
	day = int(data.get("day", 0))
	used.clear()
	for id in data.get("used", {}):
		used[id] = int(data["used"][id])
	changed.emit()
