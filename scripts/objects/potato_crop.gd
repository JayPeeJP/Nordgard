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
