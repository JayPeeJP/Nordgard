class_name WorldAtmosphere
extends Node2D

# Visual-only light and precipitation on the world canvas, under UI's
# separate CanvasLayer. No physics, input or simulation RNG involvement.
const DUSK := Color("#d9b693")
const NIGHT := Color("#667ea9")
const DAY := Color.WHITE
var visual_weather := ""
var sheltered := false
var light_tint := Color.WHITE
var phase := 0.0
var precipitation_count := 0
var snowing := false

@onready var light: CanvasModulate = $Light


func _ready() -> void:
	Weather.weather_changed.connect(_on_weather_changed)
	GameTime.time_changed.connect(_on_time_changed)
	HouseClimate.shelter_changed.connect(_on_shelter_changed)
	_on_weather_changed(Weather.current_weather, Weather.current_temperature)
	_on_shelter_changed(HouseClimate.player_inside)


func _on_shelter_changed(value: bool) -> void:
	sheltered = value
	_update_weather()
	_update_light()


func _on_time_changed(_day: int, _hour: int, _minute: int) -> void:
	_update_light()


func _on_weather_changed(kind: String, _temperature: float) -> void:
	visual_weather = kind
	_update_weather()
	_update_light()


func _update_weather() -> void:
	snowing = visual_weather in ["Snø", "Snøstorm"]
	precipitation_count = 0
	if not sheltered:
		match visual_weather:
			"Regn": precipitation_count = 90
			"Storm": precipitation_count = 170
			"Snø": precipitation_count = 85
			"Snøstorm": precipitation_count = 180
	set_process(precipitation_count > 0)
	queue_redraw()


func _update_light() -> void:
	var hour := GameTime.hour + GameTime.minute / 60.0
	var season := GameTime.get_season()
	var dawn := 7.0 if season == "Vinter" else (4.5 if season == "Sommer" else 6.0)
	var dusk := 16.0 if season == "Vinter" else (21.0 if season == "Sommer" else 19.0)
	var tint := NIGHT
	if hour >= dawn - 1.0 and hour < dawn:
		tint = NIGHT.lerp(DUSK, hour - (dawn - 1.0))
	elif hour >= dawn and hour < dawn + 1.0:
		tint = DUSK.lerp(DAY, hour - dawn)
	elif hour >= dawn + 1.0 and hour <= dusk - 1.0:
		tint = DAY
	elif hour > dusk - 1.0 and hour <= dusk:
		tint = DAY.lerp(DUSK, hour - (dusk - 1.0))
	elif hour > dusk and hour < dusk + 1.0:
		tint = DUSK.lerp(NIGHT, hour - dusk)
	if visual_weather != "Klart" and not visual_weather.is_empty():
		tint = tint * Color("#d8dce5") if visual_weather in ["Storm", "Snøstorm"] else tint * Color("#e9ebee")
	if sheltered:
		# An indoor player should still see their furniture/hotspots at night.
		tint = tint.lerp(Color("#f3d7b5"), 0.55)
	if light_tint != tint:
		light_tint = tint
		light.color = tint


func _process(delta: float) -> void:
	phase = fposmod(phase + delta, 120.0)
	queue_redraw()


func _draw() -> void:
	if precipitation_count == 0:
		return
	# Use a deterministic distributed grid with independent phase offsets.
	# Canvas is repositioned with the camera when travelling between maps.
	var size := get_viewport_rect().size
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var wind := 95.0 if visual_weather in ["Storm", "Snøstorm"] else (23.0 if snowing else 45.0)
	var fall := 68.0 if snowing else 490.0
	for i in range(precipitation_count):
		var x := fposmod(float(i * 131) + phase * wind + (sin(phase * 1.7 + i) * 10.0 if snowing else 0.0), size.x + 22.0) - 11.0
		var y := fposmod(float(i * 97) + phase * fall, size.y + 22.0) - 11.0
		var point := Vector2(x, y)
		if snowing:
			draw_circle(point, 1.2 + (i % 4) * 0.55, Color("#ebf3eee0"), true)
		else:
			draw_line(point, point - Vector2(wind / fall * 15.0, 15.0), Color("#d3e8f1a8"), 1.25, true)
