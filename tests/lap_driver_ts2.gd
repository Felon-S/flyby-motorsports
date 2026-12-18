extends Node
## QA automated clean-lap driver for Flyby Motorsports (baseline Monza, real PrototypeCar).
## Run (120 Hz, authoritative, ~146 s wall): godot --path . res://tests/lap_driver.tscn
## or godot_run_project(project_path=wt, scene="tests/lap_driver.tscn", port=9106).
## Fast headless regression: temporarily set TIME_SCALE=2.0 (60 Hz physics, ~73 s) or
## 4.0 (30 Hz physics, ~37 s). Engine.time_scale scales the physics step delta, so
## TIME_SCALE=1.0 is the only true 120 Hz run. Tool wrapper caps a single
## godot_run_headless call at 130 s, hence the 146 s 120 Hz run uses a real window.
##
## The driver only uses the same input path a player uses:
##   Input.action_press("throttle"/"brake"/"steer_left"/"steer_right", strength)
## Steering: pure-pursuit toward a look-ahead point on the track centerline.
## Speed: curvature-based speed profile + backward braking pass, then a
## throttle/brake controller tracks that profile.
## It loads the real main.tscn, lets main.gd's race director time/validate the lap,
## and never edits production code. The existing user:// best-lap record is
## backed up before the run and restored afterwards.

# --- controller tuning -------------------------------------------------------
const TIME_SCALE := 2.0
const V_MAX := 82.0            # m/s (295 km/h) upper target
const V_MIN := 7.0             # m/s floor for very tight centerline points
const A_LAT_BASE := 13.5       # m/s^2 low-speed lateral budget
const A_LAT_DF := 0.0025       # speed-dependent lateral budget from downforce
const A_BRAKE := 9.5           # m/s^2 planned braking decel
const PURSUIT_MIN := 7.0       # m look-ahead
const PURSUIT_GAIN := 0.40     # s -> look-ahead grows with speed
const PURSUIT_MAX := 28.0
const STEER_GAIN := 1.0
const THROTTLE_FF := 0.22
const SPEED_KP := 0.55
const HOLD_BAND := 0.6
const THROTTLE_HOLD := 0.16
const BRAKE_KP := 0.34
const LAP_TIMEOUT := 175.0     # seconds of simulated time
const STUCK_TIME := 5.0

# --- runtime state -----------------------------------------------------------
var _m: Node
var _tr: RaceTrack
var _car: PrototypeCar
var _n := 0
var _curv := PackedFloat32Array()
var _vlim := PackedFloat32Array()
var _theta := PackedFloat32Array()
var _idx := 0
var _started := false
var _done := false
var _sim_time := 0.0
var _wall_start_ms := 0
var _physics_ticks := 0
var _phys_delta_sum := 0.0
var _last_progress_log := -10.0
var _samples: Array = []

# telemetry
var _max_speed_kmh := 0.0
var _speed_sum := 0.0
var _speed_count := 0
var _max_lat_g := 0.0
var _max_long_g := 0.0
var _max_lat_m := 0.0
var _lat_sum := 0.0
var _wheel_bad_ticks := 0
var _all_off_ticks := 0
var _partial_contact_ticks := 0
var _collision_ticks := 0
var _collision_bodies := {}
var _first_collision_info := ""
var _invalid_seen := false
var _invalid_reason := ""
var _invalid_at := -1.0
var _invalid_info := ""
var _stuck_time := 0.0
var _finished_reason := ""
var _lap_time := -1.0
var _final_idx := 0
var _min_contacts := 4
var _wheel_surface_counts := {}

# record isolation
var _rec_path := "user://flyby_records.cfg"
var _rec_existed := false
var _rec_bytes := PackedByteArray()
const DIAG_PATH := "user://qa_lap_driver_live.txt"
var _diag_ready := false


func _emit(line: String) -> void:
	print(line)
	if not _diag_ready:
		var f := FileAccess.open(DIAG_PATH, FileAccess.WRITE)
		if f:
			_diag_ready = true
			f.store_line(line)
			f.close()
		return
	var f2 := FileAccess.open(DIAG_PATH, FileAccess.READ_WRITE)
	if f2:
		f2.seek_end()
		f2.store_line(line)
		f2.close()


func _ready() -> void:
	Engine.time_scale = TIME_SCALE
	_emit("LAPDRIVER bootstrap time_scale=%.1f wall_ms=%d" % [TIME_SCALE, Time.get_ticks_msec()])
	_backup_records()
	var packed: PackedScene = load("res://scenes/main.tscn")
	_m = packed.instantiate()
	add_child(_m)
	await get_tree().process_frame
	_tr = _m._track as RaceTrack
	_car = _m._car as PrototypeCar
	_n = _tr.centerline.size()
	_build_profile()
	_m._start_session()
	# Let the suspension settle while controls are still locked.
	for _i in 40:
		await get_tree().physics_frame
	_m._begin_race()
	_idx = _tr.closest_index(_car.global_position, -1)
	_wall_start_ms = Time.get_ticks_msec()
	_started = true
	_emit("LAPDRIVER start: track=Monza length=%.1f m samples=%d time_scale=%.1f v_max=%.1f a_lat_base=%.1f a_lat_df=%.4f a_brake=%.1f" % [
		_tr.track_length, _n, TIME_SCALE, V_MAX, A_LAT_BASE, A_LAT_DF, A_BRAKE])


func _backup_records() -> void:
	_rec_existed = FileAccess.file_exists(_rec_path)
	if _rec_existed:
		_rec_bytes = FileAccess.get_file_as_bytes(_rec_path)


func _restore_records() -> void:
	if _rec_existed:
		var f := FileAccess.open(_rec_path, FileAccess.WRITE)
		if f:
			f.store_buffer(_rec_bytes)
			f.close()
	else:
		var abs_path := ProjectSettings.globalize_path(_rec_path)
		if FileAccess.file_exists(_rec_path):
			DirAccess.remove_absolute(abs_path)


func _build_profile() -> void:
	_theta.resize(_n)
	for i in _n:
		var t: Vector3 = _tr.tangents[i]
		_theta[i] = atan2(t.x, -t.z)
	var kraw := PackedFloat32Array()
	kraw.resize(_n)
	for i in _n:
		var ip: int = (i + 1) % _n
		var im: int = (i - 1 + _n) % _n
		var dth: float = wrapf(_theta[ip] - _theta[im], -PI, PI)
		var ds: float = _tr.centerline[im].distance_to(_tr.centerline[ip])
		kraw[i] = dth / maxf(ds, 0.001)
	_curv = kraw
	for _pass in 2:
		var nxt := PackedFloat32Array()
		nxt.resize(_n)
		for i in _n:
			var acc := 0.0
			for o in range(-2, 3):
				acc += _curv[(i + o + _n) % _n]
			nxt[i] = acc / 5.0
		_curv = nxt
	_vlim.resize(_n)
	for i in _n:
		var kc: float = absf(_curv[i])
		var v := V_MAX
		if kc > A_LAT_DF + 0.00005:
			v = sqrt(A_LAT_BASE / (kc - A_LAT_DF))
		_vlim[i] = clampf(v, V_MIN, V_MAX)
	# Backward braking pass around the closed loop (3 laps of propagation).
	for _pass in 3:
		for ii in range(_n - 1, -1, -1):
			var j: int = (ii + 1) % _n
			var ds: float = _tr.centerline[ii].distance_to(_tr.centerline[j])
			var allowed: float = sqrt(_vlim[j] * _vlim[j] + 2.0 * A_BRAKE * maxf(ds, 0.001))
			if allowed < _vlim[ii]:
				_vlim[ii] = allowed
	# Profile statistics: local minima below 36 m/s.
	var minima: Array = []
	for i in _n:
		var v: float = _vlim[i]
		if v < 36.0 and v <= _vlim[(i - 1 + _n) % _n] and v <= _vlim[(i + 1) % _n]:
			minima.append({"i": i, "v_kmh": snappedf(v * 3.6, 0.1), "pos": _tr.centerline[i].snapped(Vector3.ONE * 0.1)})
	minima.sort_custom(func(a, b): return float(a["v_kmh"]) < float(b["v_kmh"]))
	_emit("LAPDRIVER profile: slow_points_below_36ms=%d slowest=%s" % [minima.size(), str(minima.slice(0, 10))])
	var vmin_all := 1e9
	var vmax_all := 0.0
	for v in _vlim:
		vmin_all = minf(vmin_all, v)
		vmax_all = maxf(vmax_all, v)
	_emit("LAPDRIVER profile: vlim range=%.1f..%.1f km/h" % [vmin_all * 3.6, vmax_all * 3.6])


func _point_ahead(idx: int, distance: float) -> Vector3:
	var remaining := distance
	var i := idx
	for _step in 80:
		var j: int = (i + 1) % _n
		var a: Vector3 = _tr.centerline[i]
		var b: Vector3 = _tr.centerline[j]
		var seg: float = a.distance_to(b)
		if seg >= remaining:
			return a.lerp(b, remaining / maxf(seg, 0.0001))
		remaining -= seg
		i = j
	return _tr.centerline[i]


func _lateral_offset(pos: Vector3, idx: int) -> float:
	var c: Vector3 = _tr.centerline[idx]
	var r: Vector3 = _tr.right_vectors[idx]
	return Vector2(pos.x - c.x, pos.z - c.z).dot(Vector2(r.x, r.z))


func _physics_process(delta: float) -> void:
	if not _started or _done:
		return
	var m := _m
	var car := _car
	_physics_ticks += 1
	_phys_delta_sum += delta
	_sim_time += delta
	var pos := car.global_position
	_idx = _tr.closest_index(pos, _idx, 30)
	var speed: float = car.speed_ms
	var speed_kmh: float = car.speed_kmh

	# --- pure-pursuit steering ---
	var look := clampf(PURSUIT_MIN + PURSUIT_GAIN * speed, PURSUIT_MIN, PURSUIT_MAX)
	var target := _point_ahead(_idx, look)
	var fwd3 := -car.global_basis.z
	var fwd := Vector3(fwd3.x, 0.0, fwd3.z)
	if fwd.length_squared() < 0.000001:
		fwd = Vector3(0.0, 0.0, -1.0)
	fwd = fwd.normalized()
	var left := Vector3(fwd.z, 0.0, -fwd.x)
	var to := target - pos
	to.y = 0.0
	var dist_t := maxf(to.length(), 1.0)
	var x_long := to.dot(fwd)
	var y_left := to.dot(left)
	var alpha := atan2(y_left, x_long)
	var kappa := 0.0
	if dist_t > 2.0:
		kappa = 2.0 * sin(alpha) / dist_t
	var delta_steer := atan(_car.wheelbase * kappa)
	var limit := deg_to_rad(lerpf(28.0, 5.2, pow(clampf(speed, 0.0, 75.0) / 75.0, 0.60)))
	var steer_cmd := clampf((delta_steer / limit) * STEER_GAIN, -1.0, 1.0)

	# --- speed control ---
	var v_ref: float = _vlim[_idx]
	var err := v_ref - speed
	var throttle := 0.0
	var brake := 0.0
	if err > 0.0:
		throttle = clampf(THROTTLE_FF + err * SPEED_KP, 0.0, 1.0)
	elif err > -HOLD_BAND:
		throttle = THROTTLE_HOLD
	else:
		throttle = 0.0
		brake = clampf((-err - HOLD_BAND) * BRAKE_KP + 0.08, 0.0, 1.0)

	Input.action_press("steer_left", maxf(steer_cmd, 0.0))
	Input.action_press("steer_right", maxf(-steer_cmd, 0.0))
	Input.action_press("throttle", throttle)
	Input.action_press("brake", brake)

	# --- telemetry ---
	var lat_off := _lateral_offset(pos, _idx)
	_lat_sum += lat_off
	_max_lat_m = maxf(_max_lat_m, absf(lat_off))
	_max_speed_kmh = maxf(_max_speed_kmh, speed_kmh)
	_speed_sum += speed_kmh
	_speed_count += 1
	_max_lat_g = maxf(_max_lat_g, absf(car.lat_accel) / 9.81)
	_max_long_g = maxf(_max_long_g, absf(car.long_accel) / 9.81)
	var contacts := 0
	var wheel_bad := false
	var on_track := false
	for w in car.wheels:
		if w.contact:
			contacts += 1
			var sname: String = w.surface_name
			_wheel_surface_counts[sname] = int(_wheel_surface_counts.get(sname, 0)) + 1
			if sname == "asphalt" or sname == "kerb":
				on_track = true
			else:
				wheel_bad = true
	_min_contacts = mini(_min_contacts, contacts)
	if wheel_bad:
		_wheel_bad_ticks += 1
	if not on_track:
		_all_off_ticks += 1
	if contacts < 4:
		_partial_contact_ticks += 1
	var cb := car.get_colliding_bodies()
	if not cb.is_empty():
		_collision_ticks += 1
		for b in cb:
			var bn := String(b.name) if b is Node else str(b)
			_collision_bodies[bn] = int(_collision_bodies.get(bn, 0)) + 1
		if _first_collision_info.is_empty():
			_first_collision_info = "t=%.2f idx=%d pos=%s speed=%.1f" % [m.current_lap_time, _idx, str(pos.snapped(Vector3.ONE * 0.1)), speed_kmh]

	if m.lap_invalid and not _invalid_seen:
		_invalid_seen = true
		_invalid_reason = String(m.message_text)
		_invalid_at = float(m.current_lap_time)
		_invalid_info = "idx=%d pos=%s speed=%.1f lat_off=%.2f" % [_idx, str(pos.snapped(Vector3.ONE * 0.1)), speed_kmh, lat_off]
	if speed_kmh < 2.0 and float(m.current_lap_time) > 8.0:
		_stuck_time += delta
	else:
		_stuck_time = 0.0

	var log_t := float(m.current_lap_time)
	if log_t - _last_progress_log >= 2.0:
		_last_progress_log = log_t
		_emit("LAPDRIVER t=%5.1f idx=%4d pos=(%7.1f,%5.1f,%7.1f) v=%5.1f km/h vref=%5.1f km/h steer=%+.2f thr=%.2f brk=%.2f gear=%d lat=%+.2f m contacts=%d wall=%.1f phys_dt=%.5f | car: thr=%.2f brk=%.2f tc=%s/%.2f rpm=%d slipR=%.3f,%.3f df=%.0f drag=%.0f" % [
			log_t, _idx, pos.x, pos.y, pos.z, speed_kmh, v_ref * 3.6, steer_cmd, throttle, brake, car.gear, lat_off, contacts, float(Time.get_ticks_msec() - _wall_start_ms) / 1000.0, delta,
			car.throttle_input, car.brake_input, str(car.tc_active), car._tc_state, int(car.rpm), car.wheels[2].slip_ratio, car.wheels[3].slip_ratio, car.downforce_front + car.downforce_rear, car.drag_force])
	# skewed samples for the report
	if _samples.is_empty() or log_t - float(_samples[_samples.size() - 1]["t"]) >= 6.0:
		_samples.append({"t": snappedf(log_t, 0.01), "v": snappedf(speed_kmh, 1.0), "idx": _idx, "gear": car.gear, "lat_m": snappedf(lat_off, 0.01), "rpm": int(car.rpm), "lat_g": snappedf(car.lat_accel / 9.81, 0.01), "thr": snappedf(throttle, 0.01), "brk": snappedf(brake, 0.01)})

	# --- finish conditions ---
	if m.current_lap > 1:
		_lap_time = float(m.last_lap_time)
		_finished_reason = "lap_completed"
		_finalize(true)
		return
	if _invalid_seen:
		_finished_reason = "invalid:" + _invalid_reason
		_finalize(false)
		return
	if _collision_ticks > 0:
		_finished_reason = "collision"
		_finalize(false)
		return
	if _stuck_time > STUCK_TIME:
		_finished_reason = "stuck"
		_finalize(false)
		return
	if float(m.current_lap_time) > LAP_TIMEOUT:
		_finished_reason = "timeout"
		_finalize(false)
		return


func _finalize(completed: bool) -> void:
	if _done:
		return
	_done = true
	_started = false
	for action in ["throttle", "brake", "steer_left", "steer_right", "handbrake"]:
		Input.action_release(action)
	var m := _m
	var car := _car
	_final_idx = _idx
	var wall_s := float(Time.get_ticks_msec() - _wall_start_ms) / 1000.0
	var avg_speed := _speed_sum / maxf(1.0, float(_speed_count))
	# PASS requires: main.gd completed a lap, no lap_invalid was observed during
	# the lap, no wall collision body contact, all wheels stayed on asphalt/kerb,
	# and all four wheels kept contact every physics tick.
	var ok := completed and not _invalid_seen and _collision_ticks == 0 and _wheel_bad_ticks == 0 and _all_off_ticks == 0 and _partial_contact_ticks == 0
	var valid_official: bool = completed and _lap_time >= float(m.MIN_LAP_TIME) and not _invalid_seen and float(m.last_lap_time) >= 0.0 and float(m.best_lap_time) > 0.0 and _lap_time <= float(m.best_lap_time) + 0.01
	if not ok:
		valid_official = false
	_emit("LAP_RESULT status=%s reason=%s lap_time=%.3f s official_valid=%s max_speed=%.1f km/h avg_speed=%.1f km/h max_lat_g=%.2f max_long_g=%.2f max_lateral_offset=%.2f m mean_lateral_offset=%.2f m" % [
		"PASS" if ok else "FAIL", _finished_reason, _lap_time, str(valid_official), _max_speed_kmh, avg_speed, _max_lat_g, _max_long_g, _max_lat_m, _lat_sum / maxf(1.0, float(_speed_count))])
	_emit("LAP_RESULT invalid_seen=%s invalid_reason=\"%s\" invalid_at=%.2f s invalid_info=[%s] lap_invalid_now=%s message=\"%s\"" % [
		str(_invalid_seen), _invalid_reason, _invalid_at, _invalid_info, str(m.lap_invalid), String(m.message_text)])
	_emit("LAP_RESULT collisions: wall_contact_ticks=%d bodies=%s first=[%s] wheel_off_surface_ticks=%d all_wheels_off_ticks=%d partial_contact_ticks=%d min_contacts=%d surface_counts=%s" % [
		_collision_ticks, str(_collision_bodies), _first_collision_info, _wheel_bad_ticks, _all_off_ticks, _partial_contact_ticks, _min_contacts, str(_wheel_surface_counts)])
	_emit("LAP_RESULT director: current_lap=%d last_lap_time=%.3f best_lap_time=%.3f current_lap_time=%.2f phase=%d race_active=%s in_pit_lane=%s pit_stops=%d" % [
		int(m.current_lap), float(m.last_lap_time), float(m.best_lap_time), float(m.current_lap_time), int(m._phase), str(m.race_active), str(m.in_pit_lane), int(m.pit_stops)])
	_emit("LAP_RESULT timing: physics_ticks=%d mean_physics_delta=%.6f sim_time=%.2f s wall_time=%.2f s time_scale=%.2f end_idx=%d end_pos=%s end_speed=%.1f km/h" % [
		_physics_ticks, _phys_delta_sum / maxf(1.0, float(_physics_ticks)), _sim_time, wall_s, TIME_SCALE, _final_idx, str(car.global_position.snapped(Vector3.ONE * 0.1)), car.speed_kmh])
	_emit("LAP_TELEMETRY samples=" + str(_samples))
	_restore_records()
	Engine.time_scale = 1.0
	var code := 0 if ok else 1
	get_tree().quit(code)

