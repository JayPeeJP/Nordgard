class_name SlotTransfer
extends RefCounted

# Move exactly from a chosen source slot. Merge into matching stacks first,
# then free slots. Both containers are changed before observers are notified.
static func capacity(slots: Array[InventorySlot], item: ItemData) -> int:
	var result := 0
	for slot in slots:
		if slot == null or slot.is_empty():
			result += item.max_stack
		elif slot.item.item_id == item.item_id:
			result += maxi(0, item.max_stack - slot.amount)
	return result


static func move(source: Array[InventorySlot], index: int, target: Array[InventorySlot], quantity: int) -> int:
	if is_same(source, target) or index < 0 or index >= source.size() or quantity <= 0:
		return 0
	var slot := source[index]
	if slot == null or slot.is_empty():
		return 0
	var count := mini(mini(quantity, slot.amount), capacity(target, slot.item))
	if count <= 0:
		return 0
	var item := slot.item
	var incoming := InventorySlot.new(item, count, slot.take(count))
	if slot.is_empty():
		source[index] = null
	for destination in target:
		if destination == null or destination.is_empty() or destination.item.item_id != item.item_id:
			continue
		var add := mini(incoming.amount, maxi(0, item.max_stack - destination.amount))
		destination.add(add, incoming.take(add))
		if incoming.is_empty():
			return count
	for i in range(target.size()):
		if target[i] != null and not target[i].is_empty():
			continue
		var add := mini(incoming.amount, item.max_stack)
		target[i] = InventorySlot.new(item, add, incoming.take(add))
		if incoming.is_empty():
			return count
	return count


# Reorder without changing amounts or ages. Keys stay tied to physical slots.
static func swap(slots: Array[InventorySlot], source_index: int, target_index: int) -> bool:
	if source_index < 0 or source_index >= slots.size() or target_index < 0 or target_index >= slots.size() or source_index == target_index or slots[source_index] == null:
		return false
	var original := slots[source_index]
	slots[source_index] = slots[target_index]
	slots[target_index] = original
	return true
