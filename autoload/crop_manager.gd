extends Node

# Store scene paths rather than preloading scenes in an autoload. Crop
# scripts depend on other autoloads, so eager scene loading can create cycles.
var crop_data: Dictionary = {
	"oats": {
		"name": "Havre",
		"item_id": "oats",
		"scene_path": "res://scenes/objects/oats_crop.tscn"
	},
	"potato": {
		"name": "Potet",
		"item_id": "potato",
		"scene_path": "res://scenes/objects/potato_crop.tscn"
	},
	"carrot": {
		"name": "Gulrot",
		"item_id": "carrot",
		"scene_path": "res://scenes/objects/carrot_crop.tscn"
	}
}


func get_crop_data_by_item_id(item_id: String) -> Dictionary:
	return crop_data.get(item_id, {})
