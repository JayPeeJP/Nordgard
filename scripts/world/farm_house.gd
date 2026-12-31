class_name FarmHouse
extends Node2D

# Coordinates describe the player origin (collision shape is offset toward
# their feet). Walls are always physical; changing views does not disable them.
const INTERIOR_BOUNDS := Rect2(-96, -70, 192, 126)
const OCCUPIED_FOOTPRINT := Rect2(-127, -111, 254, 209)
const DOOR_REACH := 58.0
# Player origin overlap with the new stove's 32 x 26 collision shape.
# The player has a 28 x 26 foot shape offset by (0, 14).
const STOVE_PLAYER_OVERLAP := Rect2(32, -89, 60, 52)

@onready var exterior: Node2D = $Exterior
@onready var interior: Node2D = $Interior
@onready var door_hint: Label = $DoorHint
@onready var door: StaticBody2D = $Door
@onready var inside_spawn: Marker2D = $InsideSpawn
@onready var outside_spawn: Marker2D = $OutsideSpawn


func _ready() -> void:
	HouseClimate.shelter_changed.connect(_update_visual)
	# A fresh farm starts outside. SaveManager restores the saved state
	# immediately after the new farm has entered the tree.
	HouseClimate.set_player_inside(false)
	_update_visual(false)


func _update_visual(inside: bool) -> void:
	exterior.visible = not inside
	interior.visible = inside
	door_hint.text = "E: Gå ut" if inside else "E: Gå inn"


func contains_interior_position(world_position: Vector2) -> bool:
	return INTERIOR_BOUNDS.has_point(to_local(world_position))


func blocks_legacy_position(world_position: Vector2) -> bool:
	# Prior to the house, players could save anywhere in this footprint.
	return OCCUPIED_FOOTPRINT.has_point(to_local(world_position))


func blocks_stove_position(world_position: Vector2) -> bool:
	return STOVE_PLAYER_OVERLAP.has_point(to_local(world_position))


func toggle_door() -> bool:
	if SurvivalFailure.dead:
		return false
	var player := get_parent().get_node_or_null("Player") as CharacterBody2D
	if player == null or player.global_position.distance_to(door.global_position) > DOOR_REACH:
		return false
	var local_position := to_local(player.global_position)
	if HouseClimate.player_inside:
		if not contains_interior_position(player.global_position):
			return false
		player.global_position = outside_spawn.global_position
		HouseClimate.set_player_inside(false)
	else:
		# Only enter from the front of the cabin, not through a side wall.
		if local_position.y < 82.0 or absf(local_position.x) > 48.0:
			return false
		player.global_position = inside_spawn.global_position
		HouseClimate.set_player_inside(true)
	player.velocity = Vector2.ZERO
	return true
