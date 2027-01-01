extends Node

var checks := 0
var failures := 0
var test_path := "user://house_insulation_test_%s.json" % Time.get_ticks_usec()


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func set_house(temperature: float, condition: float, insulation: float, fuel: int = 0, inside: bool = false) -> void:
	HouseClimate.restore_state({
		"indoor_temperature": temperature,
		"condition": condition,
		"insulation": insulation,
		"fuel_minutes": fuel,
		"player_inside": inside
	})


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	await get_tree().process_frame
	var house := farm.get_node("House") as FarmHouse
	var player := farm.get_node("Player") as CharacterBody2D
	var hud = farm.get_node("UI/ScreenUI/HUD")
	check(HouseClimate.house_condition == 75.0 and HouseClimate.insulation == 60.0, "New farm starts at 75% condition and 60% insulation")
	check(is_equal_approx(HouseClimate.get_heat_loss_multiplier("Klart"), 1.0), "Starting quality preserves previous calm-weather heat-loss baseline")
	check(hud.house_condition_label.text == "Tilstand: 75,0 %" and hud.insulation_label.text == "Isolasjon: 60,0 %", "HUD displays starting quality")
	check(hud.heat_loss_label.text.begins_with("Varmetap: ×"), "HUD displays relative heat transfer")

	var calm := HouseClimate.get_heat_loss_multiplier("Klart")
	var rain := HouseClimate.get_heat_loss_multiplier("Regn")
	var storm := HouseClimate.get_heat_loss_multiplier("Storm")
	var blizzard := HouseClimate.get_heat_loss_multiplier("Snøstorm")
	check(calm < rain and rain < storm and storm < blizzard, "Weather progressively increases heat leakage")
	check(HouseClimate.get_heat_loss_multiplier("Overskyet") == calm, "Cloudy calm weather matches clear")
	check(HouseClimate.get_heat_loss_multiplier("Snø") > calm, "Snow increases heat transfer")

	# Quality inputs independently affect exchange; no direct fuel-rate buff.
	HouseClimate.set_house_condition(100.0)
	var sturdy_calm := HouseClimate.get_heat_loss_multiplier("Klart")
	check(sturdy_calm < calm and HouseClimate.insulation == 60.0, "Repairs reduce leakage without changing base insulation")
	HouseClimate.set_insulation(100.0)
	var quality_calm := HouseClimate.get_heat_loss_multiplier("Klart")
	var quality_blizzard := HouseClimate.get_heat_loss_multiplier("Snøstorm")
	check(is_equal_approx(quality_calm, 0.48) and quality_calm < sturdy_calm, "Better insulation independently reduces leakage")
	HouseClimate.set_house_condition(0.0)
	var damaged_calm := HouseClimate.get_heat_loss_multiplier("Klart")
	var damaged_blizzard := HouseClimate.get_heat_loss_multiplier("Snøstorm")
	check(damaged_calm > quality_calm, "Damaged structure leaks more heat")
	check(damaged_blizzard / damaged_calm > quality_blizzard / quality_calm, "Wind and blizzards affect damaged houses disproportionately")
	HouseClimate.set_insulation(0.0)
	check(is_equal_approx(HouseClimate.get_heat_loss_multiplier("Klart"), 2.56), "Worst calm-weather quality has bounded leakage")
	check(is_equal_approx(HouseClimate.get_heat_loss_multiplier("Snøstorm"), 2.56 * 1.65), "Worst blizzard leakage is finite")
	check(hud.house_condition_label.modulate != Color.WHITE and hud.heat_loss_label.text.begins_with("Varmetap: ×"), "HUD highlights very low condition")

	HouseClimate.set_house_condition(-10.0)
	HouseClimate.set_insulation(200.0)
	check(HouseClimate.house_condition == 0.0 and HouseClimate.insulation == 100.0, "Future repair/upgrade setters clamp bounds")
	HouseClimate.set_house_condition(150.0)
	HouseClimate.set_insulation(-5.0)
	check(HouseClimate.house_condition == 100.0 and HouseClimate.insulation == 0.0, "Reverse bounds also clamped")
	HouseClimate.set_house_condition(NAN)
	HouseClimate.set_insulation(INF)
	check(HouseClimate.house_condition == 100.0 and HouseClimate.insulation == 0.0, "Non-finite changes ignored")

	# Compare actual thermal histories from identical starts.
	set_house(18.0, 100.0, 100.0)
	for i in range(240):
		HouseClimate.simulate_minute(-20.0, "Snøstorm")
	var good_unheated := HouseClimate.indoor_temperature
	check(good_unheated < 18.0 and good_unheated > -20.0, "Insulation slows cooling but does not create heat")
	set_house(18.0, 20.0, 20.0)
	for i in range(240):
		HouseClimate.simulate_minute(-20.0, "Snøstorm")
	var bad_unheated := HouseClimate.indoor_temperature
	check(good_unheated > bad_unheated + 10.0, "Repaired insulated house retains much more heat without fuel")

	set_house(0.0, 100.0, 100.0, HouseClimate.MINUTES_PER_WOOD)
	for i in range(HouseClimate.MINUTES_PER_WOOD):
		HouseClimate.simulate_minute(-20.0, "Snøstorm")
	var good_heated := HouseClimate.indoor_temperature
	check(HouseClimate.fuel_minutes == 0 and good_heated > 15.0, "One log heats a good house enough in a blizzard")
	set_house(0.0, 20.0, 20.0, HouseClimate.MINUTES_PER_WOOD)
	for i in range(HouseClimate.MINUTES_PER_WOOD):
		HouseClimate.simulate_minute(-20.0, "Snøstorm")
	check(HouseClimate.fuel_minutes == 0 and HouseClimate.indoor_temperature < good_heated - 10.0, "Same log produces much lower indoor temperature in leaky house")
	check(HouseClimate.get_heat_loss_multiplier("Snøstorm") > 2.0, "Bad house requires more heating to maintain equal temperature")

	set_house(15.0, 100.0, 100.0)
	for i in range(240):
		HouseClimate.simulate_minute(30.0, "Klart")
	var good_summer := HouseClimate.indoor_temperature
	set_house(15.0, 20.0, 20.0)
	for i in range(240):
		HouseClimate.simulate_minute(30.0, "Klart")
	check(good_summer > 15.0 and good_summer < HouseClimate.indoor_temperature and HouseClimate.indoor_temperature < 30.0, "Insulation also slows unwanted heat entry on hot days")

	# At equilibrium neither cold wind nor insulation changes the air temperature
	# instantly. The stove still adds the same heat per unit of fuel.
	set_house(5.0, 20.0, 20.0, 1)
	HouseClimate.simulate_minute(5.0, "Snøstorm")
	check(is_equal_approx(HouseClimate.indoor_temperature, 5.0 + HouseClimate.STOVE_HEAT_PER_MINUTE), "No extra heat loss at equal indoor/outdoor air")
	check(HouseClimate.fuel_minutes == 0, "Quality does not alter the burn rate")
	HouseClimate.simulate_minute(5.0, "Snøstorm")
	check(HouseClimate.indoor_temperature < 5.0 + HouseClimate.STOVE_HEAT_PER_MINUTE, "Burnout returns to normal heat exchange")
	var original_response := HouseClimate.thermal_response_minutes
	HouseClimate.thermal_response_minutes = 1.0
	set_house(15.0, 0.0, 0.0)
	HouseClimate.simulate_minute(-20.0, "Snøstorm")
	check(is_equal_approx(HouseClimate.indoor_temperature, -20.0), "Extreme rapid heat transfer cannot overshoot outdoor temperature")
	HouseClimate.thermal_response_minutes = original_response

	# One full simulated day under each weather yields exactly its rate,
	# independently of the player's location, stove state or HUD refresh.
	for weather in ["Klart", "Overskyet", "Regn", "Snø", "Storm", "Snøstorm"]:
		set_house(5.0, 75.0, 60.0)
		for i in range(1440):
			HouseClimate.simulate_minute(5.0, weather)
		check(is_equal_approx(HouseClimate.house_condition, 75.0 - HouseClimate.get_wear_per_day(weather)), "One day wear under " + weather)
		check(HouseClimate.insulation == 60.0 and HouseClimate.fuel_minutes == 0, "Weather wear does not lower upgradeable insulation or make fuel: " + weather)
	check(HouseClimate.get_wear_per_day("Snøstorm") > HouseClimate.get_wear_per_day("Storm") and HouseClimate.get_wear_per_day("Storm") > HouseClimate.get_wear_per_day("Regn"), "Severe weather wears building more quickly")

	set_house(5.0, 0.0001, 60.0)
	for i in range(10):
		HouseClimate.simulate_minute(5.0, "Snøstorm")
	check(HouseClimate.house_condition == 0.0 and HouseClimate.insulation == 60.0, "Wear floors at zero, insulation unchanged")
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door() and HouseClimate.player_inside, "At zero condition prototype house is still enterable")
	check(house.toggle_door(), "At zero condition exit works")

	# Actual autoload clock drives exactly one tick per minute.
	Weather.current_weather = "Storm"
	Weather.current_temperature = -10.0
	set_house(5.0, 50.0, 55.0, 90)
	GameTime.hour = 10
	GameTime.minute = 0
	var before := HouseClimate.capture_state()
	var expected_temperature := 5.0 + (-10.0 - 5.0) * HouseClimate.get_heat_loss_multiplier("Storm") / HouseClimate.thermal_response_minutes + HouseClimate.STOVE_HEAT_PER_MINUTE
	GameTime.advance_minute()
	check(is_equal_approx(HouseClimate.indoor_temperature, expected_temperature), "Actual game-minute uses current weather in heat exchange")
	check(is_equal_approx(HouseClimate.house_condition, 50.0 - HouseClimate.get_wear_per_day("Storm") / 1440.0) and HouseClimate.fuel_minutes == 89, "Actual game-minute wears once and burns once")
	check(HouseClimate.house_condition < float(before["condition"]), "Unoccupied house still wears")
	before = HouseClimate.capture_state()
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	Weather.current_weather = "Snøstorm"
	Weather.weather_changed.emit(Weather.current_weather, Weather.current_temperature)
	check(HouseClimate.capture_state() == before, "Calendar/weather refresh changes no physical state")
	var expected_hud := "Varmetap: ×" + ("%.2f" % HouseClimate.get_heat_loss_multiplier("Snøstorm")).replace(".", ",")
	check(hud.heat_loss_label.text == expected_hud, "Weather-only refresh recalculates HUD multiplier")
	GameTime.set_test_time(true)
	GameTime.advance_minute()
	GameTime.set_test_time(false)
	check(is_equal_approx(HouseClimate.house_condition, float(before["condition"]) - HouseClimate.get_wear_per_day("Snøstorm") / 1440.0) and HouseClimate.fuel_minutes == 88, "Test clock wears and burns at same per-minute rate")

	# Save/load exact quality together with heat, fuel and indoor presence.
	player.global_position = house.outside_spawn.global_position
	check(house.toggle_door(), "Enter before save")
	set_house(15.5, 42.5, 81.5, 187, true)
	var saved_position := player.global_position
	var saved_house := HouseClimate.capture_state()
	check(SaveManager.save_game(test_path), "Save quality and burning stove indoors")
	var saved := SaveManager._read_data(test_path)
	check(saved["version"] == SaveManager.SAVE_VERSION and saved["house"]["condition"] == 42.5 and saved["house"]["insulation"] == 81.5, "Version 15 serializes quality")
	set_house(0.0, 0.0, 0.0, 0, true)
	check(await SaveManager.load_game(test_path), "Load quality save")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	hud = farm.get_node("UI/ScreenUI/HUD")
	check(HouseClimate.capture_state() == saved_house, "Restore exact quality, heat, fuel and shelter without aging")
	check(player.global_position.is_equal_approx(saved_position), "Restore exact indoor position")
	check(hud.house_condition_label.text == "Tilstand: 42,5 %" and hud.insulation_label.text == "Isolasjon: 81,5 %", "Restored quality appears in HUD")
	GameTime.advance_minute()
	check(HouseClimate.house_condition < 42.5 and HouseClimate.insulation == 81.5 and HouseClimate.fuel_minutes == 186, "Wear and burning resume after load")

	# Malformed current saves cannot replace a working game.
	var running_state := HouseClimate.capture_state()
	DirAccess.remove_absolute(test_path + ".bak")
	for key in ["condition", "insulation"]:
		for bad_value in [-0.01, 100.01, "75", null, true]:
			var invalid := saved.duplicate(true)
			invalid["house"][key] = bad_value
			write_json(invalid)
			check(not await SaveManager.load_game(test_path) and get_tree().current_scene == farm and HouseClimate.capture_state() == running_state, "Reject invalid " + key + ": " + str(bad_value))
		var missing := saved.duplicate(true)
		missing["house"].erase(key)
		write_json(missing)
		check(not await SaveManager.load_game(test_path), "Reject missing version 15 " + key)
	var template := load(SaveManager.FARM_PATH).instantiate() as Node2D
	var non_finite := saved.duplicate(true)
	non_finite["house"]["condition"] = NAN
	check(not SaveManager.validate_state(non_finite, template), "Non-finite condition rejected")
	non_finite = saved.duplicate(true)
	non_finite["house"]["insulation"] = INF
	check(not SaveManager.validate_state(non_finite, template), "Non-finite insulation rejected")
	template.free()

	# Version 4 has actual stove state but no quality fields: preserve all old
	# progress and introduce a starting-quality house, even while burning.
	var legacy := saved.duplicate(true)
	legacy["version"] = 4
	legacy["house"].erase("condition")
	legacy["house"].erase("insulation")
	write_json(legacy)
	check(await SaveManager.load_game(test_path), "Version 4 burning house loads")
	farm = get_tree().current_scene as Node2D
	house = farm.get_node("House")
	player = farm.get_node("Player")
	check(HouseClimate.house_condition == HouseClimate.START_CONDITION and HouseClimate.insulation == HouseClimate.START_INSULATION, "Version 4 starts with new default quality")
	check(HouseClimate.fuel_minutes == 187 and HouseClimate.indoor_temperature == 15.5 and HouseClimate.player_inside, "Version 4 keeps heat, fuel and shelter")
	check(player.global_position.is_equal_approx(saved_position), "Version 4 player position preserved")
	check(SaveManager.save_game(test_path), "Version 4 upgrades")
	check(SaveManager._read_data(test_path)["version"] == SaveManager.SAVE_VERSION and SaveManager._read_data(test_path + ".bak")["version"] == 4, "Version 4 backup retained")
	DirAccess.remove_absolute(test_path + ".bak")
	legacy["house"].erase("fuel_minutes")
	write_json(legacy)
	check(not await SaveManager.load_game(test_path), "Version 4 still requires valid fuel")

	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)
	print("HOUSE INSULATION TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)


func write_json(data: Dictionary) -> void:
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
