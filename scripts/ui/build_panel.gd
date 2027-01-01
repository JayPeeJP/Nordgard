class_name BuildPanel
extends Control

@onready var menu: PanelContainer = $Menu
@onready var choices: VBoxContainer = $Menu/Margin/Content/Choices
@onready var recipe_selection: OptionButton = $Menu/Margin/Content/Recipe
@onready var craft: Button = $Menu/Margin/Content/Craft
@onready var status: Label = $Menu/Margin/Content/Status
@onready var close_button: Button = $Menu/Margin/Content/Close
@onready var placement: PanelContainer = $Placement
@onready var placement_label: Label = $Placement/Row/Hint
@onready var cancel_button: Button = $Placement/Row/Cancel
@onready var message: Label = $Feedback
@onready var timer: Timer = $FeedbackTimer

var construction: Node
var build_buttons: Dictionary = {}


func _ready() -> void:
	close_all()
	message.hide()
	timer.timeout.connect(message.hide)


func configure(manager: Node) -> void:
	construction = manager
	for kind in BuildCatalog.RECIPES:
		var button := Button.new()
		button.custom_minimum_size.y = 34
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.pressed.connect(construction.begin_placement.bind(kind))
		choices.add_child(button)
		build_buttons[kind] = button
	var remove := Button.new()
	remove.text = "Riv egne bygg"
	remove.pressed.connect(construction.begin_placement.bind("remove"))
	choices.add_child(remove)
	close_button.pressed.connect(construction.cancel)
	cancel_button.pressed.connect(construction.cancel)
	for id in BuildCatalog.CRAFT_RECIPES:
		recipe_selection.add_item(ItemDatabase.get_item(id).display_name)
		recipe_selection.set_item_metadata(recipe_selection.item_count - 1, id)
	recipe_selection.select(0)
	recipe_selection.item_selected.connect(func(_index: int) -> void: refresh_menu())
	craft.pressed.connect(_craft)


func open_menu() -> void:
	placement.hide()
	menu.show()
	status.text = ""
	recipe_selection.select(0)
	refresh_menu()


func close_all() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	menu.hide()
	placement.hide()


func show_placement() -> void:
	menu.hide()
	placement.show()


func refresh_menu() -> void:
	if not menu.visible or not is_instance_valid(construction):
		return
	for kind in build_buttons:
		var recipe: Dictionary = BuildCatalog.RECIPES[kind]
		var material: ItemData = ItemDatabase.get_item(recipe["material"])
		var button: Button = build_buttons[kind]
		button.text = "%s – %d %s (du har %d)" % [recipe["name"], recipe["cost"], material.display_name.to_lower(), Inventory.get_amount(material.item_id)]
		button.tooltip_text = recipe["description"]
	var item_id: String = recipe_selection.get_selected_metadata()
	var recipe: Dictionary = BuildCatalog.CRAFT_RECIPES[item_id]
	var availability: Dictionary = construction.craft_status(item_id)
	craft.text = "Lag %d %s av %d %s\n%s" % [recipe["amount"], "planker" if item_id == "plank" else ItemDatabase.get_item(item_id).display_name.to_lower(), recipe["cost"], "planker" if recipe["material"] == "plank" else ItemDatabase.get_item(recipe["material"]).display_name.to_lower(), availability["reason"]]
	craft.disabled = not availability["ok"]


func _craft() -> void:
	var result: Dictionary = construction.craft_item(recipe_selection.get_selected_metadata())
	report(result["reason"], result["ok"])
	refresh_menu()


func update_preview(result: Dictionary, kind: String, rotated: bool) -> void:
	var name_text: String = "Riv" if kind == "remove" else BuildCatalog.RECIPES[kind]["name"]
	var rotation_text := " | R: %s" % ("Vertikal" if rotated else "Horisontal") if BuildCatalog.rotatable(kind) else ""
	placement_label.text = "%s%s | %s\nVenstreklikk: bekreft · Esc: avbryt" % [name_text, rotation_text, result["reason"]]


func report(text: String, success: bool) -> void:
	var color := Color("#b9e5a4") if success else Color("#ffc793")
	if menu.visible:
		status.text = text
		status.modulate = color
	else:
		message.text = text
		message.modulate = color
		message.show()
		timer.start()
