extends Node
## Headless static-audit measurements for the remaining track findings.
## Run: godot --headless --path . res://tests/track_audit.tscn
## Read-only: loads the real main scene and measures generated geometry/colliders.

func _ready() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	add_child(m)
	await get_tree().process_frame
	await get_tree().physics_frame
	var tr = m._track
	print("AUDIT centerline_samples=", tr.centerline.size(), " track_length=", snappedf(tr.track_length, 0.1))
	_audit_sponsor_signs(tr)
	_audit_tire_wall(tr)
	_audit_wall_folding(tr)
	_audit_mesh_normals(tr)
	get_tree().quit(0)


func _nearest_tangent(tr, pos: Vector3) -> Vector3:
	var idx: int = tr._index_near(pos)
	return tr.tangents[idx].normalized()


func _audit_sponsor_signs(tr) -> void:
	var sponsors: Array = []
	var all_labels := 0
	for n in tr.find_children("*", "Label3D", true, false):
		all_labels += 1
		var lbl := n as Label3D
		var parent := lbl.get_parent() as Node3D
		if parent == null:
			continue
		var mesh_children := 0
		for c in parent.get_children():
			if c is MeshInstance3D:
				mesh_children += 1
		# Sponsor boards have 4 boxes (2 panel layers + 2 posts) and a label at z=+0.16.
		if mesh_children == 4 and lbl.position.is_equal_approx(Vector3(0, 1.95, 0.16)):
			var face := lbl.global_transform.basis.z.normalized()
			var fwd := _nearest_tangent(tr, parent.global_position)
			sponsors.append({
				"text": lbl.text, "pos": parent.global_position.snapped(Vector3.ONE * 0.1),
				"face": face.snapped(Vector3.ONE * 0.01), "tangent": fwd.snapped(Vector3.ONE * 0.01),
				"dot_face_tangent": snappedf(face.dot(fwd), 0.001),
			})
	print("AUDIT labels_total=", all_labels, " sponsor_boards=", sponsors.size())
	print("AUDIT label3d_default_double_sided=", Label3D.new().double_sided, " (true ise arka yuzden ayna yazi gorunur)")
	var bad := 0
	for s in sponsors:
		if float(s["dot_face_tangent"]) > 0.0:
			bad += 1
	print("AUDIT sponsor_facing_along_forward=", bad, "/", sponsors.size())
	for s in sponsors.slice(0, 12):
		print("  SPONSOR ", s)
	# Marshal huts have no label; inspect all direct children with the 2.2x2.0x1.8 box.
	var huts: Array = []
	for c in tr.get_children():
		if not (c is Node3D) or c is MeshInstance3D:
			continue
		var found := false
		for gc in c.get_children():
			if gc is MeshInstance3D and gc.mesh is BoxMesh and (gc.mesh as BoxMesh).size.is_equal_approx(Vector3(2.2, 2.0, 1.8)):
				found = true
		if found:
			var node3 := c as Node3D
			var face := node3.global_transform.basis.z.normalized()
			var fwd := _nearest_tangent(tr, node3.global_position)
			huts.append({"pos": node3.global_position.snapped(Vector3.ONE * 0.1), "yaw_deg": snappedf(rad_to_deg(node3.rotation.y), 0.1), "dot_forward": snappedf(face.dot(fwd), 0.001)})
	print("AUDIT marshal_huts=", huts.size())
	for h in huts:
		print("  MARSHAL ", h)


func _audit_tire_wall(tr) -> void:
	var body: Node = tr.get_node_or_null("EscapeTireWall")
	if body == null:
		print("AUDIT EscapeTireWall NOT FOUND")
		return
	var visuals: Array = []
	var colliders: Array = []
	for c in body.get_children():
		if c is MeshInstance3D:
			visuals.append((c as MeshInstance3D).position)
		elif c is CollisionShape3D:
			var cs := c as CollisionShape3D
			colliders.append({"pos": cs.position, "radius": (cs.shape as CylinderShape3D).radius, "height": (cs.shape as CylinderShape3D).height})
	print("AUDIT tirewall visuals=", visuals.size(), " colliders=", colliders.size(), " coverage_ratio=", snappedf(float(colliders.size()) / maxf(1.0, float(visuals.size())), 0.001))
	var gaps: Array = []
	for i in range(1, visuals.size()):
		gaps.append(visuals[i].distance_to(visuals[i - 1]))
	var min_gap := 1e9
	var max_gap := 0.0
	var sum_gap := 0.0
	for g in gaps:
		min_gap = minf(min_gap, float(g))
		max_gap = maxf(max_gap, float(g))
		sum_gap += float(g)
	print("AUDIT tirewall_visual_spacing min=", snappedf(min_gap, 0.001), " mean=", snappedf(sum_gap / maxf(1.0, float(gaps.size())), 0.001), " max=", snappedf(max_gap, 0.001))
	for i in range(colliders.size()):
		var cr: Dictionary = colliders[i]
		# find which visual entry this collider equals
		var vi := -1
		for k in visuals.size():
			if (visuals[k] as Vector3).is_equal_approx(cr["pos"]):
				vi = k
				break
		if i < 6 or vi < 0:
			print("  TIRE_COLLIDER idx=", i, " visual_idx=", vi, " pos=", (cr["pos"] as Vector3).snapped(Vector3.ONE * 0.01), " r=", cr["radius"])
	var uncovered_visuals := 0
	var odd_visuals := 0
	var even_visuals := 0
	var worst := 0.0
	var worst_pos := Vector3.ZERO
	for k in visuals.size():
		var vp: Vector3 = visuals[k]
		var nearest := 1e9
		for cr in colliders:
			var d: float = Vector2(vp.x - (cr["pos"] as Vector3).x, vp.z - (cr["pos"] as Vector3).z).length()
			if d < nearest:
				nearest = d
		if k % 2 == 0:
			even_visuals += 1
		else:
			odd_visuals += 1
		if nearest > 0.05:
			uncovered_visuals += 1
			if nearest > worst:
				worst = nearest
				worst_pos = vp
	print("AUDIT tirewall_visuals_without_own_collider=", uncovered_visuals, " (even=", even_visuals, ", odd=", odd_visuals, ") worst_offset=", snappedf(worst, 0.001), " m at ", worst_pos.snapped(Vector3.ONE * 0.01))
	print("AUDIT tirewall_first=", (visuals[0] as Vector3).snapped(Vector3.ONE * 0.01), " last=", (visuals[visuals.size() - 1] as Vector3).snapped(Vector3.ONE * 0.01))
	# Collider gap along the wall: chord between adjacent colliders vs 2*radius.
	var cgap_min := 1e9
	var cgap_max := 0.0
	for i in range(1, colliders.size()):
		var d2: float = (colliders[i]["pos"] as Vector3).distance_to(colliders[i - 1]["pos"])
		cgap_min = minf(cgap_min, d2)
		cgap_max = maxf(cgap_max, d2)
	print("AUDIT tirewall_collider_spacing min=", snappedf(cgap_min, 0.001), " max=", snappedf(cgap_max, 0.001), " collider_radius=", colliders[0]["radius"], " (diameter=", snappedf(2.0 * float(colliders[0]["radius"]), 0.001), ")")


func _audit_wall_folding(tr) -> void:
	var n: int = tr.centerline.size()
	var folded_total := 0
	var cusp_total := 0
	for side in [-1.0, 1.0]:
		var valid := PackedByteArray()
		valid.resize(n)
		var pts: Array = []
		pts.resize(n)
		var radii: Array = []
		radii.resize(n)
		for i in n:
			var p: Vector3 = tr.centerline[i]
			var ok := true
			if side < 0.0 and (tr._is_main_straight_index(i) or tr._is_t1_escape_wall_gap(i)):
				ok = false
			if side > 0.0 and tr._is_main_straight_index(i):
				# right side walls on main straight are not skipped; only left side main straight is skipped in _build_walls
				ok = true
			valid[i] = 1 if ok else 0
			var extra: float = tr._roggia_apron_extra(i) if side > 0.0 else 0.0
			var off: float = tr.HALF_WIDTH + tr.RUNOFF_WIDTH + extra
			pts[i] = p + tr.right_vectors[i] * side * off
			# Signed radius from tangent change over +-2 samples.
			var a: Vector3 = tr.tangents[(i - 2 + n) % n]
			var b: Vector3 = tr.tangents[(i + 2) % n]
			var cross_y: float = a.x * b.z - a.z * b.x
			var dot: float = clampf(a.x * b.x + a.z * b.z, -1.0, 1.0)
			var dtheta: float = atan2(cross_y, dot)
			var ds: float = 2.0 * tr.SAMPLE_SPACING
			radii[i] = 1e9 if absf(dtheta) < 1e-6 else ds / absf(dtheta)
		var folded_segs: Array = []
		var cusps: Array = []
		for i in n:
			if valid[i] == 0:
				continue
			var j: int = (i + 1) % n
			if valid[j] == 0:
				continue
			var dseg: Vector3 = (pts[j] as Vector3) - (pts[i] as Vector3)
			var cseg: Vector3 = tr.centerline[j] - tr.centerline[i]
			var d_dot: float = dseg.dot(cseg)
			if d_dot <= 0.0:
				folded_segs.append(i)
			if float(radii[i]) < tr.HALF_WIDTH + tr.RUNOFF_WIDTH + (tr._roggia_apron_extra(i) if side > 0.0 else 0.0):
				cusps.append(i)
		folded_total += folded_segs.size()
		cusp_total += cusps.size()
		print("AUDIT wall side=", side, " inner_face_offset=15.8+extra folded_segments=", folded_segs.size(), " cusp_indices(radius<offset)=", cusps.size())
		# group folded indices into ranges
		if not folded_segs.is_empty():
			var ranges: Array = []
			var start: int = folded_segs[0]
			var prev: int = folded_segs[0]
			for k in range(1, folded_segs.size()):
				var v: int = folded_segs[k]
				if v == prev + 1 or (prev == n - 1 and v == 0):
					prev = v
				else:
					ranges.append([start, prev])
					start = v
					prev = v
			ranges.append([start, prev])
			for r in ranges.slice(0, 14):
				var i0: int = r[0]
				var i1: int = r[1]
				var mid: int = i0 + ((i1 - i0 + n) % n) / 2
				mid = mid % n
				var cp: Vector3 = tr.centerline[mid]
				var segdir: Vector3 = ((pts[(i0 + 1) % n] as Vector3) - (pts[i0] as Vector3))
				var cdir: Vector3 = tr.centerline[(i0 + 1) % n] - tr.centerline[i0]
				print("  WALL_FOLD side=", side, " range=", i0, "..", i1, " n=", (i1 - i0 + n) % n + 1, " mid_i=", mid, " pos=", cp.snapped(Vector3.ONE * 0.1), " center_radius=", snappedf(tr._radius_at(mid), 0.01), " signed_radius=", snappedf(float(radii[mid]), 0.01), " seg_dot=", snappedf(segdir.dot(cdir) / maxf(1e-9, cdir.length_squared()), 0.001))
	print("AUDIT wall_fold_totals folded_segments=", folded_total, " cusp_indices=", cusp_total)
	# Minimum radius across the lap and where.
	var min_r := 1e9
	var min_i := -1
	var below16 := 0
	var below12 := 0
	for i in n:
		var r: float = tr._radius_at(i)
		if r < min_r:
			min_r = r
			min_i = i
		if r < 16.25:
			below16 += 1
		if r < 12.0:
			below12 += 1
	print("AUDIT centerline_radius min=", snappedf(min_r, 0.01), " at idx=", min_i, " pos=", tr.centerline[min_i].snapped(Vector3.ONE * 0.1), " indices_below_16.25=", below16, " below_12=", below12)


func _audit_mesh_normals(tr) -> void:
	print("AUDIT mesh_normals (direct MeshInstance3D children of Track):")
	for c in tr.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var mesh := mi.mesh
		if not (mesh is ArrayMesh):
			continue
		var count := mesh.get_surface_count()
		for s in count:
			var fmt: int = mesh.surface_get_format(s)
			var has_norm: bool = (fmt & Mesh.ARRAY_FORMAT_NORMAL) != 0
			var arrays := mesh.surface_get_arrays(s)
			var normals = arrays[Mesh.ARRAY_NORMAL]
			var verts = arrays[Mesh.ARRAY_VERTEX]
			var ncount: int = 0 if normals == null else normals.size()
			var vcount: int = 0 if verts == null else verts.size()
			var zeros := 0
			var down := 0
			if normals != null:
				for nrm in normals:
					if (nrm as Vector3).length_squared() < 0.01:
						zeros += 1
					if (nrm as Vector3).y < 0.0:
						down += 1
			print("  MESH ", mi.name, " surface=", s, " format=", fmt, " has_normal_flag=", has_norm, " vertices=", vcount, " normals=", ncount, " zero_normals=", zeros, " downward_normals=", down, " material=", mi.material_override.get_class() if mi.material_override else "null")
