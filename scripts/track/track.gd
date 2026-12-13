class_name RaceTrack
extends Node3D
## Monza-inspired 5.6 km circuit with a full pit lane, garages, grandstands,
## gravel traps, sponsor boards, floodlights and scenery.
##
## Everything is generated from one closed centerline so lap timing, respawn,
## the minimap, pit detection and future AI all share the same data.

# Base layout (metres, before LAYOUT_SCALE). The start line is at (0, 0) and
# the first straight heads north (-Z). Rettifilo, Curva Grande, Lesmo, Ascari
# and Parabolica are approximated with Catmull-Rom control points.
const CONTROL_POINTS_2D := [
	Vector2(0, 0), Vector2(0, -120), Vector2(0, -380), Vector2(0, -620),
	Vector2(0, -820),
	Vector2(14, -870), Vector2(48, -900), Vector2(88, -892), Vector2(120, -858),
	Vector2(165, -800), Vector2(210, -720), Vector2(245, -630), Vector2(265, -530),
	Vector2(268, -430),
	Vector2(300, -370), Vector2(345, -320), Vector2(360, -260), Vector2(345, -205),
	Vector2(370, -150), Vector2(405, -105), Vector2(410, -50), Vector2(385, 0),
	Vector2(395, 80), Vector2(405, 160),
	Vector2(390, 240), Vector2(360, 285), Vector2(385, 330), Vector2(420, 365),
	Vector2(450, 460), Vector2(480, 570), Vector2(500, 680),
	Vector2(485, 765), Vector2(430, 835), Vector2(345, 875), Vector2(250, 880),
	Vector2(160, 850), Vector2(85, 790), Vector2(35, 710), Vector2(10, 620),
	Vector2(0, 530), Vector2(0, 430),
]

const LAYOUT_SCALE := 1.382
const HALF_WIDTH := 6.5
const RUNOFF_WIDTH := 10.0
const WALL_THICKNESS := 0.45
const SAMPLE_SPACING := 2.0
const UP := Vector3.UP

# Pit lane (west/inboard side of the main straight).
const PIT_LANE_OFFSET := 12.0
const PIT_LANE_HALF := 4.5
const PIT_WALL_OFFSET := 7.35
const PIT_Z_ENTRY := 420.0
const PIT_Z_EXIT := -780.0
const PIT_BOX_Z: Array[float] = [-70.0, -150.0, -230.0]
const PIT_BOX_HALF_Z := 6.0
const PIT_GARAGE_X := -22.6

const RECORD_STAND_SCENE: PackedScene = preload("res://assets/models/kenney/grandstand.glb")
const GARAGE_SCENE: PackedScene = preload("res://assets/models/kenney/pit_garage.glb")
const GANTRY_SCENE: PackedScene = preload("res://assets/models/kenney/start_gantry.glb")
const TIRE_WALL_SCENE: PackedScene = preload("res://assets/models/kenney/tire_barrier.glb")
const FENCE_SCENE: PackedScene = preload("res://assets/models/kenney/catch_fence.glb")

var centerline := PackedVector3Array()
var tangents := PackedVector3Array()
var right_vectors := PackedVector3Array()
var road_normals := PackedVector3Array()
var cumulative_distance := PackedFloat32Array()
var track_length := 0.0
var start_index := 0

var pit_centerline := PackedVector3Array()
var pit_start_index := 0
var pit_end_index := 0

var _asphalt_tex: ImageTexture
var _grass_tex: ImageTexture
var _gravel_tex: ImageTexture
var _road_material: StandardMaterial3D
var _grass_material: StandardMaterial3D
var _gravel_material: StandardMaterial3D
var _pit_material: StandardMaterial3D
var _wall_material: StandardMaterial3D
var _kerb_material: StandardMaterial3D
var _start_line_material: StandardMaterial3D
var _start_light_materials: Array[StandardMaterial3D] = []
var _start_light_meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	_build_centerline()
	_build_pit_path()
	_build_materials()
	_build_road()
	_build_runoff()
	_build_kerbs()
	_build_walls()
	_build_pit_lane()
	_build_paddock()
	_build_start_line()
	_build_terrain()
	_build_scenery()
	_build_gantry()
	print("TRACK: Monza %.0f m | %d samples | pit %d..%d | start %s" % [
		track_length, centerline.size(), pit_start_index, pit_end_index,
		str(centerline[start_index].snapped(Vector3.ONE))])


# ---------------------------------------------------------------------------
# Centerline
# ---------------------------------------------------------------------------
func _build_centerline() -> void:
	var scaled: Array = []
	for p: Vector2 in CONTROL_POINTS_2D:
		scaled.append(p * LAYOUT_SCALE)
	var raw := _catmull_rom_closed(scaled, 42)
	var pts := _resample_closed(raw, SAMPLE_SPACING)
	pts = _smooth_closed(pts, 2)
	var n := pts.size()
	centerline.resize(n)
	tangents.resize(n)
	right_vectors.resize(n)
	road_normals.resize(n)
	cumulative_distance.resize(n)

	for i in n:
		var t := float(i) / float(n)
		var elevation := 2.6 * (1.0 - cos(TAU * t)) + 0.8 * sin(TAU * 2.0 * t)
		centerline[i] = Vector3(pts[i].x, elevation, pts[i].y)

	track_length = 0.0
	for i in n:
		var next := centerline[(i + 1) % n]
		var tangent := (next - centerline[(i - 1 + n) % n]).normalized()
		tangents[i] = tangent
		var right := tangent.cross(UP).normalized()
		right_vectors[i] = right
		road_normals[i] = right.cross(tangent).normalized()
		cumulative_distance[i] = track_length
		track_length += centerline[i].distance_to(next)
	start_index = 0


func _catmull_rom_closed(points: Array, samples_per_segment: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	var n := points.size()
	for i in n:
		var p0: Vector2 = points[(i - 1 + n) % n]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[(i + 1) % n]
		var p3: Vector2 = points[(i + 2) % n]
		var t0 := 0.0
		var t1 := t0 + maxf(0.0001, p0.distance_to(p1) ** 0.5)
		var t2 := t1 + maxf(0.0001, p1.distance_to(p2) ** 0.5)
		var t3 := t2 + maxf(0.0001, p2.distance_to(p3) ** 0.5)
		for s in samples_per_segment:
			var t := lerpf(t1, t2, float(s) / float(samples_per_segment))
			var a1 := p0.lerp(p1, (t - t0) / (t1 - t0))
			var a2 := p1.lerp(p2, (t - t1) / (t2 - t1))
			var a3 := p2.lerp(p3, (t - t2) / (t3 - t2))
			var b1 := a1.lerp(a2, (t - t0) / (t2 - t0))
			var b2 := a2.lerp(a3, (t - t1) / (t3 - t1))
			result.append(b1.lerp(b2, (t - t1) / (t2 - t1)))
	return result


func _resample_closed(points: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var total := 0.0
	var segments: Array[Dictionary] = []
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var d := a.distance_to(b)
		segments.append({"a": a, "b": b, "d": d, "start": total})
		total += d
	var count := maxi(16, int(round(total / spacing)))
	var result := PackedVector2Array()
	result.resize(count)
	for k in count:
		var target := total * float(k) / float(count)
		for seg in segments:
			if seg["start"] + seg["d"] >= target:
				var f: float = (target - float(seg["start"])) / maxf(float(seg["d"]), 0.00001)
				result[k] = (seg["a"] as Vector2).lerp(seg["b"], f)
				break
	return result


func _smooth_closed(points: PackedVector2Array, passes: int) -> PackedVector2Array:
	var current := points
	for p in passes:
		var n := current.size()
		var next := PackedVector2Array()
		next.resize(n)
		for i in n:
			var a := current[(i - 1 + n) % n]
			var b := current[i]
			var c := current[(i + 1) % n]
			next[i] = (a + b * 2.0 + c) * 0.25
		current = next
	return current


# ---------------------------------------------------------------------------
# Pit path
# ---------------------------------------------------------------------------
func _build_pit_path() -> void:
	pit_start_index = _index_on_straight(PIT_Z_ENTRY)
	pit_end_index = _index_on_straight(PIT_Z_EXIT)
	pit_centerline.clear()
	var n := centerline.size()
	var i := pit_start_index
	var guard := 0
	var steps: Array[int] = []
	while guard < n:
		steps.append(i)
		if i == pit_end_index:
			break
		i = (i + 1) % n
		guard += 1
	var taper := 22
	var total := steps.size()
	for k in total:
		var idx := steps[k]
		var offset := PIT_LANE_OFFSET
		if k < taper:
			offset = lerpf(HALF_WIDTH + 1.5, PIT_LANE_OFFSET, smoothstep(0.0, 1.0, float(k) / float(taper)))
		elif k > total - taper - 1:
			var f := float(total - 1 - k) / float(taper)
			offset = lerpf(HALF_WIDTH + 1.5, PIT_LANE_OFFSET, smoothstep(0.0, 1.0, f))
		pit_centerline.append(centerline[idx] - right_vectors[idx] * offset + UP * 0.012)


func _index_on_straight(z: float) -> int:
	var best := 0
	var best_d := 1.0e20
	for i in centerline.size():
		if absf(centerline[i].x) < 12.0:
			var d := absf(centerline[i].z - z)
			if d < best_d:
				best_d = d
				best = i
	return best


# ---------------------------------------------------------------------------
# Materials and textures
# ---------------------------------------------------------------------------
func _build_materials() -> void:
	_asphalt_tex = _make_asphalt_texture()
	_grass_tex = _make_grass_texture()
	_gravel_tex = _make_gravel_texture()

	_road_material = StandardMaterial3D.new()
	_road_material.albedo_texture = _asphalt_tex
	_road_material.albedo_color = Color(0.73, 0.73, 0.75)
	_road_material.roughness = 0.94
	_road_material.metallic = 0.0

	_pit_material = _road_material.duplicate()
	_pit_material.albedo_color = Color(0.78, 0.78, 0.8)

	_grass_material = StandardMaterial3D.new()
	_grass_material.albedo_texture = _grass_tex
	_grass_material.albedo_color = Color(0.52, 0.62, 0.45)
	_grass_material.roughness = 1.0

	_gravel_material = StandardMaterial3D.new()
	_gravel_material.albedo_texture = _gravel_tex
	_gravel_material.albedo_color = Color(0.78, 0.7, 0.55)
	_gravel_material.roughness = 1.0

	_wall_material = StandardMaterial3D.new()
	_wall_material.vertex_color_use_as_albedo = true
	_wall_material.albedo_color = Color.WHITE
	_wall_material.roughness = 0.65
	_wall_material.metallic = 0.05
	_wall_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	_kerb_material = StandardMaterial3D.new()
	_kerb_material.vertex_color_use_as_albedo = true
	_kerb_material.albedo_color = Color.WHITE
	_kerb_material.roughness = 0.75

	_start_line_material = StandardMaterial3D.new()
	_start_line_material.vertex_color_use_as_albedo = true
	_start_line_material.albedo_color = Color.WHITE
	_start_line_material.roughness = 0.5
	_start_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_start_line_material.cull_mode = BaseMaterial3D.CULL_DISABLED


func _make_asphalt_texture() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for y in 256:
		for x in 256:
			var grain := rng.randf_range(-0.028, 0.028)
			var macro := sin(float(x) * 0.09 + sin(float(y) * 0.13)) * 0.012
			var v := clampf(0.245 + grain + macro, 0.05, 0.45)
			img.set_pixel(x, y, Color(v * 0.96, v * 0.98, v))
	for i in 900:
		var x := rng.randi_range(0, 255)
		var y := rng.randi_range(0, 255)
		var l := rng.randf_range(0.29, 0.38)
		img.set_pixel(x, y, Color(l, l, l))
	return ImageTexture.create_from_image(img)


func _make_grass_texture() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	for y in 128:
		for x in 128:
			var grain := rng.randf_range(-0.035, 0.035)
			var patch := sin(float(x) * 0.18) * cos(float(y) * 0.15) * 0.025
			var c := Color(0.15 + grain + patch, 0.23 + grain + patch, 0.10 + grain * 0.7)
			img.set_pixel(x, y, c)
	for i in 260:
		var x := rng.randi_range(0, 127)
		var y := rng.randi_range(0, 127)
		img.set_pixel(x, y, Color(0.11, 0.17, 0.075))
	return ImageTexture.create_from_image(img)


func _make_gravel_texture() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7712
	for y in 128:
		for x in 128:
			var v := rng.randf_range(0.42, 0.58)
			img.set_pixel(x, y, Color(v * 1.04, v * 0.94, v * 0.76))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------------------
# Surfaces
# ---------------------------------------------------------------------------
func _build_road() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for i in centerline.size():
		var j := (i + 1) % centerline.size()
		var left_i := centerline[i] - right_vectors[i] * HALF_WIDTH
		var right_i := centerline[i] + right_vectors[i] * HALF_WIDTH
		var left_j := centerline[j] - right_vectors[j] * HALF_WIDTH
		var right_j := centerline[j] + right_vectors[j] * HALF_WIDTH
		var v_i := cumulative_distance[i] / 6.0
		var v_j := cumulative_distance[j] / 6.0
		if j == 0:
			v_j = track_length / 6.0
		var u0 := 0.0
		var u1 := (HALF_WIDTH * 2.0) / 6.0
		_add_quad_uv(st, left_i, right_i, right_j, left_j,
			Vector2(u0, v_i), Vector2(u1, v_i), Vector2(u1, v_j), Vector2(u0, v_j))
		faces.append_array(_quad_faces(left_i, right_i, right_j, left_j))

	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.mesh = st.commit()
	mi.material_override = _road_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("Road", faces, 1.0, "asphalt")

	# White edge lines.
	var line_st := SurfaceTool.new()
	line_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in centerline.size():
		var j := (i + 1) % centerline.size()
		for side: float in [-1.0, 1.0]:
			var offset: Vector3 = right_vectors[i] * side
			var offset_j: Vector3 = right_vectors[j] * side
			var a := centerline[i] + offset * (HALF_WIDTH - 0.32) + UP * 0.012
			var b := centerline[i] + offset * (HALF_WIDTH - 0.12) + UP * 0.012
			var c := centerline[j] + offset_j * (HALF_WIDTH - 0.12) + UP * 0.012
			var d := centerline[j] + offset_j * (HALF_WIDTH - 0.32) + UP * 0.012
			if side > 0.0:
				line_st.add_vertex(a); line_st.add_vertex(b); line_st.add_vertex(c)
				line_st.add_vertex(a); line_st.add_vertex(c); line_st.add_vertex(d)
			else:
				line_st.add_vertex(a); line_st.add_vertex(c); line_st.add_vertex(b)
				line_st.add_vertex(a); line_st.add_vertex(d); line_st.add_vertex(c)
	line_st.generate_normals()
	var line_mesh := MeshInstance3D.new()
	line_mesh.name = "EdgeLines"
	line_mesh.mesh = line_st.commit()
	line_mesh.material_override = _white_material()
	line_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line_mesh)


func _white_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.74, 0.77, 0.73)
	m.roughness = 0.7
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_runoff() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n := centerline.size()
	for side: float in [-1.0, 1.0]:
		for i in n:
			var j := (i + 1) % n
			var a := centerline[i] + right_vectors[i] * side * HALF_WIDTH - UP * 0.028
			var b := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + RUNOFF_WIDTH) - UP * 0.13
			var c := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + RUNOFF_WIDTH) - UP * 0.13
			var d := centerline[j] + right_vectors[j] * side * HALF_WIDTH - UP * 0.028
			var v_i := cumulative_distance[i] / 5.0
			var v_j := cumulative_distance[j] / 5.0
			if side > 0.0:
				_add_quad_uv(st, a, b, c, d, Vector2(0, v_i), Vector2(1.8, v_i), Vector2(1.8, v_j), Vector2(0, v_j))
			else:
				_add_quad_uv(st, a, d, c, b, Vector2(0, v_i), Vector2(0, v_j), Vector2(1.8, v_j), Vector2(1.8, v_i))
			faces.append_array(_quad_faces(a, b, c, d))
	var mi := MeshInstance3D.new()
	mi.name = "RunoffMesh"
	mi.mesh = st.commit()
	mi.material_override = _grass_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("Runoff", faces, 0.42, "grass")

	# Gravel traps on the slower corners.
	var gst := SurfaceTool.new()
	gst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gfaces := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for i in n:
			if _radius_at(i) > 165.0:
				continue
			if _is_main_straight_index(i):
				continue
			var j := (i + 1) % n
			var a := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + 0.55) + UP * 0.006
			var b := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + 7.5) + UP * 0.006
			var c := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + 7.5) + UP * 0.006
			var d := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + 0.55) + UP * 0.006
			if side > 0.0:
				_add_quad_uv(gst, a, b, c, d, Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2))
			else:
				_add_quad_uv(gst, a, d, c, b, Vector2(0, 0), Vector2(0, 2), Vector2(2, 2), Vector2(2, 0))
			gfaces.append_array(_quad_faces(a, b, c, d))
	if not gfaces.is_empty():
		var gmi := MeshInstance3D.new()
		gmi.name = "GravelTraps"
		gmi.mesh = gst.commit()
		gmi.material_override = _gravel_material
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(gmi)
		_add_static_surface("Gravel", gfaces, 0.38, "gravel")


func _build_kerbs() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := centerline.size()
	var has_any := false
	for i in n:
		if _radius_at(i) > 280.0:
			continue
		if _is_main_straight_index(i):
			continue
		var j := (i + 1) % n
		var red := (int(cumulative_distance[i] / 4.0) % 2) == 0
		var color := Color(0.86, 0.075, 0.035) if red else Color(0.91, 0.91, 0.87)
		for side: float in [-1.0, 1.0]:
			var a := centerline[i] + right_vectors[i] * side * HALF_WIDTH + UP * 0.024
			var b := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + 0.55) + UP * 0.032
			var c := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + 0.55) + UP * 0.032
			var d := centerline[j] + right_vectors[j] * side * HALF_WIDTH + UP * 0.024
			if side > 0.0:
				_add_colored_quad(st, a, b, c, d, color)
			else:
				_add_colored_quad(st, a, d, c, b, color)
			has_any = true
	if not has_any:
		return
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Kerbs"
	mi.mesh = st.commit()
	mi.material_override = _kerb_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_walls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n := centerline.size()
	var wall_height := 0.95
	for side: float in [-1.0, 1.0]:
		for i in n:
			if side < 0.0 and _is_main_straight_index(i):
				continue
			var j := (i + 1) % n
			var inner_offset := HALF_WIDTH + RUNOFF_WIDTH
			var outer_offset := inner_offset + WALL_THICKNESS
			var bi := centerline[i] + right_vectors[i] * side * inner_offset - UP * 0.15
			var bj := centerline[j] + right_vectors[j] * side * inner_offset - UP * 0.15
			var oi := centerline[i] + right_vectors[i] * side * outer_offset - UP * 0.15
			var oj := centerline[j] + right_vectors[j] * side * outer_offset - UP * 0.15
			var ti := bi + UP * wall_height
			var tj := bj + UP * wall_height
			var toi := oi + UP * wall_height
			var toj := oj + UP * wall_height
			var red := (int(cumulative_distance[i] / 6.0) % 2) == 0
			var color := Color(0.82, 0.06, 0.035) if red else Color(0.88, 0.88, 0.84)
			if side > 0.0:
				_add_colored_quad(st, bi, ti, tj, bj, color)
				_add_colored_quad(st, ti, toi, toj, tj, Color(0.92, 0.92, 0.9))
				_add_colored_quad(st, oi, toi, toj, oj, color.darkened(0.25))
			else:
				_add_colored_quad(st, bi, bj, tj, ti, color)
				_add_colored_quad(st, ti, tj, toj, toi, Color(0.92, 0.92, 0.9))
				_add_colored_quad(st, oi, oj, toj, toi, color.darkened(0.25))
			faces.append_array(_quad_faces(bi, ti, tj, bj))
			faces.append_array(_quad_faces(ti, toi, toj, tj))
			faces.append_array(_quad_faces(oi, toi, toj, oj))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "BarrierMesh"
	mi.mesh = st.commit()
	mi.material_override = _wall_material
	add_child(mi)
	_add_static_surface("Barriers", faces, 1.0, "wall")


# ---------------------------------------------------------------------------
# Pit lane
# ---------------------------------------------------------------------------
func _build_pit_lane() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var count := pit_centerline.size()
	for k in count - 1:
		var a := pit_centerline[k] - right_vectors[_pit_source_index(k)] * PIT_LANE_HALF
		var b := pit_centerline[k] + right_vectors[_pit_source_index(k)] * PIT_LANE_HALF
		var c := pit_centerline[k + 1] + right_vectors[_pit_source_index(k + 1)] * PIT_LANE_HALF
		var d := pit_centerline[k + 1] - right_vectors[_pit_source_index(k + 1)] * PIT_LANE_HALF
		_add_quad_uv(st, a, b, c, d, Vector2(0, k * 0.5), Vector2(1, k * 0.5), Vector2(1, k * 0.5 + 0.5), Vector2(0, k * 0.5 + 0.5))
		faces.append_array(_quad_faces(a, b, c, d))
	var mi := MeshInstance3D.new()
	mi.name = "PitLane"
	mi.mesh = st.commit()
	mi.material_override = _pit_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("PitLane", faces, 1.0, "asphalt")

	# Pit boxes. Keep the paintwork subtle: a dark service square, white corner
	# marks and a single orange progress line down the lane side.
	for box_i in PIT_BOX_Z.size():
		var z := PIT_BOX_Z[box_i]
		var y := _straight_y_at(z) + 0.02
		var bx := -12.0
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var x0 := bx - 4.2
		var x1 := bx + 4.2
		var z0 := z - PIT_BOX_HALF_Z
		var z1 := z + PIT_BOX_HALF_Z
		var yv := y
		# Service square.
		_add_colored_quad(st2, Vector3(x0 + 0.6, yv, z0 + 0.6), Vector3(x1 - 0.6, yv, z0 + 0.6),
			Vector3(x1 - 0.6, yv, z1 - 0.6), Vector3(x0 + 0.6, yv, z1 - 0.6), Color(0.10, 0.13, 0.18))
		# White corner brackets.
		var mark := Color(0.93, 0.93, 0.9)
		var arm := 2.2
		var thick := 0.22
		for corner in 4:
			var cx := x0 + 0.6 if corner % 2 == 0 else x1 - 0.6
			var cz := z0 + 0.6 if corner < 2 else z1 - 0.6
			var dx := 1.0 if corner % 2 == 0 else -1.0
			var dz := 1.0 if corner < 2 else -1.0
			_add_colored_quad(st2, Vector3(cx, yv + 0.004, cz), Vector3(cx + dx * arm, yv + 0.004, cz),
				Vector3(cx + dx * arm, yv + 0.004, cz + dz * thick), Vector3(cx, yv + 0.004, cz + dz * thick), mark)
			_add_colored_quad(st2, Vector3(cx, yv + 0.004, cz), Vector3(cx + dx * thick, yv + 0.004, cz),
				Vector3(cx + dx * thick, yv + 0.004, cz + dz * arm), Vector3(cx, yv + 0.004, cz + dz * arm), mark)
		# Orange lane-side line.
		_add_colored_quad(st2, Vector3(x0 + 0.9, yv + 0.006, z0 + 0.6), Vector3(x0 + 1.15, yv + 0.006, z0 + 0.6),
			Vector3(x0 + 1.15, yv + 0.006, z1 - 0.6), Vector3(x0 + 0.9, yv + 0.006, z1 - 0.6), Color(1.0, 0.32, 0.04))
		st2.generate_normals()
		var bmi := MeshInstance3D.new()
		bmi.name = "PitBox%d" % (box_i + 1)
		bmi.mesh = st2.commit()
		var bmat := StandardMaterial3D.new()
		bmat.vertex_color_use_as_albedo = true
		bmat.roughness = 0.85
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		bmi.material_override = bmat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bmi)
		var label := Label3D.new()
		label.text = "P%d" % (box_i + 1)
		label.font = load("res://assets/fonts/Rajdhani-Bold.ttf")
		label.font_size = 96
		label.pixel_size = 0.006
		label.modulate = Color(1.0, 0.55, 0.12)
		label.outline_size = 10
		label.outline_modulate = Color(0.02, 0.02, 0.03)
		label.position = Vector3(bx + 2.9, y + 0.07, z)
		label.rotation.x = -PI * 0.5
		add_child(label)

	# Pit wall between track and pit lane.
	var wall := StaticBody3D.new()
	wall.name = "PitWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	wall.set_meta("surface_grip", 1.0)
	wall.set_meta("surface_type", "wall")
	add_child(wall)
	var wall_st := SurfaceTool.new()
	wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 360.0
	var wall_faces := PackedVector3Array()
	while z > -735.0:
		var y0 := _straight_y_at(z)
		var x0 := -PIT_WALL_OFFSET
		var x1 := x0 - 0.35
		var h := 0.92
		var a := Vector3(x0, y0 - 0.1, z)
		var b := Vector3(x0, y0 + h, z)
		var c := Vector3(x0, y0 + h, z - 8.0)
		var d := Vector3(x0, y0 - 0.1, z - 8.0)
		_add_colored_quad(wall_st, a, b, c, d, Color(0.86, 0.87, 0.86))
		var e := Vector3(x1, y0 + h, z - 8.0)
		var f := Vector3(x1, y0 + h, z)
		_add_colored_quad(wall_st, d, c, e, Vector3(x1, y0 - 0.1, z - 8.0), Color(0.72, 0.73, 0.72))
		wall_faces.append_array(_quad_faces(a, b, c, d))
		z -= 8.0
	wall_st.generate_normals()
	var wall_mi := MeshInstance3D.new()
	wall_mi.mesh = wall_st.commit()
	wall_mi.material_override = _wall_material
	wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall_mi)
	var seg_z := 360.0
	while seg_z > -735.0:
		var yw := _straight_y_at(seg_z - 4.0)
		var wshape := CollisionShape3D.new()
		var wbox := BoxShape3D.new()
		wbox.size = Vector3(0.35, 1.0, 8.0)
		wshape.shape = wbox
		wshape.position = Vector3(-PIT_WALL_OFFSET - 0.17, yw + 0.35, seg_z - 4.0)
		wall.add_child(wshape)
		seg_z -= 8.0

	# Team pit wall furniture (monitors, timing stands).
	for k in 12:
		var zz := 330.0 - float(k) * 88.0
		var y0 := _straight_y_at(zz)
		_add_box(self, Vector3(0.4, 0.45, 0.7), Vector3(-PIT_WALL_OFFSET + 0.2, y0 + 1.15, zz), _simple_material(Color(0.05, 0.06, 0.08), 0.2, 0.5))

	# Pit lane entry / exit signs.
	_add_trackside_sign(Vector3(-10.5, _straight_y_at(405.0) + 2.4, 405.0), -PI * 0.5, "PIT IN", Color(1.0, 0.5, 0.06))
	_add_trackside_sign(Vector3(-10.5, _straight_y_at(-765.0) + 2.4, -765.0), -PI * 0.5, "PIT OUT", Color(0.25, 0.9, 1.0))


func _build_paddock() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n := centerline.size()
	for i in n:
		if not _is_main_straight_index(i):
			continue
		var j := (i + 1) % n
		var inner := HALF_WIDTH + RUNOFF_WIDTH + 0.05
		var outer := 56.0
		var a := centerline[i] - right_vectors[i] * inner - UP * 0.02
		var b := centerline[i] - right_vectors[i] * outer - UP * 0.06
		var c := centerline[j] - right_vectors[j] * outer - UP * 0.06
		var d := centerline[j] - right_vectors[j] * inner - UP * 0.02
		var v_i := cumulative_distance[i] / 8.0
		var v_j := cumulative_distance[j] / 8.0
		_add_quad_uv(st, a, b, c, d, Vector2(0, v_i), Vector2(6, v_i), Vector2(6, v_j), Vector2(0, v_j))
		faces.append_array(_quad_faces(a, b, c, d))
	if faces.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _asphalt_tex
	mat.albedo_color = Color(0.66, 0.67, 0.68)
	mat.roughness = 0.96
	var mi := MeshInstance3D.new()
	mi.name = "Paddock"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("Paddock", faces, 0.9, "asphalt")


func _pit_source_index(k: int) -> int:
	var idx := pit_start_index + k
	return wrapi(idx, 0, centerline.size())


func _straight_y_at(z: float) -> float:
	var i := _index_on_straight(z)
	return centerline[i].y


# ---------------------------------------------------------------------------
# Start line
# ---------------------------------------------------------------------------
func _build_start_line() -> void:
	var n := centerline.size()
	var center := centerline[start_index]
	var forward := tangents[start_index]
	var right := right_vectors[start_index]
	var columns := 16
	var rows := 2
	var row_depth := 0.8
	var cell_width := HALF_WIDTH * 2.0 / float(columns)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows:
		for c in columns:
			var along := (float(r) - 0.5) * row_depth
			var side := (float(c) - columns * 0.5) * cell_width + cell_width * 0.5
			var origin := center + forward * along + right * side + UP * 0.03
			var a := origin - right * cell_width * 0.5 - forward * row_depth * 0.5
			var b := origin + right * cell_width * 0.5 - forward * row_depth * 0.5
			var d := origin + right * cell_width * 0.5 + forward * row_depth * 0.5
			var e := origin - right * cell_width * 0.5 + forward * row_depth * 0.5
			var col := Color(0.035, 0.035, 0.04) if (r + c) % 2 == 0 else Color(0.92, 0.92, 0.9)
			_add_colored_quad(st, a, b, d, e, col)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "StartLine"
	mi.mesh = st.commit()
	mi.material_override = _start_line_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n := centerline.size()
	var outer_offs := PackedFloat32Array()
	outer_offs.resize(n)
	for i in n:
		var r := _radius_at(i)
		outer_offs[i] = clampf(r * 0.75, 32.0, 115.0)
	for side: float in [-1.0, 1.0]:
		for i in n:
			var j := (i + 1) % n
			var inner_off := HALF_WIDTH + RUNOFF_WIDTH + WALL_THICKNESS
			var a := centerline[i] + right_vectors[i] * side * inner_off - UP * 0.2
			var b := centerline[i] + right_vectors[i] * side * outer_offs[i] - UP * 3.6
			var c := centerline[j] + right_vectors[j] * side * outer_offs[j] - UP * 3.6
			var d := centerline[j] + right_vectors[j] * side * inner_off - UP * 0.2
			var v_i := cumulative_distance[i] / 7.0
			var v_j := cumulative_distance[j] / 7.0
			if side > 0.0:
				_add_quad_uv(st, a, b, c, d, Vector2(0, v_i), Vector2(20, v_i), Vector2(20, v_j), Vector2(0, v_j))
			else:
				_add_quad_uv(st, a, d, c, b, Vector2(0, v_i), Vector2(0, v_j), Vector2(20, v_j), Vector2(20, v_i))
			faces.append_array(_quad_faces(a, b, c, d))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = st.commit()
	mi.material_override = _grass_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if not faces.is_empty():
		_add_static_surface("Grass", faces, 0.55, "grass")

	var center_xz := _track_center_xz()
	var plane := MeshInstance3D.new()
	plane.name = "FarGround"
	var pm := PlaneMesh.new()
	pm.size = Vector2(9500, 9500)
	plane.mesh = pm
	plane.position = Vector3(center_xz.x, -3.8, center_xz.y)
	var far_mat := StandardMaterial3D.new()
	far_mat.albedo_color = Color(0.15, 0.20, 0.12)
	far_mat.roughness = 1.0
	plane.material_override = far_mat
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plane)


# ---------------------------------------------------------------------------
# Scenery
# ---------------------------------------------------------------------------
func _build_scenery() -> void:
	var concrete := _simple_material(Color(0.32, 0.34, 0.35), 0.05, 0.85)
	var dark := _simple_material(Color(0.075, 0.09, 0.10), 0.25, 0.5)
	var roof := _simple_material(Color(0.65, 0.67, 0.66), 0.1, 0.75)
	var orange := _simple_material(Color(1.0, 0.28, 0.04), 0.2, 0.4)
	var cyan := _simple_material(Color(0.05, 0.65, 0.8), 0.2, 0.4)

	# Pit garages behind the pit lane. The model opening faces local +Z, so a
	# +90 deg yaw points it at the pit lane (+X).
	for i in PIT_BOX_Z.size():
		var z := PIT_BOX_Z[i]
		var y := _straight_y_at(z)
		var garage := GARAGE_SCENE.instantiate() as Node3D
		garage.name = "PitGarage%d" % (i + 1)
		garage.position = Vector3(PIT_GARAGE_X, y, z)
		garage.rotation.y = PI * 0.5
		add_child(garage)
		var garage_shape := StaticBody3D.new()
		garage_shape.collision_layer = 1
		garage_shape.collision_mask = 0
		garage_shape.set_meta("surface_grip", 1.0)
		garage_shape.set_meta("surface_type", "wall")
		var gs := CollisionShape3D.new()
		var gbox := BoxShape3D.new()
		gbox.size = Vector3(9.2, 7.5, 10.4)
		gs.shape = gbox
		gs.position = Vector3(PIT_GARAGE_X - 3.8, y + 3.75, z)
		garage_shape.add_child(gs)
		add_child(garage_shape)

	# Hospitality blocks behind the garages, split so they follow the
	# elevation of the straight instead of floating at one end.
	for k in 3:
		var bz := -40.0 - float(k) * 110.0
		var by := _straight_y_at(bz)
		var block := Node3D.new()
		block.name = "PitBuilding%d" % (k + 1)
		add_child(block)
		_add_box(block, Vector3(10.0, 7.2, 72.0), Vector3(-42.0, by + 3.6, bz), concrete)
		_add_box(block, Vector3(10.2, 1.1, 72.3), Vector3(-42.0, by + 7.1, bz), dark)
		_add_box(block, Vector3(11.2, 0.45, 74.0), Vector3(-42.0, by + 7.75, bz), roof)
		for w in 4:
			_add_box(block, Vector3(0.18, 1.5, 10.0), Vector3(-36.95, by + 5.2, bz - 27.0 + float(w) * 18.0), cyan)
		if k == 1:
			var sign := Label3D.new()
			sign.name = "PitSign"
			sign.text = "FLYBY MOTORSPORTS"
			sign.font = load("res://assets/fonts/TitilliumWeb-Bold.ttf")
			sign.font_size = 128
			sign.pixel_size = 0.012
			sign.modulate = Color(0.94, 0.96, 0.98)
			sign.outline_size = 26
			sign.outline_modulate = Color(0.015, 0.02, 0.03)
			sign.position = Vector3(-36.85, by + 6.6, bz)
			sign.rotation.y = PI * 0.5
			block.add_child(sign)
			for s in 3:
				_add_trackside_sign(Vector3(-36.9, by + 3.7, bz - 60.0 + float(s) * 60.0), PI * 0.5,
					["FLYBY", "MOTORSPORTS", "23"][s], Color(1.0, 0.42, 0.06))

	# Grandstands on the east side of the main straight, facing the track.
	var quality: int = 1
	var settings_node := get_node_or_null("/root/Settings")
	if settings_node:
		quality = int(settings_node.quality)
	var stands: Array[float] = [-45.0, -115.0, -185.0]
	if quality < 1:
		stands = [-55.0, -145.0]
	for z in stands:
		var stand := RECORD_STAND_SCENE.instantiate() as Node3D
		stand.name = "Grandstand"
		var y := _straight_y_at(z)
		stand.position = Vector3(27.0, y, z)
		stand.rotation.y = PI * 0.5
		stand.scale = Vector3(2.2, 1.35, 1.35)
		add_child(stand)
		_add_box(self, Vector3(1.0, 1.6, 62), Vector3(20.0, y + 0.8, z), concrete)
		_add_box(self, Vector3(0.2, 0.75, 60), Vector3(19.4, y + 1.55, z), orange)

	# One more stand on the outside of Parabolica on high quality.
	if quality >= 2:
		var idx := _index_near(Vector3(430, 0, 835) * LAYOUT_SCALE)
		var stand2 := RECORD_STAND_SCENE.instantiate() as Node3D
		var p := centerline[idx] + right_vectors[idx] * 25.0
		stand2.position = p
		stand2.rotation.y = _yaw_facing_track(idx)
		stand2.scale = Vector3(1.8, 1.3, 1.3)
		add_child(stand2)

	# Tyre barriers on the outside of the two most famous corners.
	for pos in [Vector3(70, 0, -870), Vector3(330, 0, 875)]:
		var idx := _index_near(pos * LAYOUT_SCALE)
		var tp := centerline[idx] + right_vectors[idx] * (HALF_WIDTH + RUNOFF_WIDTH + 1.0)
		var tw := TIRE_WALL_SCENE.instantiate() as Node3D
		tw.position = tp
		tw.rotation.y = _yaw_along_track(idx)
		add_child(tw)

	# Catch fence sections above the barrier on the main straight. The imported
	# net material aliases badly at distance, so it gets a calm translucent
	# replacement while keeping the frame and posts.
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_color = Color(0.52, 0.56, 0.58, 0.14)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	net_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	net_mat.disable_receive_shadows = true
	for k in 8:
		var z := 300.0 - float(k) * 60.0
		var fp := Vector3(17.25, _straight_y_at(z), z)
		var fence := FENCE_SCENE.instantiate() as Node3D
		fence.position = fp
		fence.rotation.y = PI * 0.5
		fence.scale = Vector3(15.0, 1.0, 1.0)
		for child in fence.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if "net" in String(mi.name).to_lower():
				mi.material_override = net_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fence)

	_build_trees()
	_build_hills()
	_build_lighting()
	_build_sponsors()
	_build_marshal_posts()
	_build_gravel_markers()


func _yaw_facing_track(index: int) -> float:
	var forward := tangents[index]
	return atan2(forward.x, forward.z)


func _yaw_along_track(index: int) -> float:
	var forward := tangents[index]
	return atan2(-forward.z, forward.x)


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 177013
	var trunk_mat := _simple_material(Color(0.16, 0.12, 0.08), 0.0, 0.95)
	var leaf_mat := _simple_material(Color(0.075, 0.18, 0.09), 0.0, 0.9)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.26
	trunk_mesh.bottom_radius = 0.38
	trunk_mesh.height = 3.4
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	var leaf_mesh := CylinderMesh.new()
	leaf_mesh.top_radius = 0.0
	leaf_mesh.bottom_radius = 2.6
	leaf_mesh.height = 7.0
	leaf_mesh.radial_segments = 7
	leaf_mesh.rings = 2

	var positions: Array[Vector3] = []
	var placed := 0
	var attempts := 0
	while placed < 170 and attempts < 1400:
		attempts += 1
		var idx := rng.randi_range(0, centerline.size() - 1)
		if _is_main_straight_index(idx) or _near_pit_or_stands(centerline[idx]):
			continue
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var offset := rng.randf_range(26.0, 85.0)
		var base := centerline[idx] + right_vectors[idx] * side * offset
		var near := false
		for k in range(0, centerline.size(), 4):
			if Vector2(base.x - centerline[k].x, base.z - centerline[k].z).length() < 22.0:
				near = true
				break
		if near or _near_pit_or_stands(base):
			continue
		positions.append(base)
		placed += 1

	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = positions.size()
	var leaf_mm := MultiMesh.new()
	leaf_mm.transform_format = MultiMesh.TRANSFORM_3D
	leaf_mm.mesh = leaf_mesh
	leaf_mm.instance_count = positions.size()
	for i in positions.size():
		var base := positions[i]
		var s := rng.randf_range(0.75, 1.35)
		var y := base.y - 0.6
		trunk_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(base.x, y + 1.7 * s, base.z)))
		leaf_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(base.x, y + 5.2 * s, base.z)))
	var trunk_mi := MultiMeshInstance3D.new()
	trunk_mi.name = "TreeTrunks"
	trunk_mi.multimesh = trunk_mm
	trunk_mi.material_override = trunk_mat
	trunk_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trunk_mi.visibility_range_end = 1100.0
	add_child(trunk_mi)
	var leaf_mi := MultiMeshInstance3D.new()
	leaf_mi.name = "TreeCanopies"
	leaf_mi.multimesh = leaf_mm
	leaf_mi.material_override = leaf_mat
	leaf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaf_mi.visibility_range_end = 1100.0
	add_child(leaf_mi)


func _near_pit_or_stands(p: Vector3) -> bool:
	if p.x < 0.0 and p.z < PIT_Z_ENTRY and p.z > PIT_Z_EXIT and p.x > -110.0:
		return true
	if p.x > 0.0 and p.x < 90.0 and p.z < 200.0 and p.z > -450.0:
		return true
	return false


func _track_center_xz() -> Vector2:
	if centerline.is_empty():
		return Vector2.ZERO
	var min_x := centerline[0].x
	var max_x := centerline[0].x
	var min_z := centerline[0].z
	var max_z := centerline[0].z
	for p in centerline:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.z)
		max_z = maxf(max_z, p.z)
	return Vector2((min_x + max_x) * 0.5, (min_z + max_z) * 0.5)


func _build_hills() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8811
	var container := Node3D.new()
	container.name = "Hills"
	add_child(container)
	var center_xz := _track_center_xz()
	var hill_mat := _simple_material(Color(0.09, 0.13, 0.10), 0.0, 1.0)
	var hill_mesh := SphereMesh.new()
	hill_mesh.radius = 1.0
	hill_mesh.height = 2.0
	hill_mesh.radial_segments = 16
	hill_mesh.rings = 8
	for i in 16:
		var angle := TAU * float(i) / 16.0 + rng.randf_range(-0.13, 0.13)
		var rx := rng.randf_range(1550.0, 2200.0)
		var rz := rng.randf_range(2350.0, 3100.0)
		var pos_xz := center_xz + Vector2(cos(angle) * rx, sin(angle) * rz)
		var sx := rng.randf_range(240.0, 420.0)
		var sy := rng.randf_range(70.0, 150.0)
		var sz := rng.randf_range(220.0, 380.0)
		var h_rad := maxf(sx, sz)
		var radial := (pos_xz - center_xz).normalized()
		if radial.length_squared() < 0.0001:
			radial = Vector2(cos(angle), sin(angle))
		for _iter in 8:
			var min_d := INF
			for k in range(0, centerline.size(), 4):
				var cp := centerline[k]
				var d := pos_xz.distance_to(Vector2(cp.x, cp.z))
				if d < min_d:
					min_d = d
			if min_d >= h_rad + 555.0:
				break
			pos_xz += radial * (h_rad + 555.0 - min_d)
		var mi := MeshInstance3D.new()
		mi.mesh = hill_mesh
		mi.material_override = hill_mat
		mi.position = Vector3(pos_xz.x, -45.0, pos_xz.y)
		mi.scale = Vector3(sx, sy, sz)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(mi)


func _build_lighting() -> void:
	var pole_mat := _simple_material(Color(0.16, 0.18, 0.2), 0.55, 0.4)
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.94, 0.78)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.9, 0.68)
	lamp_mat.emission_energy_multiplier = 4.0
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var tower_z: Array[float] = [-30.0, -190.0, -390.0, -610.0, 280.0, 90.0]
	for side: float in [-1.0, 1.0]:
		for z in tower_z:
			if side > 0.0 and z > -380.0:
				# East side already has the grandstands near the start.
				continue
			var tx := 21.0 if side > 0.0 else -34.5
			var p := Vector3(tx, _straight_y_at(z), z)
			_add_light_tower(p, pole_mat, lamp_mat, side < 0.0 and z > -700.0)
	# Two corner floodlights.
	for pos in [Vector3(330, 0, -900), Vector3(400, 0, 920)]:
		var idx := _index_near(pos * LAYOUT_SCALE)
		var p := centerline[idx] - right_vectors[idx] * 24.0
		_add_light_tower(p, pole_mat, lamp_mat, false)


func _add_light_tower(p: Vector3, pole_mat: Material, lamp_mat: Material, with_light: bool) -> void:
	var tower := Node3D.new()
	tower.position = p
	add_child(tower)
	_add_box(tower, Vector3(0.42, 12.0, 0.42), Vector3(0, 6.0, 0), pole_mat)
	_add_box(tower, Vector3(3.2, 0.22, 0.3), Vector3(0, 12.1, 0), pole_mat)
	for k in 4:
		_add_box(tower, Vector3(0.55, 0.7, 0.22), Vector3(-1.2 + k * 0.8, 12.35, 0), lamp_mat)
	if with_light:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 11.8, 0)
		light.light_color = Color(1.0, 0.9, 0.7)
		light.light_energy = 2.2
		light.omni_range = 62.0
		light.omni_attenuation = 1.2
		light.shadow_enabled = false
		tower.add_child(light)


func _build_sponsors() -> void:
	var board_dark := _simple_material(Color(0.04, 0.05, 0.07), 0.2, 0.45)
	var accents: Array[Color] = [Color(1.0, 0.38, 0.05), Color(0.25, 0.86, 1.0), Color(0.94, 0.94, 0.92)]
	var texts: Array[String] = ["FLYBY", "MOTORSPORTS", "MICHELIN", "23", "MIDNIGHT VELOCITY", "MONZA"]
	var spots: Array[int] = [640, 780, 920, 1060, 1200, 1340, 1480, 1660, 1840, 2020, 2200, 2380]
	for k in spots.size():
		var idx := spots[k]
		if idx >= centerline.size():
			continue
		if _is_main_straight_index(idx) or _near_pit_or_stands(centerline[idx]):
			continue
		var side := -1.0 if k % 2 == 0 else 1.0
		var p := centerline[idx] + right_vectors[idx] * side * (HALF_WIDTH + RUNOFF_WIDTH + 2.2)
		var yaw := _yaw_facing_track(idx)
		var board := Node3D.new()
		board.position = p
		board.rotation.y = yaw
		add_child(board)
		_add_box(board, Vector3(7.5, 2.1, 0.25), Vector3(0, 2.0, 0), board_dark)
		_add_box(board, Vector3(7.7, 0.16, 0.28), Vector3(0, 3.1, 0), _simple_material(accents[k % 3], 0.2, 0.4))
		var label := Label3D.new()
		label.text = texts[k % texts.size()]
		label.font = load("res://assets/fonts/Rajdhani-Bold.ttf")
		label.font_size = 82
		label.pixel_size = 0.009
		label.modulate = accents[(k + 1) % 3]
		label.outline_size = 12
		label.outline_modulate = Color(0.01, 0.02, 0.03)
		label.position = Vector3(0, 1.95, 0.16)
		board.add_child(label)
		for s in [-1.0, 1.0]:
			_add_box(board, Vector3(0.18, 2.6, 0.18), Vector3(s * 2.8, 1.3, 0), board_dark)


func _build_marshal_posts() -> void:
	var hut_mat := _simple_material(Color(0.9, 0.9, 0.86), 0.05, 0.8)
	var roof_mat := _simple_material(Color(0.9, 0.18, 0.06), 0.1, 0.5)
	for idx in [700, 900, 1100, 1400, 1700, 2000, 2300, 2600]:
		if idx >= centerline.size():
			continue
		if _near_pit_or_stands(centerline[idx]):
			continue
		var p := centerline[idx] + right_vectors[idx] * (HALF_WIDTH + RUNOFF_WIDTH + 5.0)
		var hut := Node3D.new()
		hut.position = p
		hut.rotation.y = _yaw_facing_track(idx)
		add_child(hut)
		_add_box(hut, Vector3(2.2, 2.0, 1.8), Vector3(0, 1.0, 0), hut_mat)
		_add_box(hut, Vector3(2.6, 0.2, 2.2), Vector3(0, 2.1, 0), roof_mat)
		var flag := _simple_material(Color(1.0, 0.75, 0.08), 0.0, 0.6)
		_add_box(hut, Vector3(0.08, 3.2, 0.08), Vector3(1.4, 1.6, 0), roof_mat)
		_add_box(hut, Vector3(0.9, 0.55, 0.06), Vector3(1.85, 2.9, 0), flag)


func _build_gravel_markers() -> void:
	var marker_mat := _simple_material(Color(1.0, 0.55, 0.05), 0.1, 0.6)
	for idx in [90, 240, 720, 980, 1320, 1580, 1880, 2000]:
		if idx >= centerline.size():
			continue
		var p := centerline[idx] + right_vectors[idx] * (HALF_WIDTH + RUNOFF_WIDTH + 1.0)
		_add_box(self, Vector3(0.12, 1.4, 0.12), p + UP * 0.7, marker_mat)
		_add_box(self, Vector3(0.7, 0.24, 0.05), p + UP * 1.4, marker_mat)


# ---------------------------------------------------------------------------
# Gantry
# ---------------------------------------------------------------------------
func _build_gantry() -> void:
	var y := centerline[start_index].y
	var gantry := GANTRY_SCENE.instantiate() as Node3D
	gantry.name = "StartGantry"
	gantry.position = Vector3(0, y, 0)
	gantry.scale = Vector3(1.35, 1.35, 1.35)
	add_child(gantry)

	var lamps := gantry.find_children("*lamp*", "MeshInstance3D", true, false)
	lamps.sort_custom(func(a, b): return String(a.name) < String(b.name))
	for node in lamps:
		var mi := node as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.09, 0.015, 0.015)
		mat.roughness = 0.3
		mat.emission_enabled = true
		mat.emission = Color.BLACK
		mat.emission_energy_multiplier = 0.0
		mi.material_override = mat
		_start_light_materials.append(mat)
	if _start_light_materials.is_empty():
		# Safety fallback: a simple five-bulb panel.
		for i in 5:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.1, 0.015, 0.015)
			mat.emission_enabled = true
			mat.emission = Color.BLACK
			var bulb := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.2
			sphere.height = 0.4
			bulb.mesh = sphere
			bulb.material_override = mat
			bulb.position = Vector3((float(i) - 2.0) * 1.2, y + 5.2, 0.7)
			add_child(bulb)
			_start_light_materials.append(mat)
			_start_light_meshes.append(bulb)

	var title := Label3D.new()
	title.name = "GantryTitle"
	title.text = "FLYBY MOTORSPORTS"
	title.font = load("res://assets/fonts/Rajdhani-Bold.ttf")
	title.font_size = 96
	title.pixel_size = 0.0085
	title.modulate = Color(0.95, 0.97, 1.0)
	title.outline_size = 18
	title.outline_modulate = Color(0.01, 0.02, 0.03)
	title.position = Vector3(0, y + 6.55, 0.66)
	gantry.add_child(title)

	var subtitle := Label3D.new()
	subtitle.text = "MONZA  ·  GT PROTOTYPE"
	subtitle.font = load("res://assets/fonts/TitilliumWeb-SemiBold.ttf")
	subtitle.font_size = 44
	subtitle.pixel_size = 0.006
	subtitle.modulate = Color(1.0, 0.45, 0.1)
	subtitle.position = Vector3(0, y + 5.95, 0.67)
	gantry.add_child(subtitle)

	var panel := MeshInstance3D.new()
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(10.4, 1.9, 0.18)
	panel.mesh = panel_mesh
	panel.position = Vector3(0, y + 6.28, 0.55)
	panel.material_override = _simple_material(Color(0.015, 0.02, 0.03), 0.1, 0.4)
	gantry.add_child(panel)


func set_start_lights(red_count: int, green: bool) -> void:
	var count := _start_light_materials.size()
	for i in count:
		var m := _start_light_materials[i]
		# The gantry can have two rows of five lamps (one per direction).
		# Drive both rows from the same logical slot so they always agree.
		var slot := i % 5
		if green:
			m.albedo_color = Color(0.04, 0.30, 0.05)
			m.emission = Color(0.05, 1.0, 0.12)
			m.emission_energy_multiplier = 2.2
		elif slot < red_count:
			m.albedo_color = Color(0.38, 0.03, 0.01)
			m.emission = Color(1.0, 0.03, 0.01)
			m.emission_energy_multiplier = 2.2
		else:
			m.albedo_color = Color(0.09, 0.015, 0.015)
			m.emission = Color.BLACK
			m.emission_energy_multiplier = 0.0


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _is_main_straight_index(index: int) -> bool:
	var p := centerline[wrapi(index, 0, centerline.size())]
	return absf(p.x) < 9.0 and p.z < PIT_Z_ENTRY + 5.0 and p.z > PIT_Z_EXIT - 5.0


func _index_near(pos: Vector3) -> int:
	var best := 0
	var best_d := 1.0e20
	for i in centerline.size():
		var d := Vector2(pos.x - centerline[i].x, pos.z - centerline[i].z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best


func _add_static_surface(node_name: String, faces: PackedVector3Array, grip: float, surface_type: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface_grip", grip)
	body.set_meta("surface_type", surface_type)
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	add_child(body)


func _add_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	# Godot treats clockwise triangles as front faces. Upward-facing quads need
	# a downward geometric cross product, so the vertex order is reversed here.
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ud); st.add_vertex(d)
	st.set_uv(uc); st.add_vertex(c)


func _add_colored_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	st.set_color(color); st.add_vertex(a)
	st.set_color(color); st.add_vertex(c)
	st.set_color(color); st.add_vertex(b)
	st.set_color(color); st.add_vertex(a)
	st.set_color(color); st.add_vertex(d)
	st.set_color(color); st.add_vertex(c)


func _quad_faces(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a, b, c, a, c, d])


func _radius_at(index: int) -> float:
	var n := centerline.size()
	var a := centerline[(index - 4 + n) % n]
	var b := centerline[index]
	var c := centerline[(index + 4) % n]
	var ab := Vector2(a.x - b.x, a.z - b.z).length()
	var bc := Vector2(b.x - c.x, b.z - c.z).length()
	var ca := Vector2(c.x - a.x, c.z - a.z).length()
	var area2 := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x))
	if area2 < 0.00001:
		return 99999.0
	return (ab * bc * ca) / (2.0 * area2)


func _simple_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_trackside_sign(pos: Vector3, yaw: float, text: String, color: Color) -> void:
	var board := Node3D.new()
	board.position = pos
	board.rotation.y = yaw
	add_child(board)
	_add_box(board, Vector3(3.6, 1.2, 0.16), Vector3.ZERO, _simple_material(Color(0.02, 0.03, 0.04), 0.2, 0.4))
	var label := Label3D.new()
	label.text = text
	label.font = load("res://assets/fonts/Rajdhani-Bold.ttf")
	label.font_size = 72
	label.pixel_size = 0.006
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.01, 0.02, 0.03)
	label.position = Vector3(0, 0, 0.1)
	board.add_child(label)


# ---------------------------------------------------------------------------
# Queries
# ---------------------------------------------------------------------------
func get_sample_count() -> int:
	return centerline.size()


func get_track_length() -> float:
	return track_length


func get_centerline_point(index: int) -> Vector3:
	return centerline[wrapi(index, 0, centerline.size())]


func get_forward_at(index: int) -> Vector3:
	return tangents[wrapi(index, 0, tangents.size())]


func closest_index(pos: Vector3, hint: int = -1, window: int = 28) -> int:
	var n := centerline.size()
	var best := 1e30
	var best_index := 0
	if hint < 0:
		for i in n:
			var d := Vector2(pos.x - centerline[i].x, pos.z - centerline[i].z).length_squared()
			if d < best:
				best = d
				best_index = i
	else:
		for offset in range(-window, window + 1):
			var i := wrapi(hint + offset, 0, n)
			var d := Vector2(pos.x - centerline[i].x, pos.z - centerline[i].z).length_squared()
			if d < best:
				best = d
				best_index = i
	return best_index


func transform_at_progress(index: int, height_offset: float = 0.56) -> Transform3D:
	var i := wrapi(index, 0, centerline.size())
	var forward := tangents[i]
	var right := right_vectors[i]
	var normal := road_normals[i]
	var basis := Basis(right, normal, -forward)
	return Transform3D(basis, centerline[i] + normal * height_offset)


func get_spawn_transform() -> Transform3D:
	return transform_at_progress(start_index - 8, 0.58)


func get_respawn_transform(pos: Vector3) -> Transform3D:
	return transform_at_progress(closest_index(pos, -1), 0.58)


func get_minimap_points(stride: int = 4) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0, centerline.size(), maxi(1, stride)):
		points.append(Vector2(centerline[i].x, centerline[i].z))
	return points


func get_pit_minimap_points(stride: int = 8) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0, pit_centerline.size(), maxi(1, stride)):
		points.append(Vector2(pit_centerline[i].x, pit_centerline[i].z))
	return points


func get_start_lights_ready() -> bool:
	return _start_light_materials.size() >= 5


# ---------------------------------------------------------------------------
# Pit queries (used by the race director and HUD)
# ---------------------------------------------------------------------------
func is_in_pit_lane(pos: Vector3) -> bool:
	return pos.x < -6.9 and pos.x > -18.0 and pos.z < PIT_Z_ENTRY - 20.0 and pos.z > PIT_Z_EXIT + 5.0


func pit_box_index(pos: Vector3) -> int:
	if not is_in_pit_lane(pos):
		return -1
	for i in PIT_BOX_Z.size():
		if absf(pos.z - PIT_BOX_Z[i]) < PIT_BOX_HALF_Z and pos.x < -8.2:
			return i
	return -1


func get_pit_box_center(index: int) -> Vector3:
	var i := clampi(index, 0, PIT_BOX_Z.size() - 1)
	return Vector3(-12.0, _straight_y_at(PIT_BOX_Z[i]) + 0.02, PIT_BOX_Z[i])


func get_pit_box_transform(index: int, height_offset: float = 0.58) -> Transform3D:
	# Pit boxes run parallel to the main straight and face the pit exit (-Z).
	var center := get_pit_box_center(index)
	return Transform3D(Basis.IDENTITY, center + Vector3.UP * height_offset)


func get_pit_speed_limit_kmh() -> float:
	return 60.0
