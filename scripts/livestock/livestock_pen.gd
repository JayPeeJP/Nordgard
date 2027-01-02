class_name LivestockPen
extends BuildPiece

signal changed

var animals: Array[Dictionary] = []
var next_id := 1
var deaths := 0
var feed := 0
var water := 0
var insulated := false
var last_day := 0
var products: InventorySlot = null
var last_report := ""

const HEN_TEXTURE := preload("res://assets/items/icons/hen.png")
const SHEEP_TEXTURE := preload("res://assets/items/icons/sheep.png")


func _ready() -> void:
	last_day = GameTime.total_day
	GameTime.day_changed.connect(_on_day)
	GameTime.minute_advanced.connect(_on_minute)
	Weather.weather_changed.connect(func(_weather: String, _temperature: float) -> void: _notify())


func species_id() -> String:
	return LivestockCatalog.species_for_building(kind)


func spec() -> Dictionary:
	return LivestockCatalog.SPECIES[species_id()]


func has_room() -> bool:
	return animals.size() < int(spec()["capacity"]) and next_id <= LivestockCatalog.MAX_ID


func add_animal() -> bool:
	if not has_room():
		return false
	animals.append({"id": next_id, "health": 100, "satiety": 100, "hydration": 100, "progress": 0})
	next_id += 1
	_notify()
	return true


func can_demolish() -> bool:
	return animals.is_empty() and feed == 0 and products == null


func can_use() -> bool:
	return is_instance_valid(construction) and construction.can_act() and construction.player_near(global_position, 94.0 if kind == "barn" else 62.0)


func interact() -> void:
	if can_use():
		construction.world.hud.livestock_panel.open_for(self)


func _result(ok: bool, reason: String) -> Dictionary:
	return {"ok": ok, "reason": reason}


func product_amount() -> int:
	return products.amount if products != null else 0


func feed_need() -> int:
	return int(spec()["feed_per_day"]) * animals.size()


func reserve_days() -> int:
	return floori(float(feed) / feed_need()) if feed_need() > 0 else 0


func needs_attention() -> bool:
	if animals.is_empty():
		return false
	if water < animals.size() * LivestockCatalog.water_need() or (not LivestockCatalog.can_graze(species_id()) and feed < feed_need()):
		return true
	if LivestockCatalog.shelter_temperature(species_id(), insulated) < float(spec()["cold_limit"]):
		return true
	for animal in animals:
		if animal["health"] < 70 or animal["satiety"] < 50 or animal["hydration"] < 50:
			return true
	return false


func _report(message: String) -> void:
	last_report = message
	print(BuildCatalog.RECIPES[kind]["name"], ": ", message)
	_notify()


func _notify() -> void:
	queue_redraw()
	changed.emit()


func _on_day(_day: int) -> void:
	if last_day == GameTime.total_day or SurvivalFailure.dead:
		return
	last_day = GameTime.total_day
	var settings := spec()
	var grazes := LivestockCatalog.can_graze(species_id())
	var water_cost := LivestockCatalog.water_need()
	var feed_cost: int = settings["feed_per_day"]
	var cold := maxf(0.0, float(settings["cold_limit"]) - LivestockCatalog.shelter_temperature(species_id(), insulated))
	var produced := 0
	var lost := 0
	var hungry := 0
	var thirsty := 0
	var well_cared_for := 0
	for animal in animals:
		var fed := grazes or feed >= feed_cost
		if fed and not grazes:
			feed -= feed_cost
		var watered := water >= water_cost
		if watered:
			water -= water_cost
		animal["satiety"] = clampi(int(animal["satiety"]) + (35 if fed else -40), 0, 100)
		animal["hydration"] = clampi(int(animal["hydration"]) + (45 if watered else -55), 0, 100)
		if not fed:
			hungry += 1
		if not watered:
			thirsty += 1
		var damage := 0
		if animal["satiety"] < 40:
			damage += 18
		if animal["hydration"] < 40:
			damage += 25
		if cold > 0.0:
			damage += mini(18, ceili(cold * 2.0))
		if damage > 0:
			animal["health"] = maxi(0, int(animal["health"]) - damage)
		elif fed and watered:
			animal["health"] = mini(100, int(animal["health"]) + 6)
		if animal["health"] <= 0:
			lost += 1
			continue
		# A good day contributes to one deterministic production cycle.
		if fed and watered and cold == 0.0 and animal["health"] >= 70 and animal["satiety"] >= 60 and animal["hydration"] >= 60:
			well_cared_for += 1
			var inc := 2 if species_id() == "hen" and GameTime.get_season() != "Vinter" else 1
			animal["progress"] = int(animal["progress"]) + inc
			if int(animal["progress"]) >= int(settings["production_goal"]):
				animal["progress"] = 0
				var count := mini(int(settings["product_amount"]), int(settings["product_capacity"]) - product_amount())
				if count > 0:
					if products == null:
						products = InventorySlot.new(ItemDatabase.get_item(settings["product"]))
					products.add(count)
					produced += count
	for i in range(animals.size() - 1, -1, -1):
		if animals[i]["health"] <= 0:
			animals.remove_at(i)
	deaths += lost
	if well_cared_for > 0:
		PlayerSkills.credit_animal_care(well_cared_for)
	if not animals.is_empty() or lost > 0:
		var details: Array[String] = []
		if produced > 0:
			details.append("Produsert %d %s" % [produced, ItemDatabase.get_item(settings["product"]).display_name.to_lower()])
		if hungry > 0:
			details.append("%d uten fôr" % hungry)
		if thirsty > 0:
			details.append("%d uten vann" % thirsty)
		if cold > 0.0:
			details.append("For kaldt i bygget")
		if lost > 0:
			details.append("%d dyr døde" % lost)
		_report(" · ".join(details) if not details.is_empty() else "Dyrene er stelt for dagen.")
	else:
		_notify()


func _on_minute() -> void:
	if products == null or not products.item.is_perishable():
		return
	var days := products.remaining_days()
	var spoiled := products.age(ItemData.CARRIED_DECAY)
	if products.is_empty():
		products = null
	if spoiled > 0:
		_report("%d egg ble dårlige før du hentet dem." % spoiled)
	elif products != null and days != products.remaining_days():
		_notify()


func feed_status(quantity: int) -> Dictionary:
	if not can_use() or quantity <= 0:
		return _result(false, "Gå nærmere dyrebygget.")
	if PlayerRest.energy < PlayerSkills.energy_cost(PlayerSkills.HUSBANDRY, LivestockCatalog.FEEDING_ENERGY):
		return _result(false, "Du er for sliten.")
	if feed >= int(spec()["feed_capacity"]):
		return _result(false, "Fôrlageret er fullt.")
	if not Inventory.has_item(spec()["feed"]):
		return _result(false, "Du har ikke riktig fôr.")
	return _result(true, "")


func deposit_feed(quantity: int) -> Dictionary:
	var result := feed_status(quantity)
	if not result["ok"]:
		return result
	var item_id: String = spec()["feed"]
	var amount := mini(quantity, mini(Inventory.get_amount(item_id), int(spec()["feed_capacity"]) - feed))
	if not Inventory.remove_item(item_id, amount):
		return _result(false, "Fôret er ikke tilgjengelig.")
	feed += amount
	PlayerSkills.spend_work_energy(PlayerSkills.HUSBANDRY, LivestockCatalog.FEEDING_ENERGY)
	_report("Lagret %d %s." % [amount, ItemDatabase.get_item(item_id).display_name.to_lower()])
	return _result(true, last_report)


func withdraw_feed() -> Dictionary:
	if not can_use() or feed <= 0:
		return _result(false, "Ikke noe fôr å hente.")
	var item_id: String = spec()["feed"]
	var amount := feed - Inventory.add_item(item_id, feed)
	if amount <= 0:
		return _result(false, "Ikke plass i hurtiglinjen.")
	feed -= amount
	_report("Hentet %d fôr." % amount)
	return _result(true, last_report)


func water_status() -> Dictionary:
	if not can_use():
		return _result(false, "Gå nærmere dyrebygget.")
	if ToolManager.get_selected_tool() != ToolManager.Tool.WATERING_CAN:
		return _result(false, "Velg vannkanna i hurtiglinjen.")
	if PlayerRest.energy < PlayerSkills.energy_cost(PlayerSkills.HUSBANDRY, LivestockCatalog.WATERING_ENERGY):
		return _result(false, "Du er for sliten.")
	if water >= LivestockCatalog.water_capacity(species_id()):
		return _result(false, "Vanntrauet er fullt.")
	return _result(true, "")


func fill_water() -> Dictionary:
	var status := water_status()
	if not status["ok"]:
		return status
	water = LivestockCatalog.water_capacity(species_id())
	PlayerSkills.spend_work_energy(PlayerSkills.HUSBANDRY, LivestockCatalog.WATERING_ENERGY)
	_report("Fylte vanntrauet.")
	return _result(true, last_report)


func collect_status() -> Dictionary:
	if not can_use() or products == null:
		return _result(false, "Ingen produkter å hente.")
	if PlayerRest.energy < PlayerSkills.energy_cost(PlayerSkills.HUSBANDRY, LivestockCatalog.COLLECT_ENERGY):
		return _result(false, "Du er for sliten.")
	if Inventory.get_available_capacity(products.item.item_id) <= 0:
		return _result(false, "Ikke plass i hurtiglinjen.")
	return _result(true, "")


func collect_products() -> Dictionary:
	var status := collect_status()
	if not status["ok"]:
		return status
	var item_id := products.item.item_id
	var moved := products.amount - Inventory.add_item(item_id, products.amount, products.peek_batches(products.amount))
	products.take(moved)
	if products.is_empty():
		products = null
	PlayerSkills.spend_work_energy(PlayerSkills.HUSBANDRY, LivestockCatalog.COLLECT_ENERGY)
	PlayerSkills.gain(PlayerSkills.HUSBANDRY, moved)
	_report("Hentet %d %s." % [moved, ItemDatabase.get_item(item_id).display_name.to_lower()])
	return _result(true, last_report)


func insulation_status() -> Dictionary:
	if not can_use() or insulated:
		return _result(false, "Allerede vinterisolert." if insulated else "Gå nærmere dyrebygget.")
	if not Inventory.has_item("plank", int(spec()["insulation_cost"])):
		return _result(false, "Du mangler planker.")
	if PlayerRest.energy < PlayerSkills.energy_cost(PlayerSkills.CRAFTING, LivestockCatalog.INSULATION_ENERGY):
		return _result(false, "Du er for sliten.")
	return _result(true, "")


func upgrade_insulation() -> Dictionary:
	var status := insulation_status()
	if not status["ok"]:
		return status
	if not Inventory.remove_item("plank", int(spec()["insulation_cost"])):
		return _result(false, "Du mangler planker.")
	insulated = true
	PlayerSkills.spend_work_energy(PlayerSkills.CRAFTING, LivestockCatalog.INSULATION_ENERGY)
	PlayerSkills.gain(PlayerSkills.CRAFTING, 6)
	_report("Dyrebygget er vinterisolert.")
	return _result(true, last_report)


func capture_livestock() -> Dictionary:
	return {
		"animals": animals.duplicate(true), "next_id": next_id, "deaths": deaths,
		"feed": feed, "water": water, "insulated": insulated, "last_day": last_day,
		"products": products.snapshot() if products != null else null
	}


func restore_livestock(data: Dictionary) -> void:
	animals.clear()
	# JSON numbers are floats when loaded; normalize each validated field.
	for entry: Dictionary in data["animals"]:
		animals.append({"id": int(entry["id"]), "health": int(entry["health"]), "satiety": int(entry["satiety"]), "hydration": int(entry["hydration"]), "progress": int(entry["progress"])})
	next_id = int(data["next_id"])
	deaths = int(data["deaths"])
	feed = int(data["feed"])
	water = int(data["water"])
	insulated = data["insulated"]
	last_day = int(data["last_day"])
	var entry = data["products"]
	products = null if entry == null else InventorySlot.new(ItemDatabase.get_item(entry["item_id"]), int(entry["amount"]), entry["food_batches"])
	last_report = ""
	_notify()


func _draw() -> void:
	var size := BuildCatalog.collision_size(kind, false)
	var box := Rect2(-size / 2.0, size)
	var dark := Color("#3c2b20")
	var wall := Color("#b2844a")
	var roof := Color("#715044") if not insulated else Color("#415d59")
	draw_rect(Rect2(box.position + Vector2(3, 4), box.size), Color("#27392c66"))
	draw_rect(box, dark)
	draw_rect(box.grow(-3), wall)
	var roof_bottom := -size.y * 0.03
	for y in range(ceili(roof_bottom) + 3, floori(size.y / 2.0), 7):
		draw_line(Vector2(box.position.x + 3, y), Vector2(box.end.x - 3, y), wall.darkened(0.24), 1.2)
	var triangle := PackedVector2Array([Vector2(-size.x / 2.0, roof_bottom), Vector2(0, -size.y / 2.0 - 4), Vector2(size.x / 2.0, roof_bottom)])
	draw_colored_polygon(triangle, roof)
	draw_colored_polygon(PackedVector2Array([triangle[0], triangle[1], Vector2(0, roof_bottom)]), roof.lightened(0.15))
	for y in range(ceili(-size.y / 2.0), floori(roof_bottom), 6):
		var span := (y - triangle[1].y) / (roof_bottom - triangle[1].y) * size.x * 0.5
		draw_line(Vector2(-span, y), Vector2(span, y), roof.darkened(0.25), 1.3)
	if GameTime.get_season() == "Vinter":
		draw_colored_polygon(PackedVector2Array([triangle[1], Vector2(-size.x * 0.38, roof_bottom - 3), Vector2(-size.x * 0.15, roof_bottom - 8), Vector2(size.x * 0.15, roof_bottom - 5), Vector2(size.x * 0.38, roof_bottom - 3)]), Color("#dce6df"))
	draw_line(Vector2(-size.x / 2.0, roof_bottom), Vector2(size.x / 2.0, roof_bottom), dark, 3.0)
	draw_rect(Rect2(-size.x * 0.13, roof_bottom + 2, size.x * 0.26, size.y * 0.43), dark)
	draw_rect(Rect2(-size.x * 0.10, roof_bottom + 5, size.x * 0.20, size.y * 0.37), wall.darkened(0.25))
	for x in [-0.42, 0.23]:
		var frame := Rect2(size.x * x, roof_bottom + 4, size.x * 0.19, size.y * 0.18)
		draw_rect(frame, dark)
		draw_rect(frame.grow(-2), Color("#cfbc83"))
		draw_line(Vector2(frame.get_center().x, frame.position.y), Vector2(frame.get_center().x, frame.end.y), dark, 1.5)
	if insulated:
		draw_line(Vector2(-size.x / 2.0 + 4, size.y / 2.0 - 5), Vector2(size.x / 2.0 - 4, size.y / 2.0 - 5), Color("#e4dca2"), 3)
	var texture := HEN_TEXTURE if species_id() == "hen" else SHEEP_TEXTURE
	var icon_size := 15.0 if species_id() == "hen" else 25.0
	for i in range(animals.size()):
		draw_texture_rect(texture, Rect2(Vector2((i - (animals.size() - 1) * 0.5) * icon_size - icon_size / 2.0, size.y / 2.0 - icon_size + 2), Vector2.ONE * icon_size), false)
	var font := ThemeDB.fallback_font
	var caption := "E: %s %d/%d%s" % ["Høner" if species_id() == "hen" else "Sauer", animals.size(), spec()["capacity"], " !" if needs_attention() else ""]
	var point := Vector2(-font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 2.0, -size.y / 2.0 - 8)
	draw_string_outline(font, point, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, dark)
	draw_string(font, point, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffcd99") if needs_attention() else Color.WHITE)
