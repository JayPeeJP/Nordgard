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
