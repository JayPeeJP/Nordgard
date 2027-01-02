extends Node

signal temperature_changed(temperature: float)
signal shelter_changed(inside: bool)
signal stove_changed(fuel_minutes: int)
signal stove_action(message: String, success: bool)
signal building_changed(condition: float, insulation: float, heat_loss_multiplier: float)
signal maintenance_requested(station: Node)
signal maintenance_action(message: String, success: bool)

# Prototype: weather-driven heat loss plus heat from finite firewood.
# All values are per in-game minute, independent of real-time speed.
const MIN_TEMPERATURE := -100.0
const MAX_TEMPERATURE := 100.0
const COOKING_MINUTES := 15
const COOKING_RECIPES := {"raw_fish": "cooked_fish", "raw_game": "cooked_game"}
const MINUTES_PER_WOOD := 240
const MAX_FUEL_MINUTES := 4 * MINUTES_PER_WOOD
const STOVE_HEAT_PER_MINUTE := 0.15
const STOVE_TAPER_START := 22.0
const STOVE_MAX_ROOM_TEMPERATURE := 30.0
const FUEL_ITEM_ID := "wood"
const MIN_QUALITY := 0.0
const MAX_QUALITY := 100.0
const START_CONDITION := 75.0
const START_INSULATION := 60.0
# Prototype building materials reuse the existing wood resource. Repair
# adds condition; an upgrade adds insulation, with proportional final costs.
const REPAIR_STEP := 15.0
const MIN_REPAIR_DEFICIT := 1.0
const REPAIR_WOOD_COST := 3
const INSULATION_STEP := 10.0
const INSULATION_WOOD_COST := 5
const MINUTES_PER_DAY := 1440.0
# At full quality, these factors multiply to 0.48. At the starting
# quality, they multiply to 1.0 (the previous prototype's heat exchange).
const BEST_INSULATION_FACTOR := 0.6
const WORST_INSULATION_FACTOR := 1.6
const BEST_CONDITION_FACTOR := 0.8
const WORST_CONDITION_FACTOR := 1.6
const WEATHER_EXPOSURE_BASE := 0.15
const WEATHER_EXPOSURE_DAMAGE := 0.50
const WEATHER_WEAR_PER_DAY := {
	"Klart": 0.05,
	"Overskyet": 0.05,
	"Regn": 0.35,
	"Snø": 0.20,
	"Storm": 1.0,
	"Snøstorm": 1.4,
}
const WEATHER_EXPOSURE := {
	"Klart": 0.0,
	"Overskyet": 0.0,
	"Regn": 0.15,
	"Snø": 0.10,
	"Storm": 0.70,
	"Snøstorm": 1.0,
}
@export_range(1.0, 10000.0, 1.0) var thermal_response_minutes: float = 360.0

var indoor_temperature: float = 10.0
var player_inside: bool = false
var fuel_minutes: int = 0
# Transient information for systems running after this minute's fuel burn.
var last_minute_was_burning: bool = false
var house_condition: float = START_CONDITION
var insulation: float = START_INSULATION


func _ready() -> void:
	indoor_temperature = clampf(Weather.current_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE)
	GameTime.minute_advanced.connect(_on_minute_advanced)
	Weather.weather_changed.connect(_on_weather_changed)


func _on_minute_advanced() -> void:
	last_minute_was_burning = is_burning()
	simulate_minute(Weather.current_temperature, Weather.current_weather)


# Refreshing weather (including on load) is not a simulation tick.
func _on_weather_changed(weather: String, _temperature: float) -> void:
	_emit_building_changed(weather)


# Heat exchange is bidirectional: good insulation slows both cooling
# and unwanted outdoor heat entering the room. Weather increases leakage
# especially in a damaged house, independent of whether the stove burns.
func get_heat_loss_multiplier(weather: String) -> float:
	var condition_fraction := clampf(house_condition / MAX_QUALITY, 0.0, 1.0)
	var insulation_fraction := clampf(insulation / MAX_QUALITY, 0.0, 1.0)
	var condition_factor := lerpf(WORST_CONDITION_FACTOR, BEST_CONDITION_FACTOR, condition_fraction)
	var insulation_factor := lerpf(WORST_INSULATION_FACTOR, BEST_INSULATION_FACTOR, insulation_fraction)
	var exposure := float(WEATHER_EXPOSURE.get(weather, 0.0))
	var weather_factor := 1.0 + exposure * (WEATHER_EXPOSURE_BASE + WEATHER_EXPOSURE_DAMAGE * (1.0 - condition_fraction))
	return condition_factor * insulation_factor * weather_factor


func get_wear_per_day(weather: String) -> float:
	return float(WEATHER_WEAR_PER_DAY.get(weather, WEATHER_WEAR_PER_DAY["Klart"]))


# Bounded quality setters. Player transactions below consume materials first.
func set_house_condition(value: float) -> void:
	if not is_finite(value):
		return
	house_condition = clampf(value, MIN_QUALITY, MAX_QUALITY)
	_emit_building_changed(Weather.current_weather)


func set_insulation(value: float) -> void:
	if not is_finite(value):
		return
	insulation = clampf(value, MIN_QUALITY, MAX_QUALITY)
	_emit_building_changed(Weather.current_weather)


# Prices are proportional to the actual gain near 100%, rounded up.
# At full quality there is no purchase and no wood is taken.
func get_repair_gain() -> float:
	var deficit := MAX_QUALITY - house_condition
	# Do not offer a wasteful paid repair for the next few minutes of wear.
	return minf(deficit, REPAIR_STEP) if deficit >= MIN_REPAIR_DEFICIT else 0.0


func get_insulation_gain() -> float:
	return clampf(MAX_QUALITY - insulation, 0.0, INSULATION_STEP)


func _material_cost(gain: float, full_gain: float, full_cost: int) -> int:
	if gain <= 0.0:
		return 0
	return maxi(1, ceili(snappedf(gain, 0.1) / full_gain * full_cost - 0.000000001))


func get_repair_cost() -> int:
	return _material_cost(get_repair_gain(), REPAIR_STEP, REPAIR_WOOD_COST)


func get_insulation_cost() -> int:
	return _material_cost(get_insulation_gain(), INSULATION_STEP, INSULATION_WOOD_COST)


# The exterior maintenance station is the only in-game caller. It checks
# proximity and shelter before calling these material transactions.
func repair_house() -> bool:
	var gain := get_repair_gain()
	var cost := get_repair_cost()
	if cost == 0:
		return _report_maintenance("Huset trenger ingen reparasjon.", false)
	if not Inventory.remove_item(FUEL_ITEM_ID, cost):
		return _report_maintenance("Du trenger " + str(cost) + " ved for å reparere.", false)
	set_house_condition(house_condition + gain)
	PlayerSkills.spend_work_energy(PlayerSkills.CRAFTING, cost * PlayerRest.REPAIR_COST_PER_WOOD)
	PlayerSkills.gain(PlayerSkills.CRAFTING, mini(cost, 6))
	return _report_maintenance("Huset er reparert.", true)


func upgrade_insulation() -> bool:
	var gain := get_insulation_gain()
	var cost := get_insulation_cost()
	if cost == 0:
		return _report_maintenance("Isolasjonen er på maks.", false)
	if not Inventory.remove_item(FUEL_ITEM_ID, cost):
		return _report_maintenance("Du trenger " + str(cost) + " ved for å isolere.", false)
	set_insulation(insulation + gain)
	PlayerSkills.spend_work_energy(PlayerSkills.CRAFTING, cost * PlayerRest.REPAIR_COST_PER_WOOD)
	PlayerSkills.gain(PlayerSkills.CRAFTING, mini(cost, 6))
	return _report_maintenance("Isolasjonen er forbedret.", true)


func _report_maintenance(message: String, success: bool) -> bool:
	print(message)
	maintenance_action.emit(message, success)
	return success


func _emit_building_changed(weather: String) -> void:
	building_changed.emit(house_condition, insulation, get_heat_loss_multiplier(weather))


# Prototype ventilation/draft model: once the room is warm, an increasing
# fraction of stove heat escapes rather than continually heating the room.
# This limits added heat, not ambient temperature; hot weather can still
# warm an unheated room above the stove limit.
func get_effective_stove_heat(passive_temperature: float) -> float:
	var remaining_room := maxf(STOVE_MAX_ROOM_TEMPERATURE - passive_temperature, 0.0)
	var fraction := clampf(remaining_room / (STOVE_MAX_ROOM_TEMPERATURE - STOVE_TAPER_START), 0.0, 1.0)
	return minf(STOVE_HEAT_PER_MINUTE * fraction, remaining_room)


func simulate_minute(outdoor_temperature: float, weather: String = "Klart") -> void:
	var target := clampf(outdoor_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE)
	var was_burning := is_burning()
	var exchange := minf(get_heat_loss_multiplier(weather) / maxf(thermal_response_minutes, 1.0), 1.0)
	var passive_temperature := lerpf(indoor_temperature, target, exchange)
	var heat := get_effective_stove_heat(passive_temperature) if was_burning else 0.0
	indoor_temperature = clampf(
		passive_temperature + heat,
		MIN_TEMPERATURE, MAX_TEMPERATURE
	)
	if was_burning:
		fuel_minutes -= 1
		stove_changed.emit(fuel_minutes)
	# Apply wear once per simulated minute using that minute's weather.
	# The detached/empty house still ages; insulation itself only changes
	# through future upgrades. Even at zero condition, shelter remains usable.
	house_condition = maxf(MIN_QUALITY, house_condition - get_wear_per_day(weather) / MINUTES_PER_DAY)
	temperature_changed.emit(indoor_temperature)
	_emit_building_changed(weather)


func is_burning() -> bool:
	return fuel_minutes > 0


# Called only by the nearby stove interaction. The selected stack must be wood.
func add_selected_wood() -> bool:
	if not player_inside:
		return false
	if fuel_minutes > MAX_FUEL_MINUTES - MINUTES_PER_WOOD:
		return _report_stove_action("Vedovnen er full.", false)
	if not Inventory.has_item(FUEL_ITEM_ID):
		return _report_stove_action("Du har ikke ved.", false)
	var item := Inventory.get_selected_item()
	if item == null or item.item_id != FUEL_ITEM_ID:
		return _report_stove_action("Velg ved i hotbaren.", false)
	if not Inventory.remove_selected_item(1):
		return _report_stove_action("Kunne ikke legge inn ved.", false)
	var already_burning := is_burning()
	fuel_minutes += MINUTES_PER_WOOD
	stove_changed.emit(fuel_minutes)
	return _report_stove_action("La inn 1 ved." if already_burning else "Tente vedovnen.", true)


# Called by the stove only after its indoor proximity checks.
func cook_selected_food() -> bool:
	if not player_inside or SurvivalFailure.dead or PlayerRest.is_resting():
		return false
	var slot := Inventory.get_selected_slot()
	if slot == null or not COOKING_RECIPES.has(slot.item.item_id):
		return false
	if fuel_minutes < COOKING_MINUTES:
		return _report_stove_action("Trenger minst %d minutter fyring for tilberedning." % COOKING_MINUTES, false)
	var output := ItemDatabase.get_item(COOKING_RECIPES[slot.item.item_id])
	var source := slot.peek_batches(1)
	# Cooking does not magically make old food fresh again.
	var freshness := maxi(1, floori(float(source[0]["freshness"]) * output.full_freshness() / slot.item.full_freshness()))
	var plan := Inventory.plan_exchange(slot.item.item_id, 1, output.item_id, 1, [{"amount": 1, "freshness": freshness}])
	if plan.is_empty():
		return _report_stove_action("Ikke plass til ferdig mat.", false)
	Inventory.apply_exchange(plan)
	for i in range(COOKING_MINUTES):
		if SurvivalFailure.dead:
			break
		GameTime.advance_minute()
	return _report_stove_action("Tilberedte 1 %s." % output.display_name.to_lower(), true)


func _report_stove_action(message: String, success: bool) -> bool:
	print(message)
	stove_action.emit(message, success)
	return success


func set_player_inside(inside: bool) -> void:
	if player_inside == inside:
		return
	player_inside = inside
	shelter_changed.emit(inside)


func default_state(outdoor_temperature: float) -> Dictionary:
	return {
		"indoor_temperature": clampf(outdoor_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE),
		"player_inside": false,
		"fuel_minutes": 0,
		"condition": START_CONDITION,
		"insulation": START_INSULATION
	}


func capture_state() -> Dictionary:
	return {
		"indoor_temperature": indoor_temperature,
		"player_inside": player_inside,
		"fuel_minutes": fuel_minutes,
		"condition": house_condition,
		"insulation": insulation
	}


# A save refresh is not a simulation tick.
func restore_state(data: Dictionary) -> void:
	indoor_temperature = float(data["indoor_temperature"])
	player_inside = bool(data["player_inside"])
	# Schema 3 did not have a stove. An old house is unlit, not refueled.
	fuel_minutes = int(data.get("fuel_minutes", 0))
	last_minute_was_burning = false
	# Older house saves initialize the new quality fields to the same starting house.
	house_condition = float(data.get("condition", START_CONDITION))
	insulation = float(data.get("insulation", START_INSULATION))
	temperature_changed.emit(indoor_temperature)
	shelter_changed.emit(player_inside)
	stove_changed.emit(fuel_minutes)
	_emit_building_changed(Weather.current_weather)
