extends Node

signal temperature_changed(temperature: float)
signal shelter_changed(inside: bool)
signal stove_changed(fuel_minutes: int)
signal stove_action(message: String, success: bool)

# Prototype: weather-driven heat loss plus heat from finite firewood.
# All values are per in-game minute, independent of real-time speed.
const MIN_TEMPERATURE := -100.0
const MAX_TEMPERATURE := 100.0
const MINUTES_PER_WOOD := 240
const MAX_FUEL_MINUTES := 4 * MINUTES_PER_WOOD
const STOVE_HEAT_PER_MINUTE := 0.15
const FUEL_ITEM_ID := "wood"
@export_range(1.0, 10000.0, 1.0) var thermal_response_minutes: float = 360.0

var indoor_temperature: float = 10.0
var player_inside: bool = false
var fuel_minutes: int = 0


func _ready() -> void:
	indoor_temperature = clampf(Weather.current_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE)
	GameTime.minute_advanced.connect(_on_minute_advanced)


func _on_minute_advanced() -> void:
	simulate_minute(Weather.current_temperature)


func simulate_minute(outdoor_temperature: float) -> void:
	var target := clampf(outdoor_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE)
	var was_burning := is_burning()
	var heat := STOVE_HEAT_PER_MINUTE if was_burning else 0.0
	indoor_temperature = clampf(
		indoor_temperature + (target - indoor_temperature) / maxf(thermal_response_minutes, 1.0) + heat,
		MIN_TEMPERATURE, MAX_TEMPERATURE
	)
	if was_burning:
		fuel_minutes -= 1
		stove_changed.emit(fuel_minutes)
	temperature_changed.emit(indoor_temperature)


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
		"fuel_minutes": 0
	}


func capture_state() -> Dictionary:
	return {
		"indoor_temperature": indoor_temperature,
		"player_inside": player_inside,
		"fuel_minutes": fuel_minutes
	}


# A save refresh is not a simulation tick.
func restore_state(data: Dictionary) -> void:
	indoor_temperature = float(data["indoor_temperature"])
	player_inside = bool(data["player_inside"])
	# Schema 3 did not have a stove. An old house is unlit, not refueled.
	fuel_minutes = int(data.get("fuel_minutes", 0))
	temperature_changed.emit(indoor_temperature)
	shelter_changed.emit(player_inside)
	stove_changed.emit(fuel_minutes)
