class_name ItemData
extends Resource

enum ItemType {
	RESOURCE,
	SEED,
	TOOL,
	FOOD
}

enum ToolType {
	NONE,
	AXE,
	HOE,
	WATERING_CAN,
	SHOVEL
}

@export var item_id: String = ""
@export var display_name: String = ""
@export var max_stack: int = 99
@export var icon: Texture2D
@export var item_type: ItemType = ItemType.RESOURCE
@export var tool_type: ToolType = ToolType.NONE

# Gameplay value in satiety points. A crop may also be edible; planting
# eligibility is determined independently by CropManager.
@export_range(0.0, 100.0, 0.1) var satiety_restore: float = 0.0


func is_edible() -> bool:
	return item_type == ItemType.FOOD and is_finite(satiety_restore) and satiety_restore > 0.0
