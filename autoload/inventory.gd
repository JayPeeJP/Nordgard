extends Node

signal inventory_changed
signal selected_slot_changed(index: int)

const MAX_SLOTS: int = 10

var selected_slot_index: int = 0
# Every index is a permanent hotbar position. Null means empty.
var slots: Array[InventorySlot] = []


func _ready() -> void:
	reset_to_start()


func reset_to_start() -> void:
	slots.clear()
	slots.resize(MAX_SLOTS)
	selected_slot_index = 0
	add_item("axe", 1)
	add_item("hoe", 1)
	add_item("watering_can", 1)
	add_item("shovel", 1)
	add_item("potato", 5)
	add_item("carrot", 15)
	add_item("wood", 20)
	select_slot(0)


func get_available_capacity(item_id: String) -> int:
	var item: ItemData = ItemDatabase.get_item(item_id)
	if item == null or item.max_stack <= 0:
		return 0

	var capacity := 0
	for slot in slots:
		if slot == null or slot.is_empty():
			capacity += item.max_stack
		elif slot.item.item_id == item_id:
			capacity += maxi(item.max_stack - slot.amount, 0)
	return capacity


# Returns the number of items that could not fit.
func add_item(item_id: String, amount: int = 1, batches: Array = []) -> int:
	if amount <= 0:
		return 0

	var item: ItemData = ItemDatabase.get_item(item_id)
	if item == null or item.max_stack <= 0:
		print("Ukjent eller ugyldig item: ", item_id)
		return amount

	var remaining := amount
	var incoming := InventorySlot.new(item, amount, batches)
	for slot in slots:
		if slot == null or slot.is_empty() or slot.item.item_id != item_id:
			continue
		var to_add := mini(maxi(item.max_stack - slot.amount, 0), remaining)
		slot.add(to_add, incoming.take(to_add))
		remaining -= to_add
		if remaining == 0:
			break

	# Fill the first empty slots without moving any existing items.
	for i in range(slots.size()):
		if remaining == 0:
			break
		if slots[i] != null and not slots[i].is_empty():
			continue
		var to_add := mini(item.max_stack, remaining)
		slots[i] = InventorySlot.new(item, to_add, incoming.take(to_add))
		remaining -= to_add

	if remaining != amount:
		_notify_inventory_changed()
	return remaining


func get_amount(item_id: String) -> int:
	var total := 0
	for slot in slots:
		if slot != null and not slot.is_empty() and slot.item.item_id == item_id:
			total += slot.amount
	return total


func get_selected_slot() -> InventorySlot:
	if selected_slot_index < 0 or selected_slot_index >= slots.size():
		return null
	var slot := slots[selected_slot_index]
	if slot == null or slot.is_empty():
		return null
	return slot


func get_selected_item() -> ItemData:
	var slot := get_selected_slot()
	return slot.item if slot != null else null


func has_item(item_id: String, amount: int = 1) -> bool:
	return amount > 0 and get_amount(item_id) >= amount


func _remove_from_slot(index: int, item_id: String, amount: int) -> int:
	var slot := slots[index]
	if slot == null or slot.is_empty() or slot.item.item_id != item_id:
		return amount
	var to_remove := mini(slot.amount, amount)
	slot.take(to_remove)
	if slot.amount == 0:
		slots[index] = null
	return amount - to_remove


func remove_item(item_id: String, amount: int = 1) -> bool:
	if not has_item(item_id, amount):
		return false

	# Use the selected stack first (e.g. when planting a crop).
	var remaining := _remove_from_slot(selected_slot_index, item_id, amount)
	for i in range(slots.size() - 1, -1, -1):
		if remaining == 0:
			break
		if i != selected_slot_index:
			remaining = _remove_from_slot(i, item_id, remaining)

	_notify_inventory_changed()
	return true


# Consume only the selected stack, never silently take from another slot.
func remove_selected_item(amount: int = 1) -> bool:
	var slot := get_selected_slot()
	if slot == null or amount <= 0 or slot.amount < amount:
		return false

	_remove_from_slot(selected_slot_index, slot.item.item_id, amount)
	_notify_inventory_changed()
	return true


func select_slot(index: int) -> void:
	if index < 0 or index >= MAX_SLOTS:
		return
	selected_slot_index = index
	update_selected_item()
	selected_slot_changed.emit(index)


func _notify_inventory_changed() -> void:
	update_selected_item()
	inventory_changed.emit()


func update_selected_item() -> void:
	var item := get_selected_item()
	var tool := ToolManager.Tool.NONE
	if item != null and item.item_type == ItemData.ItemType.TOOL:
		match item.tool_type:
			ItemData.ToolType.AXE:
				tool = ToolManager.Tool.AXE
			ItemData.ToolType.HOE:
				tool = ToolManager.Tool.HOE
			ItemData.ToolType.WATERING_CAN:
				tool = ToolManager.Tool.WATERING_CAN
			ItemData.ToolType.SHOVEL:
				tool = ToolManager.Tool.SHOVEL
			ItemData.ToolType.FISHING_ROD:
				tool = ToolManager.Tool.FISHING_ROD
			ItemData.ToolType.HUNTING_GEAR:
				tool = ToolManager.Tool.HUNTING_GEAR

	if ToolManager.get_selected_tool() != tool:
		ToolManager.select_tool(tool)


# Tick freshness in gameplay time, without rebuilding the HUD every minute.
func age_food() -> int:
	var spoiled := 0
	var changed := false
	for i in range(slots.size()):
		var slot := slots[i]
		if slot == null or slot.item == null or not slot.item.is_perishable():
			continue
		var previous_days := slot.remaining_days()
		var expired := slot.age(ItemData.CARRIED_DECAY)
		spoiled += expired
		changed = changed or expired > 0 or previous_days != slot.remaining_days()
		if slot.is_empty():
			slots[i] = null
	if changed:
		_notify_inventory_changed()
	return spoiled


# Plan a complete exchange on a copy, preserving the actual outgoing lots.
# A fully occupied hotbar can receive goods if payment frees a usable slot.
# No inventory signal or mutation occurs until the caller commits the plan.
func plan_exchange(give_id: String, give_amount: int, receive_id: String = "", receive_amount: int = 0, incoming_batches: Array = []) -> Dictionary:
	if give_amount <= 0 or not has_item(give_id, give_amount) or receive_amount < 0 or (receive_amount > 0 and (give_id == receive_id or ItemDatabase.get_item(receive_id) == null)):
		return {}
	var planned: Array[InventorySlot] = []
	for slot in slots:
		planned.append(null if slot == null else InventorySlot.new(slot.item, slot.amount, slot.food_batches))
	var order: Array[int] = [selected_slot_index]
	for i in range(planned.size() - 1, -1, -1):
		if i != selected_slot_index:
			order.append(i)
	var outgoing: Array[Dictionary] = []
	var remaining := give_amount
	for i in order:
		var slot := planned[i]
		if slot == null or slot.item.item_id != give_id:
			continue
		var count := mini(remaining, slot.amount)
		outgoing.append_array(slot.take(count))
		remaining -= count
		if slot.is_empty():
			planned[i] = null
		if remaining == 0:
			break
	if remaining != 0:
		return {}
	if receive_amount > 0:
		var item := ItemDatabase.get_item(receive_id)
		var incoming := InventorySlot.new(item, receive_amount, incoming_batches)
		remaining = receive_amount
		for slot in planned:
			if slot == null or slot.item.item_id != receive_id:
				continue
			var count := mini(remaining, maxi(item.max_stack - slot.amount, 0))
			slot.add(count, incoming.take(count))
			remaining -= count
		for i in range(planned.size()):
			if remaining == 0:
				break
			if planned[i] != null:
				continue
			var count := mini(remaining, item.max_stack)
			planned[i] = InventorySlot.new(item, count, incoming.take(count))
			remaining -= count
		if remaining != 0:
			return {}
	return {"slots": planned, "outgoing_batches": outgoing}


# Only commit a plan immediately after checking both sides of the exchange.
func apply_exchange(plan: Dictionary) -> void:
	slots.assign(plan["slots"])
	_notify_inventory_changed()
