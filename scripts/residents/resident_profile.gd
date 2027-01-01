class_name ResidentProfile
extends Resource

# Stable ID for future relationships, trading and survival state.
@export var resident_id: String = ""
@export var display_name: String = ""
@export var occupation: String = ""
@export var personality: String = ""
@export_multiline var greeting: String = ""
@export var clothing_color: Color = Color(0.36, 0.45, 0.32)
@export var hair_color: Color = Color(0.28, 0.18, 0.12)

# Dialogue and barter content can be edited per character without UI changes.
@export var dialogue: Dictionary = {}
@export var starting_stock: Dictionary = {}
@export var trade_offers: Array[Dictionary] = []

# Abstract daily work yields (actual resources added to the resident's stock).
@export var daily_production: Dictionary = {}
