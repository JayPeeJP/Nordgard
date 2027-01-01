extends CharacterBody2D

@export var speed: float = 200.0

@onready var interaction_area: Area2D = $InteractionArea


func _physics_process(_delta: float) -> void:
	if SurvivalFailure.dead or PlayerRest.is_resting():
		velocity = Vector2.ZERO
		return
	var direction := Input.get_vector(
		"move_left",
		"move_right",
		"move_up",
		"move_down"
	)

	velocity = direction * speed * PlayerRest.get_speed_multiplier()
	move_and_slide()
	var world := get_parent() as FarmWorld
	if world != null:
		world.constrain_player()


func _unhandled_input(event: InputEvent) -> void:
	if SurvivalFailure.dead or PlayerRest.is_resting():
		if event.is_action_pressed("interact") or event.is_action_pressed("eat_food"):
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("eat_food"):
		get_viewport().set_input_as_handled()
		PlayerVitals.eat_selected_food()


func interact() -> void:
	if SurvivalFailure.dead or PlayerRest.is_resting():
		return
	var nearest_item: WorldItem = null
	var nearest_target: Node2D = null
	var blocked_item: WorldItem = null
	var item_distance := INF
	var target_distance := INF
	var blocked_distance := INF

	var world := get_parent() as FarmWorld
	for body in interaction_area.get_overlapping_bodies():
		if body == self or body.is_queued_for_deletion():
			continue
		if world != null and not world.is_in_active_map(body.global_position):
			continue
		if (body is FoodStorageStation or body is PreservationStation or body is BedStation or body is VillageResident or body is BuildPiece or body is WildSite) and not body.can_use():
			continue
		var distance := global_position.distance_squared_to(body.global_position)

		if body is WorldItem:
			if body.item_data == null or body.amount <= 0:
				continue
			if Inventory.get_available_capacity(body.item_data.item_id) > 0:
				if distance < item_distance:
					nearest_item = body
					item_distance = distance
			elif distance < blocked_distance:
				blocked_item = body
				blocked_distance = distance
		elif body.has_method("interact") or body.has_method("take_hit"):
			if distance < target_distance:
				nearest_target = body
				target_distance = distance

	# Items retain priority when they can actually be picked up.
	if nearest_item != null:
		nearest_item.interact()
	elif nearest_target != null:
		if nearest_target.has_method("interact"):
			nearest_target.call("interact")
		else:
			nearest_target.call("take_hit")
	elif blocked_item != null:
		blocked_item.interact()
