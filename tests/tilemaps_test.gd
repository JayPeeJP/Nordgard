extends Node

const SEASONS := ["Vår", "Sommer", "Høst", "Vinter"]
const LAYERS := ["Ground", "Water", "Streams", "Paths", "Fields", "Surfaces", "Decorations", "Structures", "Forest", "Foreground"]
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


func atlas_metadata(tiles: TileSet, source_id: int) -> Dictionary:
	var atlas := tiles.get_source(source_id) as TileSetAtlasSource
	var result := {}
	for i in range(atlas.get_tiles_count()):
		var coords := atlas.get_tile_id(i)
		var data := atlas.get_tile_data(coords, 0)
		var bits: Array[int] = []
		if data.terrain_set >= 0:
			for bit_index in range(4 if data.terrain_set in [5, 6] else 8):
				bits.append(data.get_terrain_peering_bit(PEERING_BITS[bit_index]))
		var polygons := []
		for polygon_index in range(data.get_collision_polygons_count(0)):
			polygons.append(data.get_collision_polygon_points(0, polygon_index))
		result[coords] = [data.terrain_set, data.terrain, bits, data.probability, polygons, data.texture_origin, atlas.get_tile_size_in_atlas(coords)]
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
	for index in range(8):
		layer.clear()
		var positions: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]
		layer.set_cells_terrain_connect(positions, index, 0, false)
		check(layer.get_used_cells().size() == 3, season + " terrain brush produces three cells")
		for cell in positions:
			var data := layer.get_cell_tile_data(cell)
			check(data != null and data.terrain_set == index and data.terrain == 0, season + " correct terrain brush")
			if data == null:
				continue
			for i in range(4 if index in [5, 6] else 8):
				var adjacent := positions.has(cell + DIRECTIONS[i])
				if i >= 4:
					var direction: Vector2i = DIRECTIONS[i]
					adjacent = adjacent and positions.has(cell + Vector2i(direction.x, 0)) and positions.has(cell + Vector2i(0, direction.y))
				check(data.get_terrain_peering_bit(PEERING_BITS[i]) == (0 if adjacent else -1), season + " correct road/water/field transition")
	layer.free()


func point_blocked(layer: TileMapLayer, cell: Vector2i) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = layer.to_global(layer.map_to_local(cell))
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return not layer.get_world_2d().direct_space_state.intersect_point(query).is_empty()


func footprint_blocked(layer: TileMapLayer, position: Vector2) -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(28, 26)
	query.shape = shape
	query.transform = Transform2D(0, layer.to_global(position + Vector2(0,14)))
	query.collision_mask = 1
	return not layer.get_world_2d().direct_space_state.intersect_shape(query).is_empty()


func run_tests() -> void:
	var reference := {}
	for season in SEASONS:
		var tiles := load(SeasonalTerrain.TILESET_PATHS[season]) as TileSet
		check(tiles != null and tiles.tile_size == Vector2i(32, 32), season + " uses 32px tiles")
		var atlas := tiles.get_source(0) as TileSetAtlasSource
		check(atlas.get_tiles_count() == 176, season + " has 176 reusable tiles")
		check(atlas.texture.get_size() == Vector2(512, 352), season + " correct atlas size")
		var built := tiles.get_source(1) as TileSetAtlasSource
		check(built.get_tiles_count() == 128 and built.texture.get_size() == Vector2(512, 256), season + " added 128 modular built tiles")
		var nature := tiles.get_source(2) as TileSetAtlasSource
		check(nature.get_tiles_count() == 70 and nature.texture.get_size() == Vector2(512,224), season + " added 70 nature tiles")
		check(tiles.get_terrain_sets_count() == 8, season + " eight terrain brushes")
		for i in range(nature.get_tiles_count()):
			var coord := nature.get_tile_id(i)
			var data := nature.get_tile_data(coord, 0)
			check((data.get_collision_polygons_count(0) > 0) == (coord.y < 3 or coord.y == 4), season + " rivers and tree trunks block; bridges and undergrowth don't")
			if coord.y == 4:
				check(nature.get_tile_size_in_atlas(coord) == Vector2i(1,2) and data.texture_origin == Vector2i(0,-16), season + " 32x64 forest sprite and tree anchor")
		check(tiles.get_physics_layers_count() == 1 and tiles.get_physics_layer_collision_layer(0) == 1, season + " boundary collision layer")
		for i in range(8):
			var mode := TileSet.TERRAIN_MODE_MATCH_SIDES if i in [5,6] else TileSet.TERRAIN_MODE_MATCH_CORNERS_AND_SIDES
			check(tiles.get_terrains_count(i) == 1 and tiles.get_terrain_set_mode(i) == mode, season + " terrain mode")
		for i in range(built.get_tiles_count()):
			var tile := built.get_tile_data(built.get_tile_id(i), 0)
			check((tile.get_collision_polygons_count(0) > 0) == (tile.terrain_set >= 5), season + " only walls and fences have collisions")
		var metadata := {"ground": atlas_metadata(tiles, 0), "built": atlas_metadata(tiles, 1), "nature": atlas_metadata(tiles, 2)}
		if reference.is_empty():
			reference = metadata
		check(metadata == reference, season + " matches atlas coordinates and all transition metadata")
		test_paint(tiles, season)

	for kind in ["farm", "village", "wilderness"]:
		var map := load("res://scenes/world/terrain/%s_terrain.tscn" % kind).instantiate() as SeasonalTerrain
		add_child(map)
		check(map.get_child_count() == 10, kind + " ten independently editable layers")
		check(map.get_node("Ground").get_used_cells().size() == 756, kind + " full ground coverage")
		check(not map.get_node("Paths").get_used_cells().is_empty(), kind + " stored path cells")
		check(not map.get_node("Decorations").get_used_cells().is_empty(), kind + " stored decoration cells")
		check(not map.get_node("Surfaces").get_used_cells().is_empty(), kind + " stored crafted surface")
		var structures := map.get_node("Structures") as TileMapLayer
		if kind == "village":
			check(not structures.get_used_cells().is_empty(), "Village has painted physical barriers")
		else:
			check(structures.get_used_cells().is_empty(), kind + " no static constructed barriers in existing gameplay")
		var streams := map.get_node("Streams") as TileMapLayer
		var forest := map.get_node("Forest") as TileMapLayer
		if kind == "wilderness":
			check(streams.get_used_cells().size() == 42, "River runs across entire map")
			check(forest.get_used_cells().size() >= 35, "Multiple forest groves")
		else:
			check(streams.get_used_cells().is_empty() and forest.get_used_cells().is_empty(), kind + " existing build and NPC areas unchanged")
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
			check(layer.collision_enabled == (layer_name in ["Structures", "Streams", "Forest"]) and not layer.navigation_enabled and not layer.occlusion_enabled, kind + " dedicated obstacle layers enable collision")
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
			if kind == "village":
				# Wait for physics shapes to be rebuilt after a TileSet swap.
				await get_tree().physics_frame
				await get_tree().physics_frame
				check(point_blocked(structures, Vector2i(3, 3)), "Village wall physically blocks in " + SEASONS[i])
				check(point_blocked(structures, Vector2i(32, 17)), "Village fence physically blocks in " + SEASONS[i])
				check(not point_blocked(structures, Vector2i(9, 15)), "Village gate/arrival remains unobstructed in " + SEASONS[i])
				check(not point_blocked(structures, Vector2i(18, 12)), "Village cobbled square is walkable in " + SEASONS[i])
			if kind == "wilderness":
				await get_tree().physics_frame
				await get_tree().physics_frame
				check(point_blocked(streams, Vector2i(13,4)), "River blocks " + SEASONS[i])
				check(footprint_blocked(streams, Vector2(432,144)), "Player body cannot cross river " + SEASONS[i])
				check(map.nature_blocks_rect(BuildCatalog.player_rect(Vector2(432,144))), "Old save on river detected " + SEASONS[i])
				for cell in forest.get_used_cells():
					check(point_blocked(forest, cell), "Tree trunk blocks " + SEASONS[i])
					check(map.nature_blocks_rect(BuildCatalog.player_rect(forest.map_to_local(cell) - Vector2(0,14))), "Old save at tree detected")
				for x in range(368, 513, 8):
					var pos := Vector2(x,306)
					check(not footprint_blocked(streams,pos), "Full player footprint crosses bridge " + SEASONS[i])
					check(not map.nature_blocks_rect(BuildCatalog.player_rect(pos)), "Bridge is a safe saved position")
				for pos in [Vector2(350,330), Vector2(580,220), Vector2(465,455), Vector2(760,397), Vector2(705,510)]:
					check(not footprint_blocked(streams,pos), "Existing wilderness sites reachable " + SEASONS[i])
					check(not map.nature_blocks_rect(BuildCatalog.player_rect(pos)), "Existing wilderness sites remain safe")
		map.free()

	# Exercise the world path used by actual save restoration and travel.
	var world := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	add_child(world)
	await get_tree().process_frame
	world.restore_location(FarmWorld.WILDERNESS, Vector2(432,144))
	check(world.local_player_position() == Vector2(350,330), "Legacy blocked save moves to wilderness arrival")
	world.restore_location(FarmWorld.WILDERNESS, Vector2(448,306))
	check(world.local_player_position() == Vector2(448,306), "Valid save on bridge retains exact position")
	world.free()

	print("TileMap tests: %d/%d passed" % [checks - failures, checks])
	get_tree().quit(0 if failures == 0 else 1)
