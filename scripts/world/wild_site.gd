class_name WildSite
extends StaticBody2D

# Daily effort, not a renewable counter per visit. The quota is saved.
const SITES := {
	"berries": {"name": "Bærlyng", "item": "wild_berries", "tool": "", "max_attempts": 2, "energy": 2.0, "minutes": 20},
	"fish": {"name": "Fiskeplassen", "item": "raw_fish", "tool": "fishing_rod", "max_attempts": 3, "energy": 3.0, "minutes": 35},
	"hunt": {"name": "Jaktområdet", "item": "raw_game", "tool": "hunting_gear", "max_attempts": 2, "energy": 6.0, "minutes": 60},
	"hay": {"name": "Slåttemarka", "item": "hay", "tool": "", "max_attempts": 2, "energy": 3.0, "minutes": 30}
}
const REACH := 62.0
@export var site_id := "berries"
var last_day := 0
var used_today := 0
@onready var status: Label = $Status


func _ready() -> void:
	GameTime.day_changed.connect(func(_day: int) -> void: refresh())
	Weather.weather_changed.connect(func(_weather: String, _temperature: float) -> void: refresh())
	refresh()


func daily_limit() -> int:
	if Weather.current_weather in ["Storm", "Snøstorm"]:
		return 0
	var season := GameTime.get_season()
	match site_id:
		"berries":
			return 2 if season in ["Sommer", "Høst"] and Weather.current_temperature > 0.0 else 0
		"fish":
			return 0 if season == "Vinter" or Weather.current_temperature <= 0.0 else (2 if Weather.current_weather == "Regn" else 3)
		"hunt":
			return 1 if season == "Vinter" or Weather.current_weather == "Snø" else 2
		"hay":
			return 2 if season in ["Sommer", "Høst"] and Weather.current_temperature >= 5.0 and Weather.current_weather in ["Klart", "Overskyet"] else 0
	return 0


func remaining() -> int:
	return maxi(daily_limit() - (used_today if last_day == GameTime.total_day else 0), 0)


func amount_per_attempt() -> int:
	match site_id:
		"berries": return 3 if GameTime.get_season() == "Sommer" else 2
		"fish": return 1 if Weather.current_weather == "Regn" else 2
		"hunt": return 2 if GameTime.get_season() == "Høst" else 1
		"hay": return 8 if GameTime.get_season() == "Sommer" else 6
	return 0


func unavailable_reason() -> String:
	if Weather.current_weather in ["Storm", "Snøstorm"]:
		return "Stengt i uværet."
	if site_id == "berries":
		return "Ingen modne bær nå."
	if site_id == "fish":
		return "For kaldt til å fiske fra land."
	if site_id == "hay":
		return "Høy krever tørt vær om sommeren eller høsten."
	return "Ingen fangstmulighet nå."


func can_use() -> bool:
	var world := get_tree().current_scene as FarmWorld
	return world != null and world.location == FarmWorld.WILDERNESS and not HouseClimate.player_inside and not SurvivalFailure.dead and not PlayerRest.is_resting() and world.player.global_position.distance_to(global_position) <= REACH


func skill_id() -> String:
	match site_id:
		"fish": return PlayerSkills.FISHING
		"hunt": return PlayerSkills.HUNTING
	return PlayerSkills.FORAGING


func interact() -> void:
	if not can_use():
		return
	var recipe: Dictionary = SITES[site_id]
	if daily_limit() == 0:
		feedback(unavailable_reason())
		return
	if remaining() <= 0:
		feedback("Dagens kvote er brukt opp.")
		return
	var selected := Inventory.get_selected_item()
	if recipe["tool"] != "" and (selected == null or selected.item_id != recipe["tool"]):
		feedback("Velg %s i hurtiglinjen." % ItemDatabase.get_item(recipe["tool"]).display_name.to_lower())
		return
	var skill := skill_id()
	if PlayerRest.energy < PlayerSkills.energy_cost(skill, float(recipe["energy"])):
		feedback("Du er for sliten.")
		return
	var count := amount_per_attempt() + PlayerSkills.yield_bonus(skill)
	var minutes := PlayerSkills.work_minutes(skill, int(recipe["minutes"]))
	if Inventory.get_available_capacity(recipe["item"]) < count:
		feedback("Ikke nok plass. Gjør plass i hurtiglinjen.")
		return
	if last_day != GameTime.total_day:
		last_day = GameTime.total_day
		used_today = 0
	used_today += 1
	Inventory.add_item(recipe["item"], count)
	PlayerSkills.spend_work_energy(skill, recipe["energy"])
	PlayerSkills.gain(skill, 10 if site_id == "hunt" else (6 if site_id == "fish" else 4))
	for i in range(minutes):
		if SurvivalFailure.dead:
			break
		GameTime.advance_minute()
	feedback("Fikk %d %s." % [count, ItemDatabase.get_item(recipe["item"]).display_name.to_lower()])


func refresh() -> void:
	var recipe: Dictionary = SITES[site_id]
	var tool: String = "E: Sank" if recipe["tool"] == "" else "E med " + ItemDatabase.get_item(recipe["tool"]).display_name.to_lower()
	status.text = "%s · %d/%d i dag\n%s" % [recipe["name"], remaining(), daily_limit(), tool if daily_limit() > 0 else unavailable_reason()]


func feedback(message: String) -> void:
	refresh()
	status.text += "\n" + message
	print(SITES[site_id]["name"], ": ", message)


func capture_state() -> Dictionary:
	return {"day": last_day, "used": used_today} if last_day == GameTime.total_day else {"day": 0, "used": 0}


func restore_state(data: Dictionary) -> void:
	last_day = int(data.get("day", 0))
	used_today = int(data.get("used", 0))
	refresh()
