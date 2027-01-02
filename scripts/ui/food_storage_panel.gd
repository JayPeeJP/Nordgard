extends PanelContainer

@onready var scroll: ScrollContainer = $Margin/Content/Scroll
@onready var shelf_life_label: Label = $Margin/Content/Scroll/Body/ShelfLife
@onready var empty_label: Label = $Margin/Content/Scroll/Body/Empty
@onready var capacity_label: Label = $Margin/Content/Scroll/Body/Capacity
@onready var selection_label: Label = $Margin/Content/Scroll/Body/Selection
@onready var deposit_one: Button = $Margin/Content/Scroll/Body/Deposit/One
@onready var deposit_all: Button = $Margin/Content/Scroll/Body/Deposit/All
@onready var rows: VBoxContainer = $Margin/Content/Scroll/Body/Rows
@onready var status_label: Label = $Margin/Content/Status
@onready var close_button: Button = $Margin/Content/Header/Close

var station: FoodStorageStation
var food_rows: Dictionary = {}


func _ready() -> void:
	SurvivalFailure.state_changed.connect(_on_survival_changed)
	hide()
	set_process(false)
	FoodStorage.storage_requested.connect(_open)
	FoodStorage.storage_changed.connect(_refresh)
	Inventory.inventory_changed.connect(_refresh)
	Inventory.selected_slot_changed.connect(func(_index: int) -> void: _refresh())
	deposit_one.pressed.connect(_deposit.bind(1))
	deposit_all.pressed.connect(_deposit.bind(FoodStorage.CAPACITY))
	close_button.pressed.connect(close_panel)
	get_viewport().size_changed.connect(_fit_to_viewport)
	_fit_to_viewport()
	for item_id in ItemDatabase.items:
		var item := ItemDatabase.get_item(item_id)
		if not item.is_perishable():
			continue
		var buttons := HBoxContainer.new()
		rows.add_child(buttons)
		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		buttons.add_child(label)
		var one := Button.new()
		one.text = "Ta ut 1"
		one.pressed.connect(_withdraw.bind(item_id, 1))
		buttons.add_child(one)
		var all := Button.new()
		all.text = "Ta ut alle"
		all.pressed.connect(_withdraw.bind(item_id, FoodStorage.CAPACITY))
		buttons.add_child(all)
		food_rows[item_id] = [label, one, all]
		buttons.hide()


func _open(target: Node) -> void:
	var candidate := target as FoodStorageStation
	if candidate == null or not candidate.can_use():
		return
	station = candidate
	status_label.text = ""
	_fit_to_viewport()
	scroll.scroll_vertical = 0
	show()
	set_process(true)
	_refresh()


# Keep a centered bounded panel; the body scrolls instead of growing
# with the number of available food types or the size of the stored stock.
func _fit_to_viewport() -> void:
	var available := get_viewport_rect().size - Vector2(24, 24)
	var target := Vector2(clampf(available.x, 1.0, 490.0), clampf(available.y, 1.0, 460.0))
	offset_left = -target.x * 0.5
	offset_right = target.x * 0.5
	offset_top = -target.y * 0.5
	offset_bottom = target.y * 0.5


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close_panel()


func _process(_delta: float) -> void:
	if not _can_use():
		close_panel()


func _can_use() -> bool:
	return is_instance_valid(station) and station.can_use()


func close_panel() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	hide()
	set_process(false)
	station = null


func _refresh() -> void:
	if not visible:
		return
	capacity_label.text = "Plass: %d / %d" % [FoodStorage.get_total(), FoodStorage.CAPACITY]
	var selected := Inventory.get_selected_slot()
	var valid := selected != null and selected.item.is_perishable()
	selection_label.text = "Valgt: %s × %d" % [selected.item.display_name, selected.amount] if valid else "Velg mat i hurtiglinjen (1–0)"
	shelf_life_label.visible = valid
	if valid:
		shelf_life_label.text = "Eldste parti: opptil %d d båret → %d d i lager" % [
			selected.remaining_days(ItemData.CARRIED_DECAY),
			selected.remaining_days(ItemData.CELLAR_DECAY)]
	empty_label.visible = FoodStorage.get_total() == 0
	deposit_one.disabled = not valid or FoodStorage.get_total() >= FoodStorage.CAPACITY
	deposit_all.disabled = deposit_one.disabled
	for item_id in food_rows:
		var slot: InventorySlot = FoodStorage.stored.get(item_id)
		var row: Array = food_rows[item_id]
		var item := ItemDatabase.get_item(item_id)
		var amount := 0 if slot == null else slot.amount
		row[0].get_parent().visible = amount > 0
		row[0].text = "%s: %d" % [item.display_name, amount]
		if amount > 0:
			row[0].text += "\nEldste: opptil %d d" % slot.remaining_days(ItemData.CELLAR_DECAY)
		var disabled := amount == 0 or Inventory.get_available_capacity(item_id) == 0
		row[1].disabled = disabled
		row[2].disabled = disabled


func _deposit(quantity: int) -> void:
	if not _can_use():
		close_panel()
		return
	var selected := Inventory.get_selected_slot()
	var item_id := selected.item.item_id if selected != null else ""
	# Capture the deposited lot's remaining time before moving it.
	var days := selected.remaining_days(ItemData.CELLAR_DECAY) if selected != null else 0
	var moved := FoodStorage.deposit_selected(quantity)
	if moved > 0:
		status_label.text = "La inn %d %s · eldste opptil %d d i lager." % [moved, ItemDatabase.get_item(item_id).display_name.to_lower(), days]
	else:
		status_label.text = "Ingen mat lagt inn."


func _withdraw(item_id: String, quantity: int) -> void:
	if not _can_use():
		close_panel()
		return
	var moved := FoodStorage.withdraw(item_id, quantity)
	status_label.text = "Tok ut %d." % moved if moved > 0 else "Ingen plass eller mat."


func _on_survival_changed() -> void:
	if SurvivalFailure.dead:
		close_panel()
