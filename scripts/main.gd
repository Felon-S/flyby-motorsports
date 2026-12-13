extends Node3D
## Flyby Motorsports race director: menu flow, session countdown, lap timing,
## pit lane/service logic, respawns and the wiring between car, track, camera,
## HUD, touch controls, skid marks and engine audio.
##
## Optional command-line modes:
##   --autotest          drive a scripted test and print a physics report
##   --shot              save a screenshot to res://screenshot.png and quit
##   --menu --pit --cockpit   extra screenshot angles

const RECORDS_PATH := "user://flyby_records.cfg"
const COUNTDOWN_TIME := 3.0
const MIN_LAP_TIME := 8.0
const PIT_SERVICE_TIME := 3.5
const PIT_SPEED_LIMIT := 60.0

enum Phase { MENU, COUNTDOWN, RACE }

@onready var _track: RaceTrack = $Track
@onready var _car: PrototypeCar = $Car
@onready var _chase: ChaseCamera = $ChaseCamera
@onready var _skid: SkidMarks = $SkidMarks
@onready var _hud: RaceHud = $HUD/HudRoot
@onready var _audio: EngineAudio = $EngineAudio
@onready var _menu: MainMenu = $MenuLayer/MenuRoot
@onready var _pause: PauseMenu = $MenuLayer/PauseRoot
@onready var _touch: TouchControls = $TouchLayer/TouchRoot

# State consumed by the HUD.
var current_lap := 1
var current_lap_time := 0.0
var last_lap_time := -1.0
var best_lap_time := -1.0
var lap_invalid := false
var race_active := false
var go_flash := 0.0
var wrong_way := false
var record_flash := 0.0
var message_timer := 0.0
var message_text := ""
var countdown_left := COUNTDOWN_TIME
var camera_mode := 0

# Pit state consumed by the HUD.
var in_pit_lane := false
var pit_service_active := false
var pit_service_progress := 0.0
var pit_service_total := PIT_SERVICE_TIME
var pit_box_index := -1
var pit_stops := 0
var pit_limiter_active := false
var selected_pit_compound := 1
var pit_compound_confirmed := false
var pit_awaiting_choice := false

var _phase := Phase.MENU
var _track_index := 0
var _left_start_area := false
var _wrong_way_time := 0.0
var _off_track_time := 0.0
var _flip_time := 0.0
var _start_light_count := -1
var _pit_serviced_box := -99

# Test mode state.
var _autotest := false
var _shot_mode := false
var _shot_menu := false
var _shot_pit := false
var _shot_cockpit := false
var _shot_delay := 1.4
var _test_time := 0.0
var _test_stage := -1
var _test_max_speed := 0.0
var _test_max_lat_g := 0.0
var _test_min_rpm := 1.0e9
var _test_max_rpm := 0.0
var _test_max_contacts := 0
var _test_gears := {}
var _test_start_pos := Vector3.ZERO
var _test_distance := 0.0
var _test_bad_math := false
var _test_done := false
var _shot_time := 0.0
var _shot_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_environment()
	_load_records()

	_car.place_at(_track.get_spawn_transform())
	_track_index = _track.closest_index(_car.global_position, 0)
	_chase.setup(_car)
	_skid.setup(_car)
	_audio.setup(_car)
	_hud.setup(self, _track, _car)
	_touch.car = _car

	_menu.practice_requested.connect(_start_practice)
	_menu.quit_requested.connect(func() -> void: get_tree().quit())
	_pause.resume_requested.connect(_resume)
	_pause.restart_requested.connect(_restart)
	_pause.menu_requested.connect(_to_menu)
	_touch.pause_requested.connect(_toggle_pause)
	_touch.camera_requested.connect(_cycle_camera)
	_touch.reset_requested.connect(_touch_respawn)
	_touch.auto_requested.connect(_toggle_auto_shift)

	var settings := get_node_or_null("/root/Settings")
	if _has_argument("--touch") and settings:
		settings.touch_mode = 1
	if settings:
		settings.apply_quality()

	_track.set_start_lights(0, false)
	_start_light_count = 0
	_register_window_title()

	_autotest = _has_argument("--autotest")
	_shot_mode = _has_argument("--shot")
	_shot_menu = _has_argument("--menu")
	_shot_pit = _has_argument("--pit")
	_shot_cockpit = _has_argument("--cockpit")

	if _autotest:
		_start_session()
		_begin_race()
		_test_start_pos = _car.global_position
		print("AUTOTEST: başlıyor (hız, vites, süspansiyon ve lastik kontrolü)")
	elif _shot_mode:
		_shot_delay = 2.0 if _shot_menu else 1.4
		if _shot_menu:
			_enter_menu()
		else:
			_start_session()
			if _shot_pit:
				var xform := _track.get_pit_box_transform(1)
				_car.place_at(xform)
				_track_index = _track.closest_index(_car.global_position, 0)
			if _shot_cockpit:
				_chase.set_mode(ChaseCamera.MODE_COCKPIT)
				camera_mode = _chase.camera_mode
			_begin_race()
			if _shot_pit:
				in_pit_lane = true
				pit_box_index = 1
				pit_awaiting_choice = true
				pit_limiter_active = true
				_car.pit_limiter_enabled = true
	else:
		_enter_menu()


func _register_window_title() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_title("Flyby Motorsports")


# ---------------------------------------------------------------------------
# Environment
# ---------------------------------------------------------------------------
func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.13, 0.27, 0.48)
	sky_mat.sky_horizon_color = Color(0.72, 0.70, 0.62)
	sky_mat.sky_curve = 0.18
	sky_mat.ground_bottom_color = Color(0.10, 0.12, 0.08)
	sky_mat.ground_horizon_color = Color(0.42, 0.42, 0.34)
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 24.0
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.60, 0.66, 0.72)
	env.fog_light_energy = 0.7
	env.fog_density = 0.0014
	env.fog_sky_affect = 0.12
	env.fog_aerial_perspective = 0.22

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-49.0, -34.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 190.0
	sun.directional_shadow_blend_splits = true
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.rotation_degrees = Vector3(-28.0, 148.0, 0.0)
	fill.light_color = Color(0.62, 0.74, 0.95)
	fill.light_energy = 0.22
	fill.shadow_enabled = false
	add_child(fill)


# ---------------------------------------------------------------------------
# Menu / session flow
# ---------------------------------------------------------------------------
func _enter_menu() -> void:
	get_tree().paused = false
	_phase = Phase.MENU
	race_active = false
	countdown_left = COUNTDOWN_TIME
	go_flash = 0.0
	wrong_way = false
	lap_invalid = false
	_car.controls_locked = true
	_car.pit_limiter_enabled = false
	_car.place_at(_track.get_spawn_transform())
	_car.reset_tires()
	_track_index = _track.closest_index(_car.global_position, 0)
	_chase.set_menu_mode(true)
	_chase.set_mode(ChaseCamera.MODE_CHASE)
	_track.set_start_lights(0, false)
	_start_light_count = 0
	_hud.visible = false
	_touch.set_active(false)
	_pause.close()
	_menu.set_best_lap(best_lap_time)
	_menu.show_menu()
	_clear_pit()
	_apply_starting_compound()


func _start_practice() -> void:
	_start_session()
	_countdown()


func _start_session() -> void:
	get_tree().paused = false
	_pause.close()
	_menu.hide_menu()
	_hud.visible = true
	_touch.set_active(_touch_enabled())
	_reset_session_state()
	_car.controls_locked = true
	_car.place_at(_track.get_spawn_transform())
	_car.reset_tires()
	_car.auto_shift_state = true
	var settings := get_node_or_null("/root/Settings")
	if settings:
		_car.auto_shift_state = bool(settings.auto_shift)
		settings.apply_quality()
	_track_index = _track.closest_index(_car.global_position, 0)
	_chase.set_menu_mode(false)
	_chase.set_mode(0)
	if settings:
		_chase.set_mode(int(settings.camera_mode))
	camera_mode = _chase.camera_mode
	_track.set_start_lights(0, false)
	_start_light_count = 0
	_clear_pit()
	_apply_starting_compound()


func _reset_session_state() -> void:
	current_lap = 1
	current_lap_time = 0.0
	last_lap_time = -1.0
	lap_invalid = false
	race_active = false
	countdown_left = COUNTDOWN_TIME
	go_flash = 0.0
	wrong_way = false
	record_flash = 0.0
	message_timer = 0.0
	message_text = ""
	_left_start_area = false
	_wrong_way_time = 0.0
	_off_track_time = 0.0
	_flip_time = 0.0


func _countdown() -> void:
	_phase = Phase.COUNTDOWN
	countdown_left = COUNTDOWN_TIME
	race_active = false
	_car.controls_locked = true


func _begin_race() -> void:
	_phase = Phase.RACE
	race_active = true
	countdown_left = 0.0
	go_flash = 1.5
	current_lap_time = 0.0
	lap_invalid = false
	wrong_way = false
	_left_start_area = false
	_car.controls_locked = false
	_track.set_start_lights(5, true)
	_start_light_count = 5


func _resume() -> void:
	get_tree().paused = false
	_pause.close()


func _restart() -> void:
	get_tree().paused = false
	_pause.close()
	_start_session()
	_countdown()


func _to_menu() -> void:
	get_tree().paused = false
	_pause.close()
	_hud.visible = false
	_enter_menu()


func _toggle_pause() -> void:
	if _phase == Phase.MENU or _autotest or _shot_mode:
		return
	if get_tree().paused:
		_resume()
	else:
		get_tree().paused = true
		_pause.open()


func _cycle_camera() -> void:
	if get_tree().paused:
		return
	_chase.cycle_mode()
	camera_mode = _chase.camera_mode
	var settings := get_node_or_null("/root/Settings")
	if settings:
		settings.camera_mode = camera_mode
		settings.save_settings()
	_flash_message("KAMERA: %s" % ["TAKİP", "KAPUT", "KOKPİT"][camera_mode], 1.2)


func _toggle_auto_shift() -> void:
	_car.auto_shift_state = not _car.auto_shift_state
	var settings := get_node_or_null("/root/Settings")
	if settings:
		settings.auto_shift = _car.auto_shift_state
		settings.save_settings()
	_flash_message("OTOMATİK VİTES %s" % ("AÇIK" if _car.auto_shift_state else "KAPALI"), 1.4)
	if _touch:
		_touch.queue_redraw()


func _touch_respawn() -> void:
	if get_tree().paused or not race_active:
		return
	_respawn("PİSTE DÖNÜLDÜ")


func _touch_enabled() -> bool:
	var settings := get_node_or_null("/root/Settings")
	if settings:
		return settings.is_touch_enabled()
	return DisplayServer.is_touchscreen_available()


# ---------------------------------------------------------------------------
# Frame update
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	camera_mode = _chase.camera_mode
	if _autotest:
		_process_autotest(delta)
	elif _shot_mode:
		_process_shot(delta)

	# Pause/resume must work while the tree is paused, so handle it before the
	# early-out below.
	if not _autotest and not _shot_mode and _phase != Phase.MENU \
			and Input.is_action_just_pressed("pause_game"):
		_toggle_pause()
		return

	if get_tree().paused:
		return

	if _phase == Phase.MENU:
		return

	if race_active and Input.is_action_just_pressed("toggle_auto"):
		_toggle_auto_shift()
	if not _autotest and not _shot_mode and race_active and Input.is_action_just_pressed("reset_car"):
		_respawn("PİSTE DÖNÜLDÜ")

	if _phase == Phase.COUNTDOWN:
		countdown_left = maxf(countdown_left - delta, 0.0)
		_update_start_lights()
		if countdown_left <= 0.0:
			_begin_race()
		return

	if not race_active:
		return

	if Input.is_action_just_pressed("pit_tire_soft"):
		select_pit_compound(0, in_pit_lane)
	elif Input.is_action_just_pressed("pit_tire_medium"):
		select_pit_compound(1, in_pit_lane)
	elif Input.is_action_just_pressed("pit_tire_hard"):
		select_pit_compound(2, in_pit_lane)
	elif Input.is_action_just_pressed("pit_confirm") and pit_awaiting_choice:
		select_pit_compound(selected_pit_compound, true)

	current_lap_time += delta
	if go_flash > 0.0:
		go_flash = maxf(go_flash - delta, 0.0)
		if go_flash <= 0.0:
			_track.set_start_lights(0, false)
			_start_light_count = 0
	if record_flash > 0.0:
		record_flash = maxf(record_flash - delta, 0.0)
	if message_timer > 0.0:
		message_timer = maxf(message_timer - delta, 0.0)


func _update_start_lights() -> void:
	var elapsed := COUNTDOWN_TIME - countdown_left
	var reds := 0
	if elapsed > 0.4:
		reds = 1 + int((elapsed - 0.4) / 0.46)
	reds = clampi(reds, 0, 5)
	if reds == _start_light_count:
		return
	_start_light_count = reds
	_track.set_start_lights(reds, false)


# ---------------------------------------------------------------------------
# Lap timing / penalties / pit
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if get_tree().paused or not is_instance_valid(_car):
		return
	_update_track_progress()
	_update_vehicle_safety(delta)
	_update_pit(delta)


func _update_track_progress() -> void:
	var n := _track.centerline.size()
	if n < 32:
		return
	var prev := _track_index
	var idx := _track.closest_index(_car.global_position, prev, 40)
	_track_index = idx

	if not race_active:
		return

	if prev >= n - 8 and idx <= 8:
		var completed := _left_start_area
		_left_start_area = false
		if completed:
			_complete_lap()
	elif prev <= 8 and idx >= n - 8:
		if _left_start_area and not lap_invalid:
			lap_invalid = true
			_flash_message("TERS YÖN - TUR GEÇERSİZ", 2.2)
		_left_start_area = false

	if idx > 20 and idx < n - 20:
		_left_start_area = true


func _complete_lap() -> void:
	var lap_time := current_lap_time
	last_lap_time = lap_time
	current_lap += 1
	current_lap_time = 0.0
	var valid := not lap_invalid and lap_time >= MIN_LAP_TIME
	if valid:
		if best_lap_time < 0.0 or lap_time < best_lap_time:
			best_lap_time = lap_time
			record_flash = 2.7
			_save_records()
			_menu.set_best_lap(best_lap_time)
			_flash_message("YENİ TUR REKORU", 2.8)
		else:
			_flash_message("TUR TAMAMLANDI", 2.0)
	else:
		_flash_message("TUR GEÇERSİZ - SÜRE KAYDEDİLMEDİ", 2.6)
	lap_invalid = false
	_wrong_way_time = 0.0
	_off_track_time = 0.0


func _update_vehicle_safety(delta: float) -> void:
	if _car.global_position.y < -10.0:
		_respawn("ARAÇ KURTARILDI")
		return

	var up_dot := _car.global_basis.y.dot(Vector3.UP)
	if up_dot < 0.15 and _car.speed_ms < 4.0:
		_flip_time += delta
		if _flip_time > 2.5:
			_flip_time = 0.0
			_respawn("ARAÇ KURTARILDI")
	else:
		_flip_time = maxf(_flip_time - delta * 2.0, 0.0)

	if not race_active:
		return

	var tan := _track.get_forward_at(_track_index)
	var fwd := -_car.global_basis.z
	wrong_way = fwd.dot(tan) < -0.30 and _car.speed_ms > 2.5
	if wrong_way:
		_wrong_way_time += delta
		if _wrong_way_time > 3.0 and not lap_invalid:
			lap_invalid = true
			_flash_message("TERS YÖN - TUR GEÇERSİZ", 2.2)
	else:
		_wrong_way_time = maxf(_wrong_way_time - delta * 2.0, 0.0)

	if in_pit_lane:
		return

	var on_asphalt := false
	for w in _car.wheels:
		if w.contact and w.surface_name == "asphalt":
			on_asphalt = true
			break
	if not on_asphalt and _car.speed_ms > 1.5:
		_off_track_time += delta
		if _off_track_time > 1.2:
			_off_track_time = 0.0
			if not lap_invalid:
				lap_invalid = true
				_flash_message("PİST DIŞI - TUR GEÇERSİZ", 2.2)
	else:
		_off_track_time = maxf(_off_track_time - delta * 2.0, 0.0)


func _update_pit(delta: float) -> void:
	var now_in := _track.is_in_pit_lane(_car.global_position)
	if now_in and not in_pit_lane:
		_flash_message("PİT YOLU · 60 KM/S", 2.0)
	if not now_in and in_pit_lane:
		_flash_message("PİT ÇIKIŞI", 1.6)
	in_pit_lane = now_in
	pit_limiter_active = now_in
	_car.pit_limiter_enabled = now_in
	_car.speed_limit_kmh = PIT_SPEED_LIMIT

	if not now_in:
		pit_box_index = -1
		pit_service_active = false
		pit_awaiting_choice = false
		pit_compound_confirmed = false
		pit_service_progress = 0.0
		_pit_serviced_box = -99
		return

	pit_box_index = _track.pit_box_index(_car.global_position)
	if pit_box_index >= 0 and _car.speed_ms < 3.0 and pit_box_index != _pit_serviced_box:
		if not pit_service_active:
			if pit_compound_confirmed or _autotest:
				pit_awaiting_choice = false
				pit_service_active = true
			else:
				pit_awaiting_choice = true
				if _car.throttle_input < 0.25:
					_car.linear_velocity = _car.linear_velocity.move_toward(Vector3.ZERO, 12.0 * delta)
		if pit_service_active:
			_car.linear_velocity = _car.linear_velocity.move_toward(Vector3.ZERO, 15.0 * delta)
			pit_service_progress += delta
			if pit_service_progress >= PIT_SERVICE_TIME:
				if _car.has_method("set_tire_compound"):
					_car.set_tire_compound(selected_pit_compound)
				_car.service_pit()
				pit_stops += 1
				_pit_serviced_box = pit_box_index
				pit_service_active = false
				pit_awaiting_choice = false
				pit_compound_confirmed = false
				pit_service_progress = 0.0
				_flash_message("SERVİS TAMAM · P%d · %s LASTİK" % [pit_box_index + 1, ["YUMUŞAK", "ORTA", "SERT"][selected_pit_compound]], 2.5)
	else:
		pit_awaiting_choice = false
		if pit_service_active:
			pit_service_active = false
			pit_service_progress = 0.0


func _clear_pit() -> void:
	in_pit_lane = false
	pit_service_active = false
	pit_service_progress = 0.0
	pit_box_index = -1
	pit_stops = 0
	pit_limiter_active = false
	pit_compound_confirmed = false
	pit_awaiting_choice = false
	_pit_serviced_box = -99
	_car.pit_limiter_enabled = false


func _apply_starting_compound() -> void:
	var start_c := 1
	var settings := get_node_or_null("/root/Settings")
	if settings and "starting_compound" in settings:
		start_c = clampi(int(settings.starting_compound), 0, 2)
	selected_pit_compound = start_c
	if _car.has_method("set_tire_compound"):
		_car.set_tire_compound(start_c)


func select_pit_compound(compound: int, confirm: bool = true) -> void:
	selected_pit_compound = clampi(compound, 0, 2)
	var cname: String = ["YUMUŞAK", "ORTA", "SERT"][selected_pit_compound]
	if in_pit_lane:
		pit_compound_confirmed = confirm
		if pit_awaiting_choice and confirm:
			pit_awaiting_choice = false
			pit_service_active = true
			pit_service_progress = 0.0
		_flash_message("PİT LASTİĞİ: %s SEÇİLDİ" % cname, 1.8)
	else:
		_flash_message("SONRAKİ PİT LASTİĞİ: %s" % cname, 1.6)


func _respawn(reason: String) -> void:
	if not is_instance_valid(_car):
		return
	var idx := _track.closest_index(_car.global_position, -1)
	_car.place_at(_track.transform_at_progress(idx, 0.58))
	_track_index = idx
	var n := _track.centerline.size()
	_left_start_area = idx > 20 and idx < n - 20
	_flip_time = 0.0
	_off_track_time = 0.0
	_chase.setup(_car)
	if race_active:
		lap_invalid = true
		_flash_message(reason + " - TUR GEÇERSİZ", 2.2)
	else:
		_flash_message(reason, 2.2)


func _flash_message(text: String, duration: float) -> void:
	message_text = text
	message_timer = duration


# ---------------------------------------------------------------------------
# Records
# ---------------------------------------------------------------------------
func _load_records() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(RECORDS_PATH) == OK:
		best_lap_time = float(cfg.get_value("records", "best_lap", -1.0))


func _save_records() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best_lap", best_lap_time)
	cfg.save(RECORDS_PATH)


# ---------------------------------------------------------------------------
# Scripted physics test
# ---------------------------------------------------------------------------
func _process_autotest(delta: float) -> void:
	_test_time += delta
	var phase := 0
	if _test_time >= 10.0:
		phase = 3
	elif _test_time >= 7.0:
		phase = 2
	elif _test_time >= 5.0:
		phase = 1
	if phase != _test_stage:
		_test_stage = phase
		match phase:
			0:
				_release_all_actions()
				Input.action_press("throttle")
			1:
				Input.action_release("throttle")
				Input.action_press("brake")
			2:
				Input.action_release("brake")
				Input.action_press("throttle")
				Input.action_press("steer_right")
			3:
				Input.action_release("throttle")
				Input.action_release("steer_right")
				Input.action_press("brake")

	_test_max_speed = maxf(_test_max_speed, _car.speed_kmh / 3.6)
	_test_max_lat_g = maxf(_test_max_lat_g, absf(_car.lat_accel) / 9.81)
	_test_min_rpm = minf(_test_min_rpm, _car.rpm)
	_test_max_rpm = maxf(_test_max_rpm, _car.rpm)
	_test_gears[_car.gear] = true
	_test_distance = maxf(_test_distance, _test_start_pos.distance_to(_car.global_position))

	var contacts := 0
	for w in _car.wheels:
		if w.contact:
			contacts += 1
	_test_max_contacts = maxi(_test_max_contacts, contacts)

	if not _is_finite_vec(_car.global_position) or not _is_finite_vec(_car.linear_velocity) \
			or not is_finite(_car.rpm) or not is_finite(_car.speed_ms):
		_test_bad_math = true

	var log_index := int(_test_time / 0.5)
	if log_index > int((_test_time - delta) / 0.5):
		print("AUTOTEST t=%4.1f  hız=%6.1f km/h  rpm=%4d  vites=%2d  teker=%d  yan=%4.2f g  aşınma=%3d%%  konum=%s" % [
			_test_time, _car.speed_kmh, int(_car.rpm), _car.gear, contacts,
			absf(_car.lat_accel) / 9.81, int(_car.get_average_wear() * 100.0),
			str(_car.global_position.snapped(Vector3.ONE * 0.1))])

	if _test_time >= 12.0 and not _test_done:
		_test_done = true
		_finish_autotest()


func _finish_autotest() -> void:
	_release_all_actions()
	var gears: Array = _test_gears.keys()
	gears.sort()
	var checks := {
		"hız > 72 km/h": _test_max_speed > 20.0,
		"tekerlek teması": _test_max_contacts >= 4,
		"vites değişimi": gears.size() >= 2,
		"mesafe > 60 m": _test_distance > 60.0,
		"matematik geçerli": not _test_bad_math,
		"tur sayacı": current_lap_time > 5.0,
	}
	var failed := PackedStringArray()
	for key in checks:
		if not bool(checks[key]):
			failed.append(String(key))
	print("AUTOTEST özet: max_hız=%.1f km/h  max_rpm=%d  min_rpm=%d  vitesler=%s  max_temas=%d/4  mesafe=%.1f m  tur_süresi=%.2f s  yan=%.2f g  aşınma=%d%%" % [
		_test_max_speed * 3.6, int(_test_max_rpm), int(_test_min_rpm), str(gears),
		_test_max_contacts, _test_distance, current_lap_time, _test_max_lat_g,
		int(_car.get_average_wear() * 100.0)])
	print("AUTOTEST tekerlek yükü: " + _wheel_load_text())
	if failed.is_empty():
		print("AUTOTEST PASS")
		get_tree().quit(0)
	else:
		print("AUTOTEST FAIL: " + ", ".join(failed))
		get_tree().quit(1)


func _wheel_load_text() -> String:
	var names := ["FL", "FR", "RL", "RR"]
	var parts := PackedStringArray()
	for i in 4:
		var w: PrototypeCar.WheelState = _car.wheels[i]
		parts.append("%s:%dN%s" % [names[i], int(w.load), "" if w.contact else "(HAVA)"])
	return " ".join(parts)


func _release_all_actions() -> void:
	for action in ["throttle", "brake", "steer_left", "steer_right", "handbrake"]:
		Input.action_release(action)


func _is_finite_vec(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


# ---------------------------------------------------------------------------
# Screenshot test
# ---------------------------------------------------------------------------
func _process_shot(delta: float) -> void:
	if _shot_done:
		return
	_shot_time += delta
	if _shot_time >= _shot_delay:
		_shot_done = true
		_take_screenshot()


func _take_screenshot() -> void:
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() == "headless":
		print("SHOT: headless modda ekran görüntüsü desteklenmiyor.")
		get_tree().quit(0)
		return
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		print("SHOT: viewport görüntüsü boş.")
		get_tree().quit(1)
		return
	print("SHOT DEBUG: car=%s idx=%d n=%d pit=%s cam=%d" % [
		str(_car.global_position), _track_index, _track.centerline.size(),
		str(in_pit_lane), camera_mode])
	var out_arg := _get_arg_value("--out=")
	var path := ProjectSettings.globalize_path("res://screenshot.png")
	if not out_arg.is_empty():
		path = ProjectSettings.globalize_path(out_arg) if (out_arg.begins_with("res://") or out_arg.begins_with("user://")) else out_arg
	var base_dir := path.get_base_dir()
	if not base_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(base_dir)
	var err := img.save_png(path)
	print("SHOT: %s (hata=%d)" % [path, err])
	get_tree().quit(0 if err == OK else 1)


func _has_argument(arg: String) -> bool:
	return arg in OS.get_cmdline_args() or arg in OS.get_cmdline_user_args()


func _get_arg_value(prefix: String) -> String:
	var args := PackedStringArray()
	args.append_array(OS.get_cmdline_user_args())
	args.append_array(OS.get_cmdline_args())
	for a in args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""
