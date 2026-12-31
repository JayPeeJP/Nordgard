extends Node

signal state_changed

var dead: bool = false
var cause: String = ""


func _ready() -> void:
	PlayerVitals.died.connect(_on_died)


func _on_died(reason: String) -> void:
	var farm := get_tree().current_scene
	if dead or farm == null or farm.scene_file_path != "res://scenes/world/farm.tscn":
		return
	dead = true
	cause = reason
	# Stop further minutes (including rapid test time), without pausing
	# Godot's UI or scene loading. The terminal minute finishes normally.
	GameTime.set_death_time(true)
	GameTime.set_test_time(false)
	PlayerRest.cancel()
	var player := farm.get_node_or_null("Player") as CharacterBody2D
	if player != null:
		player.velocity = Vector2.ZERO
	state_changed.emit()
	print("Spilleren døde: ", cause)


# Only the save manager calls this after successfully replacing the farm.
func clear() -> void:
	dead = false
	cause = ""
	GameTime.set_death_time(false)
	state_changed.emit()
