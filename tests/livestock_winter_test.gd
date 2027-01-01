extends Node

var checks := 0
var failures := 0
var result_seed := 2026


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func run_tests() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			result_seed = int(arg.trim_prefix("--seed="))
	seed(result_seed)
	var world := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	await get_tree().process_frame
	var construction: FarmConstruction = world.get_node("Construction")
	Inventory.slots.fill(null)
	Inventory.add_item("watering_can", 1)
	Inventory.add_item("plank", 40)
	Inventory.add_item("oats", 90)
	Inventory.add_item("hay", 120)
	Inventory.select_slot(0)
	# A stocked, prepared farm at the end of autumn. The test isolates
	# animal survival from player survival, using the real day/weather signals.
	GameTime.day = GameTime.days_per_season * 3
	GameTime.total_day = GameTime.day
	Weather.current_temperature = -3.0
	Weather.target_temperature = -3.0
	Weather.current_weather = "Klart"
	Weather.weather_days_remaining = 1
	world.player.global_position = Vector2(408, 203)
	check(construction.build_at("coop", Vector2i(9, 2))["ok"], "Prepared coop")
	world.player.global_position = Vector2(516, 190)
	check(construction.build_at("barn", Vector2i(11, 1))["ok"], "Prepared barn")
	var coop := construction.structures.get(Vector2i(9, 2)) as LivestockPen
	var barn := construction.structures.get(Vector2i(11, 1)) as LivestockPen
	if coop == null or barn == null:
		get_tree().quit(1)
		return
	for i in range(3):
		check(coop.add_animal(), "Add fixture hen")
	for i in range(2):
		check(barn.add_animal(), "Add fixture sheep")
	var egg_count := 0
	var wool_count := 0
	var minimum_hen := 100
	var minimum_sheep := 100
	var min_temperature := 100.0
	var hay_start := Inventory.get_amount("hay")
	var oats_start := Inventory.get_amount("oats")
	for pen: LivestockPen in [coop, barn]:
		world.player.global_position = pen.global_position + Vector2(0, BuildCatalog.collision_size(pen.kind, false).y * 0.5 + 15)
		check(pen.upgrade_insulation()["ok"], "Prepare winter insulation")
		check(pen.deposit_feed(999)["ok"], "Stock winter feed")
	# Advance through all 28 winter days using actual weather transitions.
	for i in range(GameTime.days_per_season):
		PlayerRest.energy = 100.0
		for pen: LivestockPen in [coop, barn]:
			world.player.global_position = pen.global_position + Vector2(0, BuildCatalog.collision_size(pen.kind, false).y * 0.5 + 15)
			select_can()
			if pen.water < pen.animals.size() * 2:
				pen.fill_water()
			if pen.feed < pen.feed_need():
				pen.deposit_feed(999)
			if pen.product_amount() > 0:
				var count := pen.product_amount()
				if pen.collect_products()["ok"]:
					if pen == coop:
						egg_count += count - pen.product_amount()
					else:
						wool_count += count - pen.product_amount()
		GameTime.advance_day()
		min_temperature = minf(min_temperature, Weather.current_temperature)
		for animal in coop.animals:
			minimum_hen = mini(minimum_hen, animal["health"])
		for animal in barn.animals:
			minimum_sheep = mini(minimum_sheep, animal["health"])
		check(coop.animals.size() == 3 and barn.animals.size() == 2, "All five animals survive winter day %d" % (i + 1))
		check(coop.water >= 0 and barn.water >= 0 and coop.feed >= 0 and barn.feed >= 0, "Resource buffers remain bounded")
	check(GameTime.get_season() == "Vinter" and GameTime.get_day_of_season() == GameTime.days_per_season, "Entire winter processed")
	check(hay_start - Inventory.get_amount("hay") - barn.feed == 112, "Two sheep consume exactly 112 hay over 28 winter days")
	check(oats_start - Inventory.get_amount("oats") - coop.feed == 84, "Three hens consume exactly 84 oats")
	check(coop.deaths == 0 and barn.deaths == 0 and minimum_hen > 0 and minimum_sheep > 0, "Prepared animals survive")
	check(egg_count > 0 and wool_count > 0, "Prepared animals produce during winter")
	print("Winter seed %d | Coldest %.1f C | Lowest hen %d, sheep %d | Eggs %d, wool %d" % [result_seed, min_temperature, minimum_hen, minimum_sheep, egg_count, wool_count])
	print("LIVESTOCK WINTER TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func select_can() -> void:
	for i in range(Inventory.MAX_SLOTS):
		var slot := Inventory.slots[i]
		if slot != null and slot.item.item_id == "watering_can":
			Inventory.select_slot(i)
			return
