extends Sprite2D

# Keep the user's existing tree artwork for the growing seasons. In winter
# draw a branch silhouette at the same trunk location. No gameplay nodes move.
var original_texture: Texture2D
var rendered_season := ""


func _ready() -> void:
	original_texture = texture
	GameTime.season_changed.connect(_refresh)
	GameTime.time_changed.connect(_on_time_changed)
	_refresh(GameTime.get_season())


func _on_time_changed(_day: int, _hour: int, _minute: int) -> void:
	_refresh(GameTime.get_season())


func _refresh(season: String) -> void:
	if rendered_season == season:
		return
	rendered_season = season
	texture = null if season == "Vinter" else original_texture
	self_modulate = Color("#efb76e") if season == "Høst" else (Color("#e6f1d1") if season == "Vår" else Color.WHITE)
	queue_redraw()


func _draw() -> void:
	if rendered_season != "Vinter" or original_texture == null:
		return
	# The original transparent image's trunk base is ~85% down the atlas.
	# Scale normalized drawing coordinates to the original image size.
	var dimensions := original_texture.get_size()
	draw_set_transform(Vector2.ZERO, 0.0, dimensions / Vector2(100, 100))
	var dark := Color("#52443b")
	var bark := Color("#796454")
	var snow := Color("#dbe8e6")
	draw_colored_polygon(PackedVector2Array([Vector2(-9, 35), Vector2(-4, 15), Vector2(-5, -11), Vector2(-10, -27), Vector2(-1, -24), Vector2(3, -6), Vector2(6, 18), Vector2(10, 35), Vector2(1, 32)]), dark)
	draw_line(Vector2(1, 32), Vector2(-1, -17), bark, 3.0, true)
	for arm in [[Vector2(-1, 10), Vector2(-15, -1), Vector2(-26, -18)], [Vector2(2, 5), Vector2(18, -4), Vector2(28, -20)], [Vector2(-2, -4), Vector2(-9, -22), Vector2(-8, -34)], [Vector2(1, -2), Vector2(10, -19), Vector2(17, -34)]]:
		draw_polyline(PackedVector2Array(arm), dark, 3.7, true)
		draw_polyline(PackedVector2Array([arm[0] - Vector2(0, 1.6), arm[1] - Vector2(0, 1.6), arm[2] - Vector2(0, 1.6)]), snow, 1.0, true)
		var mid: Vector2 = arm[1]
		var tip: Vector2 = arm[2]
		draw_line(mid, mid + Vector2(-7, -11), dark, 1.5, true)
		draw_line(tip, tip + Vector2(4, -8), dark, 1.5, true)
	draw_set_transform(Vector2.ZERO)
