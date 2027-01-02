extends Node

signal status_changed(message: String, success: bool)

const SAVE_VERSION := 21
const SKILLS_SAVE_VERSION := 21
const ECONOMY_SAVE_VERSION := 20
const STORAGE_SAVE_VERSION := 19
const LIVESTOCK_SAVE_VERSION := 18
const WILDERNESS_SAVE_VERSION := 17
const CONSTRUCTION_SAVE_VERSION := 16
const EQUIPMENT_SAVE_VERSION := 15
const LIFE_SAVE_VERSION := 14
const SOCIAL_SAVE_VERSION := 13
const LOCATION_SAVE_VERSION := 12
const WOODLOT_SAVE_VERSION := 11
const DEATH_SAVE_VERSION := 10
const REST_SAVE_VERSION := 9
const LEGACY_ZERO_HEALTH_RECOVERY := 25.0
const PRESERVATION_SAVE_VERSION := 8
const FRESHNESS_SAVE_VERSION := 7
const BOUNDED_HEAT_SAVE_VERSION := 6
const QUALITY_SAVE_VERSION := 5
const STOVE_SAVE_VERSION := 4
const HOUSE_SAVE_VERSION := 3
const VITALS_SAVE_VERSION := 2
const LEGACY_SAVE_VERSION := 1
const SAVE_PATH := "user://nordgard_save.json"
const FARM_PATH := "res://scenes/world/farm.tscn"
const WORLD_ITEM_PATH := "res://scenes/objects/world_item.tscn"
const MAX_SAVE_BYTES := 4 * 1024 * 1024
const WEATHER_TYPES := ["Klart", "Regn", "Overskyet", "Storm", "Snø", "Snøstorm"]

var _busy := false


func _unhandled_input(event: InputEvent) -> void:
	if _busy or not is_farm(get_tree().current_scene):
		return
	if event.is_action_pressed("save_game"):
		get_viewport().set_input_as_handled()
		save_game()
	elif event.is_action_pressed("load_game"):
		get_viewport().set_input_as_handled()
		load_game()


func is_farm(scene: Node) -> bool:
	return is_instance_valid(scene) and scene.scene_file_path == FARM_PATH


func _report(message: String, success: bool) -> bool:
	print("SaveManager: ", message)
	status_changed.emit(message, success)
	return success


func save_game(path: String = SAVE_PATH) -> bool:
	if _busy or not is_farm(get_tree().current_scene):
		return false
	if SurvivalFailure.dead or PlayerVitals.health <= 0.0:
		return _report("Kan ikke lagre etter at spilleren er død.", false)
	var farm := get_tree().current_scene
	var data := capture_state(farm)
	var packed := load(FARM_PATH) as PackedScene
	if packed == null:
		return _report("Kunne ikke kontrollere gården.", false)
	var template := packed.instantiate()
	if template == null:
		return _report("Kunne ikke kontrollere gården.", false)
	var valid := validate_state(data, template)
	var previous := _read_data(path)
	var previous_valid := validate_state(previous, template)
	template.free()
	if previous.has("version") and not _supported_version(previous["version"]):
		return _report("Lagringen har en ukjent versjon.", false)
	if not valid:
		return _report("Kunne ikke lagre ugyldig spilltilstand.", false)
	var text := JSON.stringify(data, "\t")
	if text.to_utf8_buffer().size() > MAX_SAVE_BYTES:
		return _report("Lagringen er for stor.", false)
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return _report("Kunne ikke åpne lagringsfilen.", false)
	file.store_string(text)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(temp_path)
		return _report("Kunne ikke skrive lagringsfilen.", false)

	# Keep the last valid save as a backup. Never replace a valid backup
	# with a corrupt primary (e.g. after recovery). If replacement fails,
	# leave the old save available, or recover the backup on the next load.
	var backup := path + ".bak"
	if previous_valid:
		if DirAccess.rename_absolute(path, backup) != OK:
			DirAccess.remove_absolute(temp_path)
			return _report("Kunne ikke sikkerhetskopiere lagringen.", false)
	if DirAccess.rename_absolute(temp_path, path) != OK:
		if previous_valid and FileAccess.file_exists(backup):
			DirAccess.rename_absolute(backup, path)
		DirAccess.remove_absolute(temp_path)
		return _report("Lagringen mislyktes.", false)
	return _report("Spillet er lagret.", true)


func _read_data(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	if file.get_length() > MAX_SAVE_BYTES:
		file.close()
		return {}
	var json := JSON.new()
	var error := json.parse(file.get_as_text())
	file.close()
	if error != OK or not json.data is Dictionary:
		return {}
	return json.data


func load_game(path: String = SAVE_PATH) -> bool:
	if _busy:
		return false
	if not is_farm(get_tree().current_scene):
		return _report("Ingen aktiv gård å laste inn.", false)
	var packed := load(FARM_PATH) as PackedScene
	if packed == null:
		return _report("Kunne ikke laste gården.", false)
	var template := packed.instantiate()
	if template == null:
		return _report("Kunne ikke opprette gården.", false)

	var data := _read_data(path)
	var loaded_backup := false
	# Do not overwrite or mutate an active game if the save is malformed.
	# Future save versions must not silently fall back to an older save.
	if data.has("version") and not _supported_version(data["version"]):
		template.free()
		return _report("Lagringen har en ukjent versjon.", false)
	if not validate_state(data, template):
		data = _read_data(path + ".bak")
		loaded_backup = true
		if not validate_state(data, template):
			template.free()
			if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"):
				return _report("Ingen lagret spillfil.", false)
			return _report("Lagringen er ugyldig eller skadet.", false)
	template.free()

	_busy = true
	var was_processing := GameTime.is_processing()
	GameTime.set_process(false)
	var error := get_tree().change_scene_to_packed(packed)
	if error != OK:
		GameTime.set_process(was_processing)
		_busy = false
		return _report("Kunne ikke laste gården.", false)
	await get_tree().scene_changed
	var farm := get_tree().current_scene
	_restore_state(farm, data)
	GameTime.set_process(was_processing)
	_busy = false
	return _report("Sikkerhetskopi lastet." if loaded_backup else "Spillet er lastet.", true)


# Start a new farm without touching the primary save or its backup.
# Confirmation lives in the death menu; this resets all session singletons
# only after Godot has successfully replaced the scene.
func start_new_game() -> bool:
	if _busy or not is_farm(get_tree().current_scene):
		return false
	var packed := load(FARM_PATH) as PackedScene
	if packed == null:
		return _report("Kunne ikke opprette en ny gård.", false)
	_busy = true
	var was_processing := GameTime.is_processing()
	GameTime.set_process(false)
	var error := get_tree().change_scene_to_packed(packed)
	if error != OK:
		GameTime.set_process(was_processing)
		_busy = false
		return _report("Kunne ikke opprette en ny gård.", false)
	await get_tree().scene_changed
	var farm := get_tree().current_scene
	GameTime.reset_calendar()
	# Fresh plots entered the tree under the old calendar. Normalize their
	# weather markers before generating the new day's starting weather.
	for child in farm.get_children():
		if child is FarmPlot:
			child.last_weather_day = GameTime.total_day
	Weather.reset_to_start()
	farm.get_node("Woodlot").restore_state({})
	farm.get_node("Wilderness").restore_state({})
	farm.get_node("LivestockMarket").restore_state({})
	Inventory.reset_to_start()
	FoodStorage.restore_state({})
	FoodPreservation.restore_state({})
	HouseEquipment.restore_state({})
	VillageSocial.reset_to_start()
	VillageLife.reset_to_start()
	VillageEconomy.reset_to_start()
	PlayerSkills.reset_to_start()
	HouseClimate.restore_state(HouseClimate.default_state(Weather.current_temperature))
	PlayerVitals.restore_state(PlayerVitals.default_state())
	PlayerRest.restore_state(PlayerRest.default_state())
	SurvivalFailure.clear()
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	GameTime.set_process(was_processing)
	_busy = false
	return _report("Ny gård startet. Tidligere lagring beholdt.", true)


func has_recovery_file(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


func capture_state(farm: Node) -> Dictionary:
	var slots: Array = []
	for slot in Inventory.slots:
		if slot == null or slot.is_empty():
			slots.append(null)
		else:
			slots.append(slot.snapshot())

	var plots := {}
	var trees := {}
	var items: Array = []
	for child in farm.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is FarmPlot:
			plots[String(child.name)] = child.capture_state()
		elif child is FarmTree and child.health > 0:
			trees[String(child.name)] = child.health
		elif child is WorldItem and child.amount > 0 and child.item_data != null:
			items.append({
				"item_id": child.item_data.item_id,
				"amount": child.amount,
				"food_batches": child.get_food_batches(),
				"position": _encode_position(child.global_position)
			})

	var world := farm as FarmWorld
	return {
		"version": SAVE_VERSION,
		"scene": FARM_PATH,
		"location": world.location,
		"player_position": _encode_position(world.local_player_position()),
		"time": {
			"day": GameTime.day,
			"hour": GameTime.hour,
			"minute": GameTime.minute,
			"year": GameTime.year,
			"total_day": GameTime.total_day,
			"days_per_season": GameTime.days_per_season
		},
		"weather": {
			"type": Weather.current_weather,
			"temperature": Weather.current_temperature,
			"target_temperature": Weather.target_temperature,
			"days_remaining": Weather.weather_days_remaining
		},
		"inventory": {"slots": slots, "selected_slot": Inventory.selected_slot_index},
		"house_equipment": HouseEquipment.capture_state(),
		"construction": farm.get_node("Construction").capture_state(),
		"food_storage": FoodStorage.capture_state(),
		"food_preservation": FoodPreservation.capture_state(),
		"vitals": PlayerVitals.capture_state(),
		"rest": PlayerRest.capture_state(),
		"house": HouseClimate.capture_state(),
		"plots": plots,
		"trees": trees,
		"woodlot": farm.get_node("Woodlot").capture_state(),
		"wilderness": farm.get_node("Wilderness").capture_state(),
		"livestock_market": farm.get_node("LivestockMarket").capture_state(),
		"world_items": items,
		"village_social": VillageSocial.capture_state(),
		"village_life": VillageLife.capture_state(),
		"economy": VillageEconomy.capture_state(),
		"skills": PlayerSkills.capture_state()
	}


func _encode_position(value: Vector2) -> Array:
	return [value.x, value.y]


func _decode_position(value: Array) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


func _supported_version(version: Variant) -> bool:
	return version == SAVE_VERSION or version == ECONOMY_SAVE_VERSION or version == STORAGE_SAVE_VERSION or version == LIVESTOCK_SAVE_VERSION or version == WILDERNESS_SAVE_VERSION or version == CONSTRUCTION_SAVE_VERSION or version == EQUIPMENT_SAVE_VERSION or version == LIFE_SAVE_VERSION or version == SOCIAL_SAVE_VERSION or version == LOCATION_SAVE_VERSION or version == WOODLOT_SAVE_VERSION or version == DEATH_SAVE_VERSION or version == REST_SAVE_VERSION or version == PRESERVATION_SAVE_VERSION or version == FRESHNESS_SAVE_VERSION or version == BOUNDED_HEAT_SAVE_VERSION or version == QUALITY_SAVE_VERSION or version == STOVE_SAVE_VERSION or version == HOUSE_SAVE_VERSION or version == VITALS_SAVE_VERSION or version == LEGACY_SAVE_VERSION


func _number(value: Variant, lower: float, upper: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= lower and float(value) <= upper


func _integer(value: Variant, lower: int, upper: int) -> bool:
	return _number(value, lower, upper) and floor(float(value)) == float(value)


func _position(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _number(value[0], -10000000, 10000000) and _number(value[1], -10000000, 10000000)


func _item(value: Variant) -> ItemData:
	if not value is String:
		return null
	return ItemDatabase.get_item(value)


# Freshness is validated before constructing slots. A malformed lot must
# not refresh food, create extra items, or partially replace the farm.
func _valid_batches(entry: Dictionary, item: ItemData) -> bool:
	var batches = entry.get("food_batches")
	if not batches is Array or batches.size() > 100000:
		return false
	if not item.is_perishable():
		return batches.is_empty()
	var total := 0
	for batch in batches:
		if not batch is Dictionary or not _integer(batch.get("amount"), 1, int(entry["amount"])) or not _integer(batch.get("freshness"), 1, item.full_freshness()):
			return false
		total += int(batch["amount"])
		if total > int(entry["amount"]):
			return false
	return total == int(entry["amount"])


func _valid_preservation(value: Variant) -> bool:
	if not value is Dictionary or not value.has("contents") or not _integer(value.get("heated_minutes"), 0, FoodPreservation.REQUIRED_HEAT_MINUTES):
		return false
	var entry = value["contents"]
	var heated := int(value["heated_minutes"])
	if entry == null:
		return heated == 0
	if not entry is Dictionary:
		return false
	var item := _item(entry.get("item_id"))
	if item == null or not _integer(entry.get("amount"), 1, FoodPreservation.CAPACITY) or not _valid_batches(entry, item):
		return false
	if heated == FoodPreservation.REQUIRED_HEAT_MINUTES:
		return item.item_id in FoodPreservation.RECIPES.values()
	return FoodPreservation.RECIPES.has(item.item_id)


func _valid_rest(data: Dictionary, template: Node) -> bool:
	var state = data.get("rest")
	if not state is Dictionary or not _number(state.get("energy"), 0, PlayerRest.MAX_ENERGY):
		return false
	if not _integer(state.get("mode"), int(PlayerRest.Mode.AWAKE), int(PlayerRest.Mode.SLEEPING)):
		return false
	if not _integer(state.get("duration_minutes"), 0, PlayerRest.MAX_SLEEP_MINUTES) or not _integer(state.get("remaining_minutes"), 0, int(state["duration_minutes"])):
		return false
	var mode := int(state["mode"])
	var duration := int(state["duration_minutes"])
	var remaining := int(state["remaining_minutes"])
	if mode == PlayerRest.Mode.AWAKE:
		return duration == 0 and remaining == 0
	if duration <= 0 or remaining <= 0 or (mode == PlayerRest.Mode.RESTING and duration != PlayerRest.REST_MINUTES):
		return false
	# An active session is legal only at the bed in the sheltered house.
	var house := template.get_node_or_null("House") as FarmHouse
	if house == null or not data["house"]["player_inside"]:
		return false
	var bed := house.get_node_or_null("Interior/Bed") as BedStation
	var position := _decode_position(data["player_position"])
	if bed == null or not house.contains_interior_position(position) or house.to_local(position).distance_to(bed.position) > BedStation.REACH:
		return false
	var vitals: Dictionary = data["vitals"]
	return vitals["health"] > 0.0 and vitals["satiety"] > 0.0 and vitals["body_temperature"] > 33.0 and vitals["body_temperature"] < 40.0


func _valid_skills(value: Variant) -> bool:
	if not value is Dictionary or value.size() != PlayerSkills.SKILLS.size():
		return false
	for id in PlayerSkills.SKILLS:
		if not _integer(value.get(id), 0, PlayerSkills.MAX_XP):
			return false
	return true


func _valid_economy(value: Variant, total_day: int) -> bool:
	if not value is Dictionary or not _integer(value.get("wallet"), 0, VillageEconomy.MAX_WALLET) or not _integer(value.get("last_export_day"), 0, total_day):
		return false
	if int(value["last_export_day"]) % VillageEconomy.EXPORT_INTERVAL != 0:
		return false
	var purses = value.get("purses")
	if not purses is Dictionary or purses.size() != VillageEconomy.START_PURSES.size():
		return false
	for id in VillageEconomy.START_PURSES:
		if not _integer(purses.get(id), 0, VillageEconomy.MAX_PURSE):
			return false
	return true


func _valid_village_social(value: Variant, total_day: int, version: int) -> bool:
	if not value is Dictionary or value.size() != VillageSocial.PROFILES.size():
		return false
	for id in VillageSocial.PROFILES:
		var entry = value.get(id)
		if not entry is Dictionary or not _integer(entry.get("trust"), 0, VillageSocial.MAX_TRUST):
			return false
		for field in VillageSocial.DAY_FIELDS:
			if not _integer(entry.get(field), 0, total_day):
				return false
		var stock = entry.get("stock")
		var allowed := VillageSocial.STOCK_GOODS if version >= ECONOMY_SAVE_VERSION else VillageSocial.LEGACY_STOCK_GOODS
		if not stock is Dictionary or stock.size() > allowed.size():
			return false
		for item_id in stock:
			var slot = stock[item_id]
			if item_id not in allowed or not slot is Dictionary or slot.get("item_id") != item_id or not _integer(slot.get("amount"), 1, VillageSocial.STOCK_LIMIT):
				return false
			if not _valid_batches(slot, _item(item_id)):
				return false
	return true


func _valid_village_life(value: Variant, total_day: int) -> bool:
	if not value is Dictionary or value.size() != VillageSocial.PROFILES.size():
		return false
	for id in VillageSocial.PROFILES:
		var state = value.get(id)
		if not state is Dictionary:
			return false
		for key in ["health", "satiety", "illness"]:
			if not _number(state.get(key), 0, 100):
				return false
		if not _number(state.get("body_temperature"), PlayerVitals.MIN_BODY_TEMPERATURE, PlayerVitals.MAX_BODY_TEMPERATURE) or not _number(state.get("home_temperature"), -50, 35):
			return false
		if not _integer(state.get("fuel_hours"), 0, VillageLife.FUEL_HOURS) or not _integer(state.get("last_work_day"), 0, total_day) or not _integer(state.get("death_day"), 0, total_day):
			return false
		var dead := float(state["health"]) == 0.0
		if dead != (int(state["death_day"]) > 0) or (dead and (state.get("death_cause") not in VillageLife.CAUSES or int(state["fuel_hours"]) != 0)) or (not dead and state.get("death_cause") != ""):
			return false
		var requests = state.get("requests")
		if not requests is Dictionary or requests.size() != VillageLife.KINDS.size():
			return false
		for kind in VillageLife.KINDS:
			var request = requests.get(kind)
			if not request is Dictionary or not request.get("active") is bool:
				return false
			if not _integer(request.get("progress"), 0, VillageLife.target_for(kind) - 1) or not _integer(request.get("last_completed_day"), 0, total_day) or not _integer(request.get("last_resolved_day"), 0, total_day):
				return false
			if request["active"] and (dead or int(request["last_completed_day"]) == total_day):
				return false
			if not request["active"] and int(request["progress"]) != 0:
				return false
	return true


# Validate all fields before replacing the running scene. JSON numbers
# decode as floats, so integer fields are checked and explicitly converted.
func validate_state(data: Dictionary, template: Node) -> bool:
	if not _supported_version(data.get("version")) or data.get("scene") != FARM_PATH or not _position(data.get("player_position")):
		return false
	for key in ["time", "weather", "inventory", "plots", "trees"]:
		if not data.get(key) is Dictionary:
			return false
	if not data.get("world_items") is Array:
		return false
	var location = data.get("location") if data["version"] >= LOCATION_SAVE_VERSION else FarmWorld.FARM
	if not FarmWorld.valid_location(location) or (location == FarmWorld.WILDERNESS and data["version"] < WILDERNESS_SAVE_VERSION):
		return false
	if data["version"] >= LOCATION_SAVE_VERSION and not FarmWorld.valid_local_position(_decode_position(data["player_position"])):
		return false
	if data["version"] >= VITALS_SAVE_VERSION:
		if not data.get("vitals") is Dictionary:
			return false
		var vitals: Dictionary = data["vitals"]
		if not _number(vitals.get("health"), 0, PlayerVitals.MAX_HEALTH) or not _number(vitals.get("satiety"), 0, PlayerVitals.MAX_SATIETY):
			return false
		if not _number(vitals.get("body_temperature"), PlayerVitals.MIN_BODY_TEMPERATURE, PlayerVitals.MAX_BODY_TEMPERATURE):
			return false
		if data["version"] >= DEATH_SAVE_VERSION and float(vitals["health"]) <= 0.0:
			return false
	if data["version"] >= HOUSE_SAVE_VERSION:
		if not data.get("house") is Dictionary:
			return false
		var house_data: Dictionary = data["house"]
		if not _number(house_data.get("indoor_temperature"), HouseClimate.MIN_TEMPERATURE, HouseClimate.MAX_TEMPERATURE):
			return false
		if not house_data.get("player_inside") is bool:
			return false
		if data["version"] >= STOVE_SAVE_VERSION and not _integer(house_data.get("fuel_minutes"), 0, HouseClimate.MAX_FUEL_MINUTES):
			return false
		if data["version"] >= QUALITY_SAVE_VERSION:
			for quality_key in ["condition", "insulation"]:
				if not _number(house_data.get(quality_key), HouseClimate.MIN_QUALITY, HouseClimate.MAX_QUALITY):
					return false
		var house := template.get_node_or_null("House") as FarmHouse
		if house == null:
			return false
		# The inside flag and saved player location must agree.
		# The detached farm scene has an identity root transform.
		if (location == FarmWorld.FARM and house.contains_interior_position(_decode_position(data["player_position"]))) != house_data["player_inside"]:
			return false

	if data["version"] >= REST_SAVE_VERSION and not _valid_rest(data, template):
		return false

	var time: Dictionary = data["time"]
	if not _integer(time.get("days_per_season"), 1, 365) or not _integer(time.get("year"), 1, 1000000):
		return false
	var year_length := int(time["days_per_season"]) * 4
	if not _integer(time.get("day"), 1, year_length) or not _integer(time.get("hour"), 0, 23) or not _integer(time.get("minute"), 0, 59):
		return false
	if not _integer(time.get("total_day"), 1, 1460000000):
		return false
	var total := int(time["total_day"])
	if total != (int(time["year"]) - 1) * year_length + int(time["day"]):
		return false

	if data["version"] >= WOODLOT_SAVE_VERSION:
		var woodlot = data.get("woodlot")
		if not woodlot is Dictionary or not _integer(woodlot.get("day"), 0, total) or not _integer(woodlot.get("collected"), 0, Woodlot.DAILY_LIMIT):
			return false
		if int(woodlot["day"]) not in [0, total] or (int(woodlot["day"]) == 0) != (int(woodlot["collected"]) == 0):
			return false

	if data["version"] >= SOCIAL_SAVE_VERSION and not _valid_village_social(data.get("village_social"), total, int(data["version"])):
		return false
	if data["version"] >= LIFE_SAVE_VERSION and not _valid_village_life(data.get("village_life"), total):
		return false

	var weather: Dictionary = data["weather"]
	if not weather.get("type") in WEATHER_TYPES or not _number(weather.get("temperature"), -100, 100) or not _number(weather.get("target_temperature"), -100, 100) or not _integer(weather.get("days_remaining"), 0, 365):
		return false

	var inventory: Dictionary = data["inventory"]
	var slots = inventory.get("slots")
	if not slots is Array or slots.size() != Inventory.MAX_SLOTS or not _integer(inventory.get("selected_slot"), 0, Inventory.MAX_SLOTS - 1):
		return false
	for slot in slots:
		if slot == null:
			continue
		if not slot is Dictionary:
			return false
		var item := _item(slot.get("item_id"))
		if item == null or not _integer(slot.get("amount"), 1, item.max_stack):
			return false

		if data["version"] >= FRESHNESS_SAVE_VERSION and not _valid_batches(slot, item):
			return false
	if data["version"] >= FRESHNESS_SAVE_VERSION:
		if not data.get("food_storage") is Dictionary:
			return false
		var storage: Dictionary = data["food_storage"]
		var storage_total := 0
		for item_id in storage:
			var entry = storage[item_id]
			var food := _item(item_id)
			if food == null or not food.is_perishable() or not entry is Dictionary or entry.get("item_id") != item_id:
				return false
			if not _integer(entry.get("amount"), 1, FoodStorage.CAPACITY) or not _valid_batches(entry, food):
				return false
			storage_total += int(entry["amount"])
			if storage_total > FoodStorage.CAPACITY:
				return false

	if data["version"] >= PRESERVATION_SAVE_VERSION and not _valid_preservation(data.get("food_preservation")):
		return false

	if data["version"] >= EQUIPMENT_SAVE_VERSION:
		var equipment = data.get("house_equipment")
		if not equipment is Dictionary or equipment.size() != HouseEquipment.OFFERS.size():
			return false
		for id in HouseEquipment.OFFERS:
			if not equipment.get(id) is bool:
				return false
		if not equipment[HouseEquipment.CELLAR] and not data["food_storage"].is_empty():
			return false
		if not equipment[HouseEquipment.RACK] and data["food_preservation"]["contents"] != null:
			return false

	var plots: Dictionary = data["plots"]
	var trees: Dictionary = data["trees"]
	# Stable scene node names identify the static objects in version 1.
	# Reject unknown/missing plots rather than silently discarding crops.
	var plot_names: Array[String] = []
	var tree_names: Array[String] = []
	for child in template.get_children():
		if child is FarmPlot:
			plot_names.append(String(child.name))
		elif child is FarmTree:
			tree_names.append(String(child.name))
	if plots.size() != plot_names.size():
		return false
	for name in plots:
		if not name in plot_names or not plots[name] is Dictionary:
			return false
		if not _valid_plot(plots[name], total):
			return false
	for name in trees:
		if not name in tree_names:
			return false
		var tree := template.get_node(NodePath(name)) as FarmTree
		if not _integer(trees[name], 1, tree.health):
			return false
	if data["version"] >= CONSTRUCTION_SAVE_VERSION and not _valid_construction(data, template, total):
		return false
	if data["version"] >= WILDERNESS_SAVE_VERSION and not _valid_wilderness(data.get("wilderness"), total, int(data["version"])):
		return false
	if data["version"] >= LIVESTOCK_SAVE_VERSION and not _valid_livestock_market(data.get("livestock_market"), total):
		return false
	if data["version"] >= ECONOMY_SAVE_VERSION and not _valid_economy(data.get("economy"), total):
		return false
	if data["version"] >= SKILLS_SAVE_VERSION and not _valid_skills(data.get("skills")):
		return false
	var items: Array = data["world_items"]
	if items.size() > 10000:
		return false
	for item in items:
		if not item is Dictionary or _item(item.get("item_id")) == null or not _integer(item.get("amount"), 1, 2147483647) or not _position(item.get("position")):
			return false
		if data["version"] >= FRESHNESS_SAVE_VERSION and not _valid_batches(item, _item(item["item_id"])):
			return false
	return true


func _valid_plot(plot: Dictionary, total: int) -> bool:
	if not _integer(plot.get("soil_state"), 0, FarmPlot.SoilState.size() - 1) or not _number(plot.get("soil_moisture"), 0, 100) or not _integer(plot.get("last_weather_day"), 1, total):
		return false
	if not plot.has("crop"):
		return false
	var crop = plot["crop"]
	if crop != null:
		if not crop is Dictionary or plot["soil_state"] != FarmPlot.SoilState.TILLED:
			return false
		if _item(crop.get("item_id")) == null or CropManager.get_crop_data_by_item_id(crop["item_id"]).is_empty():
			return false
		if not _integer(crop.get("planted_day"), 1, total) or not _integer(crop.get("last_processed_day"), int(crop["planted_day"]), total):
			return false
		if not _number(crop.get("health"), 0, 100) or not _integer(crop.get("state"), 0, Crop.State.size() - 1):
			return false
		if not _integer(crop.get("dry_stress_days"), 0, total) or not _integer(crop.get("wet_stress_days"), 0, total):
			return false
	return true


func _valid_wilderness(value: Variant, total: int, version: int) -> bool:
	var ids := WildSite.SITES.keys() if version >= LIVESTOCK_SAVE_VERSION else ["berries", "fish", "hunt"]
	if not value is Dictionary or value.size() != ids.size():
		return false
	for id in ids:
		var entry = value.get(id)
		if not entry is Dictionary or not _integer(entry.get("day"), 0, total) or not _integer(entry.get("used"), 0, WildSite.SITES[id]["max_attempts"]):
			return false
		if int(entry["day"]) not in [0, total] or (int(entry["day"]) == 0) != (int(entry["used"]) == 0):
			return false
	return true


func _valid_livestock_market(value: Variant, total: int) -> bool:
	if not value is Dictionary or not _integer(value.get("day"), 0, total) or not value.get("used") is Dictionary:
		return false
	var usage: Dictionary = value["used"]
	if int(value["day"]) not in [0, total] or (int(value["day"]) == 0) != usage.is_empty():
		return false
	for id in usage:
		if not LivestockCatalog.MARKET_OFFERS.has(id) or not _integer(usage[id], 1, LivestockCatalog.MARKET_OFFERS[id]["limit"]):
			return false
	return true


func _valid_livestock_pen(value: Variant, species: String, total: int) -> bool:
	if not value is Dictionary:
		return false
	var settings: Dictionary = LivestockCatalog.SPECIES[species]
	var animals = value.get("animals")
	if not animals is Array or animals.size() > int(settings["capacity"]):
		return false
	if not _integer(value.get("next_id"), 1, LivestockCatalog.MAX_ID + 1) or not _integer(value.get("deaths"), 0, LivestockCatalog.MAX_ID):
		return false
	if int(value["next_id"]) != animals.size() + int(value["deaths"]) + 1:
		return false
	if not _integer(value.get("feed"), 0, settings["feed_capacity"]) or not _integer(value.get("water"), 0, LivestockCatalog.water_capacity(species)) or not value.get("insulated") is bool or not _integer(value.get("last_day"), total, total):
		return false
	var ids := {}
	for animal in animals:
		if not animal is Dictionary or not _integer(animal.get("id"), 1, int(value["next_id"]) - 1):
			return false
		var id := int(animal["id"])
		if ids.has(id) or not _integer(animal.get("health"), 1, 100) or not _integer(animal.get("satiety"), 0, 100) or not _integer(animal.get("hydration"), 0, 100) or not _integer(animal.get("progress"), 0, int(settings["production_goal"]) - 1):
			return false
		ids[id] = true
	if not value.has("products"):
		return false
	var products = value["products"]
	if products != null:
		if not products is Dictionary or products.get("item_id") != settings["product"] or not _integer(products.get("amount"), 1, settings["product_capacity"]):
			return false
		if not _valid_batches(products, _item(products["item_id"])):
			return false
	return true


func _valid_chest(value: Variant) -> bool:
	if not value is Array or value.size() != StorageChest.CAPACITY:
		return false
	for entry in value:
		if entry == null:
			continue
		if not entry is Dictionary:
			return false
		var item := _item(entry.get("item_id"))
		if item == null or not _integer(entry.get("amount"), 1, item.max_stack) or not _valid_batches(entry, item):
			return false
	return true


func _valid_construction(data: Dictionary, template: Node, total: int) -> bool:
	var entries = data.get("construction")
	if not entries is Array or entries.size() > BuildCatalog.MAX_STRUCTURES:
		return false
	var reserved := BuildCatalog.reserved_rects(template, data["trees"].keys())
	var cells := {}
	for entry in entries:
		if not entry is Dictionary or not entry.get("kind") is String or not BuildCatalog.RECIPES.has(entry["kind"]):
			return false
		var grid = entry.get("cell")
		if not grid is Array or grid.size() != 2 or not _integer(grid[0], 0, 24) or not _integer(grid[1], 0, 13):
			return false
		var cell := Vector2i(int(grid[0]), int(grid[1]))
		var kind: String = entry["kind"]
		if not BuildCatalog.site_allowed(cell, reserved, kind):
			return false
		for occupied in BuildCatalog.occupied_cells(kind, cell):
			if cells.has(occupied):
				return false
			cells[occupied] = true
		if not entry.get("vertical") is bool or not entry.get("opened") is bool:
			return false
		if entry["vertical"] and not BuildCatalog.rotatable(kind) or entry["opened"] and kind != "gate":
			return false
		if kind == "plot":
			if not entry.get("plot") is Dictionary or not _valid_plot(entry["plot"], total):
				return false
		elif entry.has("plot"):
			return false
		var species := LivestockCatalog.species_for_building(kind)
		if not species.is_empty():
			if data["version"] < LIVESTOCK_SAVE_VERSION or not _valid_livestock_pen(entry.get("livestock"), species, total):
				return false
		elif entry.has("livestock"):
			return false
		if kind == "chest":
			if data["version"] < STORAGE_SAVE_VERSION or not _valid_chest(entry.get("storage")):
				return false
		elif entry.has("storage"):
			return false
		# A player can stand on an opened gate, but must never load inside a solid structure.
		if data["location"] == FarmWorld.FARM and not data["house"]["player_inside"] and not entry["opened"]:
			if BuildCatalog.collision_rect(kind, cell, entry["vertical"]).grow(-0.25).intersects(BuildCatalog.player_rect(_decode_position(data["player_position"]))):
				return false
	return true


func _restore_state(farm: Node, data: Dictionary) -> void:
	SurvivalFailure.clear()
	var time: Dictionary = data["time"]
	GameTime.days_per_season = int(time["days_per_season"])
	GameTime.day = int(time["day"])
	GameTime.hour = int(time["hour"])
	GameTime.minute = int(time["minute"])
	GameTime.year = int(time["year"])
	GameTime.total_day = int(time["total_day"])
	GameTime._timer = 0.0

	var weather: Dictionary = data["weather"]
	Weather.current_weather = weather["type"]
	Weather.current_temperature = float(weather["temperature"])
	Weather.target_temperature = float(weather["target_temperature"])
	Weather.weather_days_remaining = int(weather["days_remaining"])

	var inventory: Dictionary = data["inventory"]
	Inventory.slots.fill(null)
	for i in range(Inventory.MAX_SLOTS):
		var slot = inventory["slots"][i]
		if slot != null:
			Inventory.slots[i] = InventorySlot.new(ItemDatabase.get_item(slot["item_id"]), int(slot["amount"]), slot["food_batches"] if data["version"] >= FRESHNESS_SAVE_VERSION else [])
	Inventory.select_slot(int(inventory["selected_slot"]))
	Inventory.inventory_changed.emit()
	# Earlier saves already had these installations for free. Keep them,
	# including empty installations, when migrating a pre-purchase save.
	var equipment := {HouseEquipment.CELLAR: data["version"] >= FRESHNESS_SAVE_VERSION, HouseEquipment.RACK: data["version"] >= PRESERVATION_SAVE_VERSION}
	HouseEquipment.restore_state(data["house_equipment"] if data["version"] >= EQUIPMENT_SAVE_VERSION else equipment)
	FoodStorage.restore_state(data["food_storage"] if data["version"] >= FRESHNESS_SAVE_VERSION else {})
	FoodPreservation.restore_state(data["food_preservation"] if data["version"] >= PRESERVATION_SAVE_VERSION else {})
	VillageSocial.restore_state(data["village_social"] if data["version"] >= SOCIAL_SAVE_VERSION else {})
	VillageLife.restore_state(data["village_life"] if data["version"] >= LIFE_SAVE_VERSION else {})
	VillageEconomy.restore_state(data["economy"] if data["version"] >= ECONOMY_SAVE_VERSION else {})
	PlayerSkills.restore_state(data["skills"] if data["version"] >= SKILLS_SAVE_VERSION else {})

	var player := farm.get_node("Player") as CharacterBody2D
	var house := farm.get_node("House") as FarmHouse
	var player_position := _decode_position(data["player_position"])
	var location: String = data["location"] if data["version"] >= LOCATION_SAVE_VERSION else FarmWorld.FARM
	var house_state := HouseClimate.default_state(Weather.current_temperature)
	if data["version"] >= HOUSE_SAVE_VERSION:
		house_state = data["house"].duplicate()
		if data["version"] < QUALITY_SAVE_VERSION:
			house_state["condition"] = HouseClimate.START_CONDITION
			house_state["insulation"] = HouseClimate.START_INSULATION
		if data["version"] < BOUNDED_HEAT_SAVE_VERSION:
			# The old stove could create extreme temperatures. Normalize
			# legacy overheating once, without changing legitimate hot weather.
			var legacy_ceiling := maxf(HouseClimate.STOVE_MAX_ROOM_TEMPERATURE, Weather.current_temperature)
			house_state["indoor_temperature"] = minf(float(house_state["indoor_temperature"]), legacy_ceiling)
		if data["version"] == HOUSE_SAVE_VERSION:
			house_state["fuel_minutes"] = 0
			# Previous indoor saves may overlap the newly placed solid stove.
			if house_state["player_inside"] and house.blocks_stove_position(player_position):
				player_position = house.inside_spawn.global_position
	elif house.blocks_legacy_position(player_position):
		# Old saves may have been made where the newly added house stands.
		# Move those players to the doorway instead of trapping them in a wall.
		player_position = house.outside_spawn.global_position
	# Old maps had no movement limits; relocate an old off-map player to
	# the safe original farm spawn instead of stranding them off-screen.
	if not FarmWorld.valid_local_position(player_position):
		player_position = player.global_position
	HouseClimate.restore_state(house_state)
	(farm as FarmWorld).restore_location(location, player_position)

	# Start from a fresh farm, remove its default drops, and restore the
	# exact saved survivors and drops (including partially collected items).
	for child in farm.get_children():
		if child is FarmTree:
			var tree_id := String(child.name)
			if data["trees"].has(tree_id):
				child.health = int(data["trees"][tree_id])
			else:
				farm.remove_child(child)
				child.queue_free()
		elif child is WorldItem:
			farm.remove_child(child)
			child.queue_free()
		elif child is FarmPlot:
			child.restore_state(data["plots"][String(child.name)])
	farm.get_node("Construction").restore_state(data["construction"] if data["version"] >= CONSTRUCTION_SAVE_VERSION else [])
	farm.get_node("Woodlot").restore_state(data["woodlot"] if data["version"] >= WOODLOT_SAVE_VERSION else {})
	farm.get_node("Wilderness").restore_state(data["wilderness"] if data["version"] >= WILDERNESS_SAVE_VERSION else {})
	farm.get_node("LivestockMarket").restore_state(data["livestock_market"] if data["version"] >= LIVESTOCK_SAVE_VERSION else {})
	var world_item_scene := load(WORLD_ITEM_PATH) as PackedScene
	for item in data["world_items"]:
		var world_item := world_item_scene.instantiate() as WorldItem
		world_item.setup(ItemDatabase.get_item(item["item_id"]), int(item["amount"]), item["food_batches"] if data["version"] >= FRESHNESS_SAVE_VERSION else [])
		farm.add_child(world_item)
		world_item.global_position = _decode_position(item["position"])

	# Version 1 saves did not track vitals. Upgrade on the next save, with
	# full health/satiety and normal temperature, without losing the farm.
	var vitals: Dictionary = PlayerVitals.default_state()
	if data["version"] >= VITALS_SAVE_VERSION:
		vitals = data["vitals"].duplicate()
		# Earlier versions allowed playing at zero health. Give those saves
		# a one-time chance to recover while preserving the rest of the farm.
		if data["version"] < DEATH_SAVE_VERSION and float(vitals["health"]) <= 0.0:
			vitals["health"] = LEGACY_ZERO_HEALTH_RECOVERY
	PlayerVitals.restore_state(vitals)
	PlayerRest.restore_state(data["rest"] if data["version"] >= REST_SAVE_VERSION else PlayerRest.default_state())

	# Do not emit a minute, day or season change here: loading must not age crops,
	# generate new weather, or advance the calendar.
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	Weather.weather_changed.emit(Weather.current_weather, Weather.current_temperature)
