extends Node2D

# Simple original placeholder terrain; gameplay stations stay at shore/paths.
func _ready() -> void:
	GameTime.season_changed.connect(func(_season: String) -> void: queue_redraw())


func _draw() -> void:
	var winter := GameTime.get_season() == "Vinter"
	draw_rect(Rect2(0, 0, 1152, 648), Color("#c4d2cb") if winter else Color("#465d3b"))
	draw_polyline(PackedVector2Array([Vector2(280, 330), Vector2(410, 330), Vector2(550, 250), Vector2(720, 330), Vector2(880, 455)]), Color("#aaa69b") if winter else Color("#897950"), 48, true)
	draw_polyline(PackedVector2Array([Vector2(410, 330), Vector2(450, 475), Vector2(710, 480)]), Color("#aaa69b") if winter else Color("#897950"), 35, true)
	draw_colored_polygon(PackedVector2Array([Vector2(655, 145), Vector2(885, 117), Vector2(1034, 215), Vector2(1000, 365), Vector2(870, 396), Vector2(735, 340), Vector2(660, 245)]), Color("#a1c2cc") if winter else Color("#3e7884"))
	draw_polyline(PackedVector2Array([Vector2(659, 246), Vector2(737, 340), Vector2(870, 396), Vector2(1000, 365)]), Color("#a6a68a") if winter else Color("#c0aa73"), 8)
	# A walkable prototype backdrop with trees around, not on, the stations.
	for p in [Vector2(336, 155), Vector2(420, 190), Vector2(560, 155), Vector2(305, 480), Vector2(380, 530), Vector2(520, 520), Vector2(610, 395), Vector2(970, 490), Vector2(1060, 425)]:
		draw_rect(Rect2(p + Vector2(-4, -3), Vector2(8, 27)), Color("#644c33"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -48), p + Vector2(-22, 9), p + Vector2(22, 9)]), Color("#527265") if winter else Color("#294735"))
