class_name SeasonalTerrain
extends Node2D

# The scenes contain real, editor-painted TileMapLayer cell data. The only
# runtime responsibility here is swapping the shared, coordinate-compatible
# TileSet resource. Never clear, regenerate or mutate any painted cells.
@export_enum("farm", "village", "wilderness") var map_kind := "farm"
const TILESET_PATHS := {
	"Vår": "res://data/tilesets/nordgard_spring.tres",
	"Sommer": "res://data/tilesets/nordgard_summer.tres",
	"Høst": "res://data/tilesets/nordgard_autumn.tres",
	"Vinter": "res://data/tilesets/nordgard_winter.tres",
}
const LAYERS := ["Ground", "Water", "Streams", "Paths", "Fields", "Surfaces", "Decorations", "Structures", "Forest", "Foreground"]
var rendered_season := ""


func _ready() -> void:
	GameTime.season_changed.connect(_refresh_season)
	# SaveManager restores the calendar directly before emitting time_changed.
	GameTime.time_changed.connect(_on_time_changed)
	_refresh_season(GameTime.get_season())


func _on_time_changed(_day: int, _hour: int, _minute: int) -> void:
	var season := GameTime.get_season()
	if season != rendered_season:
		_refresh_season(season)


func _refresh_season(season: String) -> void:
	if rendered_season == season:
		return
	var replacement := load(TILESET_PATHS.get(season, TILESET_PATHS["Vår"])) as TileSet
	if replacement == null:
		push_error("Nordgard: Missing seasonal TileSet for " + season)
		return
	for layer_name in LAYERS:
		var layer := get_node(layer_name) as TileMapLayer
		layer.tile_set = replacement
	rendered_season = season


# Check new wilderness obstacles without depending on physics server sync
# (saved positions are restored immediately after instantiating a map).
func nature_blocks_rect(local_rect: Rect2) -> bool:
	var box := PackedVector2Array([local_rect.position,
		Vector2(local_rect.end.x, local_rect.position.y), local_rect.end,
		Vector2(local_rect.position.x, local_rect.end.y)])
	for layer_name in ["Streams", "Forest"]:
		var layer := get_node(layer_name) as TileMapLayer
		var first := layer.local_to_map(local_rect.position - Vector2(16,16))
		var last := layer.local_to_map(local_rect.end + Vector2(16,16))
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell := Vector2i(x,y)
				var data := layer.get_cell_tile_data(cell)
				if data == null:
					continue
				var center := layer.map_to_local(cell)
				for i in range(data.get_collision_polygons_count(0)):
					var vertices := data.get_collision_polygon_points(0,i)
					var polygon := PackedVector2Array()
					for point in vertices:
						polygon.append(point + center)
					if not Geometry2D.intersect_polygons(box, polygon).is_empty():
						return true
	return false
