extends Control

@onready var cause_label: Label = $Center/Panel/Margin/Content/Cause
@onready var date_label: Label = $Center/Panel/Margin/Content/Date
@onready var load_button: Button = $Center/Panel/Margin/Content/Load
@onready var new_button: Button = $Center/Panel/Margin/Content/New
@onready var confirm_container: VBoxContainer = $Center/Panel/Margin/Content/Confirm
@onready var confirm_button: Button = $Center/Panel/Margin/Content/Confirm/Start
@onready var cancel_button: Button = $Center/Panel/Margin/Content/Confirm/Cancel
@onready var status_label: Label = $Center/Panel/Margin/Content/Status


func _ready() -> void:
	SurvivalFailure.state_changed.connect(_refresh)
	SaveManager.status_changed.connect(_on_status)
	load_button.pressed.connect(_load_last)
	new_button.pressed.connect(_ask_new)
	confirm_button.pressed.connect(_start_new)
	cancel_button.pressed.connect(_cancel_new)
	_refresh()


func _refresh() -> void:
	if not SurvivalFailure.dead:
		hide()
		return
	cause_label.text = "Dødsårsak: " + SurvivalFailure.cause
	date_label.text = "År %d · %s, dag %d · %s" % [GameTime.year, GameTime.get_season(), GameTime.get_day_of_season(), GameTime.get_time_string()]
	load_button.disabled = not SaveManager.has_recovery_file()
	status_label.text = "Ingen tidligere lagring funnet." if load_button.disabled else ""
	confirm_container.hide()
	new_button.show()
	new_button.disabled = false
	show()
	if load_button.disabled:
		new_button.grab_focus()
	else:
		load_button.grab_focus()


func _on_status(message: String, _success: bool) -> void:
	if visible and SurvivalFailure.dead:
		status_label.text = message


func _load_last() -> void:
	if not SurvivalFailure.dead:
		return
	load_button.disabled = true
	new_button.disabled = true
	status_label.text = "Laster spillet …"
	var success := await SaveManager.load_game()
	if not success and is_instance_valid(self):
		load_button.disabled = not SaveManager.has_recovery_file()
		new_button.disabled = false


func _ask_new() -> void:
	if not SurvivalFailure.dead:
		return
	new_button.hide()
	confirm_container.show()
	load_button.disabled = true
	confirm_button.grab_focus()


func _cancel_new() -> void:
	confirm_container.hide()
	new_button.show()
	load_button.disabled = not SaveManager.has_recovery_file()
	new_button.grab_focus()


func _start_new() -> void:
	if not SurvivalFailure.dead:
		return
	confirm_button.disabled = true
	cancel_button.disabled = true
	var success := await SaveManager.start_new_game()
	if not success and is_instance_valid(self):
		confirm_button.disabled = false
		cancel_button.disabled = false
