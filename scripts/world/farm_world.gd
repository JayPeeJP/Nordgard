class_name FarmWorld
extends Node2D

# The farm, village and wilderness live in one persistent scene tree. Local map
# coordinates are independent of their rendering offsets.
const FARM := "farm"
const VILLAGE := "village"
const WILDERNESS := "wilderness"
const WILDERNESS_ORIGIN := Vector2(8192, 0)
const VILLAGE_ORIGIN := Vector2(4096, 0)
const MAP_BOUNDS := Rect2(18, 18, 1116, 574)
const GATE_REACH := 62.0

var location: String = FARM

@onready var player: CharacterBody2D = $Player
@onready var map_camera: Camera2D = $MapCamera
@onready var hud: Control = $UI/ScreenUI/HUD


func _ready() -> void:
	for resident in $Village/Residents.get_children():
		if resident.has_signal("interaction_requested"):
			resident.interaction_requested.connect(_on_resident_interaction.bind(resident))
			resident.set_alive(VillageLife.is_alive(resident.profile.resident_id))
	VillageLife.life_changed.connect(_on_life_changed)
	$Construction.storage_changed.connect(hud.update_reserves)
	$Construction.livestock_changed.connect(hud.update_livestock_summary.bind($Construction))
	hud.update_livestock_summary($Construction)
	_apply_view()


func _on_life_changed(id: String) -> void:
	for resident in $Village/Residents.get_children():
		if resident.has_method("set_alive") and resident.profile.resident_id == id:
			resident.set_alive(VillageLife.is_alive(id))


func _on_resident_interaction(_profile: ResidentProfile, _activity: String, resident: Node) -> void:
	if location == VILLAGE:
		hud.call("open_resident_dialogue", resident)


static func valid_location(value: Variant) -> bool:
	return value is String and value in [FARM, VILLAGE, WILDERNESS]


static func map_origin(map_id: String) -> Vector2:
	match map_id:
		VILLAGE: return VILLAGE_ORIGIN
		WILDERNESS: return WILDERNESS_ORIGIN
	return Vector2.ZERO


static func valid_local_position(pos: Vector2) -> bool:
	return MAP_BOUNDS.has_point(pos)


func local_player_position() -> Vector2:
	return player.global_position - map_origin(location)


func is_in_active_map(point: Vector2) -> bool:
	# Gate and interaction shapes may extend just beyond the walkable
	# rectangle; use the full map extent for proximity filtering.
	return Rect2(Vector2.ZERO, Vector2(1152, 648)).has_point(point - map_origin(location))


func constrain_player() -> void:
	var origin := map_origin(location)
	var before := player.global_position
	player.global_position = before.clamp(origin + MAP_BOUNDS.position, origin + MAP_BOUNDS.end - Vector2.ONE)
	if player.global_position.x != before.x:
		player.velocity.x = 0.0
	if player.global_position.y != before.y:
		player.velocity.y = 0.0


func try_travel(gate: Node2D) -> bool:
	if SurvivalFailure.dead or PlayerRest.is_resting() or HouseClimate.player_inside:
		return false
	if gate == null or player.global_position.distance_to(gate.global_position) > GATE_REACH:
		return false
	if location == FARM and gate == $VillageGate:
		restore_location(VILLAGE, $Village/Arrival.position)
	elif location == FARM and gate == $WildernessGate:
		restore_location(WILDERNESS, $Wilderness/Arrival.position)
	elif location == VILLAGE and gate == $Village/FarmGate:
		restore_location(FARM, $FarmArrival.position)
	elif location == WILDERNESS and gate == $Wilderness/FarmGate:
		restore_location(FARM, $WildernessReturn.position)
	else:
		return false
	return true


# Only travel and the validated save loader move the player between maps.
# Position is map-local, so saves never depend on a map's world offset.
func restore_location(map_id: String, local_position: Vector2) -> void:
	if not valid_location(map_id):
		return
	location = map_id
	# Old saves can predate the river and forest. Only relocate when the
	# restored footprint actually overlaps one of the new obstacles.
	if location == WILDERNESS:
		var terrain := $Wilderness/Terrain as SeasonalTerrain
		if terrain.nature_blocks_rect(BuildCatalog.player_rect(local_position)):
			local_position = $Wilderness/Arrival.position
	player.global_position = map_origin(location) + local_position
	player.velocity = Vector2.ZERO
	constrain_player()
	_apply_view()


func _apply_view() -> void:
	map_camera.position = map_origin(location)
	$Atmosphere.position = map_origin(location)
	map_camera.make_current()
	map_camera.force_update_scroll()
	hud.call("update_map", location)
	hud.call("close_resident_dialogue")
	hud.village_overview.close_panel()
	hud.skills_panel.close_panel()
	hud.livestock_panel.close_panel()
	hud.chest_panel.close_panel()
	$Construction.cancel()
