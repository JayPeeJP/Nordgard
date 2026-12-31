extends Control

@onready var year_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/YearLabel
@onready var time_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/TimeLabel
@onready var weather_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WeatherLabel
@onready var wood_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WoodLabel
@onready var potato_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/PotatoLabel
@onready var carrot_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/CarrotLabel
@onready var tool_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/ToolLabel
@onready var crop_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/CropLabel


@onready var save_status_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/SaveStatusLabel


func _ready() -> void:
	SaveManager.status_changed.connect(_on_save_status)

	Inventory.inventory_changed.connect(update_inventory)
	GameTime.time_changed.connect(update_time)
	Weather.weather_changed.connect(update_weather)
	ToolManager.tool_changed.connect(update_tool)
	Inventory.selected_slot_changed.connect(update_selected_slot)

	update_inventory()
	update_time(GameTime.day, GameTime.hour, GameTime.minute)
	update_weather(
		Weather.current_weather,
		Weather.current_temperature
	)
	update_tool(ToolManager.get_selected_tool())
	update_selected_slot(Inventory.selected_slot_index)


func update_inventory() -> void:
	var wood := Inventory.get_amount("wood")
	var potatoes := Inventory.get_amount("potato")
	var carrots := Inventory.get_amount("carrot")

	wood_label.text = "Ved: " + str(wood)
	potato_label.text = "Poteter: " + str(potatoes)
	carrot_label.text = "Gulrøtter: " + str(carrots)
	update_selected_slot(Inventory.selected_slot_index)


func update_time(_day: int, _hour: int, _minute: int) -> void:
	year_label.text = "År " + str(GameTime.year)

	time_label.text = (
		GameTime.get_season()
		+ " - Dag "
		+ str(GameTime.get_day_of_season())
		+ " - "
		+ GameTime.get_time_string()
	)


func update_weather(weather: String, temperature: float) -> void:
	weather_label.text = (
		weather
		+ " - "
		+ str(roundi(temperature))
		+ "°C"
	)


func update_tool(tool: ToolManager.Tool) -> void:
	match tool:
		ToolManager.Tool.NONE:
			tool_label.text = "Verktøy: Ingen"

		ToolManager.Tool.AXE:
			tool_label.text = "Verktøy: Øks"

		ToolManager.Tool.HOE:
			tool_label.text = "Verktøy: Hakke"

		ToolManager.Tool.WATERING_CAN:
			tool_label.text = "Verktøy: Vannkanne"

		ToolManager.Tool.SHOVEL:
			tool_label.text = "Verktøy: Spade"


func update_selected_slot(_index: int) -> void:
	var item: ItemData = Inventory.get_selected_item()
	if item == null:
		crop_label.text = "Valgt avling: Ingen"
		return

	var crop_data: Dictionary = CropManager.get_crop_data_by_item_id(item.item_id)
	crop_label.text = "Valgt avling: " + (str(crop_data["name"]) if not crop_data.is_empty() else "Ingen")


func _on_save_status(message: String, success: bool) -> void:
	save_status_label.text = message
	save_status_label.modulate = Color.WHITE if success else Color(1.0, 0.65, 0.55)
	save_status_label.show()
