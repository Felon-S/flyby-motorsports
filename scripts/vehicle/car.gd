class_name PrototypeCar
extends RigidBody3D
## GT Prototype with a raycast suspension, combined-slip tire model,
## torque-curve engine, sequential gearbox, limited-slip differential,
## aero downforce/drag and driver aids.
##
## Local axes: -Z = forward, +X = right, +Y = up.
## The body origin sits roughly 0.55 m above the road.

# ---------------------------------------------------------------------------
# Tuning
# ---------------------------------------------------------------------------
@export_group("Chassis")
@export var mass_kg := 1000.0
@export var wheelbase := 2.76
@export var track_width := 1.86
@export var aero_front_coeff := 1.8
@export var aero_rear_coeff := 2.3
@export var drag_coeff := 0.92

@export_group("Suspension")
@export var rest_length := 0.37
@export var max_length := 0.46
@export var min_length := 0.16
@export var spring_front := 76000.0
@export var spring_rear := 82000.0
@export var damper_bump_front := 5200.0
@export var damper_rebound_front := 7200.0
@export var damper_bump_rear := 5800.0
@export var damper_rebound_rear := 8000.0
@export var arb_front := 22000.0
@export var arb_rear := 13000.0

@export_group("Tires")
@export var mu_front := 1.62
@export var mu_rear := 1.70
@export var front_radius := 0.336
@export var rear_radius := 0.35

@export_group("Engine")
@export var idle_rpm := 1100.0
@export var redline_rpm := 8200.0
@export var auto_up_rpm := 7560.0
@export var auto_down_rpm := 3150.0
@export var final_drive := 3.25
@export var drivetrain_efficiency := 0.90
@export var engine_inertia := 0.22

@export_group("Brakes")
@export var brake_torque_front := 1120.0
@export var brake_torque_rear := 580.0
@export var handbrake_torque := 1050.0

@export_group("Driver Aids")
@export var auto_shift := true
@export var traction_control := true
@export var abs_enabled := true

# rpm -> Nm (flywheel). Peak torque 640 Nm, ~570 hp.
const RPM_POINTS := [1000.0, 2000.0, 3000.0, 4000.0, 5000.0, 6000.0, 7000.0, 7600.0, 8200.0]
const TORQUE_POINTS := [310.0, 455.0, 545.0, 605.0, 638.0, 640.0, 585.0, 535.0, 455.0]
const GEAR_RATIOS := [3.40, 2.55, 2.00, 1.62, 1.34, 1.12]
const REVERSE_RATIO := 3.60
const SUBSTEPS := 8
const GRAVITY := 9.81
const RHO := 1.225
const COMPOUND_SOFT := 0
const COMPOUND_MEDIUM := 1
const COMPOUND_HARD := 2

var controls_locked := false
var pit_limiter_enabled := false
var speed_limit_kmh := 60.0
var tire_compound: int = COMPOUND_MEDIUM

# Output state for HUD, camera and audio.
var gear := 1
var reverse_engaged := false
var rpm := 1100.0
var auto_shift_state := true
var tc_enabled := true
var abs_active := false
var tc_active := false
var shift_flash := 0.0
var throttle_input := 0.0
var brake_input := 0.0
var steer_input := 0.0
var steer_angle := 0.0
var forward_speed := 0.0
var speed_ms := 0.0
var speed_kmh := 0.0
var downforce_front := 0.0
var downforce_rear := 0.0
var drag_force := 0.0
var long_accel := 0.0
var lat_accel := 0.0
var is_airborne := false

var wheels: Array[WheelState] = []

class WheelState:
	var attach_local := Vector3.ZERO
	var radius := 0.34
	var width := 0.30
	var front := false
	var driven := false
	var steer := 0.0
	var omega := 0.0
	var spin_visual := 0.0
	var contact := false
	var contact_point := Vector3.ZERO
	var contact_normal := Vector3.UP
	var current_length := 0.37
	var prev_length := 0.37
	var compression := 0.0
	var spring_force := 0.0
	var load := 0.0
	var surface_grip := 1.0
	var surface_name := "asphalt"
	var slip_ratio := 0.0
	var slip_angle := 0.0
	var skid := 0.0
	var fx := 0.0
	var fy := 0.0
	var brake_mod := 1.0
	var wear := 0.0
	var _drive_torque := 0.0
	var _brake_torque := 0.0
	var rig: Node3D
	var spin_node: Node3D


@onready var visual: CarVisual = $Visual

var _space: PhysicsDirectSpaceState3D
var _ray_exclude: Array[RID] = []
var _prev_velocity := Vector3.ZERO
var _pending_teleport := false
var _pending_xform := Transform3D.IDENTITY
var _brake_pressure := 0.0
var _shift_timer := 0.0
var _shift_cooldown := 0.0
var _tc_state := 1.0
var _rpm_target := 1100.0
var _engine_torque := 0.0
var _driven_wheel_rpm := 0.0
var _last_gear := 1
var _steer_left := 0.0
var _steer_right := 0.0
var _brake_light_state := false
var _wheelbase_half := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mass = mass_kg
	collision_layer = 2
	collision_mask = 1
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.16, 0.08)
	continuous_cd = true
	angular_damp = 0.28
	linear_damp = 0.02
	_space = get_world_3d().direct_space_state
	_ray_exclude = [get_rid()]
	auto_shift = true
	auto_shift_state = true
	tc_enabled = traction_control
	abs_enabled = true
	_wheelbase_half = track_width * 0.5

	var rigs: Array[Node3D] = visual.get_wheel_rigs()
	var configs := [
		[-1.0, -wheelbase * 0.5, true, false, front_radius],
		[1.0, -wheelbase * 0.5, true, false, front_radius],
		[-1.0, wheelbase * 0.5, false, true, rear_radius],
		[1.0, wheelbase * 0.5, false, true, rear_radius],
	]
	for i in 4:
		var c: Array = configs[i]
		var w := WheelState.new()
		w.attach_local = Vector3(c[0] * _wheelbase_half, 0.12, c[1])
		w.radius = c[4]
		w.front = c[2]
		w.driven = c[3]
		w.current_length = rest_length
		w.prev_length = rest_length
		w.rig = rigs[i]
		w.spin_node = rigs[i].get_node("Spin")
		wheels.append(w)
	_update_wheel_visuals(0.0)
	reset_state()


func reset_state() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_velocity = Vector3.ZERO
	long_accel = 0.0
	lat_accel = 0.0
	gear = 1
	reverse_engaged = false
	rpm = idle_rpm
	_shift_timer = 0.0
	_shift_cooldown = 0.0
	_brake_pressure = 0.0
	_tc_state = 1.0
	throttle_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	steer_angle = 0.0
	for w in wheels:
		w.omega = 0.0
		w.current_length = rest_length
		w.prev_length = rest_length
		w.contact = false
		w.contact_point = Vector3.ZERO
		w.spring_force = 0.0
		w.load = 0.0
		w.slip_ratio = 0.0
		w.slip_angle = 0.0
		w.skid = 0.0
		w.brake_mod = 1.0
		w.spin_visual = 0.0
	_update_wheel_visuals(0.0)


func place_at(xform: Transform3D) -> void:
	_pending_teleport = true
	_pending_xform = xform
	sleeping = false
	global_transform = xform
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xform)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	reset_physics_interpolation()
	reset_state()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _pending_teleport:
		state.transform = _pending_xform
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_pending_teleport = false


func set_reverse_engaged(on: bool) -> bool:
	if on and forward_speed * 3.6 > 28.0:
		return false
	reverse_engaged = on
	gear = -1 if reverse_engaged else 1
	_shift_timer = 0.12
	_shift_cooldown = 0.16
	shift_flash = 0.18
	return true


func toggle_reverse() -> bool:
	return set_reverse_engaged(not reverse_engaged)


func reset_tires() -> void:
	for w in wheels:
		w.wear = 0.0
		w.brake_mod = 1.0
		w.skid = 0.0
		w.slip_ratio = 0.0
		w.slip_angle = 0.0


func set_tire_compound(compound: int) -> void:
	tire_compound = clampi(compound, 0, 2)


func get_tire_compound() -> int:
	return tire_compound


func get_tire_compound_name() -> String:
	return TireModel.compound_name(tire_compound)


func get_tire_compound_short() -> String:
	return TireModel.compound_short(tire_compound)


func service_pit(new_compound: int = -1) -> void:
	if new_compound >= 0:
		set_tire_compound(new_compound)
	reset_tires()
	_tc_state = 1.0
	abs_active = false
	tc_active = false


func get_average_wear() -> float:
	if wheels.is_empty():
		return 0.0
	var total := 0.0
	for w in wheels:
		total += w.wear
	return total / float(wheels.size())


func _physics_process(delta: float) -> void:
	_read_inputs()
	_update_steering(delta)

	speed_ms = linear_velocity.length()
	forward_speed = linear_velocity.dot(-global_basis.z)
	speed_kmh = speed_ms * 3.6

	_update_suspension(delta)

	_driven_wheel_rpm = 0.0
	var driven_count := 0
	for w in wheels:
		if w.driven:
			_driven_wheel_rpm += w.omega * 60.0 / TAU
			driven_count += 1
	if driven_count > 0:
		_driven_wheel_rpm /= float(driven_count)

	_update_engine(delta)
	_apply_aero()
	_apply_tire_forces(delta)
	_update_wheel_visuals(delta)

	var dv := linear_velocity - _prev_velocity
	long_accel = clampf(dv.dot(-global_basis.z) / maxf(delta, 0.0001), -90.0, 90.0)
	lat_accel = clampf(dv.dot(global_basis.x) / maxf(delta, 0.0001), -90.0, 90.0)
	_prev_velocity = linear_velocity
	is_airborne = true
	for w in wheels:
		if w.contact:
			is_airborne = false
			break
	if _shift_timer > 0.0:
		_shift_timer -= delta
	if _shift_cooldown > 0.0:
		_shift_cooldown -= delta
	if shift_flash > 0.0:
		shift_flash -= delta

	visual.set_brake_lights(brake_input > 0.06 or controls_locked)
	visual.set_reverse_light(gear == -1)


# ---------------------------------------------------------------------------
# Input / shifting / steering
# ---------------------------------------------------------------------------
func _read_inputs() -> void:
	if controls_locked:
		throttle_input = 0.0
		brake_input = 1.0
		steer_input = 0.0
	else:
		throttle_input = Input.get_action_strength("throttle")
		brake_input = Input.get_action_strength("brake")

		var kb_steer := Input.get_axis("steer_right", "steer_left")
		var pad_steer := -Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(pad_steer) > 0.08 and absf(pad_steer) > absf(kb_steer):
			steer_input = clampf(pad_steer, -1.0, 1.0)
		else:
			steer_input = kb_steer

		var pad_throttle := clampf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0)
		var pad_brake := clampf(Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), 0.0, 1.0)
		throttle_input = maxf(throttle_input, pad_throttle)
		brake_input = maxf(brake_input, pad_brake)

		if TouchInput.enabled:
			throttle_input = maxf(throttle_input, TouchInput.throttle)
			brake_input = maxf(brake_input, TouchInput.brake)
			if absf(TouchInput.steer) > absf(steer_input):
				steer_input = clampf(TouchInput.steer, -1.0, 1.0)

		if pit_limiter_enabled:
			var limit := speed_limit_kmh
			if forward_speed * 3.6 > limit:
				throttle_input = 0.0
			if forward_speed * 3.6 > limit + 5.0:
				brake_input = maxf(brake_input, 0.22)

		if Input.is_action_just_pressed("toggle_tc"):
			tc_enabled = not tc_enabled
			if not tc_enabled:
				_tc_state = 1.0
		if Input.is_action_just_pressed("toggle_abs"):
			abs_enabled = not abs_enabled


func _rpm_for_gear(g: int) -> float:
	var ratio: float = final_drive * (GEAR_RATIOS[g - 1] if g > 0 else REVERSE_RATIO)
	return absf(_driven_wheel_rpm) * absf(ratio)


func _update_steering(delta: float) -> void:
	var spd := clampf(speed_ms, 0.0, 75.0)
	var limit := deg_to_rad(lerpf(28.0, 5.2, pow(spd / 75.0, 0.60)))
	var target := steer_input * limit
	if forward_speed > 8.0:
		var chassis_slip := atan2(linear_velocity.dot(global_basis.x), forward_speed)
		var max_cs := deg_to_rad(4.5)
		var counter_steer := clampf(-chassis_slip * 0.45, -max_cs, max_cs)
		target = clampf(target + counter_steer, -limit, limit)
	var response := lerpf(9.0, 4.0, clampf(spd / 70.0, 0.0, 1.0))
	steer_angle = lerpf(steer_angle, target, 1.0 - exp(-response * delta))

	_steer_left = steer_angle
	_steer_right = steer_angle
	if absf(steer_angle) > 0.0005:
		var radius := wheelbase / tan(absf(steer_angle))
		radius = maxf(radius, _wheelbase_half + 0.8)
		var inner := atan(wheelbase / (radius - _wheelbase_half))
		var outer := atan(wheelbase / (radius + _wheelbase_half))
		if steer_angle > 0.0:
			_steer_left = inner
			_steer_right = outer
		else:
			_steer_left = -outer
			_steer_right = -inner
	wheels[0].steer = _steer_left
	wheels[1].steer = _steer_right
	wheels[2].steer = 0.0
	wheels[3].steer = 0.0


# ---------------------------------------------------------------------------
# Suspension
# ---------------------------------------------------------------------------
func _update_suspension(delta: float) -> void:
	var up := global_basis.y.normalized()
	for w in wheels:
		var from := to_global(w.attach_local)
		var to := from - up * (max_length + w.radius)
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, _ray_exclude)
		query.collide_with_areas = false
		var hit := _space.intersect_ray(query)
		w.prev_length = w.current_length

		if hit.is_empty():
			w.contact = false
			w.current_length = max_length
			w.compression = 0.0
			w.spring_force = 0.0
			w.load = 0.0
			w.surface_grip = 1.0
			w.surface_name = "air"
			w.brake_mod = 1.0
			continue

		var normal: Vector3 = hit["normal"]
		if normal.dot(up) < 0.15:
			w.contact = false
			w.current_length = max_length
			w.spring_force = 0.0
			w.load = 0.0
			w.surface_name = "air"
			continue

		var hit_dist: float = from.distance_to(hit["position"])
		var raw_length := hit_dist - w.radius
		w.current_length = clampf(raw_length, min_length, max_length)
		w.contact = true
		w.contact_point = hit["position"]
		w.contact_normal = normal
		var collider: Object = hit["collider"]
		if collider and collider.has_meta("surface_grip"):
			w.surface_grip = float(collider.get_meta("surface_grip"))
			w.surface_name = String(collider.get_meta("surface_type", "asphalt"))
		else:
			w.surface_grip = 1.0
			w.surface_name = "asphalt"

		var compression := rest_length - w.current_length
		w.compression = maxf(compression, 0.0)
		var compression_velocity := (w.prev_length - w.current_length) / maxf(delta, 0.0001)

		var k := spring_front if w.front else spring_rear
		var c_bump := damper_bump_front if w.front else damper_bump_rear
		var c_reb := damper_rebound_front if w.front else damper_rebound_rear
		var damper_rate := c_bump if compression_velocity > 0.0 else c_reb
		var force := k * compression + damper_rate * compression_velocity

		# Bump stop if the suspension has travelled past its minimum length.
		if raw_length < min_length:
			force += (min_length - raw_length) * 220000.0

		w.spring_force = maxf(force, 0.0)

	# Anti-roll bars transfer load between left and right on each axle.
	var arb_f := (_compress_of(0) - _compress_of(1)) * arb_front
	var arb_r := (_compress_of(2) - _compress_of(3)) * arb_rear
	for i in 4:
		if not wheels[i].contact:
			continue
		var arb_force := 0.0
		if i < 2:
			arb_force = arb_f if i == 0 else -arb_f
		else:
			arb_force = arb_r if i == 2 else -arb_r
		wheels[i].spring_force = maxf(wheels[i].spring_force + arb_force, 0.0)

	var up_dot_load := 1.0
	for w in wheels:
		if not w.contact:
			w.load = 0.0
			continue
		var normal_align := clampf(w.contact_normal.dot(up), 0.0, 1.0)
		up_dot_load = lerpf(0.55, 1.0, normal_align)
		w.load = w.spring_force * up_dot_load
		apply_force(up * w.spring_force, w.contact_point - global_position)


func _compress_of(index: int) -> float:
	var w := wheels[index]
	return w.compression if w.contact else 0.0


# ---------------------------------------------------------------------------
# Engine / gearbox
# ---------------------------------------------------------------------------
func _engine_torque_at(engine_rpm: float) -> float:
	if engine_rpm <= RPM_POINTS[0]:
		return TORQUE_POINTS[0]
	for i in range(1, RPM_POINTS.size()):
		if engine_rpm <= RPM_POINTS[i]:
			var t := inverse_lerp(RPM_POINTS[i - 1], RPM_POINTS[i], engine_rpm)
			return lerpf(TORQUE_POINTS[i - 1], TORQUE_POINTS[i], t)
	return TORQUE_POINTS[TORQUE_POINTS.size() - 1]


func _update_engine(delta: float) -> void:
	var speed_abs := absf(forward_speed)
	auto_shift_state = true

	if reverse_engaged:
		gear = -1
	else:
		if gear <= 0:
			gear = 1
		if _shift_timer <= 0.0 and _shift_cooldown <= 0.0:
			if rpm > auto_up_rpm and gear < GEAR_RATIOS.size() and throttle_input > 0.08:
				gear += 1
				_shift_timer = 0.13
				_shift_cooldown = 0.16
				shift_flash = 0.18
			elif rpm < auto_down_rpm and gear > 1:
				var new_rpm := _rpm_for_gear(gear - 1)
				if new_rpm < redline_rpm * 0.92:
					gear -= 1
					_shift_timer = 0.11
					_shift_cooldown = 0.15
					shift_flash = 0.18

	var throttle := throttle_input
	if controls_locked:
		throttle = 0.0
	var rolling_fwd_in_reverse := reverse_engaged and forward_speed > 0.6
	if reverse_engaged:
		if rolling_fwd_in_reverse:
			throttle = 0.0
		if forward_speed < -14.0:
			throttle = 0.0

	var ratio_index := clampi(gear - 1, 0, GEAR_RATIOS.size() - 1)
	var ratio: float = GEAR_RATIOS[ratio_index] if gear > 0 else REVERSE_RATIO
	var total_ratio: float = final_drive * ratio * (1.0 if gear > 0 else -1.0)
	var rpm_from_wheels := _rpm_for_gear(gear)

	var lock := clampf(speed_abs / 7.0, 0.0, 1.0)
	var slip_rpm := idle_rpm + throttle * 3500.0
	_rpm_target = lerpf(slip_rpm, maxf(rpm_from_wheels, idle_rpm), lock)
	if _shift_timer > 0.0:
		_rpm_target = maxf(rpm_from_wheels, idle_rpm) * 0.92
	_rpm_target = clampf(_rpm_target, idle_rpm, redline_rpm + 120.0)
	rpm = lerpf(rpm, _rpm_target, 1.0 - exp(-8.0 * delta))
	rpm = clampf(rpm, idle_rpm, redline_rpm + 120.0)

	var torque := _engine_torque_at(rpm) * throttle
	if rpm > redline_rpm:
		torque = 0.0
	if _shift_timer > 0.0:
		torque = 0.0

	var engine_brake := 0.0
	if throttle < 0.03 and speed_abs > 0.8:
		engine_brake = lerpf(22.0, 72.0, clampf(rpm / redline_rpm, 0.0, 1.0))
	var clutch := clampf(speed_abs / 3.0, 0.0, 1.0)
	clutch = maxf(clutch, throttle * clampf((rpm - idle_rpm) / 2600.0, 0.0, 1.0) * 0.92)

	# Traction control trims engine torque when the rear tires spin up.
	if tc_enabled and throttle_input > 0.05 and gear != -1 and speed_abs > 0.5:
		var max_slip := 0.0
		for w in wheels:
			if w.driven:
				max_slip = maxf(max_slip, w.slip_ratio)
		var target_cut := clampf(1.0 - (max_slip - 0.12) * 3.6, 0.10, 1.0)
		_tc_state = lerpf(_tc_state, target_cut, 1.0 - exp(-28.0 * delta))
	else:
		_tc_state = lerpf(_tc_state, 1.0, 1.0 - exp(-9.0 * delta))

	tc_active = _tc_state < 0.9
	var tc_mult := _tc_state if tc_enabled else 1.0
	if rolling_fwd_in_reverse:
		_engine_torque = 0.0
	else:
		_engine_torque = (torque * tc_mult - engine_brake) * clutch
		_engine_torque *= drivetrain_efficiency

	# Differential torque distribution (rear axle).
	var lsd := 0.0
	if wheels[2].contact or wheels[3].contact:
		var diff := wheels[2].omega - wheels[3].omega
		lsd = clampf(diff * 28.0, -320.0, 320.0)

	for w in wheels:
		if not w.driven:
			continue
		if rolling_fwd_in_reverse:
			w._drive_torque = 0.0
			continue
		var drive := _engine_torque * total_ratio * 0.5
		if gear != 0:
			if w == wheels[2]:
				drive -= lsd
			else:
				drive += lsd
		w._drive_torque = drive

	_apply_brakes_to_wheels(delta)

	if _last_gear != gear:
		_last_gear = gear


func _apply_brakes_to_wheels(delta: float) -> void:
	var speed_abs := absf(forward_speed)
	var parked := controls_locked or (speed_abs < 0.7 and throttle_input < 0.02 and brake_input < 0.02)
	_brake_pressure = lerpf(_brake_pressure, brake_input, 1.0 - exp((-14.0 if brake_input > _brake_pressure else -24.0) * delta))
	var brake_pedal := _brake_pressure
	if reverse_engaged and forward_speed > 0.6:
		brake_pedal = maxf(brake_pedal, 0.35)
	var any_abs := false
	for w in wheels:
		var max_torque := brake_torque_front if w.front else brake_torque_rear
		var torque := max_torque * brake_pedal
		if not w.front:
			if brake_input < 0.05:
				torque += handbrake_torque * Input.get_action_strength("handbrake")
			if parked:
				torque += 320.0
		var locking := (w.slip_ratio < -0.13) if forward_speed >= 0.0 else (w.slip_ratio > 0.13)
		if torque > 1.0 and abs_enabled and speed_abs > 3.0 and locking:
			w.brake_mod = lerpf(w.brake_mod, 0.22, 1.0 - exp(-28.0 * delta))
			any_abs = true
		else:
			w.brake_mod = lerpf(w.brake_mod, 1.0, 1.0 - exp(-16.0 * delta))
			if torque > 1.0 and abs_enabled and speed_abs > 3.0 and w.brake_mod < 0.90:
				any_abs = true
		w._brake_torque = torque * w.brake_mod
	abs_active = any_abs


# ---------------------------------------------------------------------------
# Aero
# ---------------------------------------------------------------------------
func _apply_aero() -> void:
	var q := 0.5 * RHO * linear_velocity.length_squared()
	downforce_front = q * aero_front_coeff
	downforce_rear = q * aero_rear_coeff
	drag_force = q * drag_coeff
	var up := global_basis.y.normalized()
	var front_pos := global_transform * Vector3(0.0, 0.1, -1.55)
	var rear_pos := global_transform * Vector3(0.0, 0.15, 1.5)
	apply_force(-up * downforce_front, front_pos - global_position)
	apply_force(-up * downforce_rear, rear_pos - global_position)
	if linear_velocity.length_squared() > 0.01:
		apply_central_force(-linear_velocity.normalized() * drag_force)


# ---------------------------------------------------------------------------
# Tire forces / wheel spin
# ---------------------------------------------------------------------------
func _apply_tire_forces(delta: float) -> void:
	var substep := delta / float(SUBSTEPS)
	var up := global_basis.y.normalized()
	var engine_ratio_index := clampi(gear - 1, 0, GEAR_RATIOS.size() - 1)
	var ratio: float = GEAR_RATIOS[engine_ratio_index] if gear > 0 else REVERSE_RATIO
	var total_ratio: float = absf(final_drive * ratio)

	for wi in 4:
		var w := wheels[wi]
		if not w.contact:
			w.fx = 0.0
			w.fy = 0.0
			w.slip_ratio = 0.0
			w.slip_angle = 0.0
			w.skid = 0.0
			var free_inertia := 1.35 if w.front else 1.55
			var drive: float = w._drive_torque if w.driven else 0.0
			var brake: float = w._brake_torque / (1.0 + w.omega * w.omega * 0.0002)
			var net := drive - brake * signf(w.omega)
			w.omega += net / free_inertia * delta
			continue

		var w_up := w.contact_normal
		var raw_fwd: Vector3
		if w.front:
			var steer_angle_w := w.steer
			raw_fwd = (-global_basis.z).rotated(global_basis.y.normalized(), steer_angle_w)
		else:
			raw_fwd = -global_basis.z
		var fwd := (raw_fwd - w_up * raw_fwd.dot(w_up)).normalized()
		var side := fwd.cross(w_up).normalized()

		var rim_vel := linear_velocity + angular_velocity.cross(w.contact_point - global_position)
		var v_long := rim_vel.dot(fwd)
		var v_lat := rim_vel.dot(side)

		var mu := mu_front if w.front else mu_rear
		mu *= TireModel.load_sensitivity(w.load)
		mu *= w.surface_grip
		mu *= TireModel.compound_grip_mult(tire_compound)
		mu *= lerpf(1.0, 0.74, clampf(w.wear, 0.0, 1.0))

		var inertia := 1.35 if w.front else 1.55
		if w.driven:
			inertia += engine_inertia * total_ratio * total_ratio * 0.5

		var drive_torque: float = w._drive_torque if w.driven else 0.0
		var brake_torque: float = w._brake_torque
		var avg_force := Vector3.ZERO
		var last_fx := 0.0
		var last_fy := 0.0
		var last_sr := 0.0
		var last_alpha := 0.0
		var last_skid := 0.0

		for s in SUBSTEPS:
			var surface_speed := w.omega * w.radius
			var sr := TireModel.slip_ratio(surface_speed, v_long)
			var alpha := TireModel.slip_angle(v_lat, v_long)
			var slip_force := TireModel.combined_force(sr, alpha)
			var force_world := (fwd * slip_force.x - side * slip_force.y) * (w.load * mu)
			avg_force += force_world
			last_fx = slip_force.x * w.load * mu
			last_fy = slip_force.y * w.load * mu
			last_sr = sr
			last_alpha = alpha

			var wheel_torque := drive_torque - last_fx * w.radius
			wheel_torque -= signf(w.omega) * (w.load * 0.012 * w.radius + w.omega * 0.35)
			w.omega += wheel_torque / inertia * substep
			w.omega = clampf(w.omega, -360.0, 360.0)

			# Brake application never reverses wheel rotation.
			if brake_torque > 0.1:
				var brake_delta := brake_torque / inertia * substep
				if absf(w.omega) <= brake_delta:
					w.omega = 0.0
				else:
					w.omega -= signf(w.omega) * brake_delta
			last_skid = TireModel.combined_slip(last_sr, last_alpha)

		apply_force(avg_force / float(SUBSTEPS), w.contact_point - global_position)
		w.fx = last_fx
		w.fy = last_fy
		w.slip_ratio = last_sr
		w.slip_angle = last_alpha
		w.skid = clampf((last_skid - 0.85) * 1.4, 0.0, 1.0)
		var wear_rate := 0.0004 + absf(last_sr) * 0.004 + absf(last_alpha) * 0.003
		wear_rate *= clampf(w.load / 3600.0, 0.2, 2.4)
		wear_rate *= TireModel.compound_wear_mult(tire_compound)
		w.wear = clampf(w.wear + wear_rate * delta, 0.0, 1.0)
		w.steer = _steer_left if wi == 0 else (_steer_right if wi == 1 else 0.0)
		if w.driven:
			w._drive_torque = drive_torque


func _update_wheel_visuals(delta: float) -> void:
	for i in 4:
		var w := wheels[i]
		if not is_instance_valid(w.rig):
			continue
		var length := w.current_length if w.contact else max_length
		var arch_offset := 0.0
		if visual.has_method("get_arch_offset"):
			arch_offset = visual.get_arch_offset(i)
		w.rig.position = Vector3(w.attach_local.x, w.attach_local.y - length, w.attach_local.z + arch_offset)
		w.rig.rotation.y = w.steer if w.front else 0.0
		if delta > 0.0:
			w.spin_visual -= w.omega * delta
			w.spin_node.rotation.x = w.spin_visual


func get_wheel_world_position(index: int) -> Vector3:
	if index < 0 or index >= wheels.size():
		return global_position
	return to_global(wheels[index].rig.position)


func get_speed_text() -> String:
	return "%d" % int(round(speed_kmh))


func get_gear_text() -> String:
	if gear == -1:
		return "R"
	if gear == 0:
		return "N"
	return str(gear)


func get_telemetry() -> Dictionary:
	var wheel_data: Array[Dictionary] = []
	for w in wheels:
		wheel_data.append({
			"load": w.load,
			"slip_ratio": w.slip_ratio,
			"slip_angle": rad_to_deg(w.slip_angle),
			"skid": w.skid,
			"omega": w.omega,
			"contact": w.contact,
			"surface": w.surface_name,
			"fx": w.fx,
			"fy": w.fy,
			"steer": rad_to_deg(w.steer),
			"wear": w.wear,
		})
	return {
		"rpm": rpm,
		"gear": gear,
		"speed": speed_kmh,
		"throttle": throttle_input,
		"brake": brake_input,
		"steer": steer_input,
		"downforce": downforce_front + downforce_rear,
		"downforce_front": downforce_front,
		"downforce_rear": downforce_rear,
		"drag": drag_force,
		"long_accel": long_accel / GRAVITY,
		"lat_accel": lat_accel / GRAVITY,
		"tc": tc_enabled,
		"tc_active": tc_active,
		"abs": abs_enabled,
		"auto_shift": auto_shift_state,
		"tire_compound": tire_compound,
		"tire_compound_name": get_tire_compound_name(),
		"wheels": wheel_data,
		"airborne": is_airborne,
	}
