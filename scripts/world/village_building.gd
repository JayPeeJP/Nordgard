@tool
extends StaticBody2D

@export var building_name := "Hus":
	set(value):
		building_name = value
		if is_node_ready():
			_refresh_visual()
@export var roof_color := Color(0.28, 0.36, 0.25):
	set(value):
		roof_color = value
		if is_node_ready():
			_refresh_visual()


func _ready() -> void:
	_refresh_visual()


func _refresh_visual() -> void:
	var art := get_node_or_null("CabinArt") as CabinArt
	$Sign.text = building_name
	if art == null:
		return
	art.roof_tint = roof_color
	match building_name:
		"Smedje":
			art.wall_tint = Color("#8b5b3f")
		"Grendehus":
			art.wall_tint = Color("#746654")
		_:
			art.wall_tint = Color("#795035")
