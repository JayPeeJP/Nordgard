extends StaticBody2D

const REACH := 56.0

@onready var house := get_parent().get_parent() as FarmHouse
@onready var fire_glow: Polygon2D = $FireGlow
@onready var flame: Polygon2D = $Flame


func _ready() -> void:
	HouseClimate.stove_changed.connect(_update_fire)
	_update_fire(HouseClimate.fuel_minutes)


func _update_fire(minutes: int) -> void:
	fire_glow.visible = minutes > 0
	flame.visible = minutes > 0


func interact() -> void:
	# The collision body remains present even when the roof is shown. Never
	# accept wood through a wall, from outside or from across the room.
	if SurvivalFailure.dead or not HouseClimate.player_inside or house == null:
		return
	var player := house.get_parent().get_node_or_null("Player") as CharacterBody2D
	if player == null or not house.contains_interior_position(player.global_position):
		return
	if player.global_position.distance_to(global_position) > REACH:
		return
	var selected := Inventory.get_selected_item()
	if selected != null and HouseClimate.COOKING_RECIPES.has(selected.item_id):
		HouseClimate.cook_selected_food()
	else:
		HouseClimate.add_selected_wood()
