extends Node

signal changed
signal experience_gained(skill: String, amount: int, old_level: int, new_level: int)

# Cumulative XP thresholds, level 1 through 10. Level is derived from XP
# and is never separately stored or allowed to disagree with it.
const THRESHOLDS := [0, 40, 100, 180, 280, 400, 550, 730, 940, 1180]
const MAX_LEVEL := 10
const MAX_XP := 1180
const BONUS_LEVEL := 6
const FARMING := "farming"
const FORESTRY := "forestry"
const FORAGING := "foraging"
const FISHING := "fishing"
const HUNTING := "hunting"
const HUSBANDRY := "husbandry"
const CRAFTING := "crafting"
const SKILLS := {
	FARMING: {"name": "Gårdsdrift", "source": "Så og høst avlinger", "bonus": "En ekstra vare fra frisk, moden avling"},
	FORESTRY: {"name": "Skogsarbeid", "source": "Fell trær og sank ved", "bonus": "En ekstra ved per sanking, samme dagskvote"},
	FORAGING: {"name": "Sanking", "source": "Plukk bær og sank høy", "bonus": "En ekstra vare per vellykket tur"},
	FISHING: {"name": "Fiske", "source": "Fang fisk", "bonus": "En ekstra fisk per vellykket tur"},
	HUNTING: {"name": "Jakt", "source": "Skaff viltkjøtt", "bonus": "En ekstra vare per vellykket tur"},
	HUSBANDRY: {"name": "Dyrehold", "source": "Stell dyr og hent produkter", "bonus": ""},
	CRAFTING: {"name": "Håndverk", "source": "Bygg, lag og reparer", "bonus": ""}
}
const TIMED_SKILLS := [FORAGING, FISHING, HUNTING]

var xp: Dictionary = {}


func _ready() -> void:
	reset_to_start()


func reset_to_start() -> void:
	xp.clear()
	for id in SKILLS:
		xp[id] = 0
	changed.emit()


func experience(id: String) -> int:
	return int(xp.get(id, 0))


func level(id: String) -> int:
	var value := experience(id)
	for i in range(THRESHOLDS.size() - 1, -1, -1):
		if value >= THRESHOLDS[i]:
			return i + 1
	return 1


func level_progress(id: String) -> int:
	return experience(id) - int(THRESHOLDS[level(id) - 1])


func level_target(id: String) -> int:
	var current := level(id)
	return 0 if current >= MAX_LEVEL else int(THRESHOLDS[current]) - int(THRESHOLDS[current - 1])


func gain(id: String, amount: int) -> int:
	if PlayerRest.is_resting():
		return 0
	return _grant(id, amount)


func credit_animal_care(well_cared_for: int) -> void:
	_grant(HUSBANDRY, well_cared_for * 2)


func _grant(id: String, amount: int) -> int:
	if not SKILLS.has(id) or amount <= 0 or SurvivalFailure.dead:
		return 0
	var previous := experience(id)
	var old_level := level(id)
	xp[id] = mini(MAX_XP, previous + mini(amount, MAX_XP))
	var received := experience(id) - previous
	if received <= 0:
		return 0
	var new_level := level(id)
	changed.emit()
	experience_gained.emit(id, received, old_level, new_level)
	if new_level > old_level:
		print("%s: nivå %d." % [SKILLS[id]["name"], new_level])
	return received


func energy_saving(id: String) -> int:
	return (level(id) - 1) * 2


func time_saving(id: String) -> int:
	return (level(id) - 1) * 3 if id in TIMED_SKILLS else 0


func energy_cost(id: String, base: float) -> float:
	return base * (1.0 - energy_saving(id) / 100.0)


func work_minutes(id: String, base: int) -> int:
	return maxi(1, ceili(base * (1.0 - time_saving(id) / 100.0) - 0.00001))


func yield_bonus(id: String) -> int:
	return 1 if level(id) >= BONUS_LEVEL and not SKILLS.get(id, {}).get("bonus", "").is_empty() else 0


func spend_work_energy(id: String, base: float) -> void:
	PlayerRest.spend_energy(energy_cost(id, base))


func capture_state() -> Dictionary:
	return xp.duplicate()


func restore_state(data: Dictionary) -> void:
	if data.is_empty():
		reset_to_start()
		return
	for id in SKILLS:
		xp[id] = int(data[id])
	changed.emit()
