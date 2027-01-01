extends PanelContainer

@onready var heat_label: Label = $Margin/Content/Heat
@onready var selection_label: Label = $Margin/Content/Selection
@onready var start_one: Button = $Margin/Content/Start/One
@onready var start_batch: Button = $Margin/Content/Start/Batch
@onready var rack_label: Label = $Margin/Content/Rack
@onready var progress_bar: ProgressBar = $Margin/Content/Progress
@onready var collect_button: Button = $Margin/Content/Collect
@onready var status_label: Label = $Margin/Content/Status
@onready var close_button: Button = $Margin/Content/Close

var station: PreservationStation


func _ready() -> void:
	SurvivalFailure.state_changed.connect(_on_survival_changed)
	hide()
	set_process(false)
	FoodPreservation.rack_requested.connect(_open)
	FoodPreservation.rack_changed.connect(_refresh)
	FoodPreservation.preservation_action.connect(_on_action)
	Inventory.inventory_changed.connect(_refresh)
	Inventory.selected_slot_changed.connect(func(_index: int) -> void: _refresh())
	HouseClimate.stove_changed.connect(func(_minutes: int) -> void: _refresh())
	start_one.pressed.connect(_start.bind(1))
	start_batch.pressed.connect(_start.bind(FoodPreservation.CAPACITY))
	collect_button.pressed.connect(_collect)
	close_button.pressed.connect(close_panel)
	progress_bar.max_value = FoodPreservation.REQUIRED_HEAT_MINUTES


func _open(target: Node) -> void:
	var candidate := target as PreservationStation
	if candidate == null or not candidate.can_use():
		return
	station = candidate
	status_label.text = ""
	show()
	set_process(true)
	_refresh()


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
	heat_label.text = "Vedovn: Brenner" if HouseClimate.is_burning() else "Vedovn: Slukket – tenn den for å tørke"
	var selected := Inventory.get_selected_slot()
	var valid := selected != null and FoodPreservation.RECIPES.has(selected.item.item_id)
	selection_label.text = "Velg potet, gulrot, rå fisk eller rått viltkjøtt"
	if valid:
		var output := ItemDatabase.get_item(FoodPreservation.RECIPES[selected.item.item_id])
		selection_label.text = "%s × %d → %s" % [selected.item.display_name, selected.amount, output.display_name]
	start_one.disabled = not FoodPreservation.can_start()
	start_batch.disabled = start_one.disabled
	var contents := FoodPreservation.contents
	progress_bar.value = FoodPreservation.heated_minutes
	if contents == null:
		rack_label.text = "Tørkestativet er tomt (maks %d)." % FoodPreservation.CAPACITY
		collect_button.text = "Ta ut"
		collect_button.disabled = true
		return
	var state := "Ferdig" if FoodPreservation.is_ready() else ("Tørker" if HouseClimate.is_burning() else "På pause")
	rack_label.text = "%s: %s × %d\nVarme: %d / %d min | Eldste: opptil %d d" % [state, contents.item.display_name, contents.amount, FoodPreservation.heated_minutes, FoodPreservation.REQUIRED_HEAT_MINUTES, contents.remaining_days()]
	collect_button.text = "Hent tørket mat" if FoodPreservation.is_ready() else "Ta tilbake rå mat"
	collect_button.disabled = Inventory.get_available_capacity(contents.item.item_id) == 0


func _start(quantity: int) -> void:
	if not _can_use():
		close_panel()
		return
	var moved := FoodPreservation.start_selected(quantity)
	status_label.text = "La %d på tørkestativet." % moved if moved > 0 else "Kan ikke starte tørking."


func _collect() -> void:
	if not _can_use():
		close_panel()
		return
	var moved := FoodPreservation.collect()
	status_label.text = "Tok ut %d." % moved if moved > 0 else "Ingen plass i sekken."


func _on_action(message: String, _success: bool) -> void:
	if visible:
		status_label.text = message


func _on_survival_changed() -> void:
	if SurvivalFailure.dead:
		close_panel()
