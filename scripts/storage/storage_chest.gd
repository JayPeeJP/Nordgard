class_name StorageChest
extends BuildPiece

signal changed

const CAPACITY := 16
var slots: Array[InventorySlot] = []
var last_report := ""


func _ready() -> void:
	slots.resize(CAPACITY)
	GameTime.minute_advanced.connect(_on_minute)


func can_use() -> bool:
	return is_inside_tree() and not is_queued_for_deletion() and is_instance_valid(construction) and construction.can_act() and construction.player_near(global_position, 58.0)


func interact() -> void:
	if can_use():
		construction.world.hud.chest_panel.open_for(self)


func occupied_count() -> int:
	var count := 0
	for slot in slots:
		if slot != null:
			count += 1
	return count


func can_demolish() -> bool:
	return occupied_count() == 0


func transfer(from_hotbar: bool, index: int, quantity: int) -> int:
	if not can_use():
		return 0
	var source: Array[InventorySlot] = Inventory.slots if from_hotbar else slots
	var target: Array[InventorySlot] = slots if from_hotbar else Inventory.slots
	var moved := SlotTransfer.move(source, index, target, quantity)
	if moved <= 0:
		return 0
	last_report = "%d overført %s." % [moved, "til kista" if from_hotbar else "til hurtiglinjen"]
	Inventory._notify_inventory_changed()
	_notify()
	return moved


func reorder(hotbar: bool, source_index: int, target_index: int) -> bool:
	if not can_use():
		return false
	if not SlotTransfer.swap(Inventory.slots if hotbar else slots, source_index, target_index):
		return false
	last_report = "Plassering oppdatert."
	if hotbar:
		Inventory._notify_inventory_changed()
	_notify()
	return true


func _on_minute() -> void:
	var spoiled := 0
	var refresh := false
	for i in range(slots.size()):
		var slot := slots[i]
		if slot == null or not slot.item.is_perishable():
			continue
		var days := slot.remaining_days()
		var expired := slot.age(ItemData.CARRIED_DECAY)
		spoiled += expired
		refresh = refresh or expired > 0 or slot.remaining_days() != days
		if slot.is_empty():
			slots[i] = null
	if spoiled > 0:
		last_report = "%d matvarer ble dårlige i kista." % spoiled
		FoodStorage.food_spoiled.emit(last_report, false)
	if refresh:
		_notify()


func _notify() -> void:
	queue_redraw()
	changed.emit()


func capture_storage() -> Array:
	var result: Array = []
	for slot in slots:
		result.append(null if slot == null else slot.snapshot())
	return result


func restore_storage(data: Array) -> void:
	slots.clear()
	slots.resize(CAPACITY)
	for i in range(data.size()):
		var entry = data[i]
		if entry != null:
			slots[i] = InventorySlot.new(ItemDatabase.get_item(entry["item_id"]), int(entry["amount"]), entry["food_batches"])
	_notify()


func _draw() -> void:
	var dark := Color("#39271c")
	var wood := Color("#8e6037")
	var light := Color("#c99858")
	draw_rect(Rect2(-21, -17, 42, 34), dark)
	draw_rect(Rect2(-19, -15, 38, 30), wood)
	draw_rect(Rect2(-19, -15, 38, 10), light)
	draw_line(Vector2(-19, -3), Vector2(19, -3), dark, 2)
	for x in [-15, 12]:
		draw_rect(Rect2(x, -15, 3, 30), dark)
	draw_rect(Rect2(-4, -6, 8, 8), Color("#d7b977"))
	draw_rect(Rect2(-1, -4, 2, 4), dark)
	var caption := "Kiste %d/%d" % [occupied_count(), CAPACITY]
	var font := ThemeDB.fallback_font
	var start := Vector2(-font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x / 2, -23)
	draw_string_outline(font, start, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, dark)
	draw_string(font, start, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
