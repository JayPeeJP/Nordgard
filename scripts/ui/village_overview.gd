class_name VillageOverview
extends PanelContainer

@onready var title_label: Label = $Margin/Content/Header/Title
@onready var rows: VBoxContainer = $Margin/Content/Scroll/Rows
@onready var close_button: Button = $Margin/Content/Header/Close
var labels: Dictionary = {}


func _ready() -> void:
	hide()
	close_button.pressed.connect(close_panel)
	for id in VillageSocial.PROFILES:
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(label)
		labels[id] = label
		if id != VillageSocial.PROFILES.keys()[-1]:
			rows.add_child(HSeparator.new())
	VillageLife.life_changed.connect(_refresh)
	VillageSocial.resident_changed.connect(_refresh)
	SurvivalFailure.state_changed.connect(_on_player_state)


func open_panel() -> void:
	if SurvivalFailure.dead or PlayerRest.is_resting():
		return
	show()
	_refresh()


func close_panel() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()
	hide()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close_panel()


func _on_player_state() -> void:
	if SurvivalFailure.dead:
		close_panel()


func _refresh(_id: String = "") -> void:
	if not visible:
		return
	title_label.text = "Bygda – %d/%d i live" % [VillageLife.live_count(), VillageSocial.PROFILES.size()]
	for id in labels:
		var label: Label = labels[id]
		var profile: ResidentProfile = VillageSocial.PROFILES[id]
		var line := "%s – %s\n%s" % [profile.display_name, profile.occupation, VillageLife.status_text(id)]
		if VillageLife.is_alive(id):
			line += "\n" + VillageLife.request_text(id, "food") + "\n" + VillageLife.request_text(id, "wood")
		label.text = line
		label.modulate = Color(0.95, 0.65, 0.48) if not VillageLife.is_alive(id) else (Color(1.0, 0.85, 0.55) if VillageLife.needs_help(id) else Color.WHITE)
