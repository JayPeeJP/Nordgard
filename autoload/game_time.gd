extends Node

signal time_changed(day: int, hour: int, minute: int)
signal day_changed(day: int)
signal season_changed(season: String)
signal year_changed(year: int)
signal minute_advanced
signal test_time_changed(enabled: bool)

@export_range(0.001, 60.0, 0.001) var real_seconds_per_game_minute: float = 0.25
@export_range(1, 365) var days_per_season: int = 28

var day: int = 1
var hour: int = 8
var minute: int = 0
var year: int = 1
var total_day: int = 1

var seasons: Array[String] = [
	"Vår",
	"Sommer",
	"Høst",
	"Vinter"
]

const TEST_TIME_INTERVAL := 0.001
const REST_TIME_INTERVAL := 0.008
var test_time_enabled := false
var rest_time_enabled := false
var death_time_enabled := false
var _initial_days_per_season := 28
var _timer: float = 0.0


func _ready() -> void:
	_initial_days_per_season = days_per_season


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_test_time"):
		get_viewport().set_input_as_handled()
		if not rest_time_enabled and not death_time_enabled:
			set_test_time(not test_time_enabled)


func set_test_time(enabled: bool) -> void:
	if enabled == test_time_enabled or (enabled and death_time_enabled):
		return
	test_time_enabled = enabled
	_timer = 0.0
	test_time_changed.emit(enabled)


func set_rest_time(enabled: bool) -> void:
	if rest_time_enabled != enabled:
		rest_time_enabled = enabled
		_timer = 0.0


func set_death_time(enabled: bool) -> void:
	death_time_enabled = enabled
	_timer = 0.0


func reset_calendar() -> void:
	day = 1
	hour = 8
	minute = 0
	year = 1
	total_day = 1
	days_per_season = _initial_days_per_season
	set_test_time(false)
	set_rest_time(false)
	_timer = 0.0


func get_minute_interval() -> float:
	if rest_time_enabled:
		return REST_TIME_INTERVAL
	return TEST_TIME_INTERVAL if test_time_enabled else maxf(real_seconds_per_game_minute, 0.001)


func _process(delta: float) -> void:
	if death_time_enabled:
		return
	_timer += delta

	var interval := get_minute_interval()
	while not death_time_enabled and _timer >= interval:
		_timer -= interval
		advance_minute()


func advance_minute() -> void:
	if death_time_enabled:
		return
	minute += 1

	if minute >= 60:
		minute = 0
		hour += 1

	if hour >= 24:
		hour = 0
		advance_day()

	minute_advanced.emit()
	time_changed.emit(day, hour, minute)


func advance_day() -> void:
	if death_time_enabled:
		return
	var previous_season := get_season()

	day += 1
	total_day += 1

	var days_per_year := days_per_season * seasons.size()

	if day > days_per_year:
		day = 1
		year += 1
		year_changed.emit(year)

	var current_season := get_season()

	if current_season != previous_season:
		season_changed.emit(current_season)

	day_changed.emit(day)


func get_season_index() -> int:
	return int(float(day - 1) / float(days_per_season))


func get_season() -> String:
	return seasons[get_season_index()]


func get_day_of_season() -> int:
	return ((day - 1) % days_per_season) + 1


func get_time_string() -> String:
	return "%02d:%02d" % [hour, minute]
