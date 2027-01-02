class_name CabinArt
extends Node2D

# Draw in the original farmhouse footprint. Village buildings use the same
# timber kit at a smaller scale and keep their own existing collision shapes.
@export var roof_tint := Color("#69794d")
@export var wall_tint := Color("#795035")
@export var heated_house := false
var rendered_season := ""
var window_lit := false


func _ready() -> void:
	GameTime.season_changed.connect(_on_season_changed)
	GameTime.time_changed.connect(_on_time_changed)
	_on_season_changed(GameTime.get_season())
	_on_time_changed(GameTime.day, GameTime.hour, GameTime.minute)


func _on_season_changed(season: String) -> void:
	if rendered_season != season:
		rendered_season = season
		queue_redraw()


func _on_time_changed(_day: int, hour: int, _minute: int) -> void:
	_on_season_changed(GameTime.get_season())
	var lit := (hour >= 17 or hour < 7) and (not heated_house or HouseClimate.fuel_minutes > 0)
	if lit != window_lit:
		window_lit = lit
		queue_redraw()


func _draw() -> void:
	var ink := Color("#352b23")
	var timber := wall_tint
	var trim := Color("#a47c4d")
	# Low stone foundation, shadow, and layered log wall.
	draw_colored_polygon(PackedVector2Array([Vector2(-117, -50), Vector2(120, -50), Vector2(127, 88), Vector2(-99, 99)]), Color("#25372d88"))
	draw_rect(Rect2(-110, 30, 220, 57), ink)
	draw_rect(Rect2(-106, 34, 212, 48), timber)
	for y in range(38, 82, 10):
		draw_rect(Rect2(-105, y, 210, 2), timber.lightened(0.20))
		draw_rect(Rect2(-105, y + 7, 210, 2), timber.darkened(0.26))
		for x in [-101, 95]:
			draw_rect(Rect2(x, y + 1, 6, 7), timber.lightened(0.30))
	draw_rect(Rect2(-110, 80, 220, 7), Color("#756f60"))
	for x in range(-106, 110, 19):
		draw_line(Vector2(x, 81), Vector2(x + 2, 86), Color("#4a4941"), 2)
	# Roof shape remains aligned to the old eaves and doorway. Overlapping
	# shingle rows, ridge cap and fascia give a readable top-down silhouette.
	var roof := PackedVector2Array([Vector2(-119, -72), Vector2(-83, -100), Vector2(83, -100), Vector2(119, -72), Vector2(119, 41), Vector2(-119, 41)])
	draw_colored_polygon(roof, ink)
	var left := PackedVector2Array([Vector2(-114, -70), Vector2(-81, -95), Vector2(0, -95), Vector2(0, 33), Vector2(-114, 33)])
	var right := PackedVector2Array([Vector2(0, -95), Vector2(81, -95), Vector2(114, -70), Vector2(114, 33), Vector2(0, 33)])
	draw_colored_polygon(left, roof_tint.lightened(0.13))
	draw_colored_polygon(right, roof_tint.darkened(0.12))
	for y in range(-89, 34, 10):
		var edge := 82 + mini(32, floori((y + 95) * 32.0 / 25.0)) if y < -70 else 114
		draw_line(Vector2(-edge, y), Vector2(edge, y), roof_tint.darkened(0.22), 1.5)
		for x in range(-int(edge) + 6 + (y % 20), int(edge) - 5, 16):
			draw_line(Vector2(x, y), Vector2(x, minf(y + 8, 33)), roof_tint.darkened(0.12), 1.2)
	draw_rect(Rect2(-4, -95, 8, 128), roof_tint.darkened(0.35))
	draw_rect(Rect2(-114, 33, 228, 7), ink)
	draw_line(Vector2(-110, 34), Vector2(110, 34), trim, 2)
	if rendered_season == "Vinter":
		var snow := PackedVector2Array([Vector2(-111, -70), Vector2(-80, -93), Vector2(80, -93), Vector2(111, -70), Vector2(111, 27), Vector2(88, 32), Vector2(64, 24), Vector2(40, 30), Vector2(9, 25), Vector2(-21, 31), Vector2(-53, 25), Vector2(-82, 32), Vector2(-111, 27)])
		draw_colored_polygon(snow, Color("#d7e5e4"))
		draw_line(Vector2(-75, -87), Vector2(76, -87), Color("#f1f4e9"), 4)
		draw_line(Vector2(0, -91), Vector2(0, 24), Color("#aabfc3"), 3)
	# Chimney, windows, front entrance and raised doorstep.
	draw_rect(Rect2(49, -88, 26, 36), Color("#454740"))
	draw_rect(Rect2(52, -84, 20, 29), Color("#858077"))
	for y in range(-80, -56, 7):
		draw_line(Vector2(53, y), Vector2(71, y), Color("#585950"), 1.4)
	draw_rect(Rect2(46, -91, 32, 8), ink)
	_window(Vector2(-62, 59), trim)
	_window(Vector2(62, 59), trim)
	draw_rect(Rect2(-23, 35, 46, 52), ink)
	draw_rect(Rect2(-18, 39, 36, 46), timber.lightened(0.24))
	for x in range(-15, 17, 8):
		draw_line(Vector2(x, 40), Vector2(x, 84), timber.darkened(0.28), 1.5)
	draw_line(Vector2(-17, 47), Vector2(17, 47), ink, 3)
	draw_line(Vector2(-17, 78), Vector2(17, 78), ink, 3)
	draw_circle(Vector2(11, 64), 2.8, Color("#d5b477"), true)
	draw_rect(Rect2(-26, 86, 52, 8), Color("#776b58"))
	draw_line(Vector2(-24, 87), Vector2(24, 87), Color("#c1b298"), 2)


func _window(p: Vector2, trim: Color) -> void:
	draw_rect(Rect2(p - Vector2(19, 14), Vector2(38, 28)), Color("#362c23"))
	draw_rect(Rect2(p - Vector2(15, 11), Vector2(30, 22)), Color("#e7bd70") if window_lit else Color("#779397"))
	draw_line(p - Vector2(0, 11), p + Vector2(0, 11), trim, 3)
	draw_line(p - Vector2(15, 0), p + Vector2(15, 0), trim, 3)
	draw_rect(Rect2(p + Vector2(-20, 12), Vector2(40, 3)), trim)
