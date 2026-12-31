class_name WorldItem
extends StaticBody2D

@export var item_data: ItemData
@export var amount: int = 1
@export var world_icon_size: float = 24.0

var contents: InventorySlot

@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	if contents == null:
		contents = InventorySlot.new(item_data, amount)
	update_visual()
	GameTime.minute_advanced.connect(_age_food)


func interact() -> void:
	if is_queued_for_deletion() or amount <= 0:
		return
	if item_data == null:
		print("WorldItem mangler ItemData.")
		return

	var remaining := Inventory.add_item(
		item_data.item_id,
		amount,
		contents.peek_batches(amount)
	)

	var picked_up := amount - remaining

	if picked_up > 0:
		print(
			"Plukket opp ",
			picked_up,
			" ",
			item_data.display_name.to_lower(),
			"."
		)

	contents.take(picked_up)
	amount = remaining

	if amount <= 0:
		queue_free()
	else:
		print(
			"Ikke plass til resten. ",
			amount,
			" ligger igjen."
		)


func setup(new_item_data: ItemData, new_amount: int, batches: Array = []) -> void:
	item_data = new_item_data
	amount = new_amount
	contents = InventorySlot.new(item_data, amount, batches)

	if is_node_ready():
		update_visual()


func update_visual() -> void:
	if sprite == null:
		return

	sprite.texture = item_data.icon if item_data != null else null
	sprite.modulate = item_data.icon_tint if item_data != null else Color.WHITE
	if sprite.texture == null:
		return

	var texture_size := item_data.icon.get_size()
	var largest_side := maxf(texture_size.x, texture_size.y)

	if largest_side > 0:
		var scale_factor := world_icon_size / largest_side
		sprite.scale = Vector2.ONE * scale_factor


func get_food_batches() -> Array[Dictionary]:
	return contents.peek_batches(amount) if contents != null else []


func _age_food() -> void:
	if is_queued_for_deletion() or contents == null or item_data == null or not item_data.is_perishable():
		return
	# Ground storage offers no cellar bonus; warm weather spoils it faster.
	var rate := ItemData.CARRIED_DECAY * (2 if Weather.current_temperature > 20.0 else 1)
	var spoiled := contents.age(rate)
	if spoiled > 0:
		amount = contents.amount
		if amount == 0:
			queue_free()
