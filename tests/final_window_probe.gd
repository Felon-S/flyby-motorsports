extends Node
## QA Tur 2 / final integration real-window probe (test-only; never modifies production code).
## Run with: godot_run_project(project_path=wt-qa, scene="tests/final_window_probe.tscn", port=9106)
## Exercises the real main.tscn in a real 1600x900 window:
##   (a) race_requested("apex_v10") grid rollout: first start-line crossing must not
##       complete/invalidate a ghost lap (current_lap==1, last_lap_time==-1, lap_invalid==false).
##   (b) time_attack_requested("monza_lmh") -> time_attack mode + theme + HUD/session.
##   (c) KAMERA hood (mode 1) on apex_v10 and monza_lmh: camera height + screenshot brightness.
##   (d) AudioDirector transitions: menu_theme -> race_theme -> time_attack_theme -> results/victory_sting -> menu_theme.
##   (e) Settings.time_of_day/weather: day/dry, sunset/dry, night/dry, day/rain, night/rain ->
##       RenderDirector state, screenshot brightness, short FPS sample.
## Outputs: docs/qa/raw_tur2/final_window_probe.txt / .json and docs/qa/screenshots/qa_final_*.png
## Uses an isolated DriverProfile path + temp records/ghosts; resets them on exit.

const OUT_TXT := "res://docs/qa/raw_tur2/final_window_probe.txt"
const OUT_JSON := "res://docs/qa/raw_tur2/final_window_probe.json"
const SHOT_DIR := "res://docs/qa/screenshots"
const QA_PROFILE := "user://flyby_qa_final_profile.cfg"
const QA_RECORDS := "user://flyby_qa_final_records.cfg"
const QA_GHOST_PREFIX := "user://flyby_qa_final_ghost_"

var m: Node
var _results: Dictionary = {}
var _passed := 0
var _failed := 0
var _log_file: FileAccess = null


func _log(line: String) -> void:
	print(line)
	if _log_file == null:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/qa/raw_tur2"))
		_log_file = FileAccess.open(OUT_TXT, FileAccess.WRITE)
	if _log_file:
		_log_file.store_line(line)
		_log_file.flush()


func _check(cond: bool, name: String, detail: String = "") -> bool:
	if cond:
		_passed += 1
		_log("  PASS  %s%s" % [name, (" | " + detail) if not detail.is_empty() else ""])
	else:
		_failed += 1
		_log("  FAIL  %s%s" % [name, (" | " + detail) if not detail.is_empty() else ""])
	return cond


func _wait(seconds: float) -> void:
	var t0 := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - t0) / 1000000.0 < seconds:
		await get_tree().process_frame


func _wait_until(timeout_s: float, pred: Callable) -> bool:
	var t0 := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - t0) / 1000000.0 < timeout_s:
		await get_tree().process_frame
		if bool(pred.call()):
			return true
	return false


func _pct(sorted_vals: Array, p: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx := clampi(int(ceil(p * float(sorted_vals.size()))) - 1, 0, sorted_vals.size() - 1)
	return float(sorted_vals[idx])


func _remove_user(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _audio_state() -> Dictionary:
	var ad := get_node_or_null("/root/AudioDirector")
	if ad == null or not ad.has_method("get_debug_state"):
		return {}
	var st: Dictionary = ad.get_debug_state()
	var loops: Dictionary = st.get("loops", {})
	var rain_loop := false
	var wind_loop := false
	if loops.has("rain_loop"):
		rain_loop = bool((loops["rain_loop"] as Dictionary).get("playing", false))
	if loops.has("wind_speed_loop"):
		wind_loop = bool((loops["wind_speed_loop"] as Dictionary).get("playing", false))
	return {
		"mode": String(st.get("mode", "")),
		"track": String(st.get("track", "")),
		"music_playing": bool(st.get("music_playing", false)),
		"music_position": float(st.get("music_position", 0.0)),
		"results_active": bool(st.get("results_active", false)),
		"results_return_mode": String(st.get("results_return_mode", "")),
		"weather": String(st.get("weather", "")),
		"boost": bool(st.get("boost", false)),
		"wind": bool(st.get("wind", false)),
		"wind_loop_playing": wind_loop,
		"rain_loop_playing": rain_loop,
	}


func _render_state() -> Dictionary:
	var rd: Node = m.get_node_or_null("RenderDirector") if is_instance_valid(m) else null
	if rd == null or not rd.has_method("get_visual_state"):
		return {}
	var st: Dictionary = rd.get_visual_state()
	var env: Environment = rd.get("_env")
	var sky_mat: ShaderMaterial = rd.get("_sky_mat")
	st["tonemap_exposure"] = float(env.tonemap_exposure) if env != null else -1.0
	st["sky_exposure"] = float(sky_mat.get_shader_parameter("exposure")) if sky_mat != null else -1.0
	return st


func _capture(shot_name: String) -> Dictionary:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		_log("SHOT_FAIL %s empty viewport image" % shot_name)
		return {"ok": false}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var path := "%s/%s.png" % [SHOT_DIR, shot_name]
	var abs_path := ProjectSettings.globalize_path(path)
	var err := img.save_png(abs_path)
	var w := img.get_width()
	var h := img.get_height()
	var step_x: int = maxi(1, w / 320)
	var step_y: int = maxi(1, h / 180)
	var n := 0
	var sum_r := 0.0
	var sum_g := 0.0
	var sum_b := 0.0
	var sum_l := 0.0
	var max_l := 0.0
	var min_l := 255.0
	var dark := 0
	var y := 0
	while y < h:
		var x := 0
		while x < w:
			var c := img.get_pixel(x, y)
			var r := c.r * 255.0
			var g := c.g * 255.0
			var b := c.b * 255.0
			var l := 0.2126 * r + 0.7152 * g + 0.0722 * b
			sum_r += r
			sum_g += g
			sum_b += b
			sum_l += l
			max_l = maxf(max_l, l)
			min_l = minf(min_l, l)
			if l < 8.0:
				dark += 1
			n += 1
			x += step_x
		y += step_y
	var mean_rgb: float = (sum_r + sum_g + sum_b) / (3.0 * float(maxi(n, 1)))
	var mean_luma := sum_l / float(maxi(n, 1))
	var out := {
		"ok": err == OK,
		"path": path,
		"width": w,
		"height": h,
		"samples": n,
		"mean_rgb_255": snappedf(mean_rgb, 0.01),
		"mean_r_255": snappedf(sum_r / float(maxi(n, 1)), 0.01),
		"mean_g_255": snappedf(sum_g / float(maxi(n, 1)), 0.01),
		"mean_b_255": snappedf(sum_b / float(maxi(n, 1)), 0.01),
		"mean_luma_255": snappedf(mean_luma, 0.01),
		"min_luma_255": snappedf(min_l, 0.01),
		"max_luma_255": snappedf(max_l, 0.01),
		"dark_fraction_luma_lt8": snappedf(float(dark) / float(maxi(n, 1)), 0.001),
		"save_err": err,
	}
	_log("SHOT %s %s" % [shot_name, JSON.stringify(out)])
	return out


func _sample_fps(duration_s: float) -> Dictionary:
	var dts: Array = []
	var draws: Array = []
	var prims: Array = []
	var mems: Array = []
	var start_usec := Time.get_ticks_usec()
	var prev_usec := start_usec
	var elapsed := 0.0
	while elapsed < duration_s or dts.size() < 30:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - prev_usec) / 1000000.0
		prev_usec = now
		if dt <= 0.0:
			dt = 0.000001
		dts.append(dt)
		draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		mems.append(float(Performance.get_monitor(Performance.MEMORY_STATIC)))
		elapsed = float(now - start_usec) / 1000000.0
		if dts.size() > 5000:
			break
	var ft: Array = []
	for dt in dts:
		ft.append(float(dt) * 1000.0)
	ft.sort()
	var draws_sorted: Array = draws.duplicate()
	draws_sorted.sort()
	var prims_sorted: Array = prims.duplicate()
	prims_sorted.sort()
	var max_dt := float(ft[ft.size() - 1]) / 1000.0
	var min_dt := float(ft[0]) / 1000.0
	return {
		"frames": dts.size(),
		"duration_s": snappedf(elapsed, 0.01),
		"fps_avg": snappedf(float(dts.size()) / maxf(elapsed, 0.000001), 0.01),
		"fps_min": snappedf(1.0 / maxf(max_dt, 0.000001), 0.01),
		"fps_max": snappedf(1.0 / maxf(min_dt, 0.000001), 0.01),
		"fps_p05": snappedf(1000.0 / maxf(_pct(ft, 0.95), 0.001), 0.01),
		"fps_p95": snappedf(1000.0 / maxf(_pct(ft, 0.05), 0.001), 0.01),
		"frame_ms_avg": snappedf(elapsed * 1000.0 / float(dts.size()), 0.001),
		"frame_ms_p95": snappedf(_pct(ft, 0.95), 0.001),
		"frame_ms_max": snappedf(float(ft[ft.size() - 1]), 0.001),
		"draws_avg": snappedf(_mean(draws), 0.1),
		"draws_max": int(draws_sorted[draws_sorted.size() - 1]),
		"prims_avg": snappedf(_mean(prims), 0.0),
		"prims_max": int(prims_sorted[prims_sorted.size() - 1]),
		"mem_static_mib_avg": snappedf(_mean(mems) / 1048576.0, 0.01),
	}


func _mean(vals: Array) -> float:
	if vals.is_empty():
		return 0.0
	var s := 0.0
	for v in vals:
		s += float(v)
	return s / float(vals.size())


func _race_snapshot() -> Dictionary:
	var n: int = m._track.centerline.size()
	return {
		"phase": int(m._phase),
		"race_active": bool(m.race_active),
		"game_mode": String(m.game_mode),
		"current_lap": int(m.current_lap),
		"current_lap_time": snappedf(float(m.current_lap_time), 0.001),
		"last_lap_time": snappedf(float(m.last_lap_time), 0.001),
		"best_lap_time": snappedf(float(m.best_lap_time), 0.001),
		"lap_invalid": bool(m.lap_invalid),
		"grid_crossed": bool(m._race_grid_crossed),
		"left_start_area": bool(m._left_start_area),
		"track_index": int(m._track_index),
		"n": n,
		"speed_kmh": snappedf(float(m._car.speed_kmh), 0.1),
		"message": String(m.message_text),
		"camera_mode": int(m.camera_mode),
		"car_id": String(m._car.current_car_id),
		"race_position": int(m.race_position),
	}


func _ta_snapshot() -> Dictionary:
	var out := _race_snapshot()
	out["ta_timing_started"] = bool(m._ta_timing_started)
	if is_instance_valid(m.time_attack):
		out["ta_total_laps"] = int(m.time_attack.total_laps)
		out["ta_laps_completed"] = int(m.time_attack.laps_completed)
		out["ta_session_best"] = float(m.time_attack.session_best_lap)
	out["hud_visible"] = bool(m._hud.visible)
	return out


func _hood_check(label: String, shot_name: String) -> Dictionary:
	var cam: Camera3D = m._chase
	var shot: Dictionary = await _capture(shot_name)
	var rec := {
		"label": label,
		"camera_mode": int(m.camera_mode),
		"chase_camera_mode": int(cam.camera_mode),
		"camera_y": snappedf(float(cam.global_position.y), 0.001),
		"camera_pos": [snappedf(cam.global_position.x, 0.01), snappedf(cam.global_position.y, 0.01), snappedf(cam.global_position.z, 0.01)],
		"car_y": snappedf(float(m._car.global_position.y), 0.001),
		"car_id": String(m._car.current_car_id),
		"legacy_model": bool(m._car.visual.is_using_legacy_model()),
		"speed_kmh": snappedf(float(m._car.speed_kmh), 0.1),
		"shot": shot,
	}
	_log("HOOD %s %s" % [label, JSON.stringify(rec)])
	_check(int(rec["camera_mode"]) == 1 and int(rec["chase_camera_mode"]) == 1, "(c) %s KAMERA hood mode 1 aktif" % label)
	var bright := float(shot.get("mean_rgb_255", 0.0))
	var luma := float(shot.get("mean_luma_255", 0.0))
	_check(bright > 20.0, "(c) %s hood goruntusu siyah degil (ort RGB > 20/255)" % label, "mean_rgb=%.2f luma=%.2f > 20" % [bright, luma])
	var cy := float(rec["camera_y"])
	_check(cy > 1.9 and cy < 2.5, "(c) %s hood kamera y ~2.18 araliginda" % label, "camera_y=%.3f m (car_y=%.3f)" % [cy, float(rec["car_y"])])
	return rec


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/qa/raw_tur2"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	_log("=== FINAL WINDOW PROBE %s ===" % Time.get_datetime_string_from_system(true))
	var settings := get_node_or_null("/root/Settings")
	var ad := get_node_or_null("/root/AudioDirector")
	var profile := get_node_or_null("/root/DriverProfile")
	_log("ENV engine=%s gpu=%s driver=%s display=%s window=%s screen=%s vsync=%s" % [
		String(Engine.get_version_info()["string"]), RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_driver_name(), DisplayServer.get_name(),
		str(DisplayServer.window_get_size()), str(DisplayServer.screen_get_size()),
		str(DisplayServer.window_get_vsync_mode())])
	_check(DisplayServer.get_name() != "headless", "gercek pencere (headless degil)", DisplayServer.get_name())
	_check(ad != null, "AudioDirector autoload mevcut")
	_check(profile != null, "DriverProfile autoload mevcut")
	_check(settings != null, "Settings autoload mevcut")
	var orig_profile_path := ""
	if profile != null:
		orig_profile_path = String(profile.profile_path)
		profile.profile_path = QA_PROFILE
		profile.reset_profile(true)
		_check(String(profile.profile_path) == QA_PROFILE, "profil yolu izole edildi", QA_PROFILE)
	# Deterministic start state in memory (the launcher restores user://flyby_settings.cfg afterwards).
	if settings != null:
		settings.selected_car_id = "flyby_gtp"
		settings.time_of_day = "day"
		settings.weather = "dry"
		settings.camera_mode = 0
		_log("SETTINGS_INIT quality=%d tod=%s weather=%s camera=%d selected=%s" % [
			int(settings.quality), String(settings.time_of_day), String(settings.weather),
			int(settings.camera_mode), String(settings.selected_car_id)])
	var packed: PackedScene = load("res://scenes/main.tscn")
	var t0 := Time.get_ticks_msec()
	m = packed.instantiate()
	add_child(m)
	_log("MAIN loaded ms=%d" % (Time.get_ticks_msec() - t0))
	await get_tree().process_frame
	await get_tree().process_frame
	await _wait(1.0)
	m.records_path = QA_RECORDS
	m.ghost_prefix = QA_GHOST_PREFIX
	_results["env"] = {
		"engine": String(Engine.get_version_info()["string"]),
		"gpu": RenderingServer.get_video_adapter_name(),
		"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
		"display_server": DisplayServer.get_name(),
		"window_size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"viewport_size": [int(get_viewport().get_visible_rect().size.x), int(get_viewport().get_visible_rect().size.y)],
		"quality": int(settings.quality) if settings != null else -1,
	}
	_check(m._phase == 0 and not bool(m.race_active), "ana menu Phase.MENU baslangic")
	var menu_shot: Dictionary = await _capture("qa_final_menu")
	_results["menu_shot"] = menu_shot
	var audio_menu0 := _audio_state()
	_log("AUDIO menu0 %s" % JSON.stringify(audio_menu0))
	_check(String(audio_menu0.get("track", "")) == "menu_theme" and String(audio_menu0.get("mode", "")) == "menu" and bool(audio_menu0.get("music_playing", false)),
		"(d) menu -> menu_theme caliyor", "track=%s mode=%s playing=%s pos=%.2f" % [String(audio_menu0.get("track", "")), String(audio_menu0.get("mode", "")), str(audio_menu0.get("music_playing", false)), float(audio_menu0.get("music_position", 0.0))])

	# ------------------------------------------------------------------ (a) RACE via menu signal
	_log("")
	_log("== (a) YARIS: menu race_requested.emit('apex_v10') + grid rollout ==")
	m._menu.race_requested.emit("apex_v10")
	await get_tree().process_frame
	await get_tree().process_frame
	var a_req := _race_snapshot()
	a_req["audio"] = _audio_state()
	a_req["ai_count"] = m.race_session.get_ai_count() if is_instance_valid(m.race_session) else -1
	a_req["visual_id"] = String(m._car.visual.get_current_car_id())
	a_req["legacy_model"] = bool(m._car.visual.is_using_legacy_model())
	a_req["hud_visible"] = bool(m._hud.visible)
	_log("A_RACE_REQ %s" % JSON.stringify(a_req))
	_results["a_race_request"] = a_req
	_check(String(a_req["game_mode"]) == "race" and int(a_req["phase"]) == 2, "(a) sinyal -> game_mode=race, COUNTDOWN")
	_check(is_instance_valid(m.race_session) and int(a_req["ai_count"]) == 4 and int(a_req["race_position"]) == 5, "(a) RaceSession + 4 AI + P5 grid")
	_check(String(a_req["car_id"]) == "apex_v10" and String(a_req["visual_id"]) == "apex_v10" and not bool(a_req["legacy_model"]), "(a) apex_v10 profili + TRELLIS modeli aktif")
	_check(bool(a_req["hud_visible"]), "(a) HUD yaris oturumunda gorunur")
	_check(String((a_req["audio"] as Dictionary).get("track", "")) == "race_theme" and String((a_req["audio"] as Dictionary).get("mode", "")) == "race" and bool((a_req["audio"] as Dictionary).get("music_playing", false)),
		"(d) yaris -> race_theme caliyor", "track=%s mode=%s playing=%s" % [String((a_req["audio"] as Dictionary).get("track", "")), String((a_req["audio"] as Dictionary).get("mode", "")), str((a_req["audio"] as Dictionary).get("music_playing", false))])
	var green_ok: bool = await _wait_until(6.0, func() -> bool: return int(m._phase) == 3 and bool(m.race_active))
	var green_snap := _race_snapshot()
	_log("A_GREEN %s" % JSON.stringify(green_snap))
	_results["a_green"] = green_snap
	_check(green_ok, "(a) countdown sonu -> Phase.RACE, race_active")
	_check(int(green_snap["current_lap"]) == 1 and is_equal_approx(float(green_snap["last_lap_time"]), -1.0) and not bool(green_snap["lap_invalid"]) and not bool(green_snap["grid_crossed"]),
		"(a) yesil isikta grid oncesi durum temiz", "lap=%d last=%.3f invalid=%s grid_crossed=%s idx=%d" % [int(green_snap["current_lap"]), float(green_snap["last_lap_time"]), str(green_snap["lap_invalid"]), str(green_snap["grid_crossed"]), int(green_snap["track_index"])])
	Input.action_press("throttle", 1.0)
	var prev_snap := green_snap
	var crossing: Dictionary = {}
	var crossed_at_ms := -1
	var t_cross0 := Time.get_ticks_msec()
	var max_speed_pre := 0.0
	while Time.get_ticks_msec() - t_cross0 < 15000:
		await get_tree().process_frame
		var cur := _race_snapshot()
		max_speed_pre = maxf(max_speed_pre, float(cur["speed_kmh"]))
		if bool(cur["grid_crossed"]):
			crossing = cur
			crossed_at_ms = Time.get_ticks_msec() - t_cross0
			break
		prev_snap = cur
	crossing["prev"] = prev_snap
	crossing["found"] = not crossing.is_empty()
	crossing["wall_ms_after_green"] = crossed_at_ms
	crossing["max_speed_pre_cross_kmh"] = snappedf(max_speed_pre, 0.1)
	_log("A_GRID_CROSSING %s" % JSON.stringify(crossing))
	_results["a_crossing"] = crossing
	_check(not crossing.is_empty() and bool(crossing.get("grid_crossed", false)), "(a) gazla ilk start cizgisi gecisi algilandi", "wall_ms=%d" % crossed_at_ms)
	_check(int(crossing.get("current_lap", -1)) == 1, "(a) ilk start gecisinde current_lap == 1 (hayalet tur yok)", "current_lap=%d" % int(crossing.get("current_lap", -1)))
	_check(is_equal_approx(float(crossing.get("last_lap_time", 0.0)), -1.0), "(a) ilk start gecisinde last_lap_time == -1", "last_lap_time=%.3f" % float(crossing.get("last_lap_time", 0.0)))
	_check(not bool(crossing.get("lap_invalid", true)), "(a) ilk start gecisinde lap_invalid == false", "lap_invalid=%s message='%s'" % [str(crossing.get("lap_invalid", true)), String(crossing.get("message", ""))])
	_check(bool(crossing.get("race_active", false)) and int(crossing.get("phase", -1)) == 3 and float(crossing.get("speed_kmh", 0.0)) > 20.0, "(a) gecis aninda yaris aktif ve arac hareketli", "speed=%.1f km/h lap_time=%.3f s prev_idx=%d idx=%d" % [float(crossing.get("speed_kmh", 0.0)), float(crossing.get("current_lap_time", 0.0)), int(prev_snap.get("track_index", -1)), int(crossing.get("track_index", -1))])
	var race_running_shot: Dictionary = await _capture("qa_final_race_apex_v10_chase")
	_results["race_running_shot"] = race_running_shot
	# (c) hood camera on apex_v10 while still accelerating
	await _wait(0.45)
	m._cycle_camera()
	await _wait(0.55)
	_results["hood_apex_v10"] = await _hood_check("apex_v10", "qa_final_hood_apex_v10")
	Input.action_release("throttle")
	m._chase.set_mode(0)
	if settings != null:
		settings.camera_mode = 0
	await get_tree().process_frame

	# ------------------------------------------------------------------ (b) TIME ATTACK via menu signal
	_log("")
	_log("== (d) menuye donus + (b) time_attack_requested.emit('monza_lmh') ==")
	m._to_menu()
	await _wait(0.5)
	var audio_menu1 := _audio_state()
	_log("AUDIO menu_after_race %s" % JSON.stringify(audio_menu1))
	_check(String(audio_menu1.get("track", "")) == "menu_theme" and String(audio_menu1.get("mode", "")) == "menu" and bool(audio_menu1.get("music_playing", false)),
		"(d) yaristan menuye donus -> menu_theme", "track=%s mode=%s playing=%s" % [String(audio_menu1.get("track", "")), String(audio_menu1.get("mode", "")), str(audio_menu1.get("music_playing", false))])
	m._menu.time_attack_requested.emit("monza_lmh")
	await get_tree().process_frame
	await get_tree().process_frame
	var b_req := _ta_snapshot()
	b_req["audio"] = _audio_state()
	b_req["visual_id"] = String(m._car.visual.get_current_car_id())
	b_req["legacy_model"] = bool(m._car.visual.is_using_legacy_model())
	b_req["ta_valid"] = is_instance_valid(m.time_attack)
	b_req["race_session_null"] = m.race_session == null
	_log("B_TA_REQ %s" % JSON.stringify(b_req))
	_results["b_ta_request"] = b_req
	_check(String(b_req["game_mode"]) == "time_attack" and bool(b_req["ta_valid"]) and bool(b_req["race_session_null"]), "(b) time_attack_requested -> game_mode=time_attack, TimeAttack oturumu, AI yok")
	_check(String(b_req["car_id"]) == "monza_lmh" and String(b_req["visual_id"]) == "monza_lmh" and not bool(b_req["legacy_model"]), "(b) monza_lmh profili + TRELLIS modeli aktif")
	_check(String((b_req["audio"] as Dictionary).get("track", "")) == "time_attack_theme" and String((b_req["audio"] as Dictionary).get("mode", "")) == "time_attack" and bool((b_req["audio"] as Dictionary).get("music_playing", false)),
		"(d) sira/zaman saldirisi -> time_attack_theme caliyor", "track=%s mode=%s playing=%s" % [String((b_req["audio"] as Dictionary).get("track", "")), String((b_req["audio"] as Dictionary).get("mode", "")), str((b_req["audio"] as Dictionary).get("music_playing", false))])
	_check(bool(b_req["hud_visible"]) and int(b_req["phase"]) == 2 and int(b_req["ta_total_laps"]) == 3, "(b) HUD gorunur, COUNTDOWN, TA 3 tur", "hud=%s phase=%d total_laps=%d" % [str(b_req["hud_visible"]), int(b_req["phase"]), int(b_req.get("ta_total_laps", -1))])
	var ta_green_ok: bool = await _wait_until(6.0, func() -> bool: return int(m._phase) == 3 and bool(m.race_active))
	var ta_green := _ta_snapshot()
	_log("B_TA_GREEN %s" % JSON.stringify(ta_green))
	_results["b_ta_green"] = ta_green
	_check(ta_green_ok and not bool(ta_green.get("ta_timing_started", true)), "(b) yesil isikta TA suresi henuz baslamadi (grid rollout)", "timing_started=%s lap_time=%.3f" % [str(ta_green.get("ta_timing_started", true)), float(ta_green.get("current_lap_time", 0.0))])
	Input.action_press("throttle", 1.0)
	var ta_crossing: Dictionary = {}
	var ta_prev := ta_green
	var t_ta0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_ta0 < 15000:
		await get_tree().process_frame
		var cur2 := _ta_snapshot()
		if bool(cur2.get("ta_timing_started", false)):
			ta_crossing = cur2
			break
		ta_prev = cur2
	ta_crossing["prev"] = ta_prev
	ta_crossing["found"] = not ta_crossing.is_empty()
	ta_crossing["wall_ms_after_green"] = Time.get_ticks_msec() - t_ta0
	_log("B_TA_START_LINE %s" % JSON.stringify(ta_crossing))
	_results["b_ta_crossing"] = ta_crossing
	_check(not ta_crossing.is_empty() and bool(ta_crossing.get("ta_timing_started", false)), "(b) start cizgisi gecildi -> TA zamani basladi", "wall_ms=%d" % int(ta_crossing.get("wall_ms_after_green", -1)))
	_check(int(ta_crossing.get("current_lap", -1)) == 1 and is_equal_approx(float(ta_crossing.get("last_lap_time", 0.0)), -1.0) and not bool(ta_crossing.get("lap_invalid", true)) and float(ta_crossing.get("current_lap_time", 99.0)) < 1.0,
		"(b) TA start aninda tur 1, hayalet tur yok, saat sifirdan basladi", "lap=%d last=%.3f invalid=%s lap_time=%.3f speed=%.1f" % [int(ta_crossing.get("current_lap", -1)), float(ta_crossing.get("last_lap_time", 0.0)), str(ta_crossing.get("lap_invalid", true)), float(ta_crossing.get("current_lap_time", 99.0)), float(ta_crossing.get("speed_kmh", 0.0))])
	await _wait(0.8)
	var ta_run := _ta_snapshot()
	ta_run["audio"] = _audio_state()
	_log("B_TA_RUNNING %s" % JSON.stringify(ta_run))
	_results["b_ta_running"] = ta_run
	_check(bool(ta_run["race_active"]) and float(ta_run["current_lap_time"]) > float(ta_crossing.get("current_lap_time", 0.0)) + 0.3 and bool(ta_run["hud_visible"]) and float(ta_run["speed_kmh"]) > 30.0 and not bool(ta_run["lap_invalid"]),
		"(b) TA oturumu/HUD calisiyor: sure ilerliyor, arac hizli, tur gecerli", "lap_time=%.3f s speed=%.1f km/h lap=%d invalid=%s" % [float(ta_run["current_lap_time"]), float(ta_run["speed_kmh"]), int(ta_run["current_lap"]), str(ta_run["lap_invalid"])])
	_check(String((ta_run["audio"] as Dictionary).get("track", "")) == "time_attack_theme" and String((ta_run["audio"] as Dictionary).get("mode", "")) == "time_attack", "(d) TA surusu boyunca time_attack_theme korunuyor")
	_results["ta_running_shot"] = await _capture("qa_final_time_attack_monza_lmh")
	# (c) hood camera on monza_lmh
	m._cycle_camera()
	await _wait(0.55)
	_results["hood_monza_lmh"] = await _hood_check("monza_lmh", "qa_final_hood_monza_lmh")
	Input.action_release("throttle")
	m._chase.set_mode(0)
	if settings != null:
		settings.camera_mode = 0
	await get_tree().process_frame

	# ------------------------------------------------------------------ (d) results -> victory_sting
	_log("")
	_log("== (d) sonuc akisi: time attack 3 tur tamamlandi -> results/victory_sting ==")
	var res_final: Dictionary = {}
	for i in 3:
		res_final = m.time_attack.complete_lap(0.0, [], false)
	_log("D_RES_FINAL %s" % JSON.stringify({"finished": bool(res_final.get("finished", false)), "laps_completed": int(res_final.get("laps_completed", -1)), "valid": bool(res_final.get("valid", true))}))
	m._finish_time_attack(res_final)
	await _wait(0.7)
	var d_results := {
		"audio": _audio_state(),
		"results_open": bool(m.is_results_open()),
		"race_active": bool(m.race_active),
		"game_mode": String(m.game_mode),
		"current_lap": int(m.current_lap),
	}
	_results["d_results"] = d_results
	_log("D_RESULTS %s" % JSON.stringify(d_results))
	_check(bool(d_results["results_open"]) and not bool(d_results["race_active"]) and String(d_results["game_mode"]) == "time_attack", "(d) gercek sonuc akisi: sonuc katmani acik, yaris aktif degil")
	_check(String((d_results["audio"] as Dictionary).get("mode", "")) == "results" and String((d_results["audio"] as Dictionary).get("track", "")) == "victory_sting" and bool((d_results["audio"] as Dictionary).get("music_playing", false)) and bool((d_results["audio"] as Dictionary).get("results_active", false)),
		"(d) sonuc -> results/victory_sting caliyor", "mode=%s track=%s playing=%s results_active=%s return=%s" % [String((d_results["audio"] as Dictionary).get("mode", "")), String((d_results["audio"] as Dictionary).get("track", "")), str((d_results["audio"] as Dictionary).get("music_playing", false)), str((d_results["audio"] as Dictionary).get("results_active", false)), String((d_results["audio"] as Dictionary).get("results_return_mode", ""))])
	_results["results_shot"] = await _capture("qa_final_results_time_attack")
	m._to_menu()
	await _wait(0.5)
	var audio_menu2 := _audio_state()
	_log("AUDIO menu_after_results %s" % JSON.stringify(audio_menu2))
	_check(String(audio_menu2.get("track", "")) == "menu_theme" and String(audio_menu2.get("mode", "")) == "menu" and bool(audio_menu2.get("music_playing", false)),
		"(d) sonuctan menuye donus -> menu_theme", "track=%s mode=%s playing=%s" % [String(audio_menu2.get("track", "")), String(audio_menu2.get("mode", "")), str(audio_menu2.get("music_playing", false))])

	# ------------------------------------------------------------------ (e) RenderDirector day/weather presets
	_log("")
	_log("== (e) Settings.time_of_day / weather -> RenderDirector + ekran parlakligi + kisa FPS ==")
	m._menu.race_requested.emit("monza_lmh")
	var e_green_ok: bool = await _wait_until(6.0, func() -> bool: return int(m._phase) == 3 and bool(m.race_active))
	_check(e_green_ok, "(e) gorsel test oturumu (monza_lmh yarisi) basladi")
	m._chase.set_mode(0)
	m.camera_mode = 0
	await _wait(0.8)
	var rd: Node = m.get_node_or_null("RenderDirector")
	_check(rd != null and rd.has_method("get_visual_state"), "(e) RenderDirector dugumu mevcut")
	var vis_results: Array = []
	_results["e_visual"] = vis_results
	var states := [["day", "dry"], ["sunset", "dry"], ["night", "dry"], ["day", "rain"], ["night", "rain"]]
	var start_render := _render_state()
	var prev_apply := int(start_render.get("apply_count", 0))
	var prev_tod := String(start_render.get("time_of_day", ""))
	var prev_wx := String(start_render.get("weather", ""))
	var last_shot_rgb := -1.0
	for pair in states:
		var tod := String(pair[0])
		var wx := String(pair[1])
		var state_changed := (tod != prev_tod or wx != prev_wx)
		if settings != null:
			settings.time_of_day = tod
			settings.weather = wx
		await _wait(0.9)
		var rs := _render_state()
		var audio_now := _audio_state()
		var shot: Dictionary = await _capture("qa_final_vis_%s_%s" % [tod, wx])
		var fps_s := await _sample_fps(2.0)
		var rec_e := {
			"requested": {"time_of_day": tod, "weather": wx},
			"render": rs,
			"audio": audio_now,
			"shot": shot,
			"perf": fps_s,
		}
		vis_results.append(rec_e)
		_log("VIS tod=%s weather=%s render=%s shot_mean_rgb=%.2f shot_luma=%.2f audio_weather=%s rain_loop=%s fps_avg=%.2f fps_min=%.2f fps_p05=%.2f frame_p95=%.3f draws_avg=%.1f draws_max=%d prims_avg=%.0f mem_mib=%.2f" % [
			tod, wx, JSON.stringify(rs), float(shot.get("mean_rgb_255", 0.0)), float(shot.get("mean_luma_255", 0.0)),
			String(audio_now.get("weather", "")), str(audio_now.get("rain_loop_playing", false)),
			float(fps_s["fps_avg"]), float(fps_s["fps_min"]), float(fps_s["fps_p05"]), float(fps_s["frame_ms_p95"]),
			float(fps_s["draws_avg"]), int(fps_s["draws_max"]), float(fps_s["prims_avg"]), float(fps_s["mem_static_mib_avg"])])
		_check(String(rs.get("time_of_day", "")) == tod and String(rs.get("weather", "")) == wx, "(e) RenderDirector preset uygulandi: %s/%s" % [tod, wx],
			"sun_energy=%.2f ambient=%.2f fog=%.5f exposure=%.2f apply_count=%d" % [float(rs.get("sun_energy", 0.0)), float(rs.get("ambient_energy", 0.0)), float(rs.get("fog_density", 0.0)), float(rs.get("tonemap_exposure", 0.0)), int(rs.get("apply_count", 0))])
		_check(bool(rs.get("rain_visible", false)) == (wx == "rain"), "(e) yagmur durumu RenderDirector rain_visible ile tutarli: %s/%s" % [tod, wx],
			"rain_visible=%s rain_amount=%d" % [str(rs.get("rain_visible", false)), int(rs.get("rain_amount", 0))])
		if state_changed:
			_check(int(rs.get("apply_count", 0)) > prev_apply, "(e) Settings.changed -> RenderDirector yeniden uyguladi: %s/%s" % [tod, wx], "apply_count %d -> %d" % [prev_apply, int(rs.get("apply_count", 0))])
		else:
			_check(int(rs.get("apply_count", 0)) == prev_apply and String(rs.get("time_of_day", "")) == tod and String(rs.get("weather", "")) == wx,
				"(e) baslangic preseti zaten aktif (no-op, yeniden uygulama gerekmez): %s/%s" % [tod, wx], "apply_count=%d degismedi" % int(rs.get("apply_count", 0)))
		prev_apply = int(rs.get("apply_count", 0))
		prev_tod = tod
		prev_wx = wx
		_check(float(shot.get("mean_rgb_255", 0.0)) > 10.0 and float(shot.get("mean_luma_255", 0.0)) > 10.0, "(e) ekran goruntusu siyah degil: %s/%s" % [tod, wx],
			"mean_rgb=%.2f luma=%.2f" % [float(shot.get("mean_rgb_255", 0.0)), float(shot.get("mean_luma_255", 0.0))])
		last_shot_rgb = float(shot.get("mean_rgb_255", 0.0))
	# Cross-preset checks: visible differences + exposure/rain values.
	if vis_results.size() == 5:
		var day_rgb := float(((vis_results[0]["shot"] as Dictionary).get("mean_rgb_255", 0.0)))
		var sunset_rgb := float(((vis_results[1]["shot"] as Dictionary).get("mean_rgb_255", 0.0)))
		var night_rgb := float(((vis_results[2]["shot"] as Dictionary).get("mean_rgb_255", 0.0)))
		var rain_rgb := float(((vis_results[3]["shot"] as Dictionary).get("mean_rgb_255", 0.0)))
		var day_shot: Dictionary = vis_results[0]["shot"]
		var sunset_shot: Dictionary = vis_results[1]["shot"]
		var night_shot: Dictionary = vis_results[2]["shot"]
		var day_r := float(day_shot.get("mean_r_255", 0.0))
		var day_g := float(day_shot.get("mean_g_255", 0.0))
		var day_b := float(day_shot.get("mean_b_255", 0.0))
		var sunset_r := float(sunset_shot.get("mean_r_255", 0.0))
		var sunset_g := float(sunset_shot.get("mean_g_255", 0.0))
		var sunset_b := float(sunset_shot.get("mean_b_255", 0.0))
		var night_r := float(night_shot.get("mean_r_255", 0.0))
		var night_g := float(night_shot.get("mean_g_255", 0.0))
		var night_b := float(night_shot.get("mean_b_255", 0.0))
		var sunset_dist := absf(sunset_r - day_r) + absf(sunset_g - day_g) + absf(sunset_b - day_b)
		var night_dist := absf(night_r - day_r) + absf(night_g - day_g) + absf(night_b - day_b)
		_log("VIS_SUMMARY day_rgb=%.2f sunset_rgb=%.2f night_rgb=%.2f day_rain_rgb=%.2f night_rain_rgb=%.2f last=%.2f" % [day_rgb, sunset_rgb, night_rgb, rain_rgb, float(((vis_results[4]["shot"] as Dictionary).get("mean_rgb_255", 0.0))), last_shot_rgb])
		_log("VIS_CHANNELS day R=%.2f G=%.2f B=%.2f R-B=%.2f | sunset R=%.2f G=%.2f B=%.2f R-B=%.2f | night R=%.2f G=%.2f B=%.2f | renk_uzakligi sunset=%.2f night=%.2f" % [day_r, day_g, day_b, day_r - day_b, sunset_r, sunset_g, sunset_b, sunset_r - sunset_b, night_r, night_g, night_b, sunset_dist, night_dist])
		_check(sunset_dist > 15.0, "(e) gunes batisi gorunumu gunduzden farkli (R/G/B renk uzakligi)", "day RGB=(%.2f,%.2f,%.2f) sunset RGB=(%.2f,%.2f,%.2f) uzaklik=%.2f > 15; R-B day=%.2f sunset=%.2f" % [day_r, day_g, day_b, sunset_r, sunset_g, sunset_b, sunset_dist, day_r - day_b, sunset_r - sunset_b])
		_check(absf(night_rgb - day_rgb) > 5.0 and night_dist > 15.0, "(e) gece gorunumu gunduzden farkli", "day RGB=%.2f night RGB=%.2f parlaklik_farki=%.2f renk_uzakligi=%.2f" % [day_rgb, night_rgb, night_rgb - day_rgb, night_dist])
		_check(bool(((vis_results[3]["render"] as Dictionary).get("rain_visible", false))) and int(((vis_results[3]["render"] as Dictionary).get("rain_amount", 0))) > 0, "(e) yagmur partikulleri aktif", "rain_amount=%d" % int(((vis_results[3]["render"] as Dictionary).get("rain_amount", 0))))
		_check(String(((vis_results[3]["audio"] as Dictionary).get("weather", ""))) == "rain", "(e) Settings.weather=rain -> AudioDirector.set_weather", "audio_weather=%s" % String(((vis_results[3]["audio"] as Dictionary).get("weather", ""))))
	if settings != null:
		settings.time_of_day = "day"
		settings.weather = "dry"
	await _wait(0.3)
	Input.action_release("throttle")
	Input.action_release("brake")

	# ------------------------------------------------------------------ cleanup
	_log("")
	_log("== TEMIZLIK ==")
	m._to_menu()
	await get_tree().process_frame
	if profile != null:
		profile.reset_profile(true)
		profile.profile_path = orig_profile_path
		_log("profile restored path=%s temp_exists=%s" % [String(profile.profile_path), str(FileAccess.file_exists(QA_PROFILE))])
	for p in [QA_PROFILE, QA_RECORDS, QA_GHOST_PREFIX + "monza_lmh.json", QA_GHOST_PREFIX + "apex_v10.json", QA_GHOST_PREFIX + "flyby_gtp.json"]:
		_remove_user(p)
		_log("cleanup %s exists=%s" % [p, str(FileAccess.file_exists(p))])
	var leftover := 0
	for p2 in [QA_PROFILE, QA_RECORDS]:
		if FileAccess.file_exists(p2):
			leftover += 1
	_results["summary"] = {"passed": _passed, "failed": _failed, "leftover_temp_files": leftover}
	_log("FINAL_WINDOW SUMMARY passed=%d failed=%d leftover_temp=%d" % [_passed, _failed, leftover])
	var jf := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	if jf:
		jf.store_string(JSON.stringify(_results, "  "))
		jf.close()
	var final_line := "FINAL_WINDOW PASS" if _failed == 0 else "FINAL_WINDOW FAIL"
	_log(final_line)
	if _log_file:
		_log_file.close()
		_log_file = null
	if _failed > 0:
		get_tree().quit(1)
	else:
		get_tree().quit(0)
