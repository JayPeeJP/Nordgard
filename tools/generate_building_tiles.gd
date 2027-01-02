extends SceneTree

# Only authoring: normal play uses the stored TileSet and painted scene.
# Never overwrites existing cabin scene unless the user explicitly deletes it.
const TILESET_PATH := "res://data/tilesets/nordgard_buildings.tres"
const CABIN_PATH := "res://scenes/world/buildings/"
const STYLES := ["cabin", "assembly", "smithy"]
const ORIGIN := Vector2(-128, -104)


func _initialize() -> void:
	call_deferred("_generate")


func _generate() -> void:
	var texture := load("res://assets/tiles/nordgard_buildings.png") as Texture2D
	if texture == null:
		push_error("Import the exterior PNG before generating the TileSet")
		quit(1)
		return
	var tiles := TileSet.new()
	tiles.resource_name = "Nordgard – laft, tak, vinduer og dører"
	tiles.tile_size = Vector2i(32,32)
	var atlas := TileSetAtlasSource.new()
	atlas.resource_name = "Modulære hus"
	atlas.texture = texture
	atlas.texture_region_size = Vector2i(32,32)
	tiles.add_source(atlas,0)
	for y in range(11):
		for x in range(8):
			atlas.create_tile(Vector2i(x,y))
	if ResourceSaver.save(tiles,TILESET_PATH) != OK:
		quit(1)
		return
	tiles.take_over_path(TILESET_PATH)
	if "--init-cabin" not in OS.get_cmdline_user_args():
		print("TileSet saved; existing cabin layouts untouched")
		quit()
		return
	for style: String in STYLES:
		var path := CABIN_PATH + style + "_exterior.tscn"
		if FileAccess.file_exists(path):
			print("Keeping existing painted exterior: ", path)
			continue
		if not _make_cabin(tiles, style, path):
			quit(1)
			return
	quit()


func _make_cabin(tiles: TileSet, style: String, path: String) -> bool:
	var root := Node2D.new()
	root.name = "CabinArt"
	root.set_script(load("res://scripts/visuals/cabin_art.gd"))
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var walls := _layer(root, "Walls", tiles)
	walls.modulate = Color("#795035")
	if style == "assembly":
		walls.modulate = Color("#746654")
	elif style == "smithy":
		walls.modulate = Color("#8b5b3f")
	root.set("wall_tint", walls.modulate)
	var roof := _layer(root, "Roof", tiles)
	roof.modulate = Color("#69794d")
	if style == "assembly":
		roof.modulate = Color(0.33,0.39,0.38)
	elif style == "smithy":
		roof.modulate = Color(0.43,0.26,0.20)
	root.set("roof_tint", roof.modulate)
	var snow := _layer(root, "Snow", tiles)
	snow.visible = false
	var trim := _layer(root, "Trim", tiles)
	var fixtures := _layer(root, "Fixtures", tiles)
	var windows := _layer(root, "WindowGlow", tiles)
	windows.visible = false
	for x in range(8):
		for y in [4,5]:
			walls.set_cell(Vector2i(x,y),0,Vector2i(x,7 if style == "assembly" else 6))
		for y in range(4):
			var variant := 0 if y == 0 else (2 if y == 3 else 1)
			roof.set_cell(Vector2i(x,y),0,Vector2i(x,variant))
			snow.set_cell(Vector2i(x,y),0,Vector2i(x,variant+3))
		trim.set_cell(Vector2i(x,5),0,Vector2i(0 if x == 0 else (2 if x == 7 else 1),8))
		trim.set_cell(Vector2i(x,4),0,Vector2i(3 if x == 0 else (5 if x == 7 else 4),8))
	var window_bases: Array[Vector2i] = [Vector2i(1,4)]
	if style != "smithy":
		window_bases.append(Vector2i(5,4))
	for base in window_bases:
		for i in range(4):
			var cell: Vector2i = base + Vector2i(i%2,floori(i/2.0))
			fixtures.set_cell(cell,0,Vector2i(i,9))
			windows.set_cell(cell,0,Vector2i(i+4,9))
	for i in range(4):
		fixtures.set_cell(Vector2i(3+i%2,4+floori(i/2.0)),0,Vector2i(i,10))
	fixtures.set_cell(Vector2i(5,0),0,Vector2i(6,8))
	fixtures.set_cell(Vector2i(5,1),0,Vector2i(7,8))
	if style == "smithy":
		# A second chimney and workshop vent distinguish the smithy.
		fixtures.set_cell(Vector2i(2,0),0,Vector2i(6,8))
		fixtures.set_cell(Vector2i(2,1),0,Vector2i(7,8))
		fixtures.set_cell(Vector2i(6,5),0,Vector2i(6,10))
	var packed := PackedScene.new()
	var ok := packed.pack(root) == OK and ResourceSaver.save(packed,path) == OK
	root.free()
	print("Saved modular cabin scene: ", path, " ", ok)
	return ok


func _layer(root: Node2D, name: String, tiles: TileSet) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = name
	layer.position = ORIGIN
	layer.tile_set = tiles
	layer.collision_enabled = false
	layer.navigation_enabled = false
	layer.occlusion_enabled = false
	root.add_child(layer)
	layer.owner = root
	return layer
