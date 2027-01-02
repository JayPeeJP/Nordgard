class_name FarmPlot
extends StaticBody2D


enum SoilState {
	UNTILLED,
	TILLED
}

var soil_state: SoilState = SoilState.UNTILLED
var soil_moisture: float = 70.0
var current_crop: Crop = null
var last_weather_day: int = 0


func _ready() -> void:
	last_weather_day = GameTime.total_day
	Weather.weather_changed.connect(_on_weather_changed)


func _on_weather_changed(_weather: String, _temperature: float) -> void:
	if last_weather_day == GameTime.total_day:
		return
	last_weather_day = GameTime.total_day
	update_soil_moisture()
	if is_instance_valid(current_crop) and not current_crop.is_queued_for_deletion():
		current_crop.advance_day()
	
func _on_crop_harvested() -> void:
	_reset_after_crop()
	print("Avlingen er høstet. Jorden må bearbeides på nytt.")


func _on_crop_cleared() -> void:
	_reset_after_crop()
	print("Avlingen er ryddet bort. Jorden må bearbeides på nytt.")


func _reset_after_crop() -> void:
	# Each removed crop requires a new hoe pass. Preserve soil moisture and
	# last_weather_day; harvesting does not reset the plot's weather history.
	current_crop = null
	soil_state = SoilState.UNTILLED
	update_visual()


func update_soil_moisture() -> void:
	var temperature := Weather.current_temperature
	var weather := Weather.current_weather

	var moisture_change: float = -5.0

	if temperature > 25.0:
		moisture_change -= 5.0
	elif temperature > 20.0:
		moisture_change -= 2.0

	match weather:
		"Regn":
			moisture_change += 25.0

		"Storm":
			moisture_change += 35.0

		"Snø":
			moisture_change += 5.0

		"Snøstorm":
			moisture_change += 10.0

	soil_moisture += moisture_change
	soil_moisture = clampf(soil_moisture, 0.0, 100.0)

	print(
		"FarmPlot jordfuktighet: ",
		roundi(soil_moisture),
		"%"
	)


func interact() -> void:
	var tool := ToolManager.get_selected_tool()

	if tool == ToolManager.Tool.WATERING_CAN:
		water()
		return

	if tool == ToolManager.Tool.SHOVEL:
		drain()
		return

	if tool == ToolManager.Tool.HOE:
		till_soil()
		return

	if soil_state == SoilState.UNTILLED:
		print("Jorden må bearbeides før du kan plante.")
		return

	if current_crop == null:
		var selected_item: ItemData = Inventory.get_selected_item()

		if selected_item == null:
			return

		var crop_data: Dictionary = CropManager.get_crop_data_by_item_id(
			selected_item.item_id
		)

		if crop_data.is_empty():
			return
		
		var crop_scene := load(str(crop_data["scene_path"])) as PackedScene
		if crop_scene == null:
			print("Kunne ikke laste avlingen.")
			return

		plant_crop(
			crop_scene,
			crop_data["item_id"],
			crop_data["name"]
		)
		return

	current_crop.interact()


func till_soil() -> void:
	if soil_state == SoilState.TILLED:
		print("Jorden er allerede bearbeidet.")
		return

	soil_state = SoilState.TILLED
	PlayerSkills.spend_work_energy(PlayerSkills.FARMING, PlayerRest.TILL_COST)

	print("Jorden ble bearbeidet.")

	update_visual()


func plant_crop(
	crop_scene: PackedScene,
	item_id: String,
	crop_name: String
) -> void:
	if soil_state != SoilState.TILLED:
		print("Jorden må bearbeides først.")
		return

	if current_crop != null:
		print("Det står allerede en plante her.")
		return

	if not Inventory.has_item(item_id, 1):
		print("Du har ikke det du trenger for å plante.")
		return

	if crop_scene == null:
		return

	var instance := crop_scene.instantiate()
	var crop := instance as Crop
	if crop == null:
		if instance != null:
			instance.free()
		print("Avlingsscenen må arve fra Crop.")
		return

	if not Inventory.remove_item(item_id, 1):
		crop.free()
		return

	attach_crop(crop)
	PlayerSkills.spend_work_energy(PlayerSkills.FARMING, PlayerRest.PLANT_COST)
	PlayerSkills.gain(PlayerSkills.FARMING, 2)
	print(crop_name, " plantet.")


# Also used when restoring a crop, without spending another seed.
func attach_crop(crop: Crop) -> void:
	crop.farm_plot = self
	crop.harvested.connect(_on_crop_harvested)
	crop.cleared.connect(_on_crop_cleared)
	current_crop = crop
	$CropPosition.add_child(crop)


func print_soil_status() -> void:
	print(
		"Jord: ",
		SoilState.keys()[soil_state],
		" | Fuktighet: ",
		roundi(soil_moisture),
		"%"
	)


func update_visual() -> void:
	match soil_state:
		SoilState.UNTILLED:
			$Sprite2D.self_modulate = Color.WHITE

		SoilState.TILLED:
			$Sprite2D.self_modulate = Color(0.55, 0.35, 0.20)


func water() -> void:
	if soil_state != SoilState.TILLED:
		print("Jorden må bearbeides før den kan vannes.")
		return

	var water_amount: float = 20.0
	var previous_moisture := soil_moisture

	soil_moisture += water_amount
	soil_moisture = clampf(soil_moisture, 0.0, 100.0)
	if soil_moisture > previous_moisture:
		PlayerSkills.spend_work_energy(PlayerSkills.FARMING, PlayerRest.WATER_COST)

	print(
		"Jorden ble vannet. Jordfuktighet: ",
		roundi(soil_moisture),
		"%"
	)


# Drain excess surface water rather than erasing weather damage. Do not
# reset crop stress or health; the next daily update determines stress.
func drain() -> void:
	if soil_state != SoilState.TILLED:
		print("Jorden må bearbeides før du kan drenere.")
		return
	const SAFE_MOISTURE := 65.0
	const DRAIN_AMOUNT := 20.0
	if soil_moisture <= SAFE_MOISTURE:
		print("Jorden trenger ikke drenering.")
		return
	soil_moisture = maxf(SAFE_MOISTURE, soil_moisture - DRAIN_AMOUNT)
	PlayerSkills.spend_work_energy(PlayerSkills.FARMING, PlayerRest.DRAIN_COST)
	print("Jorden ble drenert. Jordfuktighet: ", roundi(soil_moisture), "%")


func capture_state() -> Dictionary:
	var crop_data = null
	if is_instance_valid(current_crop) and not current_crop.is_queued_for_deletion():
		var crop := current_crop
		crop_data = {
			"item_id": crop.harvest_item_id,
			"planted_day": crop.planted_day,
			"last_processed_day": crop.last_processed_day,
			"health": crop.crop_health,
			"dry_stress_days": crop.dry_stress_days,
			"wet_stress_days": crop.wet_stress_days,
			"state": int(crop.state)
		}
	return {
		"soil_state": int(soil_state),
		"soil_moisture": soil_moisture,
		"last_weather_day": last_weather_day,
		"crop": crop_data
	}


func restore_state(data: Dictionary) -> void:
	soil_state = int(data["soil_state"]) as FarmPlot.SoilState
	soil_moisture = float(data["soil_moisture"])
	# The saved day has already been processed. Refreshing HUD weather
	# must not apply a second moisture or growth update.
	last_weather_day = GameTime.total_day
	update_visual()
	var crop_data = data["crop"]
	if crop_data == null:
		return
	var registry: Dictionary = CropManager.get_crop_data_by_item_id(crop_data["item_id"])
	var scene := load(registry["scene_path"]) as PackedScene
	var crop := scene.instantiate() as Crop
	attach_crop(crop)
	# Crop._ready sets today's planting date, so restore only after attach.
	crop.planted_day = int(crop_data["planted_day"])
	crop.last_processed_day = int(crop_data["last_processed_day"])
	crop.crop_health = float(crop_data["health"])
	crop.dry_stress_days = int(crop_data["dry_stress_days"])
	crop.wet_stress_days = int(crop_data["wet_stress_days"])
	crop.state = int(crop_data["state"]) as Crop.State
	crop.update_visual()
