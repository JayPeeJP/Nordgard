class_name FarmConstruction
extends Node2D

const PLOT_SCENE := preload("res://scenes/objects/farm_plot.tscn")
const DROP_SCENE := preload("res://scenes/objects/world_item.tscn")
const REMOVE := "remove"

signal livestock_changed
signal storage_changed

var world: Node2D
var panel: BuildPanel
var structures: Dictionary = {} # Vector2i -> StaticBody2D; cell identity persists
var selection := ""
var vertical := false
var preview_cell := Vector2i.ZERO


func _ready() -> void:
	world = get_parent()
	panel = world.get_node("UI/ScreenUI/HUD/BuildPanel")
	panel.configure(self)
	Inventory.inventory_changed.connect(_refresh_menu)
	HouseClimate.shelter_changed.connect(func(_inside: bool) -> void: _cancel_if_unavailable())
	PlayerRest.rest_changed.connect(_cancel_if_unavailable)
	SurvivalFailure.state_changed.connect(_cancel_if_unavailable)
	set_process(false)


func can_act() -> bool:
	return is_instance_valid(world) and world.location == "farm" and not HouseClimate.player_inside and not SurvivalFailure.dead and not PlayerRest.is_resting()


func player_near(point: Vector2, reach: float = BuildCatalog.REACH) -> bool:
	return world.player.global_position.distance_to(point) <= reach


func has_workbench_near() -> bool:
	if not can_act():
		return false
	for piece in structures.values():
		if piece is BuildPiece and piece.kind == "workbench" and player_near(piece.position, BuildCatalog.WORKBENCH_REACH):
			return true
	return false


func is_active() -> bool:
	return not selection.is_empty() or (is_instance_valid(panel) and panel.menu.visible)


func open_menu() -> void:
	if not can_act():
		return
	cancel()
	var hud: Node = world.hud
	for panel_name in ["MaintenancePanel", "FoodStoragePanel", "PreservationPanel", "RestPanel", "ResidentDialogue", "VillageOverview", "SkillsPanel", "LivestockPanel", "ChestPanel"]:
		var other := hud.get_node(panel_name)
		if other.visible:
			other.close_panel()
	panel.open_menu()
	set_process(true)


func toggle_menu() -> void:
	if is_active():
		cancel()
	else:
		open_menu()


func cancel() -> void:
	selection = ""
	vertical = false
	if is_instance_valid(panel):
		panel.close_all()
	set_process(false)
	queue_redraw()


func _cancel_if_unavailable() -> void:
	if is_active() and not can_act():
		cancel()


func begin_placement(kind: String) -> void:
	if not can_act() or (kind != REMOVE and not BuildCatalog.RECIPES.has(kind)):
		return
	selection = kind
	vertical = false
	panel.show_placement()
	set_process(true)
	_update_preview()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("build_menu"):
		get_viewport().set_input_as_handled()
		toggle_menu()
	elif is_active() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		get_viewport().set_input_as_handled()
		cancel()
	elif not selection.is_empty() and BuildCatalog.rotatable(selection) and event.is_action_pressed("build_rotate"):
		get_viewport().set_input_as_handled()
		vertical = not vertical
		_update_preview()


func _unhandled_input(event: InputEvent) -> void:
	if selection.is_empty():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		# Use this event's actual canvas position, not a stale preview frame.
		var cell := BuildCatalog.cell_at(get_global_transform_with_canvas().affine_inverse() * event.position)
		var result := remove_at(cell) if selection == REMOVE else build_at(selection, cell, vertical)
		report(result["reason"], result["ok"])
		_update_preview()


func _process(_delta: float) -> void:
	if not can_act():
		cancel()
	elif not selection.is_empty():
		_update_preview()
	elif panel.menu.visible:
		panel.refresh_menu()


func _update_preview() -> void:
	if selection.is_empty():
		return
	preview_cell = BuildCatalog.cell_at(get_global_mouse_position())
	var status := removal_status(preview_cell) if selection == REMOVE else placement_status(selection, preview_cell, vertical)
	panel.update_preview(status, selection, vertical)
	queue_redraw()


func _draw() -> void:
	if selection.is_empty():
		return
	var result := removal_status(preview_cell) if selection == REMOVE else placement_status(selection, preview_cell, vertical)
	var tint := Color(0.25, 0.9, 0.35, 0.38) if result["ok"] else Color(0.95, 0.2, 0.2, 0.38)
	var rect := BuildCatalog.footprint(selection, preview_cell)
	if selection == REMOVE:
		var anchor := anchor_at(preview_cell)
		var body: StaticBody2D = structures.get(anchor)
		if body != null:
			rect = BuildCatalog.footprint("plot" if body is FarmPlot else body.kind, anchor)
	draw_rect(rect, tint)
	draw_rect(rect, Color(tint, 1.0), false, 2.0)
	if selection != REMOVE:
		draw_rect(BuildCatalog.collision_rect(selection, preview_cell, vertical), Color(tint, 0.8), false, 2.0)


func _result(ok: bool, reason: String) -> Dictionary:
	return {"ok": ok, "reason": reason}


func _live_tree_names() -> Array:
	var names: Array = []
	for child in world.get_children():
		if child is FarmTree and child.health > 0 and not child.is_queued_for_deletion():
			names.append(String(child.name))
	return names


# The registry stores anchor cells only; every occupied tile is reserved.
func anchor_at(cell: Vector2i) -> Vector2i:
	if structures.has(cell):
		return cell
	for anchor: Vector2i in structures:
		var body: StaticBody2D = structures[anchor]
		if body is LivestockPen and cell in BuildCatalog.occupied_cells(body.kind, anchor):
			return anchor
	return cell


func first_available_pen(species: String) -> LivestockPen:
	var cells: Array = structures.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for cell in cells:
		var body: StaticBody2D = structures[cell]
		if body is LivestockPen and body.species_id() == species and body.has_room():
			return body
	return null


func pens() -> Array[LivestockPen]:
	var result: Array[LivestockPen] = []
	for body in structures.values():
		if body is LivestockPen:
			result.append(body)
	return result


func chests() -> Array[StorageChest]:
	var result: Array[StorageChest] = []
	for body in structures.values():
		if body is StorageChest:
			result.append(body)
	return result


func placement_status(kind: String, cell: Vector2i, rotated: bool = false) -> Dictionary:
	if not can_act():
		return _result(false, "Du må være ute på gården.")
	if not BuildCatalog.RECIPES.has(kind) or (rotated and not BuildCatalog.rotatable(kind)):
		return _result(false, "Ukjent konstruksjon.")
	if not BuildCatalog.site_allowed(cell, BuildCatalog.reserved_rects(world, _live_tree_names()), kind):
		return _result(false, "Plassen er sperret eller utenfor gården.")
	if structures.size() >= BuildCatalog.MAX_STRUCTURES:
		return _result(false, "Gården har nådd byggegrensen.")
	for occupied in BuildCatalog.occupied_cells(kind, cell):
		if structures.has(anchor_at(occupied)):
			return _result(false, "Plassen er opptatt.")
	if not player_near(BuildCatalog.structure_center(kind, cell)):
		return _result(false, "Gå nærmere byggeplassen.")
	if BuildCatalog.footprint(kind, cell).intersects(BuildCatalog.player_rect(world.player.global_position)):
		return _result(false, "Du står for nær byggeplassen.")
	for child in world.get_children():
		if child is WorldItem and not child.is_queued_for_deletion() and BuildCatalog.footprint(kind, cell).grow(12).has_point(child.global_position):
			return _result(false, "Plukk opp varen på bakken først.")
	var recipe: Dictionary = BuildCatalog.RECIPES[kind]
	if not Inventory.has_item(recipe["material"], recipe["cost"]):
		return _result(false, "Du mangler byggematerialer.")
	if PlayerRest.energy < PlayerSkills.energy_cost(PlayerSkills.CRAFTING, BuildCatalog.BUILD_ENERGY):
		return _result(false, "Du er for sliten til å bygge.")
	return _result(true, "Klar til å bygge.")


func build_at(kind: String, cell: Vector2i, rotated := false) -> Dictionary:
	var status := placement_status(kind, cell, rotated)
	if not status["ok"]:
		return status
	var recipe: Dictionary = BuildCatalog.RECIPES[kind]
	if not Inventory.remove_item(recipe["material"], recipe["cost"]):
		return _result(false, "Du mangler byggematerialer.")
	_spawn(kind, cell, rotated, false)
	PlayerSkills.spend_work_energy(PlayerSkills.CRAFTING, BuildCatalog.BUILD_ENERGY)
	PlayerSkills.gain(PlayerSkills.CRAFTING, 6)
	return _result(true, "%s bygget." % recipe["name"])


func _spawn(kind: String, cell: Vector2i, rotated: bool, opened: bool) -> StaticBody2D:
	var body: StaticBody2D
	if kind == "plot":
		body = PLOT_SCENE.instantiate() as FarmPlot
		body.position = BuildCatalog.center(cell)
	elif kind == "chest":
		var chest := StorageChest.new()
		chest.configure(kind, cell, rotated, opened, self)
		chest.changed.connect(storage_changed.emit)
		body = chest
	elif kind in ["coop", "barn"]:
		var pen := LivestockPen.new()
		pen.configure(kind, cell, rotated, opened, self)
		pen.changed.connect(livestock_changed.emit)
		body = pen
	else:
		var piece := BuildPiece.new()
		piece.configure(kind, cell, rotated, opened, self)
		body = piece
	body.name = "Build_%d_%d" % [cell.x, cell.y]
	structures[cell] = body
	add_child(body)
	if body is LivestockPen:
		livestock_changed.emit()
	elif body is StorageChest:
		storage_changed.emit()
	return body


func removal_status(cell: Vector2i) -> Dictionary:
	cell = anchor_at(cell)
	var body: StaticBody2D = structures.get(cell)
	if not can_act() or not player_near(body.position if body != null else BuildCatalog.center(cell)):
		return _result(false, "Gå nærmere på gården.")
	if body == null:
		return _result(false, "Du kan bare rive egne bygg.")
	if body is FarmPlot and is_instance_valid(body.current_crop):
		return _result(false, "Høst eller fjern avlingen først.")
	if body is StorageChest and not body.can_demolish():
		return _result(false, "Tøm kista før du river den.")
	if body is LivestockPen and not body.can_demolish():
		return _result(false, "Huset må være tomt for dyr, fôr og produkter.")
	if PlayerRest.energy < PlayerSkills.energy_cost(PlayerSkills.CRAFTING, BuildCatalog.REMOVE_ENERGY):
		return _result(false, "Du er for sliten til å rive.")
	return _result(true, "Riv og få tilbake noen materialer.")


func remove_at(cell: Vector2i) -> Dictionary:
	var status := removal_status(cell)
	if not status["ok"]:
		return status
	cell = anchor_at(cell)
	var body: StaticBody2D = structures[cell]
	var kind: String = "plot" if body is FarmPlot else body.kind
	var recipe: Dictionary = BuildCatalog.RECIPES[kind]
	structures.erase(cell)
	remove_child(body)
	body.queue_free()
	if body is LivestockPen:
		livestock_changed.emit()
	if body is StorageChest:
		storage_changed.emit()
	var overflow := Inventory.add_item(recipe["material"], recipe["refund"])
	if overflow > 0:
		var drop := DROP_SCENE.instantiate() as WorldItem
		drop.setup(ItemDatabase.get_item(recipe["material"]), overflow)
		world.add_child(drop)
		drop.global_position = world.player.global_position
	PlayerSkills.spend_work_energy(PlayerSkills.CRAFTING, BuildCatalog.REMOVE_ENERGY)
	return _result(true, "%s revet. %d materiale tilbake%s." % [recipe["name"], recipe["refund"], " (rest på bakken)" if overflow > 0 else ""])


func toggle_gate(cell: Vector2i) -> Dictionary:
	var piece = structures.get(cell)
	if not can_act() or not player_near(BuildCatalog.center(cell), 58.0) or not piece is BuildPiece or piece.kind != "gate":
		return _result(false, "Gå nærmere grinda.")
	if piece.opened and BuildCatalog.collision_rect("gate", cell, piece.vertical).intersects(BuildCatalog.player_rect(world.player.global_position)):
		return _result(false, "Flytt deg ut av grinda først.")
	piece.opened = not piece.opened
	piece._update_collision()
	return _result(true, "Grind åpnet." if piece.opened else "Grind lukket.")


func craft_status(item_id: String = "plank") -> Dictionary:
	if not BuildCatalog.CRAFT_RECIPES.has(item_id):
		return _result(false, "Ukjent oppskrift.")
	if not has_workbench_near():
		return _result(false, "Gå til en arbeidsbenk først.")
	if PlayerRest.energy < PlayerSkills.energy_cost(PlayerSkills.CRAFTING, BuildCatalog.CRAFT_ENERGY):
		return _result(false, "Du er for sliten til å lage noe.")
	var recipe: Dictionary = BuildCatalog.CRAFT_RECIPES[item_id]
	if not Inventory.has_item(recipe["material"], recipe["cost"]):
		return _result(false, "Du mangler materialer.")
	if Inventory.plan_exchange(recipe["material"], recipe["cost"], item_id, recipe["amount"]).is_empty():
		return _result(false, "Ikke nok plass i hurtiglinjen.")
	return _result(true, "Klar til å lage.")


func craft_item(item_id: String) -> Dictionary:
	var status := craft_status(item_id)
	if not status["ok"]:
		return status
	var recipe: Dictionary = BuildCatalog.CRAFT_RECIPES[item_id]
	var plan := Inventory.plan_exchange(recipe["material"], recipe["cost"], item_id, recipe["amount"])
	if plan.is_empty():
		return _result(false, "Ikke nok plass i hurtiglinjen.")
	Inventory.apply_exchange(plan)
	PlayerSkills.spend_work_energy(PlayerSkills.CRAFTING, BuildCatalog.CRAFT_ENERGY)
	PlayerSkills.gain(PlayerSkills.CRAFTING, 3 if item_id == "plank" else 6)
	return _result(true, "Laget %d %s." % [recipe["amount"], "planker" if item_id == "plank" else ItemDatabase.get_item(item_id).display_name.to_lower()])


func craft_planks() -> Dictionary:
	return craft_item("plank")


func report(message: String, success: bool) -> void:
	if is_instance_valid(panel):
		panel.report(message, success)


func _refresh_menu() -> void:
	if is_instance_valid(panel) and panel.menu.visible:
		panel.refresh_menu()


func capture_state() -> Array:
	var result: Array = []
	var cells: Array = structures.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for cell: Vector2i in cells:
		var body: StaticBody2D = structures[cell]
		var entry := {"cell": [cell.x, cell.y], "kind": "plot" if body is FarmPlot else body.kind, "vertical": false, "opened": false}
		if body is FarmPlot:
			entry["plot"] = body.capture_state()
		else:
			entry["vertical"] = body.vertical
			entry["opened"] = body.opened
			if body is LivestockPen:
				entry["livestock"] = body.capture_livestock()
			elif body is StorageChest:
				entry["storage"] = body.capture_storage()
		result.append(entry)
	return result


# Restore only after SaveManager has validated the complete snapshot.
func restore_state(entries: Array) -> void:
	cancel()
	world.hud.chest_panel.close_panel()
	for body in structures.values():
		remove_child(body)
		body.queue_free()
	structures.clear()
	for entry: Dictionary in entries:
		var cell := Vector2i(int(entry["cell"][0]), int(entry["cell"][1]))
		var body := _spawn(entry["kind"], cell, entry["vertical"], entry["opened"])
		if body is FarmPlot:
			body.restore_state(entry["plot"])
		elif body is LivestockPen:
			body.restore_livestock(entry["livestock"])
		elif body is StorageChest:
			body.restore_storage(entry["storage"])
	livestock_changed.emit()
	storage_changed.emit()
