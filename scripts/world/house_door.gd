extends StaticBody2D


func interact() -> void:
	var house := get_parent() as FarmHouse
	if house != null:
		house.toggle_door()
