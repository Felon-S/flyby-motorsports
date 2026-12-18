extends Node
## Real main-scene integration probe for every unlocked catalogue car (headless).
## Run: godot_run_headless scene=tests/qa_araclar_sahne_probe.tscn
## For each car: apply via the same path as the UI (main._apply_car_config) →
## _start_session() → _begin_race() → full throttle on the real Monza start straight.
## Verifies visual/physics wheel linkage on the real track and finite telemetry.

var _failed := false


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 16
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var m: Node = main_scene.instantiate()
	add_child(m)
	await _frames(8)
	await get_tree().process_frame
	for car in CarCatalog.get_cars():
		if not bool(car.get("unlocked", false)):
			print("ARAC_SAHNE %s kilitli (atlandı)" % String(car["id"]))
			continue
		var cid := String(car["id"])
		Input.action_release("throttle")
		Input.action_release("brake")
		get_tree().paused = false
		m._apply_car_config(cid)
		m._start_session()
		m._begin_race()
		await _frames(30)
		var car_node: PrototypeCar = m._car
		var contacts0 := 0
		for w in car_node.wheels:
			if w.contact:
				contacts0 += 1
		var start_pos := car_node.global_position
		var spin_start: float = car_node.wheels[0].rig.get_node("Spin").rotation.x
		Input.action_press("throttle")
		var bad := false
		var max_gear := 1
		var max_speed := 0.0
		for f in 360:
			await get_tree().physics_frame
			if not is_finite(car_node.speed_kmh) or not is_finite(car_node.rpm) or not is_finite(car_node.global_position.x) or not is_finite(car_node.global_position.y):
				bad = true
				break
			max_speed = maxf(max_speed, car_node.speed_kmh)
			max_gear = maxi(max_gear, car_node.gear)
		Input.action_release("throttle")
		var contacts1 := 0
		for w in car_node.wheels:
			if w.contact:
				contacts1 += 1
		var dist := start_pos.distance_to(car_node.global_position)
		var spin_delta: float = absf(car_node.wheels[0].rig.get_node("Spin").rotation.x - spin_start)
		var vis_id: String = car_node.visual.get_current_car_id()
		var rigs_ok := true
		for i in 4:
			var rig: Node3D = car_node.wheels[i].rig
			if rig == null or not is_instance_valid(rig) or rig != car_node.visual.get_wheel_rigs()[i]:
				rigs_ok = false
		# rig should stay close to the physics attach point (suspension travel included)
		var rig_err := 0.0
		for i in 4:
			var w: PrototypeCar.WheelState = car_node.wheels[i]
			var expected := Vector3(w.attach_local.x, w.attach_local.y - w.current_length, w.attach_local.z + car_node.visual.get_arch_offset(i))
			rig_err = maxf(rig_err, w.rig.position.distance_to(expected))
		print("ARAC_SAHNE id=%s profile=%s visual=%s legacy=%s contacts_start=%d/4 contacts_end=%d/4 speed_after_3s=%.1f km/h max_speed=%.1f km/h gear=%d max_gear=%d rpm=%.0f dist=%.1fm wheel_spin=%.2f rad rig_link_ok=%s rig_err=%.4fm mass=%.0fkg drive=%s finite=%s" % [
			cid, car_node.current_car_id, vis_id, str(car_node.visual.is_using_legacy_model()), contacts0, contacts1,
			car_node.speed_kmh, max_speed, car_node.gear, max_gear, car_node.rpm, dist, spin_delta, str(rigs_ok), rig_err,
			car_node.mass_kg, car_node.get_drive_type(), str(not bad)])
		if bad or contacts0 < 3 or dist < 30.0 or max_speed < 70.0 or max_gear < 2 or not rigs_ok or rig_err > 0.02:
			_failed = true
			print("ARAC_SAHNE_FAIL id=%s" % cid)
		if cid != "flyby_gtp":
			if vis_id != cid or car_node.visual.is_using_legacy_model():
				_failed = true
				print("ARAC_SAHNE_FAIL id=%s wrong visual %s" % [cid, vis_id])
	Input.action_release("throttle")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 120
	if _failed:
		print("ARACLAR_SAHNE_PROBE FAIL")
		get_tree().quit(1)
	else:
		print("ARACLAR_SAHNE_PROBE PASS")
		get_tree().quit(0)
