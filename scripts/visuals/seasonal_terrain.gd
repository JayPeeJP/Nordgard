class_name SeasonalTerrain
extends Node2D

# Original, low-detail illustrated map art. Pure decoration: no colliders,
# changes to map bounds, or calls to the gameplay random number generator.
@export_enum("farm", "village", "wilderness") var map_kind := "farm"
const MAP_SIZE := Vector2(1152, 648)
var lake := PackedVector2Array([Vector2(655, 145), Vector2(885, 117), Vector2(1034, 215), Vector2(1000, 365), Vector2(870, 396), Vector2(735, 340), Vector2(660, 245)])
const PALETTES := {
	"Vår": ["#6e8855", "#829964", "#526d48", "#a99671", "#c2b08a", "#52734b", "#91aa6c"],
	"Sommer": ["#63834b", "#799553", "#496a3d", "#a38a61", "#bca477", "#50763e", "#9eb75e"],
	"Høst": ["#8a8551", "#a0965d", "#6c7045", "#a78a65", "#c5a478", "#91683e", "#d5a055"],
	"Vinter": ["#c9d6d4", "#e1e7df", "#b0c4c5", "#a9aca4", "#c1c4ba", "#778f95", "#f5f4e8"]
}

var rendered_season := ""
var palette: Array = []


func _ready() -> void:
	GameTime.season_changed.connect(_refresh_season)
	# SaveManager restores calendar directly before emitting time_changed.
	GameTime.time_changed.connect(_on_time_changed)
	_refresh_season(GameTime.get_season())


func _on_time_changed(_day: int, _hour: int, _minute: int) -> void:
	var season := GameTime.get_season()
	if season != rendered_season:
		_refresh_season(season)


func _refresh_season(season: String) -> void:
	if rendered_season == season:
		return
	rendered_season = season
	palette = PALETTES.get(season, PALETTES["Vår"])
	queue_redraw()


func _tone(index: int) -> Color:
	return Color(palette[index])


func _draw() -> void:
	if palette.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 1087 if map_kind == "farm" else (3167 if map_kind == "village" else 5023)
	var winter := rendered_season == "Vinter"
	draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), _tone(0))
	# Broad irregular turf patches; smaller details are intentionally sparse
	# so tools, crops and dropped items remain readable at normal zoom.
	for i in range(155):
		var p := Vector2(rng.randf_range(0, MAP_SIZE.x), rng.randf_range(0, MAP_SIZE.y))
		var width := rng.randf_range(15, 67)
		var height := rng.randf_range(9, 28)
		var tint := _tone(1 if i % 3 else 2)
		tint.a = 0.32
		_patch(p, Vector2(width, height), tint, rng.randf())
	for i in range(420):
		var p := Vector2(rng.randf_range(7, MAP_SIZE.x - 7), rng.randf_range(7, MAP_SIZE.y - 7))
		if winter:
			draw_line(p, p + Vector2(6 + i % 5, -1), _tone(1), 1.3, true)
		else:
			var shade := _tone(5 if i % 3 else 6)
			draw_polyline(PackedVector2Array([p + Vector2(-3, -4), p, p + Vector2(2, -6)]), shade, 1.3, true)
			if i % 11 == 0:
				draw_circle(p + Vector2(2, -6), 1.6, _tone(6) if rendered_season == "Høst" else Color("#ded6a8"), true)
	match map_kind:
		"farm":
			_draw_farm()
		"village":
			_draw_village()
		"wilderness":
			_draw_wilderness()
	# Gentle irregular field-edge shading, not a physical boundary.
	for x in range(0, 1152, 29):
		var shade := Color(_tone(2), 0.30)
		_patch(Vector2(x, 4 + 3 * sin(x * 0.13)), Vector2(30, 13), shade, 0.2)
		_patch(Vector2(x, 644), Vector2(27, 12), shade, 0.8)


func _patch(p: Vector2, extent: Vector2, tint: Color, phase: float) -> void:
	var points := PackedVector2Array()
	for j in range(9):
		var a := TAU * j / 9.0
		var irregular := 0.85 + 0.13 * sin(j * 2.4 + phase * 7.0)
		points.append(p + Vector2(cos(a), sin(a)) * extent * irregular)
	draw_colored_polygon(points, tint)


func _track(points: PackedVector2Array, width: float) -> void:
	draw_polyline(points, _tone(2), width + 8, true)
	draw_polyline(points, _tone(3), width, true)
	draw_polyline(points, _tone(4), width * 0.72, true)
	for point in points:
		draw_circle(point, width * 0.50, _tone(3), true)
		draw_circle(point, width * 0.36, _tone(4), true)
	# Slightly irregular worn wheel ruts.
	for j in range(points.size() - 1):
		var start := points[j]
		var finish := points[j + 1]
		var side := (finish - start).normalized().orthogonal() * width * 0.22
		var rut := Color(_tone(3), 0.66)
		draw_line(start + side, finish + side, rut, 2.0, true)
		draw_line(start - side, finish - side, rut, 2.0, true)


func _draw_farm() -> void:
	# Respect the existing gate, house door, plots, trees and construction grid.
	_track(PackedVector2Array([Vector2(544, 648), Vector2(545, 445), Vector2(640, 440), Vector2(795, 450)]), 43)
	_track(PackedVector2Array([Vector2(545, 445), Vector2(436, 411), Vector2(365, 367), Vector2(281, 345)]), 27)
	_track(PackedVector2Array([Vector2(640, 440), Vector2(638, 325), Vector2(636, 205), Vector2(546, 194)]), 24)
	# Prepared field bed framing six existing plots, not a new interactive plot.
	var bed := Rect2(475, 207, 148, 104)
	draw_rect(bed.grow(7), _tone(2))
	draw_rect(bed, Color("#73543b") if rendered_season != "Vinter" else Color("#998d7b"))
	for y in range(211, 309, 9):
		draw_line(Vector2(478, y), Vector2(620, y), Color("#85674b") if rendered_season != "Vinter" else Color("#b2a896"), 1.5)


func _draw_village() -> void:
	_track(PackedVector2Array([Vector2(0, 490), Vector2(278, 482), Vector2(408, 405), Vector2(575, 387), Vector2(765, 346), Vector2(1152, 329)]), 44)
	_track(PackedVector2Array([Vector2(578, 0), Vector2(577, 145), Vector2(594, 305)]), 44)
	var square := PackedVector2Array([Vector2(401, 277), Vector2(730, 280), Vector2(790, 348), Vector2(750, 459), Vector2(632, 504), Vector2(417, 459), Vector2(381, 375)])
	draw_colored_polygon(square, _tone(3))
	var inner := PackedVector2Array()
	for p in square:
		inner.append(p.lerp(Vector2(590, 385), 0.06))
	draw_colored_polygon(inner, _tone(4))
	for i in range(40):
		var p := Vector2(435 + (i * 53) % 295, 302 + (i * 47) % 145)
		draw_line(p, p + Vector2(7, 1), Color(_tone(3), 0.6), 1.5)


func _draw_wilderness() -> void:
	_track(PackedVector2Array([Vector2(0, 330), Vector2(280, 330), Vector2(410, 330), Vector2(550, 250), Vector2(720, 330)]), 40)
	_track(PackedVector2Array([Vector2(410, 330), Vector2(450, 475), Vector2(710, 480)]), 28)
	var winter := rendered_season == "Vinter"
	# Shoreline exactly follows the pre-existing lake collision polygon.
	var shore := PackedVector2Array()
	for p in lake:
		shore.append(p + (p - Vector2(850, 260)).normalized() * 10)
	draw_colored_polygon(shore, _tone(3))
	draw_colored_polygon(lake, Color("#a0bdc5") if winter else Color("#467e85"))
	var inner := PackedVector2Array()
	for p in lake:
		inner.append(p.lerp(Vector2(850, 260), 0.14))
	draw_colored_polygon(inner, Color("#bdd4d9") if winter else Color("#356a76"))
	for i in range(35):
		var p := Vector2(720 + (i * 47) % 245, 158 + (i * 31) % 205)
		if Geometry2D.is_point_in_polygon(p, inner) and Geometry2D.is_point_in_polygon(p + Vector2(14, 0), inner):
			draw_line(p, p + Vector2(12 + i % 3, 0 if not winter else -3), Color("#7babb3") if winter else Color("#72a1a4"), 1.7, true)
	for p in [Vector2(336, 155), Vector2(420, 190), Vector2(560, 155), Vector2(305, 480), Vector2(380, 530), Vector2(520, 520), Vector2(610, 395), Vector2(970, 490), Vector2(1060, 425)]:
		_pine(p, winter)


func _pine(p: Vector2, winter: bool) -> void:
	_patch(p + Vector2(4, 6), Vector2(20, 8), Color(_tone(2), 0.65), 0.4)
	draw_rect(Rect2(p + Vector2(-4, -11), Vector2(8, 20)), Color("#68523c"))
	for i in range(3):
		var base := p + Vector2(0, -i * 12)
		var half_width := 21.0 - i * 4
		var tip := base - Vector2(0, 32)
		draw_colored_polygon(PackedVector2Array([tip, base + Vector2(-half_width, 2), base + Vector2(half_width, 2)]), Color("#3d6055") if winter else Color("#34543b"))
		draw_colored_polygon(PackedVector2Array([tip, base + Vector2(-half_width, 2), base + Vector2(0, 0)]), Color("#adc5c4") if winter else Color("#547747"))
