extends Control

var map_location := FarmWorld.FARM

@onready var chest_panel: ChestPanel = $ChestPanel
@onready var livestock_panel: LivestockPanel = $LivestockPanel
@onready var livestock_summary: Label = $InventoryPanel/MarginContainer/VBoxContainer/LivestockSummary
@onready var resident_dialogue: ResidentDialogue = $ResidentDialogue
@onready var skills_panel: SkillsPanel = $SkillsPanel
@onready var skills_button: Button = $InventoryPanel/MarginContainer/VBoxContainer/SkillsButton
@onready var skills_feedback: Label = $SkillsFeedback
@onready var skills_feedback_timer: Timer = $SkillsFeedbackTimer
@onready var village_overview: VillageOverview = $VillageOverview
@onready var build_button: Button = $InventoryPanel/MarginContainer/VBoxContainer/BuildButton
@onready var village_button: Button = $InventoryPanel/MarginContainer/VBoxContainer/VillageButton

@onready var wallet_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WalletLabel
@onready var year_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/YearLabel
@onready var time_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/TimeLabel
@onready var weather_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WeatherLabel
@onready var wood_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WoodLabel
@onready var potato_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/PotatoLabel
@onready var carrot_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/CarrotLabel
@onready var tool_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/ToolLabel
@onready var crop_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/CropLabel


@onready var health_bar: ProgressBar = $SurvivalPanel/Margin/Vitals/HealthBar
@onready var satiety_bar: ProgressBar = $SurvivalPanel/Margin/Vitals/SatietyBar
@onready var energy_label: Label = $SurvivalPanel/Margin/Vitals/EnergyLabel
@onready var energy_bar: ProgressBar = $SurvivalPanel/Margin/Vitals/EnergyBar
@onready var body_temperature_label: Label = $SurvivalPanel/Margin/Vitals/BodyTemperatureLabel
@onready var location_label: Label = $SurvivalPanel/Margin/Vitals/LocationLabel
@onready var indoor_temperature_label: Label = $SurvivalPanel/Margin/Vitals/IndoorTemperatureLabel
@onready var house_condition_label: Label = $SurvivalPanel/Margin/Vitals/HouseConditionLabel
@onready var insulation_label: Label = $SurvivalPanel/Margin/Vitals/InsulationLabel
@onready var heat_loss_label: Label = $SurvivalPanel/Margin/Vitals/HeatLossLabel
@onready var stove_label: Label = $SurvivalPanel/Margin/Vitals/StoveLabel
@onready var stove_status_label: Label = $SurvivalPanel/Margin/Vitals/StoveStatusLabel
@onready var stove_feedback_timer: Timer = $StoveFeedbackTimer
@onready var warnings_label: Label = $SurvivalPanel/Margin/Vitals/WarningsLabel
@onready var time_mode_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/TimeModeLabel
@onready var food_hint_label: Label = $SurvivalPanel/Margin/Vitals/FoodHintLabel
@onready var food_status_label: Label = $SurvivalPanel/Margin/Vitals/FoodStatusLabel
@onready var food_feedback_timer: Timer = $FoodFeedbackTimer
@onready var winter_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WinterLabel
@onready var food_usable_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/FoodUsableLabel
@onready var winter_wood_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WinterWoodLabel
@onready var food_reserve_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/FoodReserveLabel
@onready var wood_reserve_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/WoodReserveLabel
@onready var save_status_label: Label = $InventoryPanel/MarginContainer/VBoxContainer/SaveStatusLabel


func _ready() -> void:
	village_button.pressed.connect(_open_village_overview)
	skills_button.pressed.connect(skills_panel.toggle_panel)
	PlayerSkills.experience_gained.connect(_on_experience_gained)
	skills_feedback_timer.timeout.connect(skills_feedback.hide)
	build_button.pressed.connect(_open_build_menu)
	VillageEconomy.changed.connect(update_wallet)
	update_wallet()
	VillageLife.life_changed.connect(_update_village_summary)
	VillageSocial.resident_changed.connect(_update_village_summary)
	_update_village_summary()
	SaveManager.status_changed.connect(_on_save_status)
	PlayerVitals.vitals_changed.connect(update_vitals)
	PlayerRest.rest_changed.connect(update_energy)
	PlayerVitals.food_action.connect(_on_food_action)
	FoodStorage.food_spoiled.connect(_on_food_action)
	FoodPreservation.preservation_action.connect(_on_food_action)
	HouseClimate.temperature_changed.connect(update_indoor_temperature)
	HouseClimate.shelter_changed.connect(update_shelter)
	HouseClimate.stove_changed.connect(update_stove)
	HouseClimate.building_changed.connect(update_building)
	HouseClimate.stove_action.connect(_on_stove_action)
	stove_feedback_timer.timeout.connect(stove_status_label.hide)
	food_feedback_timer.timeout.connect(food_status_label.hide)
	GameTime.test_time_changed.connect(update_time_mode)

	Inventory.inventory_changed.connect(update_inventory)
	FoodStorage.storage_changed.connect(update_reserves)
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
	update_vitals(PlayerVitals.health, PlayerVitals.satiety, PlayerVitals.body_temperature)
	update_energy()
	update_time_mode(GameTime.test_time_enabled)
	update_indoor_temperature(HouseClimate.indoor_temperature)
	update_shelter(HouseClimate.player_inside)
	update_stove(HouseClimate.fuel_minutes)
	update_building(HouseClimate.house_condition, HouseClimate.insulation, HouseClimate.get_heat_loss_multiplier(Weather.current_weather))


func update_indoor_temperature(temperature: float) -> void:
	indoor_temperature_label.text = "Hus: " + ("%.1f" % temperature).replace(".", ",") + " °C"


func update_map(map_id: String) -> void:
	map_location = map_id
	update_shelter(HouseClimate.player_inside)


func update_shelter(inside: bool) -> void:
	build_button.visible = map_location == FarmWorld.FARM and not inside
	if map_location == FarmWorld.VILLAGE:
		location_label.text = "Sted: Bygda"
	elif map_location == FarmWorld.WILDERNESS:
		location_label.text = "Sted: Utmarka"
	else:
		location_label.text = "Sted: Inne" if inside else "Sted: Ute"


func update_building(condition: float, insulation: float, heat_loss_multiplier: float) -> void:
	house_condition_label.text = "Tilstand: " + ("%.1f" % condition).replace(".", ",") + " %"
	house_condition_label.modulate = Color(1.0, 0.72, 0.52) if condition <= 30.0 else Color.WHITE
	insulation_label.text = "Isolasjon: " + ("%.1f" % insulation).replace(".", ",") + " %"
	heat_loss_label.text = "Varmetap: ×" + ("%.2f" % heat_loss_multiplier).replace(".", ",")
	heat_loss_label.modulate = Color(1.0, 0.72, 0.52) if heat_loss_multiplier >= 1.5 else Color.WHITE


func update_stove(minutes: int) -> void:
	update_wood_reserve()
	if minutes <= 0:
		stove_label.text = "Vedovn: Slukket"
		stove_label.modulate = Color.WHITE
	else:
		stove_label.text = "Vedovn: %dt %02dm" % [floori(minutes / 60.0), minutes % 60]
		stove_label.modulate = Color(1.0, 0.76, 0.43)


func _on_stove_action(message: String, success: bool) -> void:
	stove_status_label.text = message
	stove_status_label.modulate = Color(0.77, 1.0, 0.77) if success else Color(1.0, 0.72, 0.52)
	stove_status_label.show()
	stove_feedback_timer.start()


func update_vitals(health: float, satiety: float, body_temperature: float) -> void:
	health_bar.value = health
	satiety_bar.value = satiety
	body_temperature_label.text = "Kropp: " + ("%.1f" % body_temperature).replace(".", ",") + " °C"
	if body_temperature < PlayerVitals.COLD_DAMAGE_THRESHOLD or body_temperature > PlayerVitals.HEAT_DAMAGE_THRESHOLD:
		body_temperature_label.modulate = Color(1, 0.65, 0.55)
	else:
		body_temperature_label.modulate = Color.WHITE
	var warnings: PackedStringArray = PlayerVitals.get_warnings()
	warnings_label.text = "\n".join(warnings)
	warnings_label.visible = not warnings.is_empty()


func update_energy() -> void:
	energy_bar.value = PlayerRest.energy
	energy_label.text = "Energi"
	energy_label.modulate = Color.WHITE
	if PlayerRest.mode == PlayerRest.Mode.SLEEPING:
		energy_label.text = "Energi – Sover"
	elif PlayerRest.mode == PlayerRest.Mode.RESTING:
		energy_label.text = "Energi – Hviler"
	elif PlayerRest.energy < PlayerRest.LOW_ENERGY:
		energy_label.text = "Energi – Utmattet"
		energy_label.modulate = Color(1.0, 0.72, 0.52)


func update_time_mode(enabled: bool) -> void:
	time_mode_label.text = "Testtid aktiv | T: Normal" if enabled else "T: Aktiver testtid"


func update_wallet() -> void:
	wallet_label.text = "Skilling: %d" % VillageEconomy.wallet


func update_inventory() -> void:
	var wood := Inventory.get_amount("wood")
	var potatoes := Inventory.get_amount("potato")
	var carrots := Inventory.get_amount("carrot")

	wood_label.text = "Ved: " + str(wood)
	potato_label.text = "Poteter: " + str(potatoes)
	carrot_label.text = "Gulrøtter: " + str(carrots)
	update_selected_slot(Inventory.selected_slot_index)
	update_reserves()


func update_time(_day: int, _hour: int, _minute: int) -> void:
	if _minute == 0:
		update_reserves()
	year_label.text = "År " + str(GameTime.year)
	var winter_start := GameTime.days_per_season * 3 + 1
	if GameTime.get_season() == "Vinter":
		winter_label.text = "Vinter: %d d igjen" % (GameTime.days_per_season * 4 - GameTime.day + 1)
		winter_label.modulate = Color(0.76, 0.86, 1.0)
	elif GameTime.year > 1 and GameTime.day == 1:
		winter_label.text = "Første vinter overlevd!" if GameTime.year == 2 else "Vinteren er over!"
		winter_label.modulate = Color(0.77, 1.0, 0.77)
	else:
		winter_label.text = "Vinter om %d d" % (winter_start - GameTime.day)
		winter_label.modulate = Color(1.0, 0.76, 0.43) if winter_start - GameTime.day <= 14 else Color.WHITE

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
			tool_label.text = "Spade: Drener jord"

		ToolManager.Tool.FISHING_ROD:
			tool_label.text = "Verktøy: Fiskestang"

		ToolManager.Tool.HUNTING_GEAR:
			tool_label.text = "Verktøy: Jaktutstyr"


func update_selected_slot(_index: int) -> void:
	var item: ItemData = Inventory.get_selected_item()
	food_hint_label.text = "F: Spis valgt mat"
	if item != null and HouseClimate.COOKING_RECIPES.has(item.item_id):
		food_hint_label.text = "E ved tent ovn: Tilbered"
	if item != null and item.is_edible():
		food_hint_label.text = "F: Spis " + item.display_name.to_lower() + " (+" + str(item.satiety_restore) + ")"
	if item == null:
		crop_label.text = "Valgt avling: Ingen"
		return

	var crop_data: Dictionary = CropManager.get_crop_data_by_item_id(item.item_id)
	crop_label.text = "Valgt avling: " + (str(crop_data["name"]) if not crop_data.is_empty() else "Ingen")


func _on_save_status(message: String, success: bool) -> void:
	save_status_label.text = message
	save_status_label.modulate = Color.WHITE if success else Color(1.0, 0.65, 0.55)
	save_status_label.show()


func _on_food_action(message: String, success: bool) -> void:
	food_status_label.text = message
	food_status_label.modulate = Color(0.77, 1.0, 0.77) if success else Color(1.0, 0.72, 0.52)
	food_status_label.show()
	food_feedback_timer.start()


func update_reserves() -> void:
	var lots: Array[Dictionary] = []
	for slot in Inventory.slots:
		WinterPlanning.add_food_lots(lots, slot, ItemData.CARRIED_DECAY)
	for slot: InventorySlot in FoodStorage.stored.values():
		WinterPlanning.add_food_lots(lots, slot, ItemData.CELLAR_DECAY)
	for chest in _chests():
		for slot in chest.slots:
			WinterPlanning.add_food_lots(lots, slot, ItemData.CARRIED_DECAY)
	var estimate := WinterPlanning.food_days(lots)
	var days: float = estimate["before_spoilage"]
	var usable: float = estimate["usable"]
	food_reserve_label.text = "Mat totalt: ~%s d (før svinn)" % ("%.1f" % days).replace(".", ",")
	food_reserve_label.modulate = Color(1.0, 0.76, 0.43) if days < 3.0 else Color.WHITE
	food_usable_label.text = "Mat etter svinn: ~%s d" % ("%.1f" % usable).replace(".", ",")
	food_usable_label.modulate = Color(1.0, 0.76, 0.43) if usable < 3.0 or usable + 1.0 < days else Color.WHITE
	update_wood_reserve()


func _chests() -> Array[StorageChest]:
	var farm := get_tree().current_scene
	if is_instance_valid(farm) and farm.has_node("Construction"):
		return farm.get_node("Construction").chests()
	return []


func update_wood_reserve() -> void:
	var wood := Inventory.get_amount("wood")
	for chest in _chests():
		for slot in chest.slots:
			if slot != null and slot.item.item_id == "wood":
				wood += slot.amount
	var burn_minutes := wood * HouseClimate.MINUTES_PER_WOOD + HouseClimate.fuel_minutes
	wood_reserve_label.text = "Fyring totalt: ~%s d" % ("%.1f" % (burn_minutes / 1440.0)).replace(".", ",")
	var target := WinterPlanning.wood_buffer_target()
	winter_wood_label.visible = GameTime.get_season() in ["Høst", "Vinter"]
	winter_wood_label.text = "Vinterved: %d/%d" % [wood, target]
	winter_wood_label.modulate = Color(0.77, 1.0, 0.77) if wood >= target else Color(1.0, 0.76, 0.43)



func open_resident_dialogue(resident: Node) -> void:
	village_overview.close_panel()
	skills_panel.close_panel()
	resident_dialogue.open_for(resident)


func close_resident_dialogue() -> void:
	resident_dialogue.close_panel()


func _open_build_menu() -> void:
	var farm := get_tree().current_scene
	if is_instance_valid(farm) and farm.has_node("Construction"):
		farm.get_node("Construction").toggle_menu()


func _open_village_overview() -> void:
	if SurvivalFailure.dead or PlayerRest.is_resting():
		return
	var farm := get_tree().current_scene
	if is_instance_valid(farm) and farm.has_node("Construction"):
		farm.get_node("Construction").cancel()
	resident_dialogue.close_panel()
	for panel_name in ["MaintenancePanel", "FoodStoragePanel", "PreservationPanel", "RestPanel", "LivestockPanel", "ChestPanel", "SkillsPanel"]:
		var other := get_node(panel_name)
		if other.visible and other.has_method("close_panel"):
			other.close_panel()
	village_overview.open_panel()


func _update_village_summary(_id: String = "") -> void:
	var needs := 0
	for id in VillageSocial.PROFILES:
		if VillageLife.needs_help(id):
			needs += 1
	village_button.text = "Bygda: %d/%d | Hjelp: %d" % [VillageLife.live_count(), VillageSocial.PROFILES.size(), needs]

func update_livestock_summary(manager: FarmConstruction) -> void:
	var total := 0
	var needing := 0
	var lost := 0
	var buildings := manager.pens()
	for pen in buildings:
		total += pen.animals.size()
		lost += pen.deaths
		if pen.needs_attention():
			needing += 1
	livestock_summary.visible = not buildings.is_empty()
	livestock_summary.text = "Dyr: %d | Trenger stell: %d%s" % [total, needing, " | Mistet: %d" % lost if lost > 0 else ""]
	livestock_summary.modulate = Color("#ffc697") if needing > 0 else Color.WHITE


func _on_experience_gained(skill: String, amount: int, old_level: int, new_level: int) -> void:
	skills_feedback.text = "%s +%d XP%s" % [PlayerSkills.SKILLS[skill]["name"], amount, " · Nivå %d!" % new_level if new_level > old_level else ""]
	skills_feedback.modulate = Color("#ffe19b") if new_level > old_level else Color.WHITE
	skills_feedback.show()
	skills_feedback_timer.start()
