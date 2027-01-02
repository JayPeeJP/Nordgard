class_name ChestPanel
extends PanelContainer

@onready var title_label: Label = $Margin/Content/Header/Title
@onready var close_button: Button = $Margin/Content/Header/Close
@onready var hotbar_grid: GridContainer = $Margin/Content/Columns/Hotbar/Grid
@onready var chest_grid: GridContainer = $Margin/Content/Columns/Chest/Grid
@onready var selection_label: Label = $Margin/Content/Selection
@onready var status_label: Label = $Margin/Content/Status
@onready var move_one: Button = $Margin/Content/Actions/One
@onready var move_stack: Button = $Margin/Content/Actions/Stack
@onready var reorder_button: Button = $Margin/Content/Actions/Reorder

var chest: StorageChest
var hotbar_buttons: Array[Button] = []
var chest_buttons: Array[Button] = []
var from_hotbar := true
var selected_index := 0
var reordering := false


func _ready() -> void:
	hide()
	set_process(false)
	_create_slots(hotbar_grid, hotbar_buttons, Inventory.MAX_SLOTS, true)
	_create_slots(chest_grid, chest_buttons, StorageChest.CAPACITY, false)
	close_button.pressed.connect(close_panel)
	move_one.pressed.connect(_transfer.bind(1))
	move_stack.pressed.connect(_transfer.bind(999))
	reorder_button.pressed.connect(_toggle_reorder)
	Inventory.inventory_changed.connect(_refresh)
	Inventory.selected_slot_changed.connect(_on_hotbar_selected)
	SurvivalFailure.state_changed.connect(_check_can_use)
	HouseClimate.shelter_changed.connect(func(_inside: bool) -> void: _check_can_use())
	PlayerRest.rest_changed.connect(_check_can_use)


func _create_slots(grid: GridContainer, buttons: Array[Button], count: int, hotbar: bool) -> void:
	for i in range(count):
		var button := Button.new()
		button.custom_minimum_size = Vector2(62, 56)
		button.focus_mode = Control.FOCUS_NONE
		button.toggle_mode = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override("icon_max_width", 30)
		button.add_theme_font_size_override("font_size", 12)
		button.pressed.connect(_choose.bind(hotbar, i))
		grid.add_child(button)
		buttons.append(button)


func open_for(target: StorageChest) -> void:
	if not is_instance_valid(target) or not target.can_use():
		return
	close_panel()
	for panel_name in ["MaintenancePanel", "FoodStoragePanel", "PreservationPanel", "RestPanel", "ResidentDialogue", "VillageOverview", "SkillsPanel", "LivestockPanel"]:
		var other := get_parent().get_node(panel_name)
		if other.visible:
			other.close_panel()
	target.construction.cancel()
	chest = target
	chest.changed.connect(_on_chest_changed)
	from_hotbar = true
	selected_index = Inventory.selected_slot_index
	reordering = false
	status_label.text = "Velg en plass for å flytte varer."
	show()
	set_process(true)
	_refresh()


func close_panel() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	if is_instance_valid(chest) and chest.changed.is_connected(_on_chest_changed):
		chest.changed.disconnect(_on_chest_changed)
	chest = null
	reordering = false
	hide()
	set_process(false)


func _check_can_use() -> void:
	if visible and (not is_instance_valid(chest) or not chest.can_use()):
		close_panel()


func _process(_delta: float) -> void:
	_check_can_use()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		close_panel()


func _on_hotbar_selected(index: int) -> void:
	if not visible or reordering:
		return
	from_hotbar = true
	selected_index = index
	_refresh()


func _selected() -> InventorySlot:
	if not is_instance_valid(chest):
		return null
	return Inventory.slots[selected_index] if from_hotbar else chest.slots[selected_index]


func _choose(hotbar: bool, index: int) -> void:
	if not is_instance_valid(chest) or not chest.can_use():
		close_panel()
		return
	if reordering:
		if hotbar != from_hotbar:
			status_label.text = "Velg en plass i samme lager, eller avbryt byttet."
			_refresh()
			return
		var old_index := selected_index
		reordering = false
		if chest.reorder(hotbar, old_index, index):
			selected_index = index
			status_label.text = "Plassering oppdatert."
		else:
			status_label.text = "Bytte avbrutt."
	else:
		from_hotbar = hotbar
		selected_index = index
	_refresh()


func _toggle_reorder() -> void:
	reordering = not reordering
	status_label.text = "Velg en ny plass i samme lager (tom eller opptatt)." if reordering else "Bytte avbrutt."
	_refresh()


func _transfer(quantity: int) -> void:
	if not is_instance_valid(chest) or reordering:
		return
	var moved := chest.transfer(from_hotbar, selected_index, quantity)
	status_label.text = chest.last_report if moved > 0 else "Ikke plass, eller ingen varer å flytte."
	_refresh()


func _on_chest_changed() -> void:
	if is_instance_valid(chest) and not chest.last_report.is_empty():
		status_label.text = chest.last_report
	_refresh()


func _render(buttons: Array[Button], slots: Array[InventorySlot], hotbar: bool) -> void:
	for i in range(buttons.size()):
		var button := buttons[i]
		var slot := slots[i]
		var number := str((i + 1) % 10) if hotbar else str(i + 1)
		button.set_pressed_no_signal(hotbar == from_hotbar and i == selected_index)
		button.icon = slot.item.icon if slot != null else null
		var tint := slot.item.icon_tint if slot != null else Color.WHITE
		for state in ["normal", "pressed", "hover", "hover_pressed", "focus"]:
			button.add_theme_color_override("icon_" + state + "_color", tint)
		button.text = number + (" · %d" % slot.amount if slot != null else "")
		button.tooltip_text = "Plass " + number
		if slot != null:
			button.tooltip_text += ": %s ×%d" % [slot.item.display_name, slot.amount]
			if slot.item.is_perishable():
				button.tooltip_text += "\nEldste parti: opptil %d dager" % slot.remaining_days()


func _refresh() -> void:
	if not visible or not is_instance_valid(chest):
		return
	title_label.text = "Lagerkiste   %d/%d plasser" % [chest.occupied_count(), StorageChest.CAPACITY]
	_render(hotbar_buttons, Inventory.slots, true)
	_render(chest_buttons, chest.slots, false)
	var slot := _selected()
	var destination: Array[InventorySlot] = chest.slots if from_hotbar else Inventory.slots
	var room := SlotTransfer.capacity(destination, slot.item) if slot != null else 0
	var direction := "Lagre" if from_hotbar else "Hent"
	move_one.text = direction + " 1"
	move_stack.text = "%s stabel (%d)" % [direction, mini(room, slot.amount) if slot != null else 0]
	move_one.disabled = reordering or slot == null or room <= 0
	move_stack.disabled = move_one.disabled
	reorder_button.disabled = slot == null and not reordering
	reorder_button.text = "Avbryt bytte" if reordering else "Bytt plass"
	var place := "Hurtiglinje %d" % ((selected_index + 1) % 10) if from_hotbar else "Kiste %d" % (selected_index + 1)
	selection_label.text = "%s: %s" % [place, "Tom" if slot == null else "%s ×%d%s" % [slot.item.display_name, slot.amount, " | Eldste parti: %d d" % slot.remaining_days() if slot.item.is_perishable() else ""]]
