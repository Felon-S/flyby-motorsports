extends Node
## Headless QA probe for Flyby Motorsports (not part of the shipped game).
## Run: godot --headless --path . res://tests/qa_probe.tscn
## Loads the real main scene, then measures the track collision surfaces from
## above, the car's collision mask and the suspension landing behaviour.

var _failed := false


func _ready() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	add_child(m)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

	_probe_track_surfaces(m)
	_probe_car_mask(m)
	await _probe_driving_line(m)
	await _probe_landing(m)

	if _failed:
		print("QA_PROBE FAIL")
		get_tree().quit(1)
	else:
		print("QA_PROBE PASS")
		get_tree().quit(0)


func _cast(m: Node, x: float, z: float) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 30.0, z), Vector3(x, -8.0, z), 1)
	return space.intersect_ray(q)


func _surface_of(hit: Dictionary) -> String:
	if hit.is_empty():
		return "none"
	var col: Object = hit.get("collider")
	if col and col.has_meta("surface_type"):
		return String(col.get_meta("surface_type"))
	return "nomata"


func _probe_track_surfaces(m: Node) -> void:
	var tr = m._track
	var n: int = tr.centerline.size()
	var counts := {}
	var bad: Array = []
	var zmin := 1.0e9
	var zmax := -1.0e9
	for i in range(n):
		var s: Vector3 = tr.centerline[i]
		var r: Vector3 = tr.right_vectors[i]
		for off in [-4.0, -2.5, 0.0, 2.5, 4.0]:
			var px: float = s.x + r.x * float(off)
			var pz: float = s.z + r.z * float(off)
			var hit := _cast(m, px, pz)
			var surf := _surface_of(hit)
			var key := "%s@%s" % [surf, str(off)]
			counts[key] = int(counts.get(key, 0)) + 1
			if (surf == "escape_asphalt" or surf == "grass" or surf == "gravel" or surf == "kerb") and absf(float(off)) <= 4.0:
				if surf == "escape_asphalt" and absf(float(off)) <= 2.5:
					var cname := "?"
					var col_obj: Object = hit.get("collider")
					if col_obj is Node:
						cname = String((col_obj as Node).name)
					bad.append([i, snappedf(s.z, 0.1), float(off), surf, snappedf(hit.get("position", Vector3.ZERO).y, 0.001), cname])
	print("QA_TRACK counts=", counts)
	print("QA_TRACK escape_over_road_count=", bad.size())
	print("QA_TRACK escape_over_road_first=", bad.slice(0, 24))
	# Centerline-only summary for the T1 braking / entry zone.
	var center_bad_t1: Array = []
	for item in bad:
		if absf(float(item[2])) <= 0.01 and float(item[1]) < -700.0 and float(item[1]) > -930.0:
			center_bad_t1.append(item)
	print("QA_TRACK t1_center_bad=", center_bad_t1.slice(0, 20), " count=", center_bad_t1.size())
	# Sanity check: the escape road must still be the visible/top surface along
	# its own slalom section, otherwise the "chicane cut" rule would be dead.
	var esc_top := 0
	var esc_rows := 0
	for k in range(0, tr._escape_centerline.size()):
		var ep: Vector3 = tr._escape_centerline[k]
		if ep.z < -780.0 and ep.z > -850.0:
			esc_rows += 1
			var eh := _cast(m, ep.x, ep.z)
			if _surface_of(eh) == "escape_asphalt":
				esc_top += 1
	print("QA_TRACK escape_own_rows_top=", esc_top, "/", esc_rows)
	if bad.size() > 0:
		_failed = true
	if esc_top < int(esc_rows * 0.8):
		print("QA_TRACK FAIL: escape road no longer visible on its own section")
		_failed = true


func _probe_car_mask(m: Node) -> void:
	var mask: int = m._car.collision_mask
	print("QA_MASK car_collision_mask=", mask, " boards_layer=4 collide=", (mask & 4) != 0)
	if (mask & 4) == 0:
		_failed = true


func _probe_driving_line(m: Node) -> void:
	# Drive the real car model along the whole racing line, in three lanes
	# (left edge of the ideal line, centre, right), and check what surface each
	# of its four tyre rays sees. This catches colliders that a single vertical
	# probe misses (e.g. T1 escape asphalt covering the normal line).
	var tr = m._track
	var car = m._car
	m._start_session()
	m._begin_race()
	m.race_active = false
	await get_tree().physics_frame
	var n: int = tr.centerline.size()
	var bad: Array = []
	var no_contact: Array = []
	var lanes := [-2.0, 0.0, 2.0]
	var tested := 0
	var step := 3
	for i in range(0, n, step):
		var s: Vector3 = tr.centerline[i]
		var t: Vector3 = tr.tangents[i]
		var r: Vector3 = tr.right_vectors[i]
		var fwd := Vector3(t.x, 0.0, t.z).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		for off in lanes:
			var p: Vector3 = s + r * float(off)
			var xf := Transform3D(Basis(right, Vector3.UP, -fwd), Vector3(p.x, s.y + 0.64, p.z))
			car.place_at(xf)
			m._track_index = i
			await get_tree().physics_frame
			await get_tree().physics_frame
			tested += 1
			for wi in range(car.wheels.size()):
				var w = car.wheels[wi]
				if not w.contact:
					if no_contact.size() < 24:
						no_contact.append([i, snappedf(s.z, 0.1), float(off), wi])
					continue
				if w.surface_name != "asphalt" and w.surface_name != "kerb":
					if bad.size() < 40:
						bad.append([i, snappedf(s.z, 0.1), float(off), wi, w.surface_name])
	print("QA_LINE placements=", tested, " lanes=", lanes, " step=", step, " bad_wheel_contacts=", bad.size(), " no_contact=", no_contact.size())
	print("QA_LINE bad_first=", bad.slice(0, 20))
	print("QA_LINE nocontact_first=", no_contact.slice(0, 12))
	if not bad.is_empty() or not no_contact.is_empty():
		print("QA_LINE FAIL")
		_failed = true
	else:
		print("QA_LINE OK: full lap, all four tyres on asphalt/kerb in every sampled pose")


func _probe_landing(m: Node) -> void:
	var car = m._car
	m._start_session()
	m._begin_race()
	await get_tree().physics_frame
	var xf: Transform3D = m._track.get_spawn_transform()
	# 0.5 m drop: realistic kerb/crest hop. Before the suspension fix the
	# synthetic droop on re-contact alone produced a ~37x static-load spike.
	xf.origin.y += 0.5
	car.place_at(xf)
	var max_load := 0.0
	var max_force := 0.0
	var frames_air := 0
	var landed_frame := -1
	for f in range(0, 360):
		await get_tree().physics_frame
		var contacts := 0
		for w in car.wheels:
			if w.contact:
				contacts += 1
			if w.load > max_load:
				max_load = w.load
			if w.spring_force > max_force:
				max_force = w.spring_force
		if contacts == 0:
			frames_air += 1
		elif landed_frame < 0 and frames_air > 3:
			landed_frame = f
	# Static reference load: total weight ≈ mass * g distributed over four wheels.
	var static_load: float = float(car.mass) * 9.81 / 4.0
	print("QA_LANDING frames_air=", frames_air, " landed_frame=", landed_frame, " max_wheel_load_N=", snappedf(max_load, 1.0), " max_spring_force_N=", snappedf(max_force, 1.0), " static_avg_N=", snappedf(static_load, 1.0), " peak_ratio=", snappedf(max_load / static_load, 0.01))
	# A healthy re-contact should not exceed a few times the static corner load.
	if max_load > static_load * 10.0:
		print("QA_LANDING FAIL: landing impulse too high")
		_failed = true
	else:
		print("QA_LANDING OK")
