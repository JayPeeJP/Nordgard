class_name FoodStorageStation
extends StaticBody2D

const REACH := 58.0
@onready var house := get_parent().get_parent() as FarmHouse


func _ready() -> void:
	HouseEquipment.equipment_changed.connect(_update_presence)
	_update_presence()


func _update_presence() -> void:
	visible = HouseEquipment.has_equipment(HouseEquipment.CELLAR)
	collision_layer = 4 if visible else 0


func can_use() -> bool:
	if not HouseEquipment.has_equipment(HouseEquipment.CELLAR) or SurvivalFailure.dead:
		return false
	if not is_inside_tree() or house == null or not HouseClimate.player_inside:
		return false
	var player := house.get_parent().get_node_or_null("Player") as CharacterBody2D
	return player != null and house.contains_interior_position(player.global_position) and player.global_position.distance_to(global_position) <= REACH


func interact() -> void:
	if can_use():
		FoodStorage.storage_requested.emit(self)
