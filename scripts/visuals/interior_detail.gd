extends Node2D

func _draw() -> void:
	for row in range(8):
		var y := -71 + row * 19
		for x in range(-90 + (row % 3) * 18, 96, 62):
			draw_line(Vector2(x, y - 3), Vector2(x, y + 13), Color("#61412b"), 1.4)
			draw_line(Vector2(x + 2, y + 3), Vector2(mini(x + 48, 96), y + 3), Color("#a16f44"), 1.1, true)
			draw_line(Vector2(x + 7, y + 9), Vector2(mini(x + 38, 96), y + 8), Color("#8f603c"), 1.0, true)
	# Small woven runner, kept clear of the door and stations.
	draw_rect(Rect2(-25, -2, 50, 48), Color("#694534"))
	draw_rect(Rect2(-22, 1, 44, 42), Color("#a46b4b"))
	for y in range(3, 43, 6):
		draw_line(Vector2(-19, y), Vector2(19, y), Color("#b99163") if y % 12 == 3 else Color("#6f4f3d"), 2)
	for x in range(-22, 24, 4):
		draw_line(Vector2(x, 45), Vector2(x, 49), Color("#b99163"), 1.5)
