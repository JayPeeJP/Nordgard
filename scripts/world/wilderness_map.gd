extends Node2D


func capture_state() -> Dictionary:
	var result := {}
	for child in get_children():
		if child is WildSite:
			result[child.site_id] = child.capture_state()
	return result


func restore_state(data: Dictionary) -> void:
	for child in get_children():
		if child is WildSite:
			child.restore_state(data.get(child.site_id, {}))
