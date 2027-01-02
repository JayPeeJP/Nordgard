class_name Woodlot
extends StaticBody2D

# Represents access to the surrounding woodland, not a tree regrowing
# overnight. A finite daily amount of wood can be collected with the axe.
const DAILY_LIMIT := 8
const STORM_LIMIT := 4
const WINTER_LIMIT := 4
const WINTER_STORM_LIMIT := 2
const WOOD_PER_ACTION := 2
const REACH := 62.0

var last_work_day := 0
var collected_today := 0

@onready var status: Label = $Status


func _ready() -> void:
	GameTime.day_changed.connect(_on_day_changed)
	Weather.weather_changed.connect(_on_weather_changed)
	_refresh()


func get_daily_limit() -> int:
	var storm := Weather.current_weather in ["Storm", "Snøstorm"]
	if GameTime.get_season() == "Vinter":
		return WINTER_STORM_LIMIT if storm else WINTER_LIMIT
	return STORM_LIMIT if storm else DAILY_LIMIT


func get_remaining() -> int:
	var used := collected_today if last_work_day == GameTime.total_day else 0
	return maxi(get_daily_limit() - used, 0)


func interact() -> void:
	if SurvivalFailure.dead or PlayerRest.is_resting() or HouseClimate.player_inside:
		return
	var player := get_parent().get_node_or_null("Player") as CharacterBody2D
	if player == null or player.global_position.distance_to(global_position) > REACH:
		return
	if ToolManager.get_selected_tool() != ToolManager.Tool.AXE:
		_feedback("Velg øks for å sanke ved.")
		return
	var amount := mini(WOOD_PER_ACTION + PlayerSkills.yield_bonus(PlayerSkills.FORESTRY), get_remaining())
	if amount <= 0:
		_feedback("Ingen mer ved i dag. Kom tilbake i morgen.")
		return
	var moved := amount - Inventory.add_item("wood", amount)
	if moved <= 0:
		_feedback("Ingen plass til ved.")
		return
	if last_work_day != GameTime.total_day:
		last_work_day = GameTime.total_day
		collected_today = 0
	collected_today += moved
	PlayerSkills.spend_work_energy(PlayerSkills.FORESTRY, PlayerRest.TREE_HIT_COST)
	PlayerSkills.gain(PlayerSkills.FORESTRY, moved * 2)
	_feedback("Sanket %d ved · %d igjen i dag" % [moved, get_remaining()])


func _feedback(message: String) -> void:
	print(message)
	status.text = message


func _refresh() -> void:
	status.text = "Vedskog · %d/%d ved i dag\nE med øks" % [get_remaining(), get_daily_limit()]


func _on_day_changed(_day: int) -> void:
	_refresh()


func _on_weather_changed(_weather: String, _temperature: float) -> void:
	_refresh()


func capture_state() -> Dictionary:
	# Old quotas expire naturally; persist only the current day's work.
	return {"day": last_work_day, "collected": collected_today} if last_work_day == GameTime.total_day else {"day": 0, "collected": 0}


func restore_state(data: Dictionary) -> void:
	last_work_day = int(data.get("day", 0))
	collected_today = int(data.get("collected", 0))
	_refresh()
