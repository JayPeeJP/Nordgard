extends Node

signal life_changed(resident_id: String)
signal resident_died(resident_id: String)

# Game balance values, not real-life physiological rates.
const FOOD_PER_DAY := 24
const FUEL_HOURS := 6
const FOOD_TARGET := 24
const WOOD_TARGET := 4
const HELP_TRUST := 6
const KINDS := ["food", "wood"]
const CAUSES := ["Sult", "Kulde", "Sykdom", "Varme", "Sult og kulde"]

var lives: Dictionary = {}


func _ready() -> void:
	reset_to_start()
	GameTime.minute_advanced.connect(_on_minute)


func _default_request() -> Dictionary:
	return {"active": false, "progress": 0, "last_completed_day": 0, "last_resolved_day": 0}


func _default_life() -> Dictionary:
	return {"health": 100.0, "satiety": 90.0, "body_temperature": 37.0,
		"home_temperature": 14.0, "illness": 0.0, "fuel_hours": 0,
		"last_work_day": 0, "death_day": 0, "death_cause": "",
		"requests": {"food": _default_request(), "wood": _default_request()}}


func reset_to_start() -> void:
	lives.clear()
	for id in VillageSocial.PROFILES:
		lives[id] = _default_life()
	for id in lives:
		life_changed.emit(id)


func is_alive(id: String) -> bool:
	return lives.has(id) and float(lives[id]["health"]) > 0.0


func live_count() -> int:
	var count := 0
	for id in lives:
		if is_alive(id):
			count += 1
	return count


func _on_minute() -> void:
	if GameTime.minute != 0:
		return
	# Work happens once at the end of the workday. Rest/test time still uses
	# the same in-game clock; restoring a save never advances it.
	if GameTime.hour == 17:
		for id in lives:
			_work(id)
		_share_surplus()
	for id in lives:
		if is_alive(id):
			_simulate_hour(id)
			if is_alive(id):
				_resolve_requests(id)
	for id in lives:
		VillageSocial.resident_changed.emit(id)
		life_changed.emit(id)


func _consume_food(id: String) -> void:
	var state: Dictionary = lives[id]
	if state["satiety"] > 75.0:
		return
	var item_id := VillageSocial.oldest_food(id)
	if item_id.is_empty():
		return
	var item := ItemDatabase.get_item(item_id)
	VillageSocial.take_stock(id, item_id, 1)
	state["satiety"] = minf(100.0, float(state["satiety"]) + item.satiety_restore)


func _simulate_hour(id: String) -> void:
	var state: Dictionary = lives[id]
	state["satiety"] = maxf(0.0, float(state["satiety"]) - FOOD_PER_DAY / 24.0)
	_consume_food(id)

	var outside := Weather.current_temperature
	var cold := outside < 8.0
	if cold and int(state["fuel_hours"]) == 0 and VillageSocial.stock_amount(id, "wood") > 0:
		VillageSocial.take_stock(id, "wood", 1)
		state["fuel_hours"] = FUEL_HOURS
	var heated := int(state["fuel_hours"]) > 0
	var home_target := clampf(outside + 34.0, 8.0, 20.0) if heated else clampf(outside + 4.0, -50.0, 35.0)
	state["home_temperature"] = move_toward(float(state["home_temperature"]), home_target, 3.0)
	if heated:
		state["fuel_hours"] -= 1

	# The actual home and work interiors are abstracted for now. During work
	# hours clothing and a sheltered workplace offset some outdoor exposure.
	var ambient: float = state["home_temperature"]
	if GameTime.hour >= 7 and GameTime.hour < 17:
		var effective := PlayerVitals.get_outdoor_effective_temperature(outside, Weather.current_weather)
		ambient = minf(ambient, effective + 12.0) if effective < 8.0 else maxf(ambient, outside)
	state["body_temperature"] = move_toward(float(state["body_temperature"]), PlayerVitals.get_target_body_temperature(ambient), 0.75)

	var hungry := float(state["satiety"]) <= 0.0
	var freezing := float(state["body_temperature"]) < PlayerVitals.COLD_DAMAGE_THRESHOLD
	var hot := float(state["body_temperature"]) > PlayerVitals.HEAT_DAMAGE_THRESHOLD
	var stress := freezing or float(state["satiety"]) < 20.0
	state["illness"] = clampf(float(state["illness"]) + (1.25 if stress else -0.8), 0.0, 100.0)
	var ill := float(state["illness"]) >= 50.0
	var damage := (1.25 if hungry else 0.0) + (maxf(0.0, PlayerVitals.COLD_DAMAGE_THRESHOLD - float(state["body_temperature"])) * 0.35) + (maxf(0.0, float(state["body_temperature"]) - PlayerVitals.HEAT_DAMAGE_THRESHOLD) * 0.35) + (0.5 if ill else 0.0)
	if damage > 0.0:
		state["health"] = maxf(0.0, float(state["health"]) - damage)
	elif float(state["satiety"]) >= 60.0 and float(state["body_temperature"]) >= 36.0 and float(state["body_temperature"]) <= 38.0:
		state["health"] = minf(100.0, float(state["health"]) + 0.35)
	if float(state["health"]) <= 0.0:
		var cause := "Sykdom"
		if hungry and freezing:
			cause = "Sult og kulde"
		elif hungry:
			cause = "Sult"
		elif freezing:
			cause = "Kulde"
		elif hot:
			cause = "Varme"
		_mark_dead(id, cause)


func _mark_dead(id: String, cause: String) -> void:
	var state: Dictionary = lives[id]
	if int(state["death_day"]) > 0:
		return
	state["health"] = 0.0
	state["death_day"] = GameTime.total_day
	state["death_cause"] = cause
	state["fuel_hours"] = 0
	for kind in KINDS:
		var request: Dictionary = state["requests"][kind]
		request["active"] = false
		request["progress"] = 0
	resident_died.emit(id)


func _work(id: String) -> void:
	if not is_alive(id):
		return
	var state: Dictionary = lives[id]
	if int(state["last_work_day"]) == GameTime.total_day:
		return
	state["last_work_day"] = GameTime.total_day
	if float(state["health"]) < 25.0 or float(state["illness"]) >= 85.0:
		return
	var profile: ResidentProfile = VillageSocial.PROFILES[id]
	var season := GameTime.get_season()
	var severe: bool = Weather.current_weather in ["Storm", "Snøstorm"]
	var weather_factor := 0.5 if severe else (0.85 if Weather.current_weather in ["Regn", "Snø"] else 1.0)
	var health_factor := 0.6 if float(state["health"]) < 60.0 or float(state["illness"]) >= 50.0 else 1.0
	var food_factor := 0.9 if season == "Vår" else (1.2 if season == "Høst" else 1.0)
	if season == "Vinter":
		food_factor = 0.0
	elif Weather.current_temperature < 0:
		food_factor *= 0.6
	elif Weather.current_temperature > 26:
		food_factor *= 0.65
	var wood_factor := 1.3 if season == "Høst" else (0.45 if season == "Vinter" else 1.0)
	for item_id in profile.daily_production:
		var factor := wood_factor if item_id == "wood" else food_factor
		var quantity := maxi(0, roundi(float(profile.daily_production[item_id]) * factor * weather_factor * health_factor))
		VillageSocial.add_stock_limited(id, item_id, quantity)
	_cook_traded_food(id)
	_preserve(id)


func _cook_traded_food(id: String) -> void:
	var minimum_wood := 5 if Weather.current_temperature < 8.0 or GameTime.get_season() == "Vinter" else 1
	if VillageSocial.stock_amount(id, "wood") < minimum_wood:
		return
	var cooked := 0
	for raw in HouseClimate.COOKING_RECIPES:
		var output: String = HouseClimate.COOKING_RECIPES[raw]
		var source: ItemData = ItemDatabase.get_item(raw)
		var target: ItemData = ItemDatabase.get_item(output)
		while cooked < 4 and VillageSocial.stock_amount(id, raw) > 0 and VillageSocial.stock_amount(id, output) < VillageSocial.STOCK_LIMIT:
			var lot := VillageSocial.take_stock(id, raw, 1)
			var freshness := maxi(1, floori(float(lot[0]["freshness"]) * target.full_freshness() / source.full_freshness()))
			VillageSocial.add_stock_limited(id, output, 1, [{"amount": 1, "freshness": freshness}])
			cooked += 1
	if cooked > 0:
		VillageSocial.take_stock(id, "wood", 1)


func _preserve(id: String) -> void:
	# Dry at most four actual raw items using one wood from the stock.
	# Only preserve surpluses; no conversion when the dried stock is full.
	if VillageSocial.food_points(id) < FOOD_PER_DAY * 3 or VillageSocial.stock_amount(id, "wood") < 10:
		return
	var converted := 0
	for i in range(4):
		var raw := VillageSocial.oldest_food(id, ["potato", "carrot"])
		if raw.is_empty():
			break
		var dried := "dried_" + raw
		if VillageSocial.stock_amount(id, dried) >= VillageSocial.STOCK_LIMIT:
			# Try the other raw food type instead.
			raw = "carrot" if raw == "potato" else "potato"
			dried = "dried_" + raw
			if VillageSocial.stock_amount(id, raw) == 0 or VillageSocial.stock_amount(id, dried) >= VillageSocial.STOCK_LIMIT:
				break
		VillageSocial.take_stock(id, raw, 1)
		VillageSocial.add_stock_limited(id, dried, 1)
		converted += 1
	if converted > 0:
		VillageSocial.take_stock(id, "wood", 1)


func _share_surplus() -> void:
	# Neighbors help only from genuine surpluses. The oldest actual lots are
	# transferred, not recreated. No player inventory or trust is modified.
	for recipient in lives:
		if not is_alive(recipient):
			continue
		for donor in lives:
			if donor == recipient or not is_alive(donor):
				continue
			if VillageSocial.food_points(recipient) < FOOD_PER_DAY * 2 and VillageSocial.food_points(donor) > FOOD_PER_DAY * 4:
				var transferred := 0
				while transferred < FOOD_PER_DAY and VillageSocial.food_points(recipient) < FOOD_PER_DAY * 2 and VillageSocial.food_points(donor) > FOOD_PER_DAY * 4:
					var item_id := VillageSocial.oldest_food(donor)
					if item_id.is_empty() or VillageSocial.stock_amount(recipient, item_id) >= VillageSocial.STOCK_LIMIT:
						break
					var lots := VillageSocial.take_stock(donor, item_id, 1)
					VillageSocial.add_stock_limited(recipient, item_id, 1, lots)
					transferred += roundi(ItemDatabase.get_item(item_id).satiety_restore)
			if VillageSocial.stock_amount(recipient, "wood") < 6 and VillageSocial.stock_amount(donor, "wood") > 16:
				var quantity := mini(3, 6 - VillageSocial.stock_amount(recipient, "wood"))
				VillageSocial.take_stock(donor, "wood", quantity)
				VillageSocial.add_stock_limited(recipient, "wood", quantity)


func needs_kind(id: String, kind: String) -> bool:
	if not is_alive(id):
		return false
	if kind == "food":
		return VillageSocial.food_points(id) < FOOD_PER_DAY * 2 or float(lives[id]["satiety"]) < 40.0
	if kind == "wood":
		var near_winter := GameTime.get_season() == "Vinter" or GameTime.days_per_season * 3 + 1 - GameTime.day <= 7
		return (Weather.current_temperature < 8.0 or near_winter) and VillageSocial.stock_amount(id, "wood") < 6
	return false


func needs_help(id: String) -> bool:
	return is_alive(id) and (needs_kind(id, "food") or needs_kind(id, "wood") or float(lives[id]["health"]) < 70.0)


func target_for(kind: String) -> int:
	return FOOD_TARGET if kind == "food" else WOOD_TARGET


func _resolve_requests(id: String) -> void:
	# If neighbors or work have already solved a shortage with a comfortable
	# reserve, withdraw the request without awarding player trust.
	for kind in KINDS:
		var request: Dictionary = lives[id]["requests"][kind]
		if not request["active"]:
			continue
		var solved := VillageSocial.food_points(id) >= FOOD_PER_DAY * 3 and float(lives[id]["satiety"]) >= 60.0 if kind == "food" else VillageSocial.stock_amount(id, "wood") >= 10
		if solved:
			request["active"] = false
			request["progress"] = 0
			request["last_resolved_day"] = GameTime.total_day


func request_text(id: String, kind: String) -> String:
	var title := "Mat (%d matpoeng)" % FOOD_TARGET if kind == "food" else "Ved (%d stk)" % WOOD_TARGET
	if not is_alive(id):
		return title + " – avsluttet (død)"
	var request: Dictionary = lives[id]["requests"][kind]
	if request["active"]:
		return "%s – aktivt: %d/%d" % [title, request["progress"], target_for(kind)]
	if request["last_completed_day"] == GameTime.total_day:
		return title + " – fullført i dag"
	if request["last_resolved_day"] == GameTime.total_day and not needs_kind(id, kind):
		return title + " – løst av bygda"
	return title + (" – trenger hjelp" if needs_kind(id, kind) else " – ingen mangel")


func can_accept(id: String, kind: String) -> bool:
	if kind not in KINDS or not needs_kind(id, kind):
		return false
	var request: Dictionary = lives[id]["requests"][kind]
	return not request["active"] and request["last_completed_day"] != GameTime.total_day


func _valid_target(resident: Node) -> bool:
	return VillageSocial._valid_resident(resident) and is_alive(resident.profile.resident_id)


func _result(ok: bool, reason: String) -> Dictionary:
	return {"ok": ok, "reason": reason}


func accept_request(resident: Node, kind: String) -> Dictionary:
	if not _valid_target(resident):
		return _result(false, "Du er for langt unna, eller innbyggeren er borte.")
	var id: String = resident.profile.resident_id
	if not can_accept(id, kind):
		return _result(false, "Ingen ny forespørsel.")
	var request: Dictionary = lives[id]["requests"][kind]
	request["active"] = true
	request["progress"] = 0
	life_changed.emit(id)
	return _result(true, "Oppdrag godtatt. Lever varer når du kan.")


func delivery_status(resident: Node, item_id: String) -> Dictionary:
	if not _valid_target(resident):
		return _result(false, "Du er for langt unna, eller innbyggeren er borte.")
	if item_id not in VillageSocial.GOODS:
		return _result(false, "Ugyldig vare.")
	var id: String = resident.profile.resident_id
	var kind := "wood" if item_id == "wood" else "food"
	var request: Dictionary = lives[id]["requests"][kind]
	if not request["active"]:
		return _result(false, "Godta et oppdrag først.")
	var points := 1 if kind == "wood" else roundi(ItemDatabase.get_item(item_id).satiety_restore)
	var quantity := mini(ceili(float(target_for(kind) - int(request["progress"])) / points), Inventory.get_amount(item_id))
	quantity = mini(quantity, VillageSocial.STOCK_LIMIT - VillageSocial.stock_amount(id, item_id))
	if quantity <= 0:
		return _result(false, "Ingen varer eller plass på lageret.")
	return {"ok": true, "reason": "", "quantity": quantity, "kind": kind, "points": points}


func deliver(resident: Node, item_id: String) -> Dictionary:
	var status := delivery_status(resident, item_id)
	if not status["ok"]:
		return status
	var id: String = resident.profile.resident_id
	var quantity: int = status["quantity"]
	var plan := Inventory.plan_exchange(item_id, quantity)
	if plan.is_empty():
		return _result(false, "Varen er ikke tilgjengelig.")
	var kind: String = status["kind"]
	var request: Dictionary = lives[id]["requests"][kind]
	VillageSocial.add_stock_limited(id, item_id, quantity, plan["outgoing_batches"])
	request["progress"] += quantity * int(status["points"])
	var completed: bool = request["progress"] >= target_for(kind)
	var reward := 0
	if completed:
		request["active"] = false
		request["progress"] = 0
		request["last_completed_day"] = GameTime.total_day
		var before := VillageSocial.trust(id)
		VillageSocial.residents[id]["trust"] = mini(VillageSocial.MAX_TRUST, before + HELP_TRUST)
		reward = VillageSocial.trust(id) - before
	Inventory.apply_exchange(plan)
	VillageSocial.resident_changed.emit(id)
	life_changed.emit(id)
	return _result(true, "Oppdrag fullført! +%d tillit." % reward if completed else "Levering mottatt. Oppdraget er fortsatt aktivt.")


func status_text(id: String) -> String:
	if not is_alive(id):
		return "Død – %s (dag %d)" % [lives[id]["death_cause"], lives[id]["death_day"]]
	var state: Dictionary = lives[id]
	var condition := "Syk" if float(state["illness"]) >= 50.0 else ("Trenger hjelp" if needs_help(id) else "Frisk")
	return "%s | Helse %d | Metthet %d | Kropp %.1f °C\nHus %.1f °C | Mat %.1f d | Ved %d | Sykdom %d%%" % [condition, roundi(state["health"]), roundi(state["satiety"]), state["body_temperature"], state["home_temperature"], VillageSocial.food_points(id) / float(FOOD_PER_DAY), VillageSocial.stock_amount(id, "wood"), roundi(state["illness"])]


func capture_state() -> Dictionary:
	return lives.duplicate(true)


func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		reset_to_start()
		return
	lives = data.duplicate(true)
	for id in lives:
		var state: Dictionary = lives[id]
		for key in ["health", "satiety", "body_temperature", "home_temperature", "illness"]:
			state[key] = float(state[key])
		for key in ["fuel_hours", "last_work_day", "death_day"]:
			state[key] = int(state[key])
		for kind in KINDS:
			var request: Dictionary = state["requests"][kind]
			for key in ["progress", "last_completed_day", "last_resolved_day"]:
				request[key] = int(request[key])
	for id in lives:
		life_changed.emit(id)
