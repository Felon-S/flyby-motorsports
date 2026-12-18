extends Node
## Diagnostic probe: full throttle in a straight line to inspect engine/tire forces.
## Run: godot_run_headless(project_path=wt, scene="tests/vehicle_force_probe.tscn")

func _ready() -> void:
	Engine.time_scale = 1.0
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().process_frame
	var car: PrototypeCar = m._car
	m._start_session()
	for i in 40:
		await get_tree().physics_frame
	m._begin_race()
	Input.action_press("throttle", 1.0)
	var t := 0.0
	var log_t := -1.0
	for i in 1020:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		if t - log_t >= 0.5:
			log_t = t
			var wl: PrototypeCar.WheelState = car.wheels[2]
			var wr: PrototypeCar.WheelState = car.wheels[3]
			var wf: PrototypeCar.WheelState = car.wheels[0]
			print("FPROBE t=%.2f v=%.1f km/h gear=%d rpm=%.0f thr=%.2f tc=%s/%.2f engT=%.1f drvT=%.1f/%.1f om=%.1f/%.1f fx=%.0f/%.0f load=%.0f/%.0f sr=%.3f/%.3f surf=%s/%s front_om=%.1f loadF=%.0f df=%.0f drag=%.0f acc=%.2f long=%.2f" % [
				t, car.speed_kmh, car.gear, car.rpm, car.throttle_input, str(car.tc_active), car._tc_state, car._engine_torque, wl._drive_torque, wr._drive_torque, wl.omega, wr.omega, wl.fx, wr.fx, wl.load, wr.load, wl.slip_ratio, wr.slip_ratio, wl.surface_name, wr.surface_name, wf.omega, wf.load, car.downforce_front + car.downforce_rear, car.drag_force, (car.linear_velocity - car._prev_velocity).dot(-car.global_basis.z) / dt, car.long_accel])
	Input.action_release("throttle")
	get_tree().quit(0)
