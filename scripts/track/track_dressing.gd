extends Node3D
## Flyby Motorsports - trackside dressing / race-broadcast atmosphere.
## Built at runtime by main.gd after the track; never changes collision
## surfaces. Draw-call budget: ~15 extra calls total:
##   * Atlas billboards  -> 1 merged mesh / 1 material (branding_atlas.png)
##   * LED ribbons       -> 1 merged mesh / 1 shader
##   * Crowd             -> 1 MultiMesh (thousands of spectators, visible count by quality)
##   * Flags + poles     -> 2 MultiMesh (waving flag shader)
##   * Grid markers      -> 1 merged mesh
##   * Mountain skyline  -> 1 merged mesh (faceted ridge ring)
##   * Broadcast blimp   -> a handful of primitives + 2 Label3D
## Reacts to Settings.changed (time_of_day / weather / quality) for light levels.

const ATLAS_PATH := "res://assets/textures/branding_atlas.png"
const LED_SHADER_PATH := "res://scripts/shaders/led_strip.gdshader"
const FLAG_SHADER_PATH := "res://scripts/shaders/flag.gdshader"
const GLOW_TEX_PATH := "res://assets/textures/fx_glow.png"
const PIT_WALL_X := -7.05
const EAST_BARRIER_X := 16.05
const GRANDSTAND_Z: Array[float] = [-45.0, -115.0, -185.0]

var _track: RaceTrack
var _settings: Node
var _tod := "day"
var _weather := "dry"
var _quality := 1

var _bill_mat: StandardMaterial3D
var _led_mat: ShaderMaterial
var _flag_mat: ShaderMaterial
var _crowd_mat: StandardMaterial3D
var _mountain_mat: StandardMaterial3D
var _crowd_mm: MultiMesh
var _crowd_total := 0
var _flags_mm: MultiMesh
var _flag_count := 20
var _blimp: Node3D
var _blimp_labels: Array[Label3D] = []
var _beacons: Array[MeshInstance3D] = []
var _beacon_mats: Array[StandardMaterial3D] = []
var _blimp_time := 0.0
var _center := Vector2.ZERO
var _apply_count := 0
var _apply_quality_pending := false
var _stats := {"billboards": 0, "led_segments": 0, "crowd": 0, "flags": 0, "mountain_segments": 0}


func _ready() -> void:
	_track = get_parent().get_node_or_null("Track") as RaceTrack
	if _track == null or _track.centerline.is_empty():
		push_warning("TrackDressing: track not ready, skipping dressing")
		set_process(false)
		return
	_settings = get_node_or_null("/root/Settings")
	_center = _track.call("_track_center_xz") as Vector2
	_read_settings()
	_build_billboards()
	_build_led_ribbons()
	_build_crowd()
	_build_flags()
	_build_grid_markers()
	_build_mountains()
	_build_blimp()
	if _settings and _settings.has_signal("changed"):
		_settings.changed.connect(_on_settings_changed)
	_apply_quality()
	_apply_preset()


func _process(delta: float) -> void:
	if _blimp and _blimp.visible:
		_blimp_time += delta
		var ang := -PI * 0.5 + _blimp_time * 0.045
		var px := _center.x + cos(ang) * 520.0
		var pz := _center.y - 80.0 + sin(ang) * 420.0
		var py := 182.0 + sin(_blimp_time * 0.33) * 6.0
		_blimp.position = Vector3(px, py, pz)
		var vx := -sin(ang) * 520.0
		var vz := cos(ang) * 420.0
		_blimp.rotation.y = atan2(-vx, -vz)
		_blimp.rotation.z = sin(_blimp_time * 0.4) * 0.035
		_blimp.rotation.x = sin(_blimp_time * 0.27) * 0.025
		for i in _beacons.size():
			var pulse := 0.55 + 0.45 * sin(_blimp_time * (3.0 if i == 0 else 2.3) + float(i) * 1.7)
			_beacons[i].scale = Vector3.ONE * (0.7 + pulse * 0.8)
			if i < _beacon_mats.size():
				_beacon_mats[i].albedo_color.a = 0.45 + pulse * 0.55


func _read_settings() -> void:
	if _settings == null:
		return
	if "time_of_day" in _settings:
		_tod = String(_settings.get("time_of_day"))
	if "weather" in _settings:
		_weather = String(_settings.get("weather"))
	if "quality" in _settings:
		_quality = clampi(int(_settings.get("quality")), 0, 2)


func _on_settings_changed() -> void:
	var prev_tod := _tod
	var prev_weather := _weather
	var prev_quality := _quality
	_read_settings()
	_apply_quality()
	_apply_preset()


func _straight_y(z: float) -> float:
	return float(_track.call("_straight_y_at", z))


# ---------------------------------------------------------------------------
# 1. Atlas billboards (single merged mesh)
# ---------------------------------------------------------------------------
func _build_billboards() -> void:
	var atlas := load(ATLAS_PATH) as Texture2D if ResourceLoader.exists(ATLAS_PATH) else null
	if atlas == null:
		return
	_bill_mat = StandardMaterial3D.new()
	_bill_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bill_mat.albedo_texture = atlas
	_bill_mat.albedo_color = Color(1, 1, 1, 1)
	_bill_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bill_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_bill_mat.disable_receive_shadows = true

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	# --- pit wall: boards face the racing surface (+X), leaders on the left ---
	var z := 318.0
	var k := 0
	while z > -574.0:
		var y: float = _straight_y(z) + 1.72
		_add_board(st, Vector3(PIT_WALL_X, y, z), Vector3(1, 0, 0), 4.2, 1.05, k % 8)
		count += 1
		k += 1
		z -= 28.0
	# --- east catch-fence: bigger boards facing the track (-X) ---------------
	z = 316.0
	k = 3
	while z > -574.0:
		var y: float = _straight_y(z) + 1.95
		_add_board(st, Vector3(EAST_BARRIER_X, y, z), Vector3(-1, 0, 0), 7.4, 1.85, k % 8)
		count += 1
		k += 1
		z -= 28.0
	# --- three hero boards on the pit garage roofs ---------------------------
	var hero_panels: Array[int] = [0, 1, 2]
	var garage_z: Array[float] = [-70.0, -150.0, -230.0]
	for i in hero_panels.size():
		var gz: float = garage_z[i]
		var gy: float = _straight_y(gz) + 9.95
		_add_board(st, Vector3(-17.0, gy, gz), Vector3(1, 0, 0), 11.6, 2.9, hero_panels[i])
		count += 1
	var mi := MeshInstance3D.new()
	mi.name = "AtlasBillboards"
	mi.mesh = st.commit()
	mi.material_override = _bill_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_stats["billboards"] = count


func _add_board(st: SurfaceTool, center: Vector3, normal: Vector3, w: float, h: float, panel: int) -> void:
	var n := normal.normalized()
	var r := Vector3.UP.cross(n).normalized()
	var u := Vector3.UP
	var tl := center - r * (w * 0.5) + u * (h * 0.5)
	var tr := center + r * (w * 0.5) + u * (h * 0.5)
	var br := center + r * (w * 0.5) - u * (h * 0.5)
	var bl := center - r * (w * 0.5) - u * (h * 0.5)
	var col := panel % 2
	var row := int(panel / 2) % 4
	var u0 := float(col) * 0.5
	var u1 := u0 + 0.5
	var v0 := float(row) * 0.25
	var v1 := v0 + 0.25
	_board_vertex(st, tl, Vector2(u0, v0), n)
	_board_vertex(st, tr, Vector2(u1, v0), n)
	_board_vertex(st, br, Vector2(u1, v1), n)
	_board_vertex(st, tl, Vector2(u0, v0), n)
	_board_vertex(st, br, Vector2(u1, v1), n)
	_board_vertex(st, bl, Vector2(u0, v1), n)


func _board_vertex(st: SurfaceTool, p: Vector3, uv: Vector2, n: Vector3) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_color(Color.WHITE)
	st.add_vertex(p)


# ---------------------------------------------------------------------------
# 2. Animated LED ribbons (single merged mesh)
# ---------------------------------------------------------------------------
func _build_led_ribbons() -> void:
	var sh := load(LED_SHADER_PATH) as Shader if ResourceLoader.exists(LED_SHADER_PATH) else null
	if sh == null:
		return
	_led_mat = ShaderMaterial.new()
	_led_mat.shader = sh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 0
	# pit wall top ribbon (faces the track)
	var z := 328.0
	while z > -576.0:
		var zn := maxf(z - 6.0, -576.0)
		var y := _straight_y(z) + 1.085
		var yn := _straight_y(zn) + 1.085
		var u0 := (328.0 - z) / 4.0
		var u1 := (328.0 - zn) / 4.0
		_ribbon_quad(st, Vector3(-7.28, y + 0.06, z), Vector3(-7.28, y - 0.06, z),
			Vector3(-7.28, yn - 0.06, zn), Vector3(-7.28, yn + 0.06, zn), u0, u1, 0.0, 1.0)
		segs += 1
		z = zn
	# east barrier ribbon
	z = 328.0
	while z > -576.0:
		var zn := maxf(z - 6.0, -576.0)
		var y := _straight_y(z) + 1.0
		var yn := _straight_y(zn) + 1.0
		var u0 := (328.0 - z) / 4.0
		var u1 := (328.0 - zn) / 4.0
		_ribbon_quad(st, Vector3(16.10, y + 0.065, z), Vector3(16.10, y - 0.065, z),
			Vector3(16.10, yn - 0.065, zn), Vector3(16.10, yn + 0.065, zn), u0, u1, 0.0, 1.0)
		segs += 1
		z = zn
	# start/finish gantry crown LED (faces the starting grid, +Z)
	var sy := _track.centerline[_track.start_index].y
	var gy := sy + 7.62
	var gz := 0.38
	_ribbon_quad(st, Vector3(-8.2, gy + 0.17, gz), Vector3(-8.2, gy - 0.17, gz),
		Vector3(8.2, gy - 0.17, gz), Vector3(8.2, gy + 0.17, gz), 0.0, 4.2, 0.0, 1.0)
	segs += 1
	# vertical gantry pylons
	for side: float in [-1.0, 1.0]:
		var gx := 7.95 * side
		_ribbon_quad(st, Vector3(gx - 0.16, sy + 7.45, gz), Vector3(gx - 0.16, sy + 6.15, gz),
			Vector3(gx + 0.16, sy + 6.15, gz), Vector3(gx + 0.16, sy + 7.45, gz), 0.0, 0.4, 0.0, 1.0)
		segs += 1
	var mi := MeshInstance3D.new()
	mi.name = "LedRibbons"
	mi.mesh = st.commit()
	mi.material_override = _led_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_stats["led_segments"] = segs


func _ribbon_quad(st: SurfaceTool, tl: Vector3, bl: Vector3, br: Vector3, tr: Vector3,
		u0: float, u1: float, v0: float, v1: float) -> void:
	var n := Vector3.UP
	st.set_normal(n); st.set_uv(Vector2(u0, v0)); st.set_color(Color.WHITE); st.add_vertex(tl)
	st.set_normal(n); st.set_uv(Vector2(u0, v1)); st.set_color(Color.WHITE); st.add_vertex(bl)
	st.set_normal(n); st.set_uv(Vector2(u1, v1)); st.set_color(Color.WHITE); st.add_vertex(br)
	st.set_normal(n); st.set_uv(Vector2(u0, v0)); st.set_color(Color.WHITE); st.add_vertex(tl)
	st.set_normal(n); st.set_uv(Vector2(u1, v1)); st.set_color(Color.WHITE); st.add_vertex(br)
	st.set_normal(n); st.set_uv(Vector2(u1, v0)); st.set_color(Color.WHITE); st.add_vertex(tr)


# ---------------------------------------------------------------------------
# 3. Crowd (MultiMesh)
# ---------------------------------------------------------------------------
func _build_crowd() -> void:
	var palette: Array[Color] = [
		Color(1.0, 0.36, 0.05), Color(0.95, 0.12, 0.10), Color(0.96, 0.96, 0.92),
		Color(0.08, 0.72, 0.90), Color(1.0, 0.82, 0.12), Color(0.12, 0.22, 0.62),
		Color(0.05, 0.62, 0.42), Color(0.86, 0.18, 0.62), Color(0.28, 0.28, 0.34),
		Color(0.98, 0.55, 0.30), Color(0.45, 0.78, 0.92), Color(0.75, 0.12, 0.20),
		Color(0.95, 0.90, 0.72), Color(0.35, 0.25, 0.72),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 230519
	var rows := 11
	var cols := 88
	var stands := GRANDSTAND_Z.size()
	_crowd_total = rows * stands * cols
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var body := CapsuleMesh.new()
	body.radius = 0.185
	body.height = 0.74
	body.radial_segments = 5
	body.rings = 2
	mm.mesh = body
	mm.instance_count = _crowd_total
	var idx := 0
	for row in rows:
		for s in stands:
			var zc := GRANDSTAND_Z[s]
			var y_base := _straight_y(zc)
			for c in cols:
				var x := 20.35 + float(row) * 0.86 + rng.randf_range(-0.06, 0.06)
				var y := y_base + 1.92 + float(row) * 0.50 + rng.randf_range(-0.04, 0.04)
				var z := zc - 27.5 + float(c) * 0.63 + rng.randf_range(-0.14, 0.14)
				var sc := rng.randf_range(0.84, 1.14)
				var tall := rng.randf_range(0.92, 1.06)
				# ~8% empty seats break up the mass.
				var seat := rng.randf()
				if seat < 0.08:
					sc *= 0.01
				var col := palette[rng.randi_range(0, palette.size() - 1)]
				# Member colours of the grandstand crowd lean towards FLYBY orange.
				if rng.randf() < 0.14:
					col = Color(1.0, 0.40, 0.08)
				col = col.lightened(rng.randf_range(-0.08, 0.10))
				var basis := Basis(Vector3.UP, rng.randf_range(-0.55, 0.55)).scaled(Vector3(sc, sc * tall, sc))
				mm.set_instance_transform(idx, Transform3D(basis, Vector3(x, y, z)))
				mm.set_instance_color(idx, Color(col.r, col.g, col.b, 1.0))
				idx += 1
	_crowd_mm = mm
	_crowd_mat = StandardMaterial3D.new()
	_crowd_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_crowd_mat.vertex_color_use_as_albedo = true
	_crowd_mat.albedo_color = Color.WHITE
	_crowd_mat.roughness = 0.9
	var mi := MultiMeshInstance3D.new()
	mi.name = "GrandstandCrowd"
	mi.multimesh = mm
	mi.material_override = _crowd_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 1200.0
	add_child(mi)
	_stats["crowd"] = _crowd_total


# ---------------------------------------------------------------------------
# 4. Waving flags + poles (2 MultiMeshes)
# ---------------------------------------------------------------------------
func _build_flags() -> void:
	var sh := load(FLAG_SHADER_PATH) as Shader if ResourceLoader.exists(FLAG_SHADER_PATH) else null
	if sh == null:
		return
	_flag_mat = ShaderMaterial.new()
	_flag_mat.shader = sh
	# --- flag cloth mesh: grid 8x4, pole edge at x=0, extends to +X ---------
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 9
	var ny := 5
	var fw := 1.7
	var fh := 1.05
	for iy in ny - 1:
		for ix in nx - 1:
			var x0 := fw * float(ix) / float(nx - 1)
			var x1 := fw * float(ix + 1) / float(nx - 1)
			var y0 := -fh * float(iy) / float(ny - 1)
			var y1 := -fh * float(iy + 1) / float(ny - 1)
			var u0 := float(ix) / float(nx - 1)
			var u1 := float(ix + 1) / float(nx - 1)
			var v0 := float(iy) / float(ny - 1)
			var v1 := float(iy + 1) / float(ny - 1)
			_flag_vertex(st, Vector3(x0, y0, 0), Vector2(u0, v0))
			_flag_vertex(st, Vector3(x0, y1, 0), Vector2(u0, v1))
			_flag_vertex(st, Vector3(x1, y1, 0), Vector2(u1, v1))
			_flag_vertex(st, Vector3(x0, y0, 0), Vector2(u0, v0))
			_flag_vertex(st, Vector3(x1, y1, 0), Vector2(u1, v1))
			_flag_vertex(st, Vector3(x1, y0, 0), Vector2(u1, v0))
	var flag_mesh := st.commit()

	var transforms: Array[Transform3D] = []
	var pole_transforms: Array[Transform3D] = []
	# East side: 14 flags behind the billboards on tall poles.
	for i in 14:
		var z := 290.0 - float(i) * 62.0
		var y := _straight_y(z) + 4.35
		transforms.append(Transform3D(Basis.IDENTITY, Vector3(16.85, y, z)))
		pole_transforms.append(Transform3D(Basis.IDENTITY, Vector3(16.85, y - 2.2, z)))
	# West pit-wall: 6 flags hanging over the pit lane (yaw PI).
	for i in 6:
		var z := 280.0 - float(i) * 110.0
		var y := _straight_y(z) + 3.85
		transforms.append(Transform3D(Basis(Vector3.UP, PI), Vector3(-7.75, y, z)))
		pole_transforms.append(Transform3D(Basis.IDENTITY, Vector3(-7.75, y - 2.2, z)))
	_flag_count = transforms.size()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = flag_mesh
	mm.instance_count = _flag_count
	var palette: Array[Color] = [
		Color(1.0, 0.36, 0.05), Color(0.05, 0.70, 0.90), Color(0.92, 0.10, 0.10),
		Color(1.0, 0.82, 0.10), Color(0.94, 0.94, 0.92), Color(0.08, 0.64, 0.32),
		Color(0.12, 0.24, 0.86), Color(0.58, 0.16, 0.82), Color(0.96, 0.46, 0.12),
		Color(0.10, 0.72, 0.62),
	]
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		var col := palette[i % palette.size()]
		var pats: Array[float] = [0.0, 0.5, 1.0]
		var pat: float = pats[i % 3]
		mm.set_instance_custom_data(i, Color(col.r, col.g, col.b, pat))
	_flags_mm = mm
	var fmi := MultiMeshInstance3D.new()
	fmi.name = "TracksideFlags"
	fmi.multimesh = mm
	fmi.material_override = _flag_mat
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fmi.visibility_range_end = 900.0
	add_child(fmi)

	# Poles
	var pole_mm := MultiMesh.new()
	pole_mm.transform_format = MultiMesh.TRANSFORM_3D
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.045
	cyl.bottom_radius = 0.065
	cyl.height = 4.4
	cyl.radial_segments = 5
	cyl.rings = 1
	pole_mm.mesh = cyl
	pole_mm.instance_count = pole_transforms.size()
	for i in pole_transforms.size():
		pole_mm.set_instance_transform(i, pole_transforms[i])
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.52, 0.55, 0.58)
	pole_mat.metallic = 0.65
	pole_mat.roughness = 0.38
	var pmi := MultiMeshInstance3D.new()
	pmi.name = "FlagPoles"
	pmi.multimesh = pole_mm
	pmi.material_override = pole_mat
	pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pmi.visibility_range_end = 900.0
	add_child(pmi)
	_stats["flags"] = _flag_count


func _flag_vertex(st: SurfaceTool, p: Vector3, uv: Vector2) -> void:
	st.set_normal(Vector3(0, 0, 1))
	st.set_uv(uv)
	st.set_color(Color.WHITE)
	st.add_vertex(p)


# ---------------------------------------------------------------------------
# 5. Starting grid slot brackets
# ---------------------------------------------------------------------------
func _build_grid_markers() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var warm := Color(0.92, 0.90, 0.82, 1.0)
	for k in 8:
		var zc := 12.0 + float(k) * 7.4
		var xc := 1.75 if k % 2 == 0 else -1.75
		var y := _straight_y(zc) + 0.042
		var half_w := 1.25
		var front := zc - 2.7
		var back := zc + 2.7
		# two side lines
		_grid_quad(st, xc - half_w - 0.055, front, xc - half_w + 0.055, back, y, warm)
		_grid_quad(st, xc + half_w - 0.055, front, xc + half_w + 0.055, back, y, warm)
		# front and rear bars
		_grid_quad(st, xc - half_w, front - 0.055, xc + half_w, front + 0.055, y, warm)
		_grid_quad(st, xc - half_w, back - 0.055, xc + half_w, back + 0.055, y, warm)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1, 1, 1, 1)
	var mi := MeshInstance3D.new()
	mi.name = "GridSlotMarkers"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _grid_quad(st: SurfaceTool, x0: float, z0: float, x1: float, z1: float, y: float, col: Color) -> void:
	var a := Vector3(x0, y, z0)
	var b := Vector3(x1, y, z0)
	var c := Vector3(x1, y, z1)
	var d := Vector3(x0, y, z1)
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.add_vertex(p)


# ---------------------------------------------------------------------------
# 6. Distant mountain skyline ring
# ---------------------------------------------------------------------------
func _mountain_height(angle: float) -> float:
	var n := (0.46 * sin(angle * 3.0 + 0.6) + 0.27 * sin(angle * 7.0 + 2.3)
		+ 0.17 * sin(angle * 13.0 + 0.2) + 0.10 * sin(angle * 23.0 + 1.1)
		+ 0.06 * sin(angle * 37.0 + 0.7))
	n += 0.32 * absf(sin(angle * 9.0 + 0.4)) - 0.12
	return clampf(270.0 + n * 330.0, 90.0, 690.0)


func _build_mountains() -> void:
	var segs := 168
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var forest := Color(0.11, 0.18, 0.17)
	var forest_dark := Color(0.075, 0.12, 0.13)
	var rock := Color(0.35, 0.38, 0.45)
	var snow := Color(0.88, 0.92, 0.97)
	var peaks: Array[Vector3] = []
	var inners: Array[Vector3] = []
	var outers: Array[Vector3] = []
	var peak_cols: Array[Color] = []
	var inner_cols: Array[Color] = []
	var outer_cols: Array[Color] = []
	var normals_v: Array[Vector3] = []
	for i in segs:
		var a := TAU * float(i) / float(segs)
		var h := _mountain_height(a)
		var r_peak := 2580.0 + 210.0 * sin(a * 5.0 + 1.2) + 110.0 * sin(a * 11.0 + 0.3)
		var r_in := r_peak - 620.0
		var r_out := r_peak + 760.0
		var dx := cos(a)
		var dz := sin(a)
		peaks.append(Vector3(_center.x + dx * r_peak, h - 8.0, _center.y + dz * r_peak))
		inners.append(Vector3(_center.x + dx * r_in, -32.0, _center.y + dz * r_in))
		outers.append(Vector3(_center.x + dx * r_out, -32.0, _center.y + dz * r_out))
		var pc := forest.lerp(rock, clampf((h - 160.0) / 240.0, 0.0, 1.0))
		pc = pc.lerp(snow, clampf((h - 470.0) / 170.0, 0.0, 1.0))
		peak_cols.append(pc)
		inner_cols.append(forest_dark.lerp(forest, 0.4 + 0.3 * sin(a * 17.0)))
		outer_cols.append(forest_dark)
		normals_v.append(Vector3(-dx * 0.72, 0.66, -dz * 0.72).normalized())
	for i in segs:
		var j := (i + 1) % segs
		# inner slope -> peak
		_mtn_vertex(st, inners[i], inner_cols[i], normals_v[i])
		_mtn_vertex(st, peaks[i], peak_cols[i], normals_v[i])
		_mtn_vertex(st, peaks[j], peak_cols[j], normals_v[j])
		_mtn_vertex(st, inners[i], inner_cols[i], normals_v[i])
		_mtn_vertex(st, peaks[j], peak_cols[j], normals_v[j])
		_mtn_vertex(st, inners[j], inner_cols[j], normals_v[j])
		# peak -> back slope
		_mtn_vertex(st, peaks[i], peak_cols[i] * 0.72, normals_v[i])
		_mtn_vertex(st, outers[i], outer_cols[i], normals_v[i])
		_mtn_vertex(st, outers[j], outer_cols[j], normals_v[j])
		_mtn_vertex(st, peaks[i], peak_cols[i] * 0.72, normals_v[i])
		_mtn_vertex(st, outers[j], outer_cols[j], normals_v[j])
		_mtn_vertex(st, peaks[j], peak_cols[j] * 0.72, normals_v[j])
	_mountain_mat = StandardMaterial3D.new()
	_mountain_mat.vertex_color_use_as_albedo = true
	_mountain_mat.albedo_color = Color.WHITE
	_mountain_mat.roughness = 1.0
	_mountain_mat.metallic = 0.0
	_mountain_mat.metallic_specular = 0.1
	_mountain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mountain_mat.disable_receive_shadows = true
	var mi := MeshInstance3D.new()
	mi.name = "MountainSkyline"
	mi.mesh = st.commit()
	mi.material_override = _mountain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_stats["mountain_segments"] = segs


func _mtn_vertex(st: SurfaceTool, p: Vector3, col: Color, n: Vector3) -> void:
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(p)


# ---------------------------------------------------------------------------
# 7. Broadcast blimp (orbiting, quality >= 1)
# ---------------------------------------------------------------------------
func _simple_mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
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
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_blimp() -> void:
	_blimp = Node3D.new()
	_blimp.name = "BroadcastBlimp"
	_blimp.position = Vector3(_center.x, 182.0, _center.y - 500.0)
	add_child(_blimp)
	var hull_mat := _simple_mat(Color(0.86, 0.88, 0.90), 0.15, 0.42)
	hull_mat.emission_enabled = true
	hull_mat.emission = Color(0.10, 0.12, 0.16)
	hull_mat.emission_energy_multiplier = 0.25
	var accent := _simple_mat(Color(1.0, 0.36, 0.05), 0.25, 0.45)
	accent.emission_enabled = true
	accent.emission = Color(0.85, 0.24, 0.02)
	accent.emission_energy_multiplier = 0.55
	var dark := _simple_mat(Color(0.06, 0.08, 0.12), 0.3, 0.5)
	dark.emission_enabled = true
	dark.emission = Color(0.05, 0.08, 0.14)
	dark.emission_energy_multiplier = 0.4

	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 20
	sphere.rings = 10
	hull.mesh = sphere
	hull.scale = Vector3(9.2, 9.2, 28.0)
	hull.material_override = hull_mat
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blimp.add_child(hull)
	# livery belt around the envelope
	var belt := MeshInstance3D.new()
	belt.name = "LiveryBelt"
	var torus := TorusMesh.new()
	torus.inner_radius = 8.92
	torus.outer_radius = 9.35
	torus.rings = 24
	torus.ring_segments = 6
	belt.mesh = torus
	belt.scale = Vector3(1.0, 1.0, 2.55)
	belt.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	belt.material_override = accent
	belt.position = Vector3(0, -0.4, -1.0)
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blimp.add_child(belt)
	# tail fins
	_add_box(_blimp, Vector3(10.5, 0.55, 7.2), Vector3(7.4, 0.4, 23.0), accent)
	_add_box(_blimp, Vector3(10.5, 0.55, 7.2), Vector3(-7.4, 0.4, 23.0), accent)
	_add_box(_blimp, Vector3(0.55, 9.6, 7.6), Vector3(0.0, 5.0, 23.4), accent)
	_add_box(_blimp, Vector3(0.55, 6.2, 6.0), Vector3(0.0, -3.9, 24.0), dark)
	# gondola
	_add_box(_blimp, Vector3(3.2, 2.1, 9.5), Vector3(0.0, -9.0, -1.5), dark)

	# side labels (FLYBY LIVE broadcast)
	var font := load("res://assets/fonts/Rajdhani-Bold.ttf") as Font
	for side: float in [-1.0, 1.0]:
		var lab := Label3D.new()
		lab.name = "BlimpLabel%s" % ("L" if side < 0.0 else "R")
		lab.text = "FLYBY LIVE"
		if font:
			lab.font = font
		lab.font_size = 180
		lab.pixel_size = 0.040
		lab.modulate = Color(1.0, 0.45, 0.10)
		lab.outline_size = 22
		lab.outline_modulate = Color(0.03, 0.05, 0.10)
		lab.shaded = false
		lab.double_sided = false
		lab.position = Vector3(side * 9.25, -0.2, -1.5)
		lab.rotation.y = side * PI * 0.5
		_blimp.add_child(lab)
		_blimp_labels.append(lab)

	# beacons: red top, white tail, amber belly
	var beacon_specs: Array = [
		[Vector3(0.0, 9.9, 20.0), Color(1.0, 0.12, 0.08, 0.95), 5.5],
		[Vector3(0.0, 0.0, -28.4), Color(1.0, 0.90, 0.70, 0.90), 4.5],
		[Vector3(0.0, -10.2, 2.0), Color(1.0, 0.55, 0.12, 0.85), 4.0],
	]
	var glow_tex := load(GLOW_TEX_PATH) as Texture2D if ResourceLoader.exists(GLOW_TEX_PATH) else null
	for spec in beacon_specs:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.disable_receive_shadows = true
		if glow_tex:
			mat.albedo_texture = glow_tex
		mat.albedo_color = spec[1]
		var mi := MeshInstance3D.new()
		var quad := QuadMesh.new()
		var sz: float = spec[2]
		quad.size = Vector2(sz, sz)
		quad.material = mat
		mi.mesh = quad
		mi.position = spec[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_blimp.add_child(mi)
		_beacons.append(mi)
		_beacon_mats.append(mat)


# ---------------------------------------------------------------------------
# Preset / quality application
# ---------------------------------------------------------------------------
func _apply_quality() -> void:
	var q := _quality
	if _crowd_mm:
		var fracs: Array[float] = [0.28, 0.62, 1.0]
		_crowd_mm.visible_instance_count = maxi(1, int(float(_crowd_total) * fracs[q]))
	if _flags_mm:
		var counts: Array[int] = [10, 15, _flag_count]
		_flags_mm.visible_instance_count = mini(_flag_count, counts[q])
	if _blimp:
		_blimp.visible = q >= 1
	if _led_mat:
		_led_mat.set_shader_parameter("brightness", [0.95, 1.15, 1.3][q])


func _apply_preset() -> void:
	_apply_count += 1
	var night := _tod == "night"
	var rain := _weather == "rain"
	var sunset := _tod == "sunset"
	if _bill_mat:
		if night:
			_bill_mat.albedo_color = Color(0.96, 0.97, 1.0, 1.0)
		elif rain:
			_bill_mat.albedo_color = Color(0.80, 0.85, 0.92, 1.0)
		elif sunset:
			_bill_mat.albedo_color = Color(0.98, 0.94, 0.90, 1.0)
		else:
			_bill_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	if _led_mat:
		_led_mat.set_shader_parameter("night_boost", 1.0 if night else (0.35 if sunset else 0.0))
		_led_mat.set_shader_parameter("brightness", [0.90, 1.12, 1.28][_quality] * (1.12 if night else 1.0))
	if _flag_mat:
		_flag_mat.set_shader_parameter("light_level", 0.72 if night else (0.78 if rain else (0.94 if sunset else 1.0)))
	if _crowd_mat:
		if night:
			_crowd_mat.albedo_color = Color(0.52, 0.58, 0.80, 1.0)
		elif rain:
			_crowd_mat.albedo_color = Color(0.70, 0.74, 0.82, 1.0)
		elif sunset:
			_crowd_mat.albedo_color = Color(1.0, 0.86, 0.76, 1.0)
		else:
			_crowd_mat.albedo_color = Color(0.86, 0.86, 0.88, 1.0)
	if _mountain_mat:
		if night:
			_mountain_mat.albedo_color = Color(0.44, 0.55, 0.85, 1.0)
		elif rain:
			_mountain_mat.albedo_color = Color(0.66, 0.72, 0.80, 1.0)
		elif sunset:
			_mountain_mat.albedo_color = Color(1.06, 0.86, 0.76, 1.0)
		else:
			_mountain_mat.albedo_color = Color(0.92, 0.96, 1.0, 1.0)
	if _blimp:
		var hull_emis := 0.85 if night else 0.25
		for c in _blimp.get_children():
			if c is MeshInstance3D and c.mesh is SphereMesh:
				var hm := (c as MeshInstance3D).material_override as StandardMaterial3D
				if hm:
					hm.emission_energy_multiplier = hull_emis


func get_dressing_state() -> Dictionary:
	var st := _stats.duplicate()
	st["time_of_day"] = _tod
	st["weather"] = _weather
	st["quality"] = _quality
	st["apply_count"] = _apply_count
	st["crowd_visible"] = _crowd_mm.visible_instance_count if _crowd_mm else 0
	st["flags_visible"] = _flags_mm.visible_instance_count if _flags_mm else 0
	st["blimp_visible"] = _blimp.visible if _blimp else false
	st["led_brightness"] = _led_mat.get_shader_parameter("brightness") if _led_mat else 0.0
	return st
