class_name RaceTrack
extends Node3D
## 1:1 Autodromo Nazionale Monza (5,793 m) with full pit lane, Variante del
## Rettifilo (Turn 1-2) paved escape road, 4 FIA polystyrene slalom arrow
## boards, green FIA runoff island, sausage kerbs, braking markers, and scenery.
##
## Everything is generated from one closed centerline so lap timing, respawn,
## the minimap, pit detection and future AI all share the same data.

# 1:1 Monza layout (metres, before LAYOUT_SCALE). Start line is at (0, 0) and
# the main straight heads north (-Z) into Variante del Rettifilo (T1-T2).
const CONTROL_POINTS_2D := [
	Vector2(0, 0), Vector2(0, -160), Vector2(0, -340), Vector2(0, -520), Vector2(0, -670), Vector2(0, -758),
	Vector2(2, -776), Vector2(11, -789), Vector2(22, -794), Vector2(27, -807), Vector2(26, -835), Vector2(25, -895),
	Vector2(36, -1005), Vector2(78, -1130), Vector2(156, -1245), Vector2(265, -1335), Vector2(395, -1400),
	Vector2(530, -1452), Vector2(650, -1496),
	Vector2(676, -1507), Vector2(684, -1527), Vector2(703, -1534), Vector2(732, -1533),
	Vector2(835, -1552), Vector2(945, -1570),
	Vector2(992, -1570), Vector2(1026, -1545), Vector2(1042, -1495),
	Vector2(1055, -1400), Vector2(1066, -1300),
	Vector2(1068, -1255), Vector2(1046, -1218), Vector2(998, -1172),
	Vector2(885, -1045), Vector2(770, -910), Vector2(668, -775), Vector2(558, -615), Vector2(445, -455), Vector2(348, -320),
	Vector2(326, -284), Vector2(322, -252), Vector2(294, -226), Vector2(256, -212), Vector2(236, -182), Vector2(232, -125),
	Vector2(232, 40), Vector2(232, 230), Vector2(232, 430), Vector2(232, 620), Vector2(232, 745),
	Vector2(226, 792), Vector2(196, 834), Vector2(146, 852), Vector2(92, 838), Vector2(44, 785), Vector2(14, 690), Vector2(2, 575),
	Vector2(0, 445), Vector2(0, 290), Vector2(0, 145),
]

const LAYOUT_SCALE := 0.9780
const HALF_WIDTH := 5.8
const RUNOFF_WIDTH := 10.0
const WALL_THICKNESS := 0.45
const SAMPLE_SPACING := 2.0
const UP := Vector3.UP

# Pit lane (west/inboard side of the main straight).
const PIT_LANE_OFFSET := 12.0
const PIT_LANE_HALF := 4.5
const PIT_WALL_OFFSET := 7.35
const PIT_Z_ENTRY := 380.0
const PIT_Z_EXIT := -620.0
const PIT_WALL_Z_START := 335.0
const PIT_WALL_Z_END := -585.0
const PIT_BOX_Z: Array[float] = [-70.0, -150.0, -230.0]
const PIT_BOX_HALF_Z := 6.0
const PIT_GARAGE_X := -22.6

# Turn 1 (Variante del Rettifilo) escape zone bounds.
const T1_ESCAPE_Z_START := -722.0
const T1_ESCAPE_Z_END := -895.0
const T1_ESCAPE_MERGE_Z := -892.0
const T1_ESCAPE_X_LIMIT := 45.0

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

var _escape_centerline := PackedVector3Array()
var _escape_minimap_points := PackedVector2Array()
var _escape_boards: Array[RigidBody3D] = []
var _escape_board_transforms: Array[Transform3D] = []

var _t1_wall_gap_start_idx := -1
var _t1_wall_gap_end_idx := -1
var _roggia_apron_start_idx := -1
var _roggia_apron_end_idx := -1

var _asphalt_tex: Texture2D
var _grass_tex: Texture2D
var _gravel_tex: Texture2D
var _road_material: StandardMaterial3D
var _grass_material: StandardMaterial3D
var _gravel_material: StandardMaterial3D
var _pit_material: StandardMaterial3D
var _wall_material: StandardMaterial3D
var _kerb_material: StandardMaterial3D
var _start_line_material: StandardMaterial3D
var _start_light_materials: Array[StandardMaterial3D] = []
var _start_light_meshes: Array[MeshInstance3D] = []

# --- Tur 3 / gorsel: PBR texture set + dynamic lighting state ---------------
var _pbr_asphalt := false
var _pbr_grass := false
var _asphalt_normal: Texture2D
var _asphalt_orm: Texture2D
var _asphalt_wet_orm: Texture2D
var _grass_normal: Texture2D
var _grass_orm: Texture2D
var _gravel_normal: Texture2D
var _gravel_orm: Texture2D
var _kerb_normal: Texture2D
var _kerb_orm: Texture2D
var _concrete_albedo: Texture2D
var _concrete_normal: Texture2D
var _concrete_orm: Texture2D
var _paddock_material: StandardMaterial3D
var _far_material: StandardMaterial3D
var _lamp_mat: StandardMaterial3D
var _floodlights: Array[OmniLight3D] = []
var _visual_tod := "day"
var _visual_weather := "dry"
var _visual_quality := 1
var _visual_apply_count := 0


func _ready() -> void:
	_build_centerline()
	_detect_special_zones()
	_build_pit_path()
	_build_materials()
	_build_road()
	_build_runoff()
	_build_kerbs()
	_build_walls()
	_build_rettifilo_escape()
	_build_roggia_escape_apron()
	_build_braking_markers()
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

	var elevations := _compute_monza_elevations(n)
	for i in n:
		centerline[i] = Vector3(pts[i].x, elevations[i], pts[i].y)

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


func _compute_monza_elevations(n: int) -> PackedFloat32Array:
	# Realistic Monza elevation profile: flat along main straight (~0 m),
	# rising gently ~10.8 m up Curva Grande through Roggia/Lesmo 1, then
	# descending down Serraglio toward Ascari (~1.8 m) and Parabolica (0 m).
	var stations: Array[Vector2] = [
		Vector2(0.000, 0.00),
		Vector2(0.125, 0.15),
		Vector2(0.165, 0.50),
		Vector2(0.245, 5.20),
		Vector2(0.320, 9.60),
		Vector2(0.380, 10.65),
		Vector2(0.435, 9.10),
		Vector2(0.540, 5.40),
		Vector2(0.645, 1.80),
		Vector2(0.770, 0.90),
		Vector2(0.855, 0.20),
		Vector2(0.920, 0.00),
	]
	var elev := PackedFloat32Array()
	elev.resize(n)
	var m := stations.size()
	for i in n:
		var t := float(i) / float(n)
		var val := 0.0
		for s in m:
			var t0 := stations[s].x
			var h0 := stations[s].y
			var t1 := stations[(s + 1) % m].x
			var h1 := stations[(s + 1) % m].y
			var span := t1 - t0
			var dt := t - t0
			if s == m - 1:
				span = (1.0 - t0) + t1
				if t < t0:
					dt = (1.0 - t0) + t
			if dt >= 0.0 and dt <= span:
				var f := dt / maxf(span, 0.0001)
				var smooth_f := 0.5 - 0.5 * cos(PI * f)
				val = lerpf(h0, h1, smooth_f)
				break
		elev[i] = val

	# Circular smoothing passes for silky-smooth C2 vertical curvature.
	for _pass in 24:
		var next_elev := PackedFloat32Array()
		next_elev.resize(n)
		for i in n:
			next_elev[i] = (elev[(i - 1 + n) % n] + elev[i] * 2.0 + elev[(i + 1) % n]) * 0.25
		elev = next_elev
	return elev


func _detect_special_zones() -> void:
	var n := centerline.size()
	_t1_wall_gap_start_idx = -1
	_t1_wall_gap_end_idx = -1
	for i in n:
		var prev_in := _is_t1_escape_wall_gap((i - 1 + n) % n)
		var cur_in := _is_t1_escape_wall_gap(i)
		if cur_in and not prev_in:
			_t1_wall_gap_start_idx = i
		elif not cur_in and prev_in:
			_t1_wall_gap_end_idx = i

	# Locate Roggia (T4) entry curve for the outer escape apron.
	var roggia_entry := _index_near(Vector3(650.0, 0.0, -1496.0) * LAYOUT_SCALE)
	_roggia_apron_start_idx = wrapi(roggia_entry - 26, 0, n)
	_roggia_apron_end_idx = wrapi(roggia_entry + 14, 0, n)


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


func _index_on_t2_exit(z: float) -> int:
	var best := 0
	var best_d := 1.0e20
	for i in centerline.size():
		var p := centerline[i]
		if p.x > 12.0 and p.x < 45.0 and p.z < -810.0 and p.z > -950.0:
			var d := absf(p.z - z)
			if d < best_d:
				best_d = d
				best = i
	return best


# ---------------------------------------------------------------------------
# Materials and textures
# ---------------------------------------------------------------------------
func _build_materials() -> void:
	# PBR maps generated by tools/gen_textures.py (albedo + normal + ORM).
	var asphalt_albedo := _tex_or_null("asphalt_albedo")
	_asphalt_normal = _tex_or_null("asphalt_normal")
	_asphalt_orm = _tex_or_null("asphalt_orm")
	_asphalt_wet_orm = _tex_or_null("asphalt_wet_orm")
	var grass_albedo := _tex_or_null("grass_albedo")
	_grass_normal = _tex_or_null("grass_normal")
	_grass_orm = _tex_or_null("grass_orm")
	var gravel_albedo := _tex_or_null("gravel_albedo")
	_gravel_normal = _tex_or_null("gravel_normal")
	_gravel_orm = _tex_or_null("gravel_orm")
	var kerb_albedo := _tex_or_null("kerb_albedo")
	_kerb_normal = _tex_or_null("kerb_normal")
	_kerb_orm = _tex_or_null("kerb_orm")
	_concrete_albedo = _tex_or_null("concrete_albedo")
	_concrete_normal = _tex_or_null("concrete_normal")
	_concrete_orm = _tex_or_null("concrete_orm")

	_pbr_asphalt = asphalt_albedo != null
	_pbr_grass = grass_albedo != null
	_asphalt_tex = asphalt_albedo if _pbr_asphalt else _make_asphalt_texture()
	_grass_tex = grass_albedo if _pbr_grass else _make_grass_texture()
	_gravel_tex = gravel_albedo if gravel_albedo != null else _make_gravel_texture()

	# --- racing asphalt -----------------------------------------------------
	_road_material = StandardMaterial3D.new()
	_road_material.albedo_texture = _asphalt_tex
	_road_material.albedo_color = Color(1.0, 1.0, 1.0) if _pbr_asphalt else Color(0.73, 0.73, 0.75)
	_road_material.vertex_color_use_as_albedo = true
	_road_material.roughness = 1.0
	_road_material.metallic = 0.0
	_road_material.metallic_specular = 0.55
	_road_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_apply_pbr_maps(_road_material, _asphalt_normal, _asphalt_orm, 0.85)

	# --- pit lane (slightly smoother, lighter rubber) -----------------------
	_pit_material = _road_material.duplicate()
	if not _pbr_asphalt:
		_pit_material.albedo_color = Color(0.78, 0.78, 0.8)

	# --- grass / run-off / terrain ------------------------------------------
	_grass_material = StandardMaterial3D.new()
	_grass_material.albedo_texture = _grass_tex
	_grass_material.albedo_color = Color(0.86, 0.90, 0.80) if _pbr_grass else Color(0.52, 0.62, 0.45)
	_grass_material.vertex_color_use_as_albedo = true
	_grass_material.roughness = 1.0
	_grass_material.metallic = 0.0
	_grass_material.metallic_specular = 0.35
	_grass_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_apply_pbr_maps(_grass_material, _grass_normal, _grass_orm, 1.15)

	# --- gravel traps --------------------------------------------------------
	_gravel_material = StandardMaterial3D.new()
	_gravel_material.albedo_texture = _gravel_tex
	_gravel_material.albedo_color = Color(0.92, 0.91, 0.88) if gravel_albedo != null else Color(0.78, 0.7, 0.55)
	_gravel_material.vertex_color_use_as_albedo = true
	_gravel_material.roughness = 1.0
	_gravel_material.metallic = 0.0
	_gravel_material.metallic_specular = 0.35
	_gravel_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_apply_pbr_maps(_gravel_material, _gravel_normal, _gravel_orm, 1.25)

	_wall_material = StandardMaterial3D.new()
	_wall_material.vertex_color_use_as_albedo = true
	_wall_material.albedo_color = Color.WHITE
	_wall_material.roughness = 0.65
	_wall_material.metallic = 0.05
	_wall_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	_kerb_material = StandardMaterial3D.new()
	_kerb_material.vertex_color_use_as_albedo = true
	if kerb_albedo != null:
		_kerb_material.albedo_texture = kerb_albedo
		_kerb_material.albedo_color = Color(1.0, 1.0, 1.0)
		_kerb_material.metallic_specular = 0.55
		_kerb_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_apply_pbr_maps(_kerb_material, _kerb_normal, _kerb_orm, 1.0)
	else:
		_kerb_material.albedo_color = Color.WHITE
	_kerb_material.roughness = 0.9

	_start_line_material = StandardMaterial3D.new()
	_start_line_material.vertex_color_use_as_albedo = true
	_start_line_material.albedo_color = Color.WHITE
	_start_line_material.roughness = 0.5
	_start_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_start_line_material.cull_mode = BaseMaterial3D.CULL_DISABLED


func _tex_or_null(tex_name: String) -> Texture2D:
	var path := "res://assets/textures/%s.png" % tex_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _apply_pbr_maps(m: StandardMaterial3D, normal_tex: Texture2D, orm_tex: Texture2D, n_scale: float) -> void:
	if normal_tex != null:
		m.normal_enabled = true
		m.normal_texture = normal_tex
		m.normal_scale = n_scale
	if orm_tex != null:
		m.ao_enabled = true
		m.ao_texture = orm_tex
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.12
		m.roughness_texture = orm_tex
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN


## Called by RenderDirector whenever time_of_day / weather / quality change.
## Keeps collision surfaces and their metadata untouched: only materials,
## emissive lamp energy and floodlight lights are updated here.
func apply_visual_preset(tod: String, weather: String, quality: int = 1) -> void:
	_visual_tod = tod
	_visual_weather = weather
	_visual_quality = clampi(quality, 0, 2)
	_visual_apply_count += 1
	var wet := weather == "rain"
	var night := tod == "night"
	var sunset := tod == "sunset"
	var lit := night or (tod == "sunset" and wet)
	var base_rough := 1.0 if _pbr_asphalt else 0.94

	# --- asphalt + pit lane --------------------------------------------------
	for m: StandardMaterial3D in [_road_material, _pit_material]:
		if m == null:
			continue
		if wet:
			m.roughness = 1.0 if _pbr_asphalt else 0.42
			m.metallic = 0.12 if _pbr_asphalt else 0.0
			m.metallic_specular = 0.95
			m.albedo_color = Color(0.74, 0.77, 0.83) if _pbr_asphalt else Color(0.42, 0.44, 0.48)
			if _asphalt_wet_orm != null:
				m.roughness_texture = _asphalt_wet_orm
			if _asphalt_normal != null:
				# Smooth the micro-normal in the wet so puddles read as mirror
				# sheen instead of sparkle noise.
				m.normal_scale = 0.28
		else:
			m.roughness = base_rough
			m.metallic = 0.0
			m.metallic_specular = 0.55
			m.albedo_color = Color(1.0, 1.0, 1.0) if _pbr_asphalt else Color(0.73, 0.73, 0.75)
			if _asphalt_orm != null:
				m.roughness_texture = _asphalt_orm
			if _asphalt_normal != null:
				m.normal_scale = 0.85
		if night:
			m.albedo_color = m.albedo_color * Color(0.82, 0.86, 0.96)
		elif sunset:
			m.albedo_color = m.albedo_color * Color(1.0, 0.96, 0.92)

	# --- grass / paddock / gravel / kerb ------------------------------------
	if _grass_material != null:
		_grass_material.roughness = 0.55 if wet else 1.0
		_grass_material.metallic = 0.0
		_grass_material.albedo_color = (Color(0.72, 0.79, 0.77) if wet else Color(0.86, 0.90, 0.80)) if _pbr_grass else (Color(0.42, 0.52, 0.38) if wet else Color(0.52, 0.62, 0.45))
		if night:
			_grass_material.albedo_color = _grass_material.albedo_color * Color(0.72, 0.82, 0.98)
		elif sunset:
			_grass_material.albedo_color = _grass_material.albedo_color * Color(1.0, 0.91, 0.80)
	if _gravel_material != null:
		_gravel_material.roughness = 0.70 if wet else 1.0
		_gravel_material.albedo_color = (Color(0.68, 0.67, 0.66) if wet else Color(0.92, 0.91, 0.88)) if _gravel_normal != null else (Color(0.56, 0.52, 0.44) if wet else Color(0.78, 0.7, 0.55))
	if _kerb_material != null:
		_kerb_material.roughness = 0.42 if wet else 0.9
		_kerb_material.metallic = 0.05 if wet else 0.0
		_kerb_material.metallic_specular = 0.9 if wet else 0.55
	if _paddock_material != null:
		_paddock_material.roughness = (1.0 if _concrete_orm != null else 0.5) if wet else (1.0 if _concrete_orm != null else 0.96)
		_paddock_material.metallic = 0.08 if wet else 0.0
		_paddock_material.metallic_specular = 0.9 if wet else 0.5
		_paddock_material.albedo_color = Color(0.68, 0.71, 0.76) if wet else Color(0.90, 0.91, 0.92)
		if night:
			_paddock_material.albedo_color = _paddock_material.albedo_color * Color(0.80, 0.86, 0.98)
	if _far_material != null:
		_far_material.albedo_color = (Color(0.46, 0.54, 0.53) if wet else Color(0.55, 0.65, 0.51)) if _pbr_grass else (Color(0.10, 0.15, 0.13) if wet else Color(0.15, 0.20, 0.12))

	# --- emissive lamps + floodlights ---------------------------------------
	if _lamp_mat != null:
		if night:
			_lamp_mat.emission = Color(1.0, 0.88, 0.66)
			_lamp_mat.emission_energy_multiplier = 8.0
			_lamp_mat.albedo_color = Color(1.0, 0.95, 0.82)
		elif sunset:
			_lamp_mat.emission = Color(1.0, 0.80, 0.55)
			_lamp_mat.emission_energy_multiplier = 3.2 if not wet else 5.0
			_lamp_mat.albedo_color = Color(1.0, 0.9, 0.74)
		else:
			_lamp_mat.emission = Color(1.0, 0.94, 0.78)
			_lamp_mat.emission_energy_multiplier = 0.6
			_lamp_mat.albedo_color = Color(0.92, 0.90, 0.84)
	for light in _floodlights:
		if not is_instance_valid(light):
			continue
		light.visible = lit
		light.light_color = Color(1.0, 0.87, 0.68) if night else Color(1.0, 0.80, 0.58)
		light.light_energy = (8.5 if night else 3.6) if quality >= 1 else (5.0 if night else 2.2)
		light.omni_range = 112.0 if night else 78.0
		light.omni_attenuation = 1.05


func get_visual_state() -> Dictionary:
	return {
		"pbr_asphalt": _pbr_asphalt,
		"pbr_grass": _pbr_grass,
		"time_of_day": _visual_tod,
		"weather": _visual_weather,
		"quality": _visual_quality,
		"apply_count": _visual_apply_count,
		"road_roughness": _road_material.roughness,
		"road_albedo": _road_material.albedo_color,
		"road_normal_scale": _road_material.normal_scale,
		"wet_orm_active": _asphalt_wet_orm != null and _road_material.roughness_texture == _asphalt_wet_orm,
		"road_metallic": _road_material.metallic,
		"road_specular": _road_material.metallic_specular,
		"floodlights_lit": _floodlights.filter(func(l): return is_instance_valid(l) and l.visible).size(),
		"lamp_emission": _lamp_mat.emission_energy_multiplier if _lamp_mat else 0.0,
	}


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
		var c_i := _road_macro_color(cumulative_distance[i])
		var c_j := _road_macro_color(cumulative_distance[i] + centerline[i].distance_to(centerline[j]))
		_add_quad_uv_c(st, left_i, right_i, right_j, left_j,
			Vector2(u0, v_i), Vector2(u1, v_i), Vector2(u1, v_j), Vector2(u0, v_j),
			c_i, c_i, c_j, c_j)
		faces.append_array(_quad_faces(left_i, right_i, right_j, left_j))

	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.mesh = st.commit()
	mi.material_override = _road_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("Road", faces, 1.0, "asphalt")

	# White edge lines (skip left edge across pit entry/exit and T1 escape entrance/merge).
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
			if side < 0.0 and _is_t1_escape_wall_gap(i):
				continue
			var j := (i + 1) % n
			var extra_i := _roggia_apron_extra(i) if side > 0.0 else 0.0
			var extra_j := _roggia_apron_extra(j) if side > 0.0 else 0.0
			var drop_in := 0.14 if extra_i > 0.0 else 0.028
			var drop_in_j := 0.14 if extra_j > 0.0 else 0.028
			var a := centerline[i] + right_vectors[i] * side * HALF_WIDTH - UP * drop_in
			var b := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + RUNOFF_WIDTH + extra_i) - UP * 0.16
			var c := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + RUNOFF_WIDTH + extra_j) - UP * 0.16
			var d := centerline[j] + right_vectors[j] * side * HALF_WIDTH - UP * drop_in_j
			var v_i := cumulative_distance[i] / 5.0
			var v_j := cumulative_distance[j] / 5.0
			if j == 0:
				v_j = track_length / 5.0
			var c_i := _grass_macro_color(cumulative_distance[i], i, side)
			var c_j := _grass_macro_color(cumulative_distance[i] + centerline[i].distance_to(centerline[j]), j, side)
			if side > 0.0:
				_add_quad_uv_c(st, a, b, c, d, Vector2(0, v_i), Vector2(1.8, v_i), Vector2(1.8, v_j), Vector2(0, v_j), c_i, c_i, c_j, c_j)
			else:
				_add_quad_uv_c(st, a, d, c, b, Vector2(0, v_i), Vector2(0, v_j), Vector2(1.8, v_j), Vector2(1.8, v_i), c_i, c_j, c_j, c_i)
			faces.append_array(_quad_faces(a, b, c, d))
	var mi := MeshInstance3D.new()
	mi.name = "RunoffMesh"
	mi.mesh = st.commit()
	mi.material_override = _grass_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("Runoff", faces, 0.42, "grass")

	# Gravel traps on the slower corners (skipping T1 escape left zone and Roggia paved apron).
	var gst := SurfaceTool.new()
	gst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gfaces := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for i in n:
			if _radius_at(i) > 165.0:
				continue
			if _is_main_straight_index(i):
				continue
			if side < 0.0 and _is_t1_escape_wall_gap(i):
				continue
			if side > 0.0 and _roggia_apron_extra(i) > 0.0:
				continue
			var j := (i + 1) % n
			var a := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + 0.55) + UP * 0.006
			var b := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + 7.5) + UP * 0.006
			var c := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + 7.5) + UP * 0.006
			var d := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + 0.55) + UP * 0.006
			var v_i := cumulative_distance[i] / 3.0
			var v_j := (cumulative_distance[i] + centerline[i].distance_to(centerline[j])) / 3.0
			var c_i := _gravel_macro_color(cumulative_distance[i], side)
			var c_j := _gravel_macro_color(cumulative_distance[i] + centerline[i].distance_to(centerline[j]), side)
			if side > 0.0:
				_add_quad_uv_c(gst, a, b, c, d, Vector2(0, v_i), Vector2(1.5, v_i), Vector2(1.5, v_j), Vector2(0, v_j), c_i, c_i, c_j, c_j)
			else:
				_add_quad_uv_c(gst, a, d, c, b, Vector2(0, v_i), Vector2(0, v_j), Vector2(1.5, v_j), Vector2(1.5, v_i), c_i, c_j, c_j, c_i)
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
	var faces := PackedVector3Array()
	var n := centerline.size()
	var has_any := false
	for i in n:
		if _radius_at(i) > 280.0:
			continue
		if _is_main_straight_index(i) or _is_t1_escape_wall_gap(i):
			continue
		var j := (i + 1) % n
		var red := (int(cumulative_distance[i] / 4.0) % 2) == 0
		var color := Color(0.86, 0.075, 0.035) if red else Color(0.91, 0.91, 0.87)
		if red:
			color = Color(0.95, 0.075, 0.03)
		else:
			color = Color(0.97, 0.97, 0.93)
		var k_i := cumulative_distance[i] / 2.0
		var k_j := (cumulative_distance[i] + centerline[i].distance_to(centerline[j])) / 2.0
		for side: float in [-1.0, 1.0]:
			var a := centerline[i] + right_vectors[i] * side * HALF_WIDTH + UP * 0.024
			var b := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + 0.55) + UP * 0.032
			var c := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + 0.55) + UP * 0.032
			var d := centerline[j] + right_vectors[j] * side * HALF_WIDTH + UP * 0.024
			if side > 0.0:
				_add_colored_quad_uv(st, a, b, c, d, color, Vector2(0, k_i), Vector2(0.55, k_i), Vector2(0.55, k_j), Vector2(0, k_j))
			else:
				_add_colored_quad_uv(st, a, d, c, b, color, Vector2(0, k_i), Vector2(0, k_j), Vector2(0.55, k_j), Vector2(0.55, k_i))
			faces.append_array(_quad_faces(a, b, c, d))
			has_any = true
	if not has_any:
		return
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "KerbsMesh"
	mi.mesh = st.commit()
	mi.material_override = _kerb_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("Kerbs", faces, 0.94, "kerb")


func _build_walls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n := centerline.size()
	var wall_height := 0.95
	for side: float in [-1.0, 1.0]:
		for i in n:
			if side < 0.0 and (_is_main_straight_index(i) or _is_t1_escape_wall_gap(i)):
				continue
			var j := (i + 1) % n
			var extra_i := _roggia_apron_extra(i) if side > 0.0 else 0.0
			var extra_j := _roggia_apron_extra(j) if side > 0.0 else 0.0
			var inner_offset_i := HALF_WIDTH + RUNOFF_WIDTH + extra_i
			var inner_offset_j := HALF_WIDTH + RUNOFF_WIDTH + extra_j
			var outer_offset_i := inner_offset_i + WALL_THICKNESS
			var outer_offset_j := inner_offset_j + WALL_THICKNESS
			var bi := centerline[i] + right_vectors[i] * side * inner_offset_i - UP * 0.15
			var bj := centerline[j] + right_vectors[j] * side * inner_offset_j - UP * 0.15
			var oi := centerline[i] + right_vectors[i] * side * outer_offset_i - UP * 0.15
			var oj := centerline[j] + right_vectors[j] * side * outer_offset_j - UP * 0.15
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
# Turn 1 (Variante del Rettifilo) Escape Road, Island, Kerbs & Slalom Complex
# ---------------------------------------------------------------------------
func _build_rettifilo_escape() -> void:
	var idx_entry := _index_on_straight(T1_ESCAPE_Z_START)
	var idx_exit := _index_on_t2_exit(T1_ESCAPE_MERGE_Z)
	var entry_p := centerline[idx_entry]
	var exit_p := centerline[idx_exit]
	var entry_xz := Vector2(entry_p.x, entry_p.z)
	var exit_xz := Vector2(exit_p.x, exit_p.z)
	var exit_tan_xz := Vector2(tangents[idx_exit].x, tangents[idx_exit].z).normalized()

	# Build escape road centerline samples (~2m spacing) running straight ahead
	# from z = -722 along x ~ -1.2 past T1-T2, then curving smoothly right onto
	# T2 exit straight at z = -892.
	var slalom_x := -1.2
	var merge_start_z := -848.0
	var p_bend := Vector2(slalom_x, merge_start_z)
	var samples_xz: Array[Vector2] = []
	var samples_hw: Array[float] = []

	# Straight entry + slalom section (z = -722 down to -848).
	var straight_steps := 63
	for k in straight_steps:
		var f := float(k) / float(straight_steps - 1)
		var z := lerpf(entry_xz.y, merge_start_z, f)
		var sx := lerpf(entry_xz.x, slalom_x, smoothstep(0.0, 0.25, f))
		var hw := lerpf(HALF_WIDTH, 6.0, smoothstep(0.18, 0.35, f))
		samples_xz.append(Vector2(sx, z))
		samples_hw.append(hw)

	# Smooth cubic Bezier curve merging flush onto Turn 2 exit straight.
	var c0 := p_bend
	var c1 := p_bend + Vector2(0.0, -18.0)
	var c2 := exit_xz - exit_tan_xz * 18.0
	var c3 := exit_xz
	var curve_steps := 26
	for k in range(1, curve_steps + 1):
		var u := float(k) / float(curve_steps)
		var omt := 1.0 - u
		var pt := (
			c0 * (omt * omt * omt)
			+ c1 * (3.0 * omt * omt * u)
			+ c2 * (3.0 * omt * u * u)
			+ c3 * (u * u * u)
		)
		var hw := lerpf(6.0, HALF_WIDTH, smoothstep(0.35, 1.0, u))
		samples_xz.append(pt)
		samples_hw.append(hw)

	var m := samples_xz.size()
	_escape_centerline.clear()
	_escape_minimap_points.clear()
	var esc_rights: Array[Vector3] = []
	# Lateral unit vectors are needed before the heights are chosen so we can
	# test each escape cross-section against the main-road ribbon.
	for k in m:
		var prev_xy := samples_xz[maxi(0, k - 1)]
		var next_xy := samples_xz[mini(m - 1, k + 1)]
		var fwd_xz := Vector3(next_xy.x - prev_xy.x, 0.0, next_xy.y - prev_xy.y).normalized()
		esc_rights.append(fwd_xz.cross(UP).normalized())
	# Wherever the escape sheet still overlaps the main-road ribbon (entry and
	# the T2 merge) it must sit BELOW the main asphalt; otherwise tyre raycasts
	# pick the escape collider up on the normal racing line and above 95 km/h
	# wrongly invalidate the lap as a chicane cut. A row is also lowered when
	# either neighbour overlaps, because the quad between two rows sweeps
	# across the road even if one of its own cross-sections clears it. Rows
	# laterally clear of the road are raised 15 mm to stay above the runoff.
	var overlaps: Array[bool] = []
	for k in m:
		var lx := samples_xz[k].x - esc_rights[k].x * samples_hw[k]
		var lz := samples_xz[k].y - esc_rights[k].z * samples_hw[k]
		var rx := samples_xz[k].x + esc_rights[k].x * samples_hw[k]
		var rz := samples_xz[k].y + esc_rights[k].z * samples_hw[k]
		overlaps.append(_row_overlaps_main_road(Vector2(lx, lz), Vector2(rx, rz)))
	for k in m:
		var base_y := _t1_zone_y_at_z(samples_xz[k].y, idx_entry, idx_exit)
		var near_overlap := overlaps[k]
		if k > 0 and overlaps[k - 1]:
			near_overlap = true
		if k < m - 1 and overlaps[k + 1]:
			near_overlap = true
		# 35 mm below the local base height also absorbs the small elevation
		# difference between the escape profile and the actual road mesh.
		var y_off := -0.035 if near_overlap else 0.015
		_escape_centerline.append(Vector3(samples_xz[k].x, base_y + y_off, samples_xz[k].y))
		if k % 2 == 0 or k == m - 1:
			_escape_minimap_points.append(samples_xz[k])

	# 1) Paved Escape Road mesh + collision (surface_grip = 0.96, surface_type = "escape_asphalt").
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var esc_faces := PackedVector3Array()
	var esc_line_st := SurfaceTool.new()
	esc_line_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in m - 1:
		var a := _escape_centerline[k] - esc_rights[k] * samples_hw[k]
		var b := _escape_centerline[k] + esc_rights[k] * samples_hw[k]
		var c := _escape_centerline[k + 1] + esc_rights[k + 1] * samples_hw[k + 1]
		var d := _escape_centerline[k + 1] - esc_rights[k + 1] * samples_hw[k + 1]
		var v0 := float(k) * 0.35
		var v1 := float(k + 1) * 0.35
		_add_quad_uv(st, a, b, c, d, Vector2(0.0, v0), Vector2(2.0, v0), Vector2(2.0, v1), Vector2(0.0, v1))
		esc_faces.append_array(_quad_faces(a, b, c, d))

		# White edge lines on the escape road once clear of main track entry/exit.
		if _escape_centerline[k].z < -754.0 and _escape_centerline[k].z > -880.0:
			for side: float in [-1.0, 1.0]:
				var la := _escape_centerline[k] + esc_rights[k] * side * (samples_hw[k] - 0.25) + UP * 0.008
				var lb := _escape_centerline[k] + esc_rights[k] * side * (samples_hw[k] - 0.05) + UP * 0.008
				var lc := _escape_centerline[k + 1] + esc_rights[k + 1] * side * (samples_hw[k + 1] - 0.05) + UP * 0.008
				var ld := _escape_centerline[k + 1] + esc_rights[k + 1] * side * (samples_hw[k + 1] - 0.25) + UP * 0.008
				if side > 0.0:
					_add_colored_quad(esc_line_st, la, lb, lc, ld, Color(0.86, 0.88, 0.86))
				else:
					_add_colored_quad(esc_line_st, la, ld, lc, lb, Color(0.86, 0.88, 0.86))

	var esc_mat := _road_material.duplicate() as StandardMaterial3D
	esc_mat.albedo_color = Color(0.68, 0.69, 0.72)
	var esc_mi := MeshInstance3D.new()
	esc_mi.name = "RettifiloEscapeRoadMesh"
	esc_mi.mesh = st.commit()
	esc_mi.material_override = esc_mat
	esc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(esc_mi)
	_add_static_surface("RettifiloEscapeRoad", esc_faces, 0.96, "escape_asphalt")

	esc_line_st.generate_normals()
	var esc_line_mi := MeshInstance3D.new()
	esc_line_mi.name = "EscapeRoadLines"
	esc_line_mi.mesh = esc_line_st.commit()
	esc_line_mi.material_override = _start_line_material
	esc_line_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(esc_line_mi)

	# 2) Escape Outer Barrier + Red/White Tire Wall.
	var wall_start_idx := _t1_wall_gap_start_idx
	var wall_end_idx := _t1_wall_gap_end_idx
	if wall_start_idx >= 0 and wall_end_idx >= 0:
		var inner_off := HALF_WIDTH + RUNOFF_WIDTH
		var wb_start := centerline[wall_start_idx] - right_vectors[wall_start_idx] * inner_off
		var wb_end := centerline[wall_end_idx] - right_vectors[wall_end_idx] * inner_off
		var wb_pts: Array[Vector3] = []
		var outer_left_x := -16.5
		var corner_z := -875.0
		var b_straight_steps := 38
		for k in b_straight_steps:
			var f := float(k) / float(b_straight_steps - 1)
			var z := lerpf(wb_start.z, corner_z, f)
			var x := lerpf(wb_start.x, outer_left_x, smoothstep(0.0, 0.3, f))
			var y := lerpf(wb_start.y, wb_end.y, f * 0.85)
			wb_pts.append(Vector3(x, y, z))
		var b_curve_steps := 16
		var bc0 := Vector2(outer_left_x, corner_z)
		var bc1 := Vector2(outer_left_x, corner_z - 14.0)
		var bc2 := Vector2(wb_end.x - 14.0, wb_end.z + 2.0)
		var bc3 := Vector2(wb_end.x, wb_end.z)
		for k in range(1, b_curve_steps + 1):
			var u := float(k) / float(b_curve_steps)
			var omt := 1.0 - u
			var xz := (
				bc0 * (omt * omt * omt)
				+ bc1 * (3.0 * omt * omt * u)
				+ bc2 * (3.0 * omt * u * u)
				+ bc3 * (u * u * u)
			)
			var y := lerpf(wb_start.y, wb_end.y, 0.85 + u * 0.15)
			wb_pts.append(Vector3(xz.x, y, xz.y))

		var bst := SurfaceTool.new()
		bst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var bfaces := PackedVector3Array()
		var wall_height := 0.95
		var wall_dist := 0.0
		for k in wb_pts.size() - 1:
			var p0 := wb_pts[k]
			var p1 := wb_pts[k + 1]
			var p_prev := wb_pts[maxi(0, k - 1)]
			var p_next := wb_pts[mini(wb_pts.size() - 1, k + 2)]
			var n0 := Vector3(p1.x - p_prev.x, 0.0, p1.z - p_prev.z).normalized()
			var n1 := Vector3(p_next.x - p0.x, 0.0, p_next.z - p0.z).normalized()
			var out0 := -n0.cross(UP).normalized()
			var out1 := -n1.cross(UP).normalized()
			if k == 0:
				out0 = Vector3(-right_vectors[wall_start_idx].x, 0.0, -right_vectors[wall_start_idx].z).normalized()
			if k == wb_pts.size() - 2:
				out1 = Vector3(-right_vectors[wall_end_idx].x, 0.0, -right_vectors[wall_end_idx].z).normalized()
			var bi := p0 - UP * 0.15
			var bj := p1 - UP * 0.15
			var oi := bi + out0 * WALL_THICKNESS
			var oj := bj + out1 * WALL_THICKNESS
			var ti := bi + UP * wall_height
			var tj := bj + UP * wall_height
			var toi := oi + UP * wall_height
			var toj := oj + UP * wall_height
			var red := (int(wall_dist / 6.0) % 2) == 0
			var col := Color(0.84, 0.06, 0.035) if red else Color(0.90, 0.90, 0.87)
			_add_colored_quad(bst, bi, bj, tj, ti, col)
			_add_colored_quad(bst, ti, tj, toj, toi, Color(0.92, 0.92, 0.90))
			_add_colored_quad(bst, oi, oj, toj, toi, col.darkened(0.25))
			bfaces.append_array(_quad_faces(bi, ti, tj, bj))
			bfaces.append_array(_quad_faces(ti, toi, toj, tj))
			bfaces.append_array(_quad_faces(oi, toi, toj, oj))
			wall_dist += p0.distance_to(p1)

		bst.generate_normals()
		var bmi := MeshInstance3D.new()
		bmi.name = "EscapeOuterBarrierMesh"
		bmi.mesh = bst.commit()
		bmi.material_override = _wall_material
		add_child(bmi)
		_add_static_surface("EscapeOuterBarrier", bfaces, 1.0, "wall")

		# Red/White tire barrier stacks lining the escape outer corner.
		_build_escape_tire_wall(wb_pts)

		# 3) Outer-left paved runoff apron filling from escape road left edge out to EscapeOuterBarrier.
		_build_escape_outer_apron(samples_xz, samples_hw, esc_rights, wb_pts)

	# 4) Green FIA Painted Runoff Island & White Chevron Markings between Escape Road and T1-T2.
	_build_green_runoff_island(samples_xz, samples_hw, esc_rights)

	# 5) High-visibility Red/White Kerbs & Yellow/Black FIA Sausage Apex Kerbs at T1 & T2.
	_build_t1_t2_kerbs_and_sausages()

	# 6) 4 FIA Polystyrene Slalom Chicane Boards across the escape road.
	_build_escape_slalom_boards(slalom_x, entry_p.y, exit_p.y)


func _build_escape_tire_wall(wb_pts: Array[Vector3]) -> void:
	var red_mat := _simple_material(Color(0.84, 0.07, 0.04), 0.05, 0.72)
	var white_mat := _simple_material(Color(0.90, 0.90, 0.88), 0.05, 0.72)
	var tire_mesh := CylinderMesh.new()
	tire_mesh.top_radius = 0.42
	tire_mesh.bottom_radius = 0.42
	tire_mesh.height = 0.88
	tire_mesh.radial_segments = 10
	var tire_body := StaticBody3D.new()
	tire_body.name = "EscapeTireWall"
	tire_body.collision_layer = 1
	tire_body.collision_mask = 0
	tire_body.set_meta("surface_grip", 1.0)
	tire_body.set_meta("surface_type", "wall")
	add_child(tire_body)

	var count := 0
	for k in range(28, wb_pts.size() - 2, 1):
		var p0 := wb_pts[k]
		var p1 := wb_pts[k + 1]
		var seg_fwd := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
		var inward := seg_fwd.cross(UP).normalized()
		var tp := p0 + inward * 0.52 + UP * 0.44
		var mi := MeshInstance3D.new()
		mi.mesh = tire_mesh
		mi.position = tp
		mi.material_override = red_mat if (count % 2 == 0) else white_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tire_body.add_child(mi)
		if count % 2 == 0:
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.44
			cyl.height = 0.90
			cs.shape = cyl
			cs.position = tp
			tire_body.add_child(cs)
		count += 1


func _build_escape_outer_apron(samples_xz: Array[Vector2], samples_hw: Array[float],
		esc_rights: Array[Vector3], wb_pts: Array[Vector3]) -> void:
	# Fill the strip between the escape road's left edge and the escape outer
	# barrier so there are zero holes anywhere inside the escape barrier.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var m := _escape_centerline.size()
	for k in m - 1:
		var z0 := _escape_centerline[k].z
		var z1 := _escape_centerline[k + 1].z
		var esc_left0 := _escape_centerline[k] - esc_rights[k] * samples_hw[k] - UP * 0.015
		var esc_left1 := _escape_centerline[k + 1] - esc_rights[k + 1] * samples_hw[k + 1] - UP * 0.015
		var wall0 := _sample_polyline_x_at_z(wb_pts, z0, esc_left0.y)
		var wall1 := _sample_polyline_x_at_z(wb_pts, z1, esc_left1.y)
		if wall0.x < esc_left0.x - 0.1 and wall1.x < esc_left1.x - 0.1:
			_add_quad_uv(st, wall0, esc_left0, esc_left1, wall1,
				Vector2(0.0, float(k) * 0.3), Vector2(2.0, float(k) * 0.3),
				Vector2(2.0, float(k + 1) * 0.3), Vector2(0.0, float(k + 1) * 0.3))
			faces.append_array(_quad_faces(wall0, esc_left0, esc_left1, wall1))
	if faces.is_empty():
		return
	var mat := _road_material.duplicate() as StandardMaterial3D
	mat.albedo_color = Color(0.26, 0.42, 0.30)
	var mi := MeshInstance3D.new()
	mi.name = "EscapeOuterApronMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("EscapeOuterApron", faces, 0.90, "escape_asphalt")


func _sample_polyline_x_at_z(pts: Array[Vector3], z: float, fallback_y: float) -> Vector3:
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		if (a.z >= z and b.z <= z) or (a.z <= z and b.z >= z):
			var dz := b.z - a.z
			var f := 0.0 if absf(dz) < 0.0001 else clampf((z - a.z) / dz, 0.0, 1.0)
			return a.lerp(b, f) - UP * 0.015
	return Vector3(-16.5, fallback_y, z)


func _row_overlaps_main_road(left_xz: Vector2, right_xz: Vector2) -> bool:
	# True when the escape cross-section touches any part of the main-road
	# ribbon (HALF_WIDTH each side of the centerline). A 0.45 m safety margin
	# makes the transition row conservative so no triangle corner peeks above
	# the main asphalt while its footprint still overlaps the road.
	var limit := HALF_WIDTH + 0.45
	for i in range(0, centerline.size(), 2):
		var c := Vector2(centerline[i].x, centerline[i].z)
		var closest := Geometry2D.get_closest_point_to_segment(c, left_xz, right_xz)
		if c.distance_to(closest) < limit:
			return true
	return false


func _build_green_runoff_island(samples_xz: Array[Vector2], samples_hw: Array[float],
		esc_rights: Array[Vector3]) -> void:
	# Fill the island between the escape road's right edge and the main track's
	# left edge across the T1-T2 chicane, plus painted white chevron markings.
	var island_st := SurfaceTool.new()
	island_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var island_faces := PackedVector3Array()
	var chev_st := SurfaceTool.new()
	chev_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_chev := false

	var m := _escape_centerline.size()
	var prev_valid := false
	var prev_esc_r := Vector3.ZERO
	var prev_trk_l := Vector3.ZERO
	var chev_accum := 0.0

	for k in m:
		var esc_r := _escape_centerline[k] + esc_rights[k] * samples_hw[k]
		# Find matching main-track left edge point at closest z / nearest T1-T2 index.
		var best_idx := _t1_t2_index_for_escape_point(_escape_centerline[k])
		if best_idx < 0:
			prev_valid = false
			continue
		var trk_l := centerline[best_idx] - right_vectors[best_idx] * HALF_WIDTH
		# Only draw where main track left edge is strictly to the right of escape road right edge.
		if trk_l.x <= esc_r.x + 0.15:
			prev_valid = false
			continue
		# Keep the island well below both road surfaces. 5 mm was not enough:
		# on the curved T1 apex the straight quad chords crossed the inside of
		# the road ribbon and the island became the top collider there.
		var cur_esc_r := Vector3(esc_r.x - 0.15, esc_r.y - 0.04, esc_r.z)
		var cur_trk_l := Vector3(trk_l.x + 0.15, trk_l.y - 0.04, trk_l.z)

		if prev_valid:
			var v0 := float(k - 1) * 0.4
			var v1 := float(k) * 0.4
			_add_quad_uv(island_st, prev_esc_r, prev_trk_l, cur_trk_l, cur_esc_r,
				Vector2(0.0, v0), Vector2(2.5, v0), Vector2(2.5, v1), Vector2(0.0, v1))
			island_faces.append_array(_quad_faces(prev_esc_r, prev_trk_l, cur_trk_l, cur_esc_r))

			chev_accum += prev_esc_r.distance_to(cur_esc_r)
			var span := prev_esc_r.distance_to(prev_trk_l)
			if chev_accum >= 6.5 and span >= 2.8:
				chev_accum = 0.0
				var c_dir := (prev_trk_l - prev_esc_r).normalized()
				var fwd_dir := (cur_esc_r - prev_esc_r).normalized()
				var p0 := prev_esc_r + c_dir * 0.9 + UP * 0.012
				var p1 := prev_trk_l - c_dir * 0.9 + UP * 0.012
				var p2 := p1 + fwd_dir * 1.15 - c_dir * 0.65
				var p3 := p0 + fwd_dir * 1.15 + c_dir * 0.35
				_add_colored_quad(chev_st, p0, p1, p2, p3, Color(0.88, 0.90, 0.88))
				has_chev = true

		prev_valid = true
		prev_esc_r = cur_esc_r
		prev_trk_l = cur_trk_l

	if not island_faces.is_empty():
		var green_mat := _road_material.duplicate() as StandardMaterial3D
		green_mat.albedo_color = Color(0.08, 0.38, 0.18)
		green_mat.roughness = 0.92
		var imi := MeshInstance3D.new()
		imi.name = "GreenRunoffIslandMesh"
		imi.mesh = island_st.commit()
		imi.material_override = green_mat
		imi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(imi)
		_add_static_surface("GreenRunoffIsland", island_faces, 0.90, "escape_asphalt")

	if has_chev:
		chev_st.generate_normals()
		var cmi := MeshInstance3D.new()
		cmi.name = "EscapeIslandChevrons"
		cmi.mesh = chev_st.commit()
		cmi.material_override = _start_line_material
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cmi)


func _t1_t2_index_for_escape_point(esc_p: Vector3) -> int:
	if _t1_wall_gap_start_idx < 0 or _t1_wall_gap_end_idx < 0:
		return -1
	var best := -1
	var best_dz := 1.0e20
	for i in range(_t1_wall_gap_start_idx, _t1_wall_gap_end_idx + 1):
		var dz := absf(centerline[i].z - esc_p.z)
		if dz < best_dz:
			best_dz = dz
			best = i
	return best


func _build_t1_t2_kerbs_and_sausages() -> void:
	if _t1_wall_gap_start_idx < 0:
		return
	var k_st := SurfaceTool.new()
	k_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var k_faces := PackedVector3Array()

	var s_st := SurfaceTool.new()
	s_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s_faces := PackedVector3Array()

	# T1 inside-right apex (side = +1.0) & T2 inside-left apex (side = -1.0).
	var t1_apex := _index_near(Vector3(11.0, 0.0, -789.0) * LAYOUT_SCALE)
	var t2_apex := _index_near(Vector3(27.0, 0.0, -807.0) * LAYOUT_SCALE)
	var n := centerline.size()

	var specs := [
		{"start": wrapi(t1_apex - 11, 0, n), "end": wrapi(t1_apex + 9, 0, n), "side": 1.0},
		{"start": wrapi(t2_apex - 10, 0, n), "end": wrapi(t2_apex + 11, 0, n), "side": -1.0},
	]
	for spec in specs:
		var idx_start: int = spec["start"]
		var idx_end: int = spec["end"]
		var side: float = spec["side"]
		var steps := wrapi(idx_end - idx_start, 0, n)
		for step in steps:
			var i := wrapi(idx_start + step, 0, n)
			var j := wrapi(i + 1, 0, n)
			var red := (step % 2) == 0
			var kcol := Color(0.88, 0.07, 0.04) if red else Color(0.93, 0.93, 0.90)
			var a := centerline[i] + right_vectors[i] * side * HALF_WIDTH + UP * 0.022
			var b := centerline[i] + right_vectors[i] * side * (HALF_WIDTH + 0.85) + UP * 0.032
			var c := centerline[j] + right_vectors[j] * side * (HALF_WIDTH + 0.85) + UP * 0.032
			var d := centerline[j] + right_vectors[j] * side * HALF_WIDTH + UP * 0.022
			if side > 0.0:
				_add_colored_quad(k_st, a, b, c, d, kcol)
			else:
				_add_colored_quad(k_st, a, d, c, b, kcol)
			k_faces.append_array(_quad_faces(a, b, c, d))

			# Raised 0.06 m bevelled Yellow/Black FIA Sausage Apex Kerb on the inner apex core.
			if step >= 4 and step <= steps - 4:
				var scol := Color(0.98, 0.78, 0.04) if ((step / 2) % 2 == 0) else Color(0.08, 0.08, 0.09)
				var s_in := HALF_WIDTH + 0.82
				var s_top_in := HALF_WIDTH + 0.98
				var s_top_out := HALF_WIDTH + 1.28
				var s_out := HALF_WIDTH + 1.44
				var p0i := centerline[i] + right_vectors[i] * side * s_in + UP * 0.02
				var p1i := centerline[i] + right_vectors[i] * side * s_top_in + UP * 0.08
				var p2i := centerline[i] + right_vectors[i] * side * s_top_out + UP * 0.08
				var p3i := centerline[i] + right_vectors[i] * side * s_out + UP * 0.02
				var p0j := centerline[j] + right_vectors[j] * side * s_in + UP * 0.02
				var p1j := centerline[j] + right_vectors[j] * side * s_top_in + UP * 0.08
				var p2j := centerline[j] + right_vectors[j] * side * s_top_out + UP * 0.08
				var p3j := centerline[j] + right_vectors[j] * side * s_out + UP * 0.02
				if side > 0.0:
					_add_colored_quad(s_st, p0i, p1i, p1j, p0j, scol)
					_add_colored_quad(s_st, p1i, p2i, p2j, p1j, scol)
					_add_colored_quad(s_st, p2i, p3i, p3j, p2j, scol)
				else:
					_add_colored_quad(s_st, p0i, p0j, p1j, p1i, scol)
					_add_colored_quad(s_st, p1i, p1j, p2j, p2i, scol)
					_add_colored_quad(s_st, p2i, p2j, p3j, p3i, scol)
				s_faces.append_array(_quad_faces(p0i, p1i, p1j, p0j))
				s_faces.append_array(_quad_faces(p1i, p2i, p2j, p1j))
				s_faces.append_array(_quad_faces(p2i, p3i, p3j, p2j))

	if not k_faces.is_empty():
		k_st.generate_normals()
		var kmi := MeshInstance3D.new()
		kmi.name = "T1T2KerbsMesh"
		kmi.mesh = k_st.commit()
		kmi.material_override = _kerb_material
		kmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(kmi)
		_add_static_surface("T1T2Kerbs", k_faces, 0.92, "kerb")

	if not s_faces.is_empty():
		s_st.generate_normals()
		var smi := MeshInstance3D.new()
		smi.name = "T1T2SausageKerbsMesh"
		smi.mesh = s_st.commit()
		smi.material_override = _kerb_material
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(smi)
		_add_static_surface("T1T2SausageKerbs", s_faces, 0.92, "kerb")


func _t1_zone_y_at_z(z: float, idx_start: int, idx_end: int) -> float:
	var n := centerline.size()
	var steps := wrapi(idx_end - idx_start, 0, n)
	for step in steps:
		var i := wrapi(idx_start + step, 0, n)
		var j := wrapi(i + 1, 0, n)
		var zi := centerline[i].z
		var zj := centerline[j].z
		if (zi >= z and zj <= z) or (zi <= z and zj >= z):
			var dz := zj - zi
			var f := 0.0 if absf(dz) < 0.0001 else clampf((z - zi) / dz, 0.0, 1.0)
			return lerpf(centerline[i].y, centerline[j].y, f)
	return centerline[idx_start].y


func _escape_surface_y_at_z(z: float) -> float:
	for k in _escape_centerline.size() - 1:
		var a := _escape_centerline[k]
		var b := _escape_centerline[k + 1]
		if (a.z >= z and b.z <= z) or (a.z <= z and b.z >= z):
			var dz := b.z - a.z
			var f := 0.0 if absf(dz) < 0.0001 else clampf((z - a.z) / dz, 0.0, 1.0)
			return lerpf(a.y, b.y, f)
	return 0.25


func _build_escape_slalom_boards(slalom_x: float, entry_y: float, exit_y: float) -> void:
	_escape_boards.clear()
	_escape_board_transforms.clear()

	var foam_mat := _simple_material(Color(0.06, 0.06, 0.075), 0.0, 0.95)
	var red_mat := _simple_material(Color(0.92, 0.08, 0.05), 0.05, 0.7)
	var white_mat := _simple_material(Color(0.95, 0.95, 0.94), 0.05, 0.7)
	var font_res: Font = load("res://assets/fonts/Rajdhani-Bold.ttf")

	var gates := [
		{"z": -775.0, "side": 1.0, "arrow": "< < <"},
		{"z": -799.0, "side": -1.0, "arrow": "> > >"},
		{"z": -823.0, "side": 1.0, "arrow": "< < <"},
		{"z": -847.0, "side": -1.0, "arrow": "> > >"},
	]

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(3.4, 0.80, 0.36)
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.85, 0.12, 0.36)
	var foam_phys := PhysicsMaterial.new()
	foam_phys.friction = 0.85
	foam_phys.bounce = 0.15

	for i in gates.size():
		var g: Dictionary = gates[i]
		var bz: float = g["z"]
		var side: float = g["side"]
		var bx := slalom_x + side * 2.6
		var surface_y := _escape_surface_y_at_z(bz)

		var rb := RigidBody3D.new()
		rb.name = "EscapeSlalomBoard%d" % (i + 1)
		rb.mass = 7.0
		rb.collision_layer = 4
		rb.collision_mask = 1 | 2 | 4
		rb.linear_damp = 1.2
		rb.angular_damp = 1.5
		rb.physics_material_override = foam_phys
		rb.sleeping = true

		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.4, 0.92, 0.36)
		cs.shape = box
		rb.add_child(cs)

		var foam_mi := MeshInstance3D.new()
		foam_mi.mesh = body_mesh
		foam_mi.position = Vector3(0.0, -0.06, 0.0)
		foam_mi.material_override = foam_mat
		rb.add_child(foam_mi)

		# Red/white top stripe along the top 0.12 m.
		for seg in 4:
			var smi := MeshInstance3D.new()
			smi.mesh = stripe_mesh
			smi.position = Vector3(-1.275 + float(seg) * 0.85, 0.40, 0.0)
			smi.material_override = red_mat if (seg % 2 == 0) else white_mat
			rb.add_child(smi)

		var lbl := Label3D.new()
		lbl.text = String(g["arrow"])
		lbl.font = font_res
		lbl.font_size = 112
		lbl.pixel_size = 0.0058
		lbl.modulate = Color(0.98, 0.98, 0.98)
		lbl.outline_size = 12
		lbl.outline_modulate = Color(0.02, 0.02, 0.03)
		lbl.position = Vector3(0.0, -0.06, 0.19)
		rb.add_child(lbl)

		var back_lbl := Label3D.new()
		back_lbl.text = String(g["arrow"])
		back_lbl.font = font_res
		back_lbl.font_size = 112
		back_lbl.pixel_size = 0.0058
		back_lbl.modulate = Color(0.98, 0.98, 0.98)
		back_lbl.outline_size = 12
		back_lbl.outline_modulate = Color(0.02, 0.02, 0.03)
		back_lbl.position = Vector3(0.0, -0.06, -0.19)
		back_lbl.rotation.y = PI
		rb.add_child(back_lbl)

		var xform := Transform3D(Basis.IDENTITY, Vector3(bx, surface_y + 0.46, bz))
		rb.transform = xform
		add_child(rb)
		_escape_boards.append(rb)
		_escape_board_transforms.append(xform)


func reset_dynamic_props() -> void:
	for i in mini(_escape_boards.size(), _escape_board_transforms.size()):
		var rb := _escape_boards[i]
		if not is_instance_valid(rb):
			continue
		var t := _escape_board_transforms[i]
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.global_transform = t
		rb.sleeping = true
		var rid := rb.get_rid()
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, t)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_SLEEPING, true)


func get_escape_minimap_points() -> PackedVector2Array:
	return _escape_minimap_points


# ---------------------------------------------------------------------------
# Variante della Roggia (T4) Outer Escape Apron & FIA Braking Marker Boards
# ---------------------------------------------------------------------------
func _roggia_apron_extra(index: int) -> float:
	if _roggia_apron_start_idx < 0 or _roggia_apron_end_idx < 0:
		return 0.0
	var n := centerline.size()
	var i := wrapi(index, 0, n)
	var span := wrapi(_roggia_apron_end_idx - _roggia_apron_start_idx, 0, n)
	var rel := wrapi(i - _roggia_apron_start_idx, 0, n)
	if rel > span:
		return 0.0
	var f := float(rel) / maxf(float(span), 1.0)
	return sin(PI * f) * 8.5


func _build_roggia_escape_apron() -> void:
	if _roggia_apron_start_idx < 0 or _roggia_apron_end_idx < 0:
		return
	var n := centerline.size()
	var span := wrapi(_roggia_apron_end_idx - _roggia_apron_start_idx, 0, n)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for step in span:
		var i := wrapi(_roggia_apron_start_idx + step, 0, n)
		var j := wrapi(i + 1, 0, n)
		var ext_i := HALF_WIDTH + RUNOFF_WIDTH + _roggia_apron_extra(i)
		var ext_j := HALF_WIDTH + RUNOFF_WIDTH + _roggia_apron_extra(j)
		var a := centerline[i] + right_vectors[i] * HALF_WIDTH - UP * 0.005
		var b := centerline[i] + right_vectors[i] * ext_i - UP * 0.015
		var c := centerline[j] + right_vectors[j] * ext_j - UP * 0.015
		var d := centerline[j] + right_vectors[j] * HALF_WIDTH - UP * 0.005
		_add_quad_uv(st, a, b, c, d,
			Vector2(0.0, float(step) * 0.35), Vector2(3.0, float(step) * 0.35),
			Vector2(3.0, float(step + 1) * 0.35), Vector2(0.0, float(step + 1) * 0.35))
		faces.append_array(_quad_faces(a, b, c, d))
	if faces.is_empty():
		return
	var mat := _road_material.duplicate() as StandardMaterial3D
	mat.albedo_color = Color(0.24, 0.40, 0.28)
	var mi := MeshInstance3D.new()
	mi.name = "RoggiaEscapeApronMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_add_static_surface("RoggiaEscapeApron", faces, 0.92, "escape_asphalt")


func _build_braking_markers() -> void:
	var board_mat := _simple_material(Color(0.95, 0.95, 0.93), 0.05, 0.55)
	var frame_mat := _simple_material(Color(0.05, 0.06, 0.08), 0.2, 0.5)
	var font_res: Font = load("res://assets/fonts/Rajdhani-Bold.ttf")

	# Turn 1 (Variante del Rettifilo) left-verge markers: 300, 200, 150, 100, 50.
	# For z in [-440, -540, -590] where pit lane occupies the left verge, mount cleanly
	# above the pit wall; for z in [-640, -690] place directly on the left grass verge.
	var t1_boards := [
		{"z": -440.0, "text": "300", "on_pit_wall": true},
		{"z": -540.0, "text": "200", "on_pit_wall": true},
		# The pit wall ends at PIT_WALL_Z_END = -585, so this marker stands on a
	# post at ground level instead of floating 0.95 m in the air.
	{"z": -590.0, "text": "150", "on_pit_wall": false},
		{"z": -640.0, "text": "100", "on_pit_wall": false},
		{"z": -690.0, "text": "50", "on_pit_wall": false},
	]
	for b in t1_boards:
		var bz: float = b["z"]
		var idx := _index_on_straight(bz)
		var base_pos := centerline[idx]
		var x_pos := -PIT_WALL_OFFSET - 0.17 if bool(b["on_pit_wall"]) else base_pos.x - HALF_WIDTH - 2.3
		var y_base := base_pos.y + (0.95 if bool(b["on_pit_wall"]) else 0.0)
		var fwd := tangents[idx]
		var yaw := atan2(-fwd.x, -fwd.z)
		_spawn_braking_board(Vector3(x_pos, y_base, bz), yaw, String(b["text"]), board_mat, frame_mat, font_res)

	# 150 / 100 / 50 boards before Roggia, Ascari, and Parabolica.
	var roggia_turn := _index_near(Vector3(650.0, 0.0, -1496.0) * LAYOUT_SCALE)
	var ascari_turn := _index_near(Vector3(348.0, 0.0, -320.0) * LAYOUT_SCALE)
	var parabolica_turn := _index_near(Vector3(232.0, 0.0, 745.0) * LAYOUT_SCALE)

	var corner_sets := [
		{"turn_idx": roggia_turn, "side": 1.0},
		{"turn_idx": ascari_turn, "side": 1.0},
		{"turn_idx": parabolica_turn, "side": -1.0},
	]
	var n := centerline.size()
	var dists := [
		{"samples": 75, "text": "150"},
		{"samples": 50, "text": "100"},
		{"samples": 25, "text": "50"},
	]
	for cs in corner_sets:
		var turn_idx: int = cs["turn_idx"]
		var side: float = cs["side"]
		for d in dists:
			var idx := wrapi(turn_idx - int(d["samples"]), 0, n)
			var pos := centerline[idx] + right_vectors[idx] * side * (HALF_WIDTH + 2.3)
			var fwd := tangents[idx]
			var yaw := atan2(-fwd.x, -fwd.z)
			_spawn_braking_board(pos, yaw, String(d["text"]), board_mat, frame_mat, font_res)


func _spawn_braking_board(pos: Vector3, yaw: float, text: String, board_mat: Material,
		frame_mat: Material, font_res: Font) -> void:
	var board := Node3D.new()
	board.position = pos
	board.rotation.y = yaw
	add_child(board)
	for px in [-0.55, 0.55]:
		_add_box(board, Vector3(0.08, 0.9, 0.08), Vector3(px, 0.45, 0.0), frame_mat)
	_add_box(board, Vector3(1.56, 1.04, 0.06), Vector3(0.0, 1.15, 0.0), frame_mat)
	_add_box(board, Vector3(1.44, 0.92, 0.08), Vector3(0.0, 1.15, 0.0), board_mat)
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font = font_res
	lbl.font_size = 112
	lbl.pixel_size = 0.0055
	lbl.modulate = Color(0.05, 0.05, 0.07)
	lbl.position = Vector3(0.0, 1.15, 0.05)
	board.add_child(lbl)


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

	# Pit wall between track and pit lane (z = 335.0 down to -585.0).
	var wall := StaticBody3D.new()
	wall.name = "PitWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	wall.set_meta("surface_grip", 1.0)
	wall.set_meta("surface_type", "wall")
	add_child(wall)
	var wall_st := SurfaceTool.new()
	wall_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := PIT_WALL_Z_START
	while z > PIT_WALL_Z_END:
		var z_next := maxf(PIT_WALL_Z_END, z - 8.0)
		var y0 := _straight_y_at(z)
		var x0 := -PIT_WALL_OFFSET
		var x1 := x0 - 0.35
		var h := 0.92
		var a := Vector3(x0, y0 - 0.1, z)
		var b := Vector3(x0, y0 + h, z)
		var c := Vector3(x0, y0 + h, z_next)
		var d := Vector3(x0, y0 - 0.1, z_next)
		_add_colored_quad(wall_st, a, b, c, d, Color(0.86, 0.87, 0.86))
		var e := Vector3(x1, y0 + h, z_next)
		_add_colored_quad(wall_st, d, c, e, Vector3(x1, y0 - 0.1, z_next), Color(0.72, 0.73, 0.72))
		var wshape := CollisionShape3D.new()
		var wbox := BoxShape3D.new()
		var seg_len := z - z_next
		wbox.size = Vector3(0.35, 1.0, seg_len)
		wshape.shape = wbox
		wshape.position = Vector3(-PIT_WALL_OFFSET - 0.17, _straight_y_at((z + z_next) * 0.5) + 0.35, (z + z_next) * 0.5)
		wall.add_child(wshape)
		z = z_next
	wall_st.generate_normals()
	var wall_mi := MeshInstance3D.new()
	wall_mi.mesh = wall_st.commit()
	wall_mi.material_override = _wall_material
	wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall_mi)

	# Team pit wall furniture (monitors, timing stands) within pit wall z bounds.
	for k in 10:
		var zz := 315.0 - float(k) * 95.0
		var y0 := _straight_y_at(zz)
		_add_box(self, Vector3(0.4, 0.45, 0.7), Vector3(-PIT_WALL_OFFSET + 0.2, y0 + 1.15, zz), _simple_material(Color(0.05, 0.06, 0.08), 0.2, 0.5))

	# Pit lane entry / exit signs.
	_add_trackside_sign(Vector3(-10.5, _straight_y_at(365.0) + 2.4, 365.0), -PI * 0.5, "PIT IN", Color(1.0, 0.5, 0.06))
	_add_trackside_sign(Vector3(-10.5, _straight_y_at(-605.0) + 2.4, -605.0), -PI * 0.5, "PIT OUT", Color(0.25, 0.9, 1.0))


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
	if _concrete_albedo != null:
		mat.albedo_texture = _concrete_albedo
		mat.albedo_color = Color(1.0, 1.0, 1.0)
		mat.roughness = 1.0
		mat.metallic = 0.0
		mat.metallic_specular = 0.5
		mat.uv1_scale = Vector3(2.2, 2.2, 1.0)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_apply_pbr_maps(mat, _concrete_normal, _concrete_orm, 0.85)
	else:
		mat.albedo_texture = _asphalt_tex
		mat.albedo_color = Color(0.66, 0.67, 0.68)
		mat.roughness = 0.96
	_paddock_material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Paddock"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Keep the paddock behind the pit wall distinct from the racing surface:
	# tagging it "asphalt" made track-limits logic treat it as on-track.
	_add_static_surface("Paddock", faces, 0.9, "paddock")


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
			var extra_i := _roggia_apron_extra(i) if side > 0.0 else 0.0
			var extra_j := _roggia_apron_extra(j) if side > 0.0 else 0.0
			var inner_off_i := HALF_WIDTH + RUNOFF_WIDTH + WALL_THICKNESS + extra_i
			var inner_off_j := HALF_WIDTH + RUNOFF_WIDTH + WALL_THICKNESS + extra_j
			var a := centerline[i] + right_vectors[i] * side * inner_off_i - UP * 0.25
			var b := centerline[i] + right_vectors[i] * side * maxf(outer_offs[i], inner_off_i + 16.0) - UP * 3.6
			var c := centerline[j] + right_vectors[j] * side * maxf(outer_offs[j], inner_off_j + 16.0) - UP * 3.6
			var d := centerline[j] + right_vectors[j] * side * inner_off_j - UP * 0.25
			var v_i := cumulative_distance[i] / 7.0
			var v_j := cumulative_distance[j] / 7.0
			if j == 0:
				v_j = track_length / 7.0
			var c_i := _grass_macro_color(cumulative_distance[i], i, side + 2.0)
			var c_j := _grass_macro_color(cumulative_distance[i] + centerline[i].distance_to(centerline[j]), j, side + 2.0)
			if side > 0.0:
				_add_quad_uv_c(st, a, b, c, d, Vector2(0, v_i), Vector2(4, v_i), Vector2(4, v_j), Vector2(0, v_j), c_i, c_i, c_j, c_j)
			else:
				_add_quad_uv_c(st, a, d, c, b, Vector2(0, v_i), Vector2(0, v_j), Vector2(4, v_j), Vector2(4, v_i), c_i, c_j, c_j, c_i)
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
	if _pbr_grass:
		far_mat = _grass_material.duplicate() as StandardMaterial3D
		far_mat.vertex_color_use_as_albedo = false
		far_mat.uv1_scale = Vector3(70.0, 70.0, 1.0)
		far_mat.albedo_color = Color(0.55, 0.65, 0.51)
		far_mat.roughness = 1.0
	else:
		far_mat.albedo_color = Color(0.15, 0.20, 0.12)
		far_mat.roughness = 1.0
	_far_material = far_mat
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

	# Pit garages behind the pit lane.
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
		# Match the visible garage mesh (world x -27.9..-17.3, y 0..9.08).
		# The old box was shifted 3.8 m behind the building, leaving the front
		# 4.5 m non-solid so cars could drive into the visible door.
		gbox.size = Vector3(10.6, 9.1, 10.3)
		gs.shape = gbox
		gs.position = Vector3(PIT_GARAGE_X, y + 4.55, z)
		garage_shape.add_child(gs)
		add_child(garage_shape)

	# Hospitality blocks behind the garages.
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
		var idx := _index_near(Vector3(146.0, 0.0, 852.0) * LAYOUT_SCALE)
		var stand2 := RECORD_STAND_SCENE.instantiate() as Node3D
		var p := centerline[idx] + right_vectors[idx] * 25.0
		stand2.position = p
		stand2.rotation.y = _yaw_facing_track(idx)
		stand2.scale = Vector3(1.8, 1.3, 1.3)
		add_child(stand2)

	# Tyre barriers on the outside of Lesmo 1 and Parabolica.
	var tyre_specs := [
		{"pos": Vector3(992.0, 0.0, -1570.0) * LAYOUT_SCALE, "side": -1.0},
		{"pos": Vector3(146.0, 0.0, 852.0) * LAYOUT_SCALE, "side": 1.0},
	]
	for ts in tyre_specs:
		var idx := _index_near(ts["pos"])
		var tp := centerline[idx] + right_vectors[idx] * float(ts["side"]) * (HALF_WIDTH + RUNOFF_WIDTH + 1.0)
		var tw := TIRE_WALL_SCENE.instantiate() as Node3D
		tw.position = tp
		tw.rotation.y = _yaw_along_track(idx)
		add_child(tw)

	# Catch fence sections above the east barrier on the main straight.
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_color = Color(0.52, 0.56, 0.58, 0.14)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	net_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	net_mat.disable_receive_shadows = true
	for k in 8:
		var z := 300.0 - float(k) * 60.0
		var fp := Vector3(HALF_WIDTH + RUNOFF_WIDTH + WALL_THICKNESS + 0.35, _straight_y_at(z), z)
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
	# Scene density follows the saved quality profile (applied on next launch,
	# like the grandstand count).
	var quality: int = 1
	var settings_node := get_node_or_null("/root/Settings")
	if settings_node and "quality" in settings_node:
		quality = int(settings_node.quality)
	var target_trees: int = [70, 120, 170][clampi(quality, 0, 2)]
	while placed < target_trees and attempts < 1800:
		attempts += 1
		var idx := rng.randi_range(0, centerline.size() - 1)
		if _is_main_straight_index(idx) or _is_t1_escape_wall_gap(idx) or _roggia_apron_extra(idx) > 0.0:
			continue
		if _near_pit_or_stands(centerline[idx]):
			continue
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var offset := rng.randf_range(28.0, 88.0)
		var base := centerline[idx] + right_vectors[idx] * side * offset
		if _is_excluded_prop_pos(base, 22.0):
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
	if p.x < 0.0 and p.z < PIT_Z_ENTRY + 15.0 and p.z > PIT_Z_EXIT - 15.0 and p.x > -110.0:
		return true
	if p.x > 0.0 and p.x < 90.0 and p.z < 200.0 and p.z > -450.0:
		return true
	return false


func _is_excluded_prop_pos(p: Vector3, min_clearance: float) -> bool:
	if _near_pit_or_stands(p):
		return true
	# Exclude entire T1 escape road complex + outer apron.
	if p.z < -705.0 and p.z > -915.0 and p.x > -36.0 and p.x < 48.0:
		return true
	var min_sq := min_clearance * min_clearance
	for k in range(0, centerline.size(), 2):
		var cp := centerline[k]
		if Vector2(p.x - cp.x, p.z - cp.z).length_squared() < min_sq:
			return true
	for ep in _escape_centerline:
		if Vector2(p.x - ep.x, p.z - ep.z).length_squared() < min_sq:
			return true
	for pp in pit_centerline:
		if Vector2(p.x - pp.x, p.z - pp.z).length_squared() < min_sq:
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
		for _iter in 24:
			var min_d := INF
			var closest_cp := center_xz
			for k in centerline.size():
				var cp := centerline[k]
				var cp_xz := Vector2(cp.x, cp.z)
				var d := pos_xz.distance_to(cp_xz)
				if d < min_d:
					min_d = d
					closest_cp = cp_xz
			if min_d >= h_rad + 560.0:
				break
			var push_dir := (pos_xz - closest_cp).normalized()
			if push_dir.length_squared() < 0.0001:
				push_dir = radial
			pos_xz += push_dir * (h_rad + 562.0 - min_d)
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
	_lamp_mat = lamp_mat

	var tower_z: Array[float] = [-30.0, -190.0, -390.0, -610.0, 280.0, 90.0]
	for side: float in [-1.0, 1.0]:
		for z in tower_z:
			if side > 0.0 and z > -380.0:
				# East side already has the grandstands near the start.
				continue
			var tx := 21.0 if side > 0.0 else -34.5
			var p := Vector3(tx, _straight_y_at(z), z)
			var lit := (side < 0.0 and z > -700.0) or (side > 0.0 and z <= -380.0)
			_add_light_tower(p, pole_mat, lamp_mat, lit)
	# Two corner floodlights (Curva Grande & Parabolica infield).
	for pos in [Vector3(156.0, 0.0, -1245.0), Vector3(146.0, 0.0, 852.0)]:
		var idx := _index_near(pos * LAYOUT_SCALE)
		var p := centerline[idx] - right_vectors[idx] * 24.0
		if not _is_excluded_prop_pos(p, 18.0):
			_add_light_tower(p, pole_mat, lamp_mat, true)
	# T1 braking zone / chicane: twin infield floodlights so the first corner
	# stays drivable at night beyond the main-straight tower pools.
	var t1_idx := _index_near(Vector3(12.0, 0.0, -770.0))
	var t1_c := centerline[t1_idx]
	_add_light_tower(t1_c + right_vectors[t1_idx] * 25.0 + UP * 0.2, pole_mat, lamp_mat, true)
	_add_light_tower(t1_c - right_vectors[t1_idx] * 25.0 + UP * 0.2, pole_mat, lamp_mat, true)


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
		light.add_to_group("floodlights")
		_floodlights.append(light)
		tower.add_child(light)


func _build_sponsors() -> void:
	var board_dark := _simple_material(Color(0.04, 0.05, 0.07), 0.2, 0.45)
	var accents: Array[Color] = [Color(1.0, 0.38, 0.05), Color(0.25, 0.86, 1.0), Color(0.94, 0.94, 0.92)]
	# Fictional sponsors only (no real-world brands).
	var texts: Array[String] = ["FLYBY", "MOTORSPORTS", "VELOCE", "23", "APEX V10", "MONZA"]
	var spots: Array[int] = [640, 780, 960, 1060, 1200, 1340, 1480, 1660, 1840, 2020, 2200, 2380]
	for k in spots.size():
		var idx := spots[k]
		if idx >= centerline.size():
			continue
		if _is_main_straight_index(idx) or _is_t1_escape_wall_gap(idx) or _roggia_apron_extra(idx) > 0.0:
			continue
		if _near_pit_or_stands(centerline[idx]):
			continue
		var side := -1.0 if k % 2 == 0 else 1.0
		var p := centerline[idx] + right_vectors[idx] * side * (HALF_WIDTH + RUNOFF_WIDTH + 2.2)
		if _is_excluded_prop_pos(p, 14.0):
			continue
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
	for idx in [700, 960, 1100, 1400, 1700, 2000, 2300, 2600]:
		if idx >= centerline.size():
			continue
		if _is_main_straight_index(idx) or _is_t1_escape_wall_gap(idx) or _roggia_apron_extra(idx) > 0.0:
			continue
		if _near_pit_or_stands(centerline[idx]):
			continue
		var p := centerline[idx] + right_vectors[idx] * (HALF_WIDTH + RUNOFF_WIDTH + 5.0)
		if _is_excluded_prop_pos(p, 16.0):
			continue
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
	for idx in [500, 720, 980, 1120, 1320, 1580, 1880, 2450]:
		if idx >= centerline.size():
			continue
		if _is_main_straight_index(idx) or _is_t1_escape_wall_gap(idx) or _roggia_apron_extra(idx) > 0.0:
			continue
		var p := centerline[idx] + right_vectors[idx] * (HALF_WIDTH + RUNOFF_WIDTH + 1.0)
		if _is_excluded_prop_pos(p, 14.0):
			continue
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
	# Keep the title panel clear of the top row of start lamps (bottom edge
	# was at 5.33 in gantry space while that row spans 5.24-5.56).
	title.position = Vector3(0, y + 6.92, 0.66)
	gantry.add_child(title)

	var subtitle := Label3D.new()
	subtitle.text = "MONZA  ·  GT PROTOTYPE"
	subtitle.font = load("res://assets/fonts/TitilliumWeb-SemiBold.ttf")
	subtitle.font_size = 44
	subtitle.pixel_size = 0.006
	subtitle.modulate = Color(1.0, 0.45, 0.1)
	subtitle.position = Vector3(0, y + 6.32, 0.67)
	gantry.add_child(subtitle)

	var panel := MeshInstance3D.new()
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(10.4, 1.9, 0.18)
	panel.mesh = panel_mesh
	panel.position = Vector3(0, y + 6.66, 0.55)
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


func _is_t1_escape_wall_gap(index: int) -> bool:
	var p := centerline[wrapi(index, 0, centerline.size())]
	return p.z <= T1_ESCAPE_Z_START and p.z >= T1_ESCAPE_Z_END and p.x < T1_ESCAPE_X_LIMIT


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


## Same winding as _add_quad_uv, but with a per-corner vertex colour (used for
## large-scale albedo variation baked into the road/grass meshes).
func _add_quad_uv_c(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2,
		ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	st.set_color(ca); st.set_uv(ua); st.add_vertex(a)
	st.set_color(cc); st.set_uv(uc); st.add_vertex(c)
	st.set_color(cb); st.set_uv(ub); st.add_vertex(b)
	st.set_color(ca); st.set_uv(ua); st.add_vertex(a)
	st.set_color(cd); st.set_uv(ud); st.add_vertex(d)
	st.set_color(cc); st.set_uv(uc); st.add_vertex(c)


## Same winding as _add_colored_quad, with UVs (kerb paint wear / normal map).
func _add_colored_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		color: Color, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_color(color); st.set_uv(ua); st.add_vertex(a)
	st.set_color(color); st.set_uv(uc); st.add_vertex(c)
	st.set_color(color); st.set_uv(ub); st.add_vertex(b)
	st.set_color(color); st.set_uv(ua); st.add_vertex(a)
	st.set_color(color); st.set_uv(ud); st.add_vertex(d)
	st.set_color(color); st.set_uv(uc); st.add_vertex(c)


## Large-scale colour drift along the lap so the asphalt never reads as one
## flat grey over hundreds of metres (breaks up the 6 m tiling).
func _road_macro_color(s: float) -> Color:
	var t := s * 0.0042
	var v := 0.90 + 0.075 * sin(t * 1.7 + 0.3) + 0.045 * sin(t * 0.61 + 1.9) + 0.028 * sin(t * 3.9 + 0.4)
	var warm := 0.035 * sin(t * 0.43 + 0.7)
	return Color(clampf(v + warm, 0.62, 1.12), clampf(v, 0.62, 1.12), clampf(v - warm * 0.7, 0.62, 1.12), 1.0)


## Large-scale grass variation: lush green cool patches mixing with sun-dried
## warm patches (vertex colour multiplies the mown-stripe albedo).
func _grass_macro_color(s: float, idx: int, side: float) -> Color:
	var t := s * 0.0021 + float(idx) * 0.173 + side * 1.37
	var v := 0.82 + 0.105 * sin(t * 3.1) + 0.06 * sin(t * 8.7 + 1.1) + 0.032 * sin(t * 19.0 + 0.6)
	var dry := 0.5 + 0.5 * sin(t * 2.3 + 0.8)
	dry = dry * dry
	return Color(clampf(v + 0.06 * dry, 0.52, 1.06), clampf(v + 0.005 * dry, 0.56, 1.04), clampf(v - 0.07 * dry, 0.46, 1.0), 1.0)


func _gravel_macro_color(s: float, side: float) -> Color:
	var t := s * 0.003 + side * 2.1
	var v := 0.88 + 0.10 * sin(t * 2.7 + 0.5) + 0.05 * sin(t * 7.3)
	return Color(clampf(v + 0.03, 0.66, 1.08), clampf(v, 0.66, 1.08), clampf(v - 0.04, 0.6, 1.04), 1.0)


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
	# Use the real pit-lane extents (entry taper z=380 .. exit z=-620). The old
	# 360/-615 box dropped the first 20 m and last 5 m of the lane.
	return pos.x < -6.0 and pos.x > -18.0 and pos.z < PIT_Z_ENTRY and pos.z > PIT_Z_EXIT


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
