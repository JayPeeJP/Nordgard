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
const LAYERS := ["Ground", "Water", "Paths", "Fields", "Surfaces", "Decorations", "Structures", "Foreground"]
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
