extends PanelContainer

@onready var condition_label: Label = $Margin/Content/ConditionLabel
@onready var insulation_label: Label = $Margin/Content/InsulationLabel
@onready var wood_label: Label = $Margin/Content/WoodLabel
@onready var repair_button: Button = $Margin/Content/RepairButton
@onready var upgrade_button: Button = $Margin/Content/UpgradeButton
@onready var status_label: Label = $Margin/Content/StatusLabel
@onready var close_button: Button = $Margin/Content/CloseButton

var station: HouseMaintenanceStation = null


func _ready() -> void:
	SurvivalFailure.state_changed.connect(_on_survival_changed)
	hide()
	set_process(false)
	HouseClimate.maintenance_requested.connect(_open)
	HouseClimate.maintenance_action.connect(_on_maintenance_action)
	HouseClimate.building_changed.connect(_on_building_changed)
	Inventory.inventory_changed.connect(_refresh)
	repair_button.pressed.connect(_repair)
	upgrade_button.pressed.connect(_upgrade)
	close_button.pressed.connect(close_panel)


func _open(target: Node) -> void:
	var candidate := target as HouseMaintenanceStation
	if candidate == null or not candidate.can_use():
		return
	station = candidate
	status_label.text = ""
	hide_status()
	show()
	set_process(true)
	_refresh()
	_focus_first_available()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close_panel()


func _process(_delta: float) -> void:
	if not _can_use_station():
		close_panel()


func _can_use_station() -> bool:
	return is_instance_valid(station) and station.can_use()


func close_panel() -> void:
	# Explicitly release button focus so E and movement work normally.
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	hide()
	set_process(false)
	station = null


func hide_status() -> void:
	status_label.hide()


func _percentage(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


func _refresh() -> void:
	if not visible:
		return
	condition_label.text = "Tilstand: " + _percentage(HouseClimate.house_condition) + " %"
	insulation_label.text = "Isolasjon: " + _percentage(HouseClimate.insulation) + " %"
	var wood := Inventory.get_amount(HouseClimate.FUEL_ITEM_ID)
	wood_label.text = "Ved tilgjengelig: " + str(wood)
	var repair_cost := HouseClimate.get_repair_cost()
	var upgrade_cost := HouseClimate.get_insulation_cost()
	repair_button.text = "Ingen reparasjon nødvendig" if repair_cost == 0 else "Reparer (+" + _percentage(HouseClimate.get_repair_gain()) + " pp) – " + str(repair_cost) + " ved"
	upgrade_button.text = "Maks isolasjon" if upgrade_cost == 0 else "Isoler (+" + _percentage(HouseClimate.get_insulation_gain()) + " pp) – " + str(upgrade_cost) + " ved"
	repair_button.disabled = repair_cost == 0 or wood < repair_cost
	upgrade_button.disabled = upgrade_cost == 0 or wood < upgrade_cost


func _on_building_changed(_condition: float, _insulation: float, _heat_loss: float) -> void:
	_refresh()


func _on_maintenance_action(message: String, success: bool) -> void:
	if not visible:
		return
	status_label.text = message
	status_label.modulate = Color(0.77, 1.0, 0.77) if success else Color(1.0, 0.72, 0.52)
	status_label.show()
	_refresh()


func _focus_first_available() -> void:
	if not repair_button.disabled:
		repair_button.grab_focus()
	elif not upgrade_button.disabled:
		upgrade_button.grab_focus()
	else:
		close_button.grab_focus()


func _repair() -> void:
	if not visible or not _can_use_station():
		close_panel()
		return
	station.repair()
	if repair_button.disabled:
		_focus_first_available()


func _upgrade() -> void:
	if not visible or not _can_use_station():
		close_panel()
		return
	station.upgrade()
	if upgrade_button.disabled:
		_focus_first_available()


func _on_survival_changed() -> void:
	if SurvivalFailure.dead:
		close_panel()
