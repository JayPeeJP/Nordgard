extends Node

var checks := 0
var failures := 0
var world: FarmWorld


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func set_calendar(day: int, hour: int) -> void:
	GameTime.day = day
	GameTime.total_day = day
	GameTime.hour = hour
	GameTime.minute = 0
	GameTime.time_changed.emit(day, hour, 0)


func set_weather(kind: String) -> void:
	Weather.current_weather = kind
	Weather.weather_changed.emit(kind, Weather.current_temperature)


func run_tests() -> void:
	get_window().size = Vector2i(1152, 648)
	world = load(SaveManager.FARM_PATH).instantiate()
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	await get_tree().process_frame
	var farm_terrain: SeasonalTerrain = world.get_node("Terrain")
	var village_terrain: SeasonalTerrain = world.get_node("Village/Terrain")
	var wild_terrain: SeasonalTerrain = world.get_node("Wilderness/Terrain")
	var house_art: CabinArt = world.get_node("House/Exterior/CabinArt")
	var village_art: CabinArt = world.get_node("Village/TradingHouse/CabinArt")
	var tree = world.get_node("Tree/Sprite2D")
	var atmosphere: WorldAtmosphere = world.get_node("Atmosphere")
	var player = world.player
	check(farm_terrain.map_kind == "farm" and village_terrain.map_kind == "village" and wild_terrain.map_kind == "wilderness", "Three original map backgrounds")
	check(world.get_node("House/Exterior").visible and not world.get_node("House/Interior").visible, "Original house visibility preserved")
	check(player.sprite.texture.resource_path == "res://assets/characters/player.png" and player.sprite.hframes == 2 and player.sprite.vframes == 2, "Original four-direction player artwork kept")
	for i in range(4):
		set_calendar(i * GameTime.days_per_season + 1, 12)
		await get_tree().process_frame
		await get_tree().process_frame
		var season := GameTime.seasons[i]
		check(farm_terrain.rendered_season == season and village_terrain.rendered_season == season and wild_terrain.rendered_season == season, "All maps refresh " + season)
		check(house_art.rendered_season == season and village_art.rendered_season == season, "Buildings refresh " + season)
		check(tree.rendered_season == season and (tree.texture == null) == (season == "Vinter"), "Existing tree art transforms for " + season)
	# Same two seed calls prove decorative drawing does not advance the
	# simulation's global random stream. Runtime TileSet swapping does not use RNG.
	seed(8431)
	var expected := randi()
	seed(8431)
	set_calendar(1, 12)
	await get_tree().process_frame
	await get_tree().process_frame
	check(randi() == expected, "TileSet swap leaves simulation RNG unchanged")
	set_weather("Klart")
	check(atmosphere.light_tint == Color.WHITE and atmosphere.precipitation_count == 0, "Clear daylight")
	set_calendar(1, 0)
	check(atmosphere.light_tint != Color.WHITE and atmosphere.light.color == atmosphere.light_tint and village_art.window_lit, "Night tint and window lighting")
	set_calendar(1, 6)
	check(atmosphere.light_tint == WorldAtmosphere.DUSK, "Spring sunrise transition")
	set_calendar(29, 7)
	check(atmosphere.light_tint == Color.WHITE, "Summer dawn earlier")
	set_calendar(85, 7)
	check(atmosphere.light_tint == WorldAtmosphere.DUSK, "Winter dawn later")
	for kind in ["Regn", "Storm", "Snø", "Snøstorm", "Overskyet", "Klart"]:
		set_weather(kind)
		await get_tree().process_frame
		var wet: bool = kind in ["Regn", "Storm", "Snø", "Snøstorm"]
		check((atmosphere.precipitation_count > 0) == wet and atmosphere.snowing == (kind in ["Snø", "Snøstorm"]), "Visual weather switches to " + kind)
	set_weather("Snøstorm")
	HouseClimate.set_player_inside(true)
	check(atmosphere.sheltered and atmosphere.precipitation_count == 0 and world.get_node("House/Interior").visible, "No outdoor precipitation indoors")
	HouseClimate.set_player_inside(false)
	check(atmosphere.precipitation_count == 180 and world.get_node("House/Exterior").visible, "Snowstorm resumes when leaving")
	world.restore_location(FarmWorld.VILLAGE, Vector2(350, 482))
	check(atmosphere.position == FarmWorld.VILLAGE_ORIGIN and world.map_camera.position == FarmWorld.VILLAGE_ORIGIN, "Weather overlay follows village camera")
	world.restore_location(FarmWorld.WILDERNESS, Vector2(350, 330))
	check(atmosphere.position == FarmWorld.WILDERNESS_ORIGIN, "Weather overlay follows wilderness camera")
	world.restore_location(FarmWorld.FARM, Vector2(100, 120))
	# Exercise actual WASD actions through the player's physics step.
	Input.action_press("move_right")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(player.sprite.frame == 1 and player.walking_visual, "Moving right uses right-facing art")
	Input.action_release("move_right")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(player.sprite.frame == 1 and not player.walking_visual and player.sprite.position == Vector2.ZERO, "Idle stops bob and retains facing")
	for pair in [[Vector2.LEFT, 2], [Vector2.UP, 3], [Vector2.DOWN, 0]]:
		player.update_movement_visual(pair[0], true, 0.08)
		check(player.sprite.frame == pair[1] and player.sprite.position.y < 0.0, "Directional movement frames and bob")
	player.update_movement_visual(Vector2.ZERO, false, 0.0)
	# Show all eight states for all crop types without changing gameplay
	# state transitions or consuming seeds from the inventory.
	for kind in ["potato", "carrot", "oats"]:
		var scene: PackedScene = load("res://scenes/objects/" + kind + "_crop.tscn")
		var crop := scene.instantiate() as Crop
		world.add_child(crop)
		crop.position = Vector2(500, 233)
		check(crop.scale == Vector2.ONE and crop.get_node_or_null("Sprite2D") == null, "Crop uses native world-sized original artwork: " + kind)
		for state in range(Crop.State.size()):
			crop.state = state as Crop.State
			crop.update_visual()
			await get_tree().process_frame
			check(int(crop.state) == state and crop.modulate == Color.WHITE, "Art preserves " + kind + " " + str(Crop.State.keys()[state]))
		crop.queue_free()
		await get_tree().process_frame
	var before := JSON.stringify(SaveManager.capture_state(world), "", true)
	player.update_movement_visual(Vector2.LEFT, true, 0.1)
	atmosphere.phase += 4.0
	await get_tree().process_frame
	check(JSON.stringify(SaveManager.capture_state(world), "", true) == before, "Visual animation does not enter saves or alter simulation")
	print("VISUAL TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
