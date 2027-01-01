extends Node

signal equipment_changed

const CELLAR := "cellar"
const RACK := "drying_rack"
const OFFERS := {
	CELLAR: {"name": "Jordkjeller", "cost": 24, "description": "Lagre mat kjølig (120 varer)."},
	RACK: {"name": "Tørkestativ", "cost": 16, "description": "Tørk mat med varmen fra vedovnen (10 varer)."}
}

var owned: Dictionary = {CELLAR: false, RACK: false}


func has_equipment(id: String) -> bool:
	return owned.get(id, false)


func install(id: String) -> void:
	if OFFERS.has(id) and not has_equipment(id):
		owned[id] = true
		equipment_changed.emit()


func capture_state() -> Dictionary:
	return owned.duplicate()


func restore_state(data: Dictionary) -> void:
	owned = {CELLAR: data.get(CELLAR, false), RACK: data.get(RACK, false)}
	equipment_changed.emit()
