class_name InventorySlot
extends RefCounted

var item: ItemData
var amount: int = 0
# Oldest first. Each lot retains its own remaining freshness units.
var food_batches: Array[Dictionary] = []


func _init(new_item: ItemData = null, new_amount: int = 0, batches: Array = []) -> void:
	item = new_item
	add(new_amount, batches)


func is_empty() -> bool:
	return item == null or amount <= 0


func can_add(item_data: ItemData) -> bool:
	return is_empty() or (item.item_id == item_data.item_id and amount < item.max_stack)


func get_available_space() -> int:
	return 0 if is_empty() else item.max_stack - amount


func add(quantity: int, batches: Array = []) -> void:
	if quantity <= 0:
		return
	amount += quantity
	if item == null or not item.is_perishable():
		return
	if batches.is_empty():
		batches = [{"amount": quantity, "freshness": item.full_freshness()}]
	for batch in batches:
		food_batches.append({"amount": int(batch["amount"]), "freshness": int(batch["freshness"])})
	food_batches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["freshness"] < b["freshness"])
	# Coalesce only equally fresh lots, never average or reset age.
	for i in range(food_batches.size() - 1, 0, -1):
		if food_batches[i]["freshness"] == food_batches[i - 1]["freshness"]:
			food_batches[i - 1]["amount"] += food_batches[i]["amount"]
			food_batches.remove_at(i)


func peek_batches(quantity: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var remaining := quantity
	for batch in food_batches:
		if remaining <= 0:
			break
		var count := mini(remaining, batch["amount"])
		result.append({"amount": count, "freshness": batch["freshness"]})
		remaining -= count
	return result


# Remove oldest first. The returned lots are suitable for a transfer.
func take(quantity: int) -> Array[Dictionary]:
	var count := clampi(quantity, 0, amount)
	var result := peek_batches(count)
	amount -= count
	var remaining := count
	while remaining > 0 and not food_batches.is_empty():
		var used := mini(remaining, food_batches[0]["amount"])
		food_batches[0]["amount"] -= used
		remaining -= used
		if food_batches[0]["amount"] == 0:
			food_batches.pop_front()
	return result


func age(rate: int) -> int:
	var spoiled := 0
	for batch in food_batches:
		batch["freshness"] -= rate
	while not food_batches.is_empty() and food_batches[0]["freshness"] <= 0:
		var expired: Dictionary = food_batches.pop_front()
		spoiled += int(expired["amount"])
	amount -= spoiled
	return spoiled


func remaining_days(rate: int = ItemData.CARRIED_DECAY) -> int:
	if food_batches.is_empty():
		return 0
	return ceili(float(food_batches[0]["freshness"]) / (rate * ItemData.MINUTES_PER_DAY))


func snapshot() -> Dictionary:
	return {"item_id": item.item_id, "amount": amount, "food_batches": food_batches.duplicate(true)}
