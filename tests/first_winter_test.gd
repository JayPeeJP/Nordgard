extends Node

var checks := 0
var failures := 0
var farm: Node2D
var player: CharacterBody2D
var house: FarmHouse
var woodlot: Woodlot
var plots: Array[FarmPlot] = []
var harvested_wood := 0
var burned_wood := 0
var minimum_winter_health := 100.0
var dried_count := 0
var outside_minutes := 0
var drained_actions := 0
var sleep_count := 0
var test_seed := 2026
var stockpile: StorageChest
var stockpile_used := 0
var winter_wood_collected := 0
var winter_wood_burned := 0
var min_energy := 100.0
var reserve_target := 100
var no_stockpile := false
var winter_no_fuel_minutes := 0


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func set_farm() -> void:
	farm = get_tree().current_scene as Node2D
	player = farm.get_node("Player")
	house = farm.get_node("House")
	woodlot = farm.get_node("Woodlot")
	plots.clear()
	for child in farm.get_children():
		if child is FarmPlot:
			plots.append(child)


func select_item(item_id: String) -> bool:
	for i in range(Inventory.slots.size()):
		var slot := Inventory.slots[i]
		if slot != null and slot.item.item_id == item_id:
			Inventory.select_slot(i)
			return true
	return false


func get_food_points() -> float:
	var points := 0.0
	for slot in Inventory.slots:
		if slot != null and slot.item.is_edible():
			points += slot.amount * slot.item.satiety_restore
	for slot: InventorySlot in FoodStorage.stored.values():
		points += slot.amount * slot.item.satiety_restore
	return points


func at_station(path: String) -> void:
	player.global_position = house.get_node(path).global_position + Vector2(-25, 0)


func enter_house() -> void:
	if not HouseClimate.player_inside:
		player.global_position = house.outside_spawn.global_position
		house.toggle_door()


func leave_house() -> void:
	if HouseClimate.player_inside:
		player.global_position = house.inside_spawn.global_position
		house.toggle_door()


func collect_wood(target: int) -> void:
	select_item("axe")
	player.global_position = woodlot.global_position + Vector2(0, 33)
	for _i in range(4):
		if Inventory.get_amount("wood") >= target or woodlot.get_remaining() <= 0:
			break
		var before := Inventory.get_amount("wood")
		woodlot.interact()
		var moved := Inventory.get_amount("wood") - before
		harvested_wood += moved
		if GameTime.get_season() == "Vinter":
			winter_wood_collected += moved


# Build real storage from harvested wood, then move actual stacks through
# the chest API. No test-only supplies or free equipment.
func prepare_wood_storage() -> void:
	if no_stockpile or is_instance_valid(stockpile) or GameTime.get_season() == "Vår":
		return
	var construction: FarmConstruction = farm.get_node("Construction")
	var bench_cell := Vector2i(8, 2)
	var chest_cell := Vector2i(9, 1)
	if not construction.structures.has(bench_cell):
		player.global_position = BuildCatalog.center(bench_cell) + Vector2(0, 38)
		if not construction.build_at("workbench", bench_cell)["ok"]:
			return
	player.global_position = BuildCatalog.center(bench_cell) + Vector2(0, 38)
	while Inventory.get_amount("plank") < 4:
		if not construction.craft_item("plank")["ok"]:
			return
	player.global_position = BuildCatalog.center(chest_cell) + Vector2(0, 38)
	if construction.build_at("chest", chest_cell)["ok"]:
		stockpile = construction.structures[chest_cell]


func stored_wood() -> int:
	var count := 0
	if is_instance_valid(stockpile):
		for slot in stockpile.slots:
			if slot != null and slot.item.item_id == "wood":
				count += slot.amount
	return count


func manage_wood_storage() -> void:
	if not is_instance_valid(stockpile):
		return
	player.global_position = stockpile.global_position + Vector2(0, 30)
	if GameTime.get_season() == "Vinter":
		for i in range(stockpile.slots.size()):
			var slot := stockpile.slots[i]
			var needed := maxi(30 - Inventory.get_amount("wood"), 0)
			if needed == 0:
				break
			if slot != null and slot.item.item_id == "wood":
				stockpile_used += stockpile.transfer(false, i, needed)
	else:
		for i in range(Inventory.slots.size()):
			var slot := Inventory.slots[i]
			var excess := mini(maxi(Inventory.get_amount("wood") - 24, 0), maxi(reserve_target - stored_wood(), 0))
			if excess == 0:
				break
			if slot != null and slot.item.item_id == "wood":
				stockpile.transfer(true, i, excess)


func add_fuel(target: int) -> void:
	at_station("Interior/Stove")
	while HouseClimate.fuel_minutes <= target - HouseClimate.MINUTES_PER_WOOD and select_item("wood"):
		var before := HouseClimate.fuel_minutes
		house.get_node("Interior/Stove").interact()
		if HouseClimate.fuel_minutes == before:
			break
		burned_wood += 1
		if GameTime.get_season() == "Vinter":
			winter_wood_burned += 1


func store_food() -> void:
	if not HouseEquipment.has_equipment(HouseEquipment.CELLAR):
		return
	at_station("Interior/FoodStorage")
	for i in range(Inventory.slots.size()):
		var slot := Inventory.slots[i]
		if slot != null and slot.item.is_edible():
			Inventory.select_slot(i)
			FoodStorage.deposit_selected(slot.amount)


func collect_seeds() -> void:
	if not HouseClimate.player_inside:
		return
	# Withdraw before leaving; no remote cellar access.
	if GameTime.day <= GameTime.days_per_season * 3 - 8:
		at_station("Interior/FoodStorage")
		FoodStorage.withdraw("potato", maxi(6 - Inventory.get_amount("potato"), 0))


func select_seed() -> bool:
	return select_item("potato") or select_item("carrot")


func feed() -> void:
	# Prefer food nearest to spoilage. Keep six usable potatoes for planting
	# when possible; withdraw only one at a time so stored food stays cool.
	while PlayerVitals.satiety <= 90.0:
		var best := ""
		var best_minutes := INF
		for id in ["carrot", "potato", "dried_carrot", "dried_potato"]:
			var carried := Inventory.get_amount(id)
			var stored: InventorySlot = FoodStorage.stored.get(id)
			if carried + (stored.amount if stored != null else 0) <= (6 if id == "potato" else 0):
				continue
			for slot in Inventory.slots:
				if slot != null and slot.item.item_id == id:
					var minutes := float(slot.food_batches[0]["freshness"]) / ItemData.CARRIED_DECAY
					if minutes < best_minutes:
						best_minutes = minutes
						best = id
			if stored != null:
				var minutes := float(stored.food_batches[0]["freshness"]) / ItemData.CELLAR_DECAY
				if minutes < best_minutes:
					best_minutes = minutes
					best = id
		if best.is_empty():
			break
		if Inventory.get_amount(best) == 0:
			at_station("Interior/FoodStorage")
			FoodStorage.withdraw(best, 1)
		if not select_item(best) or not PlayerVitals.eat_selected_food():
			break


func farm_crops() -> void:
	for plot in plots:
		player.global_position = plot.global_position + Vector2(30, 0)
		if is_instance_valid(plot.current_crop):
			if plot.current_crop.state in [Crop.State.READY, Crop.State.OVERRIPE, Crop.State.ROTTEN, Crop.State.DEAD]:
				if not select_seed():
					select_item("axe")
				plot.interact()
		# Plant only if there is enough time before the winter. Crop health
		# and maturity are determined by the real weather and plot logic.
		if plot.current_crop == null and GameTime.day <= GameTime.days_per_season * 3 - 8:
			if select_seed():
				select_item("hoe")
				plot.interact()
				if select_seed():
					plot.interact()
		if plot.current_crop != null and plot.soil_moisture > 65.0:
			select_item("shovel")
			while plot.soil_moisture > 65.0:
				plot.interact()
				drained_actions += 1
		if plot.current_crop != null and plot.soil_moisture < 50.0:
			select_item("watering_can")
			plot.interact()
	# Harvest drops can be collected when space becomes available.
	for child in farm.get_children():
		if child is WorldItem and not child.is_queued_for_deletion() and child.item_data.is_edible():
			player.global_position = child.global_position
			child.interact()


func preserve_food() -> void:
	if not HouseEquipment.has_equipment(HouseEquipment.RACK):
		store_food()
		return
	at_station("Interior/PreservationRack")
	if FoodPreservation.is_ready():
		dried_count += FoodPreservation.collect()
	if FoodPreservation.contents == null and HouseClimate.is_burning() and GameTime.day >= 32 and GameTime.day < 85:
		# Save seed potatoes and some fresh potatoes; dry surplus for winter.
		var carried := Inventory.get_amount("potato")
		if carried > 10 and select_item("potato"):
			FoodPreservation.start_selected(mini(10, carried - 10))
		elif Inventory.get_amount("carrot") > 8 and select_item("carrot"):
			FoodPreservation.start_selected(Inventory.get_amount("carrot") - 4)
	store_food()


func advance(minutes: int) -> void:
	for _i in range(minutes):
		if SurvivalFailure.dead:
			break
		GameTime.advance_minute()
		min_energy = minf(min_energy, PlayerRest.energy)
		if GameTime.get_season() == "Vinter":
			minimum_winter_health = minf(minimum_winter_health, PlayerVitals.health)
			if HouseClimate.fuel_minutes == 0 and Weather.current_temperature < 8.0:
				winter_no_fuel_minutes += 1


# Visit the actual seller during working hours, paying from harvested wood.
func buy_installations() -> void:
	var world := farm as FarmWorld
	var seller := VillageSocial.equipment_seller()
	if seller.is_empty():
		return
	var resident := world.get_node("Village/Residents").get_node(NodePath(VillageSocial.PROFILES[seller].display_name)) as VillageResident
	if resident.activity != VillageResident.Activity.WORK:
		return
	for id in HouseEquipment.OFFERS:
		if HouseEquipment.has_equipment(id):
			continue
		if Inventory.get_amount("wood") < int(HouseEquipment.OFFERS[id]["cost"]) + 4:
			break
		player.global_position = world.get_node("VillageGate").global_position
		if not world.try_travel(world.get_node("VillageGate")):
			return
		player.global_position = resident.global_position + Vector2(0, 28)
		var result := VillageSocial.buy_equipment(resident, id)
		player.global_position = world.get_node("Village/FarmGate").global_position
		world.try_travel(world.get_node("Village/FarmGate"))
		if not result["ok"]:
			break
		print("PURCHASE: ", id, " day=", GameTime.total_day)


func prepared_year() -> void:
	var first_winter_stock := 0.0
	var first_winter_wood := 0
	var previous_day := -1
	while GameTime.year == 1 and not SurvivalFailure.dead:
		var winter := GameTime.get_season() == "Vinter"
		var hour := GameTime.hour
		if previous_day != GameTime.total_day and hour >= 6 and hour < 12:
			previous_day = GameTime.total_day
			if winter and GameTime.get_day_of_season() == 1:
				first_winter_stock = get_food_points()
				first_winter_wood = Inventory.get_amount("wood") + stored_wood()
				print("WINTER START: food points=", first_winter_stock, " wood=", first_winter_wood, " health=", PlayerVitals.health)
			collect_seeds()
			leave_house()
			# Weather controls woodlot yield; each interaction costs energy.
			collect_wood(40)
			prepare_wood_storage()
			manage_wood_storage()
			buy_installations()
			at_station("MaintenanceStation")
			while HouseEquipment.has_equipment(HouseEquipment.RACK) and HouseEquipment.has_equipment(HouseEquipment.CELLAR) and HouseClimate.get_insulation_cost() > 0 and Inventory.get_amount("wood") >= HouseClimate.get_insulation_cost() + 8:
				if not house.get_node("MaintenanceStation").upgrade():
					break
			while HouseEquipment.has_equipment(HouseEquipment.CELLAR) and HouseClimate.house_condition < 90.0 and Inventory.get_amount("wood") >= HouseClimate.get_repair_cost() + 8 and HouseClimate.get_repair_cost() > 0:
				if not house.get_node("MaintenanceStation").repair():
					break
			if not winter:
				farm_crops()
			# Charge a real hour outside for field and woodland work.
			advance(60)
			buy_installations()
			outside_minutes += 60
			enter_house()
			add_fuel(960 if Weather.current_temperature < 10.0 else 480 if PlayerVitals.body_temperature < 36.5 else 0)
			preserve_food()
			feed()
			print("YEAR DAY ", GameTime.day, " food=", snappedf(get_food_points(), 0.1), " wood=", Inventory.get_amount("wood"), " hp=", snappedf(PlayerVitals.health, 0.1), " sat=", snappedf(PlayerVitals.satiety, 0.1), " temp=", snappedf(Weather.current_temperature, 0.1))
		elif not PlayerRest.is_resting():
			enter_house()
			feed()
			if Weather.current_temperature < 10.0 or HouseClimate.indoor_temperature < 10.0:
				add_fuel(960)
			preserve_food()
			if GameTime.hour == 22:
				at_station("Interior/Bed")
				if PlayerRest.start(PlayerRest.Mode.SLEEPING, 480):
					sleep_count += 1
		advance(60)
		if GameTime.total_day % 4 == 0 and GameTime.hour == 0:
			await get_tree().process_frame
	if no_stockpile:
		check(not is_instance_valid(stockpile) and first_winter_wood < WinterPlanning.BUFFER_LOGS_PER_DAY * GameTime.days_per_season, "Comparison enters winter without stockpile")
		check(winter_no_fuel_minutes > 1440, "No reserve leads to over a day of cold-weather fuel interruptions")
		print("UNPREPARED RESULT: year=", GameTime.year, " day=", GameTime.day, " health=", PlayerVitals.health, " minimum_winter_health=", minimum_winter_health, " cold_minutes_without_fuel=", winter_no_fuel_minutes, " winter_gathered=", winter_wood_collected, " winter_burned=", winter_wood_burned)
		return
	check(HouseEquipment.has_equipment(HouseEquipment.CELLAR) and HouseEquipment.has_equipment(HouseEquipment.RACK), "Both installations purchased using real barter")
	check(GameTime.year == 2 and not SurvivalFailure.dead, "Prepared farm survives through first spring")
	check(first_winter_stock >= 24.0 * 20.0, "Prepared farm enters winter with at least 20 days of food")
	check(first_winter_wood >= WinterPlanning.BUFFER_LOGS_PER_DAY * GameTime.days_per_season, "Prepared farm enters winter with recommended reserve")
	check(stockpile_used > 0 and is_instance_valid(stockpile), "Winter consumes wood stored in a real crafted chest")
	check(winter_wood_collected <= Woodlot.WINTER_LIMIT * GameTime.days_per_season, "Winter woodland quota enforced across full season")
	check(winter_wood_burned > winter_wood_collected, "Heating requires reserves beyond winter collection")
	check(minimum_winter_health > 0 and dried_count > 0, "Winter uses preservation and living player")
	check(sleep_count >= 100 and outside_minutes >= 110 * 60, "Regular sleep and real outdoor work time")
	check(drained_actions > 0 and farm.get_node("UI/ScreenUI/HUD").winter_label.text == "Første vinter overlevd!", "Drainage used and spring milestone shown")
	check(Inventory.get_amount("potato") + (FoodStorage.stored["potato"].amount if FoodStorage.stored.has("potato") else 0) >= 1, "Seed potato remains for next spring")
	check(VillageLife.live_count() > 0, "Default weather does not make the village inevitably perish")
	for id in VillageSocial.PROFILES:
		print("VILLAGE WINTER RESULT: ", id, " ", VillageLife.status_text(id).replace("\n", " | "))
	print("WINTER RESULT: year=", GameTime.year, " day=", GameTime.day, " health=", PlayerVitals.health, " min_winter_hp=", minimum_winter_health, " wood collected=", harvested_wood, " wood burned=", burned_wood, " dried=", dried_count, " food=", get_food_points(), " winter_gathered=", winter_wood_collected, " winter_burned=", winter_wood_burned, " from_chest=", stockpile_used, " min_energy=", min_energy)


func run_tests() -> void:
	var initial := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(initial)
	get_tree().current_scene = initial
	set_farm()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			test_seed = int(arg.trim_prefix("--seed="))
		elif arg == "--no-stockpile":
			no_stockpile = true
	seed(test_seed)
	Weather.reset_to_start()
	await prepared_year()
	print("WINTER TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
