class_name Crop
extends Node2D

const WORLD_ITEM_SCENE := preload(
	"res://scenes/objects/world_item.tscn"
)

signal harvested
signal cleared

enum State {
	PLANTED,
	SPROUT,
	YOUNG,
	MATURE,
	READY,
	OVERRIPE,
	ROTTEN,
	DEAD
}

@export var days_to_grow: int = 8
@export var harvest_window: int = 3
@export var overripe_days: int = 2
@export var max_harvest: int = 6
@export var crop_name: String = ""
@export var harvest_item_id: String = ""

var farm_plot: Node = null
var planted_day: int = 0
var last_processed_day: int = 0

var crop_health: float = 100.0
var dry_stress_days: int = 0
var wet_stress_days: int = 0

var state: State = State.PLANTED


func _ready() -> void:
	planted_day = GameTime.total_day
	last_processed_day = planted_day


# FarmPlot calls this only after today's soil moisture has been calculated.
func advance_day() -> void:
	if last_processed_day == GameTime.total_day or is_queued_for_deletion():
		return
	last_processed_day = GameTime.total_day

	if state == State.DEAD or state == State.ROTTEN:
		print_crop_status()
		return

	apply_temperature_effects()
	apply_moisture_effects()
	if crop_health <= 0.0:
		crop_health = 0.0
		state = State.DEAD
		print(crop_name, "avlingen døde.")
	else:
		update_growth_stage()

	update_visual()
	print_crop_status()


func interact() -> void:
	match state:
		State.READY, State.OVERRIPE:
			harvest()
		State.ROTTEN, State.DEAD:
			clear_crop()
		_:
			print_crop_status()


func print_crop_status() -> void:
	pass


func update_visual() -> void:
	queue_redraw()


# Draw each crop in the existing 39 x 38 plot footprint, so art never
# changes collision or harvest reach. Geometry and palette are original.
func _draw() -> void:
	var base := Vector2(0, 10)
	var dying := state == State.DEAD or state == State.ROTTEN
	var overripe := state == State.OVERRIPE
	var ready := state == State.READY
	if state == State.PLANTED:
		for x in [-8, 0, 8]:
			draw_circle(base + Vector2(x, -4), 3, Color("#513924"), true)
			draw_circle(base + Vector2(x, -5), 1.6, Color("#bd9261"), true)
		return
	var growth := 0.40 if state == State.SPROUT else (0.68 if state == State.YOUNG else 1.0)
	var green := Color("#548646").lerp(Color("#a19a49"), 1.0 - clampf(crop_health / 100.0, 0.0, 1.0))
	if overripe:
		green = Color("#9e8743")
	elif dying:
		green = Color("#746044") if state == State.DEAD else Color("#665039")
	draw_circle(base - Vector2(0, 3), 11.0 * growth, Color("#3b3225aa"), true)
	if harvest_item_id == "oats":
		_draw_oats(base, growth, green, ready or overripe, dying)
	elif harvest_item_id == "carrot":
		_draw_carrot(base, growth, green, ready or overripe, dying)
	else:
		_draw_potato(base, growth, green, ready or overripe, dying)
	# A small gold seed-shaped marker is consistently readable as ready;
	# overripe is amber, dead/rotten have no harvest marker.
	if ready or overripe:
		var tint := Color("#f4d37a") if ready else Color("#c68b45")
		draw_colored_polygon(PackedVector2Array([Vector2(14, -19), Vector2(18, -15), Vector2(14, -11), Vector2(10, -15)]), Color("#392e25"))
		draw_colored_polygon(PackedVector2Array([Vector2(14, -18), Vector2(17, -15), Vector2(14, -12), Vector2(11, -15)]), tint)
	if state == State.ROTTEN:
		for x in [-8, 7]:
			draw_circle(base + Vector2(x, 1), 2.8, Color("#42352b"), true)


func _leaf(root: Vector2, tip: Vector2, width: float, tint: Color) -> void:
	var side := (tip - root).normalized().orthogonal() * width
	var middle := root.lerp(tip, 0.54)
	draw_colored_polygon(PackedVector2Array([root, middle + side, tip, middle - side]), tint.darkened(0.26))
	draw_colored_polygon(PackedVector2Array([root, middle + side * 0.82, tip, middle]), tint.lightened(0.16))
	draw_line(root, tip, tint.darkened(0.12), 1.0, true)


func _draw_potato(base: Vector2, growth: float, tint: Color, ripe: bool, dying: bool) -> void:
	if ripe or dying:
		for offset in [Vector2(-9, -1), Vector2(2, 3), Vector2(10, -2)]:
			draw_circle(base + offset, 4.2, Color("#694b32"), true)
			draw_circle(base + offset - Vector2(0, 1), 3.3, Color("#b28c59") if not dying else Color("#6c4f36"), true)
	for i in range(5):
		var root := base + Vector2((i - 2) * 2.1, -2)
		var tip := root + Vector2((i - 2) * 6, -20 + absf(i - 2) * 3) * growth
		if dying:
			tip.y = root.y - 6.0 - i % 2 * 3
		draw_line(root, tip, tint.darkened(0.24), 1.7, true)
		_leaf(root, tip, 5.0 * growth, tint)
		if growth == 1.0 and not ripe and not dying and i % 2 == 0:
			draw_circle(tip, 2.1, Color("#d8c8df"), true)
			draw_circle(tip, 0.8, Color("#ead184"), true)


func _draw_carrot(base: Vector2, growth: float, tint: Color, ripe: bool, dying: bool) -> void:
	for i in range(3):
		var root := base + Vector2((i - 1) * 9, 0)
		if ripe or dying:
			var orange := Color("#ad6741") if dying else Color("#e5a053")
			draw_colored_polygon(PackedVector2Array([root + Vector2(-4, -4), root + Vector2(4, -4), root + Vector2(0, 7)]), orange.darkened(0.15))
			draw_line(root + Vector2(-2, -3), root + Vector2(-1, 3), orange.lightened(0.17), 1.2, true)
		for j in range(3):
			var tip := root + Vector2((j - 1) * 6, -22 + absf(j - 1) * 5) * growth
			if dying:
				tip.y = root.y - 4 - j % 2 * 4
			_leaf(root, tip, 2.8 * growth, tint)
			_leaf(root.lerp(tip, 0.45), tip + Vector2(4, 2), 1.9 * growth, tint)


func _draw_oats(base: Vector2, growth: float, tint: Color, ripe: bool, dying: bool) -> void:
	var grain := Color("#d6b76c") if ripe else tint.lightened(0.21)
	if dying:
		grain = tint.darkened(0.16)
	for i in range(5):
		var root := base + Vector2((i - 2) * 4.4, 0)
		var tip := root + Vector2((i - 2) * 2.2, -26 + absf(i - 2) * 2) * growth
		if dying:
			tip = root + Vector2((i - 2) * 5, -9)
		draw_line(root, tip, tint, 1.8, true)
		_leaf(root.lerp(tip, 0.35), root.lerp(tip, 0.65) + Vector2(-5, 0), 1.8, tint)
		if growth == 1.0:
			for j in range(3):
				var ear := tip + Vector2(-2 if j % 2 else 2, j * 3)
				draw_circle(ear, 1.9, grain, true)


func get_crop_age() -> int:
	return GameTime.total_day - planted_day


func apply_temperature_effects() -> void:
	var temperature := Weather.current_temperature
	var damage: float = 0.0

	if temperature < -5.0:
		damage = 25.0
	elif temperature < 0.0:
		damage = 15.0
	elif temperature > 30.0:
		damage = 10.0
	elif temperature > 25.0:
		damage = 5.0

	if damage > 0:
		crop_health -= damage

		print(
			"Temperaturen skadet planten med ",
			damage,
			" helse. Temperatur: ",
			roundi(temperature),
			"°C"
		)


func apply_moisture_effects() -> void:
	if farm_plot == null:
		return

	var soil_moisture: float = farm_plot.soil_moisture

	if soil_moisture < 35.0:
		dry_stress_days += 1
		wet_stress_days = 0

	elif soil_moisture > 85.0:
		wet_stress_days += 1
		dry_stress_days = 0

	else:
		dry_stress_days = 0
		wet_stress_days = 0

	apply_dry_stress(soil_moisture)
	apply_wet_stress(soil_moisture)


func apply_dry_stress(soil_moisture: float) -> void:
	if dry_stress_days < 2:
		return

	var damage: float = 0.0

	if soil_moisture <= 10.0:
		damage = 20.0
	elif soil_moisture <= 20.0:
		damage = 10.0
	elif soil_moisture < 35.0:
		damage = 5.0

	if damage > 0:
		crop_health -= damage

		print(
			"Tørke skadet planten med ",
			damage,
			" helse."
		)


func apply_wet_stress(soil_moisture: float) -> void:
	if wet_stress_days < 3:
		return

	var damage: float = 0.0

	if soil_moisture >= 95.0:
		damage = 10.0
	elif soil_moisture > 85.0:
		damage = 5.0

	if damage > 0:
		crop_health -= damage

		print(
			"For våt jord skadet planten med ",
			damage,
			" helse."
		)


func calculate_harvest() -> int:
	var amount: int

	if crop_health >= 80.0:
		amount = max_harvest
	elif crop_health >= 60.0:
		amount = max(max_harvest - 1, 1)
	elif crop_health >= 40.0:
		amount = max(max_harvest - 2, 1)
	elif crop_health >= 20.0:
		amount = max(max_harvest - 4, 1)
	else:
		amount = 0

	if state == State.OVERRIPE:
		var overripe_start := days_to_grow + harvest_window
		var days_overripe := get_crop_age() - overripe_start + 1

		amount -= days_overripe

	if state == State.READY and crop_health >= 80.0 and amount > 0:
		amount += PlayerSkills.yield_bonus(PlayerSkills.FARMING)
	return max(amount, 0)


func clear_crop() -> void:
	if is_queued_for_deletion():
		return
	if state != State.ROTTEN and state != State.DEAD:
		print("Denne planten skal ikke ryddes bort.")
		return

	print("Den døde/råtne planten ble ryddet bort.")

	PlayerSkills.spend_work_energy(PlayerSkills.FARMING, PlayerRest.CLEAR_COST)
	cleared.emit()
	queue_free()


func drop_harvest(amount: int) -> void:
	var item_data: ItemData = ItemDatabase.get_item(harvest_item_id)

	if item_data == null:
		print("Ukjent harvest item: ", harvest_item_id)
		return

	var world_item := WORLD_ITEM_SCENE.instantiate()

	get_tree().current_scene.add_child(world_item)

	world_item.global_position = global_position + Vector2(24, 0)
	world_item.setup(item_data, amount)

	print(
		"Ikke plass i inventory. ",
		amount,
		" ",
		item_data.display_name.to_lower(),
		" ligger igjen på bakken."
	)


func harvest() -> void:
	if is_queued_for_deletion():
		return
	if state != State.READY and state != State.OVERRIPE:
		print("Avlingen er ikke klar for høsting.")
		return

	var amount := calculate_harvest()

	if amount > 0:
		if ItemDatabase.get_item(harvest_item_id) == null:
			push_error("Ukjent harvest item: " + harvest_item_id)
			return
		var remaining := Inventory.add_item(
			harvest_item_id,
			amount
		)

		if remaining > 0:
			drop_harvest(remaining)

		print(
			"Du høstet ",
			amount,
			" ",
			crop_name.to_lower(),
			"."
		)
	else:
		print("Avlingen var ikke brukbar.")

	PlayerSkills.spend_work_energy(PlayerSkills.FARMING, PlayerRest.HARVEST_COST)
	if amount > 0:
		PlayerSkills.gain(PlayerSkills.FARMING, 8)
	harvested.emit()
	queue_free()


func update_growth_stage() -> void:
	if state == State.DEAD or state == State.ROTTEN:
		return

	var age := get_crop_age()

	var overripe_start := days_to_grow + harvest_window
	var rotten_start := overripe_start + overripe_days

	if age >= rotten_start:
		state = State.ROTTEN
	elif age >= overripe_start:
		state = State.OVERRIPE
	elif age >= days_to_grow:
		state = State.READY
	elif age >= ceili(days_to_grow * 0.75):
		state = State.MATURE
	elif age >= ceili(days_to_grow * 0.5):
		state = State.YOUNG
	elif age >= ceili(days_to_grow * 0.25):
		state = State.SPROUT
	else:
		state = State.PLANTED
