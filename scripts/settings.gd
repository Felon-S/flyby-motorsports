extends Node
## Persistent user settings + quality profile. Autoloaded as "Settings".

signal changed

const PATH := "user://flyby_settings.cfg"

## Visual presets (Tur 3 / gorsel). Changing any of these emits `changed`
## immediately, so RenderDirector and TrackDressing re-apply on the spot.
const TIME_OF_DAY_VALUES: Array[String] = ["day", "sunset", "night"]
const WEATHER_VALUES: Array[String] = ["dry", "rain"]

var quality := 1:         # 0 = low, 1 = medium, 2 = high
	set(value):
		var v := clampi(int(value), 0, 2)
		if v == quality:
			return
		quality = v
		changed.emit()
var time_of_day := "day": # "day" | "sunset" | "night"
	set(value):
		var v := sanitize_time_of_day(String(value))
		if v == time_of_day:
			return
		time_of_day = v
		changed.emit()
var weather := "dry":     # "dry" | "rain"
	set(value):
		var v := sanitize_weather(String(value))
		if v == weather:
			return
		weather = v
		changed.emit()
var auto_shift := true
var camera_mode := 0      # 0 = chase, 1 = hood, 2 = cockpit
var master_volume := 0.8
var shake := true
var starting_compound := 1 # 0 = Yumuşak, 1 = Orta, 2 = Sert
var selected_car_id := "flyby_gtp"


func _ready() -> void:
	load_settings()


static func sanitize_time_of_day(value: String) -> String:
	var v := value.strip_edges().to_lower()
	if v == "sunrise" or v == "dusk" or v == "golden":
		v = "sunset"
	if v == "nighttime" or v == "midnight":
		v = "night"
	if v == "daytime" or v == "noon":
		v = "day"
	return v if v in TIME_OF_DAY_VALUES else "day"


static func sanitize_weather(value: String) -> String:
	var v := value.strip_edges().to_lower()
	if v == "wet" or v == "storm" or v == "raining":
		v = "rain"
	if v == "clear" or v == "sunny" or v == "none":
		v = "dry"
	return v if v in WEATHER_VALUES else "dry"


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	quality = clampi(int(cfg.get_value("video", "quality", 1)), 0, 2)
	time_of_day = sanitize_time_of_day(String(cfg.get_value("video", "time_of_day", "day")))
	weather = sanitize_weather(String(cfg.get_value("video", "weather", "dry")))
	auto_shift = true
	camera_mode = clampi(int(cfg.get_value("controls", "camera", 0)), 0, 2)
	master_volume = clampf(float(cfg.get_value("audio", "volume", 0.8)), 0.0, 1.0)
	shake = bool(cfg.get_value("video", "shake", true))
	starting_compound = clampi(int(cfg.get_value("race", "starting_compound", 1)), 0, 2)
	var car_id := String(cfg.get_value("race", "selected_car", "flyby_gtp")).strip_edges()
	selected_car_id = car_id if not car_id.is_empty() else "flyby_gtp"


func save_settings() -> void:
	auto_shift = true
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "shake", shake)
	cfg.set_value("video", "time_of_day", time_of_day)
	cfg.set_value("video", "weather", weather)
	cfg.set_value("controls", "auto_shift", true)
	cfg.set_value("controls", "camera", camera_mode)
	cfg.set_value("audio", "volume", master_volume)
	cfg.set_value("race", "starting_compound", clampi(starting_compound, 0, 2))
	cfg.set_value("race", "selected_car", selected_car_id)
	cfg.save(PATH)
	changed.emit()


func is_touch_enabled() -> bool:
	return true


func apply_audio_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus < 0:
		return
	# 0% must be true silence, not a -60 dB whisper.
	AudioServer.set_bus_mute(bus, master_volume <= 0.0001)
	if master_volume > 0.0001:
		AudioServer.set_bus_volume_db(bus, linear_to_db(clampf(master_volume, 0.0001, 1.0)))


func apply_quality() -> void:
	var vp := get_viewport()
	match quality:
		0:
			vp.scaling_3d_scale = 0.78
			vp.msaa_3d = Viewport.MSAA_DISABLED
		1:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
		_:
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
	apply_audio_volume()
