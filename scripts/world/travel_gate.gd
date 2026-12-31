extends StaticBody2D

@export var points_left := false


func _ready() -> void:
	if points_left:
		$Arrow.scale.x = -1.0


func interact() -> void:
	var world := get_tree().current_scene as FarmWorld
	if world != null:
		world.try_travel(self)
