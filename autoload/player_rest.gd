extends Node

signal rest_changed
signal rest_requested(station: Node)
signal rest_action(message: String, success: bool)

enum Mode { AWAKE, RESTING, SLEEPING }

const MAX_ENERGY := 100.0
const LOW_ENERGY := 25.0
const MIN_SPEED_MULTIPLIER := 0.55
const AWAKE_LOSS_PER_HOUR := 5.0
const REST_GAIN_PER_HOUR := 8.0
const SLEEP_GAIN_PER_HOUR := 12.5
const REST_MINUTES := 60
const SLEEP_MINUTES := 480
const MAX_SLEEP_MINUTES := 720
const TREE_HIT_COST := 1.5
const TILL_COST := 2.0
const WATER_COST := 0.5
const DRAIN_COST := 1.0
const PLANT_COST := 0.5
const HARVEST_COST := 1.0
const CLEAR_COST := 0.5
const REPAIR_COST_PER_WOOD := 0.6

var energy: float = MAX_ENERGY
var mode: Mode = Mode.AWAKE
var remaining_minutes: int = 0
var duration_minutes: int = 0


func _ready() -> void:
	# Run after the house, food and vitals simulations, so sleep uses the
	# actual temperature and satiety for the minute that just elapsed.
	GameTime.minute_advanced.connect(_on_minute)


func is_resting() -> bool:
	return mode != Mode.AWAKE


func get_speed_multiplier() -> float:
	return lerpf(MIN_SPEED_MULTIPLIER, 1.0, clampf(energy / LOW_ENERGY, 0.0, 1.0))


func spend_energy(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0 or is_resting():
		return
	energy = maxf(0.0, energy - amount)
	rest_changed.emit()


func get_minutes_until_morning() -> int:
	var now := GameTime.hour * 60 + GameTime.minute
	if now < 6 * 60:
		return 6 * 60 - now
	if now >= 18 * 60:
		return 24 * 60 - now + 6 * 60
	return 0


func get_recovery_multiplier() -> float:
	var factor := 1.0
	if HouseClimate.indoor_temperature < 8.0 or HouseClimate.indoor_temperature > 25.0 or PlayerVitals.body_temperature < PlayerVitals.COLD_DAMAGE_THRESHOLD or PlayerVitals.body_temperature > PlayerVitals.HEAT_DAMAGE_THRESHOLD:
		factor *= 0.5
	if PlayerVitals.satiety < 25.0:
		factor *= 0.5
	return factor


# These are game-state thresholds, not medical values or guidance.
func get_danger_reason() -> String:
	if PlayerVitals.health <= 0.0:
		return "Kritisk helse."
	if PlayerVitals.satiety <= 0.0:
		return "Du er utsultet."
	if PlayerVitals.body_temperature <= 33.0 or PlayerVitals.body_temperature >= 40.0:
		return "Farlig kroppstemperatur."
	return ""


func can_start() -> bool:
	if is_resting() or not get_danger_reason().is_empty():
		return false
	var farm := get_tree().current_scene
	if farm == null:
		return false
	var bed = farm.get_node_or_null("House/Interior/Bed")
	return bed != null and bed.can_use()


func start(new_mode: Mode, minutes: int) -> bool:
	if not can_start():
		return false
	if new_mode == Mode.RESTING:
		if minutes != REST_MINUTES:
			return false
	elif new_mode == Mode.SLEEPING:
		if minutes != SLEEP_MINUTES and (minutes <= 0 or minutes != get_minutes_until_morning()):
			return false
	else:
		return false
	mode = new_mode
	remaining_minutes = minutes
	duration_minutes = minutes
	GameTime.set_rest_time(true)
	rest_changed.emit()
	return true


func cancel() -> void:
	if is_resting():
		_finish("Du avbrøt hvilen.", false)


func _on_minute() -> void:
	if SurvivalFailure.dead:
		return
	if not is_resting():
		energy = maxf(0.0, energy - AWAKE_LOSS_PER_HOUR / 60.0)
		rest_changed.emit()
		return
	# If a minute's normal survival simulation makes the situation critical,
	# wake immediately and do not recover energy from that dangerous minute.
	var danger := get_danger_reason()
	if not HouseClimate.player_inside or not danger.is_empty():
		_finish("Hvilen avbrutt: " + ("Du er ikke i huset." if danger.is_empty() else danger), false)
		return
	var gain := REST_GAIN_PER_HOUR if mode == Mode.RESTING else SLEEP_GAIN_PER_HOUR
	energy = minf(MAX_ENERGY, energy + gain * get_recovery_multiplier() / 60.0)
	remaining_minutes -= 1
	if remaining_minutes <= 0:
		_finish("Du er ferdig med å hvile." if mode == Mode.RESTING else "Du våknet.", true)
	else:
		rest_changed.emit()


func _finish(message: String, success: bool) -> void:
	mode = Mode.AWAKE
	remaining_minutes = 0
	duration_minutes = 0
	GameTime.set_rest_time(false)
	rest_changed.emit()
	print(message)
	rest_action.emit(message, success)


func default_state() -> Dictionary:
	return {"energy": MAX_ENERGY, "mode": int(Mode.AWAKE), "remaining_minutes": 0, "duration_minutes": 0}


func capture_state() -> Dictionary:
	return {"energy": energy, "mode": int(mode), "remaining_minutes": remaining_minutes, "duration_minutes": duration_minutes}


func restore_state(data: Dictionary) -> void:
	energy = float(data["energy"])
	mode = int(data["mode"]) as Mode
	remaining_minutes = int(data["remaining_minutes"])
	duration_minutes = int(data["duration_minutes"])
	GameTime.set_rest_time(is_resting())
	rest_changed.emit()
