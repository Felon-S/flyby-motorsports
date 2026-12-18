extends Node
## Flyby Motorsports - visual QA capture harness (Tur 3 / gorsel).
##
## Self-driving real-window test: loads the real main scene, exercises the
## RenderDirector presets (day / sunset / night / rain / quality), the vehicle
## VFX from real telemetry, and records screenshots + numeric performance
## measurements. Nothing here is autoloaded by the game.
##
## Run (real window, never via pwsh/bash):
##   godot --path . res://tests/gorsel_capture.tscn
##   godot --path . res://tests/gorsel_capture.tscn -- --quick     (presets only)
##   godot --path . res://tests/gorsel_capture.tscn -- --vfx       (VFX only)
## Outputs: docs/screenshots/gorsel_*.png and docs/gorsel_metrics.json

const OUT_DIR := "res://docs/screenshots/"
const METRICS_PATH := "res://docs/gorsel_metrics.json"
const BENCH_SECONDS := 1.4

var main: Node
var settings: Node
var metrics := {"shots": [], "env": {}, "presets": {}, "vfx": {}, "bench": {}, "started": ""}
var _quick := false
var _vfx_only := false
var _bench_only := false
var _frames_seen := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	_quick = "--quick" in args
	_vfx_only = "--vfx" in args
	_bench_only = "--bench" in args
	settings = get_node("/root/Settings")
	metrics["started"] = Time.get_datetime_string_from_system(true)
	metrics["engine"] = Engine.get_version_info().get("string", "")
	metrics["renderer"] = "gl_compatibility"
	metrics["adapter"] = RenderingServer.get_video_adapter_name()
	settings.time_of_day = "day"
	settings.weather = "dry"
	settings.quality = 1
	await get_tree().process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	await _run()
	_write_report()
	print("GORSEL_CAPTURE_DONE")
	get_tree().quit(0)


func _run() -> void:
	if "--rain" in OS.get_cmdline_user_args():
		await _enter_race()
		await _debug_rain()
		return
	if _bench_only:
		await _enter_race()
		await _run_benchmarks()
		return
	if _vfx_only:
		await _enter_race()
		await _run_vfx()
		return
	# ------------------------------------------------------------------ menu
	_set_env("day", "dry", 1)
	await _wait(0.9)
	await _capture("gorsel_menu_day.png")
	metrics["presets"]["menu_day"] = _safe_states()
	metrics["bench"]["menu_day_q1"] = await _bench(1.0)
	_set_env("night", "dry", 1)
	await _wait(0.7)
	await _capture("gorsel_menu_night.png")
	metrics["presets"]["menu_night"] = _safe_states()
	_set_env("day", "dry", 1)
	await _wait(0.35)
	# ------------------------------------------------------------------ race preset matrix
	await _enter_race()
	var matrix: Array = [
		["day", "dry", 1, "gorsel_race_day.png"],
		["sunset", "dry", 1, "gorsel_race_sunset.png"],
		["night", "dry", 1, "gorsel_race_night.png"],
		["day", "rain", 2, "gorsel_race_rain_day.png"],
		["night", "rain", 2, "gorsel_race_rain_night.png"],
		["sunset", "rain", 2, "gorsel_race_rain_sunset.png"],
		["day", "dry", 0, "gorsel_race_day_q0.png"],
		["day", "dry", 2, "gorsel_race_day_q2.png"],
	]
	for item in matrix:
		var tod: String = item[0]
		var weather: String = item[1]
		var q: int = item[2]
		var fname: String = item[3]
		_set_env(tod, weather, q)
		await _wait(0.65)
		await _capture(fname)
		metrics["presets"]["%s_%s_q%d" % [tod, weather, q]] = _safe_states()
	if _quick:
		return
	# ------------------------------------------------------------------ T1 corner & night variants
	_set_env("sunset", "dry", 1)
	await _teleport_t1()
	await _wait(0.6)
	await _capture("gorsel_t1_sunset.png")
	_set_env("night", "dry", 1)
	await _wait(0.6)
	await _capture("gorsel_t1_night.png")
	_set_env("day", "dry", 1)
	await _teleport_spawn()
	await _wait(0.5)
	await _capture("gorsel_race_day_after.png")
	# ------------------------------------------------------------------ VFX from real telemetry
	await _run_vfx()
	# ------------------------------------------------------------------ performance matrix
	await _teleport_spawn()
	_set_env("day", "dry", 1)
	await _wait(0.5)
	await _run_benchmarks()


## Diagnostic used while tuning the rain exposure: drives at speed in day rain
## and captures the same frame with individual FX layers disabled.
func _debug_rain() -> void:
	_set_env("day", "rain", 2)
	await _teleport_spawn()
	_release_inputs()
	await _wait(0.4)
	await _capture("_dbg_rain_a_normal.png")
	var fx = main.get_node("VehicleFX")
	var rd = main.get_node("RenderDirector")
	var post = main.get_node("PostFX") as CanvasLayer
	post.visible = false
	await _capture("_dbg_rain_b_nopost.png")
	post.visible = true
	Input.action_press("throttle")
	var t := 0.0
	while float(main._car.speed_ms) < 24.0 and t < 4.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await _wait(0.12)
	await _capture("_dbg_rain_c_moving.png")
	post.visible = false
	await _capture("_dbg_rain_d_moving_nopost.png")
	post.visible = true
	fx._spray.visible = false
	await _capture("_dbg_rain_e_no_spray.png")
	fx._spray.visible = true
	rd._rain.visible = false
	rd._rain.emitting = false
	await _capture("_dbg_rain_f_no_rainparticles.png")
	rd._rain.visible = true
	rd._rain.emitting = true
	for g in fx._head_glows:
		g.visible = false
	for sp in fx._head_spots:
		sp.visible = false
	await _capture("_dbg_rain_g_no_headlights.png")
	_release_inputs()
	metrics["vfx"]["rain_debug"] = {"telemetry": _telemetry(), "fx": fx.get_fx_state(), "post": _safe_states()["post"], "rd": rd.get_visual_state()}


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _set_env(tod: String, weather: String, q: int) -> void:
	settings.time_of_day = tod
	settings.weather = weather
	settings.quality = q


func _enter_race() -> void:
	main._start_session()
	main._begin_race()
	main._chase.set_mode(0)
	main._chase.snap_to_target()
	await _wait(1.9)


func _teleport_spawn() -> void:
	main._car.place_at(main._track.get_spawn_transform())
	main._track_index = 0
	main._chase.snap_to_target()


func _teleport_t1() -> void:
	var idx: int = main._track.closest_index(Vector3(0.0, 0.0, -705.0), -1)
	main._car.place_at(main._track.transform_at_progress(idx, 0.58))
	main._track_index = idx
	main._chase.snap_to_target()


func _release_inputs() -> void:
	for action in ["throttle", "brake", "steer_left", "steer_right", "handbrake"]:
		Input.action_release(action)


func _capture(fname: String) -> void:
	# Showcase frames must not carry transient warning banners (invalid lap /
	# wrong way) left over from teleporting between test scenarios.
	if main:
		main.lap_invalid = false
		main.wrong_way = false
		main.message_timer = 0.0
		main.message_text = ""
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + fname)
	var err := img.save_png(path)
	metrics["shots"].append({"file": fname, "err": err, "w": img.get_width(), "h": img.get_height()})
	print("GORSEL_SHOT ", fname, " err=", err)


func _safe_states() -> Dictionary:
	var rd: Dictionary = main.get_node("RenderDirector").get_visual_state()
	var tr: Dictionary = main.get_node("Track").get_visual_state()
	var dr: Dictionary = main.get_node("TrackDressing").get_dressing_state()
	var fx: Dictionary = main.get_node("VehicleFX").get_fx_state()
	return {
		"rd": rd,
		"track": {
			"pbr_asphalt": tr["pbr_asphalt"], "pbr_grass": tr["pbr_grass"],
			"time_of_day": tr["time_of_day"], "weather": tr["weather"], "quality": tr["quality"],
			"apply_count": tr["apply_count"], "road_roughness": tr["road_roughness"],
			"road_normal_scale": tr["road_normal_scale"], "floodlights_lit": tr["floodlights_lit"],
			"lamp_emission": tr["lamp_emission"], "wet_orm_active": tr["wet_orm_active"],
			"road_metallic": tr["road_metallic"], "road_specular": tr["road_specular"],
		},
		"dressing": dr,
		"fx": fx,
		"post": {
			"layer": main.get_node("PostFX").layer,
			"visible": main.get_node("PostFX").visible,
			"speed_blur": main.get_node("PostFX").mat.get_shader_parameter("speed_blur") if main.get_node("PostFX").mat else null,
			"bloom": main.get_node("PostFX").mat.get_shader_parameter("bloom") if main.get_node("PostFX").mat else null,
			"rain_drops": main.get_node("PostFX").mat.get_shader_parameter("rain_drops") if main.get_node("PostFX").mat else null,
		},
	}


func _telemetry() -> Dictionary:
	var car = main._car
	var wheels: Array = []
	for w in car.wheels:
		wheels.append({
			"contact": w.contact, "surface": w.surface_name,
			"slip_ratio": snappedf(float(w.slip_ratio), 0.001), "skid": snappedf(float(w.skid), 0.001),
			"load": snappedf(float(w.load), 1.0),
		})
	return {
		"speed_kmh": snappedf(float(car.speed_kmh), 0.1),
		"gear": int(car.gear), "rpm": snappedf(float(car.rpm), 1.0),
		"throttle": snappedf(float(car.throttle_input), 0.01), "brake": snappedf(float(car.brake_input), 0.01),
		"lat_accel": snappedf(float(car.lat_accel), 0.01),
		"wheels": wheels,
	}


func _bench(seconds: float = BENCH_SECONDS) -> Dictionary:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _wait(0.08)
	for i in 8:
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var last := t0
	var worst := 0.0
	var frames := 0
	while Time.get_ticks_usec() - t0 < int(seconds * 1000000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - last) / 1000.0
		worst = maxf(worst, dt)
		last = now
		frames += 1
	var dur := float(Time.get_ticks_usec() - t0) / 1000000.0
	var res := {
		"fps": snappedf(float(frames) / maxf(dur, 0.001), 0.1),
		"avg_frame_ms": snappedf(dur * 1000.0 / float(maxi(frames, 1)), 0.01),
		"worst_frame_ms": snappedf(worst, 0.01),
		"frames": frames,
		"window_s": snappedf(dur, 0.01),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"render_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"mem_static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"cpu_process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"vsync": "off (throughput test)",
		"vsync_mode_after": DisplayServer.window_get_vsync_mode(),
	}
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	print("GORSEL_BENCH ", res)
	return res


func _run_benchmarks() -> void:
	print("GORSEL_BENCH_START")
	_set_env("day", "dry", 1)
	await _wait(0.5)
	metrics["bench"]["day_q1_full"] = await _bench()
	# --- isolate the post-process cost --------------------------------------
	var post := main.get_node("PostFX") as CanvasLayer
	post.visible = false
	await get_tree().process_frame
	metrics["bench"]["day_q1_post_off"] = await _bench()
	metrics["bench"]["day_q0_post_off"] = await _bench()
	post.visible = true
	# --- isolate dressing cost ------------------------------------------------
	var dressing := main.get_node("TrackDressing") as Node3D
	dressing.visible = false
	await get_tree().process_frame
	metrics["bench"]["day_q1_dressing_off"] = await _bench()
	post.visible = false
	await get_tree().process_frame
	metrics["bench"]["day_q1_post_dressing_off"] = await _bench()
	post.visible = true
	dressing.visible = true
	# --- quality / preset matrix ---------------------------------------------
	for cfg in [["day", "dry", 0], ["day", "dry", 2], ["sunset", "dry", 1], ["night", "dry", 1], ["day", "rain", 1], ["day", "rain", 2], ["night", "rain", 2]]:
		_set_env(cfg[0], cfg[1], cfg[2])
		await _wait(0.45)
		metrics["bench"]["%s_%s_q%d" % [cfg[0], cfg[1], cfg[2]]] = await _bench()
	# --- GPU headroom stress: heaviest preset at 2x 3D resolution (4x pixels) --
	_set_env("night", "rain", 2)
	await _wait(0.45)
	var vp := get_viewport()
	vp.scaling_3d_scale = 2.0
	await _wait(0.25)
	metrics["bench"]["stress_night_rain_q2_3dscale2"] = await _bench()
	vp.scaling_3d_scale = 1.0
	if settings.has_method("apply_quality"):
		settings.apply_quality()
	_set_env("day", "dry", 1)
	await _wait(0.3)


func _run_vfx() -> void:
	print("GORSEL_VFX_START")
	# --- 1. acceleration run: high speed streaks + radial speed blur ---------
	_set_env("day", "dry", 1)
	await _teleport_spawn()
	_release_inputs()
	await _wait(0.25)
	Input.action_press("throttle")
	var t := 0.0
	while float(main._car.speed_ms) < 46.0 and t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await _capture("gorsel_fx_speed.png")
	metrics["vfx"]["speed"] = {"telemetry": _telemetry(), "fx": main.get_node("VehicleFX").get_fx_state(), "post": _safe_states()["post"]}
	# --- 2. hard braking + steering: tyre smoke from real slip telemetry -----
	Input.action_release("throttle")
	Input.action_press("brake")
	Input.action_press("steer_left")
	Input.action_press("handbrake")
	var t2 := 0.0
	var smoke_seen := false
	while t2 < 1.3:
		await get_tree().process_frame
		t2 += get_process_delta_time()
		var st: Dictionary = main.get_node("VehicleFX").get_fx_state()
		var flags: Array = st["smoke_emitting"]
		for f in flags:
			if bool(f):
				smoke_seen = true
		if smoke_seen and t2 > 0.42:
			break
	if smoke_seen:
		# Let the cloud build up for a beat so the captured frame shows real density.
		await _wait(0.32)
	await _capture("gorsel_fx_smoke.png")
	metrics["vfx"]["smoke"] = {"telemetry": _telemetry(), "fx": main.get_node("VehicleFX").get_fx_state(), "smoke_seen": smoke_seen}
	_release_inputs()
	await _wait(0.4)
	# --- 3. off-track dust: grass run-off east of the main straight ----------
	_set_env("day", "dry", 1)
	await _teleport_spawn()
	_release_inputs()
	await _wait(0.2)
	var tr = main._track
	var idx: int = tr.closest_index(Vector3(0.0, 0.0, -130.0), -1)
	var s: Vector3 = tr.centerline[idx]
	var fw: Vector3 = Vector3(tr.tangents[idx].x, 0.0, tr.tangents[idx].z).normalized()
	var rt: Vector3 = fw.cross(Vector3.UP).normalized()
	var p: Vector3 = s + rt * 8.6
	main._car.place_at(Transform3D(Basis(rt, Vector3.UP, -fw), Vector3(p.x, s.y + 0.66, p.z)))
	main._track_index = idx
	main._chase.snap_to_target()
	await _wait(0.25)
	Input.action_press("throttle")
	await _wait(1.55)
	await _capture("gorsel_fx_dust.png")
	metrics["vfx"]["dust"] = {"telemetry": _telemetry(), "fx": main.get_node("VehicleFX").get_fx_state()}
	_release_inputs()
	await _wait(0.3)
	# --- 4. rain: wet track, rain streaks, spray behind the car --------------
	_set_env("day", "rain", 2)
	await _teleport_spawn()
	_release_inputs()
	await _wait(0.35)
	Input.action_press("throttle")
	var t4 := 0.0
	while float(main._car.speed_ms) < 24.0 and t4 < 4.0:
		await get_tree().process_frame
		t4 += get_process_delta_time()
	await _wait(0.15)
	await _capture("gorsel_fx_rain_spray.png")
	# --- diagnostic frames (removed from final folders) ---------------------
	var _fx_r = main.get_node("VehicleFX")
	var _rd_r = main.get_node("RenderDirector")
	var _post_r = main.get_node("PostFX") as CanvasLayer
	_post_r.visible = false
	await _capture("_dbg_vfx_rain_nopost.png")
	_post_r.visible = true
	var _fxch: Array = []
	for _c in _fx_r.get_children():
		if _c is CPUParticles3D:
			_fxch.append({"name": String(_c.name), "emitting": _c.emitting, "visible": _c.visible, "amount": _c.amount, "one_shot": _c.one_shot, "life": _c.lifetime, "pos": [snappedf(_c.global_position.x, 0.1), snappedf(_c.global_position.y, 0.1), snappedf(_c.global_position.z, 0.1)]})
	metrics["vfx"]["rain_debug_fx_children"] = _fxch
	_fx_r.visible = false
	await _capture("_dbg_vfx_rain_nofx.png")
	_fx_r.visible = true
	_rd_r._rain.visible = false
	_rd_r._rain.emitting = false
	await _capture("_dbg_vfx_rain_norain.png")
	_rd_r._rain.visible = true
	_rd_r._rain.emitting = true
	_fx_r._spray.visible = false
	await _capture("_dbg_vfx_rain_nospray.png")
	_fx_r._spray.visible = true
	for g in _fx_r._head_glows:
		g.visible = false
	for sp in _fx_r._head_spots:
		sp.visible = false
	await _capture("_dbg_vfx_rain_nohead.png")
	# --- end diagnostic frames ----------------------------------------------
	metrics["vfx"]["rain_spray"] = {"telemetry": _telemetry(), "fx": main.get_node("VehicleFX").get_fx_state(), "rd": main.get_node("RenderDirector").get_visual_state(), "track": _safe_states()["track"]}
	_release_inputs()
	await _wait(0.3)
	# --- 5. night: brake discs glow + headlight beams + exhaust flame --------
	_set_env("night", "dry", 1)
	await _teleport_spawn()
	_release_inputs()
	await _wait(0.35)
	Input.action_press("throttle")
	var t5 := 0.0
	while float(main._car.speed_ms) < 38.0 and t5 < 6.0:
		await get_tree().process_frame
		t5 += get_process_delta_time()
	await _capture("gorsel_fx_night_headlights.png")
	Input.action_release("throttle")
	Input.action_press("brake")
	await _wait(0.75)
	var fxnode = main.get_node("VehicleFX")
	fxnode._trigger_backfire()
	await get_tree().process_frame
	await get_tree().process_frame
	await _capture("gorsel_fx_night_brake.png")
	var _postn = main.get_node("PostFX") as CanvasLayer
	_postn.visible = false
	await _capture("_dbg_vfx_night_nopost.png")
	_postn.visible = true
	for _fp in fxnode._flames:
		_fp.visible = false
	await _capture("_dbg_vfx_night_noflames.png")
	fxnode._night = false
	await get_tree().process_frame
	await _capture("_dbg_vfx_night_nodiscs.png")
	for _tg in fxnode._tail_glows:
		_tg.visible = false
	for _sp in fxnode._head_spots:
		_sp.visible = false
	for _hg in fxnode._head_glows:
		_hg.visible = false
	await _capture("_dbg_vfx_night_nolights.png")
	fxnode._night = true
	for _fp2 in fxnode._flames:
		_fp2.visible = true
	metrics["vfx"]["night_brake"] = {"telemetry": _telemetry(), "fx": fxnode.get_fx_state(), "rd": main.get_node("RenderDirector").get_visual_state()}
	_release_inputs()
	await _wait(0.3)
	# --- 6. stationary exhaust backfire snapshot -----------------------------
	await _teleport_spawn()
	_release_inputs()
	await _wait(0.4)
	fxnode._trigger_backfire()
	await get_tree().process_frame
	await get_tree().process_frame
	await _capture("gorsel_fx_exhaust_night.png")
	metrics["vfx"]["exhaust"] = {"fx": fxnode.get_fx_state()}
	_set_env("day", "dry", 1)
	await _wait(0.25)


func _write_report() -> void:
	metrics["finished"] = Time.get_datetime_string_from_system(true)
	metrics["fps_default"] = Engine.get_frames_per_second()
	var f := FileAccess.open(METRICS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(metrics, "  "))
		f.close()
		print("GORSEL_METRICS_WRITTEN ", ProjectSettings.globalize_path(METRICS_PATH))
	else:
		print("GORSEL_METRICS_WRITE_FAILED")
