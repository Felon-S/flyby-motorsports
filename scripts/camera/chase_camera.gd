class_name ChaseCamera
extends Camera3D
## Chase / hood / cockpit camera with spring smoothing, speed FOV, camera
## collision, surface rumble, a showroom orbit for the main menu and a
## screen-space cockpit framing handled by the HUD.

const MODE_CHASE := 0
const MODE_HOOD := 1
const MODE_COCKPIT := 2

var target: PrototypeCar
var camera_mode := MODE_CHASE
var menu_mode := false
var car_select_mode := false

var _initialized := false
var _cam_pos := Vector3.ZERO
var _look_target := Vector3.ZERO
var _fov := 72.0
var _time := 0.0
var _roll := 0.0
var _menu_angle := 0.65


func setup(car: PrototypeCar) -> void:
	target = car
	_initialized = false
	_apply_visibility()


func set_mode(mode: int) -> void:
	camera_mode = clampi(mode, 0, 2)
	_initialized = false
	_apply_visibility()


func cycle_mode() -> void:
	set_mode((camera_mode + 1) % 3)


func set_menu_mode(on: bool) -> void:
	menu_mode = on
	_initialized = false
	_apply_visibility()
	if on:
		_menu_angle = 0.65


func set_car_select_mode(on: bool) -> void:
	car_select_mode = on
	_initialized = false
	_apply_visibility()
	if on:
		_menu_angle = -0.75


func add_orbit_yaw(delta_rad: float) -> void:
	_menu_angle += delta_rad


func _is_shake_enabled() -> bool:
	var settings := get_node_or_null("/root/Settings")
	if settings and "shake" in settings:
		return bool(settings.shake)
	return true


func snap_to_target() -> void:
	_initialized = false
	_roll = 0.0
	if not is_instance_valid(target):
		return
	if menu_mode:
		_update_menu(0.0)
		return
	if car_select_mode:
		_update_car_select(0.0)
		return
	match camera_mode:
		MODE_HOOD:
			_update_hood(0.0)
		MODE_COCKPIT:
			_update_cockpit(0.0)
		_:
			_update_chase(0.0, target.speed_ms)


func _apply_visibility() -> void:
	if not is_instance_valid(target):
		return
	var visual := target.visual
	if visual:
		visual.visible = not (camera_mode == MODE_COCKPIT and not menu_mode and not car_select_mode)


func _process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	if get_tree().paused and not menu_mode and not car_select_mode:
		return
	_time += delta
	if menu_mode:
		_update_menu(delta)
		return
	if car_select_mode:
		_update_car_select(delta)
		return

	if not get_tree().paused and Input.is_action_just_pressed("camera_view"):
		cycle_mode()
		var settings := get_node_or_null("/root/Settings")
		if settings:
			settings.camera_mode = camera_mode
			settings.save_settings()

	match camera_mode:
		MODE_HOOD:
			_update_hood(delta)
		MODE_COCKPIT:
			_update_cockpit(delta)
		_:
			_update_chase(delta, target.speed_ms)


func _update_menu(delta: float) -> void:
	_menu_angle += delta * 0.16
	var center := target.global_position
	var radius := 7.4
	var desired := center + Vector3(cos(_menu_angle) * radius, 2.15, sin(_menu_angle) * radius)
	var look := center + Vector3(0.0, 0.42, 0.0)
	_cam_pos = desired
	_look_target = look
	look_at_from_position(_cam_pos, _look_target, Vector3.UP)
	_fov = 46.0 if delta <= 0.0 else lerpf(_fov, 46.0, 1.0 - exp(-4.0 * delta))
	fov = _fov


func _update_car_select(delta: float) -> void:
	_menu_angle += 0.10 * delta
	var center := target.global_position
	var radius := 5.8
	var height := 1.65
	var select_fov := 42.0
	# TRELLIS.2 araçları legacy GTP'den daha uzun/geniş; showroom'da tüm gövde
	# ve tekerler görünsün diye kamera biraz geri ve yukarı alınır.
	if target.visual and target.visual.has_method("is_using_legacy_model") and not target.visual.is_using_legacy_model():
		radius = 7.15
		height = 1.95
		select_fov = 44.0
	var desired := center + Vector3(cos(_menu_angle) * radius, height, sin(_menu_angle) * radius)
	var to_car := Vector3(center.x - desired.x, 0.0, center.z - desired.z)
	var fwd := to_car.normalized() if to_car.length_squared() > 0.0001 else Vector3.FORWARD
	var right_offset := fwd.cross(Vector3.UP).normalized() * 1.15
	var look := center + Vector3(0.0, 0.42, 0.0) + right_offset
	_cam_pos = desired
	_look_target = look
	look_at_from_position(_cam_pos, _look_target, Vector3.UP)
	_fov = select_fov if delta <= 0.0 else lerpf(_fov, select_fov, 1.0 - exp(-5.0 * delta))
	fov = _fov


func _update_chase(delta: float, speed: float) -> void:
	var car_forward := -target.global_basis.z
	var flat_forward := Vector3(car_forward.x, 0.0, car_forward.z)
	if flat_forward.length_squared() < 0.01:
		flat_forward = Vector3.FORWARD
	flat_forward = flat_forward.normalized()

	var vel_dir := Vector3(target.linear_velocity.x, 0.0, target.linear_velocity.z)
	# Only lean the chase view toward the travel direction when moving forward.
	# In reverse the velocity points at the camera; blending toward it would
	# swing the camera around the side of the car while backing up.
	var forward_speed := target.linear_velocity.dot(-target.global_basis.z)
	if vel_dir.length() > 4.0 and forward_speed > 1.0:
		flat_forward = flat_forward.lerp(vel_dir.normalized(), clampf(speed / 80.0, 0.0, 0.55)).normalized()

	var distance := 5.8 + clampf(speed * 0.045, 0.0, 2.4)
	var height := 2.05 + clampf(speed * 0.008, 0.0, 0.7)
	var desired := target.global_position - flat_forward * distance + Vector3.UP * height
	var look := target.global_position + flat_forward * (4.0 + speed * 0.10) + Vector3.UP * 0.8

	# Prevent the camera from sitting inside a barrier.
	var space := get_world_3d().direct_space_state
	var from := target.global_position + Vector3.UP * 1.2
	var query := PhysicsRayQueryParameters3D.create(from, desired, 1)
	query.exclude = [target.get_rid()]
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		desired = hit["position"] + hit["normal"] * 0.45

	var pos_lerp := 1.0 - exp(-(7.5 - clampf(speed / 60.0, 0.0, 2.5)) * delta)
	var look_lerp := 1.0 - exp(-10.0 * delta)
	if not _initialized:
		_cam_pos = desired
		_look_target = look
		_initialized = true
	else:
		# Velocity feed-forward: carry the smoothed camera along with the car
		# before applying the spring. Without this the camera falls further
		# behind the faster the car goes (at ~170 km/h it trailed ~15.6 m
		# instead of the intended ~8 m and the car shrank to a speck).
		var travel := target.linear_velocity * delta
		_cam_pos += travel
		_look_target += travel
		_cam_pos = _cam_pos.lerp(desired, pos_lerp)
		_look_target = _look_target.lerp(look, look_lerp)

	var shake := 0.0
	if speed > 20.0:
		shake = (speed / 90.0) * 0.018
	for w in target.wheels:
		if w.contact and w.surface_name == "grass":
			shake += 0.045 * clampf(speed / 25.0, 0.0, 1.0)
			break
	if not _is_shake_enabled():
		shake = 0.0
	# The shake offset is applied to the frame's view position only; it must
	# not accumulate inside the persistent smoothed _cam_pos.
	var view_pos := _cam_pos + Vector3(
		sin(_time * 43.0) * shake,
		sin(_time * 37.0 + 1.7) * shake,
		sin(_time * 31.0 + 2.2) * shake * 0.5
	)

	var target_roll := clampf(-target.steer_input * clampf(speed / 70.0, 0.0, 1.0) * 0.035, -0.035, 0.035)
	_roll = lerpf(_roll, target_roll, 1.0 - exp(-5.0 * delta))

	look_at_from_position(view_pos, _look_target, Vector3.UP)
	rotate_object_local(Vector3(0, 0, 1), _roll)

	var target_fov := 68.0 + clampf(speed / 85.0, 0.0, 1.0) * 18.0
	if target.is_airborne:
		target_fov += 2.0
	_fov = target_fov if delta <= 0.0 else lerpf(_fov, target_fov, 1.0 - exp(-4.0 * delta))
	fov = _fov


func _update_hood(delta: float) -> void:
	var xform := target.global_transform
	var hood_eye := Vector3(0.0, 0.57, -0.28)
	var hood_target := Vector3(0.0, 0.52, -14.0)
	# TRELLIS.2 araç gövdeleri legacy Meshy modelinden daha yüksek/geniş;
	# eski kaput kamerası bu modellerin içinde kalıp siyah ekran veriyordu.
	# Onlarda tavan üstü "roof cam" kullan, legacy GTP aynen korunur.
	if target.visual and target.visual.has_method("is_using_legacy_model") and not target.visual.is_using_legacy_model():
		hood_eye = Vector3(0.0, 1.56, -0.25)
		hood_target = Vector3(0.0, 1.12, -14.0)
	_cam_pos = xform * hood_eye
	var look := xform * hood_target
	var hood_pos := _cam_pos
	if _is_shake_enabled():
		hood_pos += Vector3(sin(_time * 52.0), cos(_time * 47.0), 0.0) * clampf(target.speed_ms / 100.0, 0.0, 0.01)
	look_at_from_position(hood_pos, look, xform.basis.y.normalized())
	var target_fov := 76.0 + clampf(target.speed_ms / 85.0, 0.0, 1.0) * 6.0
	_fov = target_fov if delta <= 0.0 else lerpf(_fov, target_fov, 1.0 - exp(-8.0 * delta))
	fov = _fov


func _update_cockpit(delta: float) -> void:
	var xform := target.global_transform
	var eye := xform * Vector3(-0.33, 0.44, -0.08)
	var look := xform * Vector3(-0.33, 0.35, -24.0)
	# Small head movement from lateral load and road vibration.
	var lateral := clampf(target.lat_accel / 9.81, -1.6, 1.6)
	if _is_shake_enabled():
		eye += xform.basis.x * (-lateral * 0.006)
		eye += xform.basis.y * (sin(_time * 47.0) * clampf(target.speed_ms / 180.0, 0.0, 0.006))
	look_at_from_position(eye, look, xform.basis.y.normalized())
	var roll := clampf(-lateral * 0.010, -0.03, 0.03) if _is_shake_enabled() else 0.0
	rotate_object_local(Vector3(0, 0, 1), roll)
	var target_fov := 78.0 + clampf(target.speed_ms / 85.0, 0.0, 1.0) * 7.0
	_fov = target_fov if delta <= 0.0 else lerpf(_fov, target_fov, 1.0 - exp(-8.0 * delta))
	fov = _fov
