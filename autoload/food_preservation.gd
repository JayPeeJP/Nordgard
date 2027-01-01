extends Node

signal rack_changed
signal rack_requested(station: Node)
signal preservation_action(message: String, success: bool)

const CAPACITY := 10
const REQUIRED_HEAT_MINUTES := 120
const RECIPES := {
	"potato": "dried_potato",
	"carrot": "dried_carrot",
	"raw_fish": "dried_fish",
	"raw_game": "dried_game",
}

# Only one type of food on the rack at a time. Raw lots age normally while
# drying or waiting for heat; finished lots also continue to age.
var contents: InventorySlot = null
var heated_minutes: int = 0


func _ready() -> void:
	GameTime.minute_advanced.connect(_on_minute)


func is_ready() -> bool:
	return contents != null and contents.item.preserved


func can_start() -> bool:
	var selected := Inventory.get_selected_slot()
	return HouseEquipment.has_equipment(HouseEquipment.RACK) and contents == null and HouseClimate.is_burning() and selected != null and RECIPES.has(selected.item.item_id)


func start_selected(quantity: int) -> int:
	if quantity <= 0 or not can_start():
		return 0
	var source := Inventory.get_selected_slot()
	var count := mini(mini(quantity, source.amount), CAPACITY)
	var item := source.item
	var batches := source.peek_batches(count)
	if not Inventory.remove_selected_item(count):
		return 0
	contents = InventorySlot.new(item, count, batches)
	heated_minutes = 0
	rack_changed.emit()
	return count


# Both returning raw food and collecting finished food preserve precise age.
# When the bag is full, the remainder stays on the rack with its progress.
func collect() -> int:
	if not HouseEquipment.has_equipment(HouseEquipment.RACK) or contents == null:
		return 0
	var moved := contents.amount - Inventory.add_item(contents.item.item_id, contents.amount, contents.peek_batches(contents.amount))
	contents.take(moved)
	if contents.is_empty():
		contents = null
		heated_minutes = 0
	if moved > 0:
		rack_changed.emit()
	return moved


func _on_minute() -> void:
	if contents == null:
		return
	var previous_days := contents.remaining_days()
	var spoiled := contents.age(ItemData.CARRIED_DECAY)
	if spoiled > 0:
		_report("%d matvarer ble dårlige på tørkestativet." % spoiled, false)
	if contents.is_empty():
		contents = null
		heated_minutes = 0
		rack_changed.emit()
		return
	if not is_ready() and HouseClimate.last_minute_was_burning:
		heated_minutes += 1
		if heated_minutes >= REQUIRED_HEAT_MINUTES:
			_finish()
		rack_changed.emit()
	elif spoiled > 0 or previous_days != contents.remaining_days():
		rack_changed.emit()


func _finish() -> void:
	var output := ItemDatabase.get_item(RECIPES[contents.item.item_id])
	var batches: Array[Dictionary] = []
	# Preserve the fraction of original freshness, rather than resetting it.
	# Age is already deducted for the final heating minute. Floor the result.
	for batch in contents.food_batches:
		var freshness := floori(float(batch["freshness"]) * output.full_freshness() / contents.item.full_freshness())
		batches.append({"amount": batch["amount"], "freshness": maxi(1, freshness)})
	contents = InventorySlot.new(output, contents.amount, batches)
	heated_minutes = REQUIRED_HEAT_MINUTES
	_report("Tørking ferdig: %d %s." % [contents.amount, output.display_name.to_lower()], true)


func _report(message: String, success: bool) -> void:
	print(message)
	preservation_action.emit(message, success)


func capture_state() -> Dictionary:
	return {
		"contents": contents.snapshot() if contents != null else null,
		"heated_minutes": heated_minutes
	}


func restore_state(data: Dictionary) -> void:
	var entry = data.get("contents")
	contents = null if entry == null else InventorySlot.new(ItemDatabase.get_item(entry["item_id"]), int(entry["amount"]), entry["food_batches"])
	heated_minutes = int(data.get("heated_minutes", 0))
	rack_changed.emit()
