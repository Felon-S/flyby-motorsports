extends Node3D
## Flyby Motorsports race director: menu flow, session countdown, lap timing,
## pit lane/service logic, respawns and the wiring between car, track, camera,
## HUD, touch controls, skid marks and engine audio.
##
## Optional command-line modes:
##   --autotest                 drive a scripted test and print a physics report
##   --shot                     save a screenshot to res://screenshot.png and quit
##   --menu --car-select --pit --t1 --cockpit   extra screenshot angles

const RECORDS_PATH := "user://flyby_records.cfg"
const COUNTDOWN_TIME := 3.0
const MIN_LAP_TIME := 8.0
const PIT_SERVICE_TIME := 3.5
const PIT_SPEED_LIMIT := 60.0
const RACE_LAPS := 4
const TA_LAPS := 3
const ErsSystemScript := preload("res://scripts/gameplay/ers_system.gd")
const RaceSessionScript := preload("res://scripts/gameplay/race_session.gd")
const TimeAttackScript := preload("res://scripts/gameplay/time_attack.gd")
const GhostCarScript := preload("res://scripts/gameplay/ghost_car.gd")
const ResultsOverlayScript := preload("res://scripts/ui/results_overlay.gd")

enum Phase { MENU, CAR_SELECT, COUNTDOWN, RACE }

@onready var _track: RaceTrack = $Track
@onready var _car: PrototypeCar = $Car
@onready var _chase: ChaseCamera = $ChaseCamera
@onready var _skid: SkidMarks = $SkidMarks
@onready var _hud: RaceHud = $HUD/HudRoot
@onready var _audio: EngineAudio = $EngineAudio
@onready var _menu: MainMenu = $MenuLayer/MenuRoot
@onready var _pause: PauseMenu = $MenuLayer/PauseRoot
@onready var _touch: TouchControls = $TouchLayer/TouchRoot
var _car_select: Control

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

# Game modes ("practice" / "race" / "time_attack") and live mode state read by
# the HUD and tests.
var game_mode := "practice"
var records_path := RECORDS_PATH
var ghost_prefix := "user://flyby_ghost_"
var race_session = null
var time_attack = null
var ers = null
var race_position := 5
var race_gap_ahead := -1.0
var race_gap_behind := -1.0
## Persistent driver profile autoload (statistics + achievements). Optional:
## every call is guarded so tests and headless runs never depend on it.
var profile: Node = null
var _profile_top_speed := 0.0
var _profile_ers_recorded := false
## AudioDirector autoload (optional in tests/headless).
var audio_director: Node = null
var _audio_wind_accum := 0.0
var _audio_wind_level := 0.0
var _audio_weather := ""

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
var _ghost: Node3D = null
var _results: Control = null
var _touch_ers_on := false
var _ers_was_active := false
var _ta_timing_started := false
var _ta_sector_mark := 0
## Race grid starts behind the start/finish line. The first crossing only opens
## lap 1; it must never be counted as a completed (and invalid) lap.
var _race_grid_crossed := false

# Test mode state.
var _autotest := false
var _shot_mode := false
var _shot_menu := false
var _shot_car_select := false
var _shot_pit := false
var _shot_t1 := false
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
	get_tree().set_quit_on_go_back(false)
	_car.process_mode = Node.PROCESS_MODE_PAUSABLE
	_skid.process_mode = Node.PROCESS_MODE_PAUSABLE
	ers = ErsSystemScript.new()
	ers.reset_for_menu()
	_ensure_ers_input()
	_build_environment()
	_load_records()
	profile = get_node_or_null("/root/DriverProfile")
	audio_director = get_node_or_null("/root/AudioDirector")

	var cs_script := load("res://scripts/ui/car_select_menu.gd")
	if cs_script:
		_car_select = cs_script.new()
		_car_select.name = "CarSelectRoot"
		_car_select.visible = false
		$MenuLayer.add_child(_car_select)
		$MenuLayer.move_child(_car_select, 1)

	_ghost = GhostCarScript.new()
	_ghost.name = "GhostCar"
	add_child(_ghost)
	_ghost.visible = false

	_results = ResultsOverlayScript.new()
	_results.name = "ResultsRoot"
	$MenuLayer.add_child(_results)
	_results.retry_requested.connect(_on_results_retry)
	_results.menu_requested.connect(_on_results_menu)

	var settings := get_node_or_null("/root/Settings")
	if settings and "selected_car_id" in settings:
		_apply_car_config(String(settings.selected_car_id))

	_car.place_at(_track.get_spawn_transform())
	_track_index = _track.closest_index(_car.global_position, 0)
	_chase.setup(_car)
	_skid.setup(_car)
	_audio.setup(_car)
	_hud.setup(self, _track, _car)
	_touch.car = _car

	_menu.practice_requested.connect(_enter_car_select)
	if _menu.has_signal("race_requested"):
		_menu.race_requested.connect(_start_race_mode)
	if _menu.has_signal("time_attack_requested"):
		_menu.time_attack_requested.connect(_start_time_attack)
	_menu.quit_requested.connect(func() -> void: get_tree().quit())
	if is_instance_valid(_car_select):
		_car_select.back_requested.connect(_enter_menu)
		_car_select.orbit_dragged.connect(_chase.add_orbit_yaw)
		_car_select.car_confirmed.connect(_on_car_confirmed)
		if _car_select.has_signal("car_previewed"):
			_car_select.car_previewed.connect(_on_car_previewed)
	_pause.resume_requested.connect(_resume)
	_pause.restart_requested.connect(_restart)
	_pause.menu_requested.connect(_to_menu)
	_touch.pause_requested.connect(_toggle_pause)
	_touch.camera_requested.connect(_cycle_camera)
	_touch.reset_requested.connect(_touch_respawn)
	if _touch.has_signal("reverse_requested"):
		_touch.reverse_requested.connect(_toggle_reverse)
	if _touch.has_signal("tc_requested"):
		_touch.tc_requested.connect(_toggle_tc)
	if _touch.has_signal("abs_requested"):
		_touch.abs_requested.connect(_toggle_abs)
	if _touch.has_signal("ers_requested"):
		_touch.ers_requested.connect(_on_ers_toggled)

	if settings:
		settings.apply_quality()
		if not settings.changed.is_connected(_on_settings_changed_audio):
			settings.changed.connect(_on_settings_changed_audio)
	_on_settings_changed_audio()

	_track.set_start_lights(0, false)
	_start_light_count = 0
	_register_window_title()
	# Tur 3 gorsel modulleri (autoload degil; main tarafindan eklenir).
	var post_script := load("res://scripts/render/post_fx.gd")
	if post_script:
		var post_fx: Node = post_script.new()
		post_fx.name = "PostFX"
		add_child(post_fx)
	var dressing_script := load("res://scripts/track/track_dressing.gd")
	if dressing_script:
		var dressing: Node = dressing_script.new()
		dressing.name = "TrackDressing"
		add_child(dressing)
	var fx_script := load("res://scripts/fx/vehicle_fx.gd")
	if fx_script:
		var vehicle_fx: Node = fx_script.new()
		vehicle_fx.name = "VehicleFX"
		vehicle_fx.car = _car
		add_child(vehicle_fx)

	_autotest = _has_argument("--autotest")
	_shot_mode = _has_argument("--shot")
	_shot_menu = _has_argument("--menu")
	_shot_car_select = _has_argument("--car-select")
	_shot_pit = _has_argument("--pit")
	_shot_t1 = _has_argument("--t1")
	_shot_cockpit = _has_argument("--cockpit")

	if _autotest:
		_start_session()
		_begin_race()
		_test_start_pos = _car.global_position
		print("AUTOTEST: başlıyor (hız, vites, süspansiyon ve lastik kontrolü)")
	elif _shot_mode:
		_shot_delay = 2.0 if (_shot_menu or _shot_car_select) else 1.4
		if _shot_menu:
			_enter_menu()
		elif _shot_car_select:
			_enter_car_select()
		else:
			_start_session()
			if _shot_pit:
				var xform := _track.get_pit_box_transform(1)
				_car.place_at(xform)
				_track_index = _track.closest_index(_car.global_position, 0)
			elif _shot_t1:
				var idx_t1 := _track.closest_index(Vector3(0.0, 0.0, -705.0), -1)
				_car.place_at(_track.transform_at_progress(idx_t1, 0.58))
				_track_index = idx_t1
			if _shot_cockpit:
				_chase.set_mode(ChaseCamera.MODE_COCKPIT)
				camera_mode = _chase.camera_mode
			_begin_race()
			_chase.snap_to_target()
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
	# Sky, sun/moon, ambient, fog, tonemap + lightning budget now live in
	# scripts/render/render_director.gd (keeps main.gd small and lets the
	# director react to Settings.changed: time_of_day / weather / quality).
	var rd_script := load("res://scripts/render/render_director.gd")
	if rd_script:
		var director: Node = rd_script.new()
		director.name = "RenderDirector"
		add_child(director)


# ---------------------------------------------------------------------------
# Menu / session flow
# ---------------------------------------------------------------------------
func _enter_menu() -> void:
	get_tree().paused = false
	_phase = Phase.MENU
	game_mode = "practice"
	race_active = false
	countdown_left = COUNTDOWN_TIME
	go_flash = 0.0
	wrong_way = false
	lap_invalid = false
	_close_results()
	_clear_race_actors()
	_audio_set_mode("menu")
	_touch_ers_on = false
	if ers != null:
		ers.reset_for_menu()
	_apply_ers_to_car()
	_sync_touch_ers()
	if profile != null:
		profile.finish_drive()
	var settings := get_node_or_null("/root/Settings")
	if settings and "selected_car_id" in settings:
		_apply_car_config(String(settings.selected_car_id))
	_car.controls_locked = true
	_car.pit_limiter_enabled = false
	_car.place_at(_track.get_spawn_transform())
	_car.reset_tires()
	_track_index = _track.closest_index(_car.global_position, 0)
	_chase.set_car_select_mode(false)
	_chase.set_menu_mode(true)
	_chase.set_mode(ChaseCamera.MODE_CHASE)
	_chase.snap_to_target()
	# Tire marks from the finished session must not float around the menu car.
	_skid.clear()
	_audio.set_engine_active(false)
	_track.set_start_lights(0, false)
	_start_light_count = 0
	_hud.visible = false
	if is_instance_valid(_touch):
		if _touch.has_method("reset_inputs"):
			_touch.reset_inputs()
		_touch.set_active(false)
	_pause.close()
	if is_instance_valid(_car_select):
		if _car_select.has_method("hide_selector"):
			_car_select.hide_selector()
		else:
			_car_select.visible = false
	_menu.set_best_lap(best_lap_time)
	_menu.show_menu()
	_clear_pit()
	_apply_starting_compound()


func _enter_car_select() -> void:
	get_tree().paused = false
	_phase = Phase.CAR_SELECT
	game_mode = "practice"
	race_active = false
	_close_results()
	_clear_race_actors()
	_audio_set_mode("menu")
	_touch_ers_on = false
	if ers != null:
		ers.reset_for_menu()
	_apply_ers_to_car()
	_sync_touch_ers()
	_car.controls_locked = true
	_car.pit_limiter_enabled = false
	_car.place_at(_track.get_spawn_transform())
	_car.reset_tires()
	_track_index = _track.closest_index(_car.global_position, 0)
	_chase.set_menu_mode(false)
	_chase.set_car_select_mode(true)
	_chase.snap_to_target()
	_skid.clear()
	_audio.set_engine_active(false)
	_track.set_start_lights(0, false)
	_start_light_count = 0
	_hud.visible = false
	if is_instance_valid(_touch):
		if _touch.has_method("reset_inputs"):
			_touch.reset_inputs()
		_touch.set_active(false)
	_pause.close()
	_menu.hide_menu()
	if is_instance_valid(_car_select):
		if _car_select.has_method("set_best_lap"):
			_car_select.set_best_lap(best_lap_time)
		if _car_select.has_method("show_selector"):
			_car_select.show_selector()
		else:
			_car_select.visible = true
	_clear_pit()
	_apply_starting_compound()


func _apply_car_config(car_id: String) -> void:
	if car_id.is_empty():
		return
	if is_instance_valid(_car) and _car.has_method("apply_car_config"):
		_car.apply_car_config(car_id)
	if is_instance_valid(_audio) and _audio.has_method("set_car_profile"):
		_audio.call("set_car_profile", car_id)


func get_current_car_id() -> String:
	var settings := get_node_or_null("/root/Settings")
	if settings and "selected_car_id" in settings:
		var cid := String(settings.selected_car_id).strip_edges()
		if not cid.is_empty():
			return cid
	return "flyby_gtp"


func _apply_requested_car(car_id: String) -> void:
	var resolved := car_id.strip_edges()
	if resolved.is_empty():
		resolved = get_current_car_id()
	_apply_car_config(resolved)
	var settings := get_node_or_null("/root/Settings")
	if settings and "selected_car_id" in settings and not resolved.is_empty():
		if String(settings.selected_car_id) != resolved:
			settings.selected_car_id = resolved
			if settings.has_method("save_settings"):
				settings.save_settings()


func _ensure_ers_input() -> void:
	if not InputMap.has_action("ers_boost"):
		InputMap.add_action("ers_boost", 0.2)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_SHIFT
		InputMap.action_add_event("ers_boost", ev)


func _on_car_previewed(car_id: String) -> void:
	_apply_car_config(car_id)


func _on_car_confirmed(car_id: String = "") -> void:
	var resolved_id := car_id
	var settings := get_node_or_null("/root/Settings")
	if resolved_id.is_empty() and settings and "selected_car_id" in settings:
		resolved_id = String(settings.selected_car_id)
	_apply_car_config(resolved_id)
	if settings and "selected_car_id" in settings and not resolved_id.is_empty():
		settings.selected_car_id = resolved_id
	if is_instance_valid(_car_select):
		if _car_select.has_method("hide_selector"):
			_car_select.hide_selector()
		else:
			_car_select.visible = false
	_chase.set_car_select_mode(false)
	_start_practice()


func _start_practice() -> void:
	_start_session("practice")
	_countdown()


func _start_race_mode(car_id: String = "") -> void:
	_apply_requested_car(car_id)
	_start_session("race")
	race_session = RaceSessionScript.new()
	race_session.name = "RaceSession"
	add_child(race_session)
	race_session.configure(self, _track, _car, RACE_LAPS)
	_car.place_at(race_session.player_grid_transform())
	_track_index = race_session.player_grid_index()
	_left_start_area = false
	race_position = race_session.get_player_position()
	race_gap_ahead = -1.0
	race_gap_behind = -1.0
	_update_race_live_state()
	_chase.snap_to_target()
	_countdown()


func _start_time_attack(car_id: String = "") -> void:
	_apply_requested_car(car_id)
	_start_session("time_attack")
	time_attack = TimeAttackScript.new()
	time_attack.configure(get_current_car_id(), records_path, TA_LAPS, ghost_prefix)
	_ta_timing_started = false
	_ta_sector_mark = 0
	_sync_ghost_from_time_attack()
	if is_instance_valid(_ghost):
		_ghost.visible = false
	_chase.snap_to_target()
	_countdown()


func _clear_race_actors() -> void:
	if is_instance_valid(race_session) and race_session.has_method("stop"):
		race_session.stop()
	if is_instance_valid(race_session):
		race_session.queue_free()
	race_session = null
	time_attack = null
	_ta_timing_started = false
	_ta_sector_mark = 0
	if is_instance_valid(_ghost):
		_ghost.clear_ghost()
		_ghost.visible = false


func _close_results() -> void:
	if is_instance_valid(_results) and _results.has_method("hide_overlay"):
		_results.hide_overlay()


func is_results_open() -> bool:
	return is_instance_valid(_results) and _results.is_open()


func _on_results_retry() -> void:
	match game_mode:
		"race":
			_start_race_mode(get_current_car_id())
		"time_attack":
			_start_time_attack(get_current_car_id())
		_:
			_start_session("practice")
			_countdown()


func _on_results_menu() -> void:
	_to_menu()


func _start_session(mode: String = "practice") -> void:
	get_tree().paused = false
	_pause.close()
	_close_results()
	_clear_race_actors()
	game_mode = mode
	_audio_set_mode(mode)
	_audio_wind_level = 0.0
	_audio_wind_accum = 0.0
	_menu.hide_menu()
	if is_instance_valid(_car_select):
		if _car_select.has_method("hide_selector"):
			_car_select.hide_selector()
		else:
			_car_select.visible = false
	_hud.visible = true
	if is_instance_valid(_touch):
		if _touch.has_method("reset_inputs"):
			_touch.reset_inputs()
		_touch.set_active(_touch_enabled())
	_skid.clear()
	_audio.set_engine_active(true)
	if _track.has_method("reset_dynamic_props"):
		_track.reset_dynamic_props()
	_reset_session_state()
	_clear_pit()
	_car.controls_locked = true
	_car.place_at(_track.get_spawn_transform())
	_car.reset_tires()
	_car.auto_shift_state = true
	var settings := get_node_or_null("/root/Settings")
	if settings:
		settings.apply_quality()
	_track_index = _track.closest_index(_car.global_position, 0)
	_chase.set_menu_mode(false)
	_chase.set_car_select_mode(false)
	_chase.set_mode(0)
	if settings:
		_chase.set_mode(int(settings.camera_mode))
	camera_mode = _chase.camera_mode
	_track.set_start_lights(0, false)
	_start_light_count = 0
	_apply_starting_compound()
	_ta_timing_started = false
	_ta_sector_mark = 0
	_touch_ers_on = false
	_ers_was_active = false
	_profile_ers_recorded = false
	_profile_top_speed = 0.0
	_profile_start_drive()
	if ers != null:
		ers.reset_for_session(get_current_car_id())
	_apply_ers_to_car()
	_sync_touch_ers()
	_chase.snap_to_target()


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
	_race_grid_crossed = false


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
	_audio_play("countdown_go")
	_start_light_count = 5
	_ers_was_active = false
	_profile_top_speed = 0.0
	_race_grid_crossed = false
	if game_mode == "race" and is_instance_valid(race_session):
		race_session.begin()
		_update_race_live_state()
	elif game_mode == "time_attack" and is_instance_valid(time_attack):
		_ta_timing_started = false
		_ta_sector_mark = 0


func _resume() -> void:
	get_tree().paused = false
	_pause.close()


func _restart() -> void:
	get_tree().paused = false
	_pause.close()
	if game_mode == "race":
		_start_race_mode(get_current_car_id())
	elif game_mode == "time_attack":
		_start_time_attack(get_current_car_id())
	else:
		_start_session("practice")
		_countdown()


func _to_menu() -> void:
	get_tree().paused = false
	_pause.close()
	_hud.visible = false
	_enter_menu()


func _toggle_pause() -> void:
	if _phase == Phase.MENU or _phase == Phase.CAR_SELECT or _autotest or _shot_mode or is_results_open():
		return
	if get_tree().paused:
		_resume()
	else:
		if is_instance_valid(_touch) and _touch.has_method("reset_inputs"):
			_touch.reset_inputs()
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


func _toggle_reverse() -> void:
	if get_tree().paused or not race_active:
		return
	if _car.has_method("toggle_reverse"):
		var ok: bool = _car.toggle_reverse()
		if ok:
			if _car.gear == -1:
				_flash_message("GERİ VİTES (R) AKTİF", 1.5)
			else:
				_flash_message("İLERİ VİTES (D)", 1.5)
		else:
			_flash_message("GERİ VİTES İÇİN YAVAŞLAYIN (< 28 KM/S)", 1.8)
	if _touch:
		_touch.queue_redraw()


func _toggle_tc() -> void:
	if get_tree().paused or not race_active:
		return
	_car.tc_enabled = not _car.tc_enabled
	_flash_message("TC: %s" % ("AÇIK" if _car.tc_enabled else "KAPALI"), 1.3)
	if _touch:
		_touch.queue_redraw()


func _toggle_abs() -> void:
	if get_tree().paused or not race_active:
		return
	_car.abs_enabled = not _car.abs_enabled
	_flash_message("ABS: %s" % ("AÇIK" if _car.abs_enabled else "KAPALI"), 1.3)
	if _touch:
		_touch.queue_redraw()


func _touch_respawn() -> void:
	if get_tree().paused:
		return
	if _phase == Phase.COUNTDOWN:
		_restart()
	elif _phase == Phase.RACE and race_active:
		_respawn("PİSTE DÖNÜLDÜ")


func _touch_enabled() -> bool:
	var settings := get_node_or_null("/root/Settings")
	if settings:
		return settings.is_touch_enabled()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_request()


func _handle_back_request() -> void:
	if _autotest or _shot_mode:
		return
	if is_results_open():
		_on_results_menu()
		return
	match _phase:
		Phase.MENU:
			if is_instance_valid(_menu) and _menu.has_method("is_settings_open") and _menu.is_settings_open():
				_menu.close_settings()
		Phase.CAR_SELECT:
			_enter_menu()
		Phase.COUNTDOWN, Phase.RACE:
			_toggle_pause()


# ---------------------------------------------------------------------------
# Frame update
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	camera_mode = _chase.camera_mode
	if _autotest:
		_process_autotest(delta)
	elif _shot_mode:
		_process_shot(delta)

	_sync_touch_ers()
	_update_audio_wind(delta)
	if get_tree().paused:
		return

	if _phase == Phase.MENU or _phase == Phase.CAR_SELECT:
		return

	if _phase == Phase.COUNTDOWN:
		countdown_left = maxf(countdown_left - delta, 0.0)
		_update_start_lights()
		if countdown_left <= 0.0:
			_begin_race()
		return

	if not race_active:
		return

	current_lap_time += delta
	if _profile_available() and race_active:
		_profile_top_speed = maxf(_profile_top_speed, _car.speed_kmh)
		profile.tick(delta, _car.speed_kmh, maxf(_car.speed_ms, 0.0) * delta)
	if go_flash > 0.0:
		go_flash = maxf(go_flash - delta, 0.0)
		if go_flash <= 0.0:
			_track.set_start_lights(0, false)
			_start_light_count = 0
	if record_flash > 0.0:
		record_flash = maxf(record_flash - delta, 0.0)
	if message_timer > 0.0:
		message_timer = maxf(message_timer - delta, 0.0)
	if game_mode == "time_attack" and race_active and _ta_timing_started and is_instance_valid(time_attack):
		var n_t := maxi(_track.centerline.size(), 1)
		time_attack.update_delta(current_lap_time, float(_track_index) / float(n_t))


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
	if reds > 0:
		_audio_play("countdown_beep")


# ---------------------------------------------------------------------------
# Lap timing / penalties / pit
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if get_tree().paused or not is_instance_valid(_car):
		return
	_update_track_progress()
	_update_vehicle_safety(delta)
	_update_pit(delta)
	_update_ers(delta)
	_update_modes(delta)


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
		if game_mode == "race" and not _race_grid_crossed:
			# Grid rollout: lights went green behind the line, this is the
			# start of lap 1, not the end of a lap.
			_race_grid_crossed = true
		elif completed:
			_complete_lap()
		elif game_mode == "time_attack" and not _ta_timing_started and is_instance_valid(time_attack):
			# The grid roller distance is not part of the timed lap: the clock
			# starts when the car first crosses the start/finish line.
			_ta_timing_started = true
			current_lap_time = 0.0
			_ta_sector_mark = 0
			record_flash = 0.0
			time_attack.begin_lap()
			time_attack.record_sample(0.0, _car.global_transform, _car.throttle_input, _car.brake_input, _car.steer_input)
			_flash_message("ZAMAN TURU BAŞLADI", 1.4)
	elif prev <= 8 and idx >= n - 8:
		if _left_start_area and not lap_invalid:
			lap_invalid = true
			_flash_message("TERS YÖN - TUR GEÇERSİZ", 2.2)
		_left_start_area = false

	if game_mode == "time_attack" and race_active and _ta_timing_started and is_instance_valid(time_attack):
		var s1 := int(n / 3)
		var s2 := int((n * 2) / 3)
		if _ta_sector_mark == 0 and prev < s1 and idx >= s1:
			_ta_sector_mark = 1
			time_attack.on_sector(1, current_lap_time)
		elif _ta_sector_mark == 1 and prev < s2 and idx >= s2:
			_ta_sector_mark = 2
			time_attack.on_sector(2, current_lap_time)

	if idx > 20 and idx < n - 20:
		_left_start_area = true


func _complete_lap() -> void:
	var lap_time := current_lap_time
	var valid := not lap_invalid and lap_time >= MIN_LAP_TIME
	last_lap_time = lap_time
	current_lap += 1
	current_lap_time = 0.0
	if game_mode == "time_attack" and is_instance_valid(time_attack):
		var samples: Array = time_attack.take_lap_samples()
		var res: Dictionary = time_attack.complete_lap(lap_time, samples, valid)
		_profile_record_lap(lap_time, bool(res.get("valid", false)))
		_ta_sector_mark = 0
		_sync_ghost_from_time_attack()
		if bool(res.get("valid", false)):
			var improved_global := false
			if best_lap_time < 0.0 or lap_time < best_lap_time:
				best_lap_time = lap_time
				improved_global = true
				_save_records()
				_menu.set_best_lap(best_lap_time)
				if is_instance_valid(_car_select) and _car_select.has_method("set_best_lap"):
					_car_select.set_best_lap(best_lap_time)
			if bool(res.get("new_best", false)) or improved_global:
				record_flash = 2.7
				_audio_play("new_record")
				if bool(res.get("new_best", false)) and not improved_global:
					_flash_message("YENİ KİŞİSEL EN İYİ", 2.6)
				else:
					_flash_message("YENİ TUR REKORU", 2.8)
			else:
				_flash_message("TUR TAMAMLANDI", 2.0)
				_audio_play("lap_complete")
		else:
			_flash_message("TUR GEÇERSİZ - SÜRE KAYDEDİLMEDİ", 2.6)
			_audio_play("penalty")
		lap_invalid = false
		_wrong_way_time = 0.0
		_off_track_time = 0.0
		if bool(res.get("finished", false)):
			_finish_time_attack(res)
		return
	_profile_record_lap(lap_time, valid)
	if valid:
		if best_lap_time < 0.0 or lap_time < best_lap_time:
			best_lap_time = lap_time
			record_flash = 2.7
			_save_records()
			_menu.set_best_lap(best_lap_time)
			if is_instance_valid(_car_select) and _car_select.has_method("set_best_lap"):
				_car_select.set_best_lap(best_lap_time)
			_flash_message("YENİ TUR REKORU", 2.8)
			_audio_play("new_record")
		else:
			if game_mode == "race":
				_flash_message("TUR %d TAMAMLANDI" % maxi(current_lap - 1, 1), 1.8)
			else:
				_flash_message("TUR TAMAMLANDI", 2.0)
			_audio_play("lap_complete")
	else:
		_flash_message("TUR GEÇERSİZ - SÜRE KAYDEDİLMEDİ", 2.6)
		_audio_play("penalty")
	lap_invalid = false
	_wrong_way_time = 0.0
	_off_track_time = 0.0
	if game_mode == "race" and race_active and is_instance_valid(race_session):
		var info: Dictionary = race_session.on_player_lap(lap_time, valid)
		if bool(info.get("finished", false)):
			_finish_race()
		else:
			_update_race_live_state()


# ---------------------------------------------------------------------------
# Mode helpers: race / time attack / ERS
# ---------------------------------------------------------------------------
func _update_race_live_state() -> void:
	if not is_instance_valid(race_session):
		return
	var gaps: Dictionary = race_session.get_gaps()
	race_position = int(gaps.get("position", 1))
	race_gap_ahead = float(gaps.get("ahead", -1.0))
	race_gap_behind = float(gaps.get("behind", -1.0))


func get_race_gaps() -> Dictionary:
	if is_instance_valid(race_session):
		var g: Dictionary = race_session.get_gaps()
		race_position = int(g.get("position", race_position))
		race_gap_ahead = float(g.get("ahead", -1.0))
		race_gap_behind = float(g.get("behind", -1.0))
		return g
	var total := 5
	if is_instance_valid(race_session):
		total = race_session.get_ai_count() + 1
	return {"position": race_position, "total": total, "ahead": -1.0, "behind": -1.0, "ahead_name": "", "behind_name": ""}


func get_race_total_laps() -> int:
	if is_instance_valid(race_session):
		return int(race_session.total_laps)
	return RACE_LAPS


## Player progress in race coordinates: completed laps * lap length plus the
## signed position along the lap (negative while still behind the start line).
func get_player_race_progress() -> float:
	var n := _track.centerline.size()
	if n <= 0:
		return 0.0
	var length := _track.track_length
	var track_pos := float(_track_index) / float(n) * length
	if _track_index > n - 60:
		track_pos -= length
	return float(maxi(current_lap - 1, 0)) * length + track_pos


## Minimap dots for AI rivals (race) and the ghost car (time attack).
func get_minimap_blips() -> Array:
	var out: Array = []
	if game_mode == "race" and is_instance_valid(race_session):
		for ai in race_session.ai_racers:
			if is_instance_valid(ai):
				out.append({"pos": ai.global_position, "color": ai.color, "ghost": false})
	elif game_mode == "time_attack" and is_instance_valid(_ghost) and _ghost.visible:
		out.append({"pos": _ghost.global_position, "color": Color(0.42, 0.86, 1.0), "ghost": true})
	return out


func _update_modes(delta: float) -> void:
	if game_mode == "race" and is_instance_valid(race_session):
		if race_active:
			race_session.tick(delta)
			_update_race_live_state()
		return
	if game_mode == "time_attack" and is_instance_valid(time_attack):
		if race_active and _ta_timing_started:
			time_attack.record_sample(current_lap_time, _car.global_transform, _car.throttle_input, _car.brake_input, _car.steer_input)
			_update_ghost_playback()
		elif is_instance_valid(_ghost):
			_ghost.visible = false


func _sync_ghost_from_time_attack() -> void:
	if not is_instance_valid(_ghost) or time_attack == null:
		return
	if bool(time_attack.ghost_available) and time_attack.ghost_samples.size() >= 2:
		_ghost.set_samples(time_attack.ghost_samples, time_attack.ghost_lap_time)
		_ghost.visible = false
	else:
		_ghost.clear_ghost()


func _update_ghost_playback() -> void:
	if not is_instance_valid(_ghost) or not is_instance_valid(time_attack):
		return
	if not bool(time_attack.ghost_available) or _ghost.get_sample_count() < 2:
		_ghost.visible = false
		return
	if _ta_timing_started:
		_ghost.play_from(current_lap_time)
	else:
		_ghost.visible = false


func _enter_results_state() -> void:
	race_active = false
	_car.controls_locked = true
	_touch_ers_on = false
	if ers != null:
		ers.stop_deploy()
	_apply_ers_to_car()
	if audio_director != null and audio_director.has_method("set_boost_active"):
		audio_director.call("set_boost_active", false)
	if _audio.has_method("set_boost_active"):
		_audio.call("set_boost_active", false)
	if is_instance_valid(_touch):
		if _touch.has_method("reset_inputs"):
			_touch.reset_inputs()
		_touch.set_active(false)
	if is_instance_valid(_ghost):
		_ghost.visible = false
	_audio.set_engine_active(false)
	_sync_touch_ers()


func _finish_race() -> void:
	if is_instance_valid(race_session) and race_session.has_method("stop"):
		race_session.stop()
	_enter_results_state()
	var rows: Array = []
	var meta := {"total_laps": RACE_LAPS, "player_position": 0, "mode": "race"}
	if is_instance_valid(race_session):
		rows = race_session.results.duplicate(true)
		meta["player_position"] = int(race_session.player_finish_position)
	if is_instance_valid(_results):
		_results.show_race(rows, meta)
	_audio_set_mode("results", "race")
	message_timer = 0.0
	if _profile_available():
		var total_cars := rows.size() if not rows.is_empty() else 5
		profile.record_race_finish(int(meta.get("player_position", 0)), total_cars)
		profile.finish_drive()


func _finish_time_attack(res: Dictionary) -> void:
	_enter_results_state()
	var data := {
		"total_laps": TA_LAPS,
		"best_lap": -1.0, "pb": -1.0,
		"sectors": [-1.0, -1.0, -1.0], "best_sectors": [-1.0, -1.0, -1.0],
		"last_result": res, "medal": "", "ghost": false,
		"new_best": bool(res.get("new_best", false)),
		"goals": [TimeAttackScript.GOLD_TIME, TimeAttackScript.SILVER_TIME, TimeAttackScript.BRONZE_TIME],
	}
	if is_instance_valid(time_attack):
		data["best_lap"] = time_attack.session_best_lap
		data["pb"] = time_attack.best_lap_time
		data["sectors"] = time_attack.session_best_sectors.duplicate()
		data["best_sectors"] = time_attack.best_sectors.duplicate()
		data["medal"] = time_attack.medal_for(time_attack.session_best_lap)
		data["ghost"] = bool(time_attack.ghost_available)
		data["total_laps"] = time_attack.total_laps
	if is_instance_valid(_results):
		_results.show_time_attack(data)
	_audio_set_mode("results", "time_attack")
	message_timer = 0.0
	if _profile_available():
		profile.finish_drive()


func _on_ers_toggled(on: bool) -> void:
	if not race_active or get_tree().paused:
		_touch_ers_on = false
		_sync_touch_ers()
		return
	_touch_ers_on = on
	_sync_touch_ers()


func _sync_touch_ers() -> void:
	if not is_instance_valid(_touch) or ers == null:
		return
	_touch.ers_active = bool(ers.active)
	_touch.ers_energy = float(ers.energy)
	_touch.ers_ready = bool(ers.ready_for_session) and _phase == Phase.RACE


func _apply_ers_to_car() -> void:
	if not is_instance_valid(_car) or ers == null:
		return
	var scale_value := float(ers.boost_scale)
	if "boost_scale" in _car:
		_car.set("boost_scale", scale_value)
	_car.set_meta("ers_boost_scale", scale_value)


func _update_ers(delta: float) -> void:
	if ers == null or not is_instance_valid(_car):
		return
	var key_down := false
	if InputMap.has_action("ers_boost"):
		key_down = Input.is_action_pressed("ers_boost")
	ers.holding = _touch_ers_on or key_down
	var driving := race_active and _phase == Phase.RACE and not get_tree().paused
	ers.update(delta, _car.throttle_input, _car.brake_input, _car.speed_kmh, driving)
	_apply_ers_to_car()
	var is_active := bool(ers.active)
	if is_active and not _ers_was_active:
		if _profile_available() and not _profile_ers_recorded:
			_profile_ers_recorded = true
			profile.record_ers_use()
		_audio_play("boost_start")
		if audio_director != null and audio_director.has_method("set_boost_active"):
			audio_director.call("set_boost_active", true)
		if _audio.has_method("set_boost_active"):
			_audio.call("set_boost_active", true)
	elif not is_active and _ers_was_active:
		if audio_director != null and audio_director.has_method("set_boost_active"):
			audio_director.call("set_boost_active", false)
		if _audio.has_method("set_boost_active"):
			_audio.call("set_boost_active", false)
	_ers_was_active = is_active
	if not driving:
		_touch_ers_on = false
	_sync_touch_ers()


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

	var on_track := false
	var on_escape := false
	for w in _car.wheels:
		if not w.contact:
			continue
		if w.surface_name == "asphalt" or w.surface_name == "kerb":
			on_track = true
		elif w.surface_name == "escape_asphalt":
			on_escape = true
	if on_escape:
		_off_track_time = maxf(_off_track_time - delta * 2.0, 0.0)
		if _car.speed_kmh > 95.0 and not lap_invalid:
			lap_invalid = true
			# Only the Rettifilo/T2 area is the Turn 1 chicane. The Roggia
			# apron and other paved runoff also use "escape_asphalt", so do
			# not blame Turn 1 when the car is a kilometre away.
			var pz := _car.global_position.z
			if pz < -700.0 and pz > -940.0:
				_flash_message("1. VİRAJ ŞİKAN KESİLDİ - TUR GEÇERSİZ", 2.4)
			else:
				_flash_message("KAÇIŞ ALANI - TUR GEÇERSİZ", 2.4)
	elif not on_track and _car.speed_ms > 1.5:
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
				if _profile_available():
					profile.record_pit_stop()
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
	if is_instance_valid(_touch) and _touch.has_method("reset_inputs"):
		_touch.reset_inputs()
	if is_instance_valid(_skid) and _skid.has_method("stop_active_streaks"):
		_skid.stop_active_streaks()
	_clear_pit()
	var idx := _track.closest_index(_car.global_position, -1)
	_car.place_at(_track.transform_at_progress(idx, 0.58))
	_track_index = idx
	var n := _track.centerline.size()
	_left_start_area = idx > 20 and idx < n - 20
	if game_mode == "time_attack" and _ta_timing_started and is_instance_valid(time_attack):
		var s1 := int(n / 3)
		var s2 := int((n * 2) / 3)
		_ta_sector_mark = 2 if idx >= s2 else (1 if idx >= s1 else 0)
		time_attack.mark_lap_invalid()
		lap_invalid = true
	wrong_way = false
	_wrong_way_time = 0.0
	_flip_time = 0.0
	_off_track_time = 0.0
	_chase.snap_to_target()
	if race_active and current_lap_time > 1.0:
		lap_invalid = true
		_flash_message(reason + " - TUR GEÇERSİZ", 2.2)
	else:
		_flash_message(reason, 2.2)


func _flash_message(text: String, duration: float) -> void:
	message_text = text
	message_timer = duration


# ---------------------------------------------------------------------------
# Driver profile bridge (optional autoload; never used by headless tests)
# ---------------------------------------------------------------------------
func _profile_available() -> bool:
	return profile != null and not _autotest and not _shot_mode and DisplayServer.get_name() != "headless"


func _profile_conditions() -> Dictionary:
	var tod := "day"
	var wx := "dry"
	var settings := get_node_or_null("/root/Settings")
	if settings:
		if "time_of_day" in settings:
			tod = String(settings.time_of_day)
		if "weather" in settings:
			wx = String(settings.weather)
	return {"time_of_day": tod, "weather": wx}


func _profile_start_drive() -> void:
	if not _profile_available():
		return
	var cond := _profile_conditions()
	profile.start_drive(get_current_car_id(), String(cond["time_of_day"]), String(cond["weather"]))


func _profile_record_lap(lap_time: float, valid: bool) -> void:
	if not _profile_available():
		return
	var cond := _profile_conditions()
	profile.record_lap(get_current_car_id(), lap_time, valid, String(cond["time_of_day"]), String(cond["weather"]), _profile_top_speed)


# ---------------------------------------------------------------------------
# Audio bridge (AudioDirector autoload; all calls are optional/null-safe)
# ---------------------------------------------------------------------------
func _audio_set_mode(mode: String, return_to: String = "") -> void:
	if audio_director != null and audio_director.has_method("set_mode"):
		audio_director.call("set_mode", mode, return_to)


func _audio_play(sfx_name: String, volume_db: float = 0.0) -> void:
	if audio_director != null and audio_director.has_method("play_sfx"):
		audio_director.call("play_sfx", sfx_name, volume_db)


func _on_settings_changed_audio() -> void:
	if audio_director == null or not audio_director.has_method("set_weather"):
		return
	var settings := get_node_or_null("/root/Settings")
	if settings == null or not ("weather" in settings):
		return
	var w := String(settings.weather)
	if w != _audio_weather:
		_audio_weather = w
		audio_director.call("set_weather", w)


func _update_audio_wind(delta: float) -> void:
	if audio_director == null or _autotest or _shot_mode:
		return
	_audio_wind_accum += delta
	if _audio_wind_accum < 0.25:
		return
	_audio_wind_accum = 0.0
	var target := 0.0
	if race_active and _phase == Phase.RACE and not get_tree().paused:
		target = clampf((_car.speed_kmh - 90.0) / 230.0, 0.0, 1.0)
	if absf(target - _audio_wind_level) >= 0.05 or (target <= 0.001 and _audio_wind_level > 0.001):
		_audio_wind_level = target
		if audio_director.has_method("set_wind_active"):
			audio_director.call("set_wind_active", target > 0.01, maxf(target, 0.05))


# ---------------------------------------------------------------------------
# Records
# ---------------------------------------------------------------------------
func _load_records() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(records_path) == OK:
		best_lap_time = float(cfg.get_value("records", "best_lap", -1.0))


func _save_records() -> void:
	var cfg := ConfigFile.new()
	cfg.load(records_path)
	cfg.set_value("records", "best_lap", best_lap_time)
	cfg.set_value("records", "car_id", get_current_car_id())
	cfg.save(records_path)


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
	for action in ["throttle", "brake", "steer_left", "steer_right", "handbrake", "ers_boost"]:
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
