class_name WinterPlanning
extends RefCounted

# Three logs per winter day is a planning buffer, not a guaranteed
# requirement: fuel demand depends on the house and weather.
const BUFFER_LOGS_PER_DAY := 3


static func winter_days_to_plan() -> int:
	if GameTime.get_season() == "Vinter":
		return GameTime.days_per_season * 4 - GameTime.day + 1
	return GameTime.days_per_season


static func wood_buffer_target() -> int:
	return winter_days_to_plan() * BUFFER_LOGS_PER_DAY


# A read-only, optimistic estimate of available satiety points under
# continuous daily consumption, eating the earliest-expiring lots first.
# Storage conditions remain fixed; no food is created, aged or transferred.
static func add_food_lots(lots: Array[Dictionary], slot: InventorySlot, decay: int) -> void:
	if slot == null or slot.is_empty() or not slot.item.is_edible():
		return
	if not slot.item.is_perishable():
		lots.append({"points": slot.amount * slot.item.satiety_restore, "days": INF})
		return
	for batch in slot.food_batches:
		lots.append({
			"points": int(batch["amount"]) * slot.item.satiety_restore,
			"days": float(batch["freshness"]) / (decay * ItemData.MINUTES_PER_DAY)
		})


static func food_days(lots: Array[Dictionary]) -> Dictionary:
	var ordered := lots.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["days"] < b["days"])
	var before_spoilage := 0.0
	var usable_days := 0.0
	for lot in ordered:
		var days := float(lot["points"]) / PlayerVitals.SATIETY_LOSS_PER_DAY
		before_spoilage += days
		# Eat this lot at the assumed daily rate before its expiration.
		# Skip any expired surplus, then continue with the next lot.
		usable_days += minf(days, maxf(0.0, float(lot["days"]) - usable_days))
	return {"before_spoilage": before_spoilage, "usable": usable_days}


# Time until the first minute of winter, not just the rounded day count
# displayed in the HUD. During winter the current year's start has passed.
static func days_until_winter_start() -> float:
	var days := GameTime.days_per_season * 3 + 1 - GameTime.day
	var minutes := days * ItemData.MINUTES_PER_DAY - GameTime.hour * 60 - GameTime.minute
	return maxi(minutes, 0) / float(ItemData.MINUTES_PER_DAY)


# How much of today's stock is still edible at winter's first minute,
# assuming none is consumed or moved before then. This is stock coverage
# at that date, not a promise against further spoilage during winter.
static func food_days_at_winter_start(lots: Array[Dictionary], wait_days: float) -> float:
	var points := 0.0
	for lot in lots:
		if float(lot["days"]) > wait_days:
			points += float(lot["points"])
	return points / PlayerVitals.SATIETY_LOSS_PER_DAY
