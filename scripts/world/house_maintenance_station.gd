class_name HouseMaintenanceStation
extends StaticBody2D

const REACH := 58.0

@onready var house := get_parent() as FarmHouse


func can_use() -> bool:
	if SurvivalFailure.dead:
		return false
	if not is_inside_tree() or house == null or HouseClimate.player_inside:
		return false
	var player := house.get_parent().get_node_or_null("Player") as CharacterBody2D
	return player != null and not house.contains_interior_position(player.global_position) and player.global_position.distance_to(global_position) <= REACH


func interact() -> void:
	if can_use():
		HouseClimate.maintenance_requested.emit(self)


func repair() -> bool:
	if not can_use():
		return false
	return HouseClimate.repair_house()


func upgrade() -> bool:
	if not can_use():
		return false
	return HouseClimate.upgrade_insulation()
