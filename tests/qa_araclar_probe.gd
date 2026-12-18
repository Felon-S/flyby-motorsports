extends Node
## Flyby Motorsports — vehicle contract + flat-ground performance probe (headless).
## Run: godot --headless --path . res://tests/qa_araclar_probe.tscn
##
## Contract layer:
##  * every unlocked catalogue car has a complete finite physics profile
##  * apply_car_config() switches mass, engine tables, drivetrain, brakes, tyres,
##    wheel geometry and visual model; unknown ids fall back safely
##  * boost_scale scales flywheel torque; AWD splits torque to the front axle
##  * manual steering / wheel spin rigs behave and reset_state() is safe while driving
## Performance layer (flat, level, unlimited-grip-free asphalt box):
##  * 0-100, 0-200 km/h, top speed, gears used, peak rpm for every car.

const ProfilesScript := preload("res://scripts/vehicle/car_profiles.gd")

var _failed := false
var _car: PrototypeCar
var _dt := 1.0 / 120.0


func _ready() -> void:
	# 4x faster than real time while keeping the exact 1/120 s physics step.
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 16
	_dt = 1.0 / 120.0
	_build_floor()
	var scene: PackedScene = load("res://scenes/car.tscn")
	_car = scene.instantiate() as PrototypeCar
	add_child(_car)
	for i in 6:
		await get_tree().physics_frame
	await _test_contract()
	await _test_boost()
	await _test_torque_split()
	await _test_steer_and_live_switch()
	for car in CarCatalog.get_cars():
		if bool(car.get("unlocked", false)):
			await _test_accel(String(car["id"]))
	Input.action_release("throttle")
	Input.action_release("brake")
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	if _failed:
		print("ARACLAR_PROBE FAIL")
		get_tree().quit(1)
	else:
		print("ARACLAR_PROBE PASS")
		get_tree().quit(0)


func _fail(msg: String) -> void:
	print("ARACLAR_FAIL: ", msg)
	_failed = true


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.name = "TestFloor"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# 80 m wide, 7000 m long, top surface at y = 0, extending toward -Z.
	box.size = Vector3(80.0, 1.0, 7000.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, -3200.0)
	body.add_child(shape)
	add_child(body)
	body.set_meta("surface_grip", 1.0)
	body.set_meta("surface_type", "asphalt")
	# The raycast only returns meta from colliders it hits; StaticBody meta works.
	body.set_meta("surface_grip", 1.0)
	# A large visual-less ground: PhysicalBone not needed. Add fallback meta on shape owner.
	shape.set_meta("surface_grip", 1.0)
	shape.set_meta("surface_type", "asphalt")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _reset(car_id: String, z: float = 0.0) -> void:
	Input.action_release("throttle")
	Input.action_release("brake")
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	_car.apply_car_config(car_id)
	_car.place_at(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.68, z)))
	await _frames(36)


func _check_finite_all(car_id: String) -> bool:
	var vals := {
		"mass_kg": _car.mass_kg, "wheelbase": _car.wheelbase, "track_width": _car.track_width,
		"aero_front_coeff": _car.aero_front_coeff, "aero_rear_coeff": _car.aero_rear_coeff,
		"drag_coeff": _car.drag_coeff, "rest_length": _car.rest_length, "max_length": _car.max_length,
		"min_length": _car.min_length, "spring_front": _car.spring_front, "spring_rear": _car.spring_rear,
		"damper_bump_front": _car.damper_bump_front, "damper_rebound_front": _car.damper_rebound_front,
		"damper_bump_rear": _car.damper_bump_rear, "damper_rebound_rear": _car.damper_rebound_rear,
		"arb_front": _car.arb_front, "arb_rear": _car.arb_rear, "mu_front": _car.mu_front,
		"mu_rear": _car.mu_rear, "front_radius": _car.front_radius, "rear_radius": _car.rear_radius,
		"idle_rpm": _car.idle_rpm, "redline_rpm": _car.redline_rpm, "auto_up_rpm": _car.auto_up_rpm,
		"auto_down_rpm": _car.auto_down_rpm, "final_drive": _car.final_drive,
		"drivetrain_efficiency": _car.drivetrain_efficiency, "engine_inertia": _car.engine_inertia,
		"brake_torque_front": _car.brake_torque_front, "brake_torque_rear": _car.brake_torque_rear,
		"handbrake_torque": _car.handbrake_torque, "drive_front_share": _car.drive_front_share,
		"steer_limit_low_speed": _car.steer_limit_low_speed, "steer_limit_high_speed": _car.steer_limit_high_speed,
		"weight_front_ratio": _car.weight_front_ratio, "com_height": _car.com_height,
		"static_root_height": _car.static_root_height, "static_body_lift": _car.static_body_lift,
		"center_of_mass.x": _car.center_of_mass.x, "center_of_mass.y": _car.center_of_mass.y, "center_of_mass.z": _car.center_of_mass.z,
		"mass": _car.mass, "boost_scale": _car.boost_scale,
	}
	var ok := true
	for k in vals:
		if not is_finite(float(vals[k])):
			_fail("%s finite %s=%s" % [car_id, k, str(vals[k])])
			ok = false
	for arrname in ["RPM_POINTS", "TORQUE_POINTS", "GEAR_RATIOS"]:
		var arr: Array = _car.get(arrname)
		if arr.is_empty():
			_fail("%s empty %s" % [car_id, arrname])
			ok = false
		for v in arr:
			if not is_finite(float(v)):
				_fail("%s non-finite in %s" % [car_id, arrname])
				ok = false
	if _car.RPM_POINTS.size() != _car.TORQUE_POINTS.size():
		_fail("%s RPM/TORQUE table size mismatch" % car_id)
		ok = false
	if _car.RPM_POINTS[_car.RPM_POINTS.size() - 1] < _car.redline_rpm - 1.0:
		_fail("%s torque table ends below redline" % car_id)
		ok = false
	return ok


func _test_contract() -> void:
	print("ARAC_CONTRACT cars=", CarCatalog.get_cars().size())
	for car in CarCatalog.get_cars():
		var cid := String(car["id"])
		var unlocked := bool(car.get("unlocked", false))
		var has_profile: bool = ProfilesScript.has_profile(cid)
		if unlocked and not has_profile:
			_fail("catalogue car %s unlocked but has no profile" % cid)
			continue
		if not has_profile:
			print("ARAC_CONTRACT %s locked/YAKINDA (no profile needed)" % cid)
			continue
		var p: Dictionary = ProfilesScript.physics(cid)
		_car.apply_car_config(cid)
		await _frames(3)
		if _car.current_car_id != cid:
			_fail("apply_car_config(%s) -> current_car_id=%s" % [cid, _car.current_car_id])
		var finite := _check_finite_all(cid)
		var peak_hp: float = ProfilesScript.peak_power_hp(p)
		var peak_nm: float = ProfilesScript.peak_torque_nm(p)
		var top_gears: Array = ProfilesScript.gear_top_speeds_kmh(p)
		var rigs: Array[Node3D] = _car.visual.get_wheel_rigs()
		var visual_id: String = _car.visual.get_current_car_id()
		var legacy: bool = _car.visual.is_using_legacy_model()
		var spins_ok := rigs.size() == 4
		var albedo_ok := false
		var tex_size := Vector2i.ZERO
		if rigs.size() == 4:
			for r in rigs:
				if r.get_node_or_null("Spin") == null or r.find_child("WheelMesh", true, false) == null:
					spins_ok = false
			var body_mi := _car.visual.find_child("BodyMesh", true, false) as MeshInstance3D
			if body_mi != null and body_mi.mesh != null and body_mi.mesh.get_surface_count() > 0:
				var mat: Material = body_mi.mesh.surface_get_material(0)
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					albedo_ok = bm.albedo_texture != null
					if bm.albedo_texture != null:
						tex_size = bm.albedo_texture.get_size()
		var nodes_in_visual := _car.visual.get_child_count()
		var expect_visual := cid if cid != "flyby_gtp" else "flyby_gtp"
		if visual_id != expect_visual:
			_fail("%s visual id mismatch: %s" % [cid, visual_id])
		if not spins_ok:
			_fail("%s wheel rig / Spin / WheelMesh structure broken" % cid)
		if nodes_in_visual != 5:
			_fail("%s CarVisual child count=%d (leaked nodes?)" % [cid, nodes_in_visual])
		if cid != "flyby_gtp" and legacy:
			_fail("%s unexpectedly using legacy visual" % cid)
		var drive := _car.get_drive_type()
		print("ARAC_PROFILE id=%s mass=%.0fkg peak_hp=%.1f peak_nm=%.0f redline=%.0f gears=%d drive=%s front_share=%.2f final_drive=%.2f brakeF=%.0f brakeR=%.0f mu=%.2f/%.2f aero=%.2f+%.2f drag=%.2f top_gears_kmh=%s com=%s finite=%s" % [
			cid, _car.mass_kg, peak_hp, peak_nm, _car.redline_rpm, _car.GEAR_RATIOS.size(), drive, _car.drive_front_share,
			_car.final_drive, _car.brake_torque_front, _car.brake_torque_rear, _car.mu_front, _car.mu_rear,
			_car.aero_front_coeff, _car.aero_rear_coeff, _car.drag_coeff, str(top_gears.map(func(x): return int(round(x)))),
			str(_car.center_of_mass.snapped(Vector3.ONE * 0.001)), str(finite)])
		print("ARAC_VISUAL id=%s visual=%s legacy=%s children=%d rigs=%d albedo_ok=%s tex=%s body_lift=%.4f root_static=%.4f" % [
			cid, visual_id, str(legacy), nodes_in_visual, rigs.size(), str(albedo_ok), str(tex_size), _car.static_body_lift, _car.static_root_height])
		if cid != "flyby_gtp":
			if not albedo_ok:
				_fail("%s visual has no albedo texture" % cid)
		# expected mass from catalogue "specs" not parsed; check against profile literal constraints
		match cid:
			"apex_v10":
				if absf(_car.mass_kg - 1245.0) > 0.5: _fail("apex mass")
				if peak_hp < 540.0 or peak_hp > 570.0: _fail("apex power out of 540-570 range: %.1f" % peak_hp)
				if _car.redline_rpm < 8500.0: _fail("apex redline < 8500")
				if drive != "RWD": _fail("apex not RWD")
			"monza_lmh":
				if absf(_car.mass_kg - 1030.0) > 0.5: _fail("lmh mass")
				if peak_hp < 680.0 or peak_hp > 700.0: _fail("lmh power out of 680-700 range: %.1f" % peak_hp)
				if drive != "AWD": _fail("lmh not AWD")
			"vortex_gt3":
				if peak_hp < 590.0 or peak_hp > 640.0: _fail("vortex power unexpected: %.1f" % peak_hp)
				if drive != "RWD": _fail("vortex not RWD")
			"aurora_lmh":
				if peak_hp < 690.0 or peak_hp > 750.0: _fail("aurora power unexpected: %.1f" % peak_hp)
				if drive != "AWD": _fail("aurora not AWD")
		# wheel lists & geometry
		if _car.wheels.size() != 4:
			_fail("%s wheels=%d" % [cid, _car.wheels.size()])
		else:
			for i in 4:
				var w := _car.wheels[i]
				if not is_finite(w.radius) or not w.driven == (i >= 2 or _car.drive_front_share > 0.001):
					_fail("%s wheel %d radius/driven mismatch" % [cid, i])
	# Unknown id must not crash and must yield a finite default profile.
	_car.apply_car_config("olmayan_arac")
	await _frames(2)
	if not ProfilesScript.has_profile(_car.current_car_id) or not _check_finite_all("fallback"):
		_fail("unknown id fallback failed")
	print("ARAC_CONTRACT_FALLBACK id=olmayan_arac -> %s visual=%s" % [_car.current_car_id, _car.visual.get_current_car_id()])


func _test_boost() -> void:
	await _reset("apex_v10", 0.0)
	Input.action_press("throttle")
	await get_tree().physics_frame
	var torque_normal := _car._engine_torque
	# Same initial state, now with ERS multiplier 1.25.
	_car.reset_state()
	_car.boost_scale = 1.25
	await get_tree().physics_frame
	var torque_boosted := _car._engine_torque
	var ratio := torque_boosted / maxf(torque_normal, 0.0001)
	_car.boost_scale = 1.0
	Input.action_release("throttle")
	print("ARAC_BOOST torque_normal=%.2f Nm torque_boost_1.25=%.2f Nm ratio=%.3f" % [torque_normal, torque_boosted, ratio])
	if torque_normal <= 10.0 or absf(ratio - 1.25) > 0.02:
		_fail("boost_scale ratio %.3f (expected 1.25)" % ratio)


func _test_torque_split() -> void:
	for cid in ["apex_v10", "monza_lmh", "vortex_gt3", "aurora_lmh"]:
		if not ProfilesScript.has_profile(cid):
			continue
		await _reset(cid, 0.0)
		Input.action_press("throttle")
		await _frames(40)
		var front_torque := absf(_car.wheels[0]._drive_torque) + absf(_car.wheels[1]._drive_torque)
		var rear_torque := absf(_car.wheels[2]._drive_torque) + absf(_car.wheels[3]._drive_torque)
		var total := front_torque + rear_torque
		var frac := front_torque / total if total > 0.001 else 0.0
		var speed_now := _car.speed_kmh
		Input.action_release("throttle")
		print("ARAC_SPLIT id=%s speed=%.1f km/h front_torque=%.1f Nm rear_torque=%.1f Nm front_share_measured=%.3f expected=%.2f" % [cid, speed_now, front_torque, rear_torque, frac, _car.drive_front_share])
		if cid == "apex_v10" or cid == "vortex_gt3":
			if front_torque > 0.1:
				_fail("%s RWD sends torque to front axle: %.2f" % [cid, front_torque])
			if rear_torque <= 10.0:
				_fail("%s rear torque missing" % cid)
		else:
			if absf(frac - _car.drive_front_share) > 0.03 or front_torque < 50.0:
				_fail("%s AWD front share measured %.3f expected %.2f" % [cid, frac, _car.drive_front_share])
		await _frames(10)


func _test_steer_and_live_switch() -> void:
	await _reset("apex_v10", 0.0)
	Input.action_press("throttle")
	await _frames(150)
	var rigs: Array[Node3D] = _car.visual.get_wheel_rigs()
	var spin_before: float = rigs[0].get_node("Spin").rotation.x
	var spin_before_r: float = rigs[2].get_node("Spin").rotation.x
	Input.action_press("steer_left")
	await _frames(40)
	var steer_fl := rad_to_deg(rigs[0].rotation.y)
	var steer_fr := rad_to_deg(rigs[1].rotation.y)
	var steer_rl := rad_to_deg(rigs[2].rotation.y)
	var spin_after: float = rigs[0].get_node("Spin").rotation.x
	var spin_after_r: float = rigs[2].get_node("Spin").rotation.x
	var speed_before_switch := _car.speed_kmh
	print("ARAC_STEER apex speed=%.1f km/h steer_FL=%.1f deg steer_FR=%.1f deg steer_RL=%.1f deg spin_delta_FL=%.2f rad spin_delta_RL=%.2f rad rig_positions=%s,%s,%s,%s" % [
		speed_before_switch, steer_fl, steer_fr, steer_rl, absf(spin_after - spin_before), absf(spin_after_r - spin_before_r),
		str(rigs[0].position.snapped(Vector3.ONE * 0.001)), str(rigs[1].position.snapped(Vector3.ONE * 0.001)),
		str(rigs[2].position.snapped(Vector3.ONE * 0.001)), str(rigs[3].position.snapped(Vector3.ONE * 0.001))])
	if absf(steer_fl) < 3.0 or absf(steer_fr) < 3.0:
		_fail("front wheels not steering (%.1f, %.1f deg)" % [steer_fl, steer_fr])
	if absf(steer_rl) > 0.01:
		_fail("rear wheel steered: %.2f deg" % steer_rl)
	if absf(spin_after - spin_before) < 1.0 or absf(spin_after_r - spin_before_r) < 1.0:
		_fail("wheels not spinning")
	# Live switch while at speed: state must reset cleanly, visuals swap, old nodes freed.
	Input.action_release("steer_left")
	_car.apply_car_config("monza_lmh")
	await _frames(4)
	var new_rigs: Array[Node3D] = _car.visual.get_wheel_rigs()
	var finite := _check_finite_all("monza_lmh_live")
	var spd := _car.speed_kmh
	print("ARAC_LIVE_SWITCH apex@%.1f -> monza_lmh: speed_after=%.2f km/h rpm=%.0f gear=%d current=%s visual=%s children=%d rigs=%d finite=%s rig_positions=%s,%s,%s,%s" % [
		speed_before_switch, spd, _car.rpm, _car.gear, _car.current_car_id, _car.visual.get_current_car_id(),
		_car.visual.get_child_count(), new_rigs.size(), str(finite),
		str(new_rigs[0].position.snapped(Vector3.ONE * 0.001)), str(new_rigs[1].position.snapped(Vector3.ONE * 0.001)),
		str(new_rigs[2].position.snapped(Vector3.ONE * 0.001)), str(new_rigs[3].position.snapped(Vector3.ONE * 0.001))])
	if spd > 2.0 or spd > speed_before_switch * 0.1 + 0.5:
		_fail("live switch did not reset speed (%.2f km/h)" % spd)
	if not finite or _car.visual.get_child_count() != 5:
		_fail("live switch state invalid")
	# switch back to legacy GTP and verify old visual returns intact
	_car.apply_car_config("flyby_gtp")
	await _frames(3)
	print("ARAC_SWITCH_BACK gtp legacy=%s children=%d rigs=%d body_lift=%.4f" % [str(_car.visual.is_using_legacy_model()), _car.visual.get_child_count(), _car.visual.get_wheel_rigs().size(), _car.static_body_lift])
	if not _car.visual.is_using_legacy_model() or _car.visual.get_child_count() != 5:
		_fail("switch back to flyby_gtp failed")


func _test_accel(cid: String) -> void:
	await _reset(cid, 0.0)
	var root_y: float = _car.global_position.y
	var contacts := 0
	for w in _car.wheels:
		if w.contact:
			contacts += 1
	var t0 := 0.0
	var t100 := -1.0
	var t200 := -1.0
	var top := 0.0
	var gears := {}
	var max_rpm := 0.0
	var max_rpm_gear := 1
	var max_dev := 0.0
	var bad := false
	var start_pos := _car.global_position
	var prev_top := 0.0
	var stall_checks := 0
	var top_time := 0.0
	Input.action_press("throttle")
	var max_frames := 120 * 75
	for f in range(max_frames):
		await get_tree().physics_frame
		t0 += _dt
		var v := _car.speed_kmh
		if not is_finite(v) or not is_finite(_car.rpm) or not is_finite(_car.global_position.x) or not is_finite(_car.global_position.y):
			bad = true
			break
		if t100 < 0.0 and v >= 100.0:
			t100 = t0
		if t200 < 0.0 and v >= 200.0:
			t200 = t0
		if v > top:
			top = v
			top_time = t0
		if _car.rpm > max_rpm:
			max_rpm = _car.rpm
			max_rpm_gear = _car.gear
		gears[_car.gear] = true
		var lateral := absf((_car.global_position - start_pos).dot(Vector3.RIGHT))
		max_dev = maxf(max_dev, lateral)
		if f > 240 and f % 240 == 0:
			if v - prev_top < 0.20:
				stall_checks += 1
				if stall_checks >= 3:
					break
			else:
				stall_checks = 0
			prev_top = v
	Input.action_release("throttle")
	var gear_keys: Array = gears.keys()
	gear_keys.sort()
	print("ARAC_ACCEL id=%s 0_100=%.2fs 0_200=%.2fs top_speed=%.1f_kmh@%.1fs gears=%s max_rpm=%.0f@gear%d lateral_dev=%.2fm contacts_at_rest=%d/4 root_y=%.3f root_static_expected=%.3f bad=%s" % [
		cid, t100, t200, top, top_time, str(gear_keys), max_rpm, max_rpm_gear, max_dev, contacts, root_y, _car.static_root_height, str(bad)])
	if bad:
		_fail("%s non-finite state during acceleration" % cid)
	if contacts < 4:
		_fail("%s only %d/4 wheels on ground at rest" % [cid, contacts])
	if t100 < 0.0 or t100 > 8.0:
		_fail("%s 0-100 out of range: %.2f" % [cid, t100])
	if top < 250.0:
		_fail("%s top speed too low: %.1f km/h" % [cid, top])
	var expected_top: Array = ProfilesScript.gear_top_speeds_kmh(ProfilesScript.physics(cid))
	var top_gear_idx := _car.GEAR_RATIOS.size() - 1
	if not gears.has(top_gear_idx + 1):
		_fail("%s never used top gear %d" % [cid, top_gear_idx + 1])
	if top > float(expected_top[top_gear_idx]) + 3.0:
		_fail("%s top speed %.1f exceeds theoretical gear top %.1f" % [cid, top, float(expected_top[top_gear_idx])])
	await _frames(10)
