extends Node

signal vitals_changed(health: float, satiety: float, body_temperature: float)
signal food_action(message: String, success: bool)
signal died(cause: String)

# Prototype game-balance values, expressed per in-game minute.
const MINUTES_PER_DAY := 1440.0
const MAX_HEALTH := 100.0
const MAX_SATIETY := 100.0
# Do not waste a whole item when less than one point is missing.
const MIN_EAT_DEFICIT := 1.0
const NORMAL_BODY_TEMPERATURE := 37.0
const MIN_BODY_TEMPERATURE := 29.0
const MAX_BODY_TEMPERATURE := 41.0
const SATIETY_LOSS_PER_DAY := 24.0
const STARVATION_DAMAGE_PER_DAY := 30.0
const COLD_DAMAGE_PER_DEGREE_PER_DAY := 12.0
const HEAT_DAMAGE_PER_DEGREE_PER_DAY := 12.0
const RECOVERY_PER_DAY := 6.0
const TEMPERATURE_CHANGE_PER_MINUTE := 0.0125
const COLD_DAMAGE_THRESHOLD := 35.5
const HEAT_DAMAGE_THRESHOLD := 38.5

var health: float = MAX_HEALTH
var satiety: float = MAX_SATIETY
var body_temperature: float = NORMAL_BODY_TEMPERATURE
var _death_notified: bool = false


func _ready() -> void:
	GameTime.minute_advanced.connect(_on_minute_advanced)


func _on_minute_advanced() -> void:
	simulate_minute(get_player_ambient_temperature())


func get_player_ambient_temperature() -> float:
	if HouseClimate.player_inside:
		return HouseClimate.indoor_temperature
	return get_outdoor_effective_temperature(Weather.current_temperature, Weather.current_weather)


# Wind and precipitation affect the player only when outside.
func get_outdoor_effective_temperature(temperature: float, weather: String) -> float:
	var exposure := 0.0
	match weather:
		"Regn":
			exposure = 3.0
		"Storm":
			exposure = 6.0
		"Snø":
			exposure = 2.0
		"Snøstorm":
			exposure = 7.0
	return temperature - exposure


func get_target_body_temperature(ambient_temperature: float) -> float:
	var target := NORMAL_BODY_TEMPERATURE
	if ambient_temperature < 8.0:
		target += (ambient_temperature - 8.0) * 0.20
	elif ambient_temperature > 25.0:
		target += (ambient_temperature - 25.0) * 0.16
	return clampf(target, MIN_BODY_TEMPERATURE, MAX_BODY_TEMPERATURE)


func simulate_minute(ambient_temperature: float) -> void:
	if health <= 0.0:
		_notify_death("Kritisk helse")
		return
	satiety = maxf(0.0, satiety - SATIETY_LOSS_PER_DAY / MINUTES_PER_DAY)
	body_temperature = move_toward(
		body_temperature,
		get_target_body_temperature(ambient_temperature),
		TEMPERATURE_CHANGE_PER_MINUTE
	)

	var damage_per_day := 0.0
	var causes := PackedStringArray()
	if satiety <= 0.0:
		damage_per_day += STARVATION_DAMAGE_PER_DAY
		causes.append("sult")
	if body_temperature < COLD_DAMAGE_THRESHOLD:
		damage_per_day += (COLD_DAMAGE_THRESHOLD - body_temperature) * COLD_DAMAGE_PER_DEGREE_PER_DAY
		causes.append("kulde")
	elif body_temperature > HEAT_DAMAGE_THRESHOLD:
		damage_per_day += (body_temperature - HEAT_DAMAGE_THRESHOLD) * HEAT_DAMAGE_PER_DEGREE_PER_DAY
		causes.append("overoppheting")

	if damage_per_day > 0.0:
		health = maxf(0.0, health - damage_per_day / MINUTES_PER_DAY)
	elif health > 0.0 and satiety >= 60.0 and body_temperature >= 36.0 and body_temperature <= 38.0:
		health = minf(MAX_HEALTH, health + RECOVERY_PER_DAY / MINUTES_PER_DAY)

	_emit_changed()
	if health <= 0.0:
		var reason := " og ".join(causes)
		_notify_death(reason.left(1).to_upper() + reason.substr(1))


func _notify_death(cause: String) -> void:
	if _death_notified:
		return
	_death_notified = true
	died.emit(cause)


# Consume one selected edible item. Planting remains a separate action.
func eat_selected_food() -> bool:
	if health <= 0.0:
		return _report_food_action("Spilleren er død.", false)
	var item: ItemData = Inventory.get_selected_item()
	if item == null or not item.is_edible():
		return _report_food_action("Velg en matvare først.", false)
	if MAX_SATIETY - satiety < MIN_EAT_DEFICIT:
		return _report_food_action("Du er allerede mett.", false)

	var previous_satiety := satiety
	# Check satiety before removing the item, then restore satiety only
	# after the inventory mutation succeeds.
	if not Inventory.remove_selected_item(1):
		return _report_food_action("Du har ingen mat i valgt plass.", false)
	add_satiety(item.satiety_restore)
	var gained := satiety - previous_satiety
	var amount := ("%.1f" % gained).trim_suffix(".0").replace(".", ",")
	return _report_food_action("Spiste " + item.display_name.to_lower() + ": +" + amount + " metthet.", true)


func _report_food_action(message: String, success: bool) -> bool:
	print(message)
	food_action.emit(message, success)
	return success


# Food consumption calls this only after a food item is removed.
func add_satiety(amount: float) -> void:
	if health <= 0.0 or amount <= 0.0 or not is_finite(amount):
		return
	satiety = minf(MAX_SATIETY, satiety + amount)
	_emit_changed()


func get_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if health <= 0.0:
		warnings.append("Død")
	elif health <= 25.0:
		warnings.append("Lav helse")
	if satiety <= 0.0:
		warnings.append("Utsultet")
	elif satiety <= 25.0:
		warnings.append("Sulten")
	if body_temperature < COLD_DAMAGE_THRESHOLD:
		warnings.append("Fryser kraftig")
	elif body_temperature < 36.5:
		warnings.append("Fryser")
	elif body_temperature > HEAT_DAMAGE_THRESHOLD:
		warnings.append("For varm")
	elif body_temperature > 37.8:
		warnings.append("Varm")
	return warnings


func default_state() -> Dictionary:
	return {
		"health": MAX_HEALTH,
		"satiety": MAX_SATIETY,
		"body_temperature": NORMAL_BODY_TEMPERATURE
	}


func capture_state() -> Dictionary:
	return {
		"health": health,
		"satiety": satiety,
		"body_temperature": body_temperature
	}


# SaveManager validates the data before applying it.
func restore_state(data: Dictionary) -> void:
	health = float(data["health"])
	satiety = float(data["satiety"])
	body_temperature = float(data["body_temperature"])
	_death_notified = false
	_emit_changed()
	if health <= 0.0:
		_notify_death("Kritisk helse")


func _emit_changed() -> void:
	vitals_changed.emit(health, satiety, body_temperature)
