extends Node
## Flyby Motorsports — persistent driver profile, statistics and achievements.
##
## Autoloaded as "DriverProfile". Gameplay code reports events through the small
## API below; the node persists everything to user://flyby_profile.cfg and shows
## animated achievement toasts on its own CanvasLayer (so HUD/menu layout stays
## untouched). All calls are safe to make from menu, headless tests or autotest.

signal achievement_unlocked(info: Dictionary)
signal profile_changed

const PATH := "user://flyby_profile.cfg"
const SAVE_INTERVAL := 4.0
const TOAST_HOLD := 3.2

## id -> {title, desc, tier, icon}. Tier only changes the badge colour.
const ACHIEVEMENTS := {
	"first_drive": {"title": "İLK KONTAK", "desc": "İlk kez piste çık", "tier": "bronz", "icon": "GO"},
	"first_clean_lap": {"title": "TEMİZ TUR", "desc": "İlk geçerli turunu tamamla", "tier": "bronz", "icon": "✓"},
	"sub_100": {"title": "1:40 KULÜBÜ", "desc": "Monza'da 1:40'ın altına in", "tier": "gümüş", "icon": "◷"},
	"sub_90": {"title": "MONZA USTASI", "desc": "Monza'da 1:30'un altına in", "tier": "altın", "icon": "★"},
	"speed_250": {"title": "250 KM/S", "desc": "250 km/s hızı aş", "tier": "gümüş", "icon": "»"},
	"speed_300": {"title": "300 KM/S KULÜBÜ", "desc": "300 km/s hızı aş", "tier": "altın", "icon": "⚡"},
	"century": {"title": "100 KM", "desc": "Toplam 100 km sürüş yap", "tier": "gümüş", "icon": "100"},
	"night_rider": {"title": "GECE SÜRÜCÜSÜ", "desc": "Gece ayarında geçerli tur at", "tier": "gümüş", "icon": "☾"},
	"rain_master": {"title": "YAĞMUR USTASI", "desc": "Yağmurlu havada geçerli tur at", "tier": "altın", "icon": "☂"},
	"pit_crew": {"title": "PİT EKİBİ", "desc": "İlk pit servisini tamamla", "tier": "bronz", "icon": "P"},
	"collector": {"title": "GARAJ KOLEKSİYONCUSU", "desc": "3 farklı araçla piste çık", "tier": "altın", "icon": "◆"},
	"ers_user": {"title": "HİBRİT GÜÇ", "desc": "ERS/Nitro sistemini kullan", "tier": "bronz", "icon": "ϟ"},
	"podium": {"title": "PODYUM", "desc": "Bir yarışta ilk 3'te bitir", "tier": "gümüş", "icon": "3"},
	"race_winner": {"title": "ZAFER", "desc": "Bir yarışı kazan", "tier": "altın", "icon": "1"},
}

const TIER_COLORS := {
	"bronz": Color(0.86, 0.55, 0.32),
	"gümüş": Color(0.78, 0.84, 0.90),
	"altın": Color(1.0, 0.79, 0.20),
}

var profile_path := PATH

var totals := {
	"distance_km": 0.0,
	"drive_time_s": 0.0,
	"laps_valid": 0,
	"laps_invalid": 0,
	"top_speed_kmh": 0.0,
	"pit_stops": 0,
	"races": 0,
	"wins": 0,
	"podiums": 0,
	"ers_uses": 0,
	"best_lap": -1.0,
}
var cars := {}
var achievements := {}

var session_active := false
var _car_id := ""
var _time_of_day := "day"
var _weather := "dry"
var _dirty := false
var _save_accum := 0.0

var _toast_layer: CanvasLayer
var _toast_holder: Control
var _toast_queue: Array[Dictionary] = []
var _toast_busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_profile()


func _process(delta: float) -> void:
	if _dirty:
		_save_accum += delta
		if _save_accum >= SAVE_INTERVAL:
			save_profile()
	if not _toast_busy and not _toast_queue.is_empty():
		_show_next_toast()


# ---------------------------------------------------------------------------
# Persistence
# ---------------------------------------------------------------------------
func load_profile() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(profile_path) != OK:
		return
	var loaded_totals: Variant = cfg.get_value("profile", "totals", {})
	if loaded_totals is Dictionary:
		for key: String in totals.keys():
			if loaded_totals.has(key):
				if totals[key] is float or totals[key] is int:
					totals[key] = float(loaded_totals[key])
		for key: Variant in loaded_totals.keys():
			if not totals.has(key):
				totals[key] = loaded_totals[key]
	var loaded_cars: Variant = cfg.get_value("profile", "cars", {})
	if loaded_cars is Dictionary:
		cars = loaded_cars.duplicate(true)
	var loaded_ach: Variant = cfg.get_value("profile", "achievements", {})
	if loaded_ach is Dictionary:
		achievements = loaded_ach.duplicate(true)


func save_profile() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "version", 1)
	cfg.set_value("profile", "totals", totals)
	cfg.set_value("profile", "cars", cars)
	cfg.set_value("profile", "achievements", achievements)
	var err := cfg.save(profile_path)
	_dirty = false
	_save_accum = 0.0
	if err != OK:
		push_warning("DriverProfile: kayıt yazılamadı (%d)" % err)


func reset_profile(wipe_file: bool = true) -> void:
	totals = {
		"distance_km": 0.0, "drive_time_s": 0.0, "laps_valid": 0, "laps_invalid": 0,
		"top_speed_kmh": 0.0, "pit_stops": 0, "races": 0, "wins": 0, "podiums": 0,
		"ers_uses": 0, "best_lap": -1.0,
	}
	cars = {}
	achievements = {}
	session_active = false
	_dirty = false
	_save_accum = 0.0
	_toast_queue.clear()
	if wipe_file:
		var absolute := ProjectSettings.globalize_path(profile_path)
		if FileAccess.file_exists(profile_path):
			DirAccess.remove_absolute(absolute)


# ---------------------------------------------------------------------------
# Gameplay API
# ---------------------------------------------------------------------------
func start_drive(car_id: String, time_of_day: String = "day", weather: String = "dry") -> void:
	if car_id.is_empty():
		car_id = "flyby_gtp"
	_car_id = car_id
	_time_of_day = time_of_day
	_weather = weather
	session_active = true
	var entry := _car_entry(car_id)
	entry["drives"] = int(entry.get("drives", 0)) + 1
	_touch()
	_unlock("first_drive")
	if cars.size() >= 3:
		_unlock("collector")
	profile_changed.emit()


func tick(delta: float, speed_kmh: float, distance_delta_m: float) -> void:
	if not session_active or delta <= 0.0:
		return
	var dkm := maxf(distance_delta_m, 0.0) / 1000.0
	totals["distance_km"] = float(totals.get("distance_km", 0.0)) + dkm
	totals["drive_time_s"] = float(totals.get("drive_time_s", 0.0)) + delta
	var entry := _car_entry(_car_id)
	entry["distance_km"] = float(entry.get("distance_km", 0.0)) + dkm
	if speed_kmh > float(totals.get("top_speed_kmh", 0.0)):
		totals["top_speed_kmh"] = speed_kmh
	if speed_kmh > float(entry.get("top_speed_kmh", 0.0)):
		entry["top_speed_kmh"] = speed_kmh
	if speed_kmh >= 250.0:
		_unlock("speed_250")
	if speed_kmh >= 300.0:
		_unlock("speed_300")
	if float(totals.get("distance_km", 0.0)) >= 100.0:
		_unlock("century")
	_dirty = true


func record_lap(car_id: String, lap_time: float, valid: bool, time_of_day: String = "", weather: String = "", top_speed_kmh: float = 0.0) -> void:
	if car_id.is_empty():
		car_id = _car_id if not _car_id.is_empty() else "flyby_gtp"
	if time_of_day.is_empty():
		time_of_day = _time_of_day
	if weather.is_empty():
		weather = _weather
	var entry := _car_entry(car_id)
	if valid and lap_time > 0.0:
		totals["laps_valid"] = int(totals.get("laps_valid", 0)) + 1
		if float(totals.get("best_lap", -1.0)) < 0.0 or lap_time < float(totals.get("best_lap", -1.0)):
			totals["best_lap"] = lap_time
		var car_best := float(entry.get("best_lap", -1.0))
		if car_best < 0.0 or lap_time < car_best:
			entry["best_lap"] = lap_time
		if top_speed_kmh > 0.0:
			entry["best_lap_speed_kmh"] = top_speed_kmh
		_unlock("first_clean_lap")
		if lap_time < 100.0:
			_unlock("sub_100")
		if lap_time < 90.0:
			_unlock("sub_90")
		if time_of_day == "night":
			_unlock("night_rider")
		if weather == "rain":
			_unlock("rain_master")
	else:
		totals["laps_invalid"] = int(totals.get("laps_invalid", 0)) + 1
	_touch()
	profile_changed.emit()


func record_pit_stop() -> void:
	totals["pit_stops"] = int(totals.get("pit_stops", 0)) + 1
	_touch()
	_unlock("pit_crew")
	profile_changed.emit()


func record_ers_use() -> void:
	totals["ers_uses"] = int(totals.get("ers_uses", 0)) + 1
	_touch()
	_unlock("ers_user")


func record_race_finish(position: int, total_cars: int = 5) -> void:
	totals["races"] = int(totals.get("races", 0)) + 1
	if position == 1 and total_cars >= 2:
		totals["wins"] = int(totals.get("wins", 0)) + 1
		_unlock("race_winner")
	if position >= 1 and position <= 3 and total_cars >= 3:
		totals["podiums"] = int(totals.get("podiums", 0)) + 1
		_unlock("podium")
	_touch()
	profile_changed.emit()


func finish_drive() -> void:
	if session_active:
		session_active = false
		save_profile()


func get_summary() -> Dictionary:
	return {
		"totals": totals.duplicate(true),
		"cars": cars.duplicate(true),
		"unlocked": achievements.size(),
		"total": ACHIEVEMENTS.size(),
		"achievements": achievements.duplicate(true),
	}


func is_unlocked(id: String) -> bool:
	return achievements.has(id)


func get_achievement_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in ACHIEVEMENTS.keys():
		var info: Dictionary = ACHIEVEMENTS[id].duplicate(true)
		info["id"] = id
		info["unlocked"] = achievements.has(id)
		out.append(info)
	return out


## Used by the main menu if it wants to show a short progress line.
func get_menu_summary_text() -> String:
	var km := float(totals.get("distance_km", 0.0))
	var laps := int(totals.get("laps_valid", 0))
	return "SÜRÜCÜ PROFİLİ  ·  %.1f KM  ·  %d GEÇERLİ TUR  ·  %d/%d BAŞARIM" % [km, laps, achievements.size(), ACHIEVEMENTS.size()]


## Used by tests and tools; unlocks without showing a toast when silent=true.
func unlock_achievement(id: String, silent: bool = false) -> bool:
	return _unlock(id, silent)


func _car_entry(car_id: String) -> Dictionary:
	if not cars.has(car_id) or not (cars[car_id] is Dictionary):
		cars[car_id] = {"drives": 0, "distance_km": 0.0, "best_lap": -1.0, "top_speed_kmh": 0.0}
	return cars[car_id]


func _touch() -> void:
	_dirty = true


func _unlock(id: String, silent: bool = false) -> bool:
	if not ACHIEVEMENTS.has(id) or achievements.has(id):
		return false
	achievements[id] = int(Time.get_unix_time_from_system())
	var info: Dictionary = ACHIEVEMENTS[id].duplicate(true)
	info["id"] = id
	info["unlocked_count"] = achievements.size()
	info["total"] = ACHIEVEMENTS.size()
	_touch()
	if not silent:
		_toast_queue.append(info)
	achievement_unlocked.emit(info)
	return true


# ---------------------------------------------------------------------------
# Toast overlay (self-contained; never steals input)
# ---------------------------------------------------------------------------
func _ensure_toast_nodes() -> void:
	if is_instance_valid(_toast_layer):
		return
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	_toast_layer = CanvasLayer.new()
	_toast_layer.name = "AchievementLayer"
	_toast_layer.layer = 40
	_toast_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_toast_layer)
	_toast_holder = Control.new()
	_toast_holder.name = "Holder"
	_toast_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_layer.add_child(_toast_holder)


func _show_next_toast() -> void:
	if DisplayServer.get_name() == "headless":
		_toast_queue.clear()
		return
	_ensure_toast_nodes()
	if not is_instance_valid(_toast_holder) or _toast_queue.is_empty():
		return
	var info: Dictionary = _toast_queue.pop_front()
	_toast_busy = true
	var tier := String(info.get("tier", "bronz"))
	var tier_color: Color = TIER_COLORS.get(tier, TIER_COLORS["bronz"])
	var vp := get_viewport().get_visible_rect().size
	var width := minf(430.0, vp.x - 32.0)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(width, 92.0)
	panel.size = Vector2(width, 92.0)
	var start_pos := Vector2(vp.x - width - 22.0, 184.0)
	panel.position = start_pos + Vector2(72.0, 0.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.052, 0.075, 0.95)
	sb.border_color = tier_color
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 6)
	panel.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)

	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(62.0, 62.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(tier_color.r, tier_color.g, tier_color.b, 0.16)
	bsb.border_color = Color(tier_color.r, tier_color.g, tier_color.b, 0.85)
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(8)
	badge.add_theme_stylebox_override("panel", bsb)
	row.add_child(badge)
	var icon := Label.new()
	icon.text = String(info.get("icon", "★"))
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.add_theme_font_size_override("font_size", 24)
	icon.add_theme_color_override("font_color", tier_color)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(icon)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	var kicker := Label.new()
	kicker.text = "BAŞARIM AÇILDI"
	kicker.add_theme_font_size_override("font_size", 12)
	kicker.add_theme_color_override("font_color", tier_color)
	kicker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(kicker)
	var tier_lbl := Label.new()
	tier_lbl.text = "·  %s  ·  %d/%d" % [tier.to_upper(), int(info.get("unlocked_count", 0)), int(info.get("total", ACHIEVEMENTS.size()))]
	tier_lbl.add_theme_font_size_override("font_size", 11)
	tier_lbl.add_theme_color_override("font_color", Color(0.58, 0.65, 0.72))
	tier_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tier_lbl)

	var title := Label.new()
	title.text = String(info.get("title", ""))
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	title.add_theme_font_override("font", _font("res://assets/fonts/Rajdhani-Bold.ttf"))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title)

	var desc := Label.new()
	desc.text = String(info.get("desc", ""))
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.72, 0.78, 0.84))
	desc.add_theme_font_override("font", _font("res://assets/fonts/TitilliumWeb-Regular.ttf"))
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(desc)

	_toast_holder.add_child(panel)
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(panel, "modulate:a", 1.0, 0.32)
	tw.tween_property(panel, "position", start_pos, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(TOAST_HOLD)
	tw.chain().tween_property(panel, "modulate:a", 0.0, 0.38)
	tw.parallel().tween_property(panel, "position", start_pos + Vector2(48.0, 0.0), 0.38)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(panel):
			panel.queue_free()
		_toast_busy = false
	)


func _font(path: String) -> Font:
	if ResourceLoader.exists(path):
		var f := load(path)
		if f is Font:
			return f
	return ThemeDB.fallback_font
