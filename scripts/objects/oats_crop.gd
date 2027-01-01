extends Crop


func _ready() -> void:
	super._ready()
	update_visual()


func update_visual() -> void:
	queue_redraw()


func print_crop_status() -> void:
	print("Havre | Alder: %d dager | Helse: %d%% | Stadie: %s" % [get_crop_age(), roundi(crop_health), State.keys()[state]])


func _draw() -> void:
	var dying := state in [State.ROTTEN, State.DEAD]
	var ripe := state in [State.READY, State.OVERRIPE]
	var length := 5.0 if state == State.PLANTED else (10.0 if state == State.SPROUT else (15.0 if state == State.YOUNG else 22.0))
	var tint := Color("#5f5134") if dying else (Color("#d9b559") if ripe else Color("#688c41"))
	for i in range(5):
		var root := Vector2((i - 2) * 5, 9)
		var tip := root + Vector2(-3.0 + i * 1.5, -length)
		draw_line(root, tip, tint, 2.0)
		if state != State.PLANTED:
			draw_line(root.lerp(tip, 0.5), root.lerp(tip, 0.7) + Vector2(-5, -1), tint, 2.0)
		if state in [State.MATURE, State.READY, State.OVERRIPE, State.ROTTEN, State.DEAD]:
			draw_circle(tip, 3.0, tint)
			draw_circle(tip + Vector2(3, 4), 2.0, tint)
