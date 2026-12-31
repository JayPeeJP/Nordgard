extends StaticBody2D

@export var building_name := "Hus"
@export var roof_color := Color(0.28, 0.36, 0.25)


func _ready() -> void:
	$Roof.color = roof_color
	$RoofLight.color = roof_color.lightened(0.13)
	$Sign.text = building_name
