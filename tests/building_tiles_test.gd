extends Node

const CABIN_PATH := "res://scenes/world/buildings/cabin_exterior.tscn"
const TILESET_PATH := "res://data/tilesets/nordgard_buildings.tres"
const LAYERS := ["Walls", "Roof", "Snow", "Trim", "Fixtures", "WindowGlow"]
const COUNTS := [16,32,32,16,14,8]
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


func snapshot(layer: TileMapLayer) -> Dictionary:
	var cells := {}
	for cell in layer.get_used_cells():
		cells[cell] = [layer.get_cell_source_id(cell), layer.get_cell_atlas_coords(cell), layer.get_cell_alternative_tile(cell)]
	return cells


func set_time(day: int, hour: int) -> void:
	GameTime.day = day
	GameTime.total_day = day
	GameTime.hour = hour
	GameTime.minute = 0
	GameTime.time_changed.emit(day,hour,0)


func run_tests() -> void:
	var tiles := load(TILESET_PATH) as TileSet
	check(tiles != null and tiles.tile_size == Vector2i(32,32), "Building tiles are 32x32")
	var atlas := tiles.get_source(0) as TileSetAtlasSource
	check(atlas.get_tiles_count() == 88 and atlas.texture.get_size() == Vector2(256,352), "88 original building modules")
	check(tiles.get_physics_layers_count() == 0, "Art atlas has no extra collisions")
	var template := load(CABIN_PATH).instantiate() as CabinArt
	check(template.get_child_count() == LAYERS.size(), "Six independently editable layers in the actual scene")
	for i in range(LAYERS.size()):
		var layer := template.get_node(LAYERS[i]) as TileMapLayer
		check(layer.get_used_cells().size() == COUNTS[i], LAYERS[i] + " contains committed cells")
		check(layer.position == Vector2(-128,-104), LAYERS[i] + " aligned with original house footprint")
		check(not layer.collision_enabled and not layer.navigation_enabled and not layer.occlusion_enabled, LAYERS[i] + " visual only")
		check(layer.tile_set == tiles, LAYERS[i] + " shared TileSet")
		for cell in layer.get_used_cells():
			check(layer.get_cell_tile_data(cell) != null, "Valid authored atlas ID")
	template.free()

	var world := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	add_child(world)
	await get_tree().process_frame
	var house := world.get_node("House") as FarmHouse
	var art: Array[CabinArt] = [house.get_node("Exterior/CabinArt")]
	for node_name in ["TradingHouse", "AssemblyHouse", "Smithy"]:
		var building := world.get_node("Village/" + node_name)
		art.append(building.get_node("CabinArt"))
		check(art[-1].roof_tint == building.roof_color, node_name + " preserves its roof color")
		check(building.get_node("CollisionShape2D").shape.size == Vector2(156,122), node_name + " original collision")
		check(building.get_node("Sign").text == building.building_name, node_name + " label preserved")
	check(art[1].wall_tint != art[2].wall_tint and art[2].wall_tint != art[3].wall_tint, "Distinct village palettes")
	check(art[0].scene_file_path == CABIN_PATH and art[1].scene_file_path == CABIN_PATH, "Farmhouse and landhandel share default scene")
	check(art[2].get_node("Walls").get_cell_atlas_coords(Vector2i(3,4)) == Vector2i(3,7), "Grendehus uses plank cladding")
	check(art[3].get_node("Fixtures").get_cell_atlas_coords(Vector2i(2,0)) == Vector2i(6,8), "Smithy has second chimney")
	check(art[3].get_node("WindowGlow").get_used_cells().size() == 4, "Smithy has one window")
	check(house.get_node("Door").position == Vector2(0,82), "Farm door unchanged")
	check(house.get_node("Door/CollisionShape2D").shape.size == Vector2(44,16), "Original farmhouse door collision")
	check(house.inside_spawn.position == Vector2(0,42) and house.outside_spawn.position == Vector2(0,120), "Original entrance and exit coordinates")

	var initial := []
	for cabin in art:
		check(cabin.scene_file_path.begins_with("res://scenes/world/buildings/"), "Uses stored modular exterior scene")
		var cells := {}
		for name in LAYERS:
			var layer := cabin.get_node(name) as TileMapLayer
			cells[name] = snapshot(layer)
			check(layer.tile_set == tiles, "All houses share exact same resource")
		initial.append(cells)

	# An edit to one instance must survive time changes but not affect other
	# cabins (TileSet shared, cell layouts independent).
	var farm_walls := art[0].get_node("Walls") as TileMapLayer
	farm_walls.set_cell(Vector2i(3,4),0,Vector2i(3,7))
	initial[0]["Walls"] = snapshot(farm_walls)
	check(art[1].get_node("Walls").get_cell_atlas_coords(Vector2i(3,4)) == Vector2i(3,6), "Edited instance does not mutate other houses")

	for season_index in range(4):
		var day := season_index * GameTime.days_per_season + 1
		set_time(day,12)
		for cabin in art:
			check(cabin.get_node("Snow").visible == (season_index == 3), "Snow only in winter")
			check(not cabin.get_node("WindowGlow").visible and not cabin.window_lit, "Daylight windows unlit")
			check(cabin.get_node("Roof").modulate == cabin.roof_tint and cabin.get_node("Walls").modulate == cabin.wall_tint, "Palette preserved in each season")
		HouseClimate.fuel_minutes = 0
		set_time(day,20)
		check(not art[0].window_lit and not art[0].get_node("WindowGlow").visible, "Cold farmhouse windows stay unlit at night")
		for cabin in art.slice(1):
			check(cabin.window_lit and cabin.get_node("WindowGlow").visible, "Village windows glow at night")
		HouseClimate.fuel_minutes = 60
		HouseClimate.stove_changed.emit(60)
		check(art[0].window_lit and art[0].get_node("WindowGlow").visible, "Lighting stove immediately lights farmhouse")
		HouseClimate.fuel_minutes = 0
		HouseClimate.stove_changed.emit(0)
		check(not art[0].window_lit and not art[0].get_node("WindowGlow").visible, "Stove extinguishing immediately darkens farmhouse")
		for j in range(art.size()):
			for name in LAYERS:
				check(snapshot(art[j].get_node(name)) == initial[j][name], "Stored cells survive seasons and lighting")

	world.player.global_position = house.outside_spawn.global_position
	check(house.toggle_door() and HouseClimate.player_inside, "Actual farmhouse entry works")
	check(not house.exterior.visible and house.interior.visible, "Exterior TileMaps hide indoors")
	check(world.player.global_position == house.inside_spawn.global_position, "Original inside spawn")
	check(house.toggle_door() and not HouseClimate.player_inside, "Actual farmhouse exit works")
	check(house.exterior.visible and not house.interior.visible, "Exterior TileMaps return outside")
	check(world.player.global_position == house.outside_spawn.global_position, "Original outside spawn")
	world.free()

	print("BUILDING TILE TESTS: %d/%d passed" % [checks-failures, checks])
	get_tree().quit(0 if failures == 0 else 1)
