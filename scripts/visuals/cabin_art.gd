@tool
class_name CabinArt
extends Node2D

# Each layer is painted and stored in the cabin scene. Runtime only changes
# the palette/visibility; it never reconstructs or clears authored cells.
@export var roof_tint := Color("#69794d"):
	set(value):
		roof_tint = value
		if is_node_ready():
			_apply_palette()
@export var wall_tint := Color("#795035"):
	set(value):
		wall_tint = value
		if is_node_ready():
			_apply_palette()
@export var heated_house := false
var rendered_season := ""
var window_lit := false


func _ready() -> void:
	_apply_palette()
	if Engine.is_editor_hint():
		return
	GameTime.season_changed.connect(_on_season_changed)
	GameTime.time_changed.connect(_on_time_changed)
	if heated_house:
		HouseClimate.stove_changed.connect(_on_stove_changed)
	_on_time_changed(GameTime.day, GameTime.hour, GameTime.minute)


func _apply_palette() -> void:
	var roof := get_node_or_null("Roof") as TileMapLayer
	var walls := get_node_or_null("Walls") as TileMapLayer
	if roof != null:
		roof.modulate = roof_tint
	if walls != null:
		walls.modulate = wall_tint


func _on_season_changed(season: String) -> void:
	rendered_season = season
	$Snow.visible = season == "Vinter"


func _on_time_changed(_day: int, hour: int, _minute: int) -> void:
	_on_season_changed(GameTime.get_season())
	window_lit = (hour >= 17 or hour < 7) and (not heated_house or HouseClimate.fuel_minutes > 0)
	$WindowGlow.visible = window_lit


func _on_stove_changed(_fuel: int) -> void:
	_on_time_changed(GameTime.day, GameTime.hour, GameTime.minute)
