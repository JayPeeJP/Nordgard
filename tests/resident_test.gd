extends Node

var checks := 0
var failures := 0
var world: FarmWorld
var residents: Array[VillageResident] = []
var test_path := "user://resident_test_%s.json" % Time.get_ticks_usec()
var interacted: Array[String] = []


func _ready() -> void:
	GameTime.set_process(false)
	call_deferred("run_tests")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)


func refresh_nodes() -> void:
	world = get_tree().current_scene as FarmWorld
	residents.clear()
	for child in world.get_node("Village/Residents").get_children():
		if child is VillageResident:
			residents.append(child)
			child.interaction_requested.connect(_on_interaction)


func _on_interaction(profile: ResidentProfile, _activity: String) -> void:
	interacted.append(profile.resident_id)


func set_clock(hour: int, minute: int) -> void:
	GameTime.hour = hour
	GameTime.minute = minute
	GameTime.time_changed.emit(GameTime.day, hour, minute)


func settle() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func press_e() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	event = InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = false
	Input.parse_input_event(event)
	await settle()


func all_at(expected: VillageResident.Activity, spot: String) -> bool:
	for resident in residents:
		if resident.activity != expected or not resident.visible or resident.collision_layer != 4 or not resident.global_position.is_equal_approx(resident.get(spot).global_position):
			return false
	return true


func all_away() -> bool:
	for resident in residents:
		if resident.activity != VillageResident.Activity.AWAY or resident.visible or resident.collision_layer != 0 or resident.can_use():
			return false
	return true


func snapshot_positions() -> Array[Vector2]:
	var positions: Array[Vector2] = []
	for resident in residents:
		positions.append(resident.global_position)
	return positions


func run_tests() -> void:
	var farm := load(SaveManager.FARM_PATH).instantiate() as FarmWorld
	get_tree().root.add_child(farm)
	get_tree().current_scene = farm
	refresh_nodes()
	await settle()

	check(residents.size() == 3, "Three resident instances")
	var ids: Array[String] = []
	for resident in residents:
		ids.append(resident.profile.resident_id)
		check(not resident.profile.occupation.is_empty() and not resident.profile.personality.is_empty() and not resident.profile.greeting.is_empty(), "Profile contains occupation, personality and greeting")
		check(resident.name_label.text == resident.profile.display_name and resident.clothing.color == resident.profile.clothing_color and resident.hair.color == resident.profile.hair_color, "Visuals use resident data")
		check(not resident.can_use(), "Resident cannot be used from farm")
		resident.interact()
	check(ids == ["ingeborg", "olav", "sigrid"] and interacted.is_empty(), "Stable unique IDs and no remote interaction")
	check(all_at(VillageResident.Activity.WORK, "work_spot"), "At work at initial 08:00")

	# Editing a building's transform in village.tscn moves its work marker.
	var trading := world.get_node("Village/TradingHouse") as Node2D
	var original_building_position := trading.position
	trading.position += Vector2(25, 12)
	set_clock(8, 1)
	check(residents[0].global_position.is_equal_approx(trading.get_node("WorkSpot").global_position), "Work spot follows its building")
	trading.position = original_building_position
	set_clock(8, 2)

	var gate := world.get_node("VillageGate") as Node2D
	world.player.global_position = gate.global_position + Vector2(0, 31)
	await settle()
	await press_e()
	check(world.location == FarmWorld.VILLAGE, "Real E enters village")
	var positions := snapshot_positions()
	for i in range(residents.size()):
		var resident := residents[i]
		world.player.global_position = resident.global_position + Vector2(0, 28)
		await settle()
		check(resident.can_use(), "Nearby resident can be interacted with")
		await press_e()
		check(interacted.size() == i + 1 and interacted[-1] == ids[i], "Real E selects resident " + ids[i])
		check(world.hud.resident_dialogue.visible and world.hud.resident_dialogue.title_label.text.contains(resident.profile.display_name) and world.hud.resident_dialogue.title_label.text.contains(resident.profile.occupation) and world.hud.resident_dialogue.speech.text.begins_with(resident.profile.greeting), "HUD feedback for " + ids[i])
		world.hud.close_resident_dialogue()
	check(snapshot_positions() == positions, "Conversation does not disturb routine")
	var resident := residents[0]
	world.player.global_position = resident.global_position + Vector2(-40, 0)
	await settle()
	var collision := world.player.move_and_collide(Vector2(80, 0))
	check(collision == null, "Resident interaction collider does not block player movement")

	world.hud.close_resident_dialogue()
	world.player.global_position = FarmWorld.VILLAGE_ORIGIN + Vector2(300, 340)
	await settle()
	await press_e()
	check(interacted.size() == 3 and not world.hud.resident_dialogue.visible, "No interaction at a distance")

	# Clock changes drive paths, movement, pauses and overnight absence.
	set_clock(11, 30)
	check(residents[0].activity == VillageResident.Activity.WALKING and residents[0].global_position.is_equal_approx(residents[0].work_spot.global_position), "Walk to midday break starts at work")
	set_clock(11, 45)
	for person in residents:
		check(person.activity == VillageResident.Activity.WALKING and person.global_position.is_equal_approx(person.work_spot.global_position.lerp(person.break_spot.global_position, 0.5)), "Halfway to break: " + person.profile.resident_id)
	set_clock(11, 59)
	GameTime.advance_minute()
	check(all_at(VillageResident.Activity.BREAK, "break_spot"), "Real minute transition to noon break")
	set_clock(12, 45)
	for person in residents:
		check(person.activity == VillageResident.Activity.WALKING and person.global_position.is_equal_approx(person.break_spot.global_position.lerp(person.work_spot.global_position, 0.5)), "Returning from break")
	set_clock(13, 0)
	check(all_at(VillageResident.Activity.WORK, "work_spot"), "Afternoon work")
	set_clock(17, 15)
	for person in residents:
		check(person.activity == VillageResident.Activity.WALKING and person.global_position.is_equal_approx(person.work_spot.global_position.lerp(person.evening_spot.global_position, 0.5)), "Walking to evening spot")

	# NPC positions derived from time; v12 fields need not change.
	var before_save_positions := snapshot_positions()
	world.player.global_position = FarmWorld.VILLAGE_ORIGIN + Vector2(350, 422)
	var saved := SaveManager.capture_state(world)
	check(saved["version"] == SaveManager.SAVE_VERSION and not saved.has("residents") and saved.has("village_social"), "Routine has no independent mutable save state")
	check(SaveManager.save_game(test_path), "Save during residents' evening walk")
	set_clock(18, 0)
	check(all_at(VillageResident.Activity.EVENING, "evening_spot"), "Evening leisure")
	var return_gate := world.get_node("Village/FarmGate") as Node2D
	world.player.global_position = return_gate.global_position + Vector2(0, 31)
	await settle()
	await press_e()
	check(world.location == FarmWorld.FARM and not world.hud.resident_dialogue.visible, "Return to farm clears village feedback")
	set_clock(20, 59)
	GameTime.advance_minute()
	check(all_away(), "Residents withdraw at 21:00 even while player is away")
	set_clock(23, 59)
	GameTime.advance_minute()
	check(GameTime.hour == 0 and all_away(), "Midnight remains away")
	set_clock(6, 29)
	GameTime.advance_minute()
	check(residents[0].activity == VillageResident.Activity.WALKING and residents[0].visible and residents[0].global_position.is_equal_approx(residents[0].evening_spot.global_position), "Morning starts at 06:30")
	set_clock(7, 0)
	check(all_at(VillageResident.Activity.WORK, "work_spot"), "Next day morning work")
	check(await SaveManager.load_game(test_path), "Reload saved village state")
	refresh_nodes()
	await settle()
	check(world.location == FarmWorld.VILLAGE and GameTime.hour == 17 and GameTime.minute == 15 and snapshot_positions() == before_save_positions, "Loading reconstructs walking positions and time exactly")
	check(JSON.stringify(saved, "", true) == JSON.stringify(SaveManager.capture_state(world), "", true), "Entire v16 save round-trip unchanged")
	set_clock(22, 0)
	check(all_away(), "Night absence after reload")
	world.player.global_position = residents[0].global_position
	await settle()
	world.hud.close_resident_dialogue()
	var count := interacted.size()
	await press_e()
	residents[0].interact()
	check(count == interacted.size() and not world.hud.resident_dialogue.visible, "Away resident cannot be interacted with even at last position")
	set_clock(8, 0)
	world.player.global_position = residents[0].global_position
	await settle()
	SurvivalFailure.dead = true
	residents[0].interact()
	check(count == interacted.size(), "Dead player cannot interact")
	SurvivalFailure.dead = false
	check(await SaveManager.start_new_game(), "New game with NPCs")
	refresh_nodes()
	check(world.location == FarmWorld.FARM and GameTime.hour == 8 and all_at(VillageResident.Activity.WORK, "work_spot"), "New game reinitializes deterministic routines")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path + suffix))
	print("RESIDENT TESTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
