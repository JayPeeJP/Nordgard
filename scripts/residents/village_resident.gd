class_name VillageResident
extends StaticBody2D

signal interaction_requested(profile: ResidentProfile, activity: String)

enum Activity { AWAY, WORK, BREAK, EVENING, WALKING }

const INTERACTION_REACH := 55.0
const MORNING_START := 6 * 60 + 30
const WORK_START := 7 * 60
const BREAK_WALK := 11 * 60 + 30
const BREAK_START := 12 * 60
const BREAK_END := 12 * 60 + 30
const AFTERNOON_START := 13 * 60
const WORK_END := 17 * 60
const EVENING_START := 17 * 60 + 30
const NIGHT_START := 21 * 60

@export var profile: ResidentProfile
@export var work_spot: Marker2D
@export var break_spot: Marker2D
@export var evening_spot: Marker2D

var activity: Activity = Activity.AWAY
var _configured := false
var alive := true

@onready var name_label: Label = $NameLabel
@onready var clothing: Polygon2D = $Coat
@onready var hair: Polygon2D = $Hair


func _ready() -> void:
	_configured = profile != null and not profile.resident_id.is_empty() and is_instance_valid(work_spot) and is_instance_valid(break_spot) and is_instance_valid(evening_spot)
	if not _configured:
		_set_presence(false)
		push_warning("Resident missing profile or routine markers: " + name)
		return
	name_label.text = profile.display_name
	clothing.color = profile.clothing_color
	hair.color = profile.hair_color
	GameTime.time_changed.connect(_on_time_changed)
	_on_time_changed(GameTime.day, GameTime.hour, GameTime.minute)


func _on_time_changed(_day: int, hour: int, minute: int) -> void:
	if not _configured:
		return
	if not alive:
		activity = Activity.AWAY
		_set_presence(false)
		return

	# Derive the routine entirely from the shared calendar, not real seconds.
	# Loading a save, skipping time and sleeping therefore reconstruct the
	# same location without serializing NPCs or accumulating movement error.
	var now := hour * 60 + minute
	var target: Vector2
	if now < MORNING_START or now >= NIGHT_START:
		activity = Activity.AWAY
		_set_presence(false)
		return
	elif now < WORK_START:
		activity = Activity.WALKING
		target = _walk(evening_spot, work_spot, now, MORNING_START, WORK_START)
	elif now < BREAK_WALK:
		activity = Activity.WORK
		target = work_spot.global_position
	elif now < BREAK_START:
		activity = Activity.WALKING
		target = _walk(work_spot, break_spot, now, BREAK_WALK, BREAK_START)
	elif now < BREAK_END:
		activity = Activity.BREAK
		target = break_spot.global_position
	elif now < AFTERNOON_START:
		activity = Activity.WALKING
		target = _walk(break_spot, work_spot, now, BREAK_END, AFTERNOON_START)
	elif now < WORK_END:
		activity = Activity.WORK
		target = work_spot.global_position
	elif now < EVENING_START:
		activity = Activity.WALKING
		target = _walk(work_spot, evening_spot, now, WORK_END, EVENING_START)
	else:
		activity = Activity.EVENING
		target = evening_spot.global_position

	_set_presence(true)
	if global_position != target:
		global_position = target


func _walk(from: Marker2D, to: Marker2D, now: int, start: int, finish: int) -> Vector2:
	var fraction := clampf(float(now - start) / float(finish - start), 0.0, 1.0)
	return from.global_position.lerp(to.global_position, fraction)


func _set_presence(present: bool) -> void:
	# Layer 4 matches the player's interaction sensor, but not their movement
	# mask. Residents cannot block the player or be targeted while away.
	visible = present
	collision_layer = 4 if present else 0


func activity_text() -> String:
	match activity:
		Activity.WORK:
			return "På jobb"
		Activity.BREAK:
			return "Tar pause"
		Activity.EVENING:
			return "Fritid"
		Activity.WALKING:
			return "På vei"
		_:
			return "Har trukket seg tilbake"


func can_use() -> bool:
	if not _configured or not alive or activity == Activity.AWAY or SurvivalFailure.dead or PlayerRest.is_resting() or HouseClimate.player_inside:
		return false
	var world := get_tree().current_scene as FarmWorld
	return world != null and world.location == FarmWorld.VILLAGE and world.is_in_active_map(global_position) and world.player.global_position.distance_to(global_position) <= INTERACTION_REACH


func interact() -> void:
	if can_use():
		interaction_requested.emit(profile, activity_text())


func set_alive(value: bool) -> void:
	if alive == value:
		return
	alive = value
	_on_time_changed(GameTime.day, GameTime.hour, GameTime.minute)
