extends Node

const SEASONS := ["Vår", "Sommer", "Høst", "Vinter"]
const LAYERS := ["Ground", "Water", "Paths", "Fields", "Decorations", "Foreground"]
const PEERING_BITS := [
	TileSet.CELL_NEIGHBOR_TOP_SIDE, TileSet.CELL_NEIGHBOR_RIGHT_SIDE,
	TileSet.CELL_NEIGHBOR_BOTTOM_SIDE, TileSet.CELL_NEIGHBOR_LEFT_SIDE,
	TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER, TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER, TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER,
]
const DIRECTIONS := [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1),
]
var checks := 0
var failures := 0


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func atlas_metadata(tiles: TileSet) -> Dictionary:
	var atlas := tiles.get_source(0) as TileSetAtlasSource
	var result := {}
	for i in range(atlas.get_tiles_count()):
		var coords := atlas.get_tile_id(i)
		var data := atlas.get_tile_data(coords, 0)
		var bits: Array[int] = []
		if data.terrain_set >= 0:
			for bit in PEERING_BITS:
				bits.append(data.get_terrain_peering_bit(bit))
		result[coords] = [data.terrain_set, data.terrain, bits, data.probability]
	return result


func snapshot(layer: TileMapLayer) -> Dictionary:
	var result := {}
	for cell in layer.get_used_cells():
		result[cell] = [layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell), layer.get_cell_alternative_tile(cell)]
	return result


func test_paint(tiles: TileSet, season: String) -> void:
	var layer := TileMapLayer.new()
	layer.tile_set = tiles
	add_child(layer)
	for index in range(3):
		layer.clear()
		var positions: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]
		layer.set_cells_terrain_connect(positions, index, 0, false)
		check(layer.get_used_cells().size() == 3, season + " terrain brush produces three cells")
		for cell in positions:
			var data := layer.get_cell_tile_data(cell)
			check(data != null and data.terrain_set == index and data.terrain == 0, season + " correct terrain brush")
			if data == null:
				continue
			for i in range(8):
				var adjacent := positions.has(cell + DIRECTIONS[i])
				if i >= 4:
					var direction: Vector2i = DIRECTIONS[i]
					adjacent = adjacent and positions.has(cell + Vector2i(direction.x, 0)) and positions.has(cell + Vector2i(0, direction.y))
				check(data.get_terrain_peering_bit(PEERING_BITS[i]) == (0 if adjacent else -1), season + " correct road/water/field transition")
	layer.free()


func run_tests() -> void:
	var reference := {}
	for season in SEASONS:
		var tiles := load(SeasonalTerrain.TILESET_PATHS[season]) as TileSet
		check(tiles != null and tiles.tile_size == Vector2i(32, 32), season + " uses 32px tiles")
		var atlas := tiles.get_source(0) as TileSetAtlasSource
		check(atlas.get_tiles_count() == 176, season + " has 176 reusable tiles")
		check(atlas.texture.get_size() == Vector2(512, 352), season + " correct atlas size")
		check(tiles.get_terrain_sets_count() == 3, season + " three terrain brushes")
		for i in range(3):
			check(tiles.get_terrains_count(i) == 1 and tiles.get_terrain_set_mode(i) == TileSet.TERRAIN_MODE_MATCH_CORNERS_AND_SIDES, season + " terrain mode")
		var metadata := atlas_metadata(tiles)
		if reference.is_empty():
			reference = metadata
		check(metadata == reference, season + " matches atlas coordinates and all transition metadata")
		test_paint(tiles, season)

	for kind in ["farm", "village", "wilderness"]:
		var map := load("res://scenes/world/terrain/%s_terrain.tscn" % kind).instantiate() as SeasonalTerrain
		add_child(map)
		check(map.get_child_count() == 6, kind + " six independently editable layers")
		check(map.get_node("Ground").get_used_cells().size() == 756, kind + " full ground coverage")
		check(not map.get_node("Paths").get_used_cells().is_empty(), kind + " stored path cells")
		check(not map.get_node("Decorations").get_used_cells().is_empty(), kind + " stored decoration cells")
		if kind == "farm":
			check(not map.get_node("Fields").get_used_cells().is_empty(), "Farm stored field cells")
		if kind == "wilderness":
			check(not map.get_node("Water").get_used_cells().is_empty(), "Wilderness stored water cells")
		var ground := map.get_node("Ground") as TileMapLayer
		# Simulate a manual edit. Seasonal refresh must preserve it too.
		ground.set_cell(Vector2i(4, 4), 0, Vector2i(9, 0))
		var original := {}
		for layer_name in LAYERS:
			var layer := map.get_node(layer_name) as TileMapLayer
			check(not layer.collision_enabled and not layer.navigation_enabled and not layer.occlusion_enabled, kind + " terrain layer is visual only")
			original[layer_name] = snapshot(layer)
			var valid := true
			for cell in layer.get_used_cells():
				valid = valid and layer.get_cell_tile_data(cell) != null
			check(valid, kind + " all stored atlas IDs valid on " + layer_name)
		for i in range(4):
			GameTime.day = i * GameTime.days_per_season + 1
			GameTime.time_changed.emit(GameTime.day, 12, 0)
			await get_tree().process_frame
			check(map.rendered_season == SEASONS[i], kind + " refreshes " + SEASONS[i])
			for layer_name in LAYERS:
				var layer := map.get_node(layer_name) as TileMapLayer
				check(layer.tile_set.resource_path == SeasonalTerrain.TILESET_PATHS[SEASONS[i]], kind + " right seasonal tileset on " + layer_name)
				check(snapshot(layer) == original[layer_name], kind + " painted cells survive seasons on " + layer_name)
		map.free()

	print("TileMap tests: %d/%d passed" % [checks - failures, checks])
	get_tree().quit(0 if failures == 0 else 1)
