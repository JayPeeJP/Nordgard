class_name LivestockPanel
extends PanelContainer

@onready var title_label: Label = $Margin/Content/Header/Title
@onready var close_button: Button = $Margin/Content/Header/Close
@onready var shelter_label: Label = $Margin/Content/Shelter
@onready var supply_label: Label = $Margin/Content/Supplies
@onready var animal_label: Label = $Margin/Content/Animals
@onready var product_label: Label = $Margin/Content/Products
@onready var status_label: Label = $Margin/Content/Status
@onready var feed_one: Button = $Margin/Content/Feed/One
@onready var feed_batch: Button = $Margin/Content/Feed/Batch
@onready var feed_all: Button = $Margin/Content/Feed/All
@onready var withdraw: Button = $Margin/Content/Feed/Withdraw
@onready var water_button: Button = $Margin/Content/Water
@onready var collect_button: Button = $Margin/Content/Collect
@onready var insulation_button: Button = $Margin/Content/Insulation

var pen: LivestockPen


func _ready() -> void:
	hide()
	set_process(false)
	close_button.pressed.connect(close_panel)
	feed_one.pressed.connect(_deposit.bind(1))
	feed_batch.pressed.connect(_deposit.bind(10))
	feed_all.pressed.connect(_deposit.bind(999))
	withdraw.pressed.connect(_withdraw)
	water_button.pressed.connect(_fill_water)
	collect_button.pressed.connect(_collect)
	insulation_button.pressed.connect(_insulate)
	Inventory.inventory_changed.connect(_refresh)
	Inventory.selected_slot_changed.connect(func(_index: int) -> void: _refresh())
	PlayerRest.rest_changed.connect(_refresh)
	SurvivalFailure.state_changed.connect(_check_can_use)


func open_for(target: LivestockPen) -> void:
	if not is_instance_valid(target) or not target.can_use():
		return
	close_panel()
	var hud := get_parent()
	for name in ["MaintenancePanel", "FoodStoragePanel", "PreservationPanel", "RestPanel", "ResidentDialogue", "VillageOverview", "SkillsPanel", "ChestPanel"]:
		var other := hud.get_node(name)
		if other.visible:
			other.close_panel()
	target.construction.cancel()
	pen = target
	pen.changed.connect(_on_pen_changed)
	status_label.text = pen.last_report
	show()
	set_process(true)
	_refresh()


func _check_can_use() -> void:
	if visible and (not is_instance_valid(pen) or not pen.can_use()):
		close_panel()


func _process(_delta: float) -> void:
	_check_can_use()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close_panel()


func close_panel() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	if is_instance_valid(pen) and pen.changed.is_connected(_on_pen_changed):
		pen.changed.disconnect(_on_pen_changed)
	pen = null
	hide()
	set_process(false)


func _refresh() -> void:
	if not visible or not is_instance_valid(pen):
		return
	var settings := pen.spec()
	var species := pen.species_id()
	title_label.text = "%s   %d/%d dyr" % [BuildCatalog.RECIPES[pen.kind]["name"], pen.animals.size(), settings["capacity"]]
	var temp := LivestockCatalog.shelter_temperature(species, pen.insulated)
	var cold := temp < float(settings["cold_limit"])
	shelter_label.text = "Ly: %s | %.1f °C%s" % ["Vinterisolert" if pen.insulated else "Uisolert", temp, " – for kaldt!" if cold else ""]
	shelter_label.modulate = Color("#ffc697") if cold else Color.WHITE
	var feed_name := ItemDatabase.get_item(settings["feed"]).display_name
	supply_label.text = "Fôr: %d/%d %s | %d d med vinterfôr\nVann: %d/%d | %d per dyr i dag%s" % [pen.feed, settings["feed_capacity"], feed_name.to_lower(), pen.reserve_days(), pen.water, LivestockCatalog.water_capacity(species), LivestockCatalog.water_need(), " | Beiter ute" if LivestockCatalog.can_graze(species) else ""]
	var rows: Array[String] = []
	for animal in pen.animals:
		rows.append("%s %d  •  Helse %d%% | Mat %d%% | Vann %d%% | Prod. %d/%d" % [settings["name"], animal["id"], animal["health"], animal["satiety"], animal["hydration"], animal["progress"], settings["production_goal"]])
	animal_label.text = "\n".join(rows) if not rows.is_empty() else "Ingen dyr ennå – kjøp %s hos landhandleren." % ("høner" if species == "hen" else "sauer")
	if pen.deaths > 0:
		animal_label.text += "\nDyr mistet: %d" % pen.deaths
	animal_label.modulate = Color("#ffc697") if pen.needs_attention() else Color.WHITE
	product_label.text = "%s: %d/%d%s" % [ItemDatabase.get_item(settings["product"]).display_name, pen.product_amount(), settings["product_capacity"], " | Eldste: %d d" % pen.products.remaining_days() if pen.products != null and pen.products.item.is_perishable() else ""]
	var feed_status := pen.feed_status(1)
	for button in [feed_one, feed_batch, feed_all]:
		button.disabled = not feed_status["ok"]
		button.tooltip_text = feed_status["reason"]
	withdraw.disabled = pen.feed <= 0 or Inventory.get_available_capacity(settings["feed"]) <= 0
	feed_all.text = "Lagre alt (%d)" % Inventory.get_amount(settings["feed"])
	var water_status := pen.water_status()
	water_button.disabled = not water_status["ok"]
	water_button.text = "Fyll vanntrau (velg vannkanne)" if water_status["ok"] else ("Vanntrau fullt" if pen.water >= LivestockCatalog.water_capacity(species) else "Fyll vanntrau – " + water_status["reason"])
	var collect_status := pen.collect_status()
	collect_button.disabled = not collect_status["ok"]
	collect_button.text = "Hent %s (%d)" % [ItemDatabase.get_item(settings["product"]).display_name.to_lower(), pen.product_amount()]
	collect_button.tooltip_text = collect_status["reason"]
	var insulation_status := pen.insulation_status()
	insulation_button.disabled = not insulation_status["ok"]
	insulation_button.text = "Vinterisolert" if pen.insulated else "Vinterisoler – %d planker" % settings["insulation_cost"]
	insulation_button.tooltip_text = insulation_status["reason"]


func _on_pen_changed() -> void:
	_refresh()
	if is_instance_valid(pen) and not pen.last_report.is_empty():
		status_label.text = pen.last_report


func _act(result: Dictionary) -> void:
	_refresh()
	status_label.text = result["reason"]


func _deposit(quantity: int) -> void:
	if is_instance_valid(pen):
		_act(pen.deposit_feed(quantity))


func _withdraw() -> void:
	if is_instance_valid(pen):
		_act(pen.withdraw_feed())


func _fill_water() -> void:
	if is_instance_valid(pen):
		_act(pen.fill_water())


func _collect() -> void:
	if is_instance_valid(pen):
		_act(pen.collect_products())


func _insulate() -> void:
	if is_instance_valid(pen):
		_act(pen.upgrade_insulation())
