extends Node3D
## Kinematic AI rival for Flyby Motorsports race mode.
##
## Pure spline follower: the shared corner/braking speed profile is computed by
## RaceSession, this node handles lap timing, lane choice, simple overtaking
## avoidance, mistakes, the visual model (CarVisual based, team-tinted) and
## wheel/steer animation. It does not use the rigid-body physics, so it can
## never destabilise the player's simulation and costs almost no CPU.

const CarVisualScript := preload("res://scripts/vehicle/car_visual.gd")

var id := ""
var driver_name := ""
var team_name := ""
var car_number := 0
var color := Color.WHITE
var paint := Color(0.8, 0.8, 0.8)
var pace := 0.95
var mistake_rate := 0.04
var aggression := 0.5
var reaction_delay := 0.25
var speed_skill := 1.0

# State.
var total_distance := 0.0
var speed := 0.0
var target_speed := 0.0
var lane := 0.0
var lane_base := 0.0
var lane_wave_amp := 0.35
var lane_wave_phase := 0.0
var lane_change_speed := 2.4
var brake_decel := 21.0
var top_speed := 69.0
var laps_completed := 0
var total_laps := 4
var finished := false
var finish_time := -1.0
var best_lap_time := -1.0
var last_lap_time := -1.0
var lap_start_elapsed := 0.0
var race_length := 0.0
var race_position := 1
var wheel_spin := 0.0
var steer_angle := 0.0
var lane_target := 0.0
var mistake_timer := 0.0
var mistake_severity := 0.0
var mistake_cooldown := 0.0

var _track: RaceTrack
var _visual: Node3D
var _wheel_rigs: Array[Node3D] = []
var _completed_laps_seen := 0


func configure(p_track: RaceTrack, p_driver: Dictionary, p_race_length: float, p_total_laps: int, grid_distance: float, p_lane: float) -> void:
	_track = p_track
	race_length = p_race_length
	total_laps = p_total_laps
	id = String(p_driver.get("id", "ai"))
	driver_name = String(p_driver.get("name", "PİLOT"))
	team_name = String(p_driver.get("team", "TAKIM"))
	car_number = int(p_driver.get("number", 0))
	color = p_driver.get("color", Color.WHITE)
	paint = p_driver.get("paint", color)
	pace = float(p_driver.get("pace", 0.95))
	mistake_rate = float(p_driver.get("mistake_rate", 0.04))
	aggression = float(p_driver.get("aggression", 0.5))
	reaction_delay = float(p_driver.get("reaction", 0.25))
	lane_base = p_lane
	lane = p_lane
	lane_target = p_lane
	lane_wave_amp = float(p_driver.get("lane_wave", 0.35))
	lane_wave_phase = float(p_driver.get("phase", 0.0))
	top_speed = float(p_driver.get("top_speed", 69.0))
	total_distance = grid_distance
	_update_transform(0.0)
	_build_visual()


func set_visual_visible(on: bool) -> void:
	visible = on


func _build_visual() -> void:
	if _visual != null:
		return
	_visual = CarVisualScript.new()
	_visual.name = "Visual"
	add_child(_visual)
	_wheel_rigs = _visual.get_wheel_rigs()
	var body := _visual.get_node_or_null("BodyMesh") as MeshInstance3D
	if body == null or body.mesh == null:
		return
	for s in range(body.mesh.get_surface_count()):
		var mat: Material = body.get_active_material(s)
		if mat is BaseMaterial3D:
			var m: BaseMaterial3D = (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			var base := m.albedo_color
			# Keep the original textured livery (dark carbon/navy with accent
			# stripes) and apply a restrained paint tint: every channel stays at
			# or below 1.0, no emission glow, so rivals read as painted race cars
			# instead of neon toys.
			var mix := 0.88
			m.albedo_color = Color(
				clampf(base.r * lerpf(1.0, paint.r, mix), 0.0, 1.0),
				clampf(base.g * lerpf(1.0, paint.g, mix), 0.0, 1.0),
				clampf(base.b * lerpf(1.0, paint.b, mix), 0.0, 1.0),
				base.a)
			m.emission_enabled = false
			m.emission = Color(0.0, 0.0, 0.0, 1.0)
			body.set_surface_override_material(s, m)


func race_progress() -> float:
	var length := race_length
	if length <= 0.0:
		return total_distance
	if finished:
		# A finisher holds the finish-line progress so live gap estimates stay
		# stable while the car cruises and the rest of the field comes home.
		return float(total_laps) * length
	var lap_pos := fposmod(total_distance, length)
	if lap_pos > length - 120.0:
		lap_pos -= length
	return float(mini(laps_completed, total_laps)) * length + lap_pos


func current_lap_pos() -> float:
	var length := race_length
	if length <= 0.0:
		return 0.0
	var lap_pos := fposmod(total_distance, length)
	if lap_pos > length - 120.0:
		lap_pos -= length
	return lap_pos


## Advances one physics step. `elapsed` is seconds since the start lights went
## green; `all_cars` is a snapshot of every racer (including the player):
## [{id, progress, lane, speed}, ...].
func step(delta: float, elapsed: float, profile_v: PackedFloat32Array, all_cars: Array, rng: RandomNumberGenerator) -> void:
	var n := profile_v.size()
	if n == 0 or race_length <= 0.0:
		return
	var spacing := race_length / float(n)
	var my_progress := race_progress()
	var idx := posmod(int(floor(fposmod(total_distance, race_length) / spacing)), n)
	var lookahead := idx + int(clampf(speed * 0.30 / spacing, 1.0, 14.0)) + 1
	lookahead = posmod(lookahead, n)
	var corner_v := minf(profile_v[idx], profile_v[lookahead])

	# Occasional small driver errors (heavier when pressing on) create natural
	# pace variation and overtaking opportunities without ever stopping the car.
	var lap_mod := 1.0
	if mistake_timer > 0.0:
		mistake_timer -= delta
		lap_mod *= 1.0 - 0.13 * mistake_severity
	elif elapsed > 4.0 and mistake_cooldown <= 0.0 and rng.randf() < mistake_rate * delta:
		mistake_timer = rng.randf_range(0.65, 1.4)
		mistake_severity = rng.randf_range(0.5, 1.0)
		mistake_cooldown = rng.randf_range(8.0, 18.0)
		lap_mod *= 1.0 - 0.13 * mistake_severity
	if mistake_cooldown > 0.0:
		mistake_cooldown -= delta

	var target_v: float = corner_v * pace * lap_mod
	var lane_wave := lane_wave_amp * sin(total_distance * 0.0037 + lane_wave_phase)
	var want_lane := clampf(lane_base + lane_wave, -3.5, 3.5)

	# --- Traffic: avoid the car ahead, move over to pass, never steer into a
	# car alongside. Speeds are matched when boxed in until the lane opens.
	for o in all_cars:
		if String(o.get("id", "")) == id:
			continue
		var gap: float = float(o.get("progress", 0.0)) - my_progress
		if gap < -4.0 or gap > 24.0:
			continue
		var o_lane: float = float(o.get("lane", 0.0))
		var o_speed: float = float(o.get("speed", 0.0))
		var lateral := lane - o_lane
		if gap >= 0.0 and absf(lateral) < 2.6:
			var side := 1.0
			if absf(lateral) > 0.05:
				side = -signf(lateral)
			else:
				side = -1.0 if lane <= 0.0 else 1.0
			var want := o_lane + side * 2.65
			if absf(want) > 3.7:
				want = o_lane - side * 2.65
			if gap < 22.0:
				want_lane = clampf(want, -3.6, 3.6)
				var floor_v: float = maxf(o_speed - 0.5, corner_v * pace * 0.55)
				if gap < 5.0 and absf(lateral) < 2.15:
					target_v = minf(target_v, floor_v)
				elif gap < 9.0 and absf(lateral) < 2.15:
					target_v = minf(target_v, maxf(floor_v, o_speed + (gap - 5.0) * 0.6))
		elif gap < 0.0 and gap > -4.0 and absf(lateral) < 2.3:
			if absf(want_lane - o_lane) < 2.2:
				want_lane = lane

	if finished:
		target_v *= 0.70
	lane_target = want_lane
	lane = move_toward(lane, lane_target, lane_change_speed * delta)
	target_speed = target_v

	if elapsed < reaction_delay:
		speed = 0.0
	elif speed < target_v:
		var accel := 9.8 * clampf(1.18 - speed / maxf(top_speed * 1.12, 1.0), 0.20, 1.0)
		accel *= 0.92 + 0.16 * aggression
		speed = minf(speed + accel * delta, target_v)
	else:
		speed = maxf(speed - brake_decel * delta, target_v)

	total_distance += speed * delta

	# Lap / finish accounting. The grid sits behind the start line, so the first
	# crossing of the line only starts lap 1 (same convention as the player).
	if not finished:
		var completed_now := maxi(int(floor(total_distance / race_length)) - 1, 0)
		while laps_completed < completed_now:
			laps_completed += 1
			last_lap_time = elapsed - lap_start_elapsed
			lap_start_elapsed = elapsed
			if best_lap_time < 0.0 or last_lap_time < best_lap_time:
				best_lap_time = last_lap_time
			if laps_completed >= total_laps:
				finished = true
				finish_time = elapsed
				break
	_completed_laps_seen = laps_completed

	var step_dt := maxf(delta, 0.0)
	_update_transform(step_dt)


func _update_transform(step_dt: float) -> void:
	if _track == null:
		return
	var n := _track.centerline.size()
	if n <= 0 or race_length <= 0.0:
		return
	var spacing := race_length / float(n)
	var idx_f: float = fposmod(total_distance, race_length) / spacing
	var base_i: int = int(floor(idx_f)) % n
	var next_i := (base_i + 1) % n
	var f: float = idx_f - floor(idx_f)
	var x0: Transform3D = _track.transform_at_progress(base_i, 0.58)
	var x1: Transform3D = _track.transform_at_progress(next_i, 0.58)
	var xf: Transform3D = x0.interpolate_with(x1, f)
	var right: Vector3 = _track.right_vectors[base_i].lerp(_track.right_vectors[next_i], f).normalized()
	xf.origin += right * lane
	global_transform = xf

	if step_dt <= 0.0:
		return
	wheel_spin += speed * step_dt / 0.34
	var t_here: Vector3 = _track.get_forward_at(base_i)
	var t_ahead: Vector3 = _track.get_forward_at((base_i + 4) % n)
	var cross_y := t_here.cross(t_ahead).y
	var curvature_steer := clampf(-cross_y * 6.0, -0.42, 0.42)
	var lane_steer := clampf((lane_target - lane) * 0.10, -0.2, 0.2)
	steer_angle = lerpf(steer_angle, clampf(curvature_steer + lane_steer, -0.48, 0.48), 1.0 - exp(-6.0 * step_dt))
	for i in _wheel_rigs.size():
		var rig := _wheel_rigs[i]
		if rig == null or not is_instance_valid(rig):
			continue
		rig.rotation.y = steer_angle if i < 2 else 0.0
		var spin_node := rig.get_node_or_null("Spin") as Node3D
		if spin_node != null:
			spin_node.rotation.x = -wheel_spin
