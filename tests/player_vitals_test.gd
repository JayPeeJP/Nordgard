extends Node

var checks := 0
var failures := 0


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func reset_vitals() -> void:
	PlayerVitals.restore_state(PlayerVitals.default_state())


func simulate(minutes: int, ambient: float) -> void:
	for i in range(minutes):
		PlayerVitals.simulate_minute(ambient)


func run_tests() -> void:
	check(PlayerVitals.health == 100.0 and PlayerVitals.satiety == 100.0 and PlayerVitals.body_temperature == 37.0, "Default vitals")
	check(is_equal_approx(GameTime.get_minute_interval(), 0.25), "Normal clock selected at startup")
	simulate(1440, 15.0)
	check(is_equal_approx(PlayerVitals.satiety, 76.0), "One day reduces satiety by 24 points")
	check(is_equal_approx(PlayerVitals.health, 100.0), "No damage in comfortable weather when fed")
	check(is_equal_approx(PlayerVitals.body_temperature, 37.0), "Comfortable temperature remains stable")
	reset_vitals()
	simulate(1440 * 4, 15.0)
	check(is_equal_approx(PlayerVitals.satiety, 4.0), "Hunger accumulates with game time")
	check(PlayerVitals.get_warnings().has("Sulten"), "Low satiety warns player")
	simulate(1440, 15.0)
	check(PlayerVitals.satiety == 0.0 and PlayerVitals.health < 100.0, "Empty satiety damages health")
	check(PlayerVitals.get_warnings().has("Utsultet"), "Empty satiety warning")
	simulate(1440 * 10, 15.0)
	check(PlayerVitals.health == 0.0 and PlayerVitals.satiety == 0.0, "Health and satiety clamp at zero")
	check(PlayerVitals.get_warnings().has("Kritisk helse (test)"), "Zero health has clear prototype warning")
	reset_vitals()

	check(PlayerVitals.get_outdoor_effective_temperature(10.0, "Klart") == 10.0, "Clear weather has no penalty")
	check(PlayerVitals.get_outdoor_effective_temperature(10.0, "Regn") == 7.0, "Rain reduces effective temperature")
	check(PlayerVitals.get_outdoor_effective_temperature(-5.0, "Snøstorm") == -12.0, "Blizzard has stronger exposure")
	check(PlayerVitals.get_target_body_temperature(-100.0) == PlayerVitals.MIN_BODY_TEMPERATURE, "Cold target clamps")
	check(PlayerVitals.get_target_body_temperature(100.0) == PlayerVitals.MAX_BODY_TEMPERATURE, "Heat target clamps")
	simulate(1, -15.0)
	check(PlayerVitals.body_temperature < 37.0 and PlayerVitals.body_temperature > 36.9, "Cooling is gradual rather than instant")
	check(PlayerVitals.health == 100.0, "Cold does not instantly damage healthy player")
	simulate(360, -15.0)
	check(PlayerVitals.body_temperature < PlayerVitals.COLD_DAMAGE_THRESHOLD and PlayerVitals.health < 100.0, "Prolonged cold damages health")
	check(PlayerVitals.get_warnings().has("Fryser kraftig"), "Cold damage warning")
	var cold_health := PlayerVitals.health
	var cold_temperature := PlayerVitals.body_temperature
	simulate(60, 20.0)
	check(PlayerVitals.body_temperature > cold_temperature, "Warm ambient temperature gradually reheats player")
	simulate(1440, 20.0)
	check(is_equal_approx(PlayerVitals.body_temperature, 37.0), "Body temperature returns to normal")
	check(PlayerVitals.health > cold_health - 10.0, "No continued cold damage when warmed")
	reset_vitals()
	simulate(480, 40.0)
	check(PlayerVitals.body_temperature > PlayerVitals.HEAT_DAMAGE_THRESHOLD and PlayerVitals.health < 100.0, "Prolonged heat damages health")
	check(PlayerVitals.get_warnings().has("For varm"), "Heat damage warning")

	PlayerVitals.restore_state({"health": 50.0, "satiety": 95.0, "body_temperature": 37.0})
	simulate(60, 15.0)
	check(PlayerVitals.health > 50.0, "Fed comfortable player slowly recovers health")
	PlayerVitals.add_satiety(20.0)
	check(PlayerVitals.satiety == 100.0, "Future food API clamps satiety at 100")
	PlayerVitals.add_satiety(-20.0)
	check(PlayerVitals.satiety == 100.0, "Invalid food amount ignored")

	# The actual minute signal is distinct from display refresh and save-load.
	reset_vitals()
	Weather.current_temperature = 20.0
	Weather.current_weather = "Klart"
	var old_minute := GameTime.minute
	GameTime.advance_minute()
	check(GameTime.minute == old_minute + 1, "Game clock advanced")
	check(is_equal_approx(PlayerVitals.satiety, 100.0 - PlayerVitals.SATIETY_LOSS_PER_DAY / 1440.0), "One actual minute updates vitals exactly once")
	var before := PlayerVitals.capture_state()
	GameTime.time_changed.emit(GameTime.day, GameTime.hour, GameTime.minute)
	Weather.weather_changed.emit(Weather.current_weather, Weather.current_temperature)
	check(before == PlayerVitals.capture_state(), "HUD refresh does not simulate a minute")
	# A day rollover still advances exactly one minute, with the new weather.
	GameTime.hour = 23
	GameTime.minute = 59
	var satiety_before := PlayerVitals.satiety
	GameTime.advance_minute()
	check(GameTime.hour == 0 and GameTime.minute == 0, "Midnight rollover")
	check(is_equal_approx(PlayerVitals.satiety, satiety_before - PlayerVitals.SATIETY_LOSS_PER_DAY / 1440.0), "Midnight does not double-drain satiety")

	# Check HUD and genuine keyboard mapping in the farm scene.
	var farm := load(SaveManager.FARM_PATH).instantiate() as Node2D
	add_child(farm)
	await get_tree().process_frame
	var hud = farm.get_node("UI/ScreenUI/HUD")
	PlayerVitals.restore_state({"health": 20.0, "satiety": 10.0, "body_temperature": 34.0})
	check(hud.health_bar.value == 20.0 and hud.satiety_bar.value == 10.0, "HUD bars follow vitals")
	check(hud.body_temperature_label.text == "Kropp: 34,0 °C", "HUD shows body temperature")
	check(hud.warnings_label.visible and "Fryser kraftig" in hud.warnings_label.text, "HUD displays warnings")
	var survival_panel := hud.get_node("SurvivalPanel") as Control
	var inventory_panel := hud.get_node("InventoryPanel") as Control
	check(survival_panel.get_global_rect().end.x < inventory_panel.get_global_rect().position.x, "HUD panels do not overlap")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_T
	event.pressed = true
	check(event.is_action_pressed("toggle_test_time"), "T mapped to test time")
	Input.parse_input_event(event)
	await get_tree().process_frame
	check(GameTime.test_time_enabled and is_equal_approx(GameTime.get_minute_interval(), 0.001), "T enables original rapid clock")
	check("Testtid aktiv" in hud.time_mode_label.text, "HUD indicates active test time")
	event = InputEventKey.new()
	event.physical_keycode = KEY_T
	event.pressed = false
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.physical_keycode = KEY_T
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	check(not GameTime.test_time_enabled and is_equal_approx(GameTime.get_minute_interval(), 0.25), "T returns to normal clock")
	reset_vitals()
	check(not hud.warnings_label.visible, "HUD clears warnings when safe")

	print("VITALS TESTS: ", checks - failures, "/", checks, " passed")
	get_tree().quit(1 if failures > 0 else 0)
