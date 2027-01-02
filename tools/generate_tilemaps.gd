extends SceneTree

# Authoring helper only. The committed TileMapLayer scenes are the source
# of truth after initial creation. No gameplay code calls this script.
# Run after importing the PNGs. Existing painted maps are NEVER overwritten.
const TILE_SIZE := Vector2i(32, 32)
const MAP_CELLS := Vector2i(36, 21)
const SEASONS := ["spring", "summer", "autumn", "winter"]
const TERRAIN_ROWS := [1, 4, 7, 0, 3, 6, 7, 0]
const TERRAIN_LABELS := ["Vei og sti", "Vann og strandkant", "Jord og åker", "Brostein", "Treplanker", "Tørrmur", "Tregjerde", "Bekk og elv (sperrer ferdsel)"]
const DIRECTIONS := [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
	Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1),
]
const PEERING_BITS := [
	TileSet.CELL_NEIGHBOR_TOP_SIDE, TileSet.CELL_NEIGHBOR_RIGHT_SIDE,
	TileSet.CELL_NEIGHBOR_BOTTOM_SIDE, TileSet.CELL_NEIGHBOR_LEFT_SIDE,
	TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER, TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
	TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER, TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER,
]
var masks: Array[int] = []


func _initialize() -> void:
	call_deferred("_generate")


func _generate() -> void:
	for mask in range(256):
		if _valid_mask(mask):
			masks.append(mask)
	assert(masks.size() == 47)
	masks.append(255)
	var spring: TileSet
	for season in SEASONS:
		var tile_set := _make_tile_set(season)
		if tile_set == null:
			quit(1)
			return
		var path := "res://data/tilesets/nordgard_%s.tres" % season
		if ResourceSaver.save(tile_set, path) != OK:
			push_error("Could not write " + path)
			quit(1)
			return
		tile_set.take_over_path(path)
		if season == "spring":
			spring = tile_set
		print("Saved ", path)
	if "--init-maps" in OS.get_cmdline_user_args():
		for kind in ["farm", "village", "wilderness"]:
			var path := "res://scenes/world/terrain/%s_terrain.tscn" % kind
			if FileAccess.file_exists(path):
				print("Keeping existing painted map: ", path)
				continue
			if not _make_map(kind, spring, path):
				quit(1)
				return
	quit(0)


func _valid_mask(mask: int) -> bool:
	for pair in [[16, 3], [32, 6], [64, 12], [128, 9]]:
		if (mask & pair[0]) and (mask & pair[1]) != pair[1]:
			return false
	return true


func _make_tile_set(season: String) -> TileSet:
	var texture := load("res://assets/tiles/nordgard_%s.png" % season) as Texture2D
	if texture == null:
		push_error("Import seasonal atlas PNGs first")
		return null
	var tile_set := TileSet.new()
	tile_set.resource_name = "Nordgard – " + season
	tile_set.tile_size = TILE_SIZE
	var source := TileSetAtlasSource.new()
	source.resource_name = "Nordgard " + season + " 32x32"
	source.texture = texture
	source.texture_region_size = TILE_SIZE
	tile_set.add_source(source, 0)
	for x in range(16):
		source.create_tile(Vector2i(x, 0))
		source.create_tile(Vector2i(x, 10))
	var built := TileSetAtlasSource.new()
	built.resource_name = "Nordgard – brostein, planker, murer og gjerder"
	built.texture = load("res://assets/tiles/nordgard_%s_built.png" % season)
	if built.texture == null:
		push_error("Import built atlas PNGs first")
		return null
	built.texture_region_size = TILE_SIZE
	tile_set.add_source(built, 1)
	var nature := TileSetAtlasSource.new()
	nature.resource_name = "Nordgard – elv, broer, gran, furu og bjørk"
	nature.texture = load("res://assets/tiles/nordgard_%s_nature.png" % season)
	if nature.texture == null:
		push_error("Import nature atlas PNGs first")
		return null
	nature.texture_region_size = TILE_SIZE
	tile_set.add_source(nature, 2)
	tile_set.add_physics_layer()
	tile_set.set_physics_layer_collision_layer(0, 1)
	tile_set.set_physics_layer_collision_mask(0, 0)
	for terrain_index in range(8):
		var active_source := source if terrain_index < 3 else (built if terrain_index < 7 else nature)
		var boundary := terrain_index in [5, 6]
		tile_set.add_terrain_set(terrain_index)
		tile_set.set_terrain_set_mode(terrain_index, TileSet.TERRAIN_MODE_MATCH_SIDES if boundary else TileSet.TERRAIN_MODE_MATCH_CORNERS_AND_SIDES)
		tile_set.add_terrain(terrain_index, 0)
		tile_set.set_terrain_name(terrain_index, 0, TERRAIN_LABELS[terrain_index])
		tile_set.set_terrain_color(terrain_index, 0, [Color("#c8ac80"), Color("#659eae"), Color("#a47a52"), Color("#98968c"), Color("#b18b5c"), Color("#6c746b"), Color("#805539"), Color("#477888")][terrain_index])
		for index in range(16 if boundary else masks.size()):
			var coords := Vector2i(index % 16, TERRAIN_ROWS[terrain_index] + floori(index / 16.0))
			active_source.create_tile(coords)
			var data := active_source.get_tile_data(coords, 0)
			data.terrain_set = terrain_index
			data.terrain = 0
			var mask := index if boundary else masks[index]
			for bit in range(4 if boundary else 8):
				data.set_terrain_peering_bit(PEERING_BITS[bit], 0 if (mask & (1 << bit)) else -1)
			if boundary:
				_add_boundary_collision(data, mask, 6.0 if terrain_index == 5 else 4.0)
			elif terrain_index == 7:
				_add_rect_collision(data, Vector2(-16,-16), Vector2(16,16))
			if not boundary and index == masks.size() - 1:
				data.probability = 0.65
	# Bridge tiles intentionally aren't a terrain-brush variant: painting
	# river must never inadvertently punch random holes into the collision.
	for x in range(6):
		nature.create_tile(Vector2i(x, 3))
	for x in range(8):
		var coord := Vector2i(x, 4)
		nature.create_tile(coord, Vector2i(1, 2))
		var tree := nature.get_tile_data(coord, 0)
		tree.texture_origin = Vector2i(0, -16)
		_add_rect_collision(tree, Vector2(-6,-3), Vector2(6,12))
		nature.create_tile(Vector2i(x, 6))
	return tile_set


func _add_rect_collision(data: TileData, a: Vector2, b: Vector2) -> void:
	data.add_collision_polygon(0)
	data.set_collision_polygon_points(0, data.get_collision_polygons_count(0) - 1,
		PackedVector2Array([a, Vector2(b.x,a.y), b, Vector2(a.x,b.y)]))


# A central post and joined arms; exact tile edges connect neighboring
# collision pieces without hidden blockers in the unused corners.
func _add_boundary_collision(data: TileData, mask: int, half_width: float) -> void:
	var left := -16.0 if mask & 8 else -half_width
	var right := 16.0 if mask & 2 else half_width
	var top := -16.0 if mask & 1 else -half_width
	var bottom := 16.0 if mask & 4 else half_width
	data.add_collision_polygon(0)
	data.set_collision_polygon_points(0, 0, PackedVector2Array([
		Vector2(left, -half_width), Vector2(right, -half_width),
		Vector2(right, half_width), Vector2(left, half_width),
	]))
	if mask & 1:
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, data.get_collision_polygons_count(0) - 1, PackedVector2Array([
			Vector2(-half_width, top), Vector2(half_width, top),
			Vector2(half_width, -half_width), Vector2(-half_width, -half_width),
		]))
	if mask & 4:
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, data.get_collision_polygons_count(0) - 1, PackedVector2Array([
			Vector2(-half_width, half_width), Vector2(half_width, half_width),
			Vector2(half_width, bottom), Vector2(-half_width, bottom),
		]))


func _make_layer(root: Node2D, name: String, z: int, tiles: TileSet, collision := false) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = name
	layer.tile_set = tiles
	layer.z_index = z
	layer.collision_enabled = collision
	layer.navigation_enabled = false
	layer.occlusion_enabled = false
	root.add_child(layer)
	layer.owner = root
	return layer


func _make_map(kind: String, tiles: TileSet, path: String) -> bool:
	var root := Node2D.new()
	root.name = "Terrain"
	root.set_script(load("res://scripts/visuals/seasonal_terrain.gd"))
	root.set("map_kind", kind)
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var ground := _make_layer(root, "Ground", -10, tiles)
	var water := _make_layer(root, "Water", -9, tiles)
	var streams := _make_layer(root, "Streams", -9, tiles, true)
	var paths := _make_layer(root, "Paths", -8, tiles)
	var fields := _make_layer(root, "Fields", -7, tiles)
	var surfaces := _make_layer(root, "Surfaces", -6, tiles)
	var decor := _make_layer(root, "Decorations", -5, tiles)
	var structures := _make_layer(root, "Structures", 2, tiles, true)
	var forest := _make_layer(root, "Forest", 2, tiles, true)
	var foreground := _make_layer(root, "Foreground", 3, tiles)
	var road_cells := {}
	var water_cells := {}
	var field_cells := {}
	var cobble_cells := {}
	var plank_cells := {}
	var wall_cells := {}
	var fence_cells := {}
	var stream_cells := {}
	var bridge_cells := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 71831 if kind == "farm" else (65137 if kind == "village" else 50879)
	var lake := PackedVector2Array([Vector2(655, 145), Vector2(885, 117), Vector2(1034, 215), Vector2(1000, 365), Vector2(870, 396), Vector2(735, 340), Vector2(660, 245)])
	# Continuous river from north to south; both ends extend beyond the
	# walkable bounds. The two-row bridge preserves the main east-west path.
	if kind == "wilderness":
		for y in range(MAP_CELLS.y):
			var left := 13 if y <= 10 else (12 if y <= 12 else (11 if y <= 14 else 10))
			for x in range(left, left + 2):
				var cell := Vector2i(x,y)
				stream_cells[cell] = true
				if y in [9,10]:
					bridge_cells[cell] = 0 if x == left else 2
	var plaza := PackedVector2Array([Vector2(401, 277), Vector2(730, 280), Vector2(790, 348), Vector2(750, 459), Vector2(632, 504), Vector2(417, 459), Vector2(381, 375)])
	for y in range(MAP_CELLS.y):
		for x in range(MAP_CELLS.x):
			var cell := Vector2i(x, y)
			var point := Vector2(cell * TILE_SIZE) + Vector2(16, 16)
			ground.set_cell(cell, 0, Vector2i(rng.randi_range(0, 7), 0))
			match kind:
				"farm":
					# Main path connects both travel gates, fields, woodlot
					# and the real front door (795, 422), not the roof.
					if _near_track(point, [Vector2(544,648), Vector2(545,432), Vector2(635,447), Vector2(795,460), Vector2(795,422)], 30.0) or _near_track(point, [Vector2(545,432), Vector2(450,404), Vector2(365,367), Vector2(315,370), Vector2(280,345)], 29.0) or _near_track(point, [Vector2(635,447), Vector2(638,325), Vector2(636,190), Vector2(536,190)], 21.0):
						road_cells[cell] = true
					if Rect2(475, 207, 148, 104).has_point(point):
						field_cells[cell] = true
					if Rect2(752, 416, 86, 58).has_point(point):
						plank_cells[cell] = true
				"village":
					# Each work spot opens onto the square, with a wide
					# path from the actual farm gate and arrival marker.
					if Geometry2D.is_point_in_polygon(point, plaza) or _near_track(point, [Vector2(0,482), Vector2(278,482), Vector2(420,462), Vector2(587,395), Vector2(843,330), Vector2(1152,329)], 30.0) or _near_track(point, [Vector2(390,310), Vector2(390,365), Vector2(587,369), Vector2(650,300)], 27.0) or _near_track(point, [Vector2(843,330), Vector2(843,390), Vector2(730,405)], 26.0) or _near_track(point, [Vector2(578,0), Vector2(528,100), Vector2(512,284)], 23.0):
						road_cells[cell] = true
					if Rect2(480, 320, 256, 126).has_point(point) or Rect2(352, 288, 80, 78).has_point(point) or Rect2(608, 272, 80, 80).has_point(point) or Rect2(800, 288, 90, 72).has_point(point):
						cobble_cells[cell] = true
					# An ornamental drystone enclosure near the edge;
					# open gateways and no change to resident waypoints.
					if (y == 3 and x >= 3 and x <= 8) or (x == 3 and y >= 3 and y <= 7) or (y == 18 and x >= 4 and x <= 9):
						wall_cells[cell] = true
					if (y == 17 and x >= 27 and x <= 32) or (x == 32 and y >= 14 and y <= 17):
						fence_cells[cell] = true
				"wilderness":
					if Geometry2D.is_point_in_polygon(point, lake):
						water_cells[cell] = true
					elif _near_track(point, [Vector2(0,330), Vector2(280,330), Vector2(410,320), Vector2(496,320), Vector2(550,250), Vector2(580,220)], 25.0) or _near_track(point, [Vector2(496,320), Vector2(496,410), Vector2(450,455), Vector2(705,480)], 24.0) or _near_track(point, [Vector2(450,455), Vector2(630,420), Vector2(760,385)], 25.0):
						road_cells[cell] = true
					if Rect2(720, 365, 96, 38).has_point(point) and not water_cells.has(cell):
						plank_cells[cell] = true

	# Streams are the only water tiles with new physics. The original lake
	# still uses its established polygon. Never paint paths over a stream.
	for cell in stream_cells:
		road_cells.erase(cell)
	_paint_terrain(water, water_cells, 1, rng)
	_paint_terrain(streams, stream_cells, 7, rng)
	for cell in bridge_cells:
		streams.set_cell(cell, 2, Vector2i(bridge_cells[cell],3))
	_paint_terrain(paths, road_cells, 0, rng)
	_paint_terrain(fields, field_cells, 2, rng)
	_paint_terrain(surfaces, cobble_cells, 3, rng)
	_paint_terrain(surfaces, plank_cells, 4, rng)
	_paint_terrain(structures, wall_cells, 5, rng)
	_paint_terrain(structures, fence_cells, 6, rng)
	# Small visual-only details, kept out of paths, water, fields and
	# crowded interaction areas. No extra invisible collision is created.
	for cell in ground.get_used_cells():
		if road_cells.has(cell) or water_cells.has(cell) or field_cells.has(cell) or cobble_cells.has(cell) or plank_cells.has(cell) or wall_cells.has(cell) or fence_cells.has(cell) or stream_cells.has(cell):
			continue
		if rng.randf() < (0.075 if kind != "wilderness" else 0.11):
			var choices := [0, 1, 2, 3, 4, 5, 6, 10, 11, 15]
			var tile: int = choices[rng.randi_range(0, choices.size() - 1)]
			decor.set_cell(cell, 0, Vector2i(tile, 10))
	if kind == "wilderness":
		# Separate deterministic clusters, protected paths and hunting/
		# gathering sites. Trunks block movement; crowns can overlap the
		# player. These are not harvestable FarmTree resources.
		var clearings := [Vector2(281,330), Vector2(350,330), Vector2(580,220),
			Vector2(465,455), Vector2(760,365), Vector2(705,480)]
		for cell in ground.get_used_cells():
			var point := Vector2(cell * TILE_SIZE) + Vector2(16,16)
			var grove := (cell.y <= 7 and cell.x <= 11) or (cell.y <= 4 and cell.x >= 16 and cell.x <= 19) or (cell.x >= 33 and cell.y >= 1) or (cell.y >= 15 and cell.x >= 24 and cell.x <= 32) or (cell.y >= 13 and cell.x <= 7)
			if not grove or cell.y == 0 or cell.y >= 20:
				continue
			var safe := true
			for p in clearings:
				if point.distance_to(p) < 96.0:
					safe = false
			for y in range(-1,2):
				for x in range(-1,2):
					var near: Vector2i = cell + Vector2i(x,y)
					if road_cells.has(near) or water_cells.has(near) or stream_cells.has(near) or plank_cells.has(near):
						safe = false
			if not safe:
				continue
			# Staggered tree rows with a little variation; clear trunk gaps.
			if (cell.x + floori(cell.y / 2.0)) % 2 == 0 and cell.y % 2 == 0 and rng.randf() < 0.85:
				forest.set_cell(cell, 2, Vector2i(rng.randi_range(0,7),4))
				decor.erase_cell(cell)
			elif rng.randf() < 0.26:
				decor.set_cell(cell, 2, Vector2i(rng.randi_range(0,7),6))
		for p in [Vector2i(21,7), Vector2i(27,12), Vector2i(30,11), Vector2i(12,7), Vector2i(16,8), Vector2i(8,17)]:
			if not water_cells.has(p) and not stream_cells.has(p) and not road_cells.has(p):
				decor.set_cell(p, 2, Vector2i(3,6))
	var packed := PackedScene.new()
	var ok := packed.pack(root) == OK and ResourceSaver.save(packed, path) == OK
	root.free()
	if ok:
		print("Saved editable layout ", path)
	else:
		push_error("Could not save " + path)
	return ok


func _near_track(point: Vector2, points: Array, radius: float) -> bool:
	for i in range(points.size() - 1):
		var nearest := Geometry2D.get_closest_point_to_segment(point, points[i], points[i + 1])
		if point.distance_to(nearest) <= radius:
			return true
	return false


func _paint_terrain(layer: TileMapLayer, cells: Dictionary, terrain_index: int, rng: RandomNumberGenerator) -> void:
	for cell: Vector2i in cells:
		var mask := 0
		for bit in range(4 if terrain_index in [5, 6] else 8):
			if cells.has(cell + DIRECTIONS[bit]):
				mask |= 1 << bit
		for pair in [[16, 3], [32, 6], [64, 12], [128, 9]]:
			if (mask & pair[1]) != pair[1]:
				mask &= ~int(pair[0])
		var index := mask if terrain_index in [5, 6] else masks.find(mask)
		assert(index >= 0)
		if mask == 255 and rng.randf() < 0.4:
			index = masks.size() - 1
		layer.set_cell(cell, 0 if terrain_index < 3 else (1 if terrain_index < 7 else 2), Vector2i(index % 16, TERRAIN_ROWS[terrain_index] + floori(index / 16.0)))
