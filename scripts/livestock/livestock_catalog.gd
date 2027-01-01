class_name LivestockCatalog
extends RefCounted

# Gameplay quantities; the prototype models shelter and supplies, not real
# animal husbandry advice. Each animal owns its own health and production.
const SPECIES := {
	"hen": {
		"name": "Høne", "building": "coop", "capacity": 3,
		"feed": "oats", "feed_per_day": 1, "feed_capacity": 60,
		"product": "egg", "product_amount": 1, "product_capacity": 18,
		"production_goal": 2, "cold_limit": -2.0, "shelter_bonus": 10.0,
		"insulation_cost": 4, "price": 5
	},
	"sheep": {
		"name": "Sau", "building": "barn", "capacity": 2,
		"feed": "hay", "feed_per_day": 2, "feed_capacity": 120,
		"product": "wool", "product_amount": 2, "product_capacity": 20,
		"production_goal": 5, "cold_limit": -8.0, "shelter_bonus": 8.0,
		"insulation_cost": 6, "price": 12
	}
}

const WATERING_ENERGY := 1.0
const FEEDING_ENERGY := 0.5
const COLLECT_ENERGY := 0.5
const INSULATION_ENERGY := 2.0
const INSULATION_BONUS := 8.0
const MAX_ID := 1000000
const MARKET_OFFERS := {
	"hen": {"name": "Høne", "give": "wood", "cost": 5, "receive": "", "amount": 1, "limit": 2},
	"sheep": {"name": "Sau", "give": "wood", "cost": 12, "receive": "", "amount": 1, "limit": 1},
	"oats": {"name": "Havre (såkorn og hønsefôr)", "give": "wood", "cost": 3, "receive": "oats", "amount": 8, "limit": 2},
	"hay": {"name": "Høy (vinterfôr)", "give": "wood", "cost": 5, "receive": "hay", "amount": 8, "limit": 2},
	"sell_wool": {"name": "Bytt ull mot ved", "give": "wool", "cost": 2, "receive": "wood", "amount": 5, "limit": 2}
}


static func species_for_building(kind: String) -> String:
	return "hen" if kind == "coop" else ("sheep" if kind == "barn" else "")


static func water_capacity(species: String) -> int:
	return int(SPECIES[species]["capacity"]) * 3


static func can_graze(species: String) -> bool:
	return species == "sheep" and GameTime.get_season() != "Vinter" and Weather.current_temperature >= 5.0 and Weather.current_weather not in ["Storm", "Snøstorm", "Snø"]


static func water_need() -> int:
	return 2 if Weather.current_temperature > 25.0 else 1


static func shelter_temperature(species: String, insulated: bool) -> float:
	var outdoor := Weather.current_temperature
	var bonus: float = SPECIES[species]["shelter_bonus"] + (INSULATION_BONUS if insulated else 0.0)
	# Shelter never creates extreme room temperature during a warm summer.
	return minf(12.0, outdoor + bonus) if outdoor < 12.0 else outdoor
