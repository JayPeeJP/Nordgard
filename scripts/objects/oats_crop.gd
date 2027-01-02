extends Crop


func _ready() -> void:
	super._ready()
	update_visual()


func print_crop_status() -> void:
	print("Havre | Alder: %d dager | Helse: %d%% | Stadie: %s" % [get_crop_age(), roundi(crop_health), State.keys()[state]])
