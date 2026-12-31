extends PanelContainer

@onready var energy_label: Label = $Margin/Content/Energy
@onready var conditions_label: Label = $Margin/Content/Conditions
@onready var rest_button: Button = $Margin/Content/Rest
@onready var sleep_button: Button = $Margin/Content/Sleep
@onready var morning_button: Button = $Margin/Content/Morning
@onready var progress_bar: ProgressBar = $Margin/Content/Progress
@onready var status_label: Label = $Margin/Content/Status
@onready var close_button: Button = $Margin/Content/Close

var station: BedStation


func _ready() -> void:
	SurvivalFailure.state_changed.connect(_on_survival_changed)
	hide()
	set_process(false)
	PlayerRest.rest_requested.connect(_open)
	PlayerRest.rest_changed.connect(_on_rest_changed)
	PlayerRest.rest_action.connect(_on_action)
	PlayerVitals.vitals_changed.connect(func(_health: float, _satiety: float, _body: float) -> void: _refresh())
	rest_button.pressed.connect(_start.bind(PlayerRest.Mode.RESTING, PlayerRest.REST_MINUTES))
	sleep_button.pressed.connect(_start.bind(PlayerRest.Mode.SLEEPING, PlayerRest.SLEEP_MINUTES))
	morning_button.pressed.connect(_start_morning)
	close_button.pressed.connect(_close_or_cancel)


func _open(target: Node) -> void:
	var candidate := target as BedStation
	if candidate == null or not candidate.can_use():
		return
	station = candidate
	status_label.text = ""
	show()
	set_process(true)
	_refresh()


func _on_rest_changed() -> void:
	# A loaded sleep session reopens its own progress panel. No menu state
	# is needed in the save file; the active session itself is authoritative.
	if PlayerRest.is_resting() and not visible:
		var farm := get_tree().current_scene
		if farm != null:
			_open(farm.get_node_or_null("House/Interior/Bed"))
	_refresh()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_close_or_cancel()


func _process(_delta: float) -> void:
	if not _can_use():
		PlayerRest.cancel()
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


func _close_or_cancel() -> void:
	if PlayerRest.is_resting():
		PlayerRest.cancel()
	close_panel()


func _start(new_mode: PlayerRest.Mode, minutes: int) -> void:
	if not _can_use():
		close_panel()
		return
	if PlayerRest.start(new_mode, minutes):
		status_label.text = "Tiden går raskere. Du kan avbryte når som helst."
	else:
		status_label.text = "Kan ikke hvile nå."


func _start_morning() -> void:
	_start(PlayerRest.Mode.SLEEPING, PlayerRest.get_minutes_until_morning())


func _refresh() -> void:
	if not visible:
		return
	energy_label.text = "Energi: %d %%" % roundi(PlayerRest.energy)
	var multiplier := PlayerRest.get_recovery_multiplier()
	var danger := PlayerRest.get_danger_reason()
	conditions_label.text = "Hus: %.1f °C | Metthet: %d %%" % [HouseClimate.indoor_temperature, roundi(PlayerVitals.satiety)]
	conditions_label.text += "\nHvileeffekt: %d %%" % roundi(multiplier * 100)
	if not danger.is_empty():
		conditions_label.text += "\n" + danger
	var active := PlayerRest.is_resting()
	var disabled := not PlayerRest.can_start()
	rest_button.disabled = disabled
	sleep_button.disabled = disabled
	var morning_minutes := PlayerRest.get_minutes_until_morning()
	morning_button.disabled = disabled or morning_minutes <= 0
	morning_button.text = "Sov til kl. 06:00 (%dt %02dm)" % [floori(morning_minutes / 60.0), morning_minutes % 60] if morning_minutes > 0 else "Sov til kl. 06:00 (tilgjengelig 18–06)"
	progress_bar.visible = active
	close_button.text = "Avbryt (E / Esc)" if active else "Lukk (E / Esc)"
	if active:
		progress_bar.max_value = PlayerRest.duration_minutes
		progress_bar.value = PlayerRest.duration_minutes - PlayerRest.remaining_minutes
		var mode_text := "Sover" if PlayerRest.mode == PlayerRest.Mode.SLEEPING else "Hviler"
		status_label.text = "%s – %dt %02dm igjen" % [mode_text, floori(PlayerRest.remaining_minutes / 60.0), PlayerRest.remaining_minutes % 60]


func _on_action(message: String, _success: bool) -> void:
	if visible:
		status_label.text = message


func _on_survival_changed() -> void:
	if SurvivalFailure.dead:
		close_panel()
