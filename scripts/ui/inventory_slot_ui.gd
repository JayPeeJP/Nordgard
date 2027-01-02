extends PanelContainer

@onready var item_icon: TextureRect = $MarginContainer/SlotContent/ItemIcon
@onready var amount_label: Label = $MarginContainer/SlotContent/AmountLabel
@onready var shortcut_label: Label = $MarginContainer/SlotContent/ShortcutLabel
@onready var preserved_label: Label = $MarginContainer/SlotContent/PreservedLabel
@onready var selection_border: Panel = $SelectionBorder

var slot_index: int = -1
var is_selected: bool = false


func clear_slot() -> void:
	item_icon.texture = null
	item_icon.modulate = Color.WHITE
	preserved_label.hide()
	amount_label.text = ""
	tooltip_text = ""


func setup(index: int) -> void:
	slot_index = index

	if index == 9:
		shortcut_label.text = "0"
	else:
		shortcut_label.text = str(index + 1)


func set_selected(selected: bool) -> void:
	is_selected = selected
	selection_border.visible = selected


func set_slot(slot: InventorySlot) -> void:
	item_icon.texture = slot.item.icon
	item_icon.modulate = slot.item.icon_tint
	preserved_label.visible = slot.item.preserved

	if slot.amount > 1:
		amount_label.text = str(slot.amount)
	else:
		amount_label.text = ""

	tooltip_text = slot.item.display_name
	if slot.item.item_id == "shovel":
		tooltip_text += "\nE: Drener jord."
	if slot.item.item_id in HouseClimate.COOKING_RECIPES:
		tooltip_text += "\nE ved tent ovn, eller tørk på tørkestativet."
	if slot.item.is_edible():
		tooltip_text += "\nMat: +" + str(slot.item.satiety_restore) + " metthet (F)"

	if slot.item.is_perishable():
		tooltip_text += "\nEldste parti: opptil %d dager i sekken" % slot.remaining_days()
