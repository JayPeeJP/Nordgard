extends StaticBody2D

@export var building_name := "Hus"
@export var roof_color := Color(0.28, 0.36, 0.25)


func _ready() -> void:
	$CabinArt.roof_tint = roof_color
	if building_name == "Smedje":
		$CabinArt.wall_tint = Color("#8b5b3f")
	elif building_name == "Grendehus":
		$CabinArt.wall_tint = Color("#746654")
	$CabinArt.queue_redraw()
	$Sign.text = building_name
