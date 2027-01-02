class_name BuildPiece
extends StaticBody2D

var kind := ""
var vertical := false
var opened := false
var construction: Node
var cell := Vector2i.ZERO


func configure(type: String, grid_cell: Vector2i, rotated: bool, gate_open: bool, manager: Node) -> void:
	kind = type
	cell = grid_cell
	vertical = rotated
	opened = gate_open
	construction = manager
	position = BuildCatalog.structure_center(kind, cell)
	var shape := RectangleShape2D.new()
	shape.size = BuildCatalog.collision_size(kind, vertical)
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)
	collision_mask = 0
	_update_collision()


func _update_collision() -> void:
	collision_layer = 4 if kind == "gate" and opened else (5 if kind in ["workbench", "gate", "coop", "barn", "chest"] else 1)
	queue_redraw()


func can_use() -> bool:
	return is_instance_valid(construction) and construction.can_act() and construction.player_near(position, 58.0) and kind in ["workbench", "gate"]


func interact() -> void:
	if not can_use():
		return
	if kind == "workbench":
		construction.open_menu()
	elif kind == "gate":
		var result: Dictionary = construction.toggle_gate(cell)
		construction.report(result["reason"], result["ok"])


func _draw() -> void:
	var dark := Color("#39271c")
	var wood := Color("#8e6037")
	var light := Color("#c99858")
	if kind == "workbench":
		draw_rect(Rect2(-22, -16, 44, 32), dark)
		draw_rect(Rect2(-18, -13, 36, 22), wood)
		draw_rect(Rect2(-18, -13, 36, 4), light)
		for x in [-14, 11]:
			draw_rect(Rect2(x, 9, 5, 11), dark)
		draw_rect(Rect2(-9, -8, 18, 8), Color("#b3b0a2"))
		draw_rect(Rect2(3, -5, 12, 4), dark)
		var font := ThemeDB.fallback_font
		var caption := "E: Arbeidsbenk"
		draw_string_outline(font, Vector2(-font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x / 2, -23), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, dark)
		draw_string(font, Vector2(-font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x / 2, -23), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	else:
		draw_set_transform(Vector2.ZERO, PI / 2 if vertical else 0.0)
		for x in [-24, 18]:
			draw_rect(Rect2(x, -9, 6, 18), dark)
			draw_rect(Rect2(x + 1, -8, 4, 8), light)
		if kind == "gate" and opened:
			draw_rect(Rect2(-19, -8, 7, 16), wood)
			draw_rect(Rect2(-18, -6, 4, 12), light)
		else:
			draw_rect(Rect2(-19, -7, 38, 5), wood)
			draw_rect(Rect2(-19, 2, 38, 5), wood)
			draw_line(Vector2(-18, -6), Vector2(18, -6), light, 2)
			if kind == "gate":
				draw_line(Vector2(-17, 6), Vector2(17, -6), light, 3)
				draw_circle(Vector2(13, 0), 2.0, Color("#dbc46f"))
		draw_set_transform(Vector2.ZERO)
