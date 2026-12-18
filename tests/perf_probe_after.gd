extends Node
## Performance probe for Flyby Motorsports (QA-only, never modifies production code).
## Real-window run (preferred, GL Compatibility, 1600x900):
##   godot_run_project(project_path=<wt-qa>, scene="tests/perf_probe_after.tscn", port=9106)
## Headless smoke run:
##   godot_run_headless(project_path=<wt>, scene="tests/perf_probe.tscn", timeout_ms=90000)
##
## The probe is RESUMABLE: each invocation measures ONE missing condition of the
## 3 qualities x 3 moments matrix (menu, race straight, Parabolica corner) and
## appends it to res://docs/qa/perf_baseline.json. Re-run the scene until it
## prints "PERF ALL DONE". This makes real-window measurements robust when the
## shared godot-bridge preempts a windowed instance unexpectedly.
## Headless FPS/GPU monitors are dummy values (renderer=0 draw calls); only
## DisplayServer != headless results are authoritative for FPS.
##
## Definitions:
##   fps.avg        = frames / elapsed wall seconds
##   fps.min        = minimum instantaneous 1/dt
##   fps.p95 / p05  = 95th / 5th percentile of per-frame instantaneous 1/dt
##   frame_time_ms  = wall-clock delta between process frames (ms)
##   monitor_fps    = Performance.TIME_FPS monitor per frame
##   draw_calls     = Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME
##   objects        = Performance.RENDER_TOTAL_OBJECTS_IN_FRAME
##   primitives     = Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME
##   memory_static  = Performance.MEMORY_STATIC (bytes)
##   physics_ms     = Performance.TIME_PHYSICS_PROCESS * 1000
## Sampling: 0.6 s warm-up, then 3.0 s (minimum 90 frames).

const OUT_JSON := "res://docs/qa/perf_after.json"
const OUT_TXT := "res://docs/qa/perf_after_raw.txt"
const LIVE_TXT := "res://docs/qa/_perf_after_live.txt"
const SESSION := "after-af98f3f-20261218"
const WARMUP_S := 0.6
const SAMPLE_S := 3.0
const MIN_SAMPLES := 90
const STRAIGHT_IDX := 70
const CORNER_IDX := 2435
const ORDER := [
	[0, "menu"], [0, "race_straight"], [0, "race_corner_parabolica"],
	[1, "menu"], [1, "race_straight"], [1, "race_corner_parabolica"],
	[2, "menu"], [2, "race_straight"], [2, "race_corner_parabolica"],
]
var _live_lines: Array[String] = []


func _emit(line: String) -> void:
	print(line)
	_live_lines.append(line)
	var f := FileAccess.open(LIVE_TXT, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(LIVE_TXT, FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line(line)
		f.close()


func _wait(seconds: float) -> void:
	var t0 := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - t0) / 1000000.0 < seconds:
		await get_tree().process_frame


func _pct(sorted_vals: Array, p: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx := clampi(int(ceil(p * float(sorted_vals.size()))) - 1, 0, sorted_vals.size() - 1)
	return float(sorted_vals[idx])


func _sorted(vals: Array) -> Array:
	var c := vals.duplicate()
	c.sort()
	return c


func _mean(vals: Array) -> float:
	if vals.is_empty():
		return 0.0
	var s := 0.0
	for v in vals:
		s += float(v)
	return s / float(vals.size())


func _stats(vals: Array) -> Dictionary:
	var s := _sorted(vals)
	if s.is_empty():
		return {"n": 0, "min": 0.0, "avg": 0.0, "p95": 0.0, "max": 0.0}
	return {"n": s.size(), "min": float(s[0]), "avg": _mean(s), "p95": _pct(s, 0.95), "max": float(s[s.size() - 1])}


func _load_out() -> Dictionary:
	if FileAccess.file_exists(OUT_JSON):
		var f := FileAccess.open(OUT_JSON, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and String(parsed.get("session", "")) == SESSION and not bool(parsed.get("headless", false)):
				return parsed
	return {}


func _save_out(out: Dictionary) -> void:
	var f := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()


func _done_keys(out: Dictionary) -> Dictionary:
	var done := {}
	for c in out.get("conditions", []):
		done["%d:%s" % [int(c["quality"]), String(c["moment"])]] = true
	return done


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/qa"))
	# Truncate live log at start of this invocation only if no partial session needs it.
	# (We keep appending across invocations so the log accumulates the whole baseline.)
	_emit("=== PERF invocation %s headless=%s display=%s ===" % [Time.get_datetime_string_from_system(true), str(DisplayServer.get_name() == "headless"), DisplayServer.get_name()])
	var settings := get_node_or_null("/root/Settings")
	var orig_quality: int = int(settings.quality) if settings else 1
	var orig_car := ""
	if settings and "selected_car_id" in settings:
		orig_car = String(settings.selected_car_id)
		settings.selected_car_id = "flyby_gtp"
	var out := _load_out()
	if out.is_empty():
		var win0 := DisplayServer.window_get_size()
		var vp0 := get_viewport().get_visible_rect().size
		out = {
			"schema": "flyby-perf-v1",
			"session": SESSION,
			"timestamp_utc": Time.get_datetime_string_from_system(true),
			"timestamp_local": Time.get_datetime_string_from_system(false, true),
			"engine": String(Engine.get_version_info()["string"]),
			"os": OS.get_name(),
			"cpu": OS.get_processor_name(),
			"cores": OS.get_processor_count(),
			"gpu": RenderingServer.get_video_adapter_name(),
			"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
			"rendering_method": RenderingServer.get_current_rendering_method(),
			"rendering_driver": RenderingServer.get_current_rendering_driver_name(),
			"display_server": DisplayServer.get_name(),
			"headless": DisplayServer.get_name() == "headless",
			"window_size": [win0.x, win0.y],
			"viewport_size": [vp0.x, vp0.y],
			"git_head": "af98f3f",
			"probe": "tests/perf_probe_after.gd",
			"selected_car": "flyby_gtp",
			"track_only_build_ms": [],
			"builds": [],
			"conditions": [],
		}
	var done := _done_keys(out)
	var next_q := -1
	var next_moment := ""
	for item in ORDER:
		var key := "%d:%s" % [int(item[0]), String(item[1])]
		if not done.has(key):
			next_q = int(item[0])
			next_moment = String(item[1])
			break
	if next_q < 0:
		out["complete"] = true
		_save_out(out)
		_emit("PERF ALL DONE conditions=%d" % int(out.get("conditions", []).size()))
		get_tree().quit(0)
		return
	out["complete"] = false
	_emit("PERF meta engine=%s gpu=%s vendor=%s method=%s driver=%s display=%s window=%s viewport=%s vsync_setting=%s" % [
		String(out["engine"]), String(out["gpu"]), String(out["gpu_vendor"]), String(out["rendering_method"]), String(out["rendering_driver"]), String(out["display_server"]), str(out["window_size"]), str(out["viewport_size"]), str(ProjectSettings.get_setting("display/window/vsync/vsync_mode", 1))])
	_emit("PERF next condition q=%d moment=%s (already %d/9)" % [next_q, next_moment, done.size()])

	# Track-only build timing on the first invocation only.
	if (out.get("track_only_build_ms", []) as Array).is_empty():
		var tb0 := Time.get_ticks_usec()
		var tr := RaceTrack.new()
		tr.name = "PerfTrackOnly"
		add_child(tr)
		var track_build_ms := float(Time.get_ticks_usec() - tb0) / 1000.0
		await get_tree().process_frame
		_emit("PERF track_only build_ms=%.1f samples=%d length=%.1f" % [track_build_ms, tr.centerline.size(), tr.track_length])
		(out["track_only_build_ms"] as Array).append(track_build_ms)
		tr.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame

	if settings:
		settings.quality = next_q
	var t0 := Time.get_ticks_usec()
	var loaded: PackedScene = load("res://scenes/main.tscn")
	var load_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var t1 := Time.get_ticks_usec()
	var m: Node = loaded.instantiate()
	add_child(m)
	var build_ms := float(Time.get_ticks_usec() - t1) / 1000.0
	var t2 := Time.get_ticks_usec()
	await get_tree().process_frame
	var first_frame_ms := float(Time.get_ticks_usec() - t2) / 1000.0
	var builds: Array = out["builds"]
	var have_build := false
	for b in builds:
		if int(b["quality"]) == next_q:
			have_build = true
	if not have_build:
		builds.append({"quality": next_q, "scene_load_ms": load_ms, "instantiate_add_child_ms": build_ms, "first_frame_ms": first_frame_ms})
	_emit("PERF build q=%d scene_load_ms=%.1f instantiate_add_child_ms=%.1f first_frame_ms=%.1f phase=%d" % [next_q, load_ms, build_ms, first_frame_ms, int(m._phase)])

	var rec: Dictionary
	if next_moment == "menu":
		await _wait(1.5)
		rec = await _measure("menu", next_q, m)
	else:
		m._start_session()
		m._begin_race()
		await get_tree().physics_frame
		if next_moment == "race_straight":
			m._car.place_at(m._track.transform_at_progress(STRAIGHT_IDX, 0.58))
			m._track_index = STRAIGHT_IDX
			m._chase.snap_to_target()
			Input.action_press("throttle", 0.8)
			await _wait(0.8)
		else:
			m._car.place_at(m._track.transform_at_progress(CORNER_IDX, 0.58))
			m._track_index = CORNER_IDX
			m._chase.snap_to_target()
			await _wait(1.0)
		rec = await _measure(next_moment, next_q, m)
		Input.action_release("throttle")
		Input.action_release("brake")

	if settings:
		settings.quality = orig_quality
		settings.apply_quality()
		if "selected_car_id" in settings:
			settings.selected_car_id = orig_car
	(out["conditions"] as Array).append(rec)
	out["timestamp_utc"] = Time.get_datetime_string_from_system(true)
	out["timestamp_local"] = Time.get_datetime_string_from_system(false, true)
	out["complete"] = (out["conditions"] as Array).size() >= ORDER.size()
	_save_out(out)
	_emit("PERF_RESULT q=%d moment=%s duration=%.2fs frames=%d fps_min=%.2f fps_avg=%.2f fps_p95=%.2f fps_p5=%.2f p95_frametime_ms=%.3f monitor_fps_avg=%.2f draws_avg=%.1f draws_max=%d objects_avg=%.1f primitives_avg=%.0f mem_static_avg_mb=%.2f obj_count=%.0f node_count=%.1f phys_ms_avg=%.3f phys_ms_p95=%.3f proc_ms_avg=%.3f vsync_mode=%d window=%s viewport=%s speed_kmh=%.1f" % [
		int(rec["quality"]), String(rec["moment"]), float(rec["duration_s"]), int(rec["frames"]),
		float(rec["fps"]["min"]), float(rec["fps"]["avg"]), float(rec["fps"]["p95"]), float(rec["fps"]["p05"]), float(rec["frame_time_ms"]["p95"]),
		float(rec["monitor_fps"]["avg"]), float(rec["draw_calls"]["avg"]), int(rec["draw_calls"]["max"]), float(rec["objects"]["avg"]), float(rec["primitives"]["avg"]),
		float(rec["memory_static_bytes"]["avg"]) / 1048576.0, float(rec["object_count"]["avg"]), float(rec["node_count"]["avg"]),
		float(rec["physics_process_ms"]["avg"]), float(rec["physics_process_ms"]["p95"]), float(rec["process_ms"]["avg"]),
		int(rec["vsync_mode"]), str(rec["window_size"]), str(rec["viewport_size"]), float(rec["state"]["speed_kmh"])])
	_emit("PERF saved (%d/9) complete=%s" % [(out["conditions"] as Array).size(), str(out["complete"])])
	# Persist accumulated raw log.
	var f := FileAccess.open(OUT_TXT, FileAccess.WRITE)
	if f:
		for l in _live_lines:
			f.store_line(l)
		f.close()
	get_tree().quit(0)


func _measure(moment: String, quality: int, m: Node) -> Dictionary:
	await _wait(WARMUP_S)
	var start_usec := Time.get_ticks_usec()
	var prev_usec := start_usec
	var elapsed := 0.0
	var dts: Array = []
	var mfps: Array = []
	var draws: Array = []
	var objs: Array = []
	var prims: Array = []
	var mems: Array = []
	var oc: Array = []
	var nc: Array = []
	var phys: Array = []
	var proc: Array = []
	while elapsed < SAMPLE_S or dts.size() < MIN_SAMPLES:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - prev_usec) / 1000000.0
		prev_usec = now
		if dt <= 0.0:
			dt = 0.000001
		dts.append(dt)
		mfps.append(float(Performance.get_monitor(Performance.TIME_FPS)))
		draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		objs.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
		prims.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		mems.append(float(Performance.get_monitor(Performance.MEMORY_STATIC)))
		oc.append(float(Performance.get_monitor(Performance.OBJECT_COUNT)))
		nc.append(float(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		phys.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
		proc.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
		elapsed = float(now - start_usec) / 1000000.0
		if dts.size() > 30000:
			break
	var fps: Array = []
	var ft_ms: Array = []
	for dt in dts:
		fps.append(1.0 / float(dt))
		ft_ms.append(float(dt) * 1000.0)
	var fps_s := _sorted(fps)
	var ft_s := _sorted(ft_ms)
	var win := DisplayServer.window_get_size()
	var vp := get_viewport().get_visible_rect().size
	var car: PrototypeCar = m._car
	return {
		"moment": moment,
		"quality": quality,
		"duration_s": elapsed,
		"frames": dts.size(),
		"fps": {"min": float(fps_s[0]), "avg": float(dts.size()) / maxf(elapsed, 0.000001), "mean_inst": _mean(fps_s), "p05": _pct(fps_s, 0.05), "p95": _pct(fps_s, 0.95), "max": float(fps_s[fps_s.size() - 1])},
		"frame_time_ms": {"min": float(ft_s[0]), "avg": _mean(ft_s), "p95": _pct(ft_s, 0.95), "max": float(ft_s[ft_s.size() - 1])},
		"monitor_fps": _stats(mfps),
		"draw_calls": _stats(draws),
		"objects": _stats(objs),
		"primitives": _stats(prims),
		"memory_static_bytes": _stats(mems),
		"object_count": _stats(oc),
		"node_count": _stats(nc),
		"physics_process_ms": _stats(phys),
		"process_ms": _stats(proc),
		"window_size": [win.x, win.y],
		"viewport_size": [vp.x, vp.y],
		"vsync_mode": DisplayServer.window_get_vsync_mode(),
		"state": {"speed_kmh": car.speed_kmh, "idx": int(m._track_index), "camera_mode": int(m.camera_mode), "in_pit": bool(m.in_pit_lane), "race_active": bool(m.race_active)},
	}

