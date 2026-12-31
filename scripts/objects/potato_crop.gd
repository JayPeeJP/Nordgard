extends Crop


func _ready() -> void:
	super._ready()

	update_growth_stage()
	update_visual()

	print(
		"PotatoCrop plantet på dag ",
		planted_day
	)


func print_crop_status() -> void:
	var moisture: float = 0.0

	if farm_plot != null:
		moisture = farm_plot.soil_moisture

	print(
		"PotatoCrop | Alder: ",
		get_crop_age(),
		" dager | Helse: ",
		roundi(crop_health),
		"% | Jord: ",
		roundi(moisture),
		"% | Tørkestress: ",
		dry_stress_days,
		" | Vått stress: ",
		wet_stress_days,
		" | Stadie: ",
		State.keys()[state]
	)


func update_visual() -> void:
	match state:
		State.PLANTED:
			modulate = Color(0.45, 0.30, 0.15)

		State.SPROUT:
			modulate = Color(0.55, 0.75, 0.35)

		State.YOUNG:
			modulate = Color(0.30, 0.70, 0.25)

		State.MATURE:
			modulate = Color(0.20, 0.60, 0.20)

		State.READY:
			modulate = Color(0.85, 0.75, 0.25)
		
		State.OVERRIPE:
			modulate = Color(0.65, 0.50, 0.15)

		State.ROTTEN:
			modulate = Color(0.25, 0.18, 0.08)

		State.DEAD:
			modulate = Color(0.15, 0.12, 0.08)
