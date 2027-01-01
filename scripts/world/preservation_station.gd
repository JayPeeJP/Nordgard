class_name PreservationStation
extends StaticBody2D

const REACH := 58.0
@onready var house := get_parent().get_parent() as FarmHouse
@onready var food_visual: Polygon2D = $Food
@onready var ready_visual: Polygon2D = $ReadyMark


func _ready() -> void:
	HouseEquipment.equipment_changed.connect(_update_presence)
	_update_presence()
	FoodPreservation.rack_changed.connect(_update_visual)
	_update_visual()


func _update_visual() -> void:
	food_visual.visible = FoodPreservation.contents != null
	food_visual.color = Color(0.74, 0.53, 0.26) if FoodPreservation.is_ready() else Color(0.88, 0.73, 0.42)
	ready_visual.visible = FoodPreservation.is_ready()


func _update_presence() -> void:
	visible = HouseEquipment.has_equipment(HouseEquipment.RACK)
	collision_layer = 4 if visible else 0


func can_use() -> bool:
	if not HouseEquipment.has_equipment(HouseEquipment.RACK) or SurvivalFailure.dead:
		return false
	if not is_inside_tree() or house == null or not HouseClimate.player_inside:
		return false
	var player := house.get_parent().get_node_or_null("Player") as CharacterBody2D
	return player != null and house.contains_interior_position(player.global_position) and player.global_position.distance_to(global_position) <= REACH


func interact() -> void:
	if can_use():
		FoodPreservation.rack_requested.emit(self)
