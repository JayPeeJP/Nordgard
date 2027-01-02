class_name SkillsPanel
extends PanelContainer

@onready var rows: VBoxContainer = $Margin/Content/Scroll/Rows
@onready var close_button: Button = $Margin/Content/Header/Close
var skill_rows: Dictionary = {}


func _ready() -> void:
	hide()
	close_button.pressed.connect(close_panel)
	for id in PlayerSkills.SKILLS:
		var title := Label.new()
		title.add_theme_color_override("font_color", Color("#f5dfad"))
		rows.add_child(title)
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 12
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rows.add_child(bar)
		var detail := Label.new()
		detail.add_theme_font_size_override("font_size", 13)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(detail)
		skill_rows[id] = {"title": title, "bar": bar, "detail": detail}
		if id != PlayerSkills.SKILLS.keys()[-1]:
			rows.add_child(HSeparator.new())
	PlayerSkills.changed.connect(_refresh)
	SurvivalFailure.state_changed.connect(_on_player_state)
	PlayerRest.rest_changed.connect(_on_player_state)


func toggle_panel() -> void:
	if visible:
		close_panel()
		return
	if SurvivalFailure.dead or PlayerRest.is_resting():
		return
	var farm := get_tree().current_scene
	if is_instance_valid(farm) and farm.has_node("Construction"):
		farm.get_node("Construction").cancel()
	for name_ in ["MaintenancePanel", "FoodStoragePanel", "PreservationPanel", "RestPanel", "ResidentDialogue", "VillageOverview", "LivestockPanel", "ChestPanel"]:
		var other := get_parent().get_node(name_)
		if other.visible:
			other.close_panel()
	show()
	_refresh()


func close_panel() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and is_ancestor_of(focus):
		focus.release_focus()
	hide()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("skills_menu"):
		get_viewport().set_input_as_handled()
		toggle_panel()
	elif visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close_panel()


func _on_player_state() -> void:
	if SurvivalFailure.dead or PlayerRest.is_resting():
		close_panel()


func _refresh() -> void:
	if not visible:
		return
	for id in skill_rows:
		var row: Dictionary = skill_rows[id]
		var skill: Dictionary = PlayerSkills.SKILLS[id]
		var current := PlayerSkills.level(id)
		var progress := PlayerSkills.level_progress(id)
		var target := PlayerSkills.level_target(id)
		row.title.text = "%s · Nivå %d · %s" % [skill.name, current, "Maksnivå" if target == 0 else "%d/%d XP" % [progress, target]]
		row.bar.max_value = maxi(target, 1)
		row.bar.value = progress if target > 0 else 1
		var benefits := "Energi −%d%%" % PlayerSkills.energy_saving(id)
		if id in PlayerSkills.TIMED_SKILLS:
			benefits += " | Arbeidstid −%d%%" % PlayerSkills.time_saving(id)
		if not skill.bonus.is_empty():
			benefits += "\n%s: %s" % ["Bonus aktiv" if PlayerSkills.yield_bonus(id) > 0 else "Nivå 6", skill.bonus]
		row.detail.text = "%s\n%s" % [skill.source, benefits]
