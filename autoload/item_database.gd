extends Node

var items: Dictionary = {
	"oats": preload("res://data/items/oats.tres"),
	"hay": preload("res://data/items/hay.tres"),
	"egg": preload("res://data/items/egg.tres"),
	"wool": preload("res://data/items/wool.tres"),

	"fishing_rod": preload("res://data/items/fishing_rod.tres"),
	"hunting_gear": preload("res://data/items/hunting_gear.tres"),
	"wild_berries": preload("res://data/items/wild_berries.tres"),
	"raw_fish": preload("res://data/items/raw_fish.tres"),
	"raw_game": preload("res://data/items/raw_game.tres"),
	"cooked_fish": preload("res://data/items/cooked_fish.tres"),
	"cooked_game": preload("res://data/items/cooked_game.tres"),
	"dried_fish": preload("res://data/items/dried_fish.tres"),
	"dried_game": preload("res://data/items/dried_game.tres"),

	"potato": preload("res://data/items/potato.tres"),
	"carrot": preload("res://data/items/carrot.tres"),
	"dried_potato": preload("res://data/items/dried_potato.tres"),
	"dried_carrot": preload("res://data/items/dried_carrot.tres"),
	"wood": preload("res://data/items/wood.tres"),
	"plank": preload("res://data/items/plank.tres"),
	"axe": preload("res://data/items/axe.tres"),
	"hoe": preload("res://data/items/hoe.tres"),
	"watering_can": preload("res://data/items/watering_can.tres"),
	"shovel": preload("res://data/items/shovel.tres")
}

func get_item(item_id: String) -> ItemData:
	if not items.has(item_id):
		return null

	return items[item_id]
