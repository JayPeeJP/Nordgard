extends Node

signal temperature_changed(temperature: float)
signal shelter_changed(inside: bool)

# An unheated cabin gradually approaches the outdoor air temperature.
# There is no free heat source; wind and precipitation are blocked.
const MIN_TEMPERATURE := -100.0
const MAX_TEMPERATURE := 100.0
@export_range(1.0, 10000.0, 1.0) var thermal_response_minutes: float = 360.0

var indoor_temperature: float = 10.0
var player_inside: bool = false


func _ready() -> void:
	indoor_temperature = clampf(Weather.current_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE)
	GameTime.minute_advanced.connect(_on_minute_advanced)


func _on_minute_advanced() -> void:
	simulate_minute(Weather.current_temperature)


func simulate_minute(outdoor_temperature: float) -> void:
	var target := clampf(outdoor_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE)
	indoor_temperature = clampf(
		indoor_temperature + (target - indoor_temperature) / maxf(thermal_response_minutes, 1.0),
		MIN_TEMPERATURE, MAX_TEMPERATURE
	)
	temperature_changed.emit(indoor_temperature)


func set_player_inside(inside: bool) -> void:
	if player_inside == inside:
		return
	player_inside = inside
	shelter_changed.emit(inside)


func default_state(outdoor_temperature: float) -> Dictionary:
	return {
		"indoor_temperature": clampf(outdoor_temperature, MIN_TEMPERATURE, MAX_TEMPERATURE),
		"player_inside": false
	}


func capture_state() -> Dictionary:
	return {
		"indoor_temperature": indoor_temperature,
		"player_inside": player_inside
	}


# A save refresh is not a simulation tick.
func restore_state(data: Dictionary) -> void:
	indoor_temperature = float(data["indoor_temperature"])
	player_inside = bool(data["player_inside"])
	temperature_changed.emit(indoor_temperature)
	shelter_changed.emit(player_inside)
