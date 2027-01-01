extends Node

signal storage_changed
signal storage_requested(station: Node)
signal food_spoiled(message: String, success: bool)

const CAPACITY := 120
var stored: Dictionary = {}


func _ready() -> void:
	GameTime.minute_advanced.connect(_on_minute)


func get_total() -> int:
	var total := 0
	for slot: InventorySlot in stored.values():
		total += slot.amount
	return total


func deposit_selected(quantity: int) -> int:
	if not HouseEquipment.has_equipment(HouseEquipment.CELLAR):
		return 0
	var source := Inventory.get_selected_slot()
	if source == null or not source.item.is_perishable():
		return 0
	var count := mini(mini(quantity, source.amount), CAPACITY - get_total())
	if count <= 0:
		return 0
	var item := source.item
	var batches := source.peek_batches(count)
	if not Inventory.remove_selected_item(count):
		return 0
	if not stored.has(item.item_id):
		stored[item.item_id] = InventorySlot.new(item)
	var target: InventorySlot = stored[item.item_id]
	target.add(count, batches)
	storage_changed.emit()
	return count


func withdraw(item_id: String, quantity: int) -> int:
	if not HouseEquipment.has_equipment(HouseEquipment.CELLAR):
		return 0
	var source: InventorySlot = stored.get(item_id)
	if source == null:
		return 0
	var count := mini(mini(quantity, source.amount), Inventory.get_available_capacity(item_id))
	if count <= 0:
		return 0
	var moved := count - Inventory.add_item(item_id, count, source.peek_batches(count))
	source.take(moved)
	if source.is_empty():
		stored.erase(item_id)
	if moved > 0:
		storage_changed.emit()
	return moved


func capture_state() -> Dictionary:
	var result := {}
	for item_id in stored:
		result[item_id] = stored[item_id].snapshot()
	return result


func restore_state(data: Dictionary) -> void:
	stored.clear()
	for item_id in data:
		var entry: Dictionary = data[item_id]
		stored[item_id] = InventorySlot.new(ItemDatabase.get_item(item_id), int(entry["amount"]), entry["food_batches"])
	storage_changed.emit()


func _on_minute() -> void:
	var carried_spoiled := Inventory.age_food()
	var cellar_spoiled := 0
	var changed := false
	for item_id in stored.keys():
		var slot: InventorySlot = stored[item_id]
		var days := slot.remaining_days(ItemData.CELLAR_DECAY)
		var spoiled := slot.age(ItemData.CELLAR_DECAY)
		cellar_spoiled += spoiled
		changed = changed or spoiled > 0 or days != slot.remaining_days(ItemData.CELLAR_DECAY)
		if slot.is_empty():
			stored.erase(item_id)
	if changed:
		storage_changed.emit()
	if carried_spoiled + cellar_spoiled > 0:
		var message := "Mat ble dårlig: %d i sekken, %d i matlageret." % [carried_spoiled, cellar_spoiled]
		print(message)
		food_spoiled.emit(message, false)
