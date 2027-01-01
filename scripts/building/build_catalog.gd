class_name BuildCatalog
extends RefCounted

const CELL_SIZE := 48
const MAX_STRUCTURES := 242
const REACH := 150.0
const WORKBENCH_REACH := 65.0
const RECIPES := {
	"workbench": {"name": "Arbeidsbenk", "material": "wood", "cost": 8, "refund": 4, "description": "Lag planker ved arbeidsbenken."},
	"fence": {"name": "Gjerde", "material": "plank", "cost": 2, "refund": 1, "description": "Sperrer for ferdsel. Kan roteres."},
	"gate": {"name": "Grind", "material": "plank", "cost": 3, "refund": 1, "description": "Åpnes og lukkes med E. Kan roteres."},
	"plot": {"name": "Dyrkingsfelt", "material": "plank", "cost": 3, "refund": 1, "description": "Utvider gården med et ekte dyrkingsfelt."}
}
const PLANK_WOOD_COST := 2
const PLANK_OUTPUT := 2
const BUILD_ENERGY := 2.0
const CRAFT_ENERGY := 1.0
const CRAFT_RECIPES := {
	"plank": {"material": "wood", "cost": PLANK_WOOD_COST, "amount": PLANK_OUTPUT},
	"fishing_rod": {"material": "wood", "cost": 3, "amount": 1},
	"hunting_gear": {"material": "plank", "cost": 3, "amount": 1}
}
const REMOVE_ENERGY := 1.0
const ZONE := Rect2(18, 18, 1116, 574)


static func cell_at(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE))


static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell * CELL_SIZE) + Vector2.ONE * CELL_SIZE * 0.5


static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * CELL_SIZE), Vector2.ONE * CELL_SIZE)


static func rotatable(kind: String) -> bool:
	return kind in ["fence", "gate"]


static func collision_size(kind: String, vertical: bool) -> Vector2:
	if kind == "workbench":
		return Vector2(40, 32)
	if kind == "plot":
		return Vector2(39, 38)
	return Vector2(14, CELL_SIZE) if vertical else Vector2(CELL_SIZE, 14)


static func collision_rect(kind: String, cell: Vector2i, vertical: bool) -> Rect2:
	var size := collision_size(kind, vertical)
	return Rect2(center(cell) - size * 0.5 + (Vector2(0.5, 0) if kind == "plot" else Vector2.ZERO), size)


static func player_rect(pos: Vector2) -> Rect2:
	return Rect2(pos + Vector2(-14, 1), Vector2(28, 26))


# Static obstacles and their immediate access areas are also validated when
# restoring saves. Trees that were chopped must not reserve land forever.
static func reserved_rects(farm: Node, tree_names: Array) -> Array[Rect2]:
	var result: Array[Rect2] = [Rect2(18, 18, 104, 102)]
	for child in farm.get_children():
		if child is FarmPlot:
			result.append(Rect2(child.position - Vector2(22, 22), Vector2(44, 44)))
		elif child is FarmTree and String(child.name) in tree_names:
			result.append(Rect2(child.position - Vector2(40, 40), Vector2(80, 100)))
		elif child.name == "House":
			result.append(Rect2(child.position + Vector2(-145, -115), Vector2(290, 269)))
		elif child.name == "Woodlot":
			result.append(Rect2(child.position + Vector2(-82, -80), Vector2(164, 181)))
		elif child.name == "VillageGate":
			result.append(Rect2(child.position + Vector2(-68, -65), Vector2(200, 130)))
	return result


static func site_allowed(cell: Vector2i, reserved: Array[Rect2]) -> bool:
	var area := cell_rect(cell)
	if not ZONE.encloses(area):
		return false
	for obstacle in reserved:
		if area.intersects(obstacle):
			return false
	return true
