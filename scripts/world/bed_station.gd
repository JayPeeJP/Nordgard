class_name BedStation
extends StaticBody2D

const REACH := 58.0
@onready var house := get_parent().get_parent() as FarmHouse
@onready var rest_mark: Label = $RestMark


func _ready() -> void:
	PlayerRest.rest_changed.connect(_update_visual)
	_update_visual()


func _update_visual() -> void:
	rest_mark.visible = PlayerRest.is_resting()
	rest_mark.text = "Zz" if PlayerRest.mode == PlayerRest.Mode.SLEEPING else "…"


func can_use() -> bool:
	if SurvivalFailure.dead:
		return false
	if not is_inside_tree() or house == null or not HouseClimate.player_inside:
		return false
	var player := house.get_parent().get_node_or_null("Player") as CharacterBody2D
	return player != null and house.contains_interior_position(player.global_position) and player.global_position.distance_to(global_position) <= REACH


func interact() -> void:
	if can_use() and not PlayerRest.is_resting():
		PlayerRest.rest_requested.emit(self)
