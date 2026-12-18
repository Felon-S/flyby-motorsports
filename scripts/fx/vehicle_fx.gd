extends Node3D
## Flyby Motorsports - vehicle VFX driven by real PrototypeCar telemetry.
## Added by main.gd in _ready() (not an autoload, car.gd untouched).
##
## * tyre smoke on the four contact patches from w.skid / w.slip_ratio
## * off-track dust / gravel rooster tails from w.surface_name ("grass"/"gravel")
## * high-speed air streaks ahead of the car (quality >= 1)
## * exhaust flame / backfire on downshifts + overrun at the limiter
## * glowing brake discs at night (brake heat model)
## * rain tyre spray behind the rear axle (Settings.weather == "rain")
## * headlights (SpotLight3D + additive glow sprites) and red tail/brake lights
## All particle systems are CPUParticles3D (GL Compatibility safe).

const FX_TEX := "res://assets/textures/%s.png"
const SMOKE_STAGES := 0.10

var car: Node

var _smoke: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _spray: CPUParticles3D
var _flames: Array[CPUParticles3D] = []
var _streaks: CPUParticles3D
var _discs: Array[MeshInstance3D] = []
var _head_glows: Array[MeshInstance3D] = []
var _tail_glows: Array[MeshInstance3D] = []
var _head_spots: Array[SpotLight3D] = []

var _smoke_amt: Array[int] = [20, 38, 52]
var _dust_amt: Array[int] = [16, 28, 38]
var _spray_amt: Array[int] = [12, 26, 42]
var _flame_amt: Array[int] = [8, 12, 18]
var _streak_amt: Array[int] = [0, 16, 30]

var _tod := "day"
var _weather := "dry"
var _quality := 1
var _night := false
var _rain := false
var _lit := false
var _prev_gear := 1
var _gear_ready := false
var _flame_cooldown := 0.0
var _brake_heat := 0.0
var _smoke_emit := [false, false, false, false]
var _smoke_emit_smooth := [0.0, 0.0, 0.0, 0.0]
var _dust_emit := [false, false]
var _bounds := AABB(Vector3(-1.0, 0.15, -2.25), Vector3(2.0, 1.15, 4.5))
var _fx_active := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	if car == null:
		car = get_parent().get("_car") as Node
	if car == null:
		_fx_active = false
		return
	_bounds = _compute_body_bounds()
	_build_smoke()
	_build_dust()
	_build_spray()
	_build_flames()
	_build_streaks()
	_build_brake_discs()
	_build_lights()
	var settings := get_node_or_null("/root/Settings")
	if settings and settings.has_signal("changed"):
		settings.changed.connect(_on_settings_changed)
	_read_settings()
	_apply_lighting()
	_apply_quality()
	if car is RigidBody3D:
		_prev_gear = int(car.get("gear")) if car.get("gear") != null else 1
		_gear_ready = true


func _tex(tex_name: String) -> Texture2D:
	var path := FX_TEX % tex_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _compute_body_bounds() -> AABB:
	var bm := car.find_child("BodyMesh", true, false) as MeshInstance3D
	if bm and bm.mesh:
		var xf: Transform3D = car.global_transform.affine_inverse() * bm.global_transform
		return xf * bm.mesh.get_aabb()
	return _bounds


# ---------------------------------------------------------------------------
# Particle builders
# ---------------------------------------------------------------------------
func _make_particles(node_name: String, amount: int, lifetime: float, tex_name: String,
		size: float, additive: bool, color: Color, ramp_colors: Array) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = lifetime
	p.emitting = false
	p.one_shot = false
	p.explosiveness = 0.0
	p.randomness = 0.6
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.16
	p.direction = Vector3(0, 1, 0)
	p.spread = 35.0
	p.gravity = Vector3(0, 0.6, 0)
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.8
	p.damping_min = 0.8
	p.damping_max = 2.0
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -30.0
	p.angular_velocity_max = 30.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.25
	p.color = color
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array(ramp_colors[0])
	ramp.colors = PackedColorArray(ramp_colors[1])
	p.color_ramp = ramp

	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.35))
	sc.add_point(Vector2(0.45, 0.8))
	sc.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = sc

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	var tex := _tex(tex_name)
	if tex:
		mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	else:
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	p.mesh = quad
	add_child(p)
	return p


func _build_smoke() -> void:
	var ramp_o := [0.0, 0.25, 0.65, 1.0]
	var ramp_c := [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.74), Color(1, 1, 1, 0.46), Color(1, 1, 1, 0.0)]
	for i in 4:
		var p := _make_particles("TyreSmoke%d" % i, _smoke_amt[1], 1.45, "fx_smoke", 1.95, false,
			Color(0.86, 0.87, 0.90, 1.0), [ramp_o, ramp_c])
		p.emission_sphere_radius = 0.22
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.spread = 42.0
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 3.4
		p.gravity = Vector3(0, 0.85, 0)
		p.damping_min = 0.7
		p.damping_max = 1.6
		p.scale_amount_min = 0.75
		p.scale_amount_max = 1.45
		_smoke.append(p)


func _build_dust() -> void:
	var ramp_o := [0.0, 0.15, 0.6, 1.0]
	var ramp_c := [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.74), Color(1, 1, 1, 0.44), Color(1, 1, 1, 0.0)]
	for i in 2:
		var p := _make_particles("OffTrackDust%d" % i, _dust_amt[1], 1.35, "fx_smoke", 1.8, false,
			Color(0.72, 0.62, 0.46, 1.0), [ramp_o, ramp_c])
		p.emission_sphere_radius = 0.24
		p.spread = 48.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.8
		p.gravity = Vector3(0, -0.35, 0)
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.4
		_dust.append(p)


func _build_spray() -> void:
	var ramp_o := [0.0, 0.12, 0.55, 1.0]
	var ramp_c := [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.0)]
	_spray = _make_particles("RainSpray", _spray_amt[1], 0.6, "fx_smoke", 1.1, false,
		Color(0.80, 0.87, 0.97, 1.0), [ramp_o, ramp_c])
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(0.92, 0.10, 0.22)
	_spray.spread = 30.0
	_spray.initial_velocity_min = 2.5
	_spray.initial_velocity_max = 6.0
	_spray.gravity = Vector3(0, -1.5, 0)
	_spray.damping_min = 1.2
	_spray.damping_max = 2.4
	_spray.scale_amount_min = 0.6
	_spray.scale_amount_max = 1.3


func _build_flames() -> void:
	var ramp_o := [0.0, 0.25, 0.6, 1.0]
	var ramp_c := [Color(1.0, 0.95, 0.72, 1.0), Color(1.0, 0.62, 0.20, 0.95), Color(1.0, 0.28, 0.05, 0.6), Color(0.5, 0.06, 0.0, 0.0)]
	for i in 2:
		var p := _make_particles("ExhaustFlame%d" % i, _flame_amt[1], 0.20, "fx_glow", 0.62, true,
			Color(1.0, 0.70, 0.40, 0.90), [ramp_o, ramp_c])
		p.one_shot = true
		p.explosiveness = 0.92
		p.randomness = 0.35
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.06
		p.spread = 16.0
		p.initial_velocity_min = 3.5
		p.initial_velocity_max = 8.5
		p.gravity = Vector3(0, 0.8, 0)
		p.damping_min = 2.0
		p.damping_max = 4.0
		p.scale_amount_min = 0.55
		p.scale_amount_max = 1.15
		_flames.append(p)


func _build_streaks() -> void:
	var ramp_o := [0.0, 0.2, 0.8, 1.0]
	var ramp_c := [Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.40), Color(1, 1, 1, 0.30), Color(1, 1, 1, 0.0)]
	_streaks = _make_particles("SpeedStreaks", _streak_amt[1], 0.34, "fx_streak", 2.6, true,
		Color(0.72, 0.86, 1.0, 0.55), [ramp_o, ramp_c])
	_streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_streaks.emission_box_extents = Vector3(4.3, 1.25, 0.4)
	_streaks.spread = 0.0
	_streaks.direction = Vector3(0, 0, 1)
	_streaks.initial_velocity_min = 0.0
	_streaks.initial_velocity_max = 0.2
	_streaks.gravity = Vector3.ZERO
	_streaks.damping_min = 0.0
	_streaks.damping_max = 0.0
	_streaks.scale_amount_min = 0.55
	_streaks.scale_amount_max = 1.25
	_streaks.angular_velocity_min = 0.0
	_streaks.angular_velocity_max = 0.0
	_streaks.angle_min = 0.0
	_streaks.angle_max = 0.0


func _glow_material(color: Color, tex_name: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.disable_receive_shadows = true
	var tex := _tex(tex_name)
	if tex:
		mat.albedo_texture = tex
	mat.albedo_color = color
	return mat


func _make_glow(parent: Node3D, node_name: String, size: float, mat: StandardMaterial3D, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	mi.mesh = quad
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_brake_discs() -> void:
	var mat := _glow_material(Color(1.0, 0.38, 0.07, 1.0), "fx_glow")
	for i in 4:
		var d := _make_glow(self, "BrakeDiscGlow%d" % i, 0.52, mat, Vector3.ZERO)
		d.visible = false
		d.transparency = 0.0
		_discs.append(d)


func _build_lights() -> void:
	var front_z := _bounds.position.z
	var rear_z := _bounds.position.z + _bounds.size.z
	var half_w := _bounds.size.x * 0.5
	var low_y := _bounds.position.y
	var high_y := _bounds.position.y + _bounds.size.y
	var lamp_y := lerpf(low_y, high_y, 0.42)
	var tail_y := lerpf(low_y, high_y, 0.56)
	var lx := half_w * 0.64

	var head_mat := _glow_material(Color(0.78, 0.89, 1.0, 0.95), "fx_glow")
	_head_glows.append(_make_glow(car, "HeadlightGlowL", 1.0, head_mat, Vector3(-lx, lamp_y, front_z + 0.04)))
	_head_glows.append(_make_glow(car, "HeadlightGlowR", 1.0, head_mat, Vector3(lx, lamp_y, front_z + 0.04)))

	var tail_mat := _glow_material(Color(1.0, 0.07, 0.035, 0.70), "fx_glow")
	_tail_glows.append(_make_glow(car, "TailLightGlowL", 0.42, tail_mat, Vector3(-half_w * 0.58, tail_y, rear_z - 0.02)))
	_tail_glows.append(_make_glow(car, "TailLightGlowR", 0.42, tail_mat, Vector3(half_w * 0.58, tail_y, rear_z - 0.02)))

	# Headlight beams: 2 spots on high, 1 on medium, glow sprites only on low.
	var spot_xs := [-half_w * 0.55, half_w * 0.55]
	for i in 2:
		var sp := SpotLight3D.new()
		sp.name = "HeadlightBeam%d" % i
		sp.position = Vector3(spot_xs[i], lamp_y, front_z + 0.12)
		sp.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
		sp.light_color = Color(0.82, 0.90, 1.0)
		sp.light_energy = 5.5
		sp.spot_range = 72.0
		sp.spot_angle = 27.0
		sp.spot_attenuation = 1.15
		sp.spot_angle_attenuation = 1.4
		sp.shadow_enabled = false
		sp.light_specular = 0.6
		sp.visible = false
		car.add_child(sp)
		_head_spots.append(sp)

	# Exhaust flame emitters sit at the tail pipes (world-space FX node).
	var exhaust_y := low_y + 0.16
	for i in 2:
		var ex := _flames[i]
		ex.position = car.global_transform * Vector3(-0.26 if i == 0 else 0.26, exhaust_y, rear_z + 0.02)
	_flame_cooldown = 0.0


# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------
func _read_settings() -> void:
	var s := get_node_or_null("/root/Settings")
	if s == null:
		return
	if "time_of_day" in s:
		_tod = String(s.get("time_of_day"))
	if "weather" in s:
		_weather = String(s.get("weather"))
	if "quality" in s:
		_quality = clampi(int(s.get("quality")), 0, 2)
	_night = _tod == "night"
	_rain = _weather == "rain"
	# Lamps switch on at night or in rain; a bright dry sunset keeps them off
	# (the warm horizon already carries the mood).
	_lit = _night or _rain


func _on_settings_changed() -> void:
	_read_settings()
	_apply_lighting()
	_apply_quality()


func _apply_lighting() -> void:
	# Headlights: always on at night, on in rain / dusk, off in bright dry day.
	var beams_on := _lit and _quality >= 1
	var beams := _head_spots.size()
	for i in beams:
		var sp := _head_spots[i]
		sp.visible = beams_on
		# Both headlights always work; medium quality trims their energy/range.
		sp.light_energy = (7.5 if _night else 4.6) * (0.82 if _quality == 1 else 1.0)
		sp.spot_range = (90.0 if _night else 64.0) * (0.85 if _quality == 1 else 1.0)
	for g in _head_glows:
		g.visible = _lit
		var gp := g.mesh as PrimitiveMesh
		if gp and gp.material is StandardMaterial3D:
			var gm := gp.material as StandardMaterial3D
			gm.albedo_color = Color(0.72, 0.86, 1.0, 0.82 if _night else 0.55)
	for g in _tail_glows:
		g.visible = _lit


func _apply_quality() -> void:
	var q := _quality
	if _smoke.size() == 4:
		for p in _smoke:
			p.amount = _smoke_amt[q]
	if _dust.size() == 2:
		for p in _dust:
			p.amount = _dust_amt[q]
	if _spray:
		_spray.amount = _spray_amt[q]
	for p in _flames:
		p.amount = _flame_amt[q]
	if _streaks:
		_streaks.amount = _streak_amt[q]
		if _streak_amt[q] <= 0:
			_streaks.emitting = false


# ---------------------------------------------------------------------------
# Runtime
# ---------------------------------------------------------------------------
func _restart_particles(p: CPUParticles3D) -> void:
	p.restart()


func _trigger_backfire() -> void:
	if _flame_cooldown > 0.0 or _flames.is_empty():
		return
	_flame_cooldown = 0.24
	for p in _flames:
		_restart_particles(p)


func _process(delta: float) -> void:
	if not _fx_active or not is_instance_valid(car):
		return
	if get_tree().paused:
		return
	_flame_cooldown = maxf(_flame_cooldown - delta, 0.0)

	var xform: Transform3D = car.global_transform
	var fwd := -xform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var car_vel: Vector3 = car.linear_velocity if car is RigidBody3D else Vector3.ZERO
	var speed := float(car.get("speed_ms")) if car.get("speed_ms") != null else 0.0
	var throttle := float(car.get("throttle_input")) if car.get("throttle_input") != null else 0.0
	var brake := float(car.get("brake_input")) if car.get("brake_input") != null else 0.0
	var rpm := float(car.get("rpm")) if car.get("rpm") != null else 0.0
	var redline := float(car.get("redline_rpm")) if car.get("redline_rpm") != null else 8200.0
	var gear := int(car.get("gear")) if car.get("gear") != null else 1
	var wheels: Array = car.get("wheels") if car.get("wheels") != null else []
	var locked := bool(car.get("controls_locked")) if car.get("controls_locked") != null else false

	# --- gear changes / limiter overrun -> exhaust flame --------------------
	if _gear_ready and not locked:
		if gear != _prev_gear:
			if gear > 0 and _prev_gear > 0 and (gear < _prev_gear or (gear > _prev_gear and gear >= 4 and throttle > 0.5)):
				_trigger_backfire()
		elif throttle < 0.12 and rpm > redline * 0.93 and speed > 18.0:
			_trigger_backfire()
	_prev_gear = gear

	# --- wheels: smoke + dust ------------------------------------------------
	var paved_skid := 0.0
	for i in wheels.size():
		var w = wheels[i]
		if w == null or not w.contact:
			_smoke_emit[i] = false
			if i < 2:
				_dust_emit[i] = false
			continue
		var surface := String(w.surface_name)
		var paved := surface == "asphalt" or surface == "escape_asphalt" or surface == "paddock"
		var slip := absf(float(w.slip_ratio))
		var skid := float(w.skid)
		var want_smoke := false
		if paved and speed > 2.0:
			# Wheelspin / lockup / big slide: combine the physics skid signal with
			# raw slip so burnouts smoke even before the tyre is fully sliding.
			if skid > 0.12 or (slip > 0.32 and float(w.load) > 400.0 and speed > 3.0):
				want_smoke = true
		_smoke_emit[i] = want_smoke
		_smoke_emit_smooth[i] = lerpf(_smoke_emit_smooth[i], 1.0 if want_smoke else 0.0, 1.0 - exp(-12.0 * delta))
		if paved:
			paved_skid = maxf(paved_skid, skid)
		if i < 4 and _smoke.size() == 4:
			var sp := _smoke[i]
			sp.emitting = want_smoke and _smoke_amt[_quality] > 0
			var cp: Vector3 = w.contact_point
			sp.global_position = cp + w.contact_normal * 0.12 - fwd * 0.18
			# Smoke is thrown up and dragged slightly with the car's travel.
			var dir := (-car_vel * 0.16 + Vector3.UP * 1.55 - fwd * 0.35).normalized()
			if dir.length_squared() > 0.001:
				sp.direction = dir
		# Off-track dust / gravel spray from rear wheels.
		if i < 2 and _dust.size() == 2:
			var loose := surface == "grass" or surface == "gravel"
			var want_dust := loose and speed > 3.5 and float(w.load) > 120.0
			_dust_emit[i] = want_dust
			var dp := _dust[i]
			dp.emitting = want_dust and _dust_amt[_quality] > 0
			dp.global_position = w.contact_point + w.contact_normal * 0.24 - fwd * 0.42
			dp.direction = (-car_vel * 0.22 + Vector3.UP * 1.3 - fwd * 0.2).normalized()
			dp.color = Color(0.80, 0.70, 0.52, 1.0) if surface == "gravel" else Color(0.68, 0.57, 0.38, 1.0)

	# --- high-speed air streaks ahead of the car ----------------------------
	if _streaks:
		var want_streaks := speed > 42.0 and _streak_amt[_quality] > 0 and not locked and _quality >= 1
		_streaks.emitting = want_streaks
		if want_streaks:
			var yaw := atan2(-fwd.x, -fwd.z) + PI
			_streaks.global_transform = Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)), xform.origin + fwd * (22.0 + speed * 0.10) + Vector3.UP * 1.9)

	# --- rain spray ---------------------------------------------------------
	if _spray:
		var want_spray := _rain and speed > 7.0 and not bool(car.get("is_airborne") if car.get("is_airborne") != null else false) and _quality > 0
		_spray.emitting = want_spray
		if want_spray or _rain:
			var rear_center := xform.origin - fwd * 1.65 + Vector3.UP * 0.18
			_spray.global_transform = Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)), rear_center)
			_spray.direction = Vector3(0.0, 0.30, 1.0)
			_spray.initial_velocity_min = 2.0 + speed * 0.06
			_spray.initial_velocity_max = 5.0 + speed * 0.12

	# --- brake heat + glowing discs (night) ---------------------------------
	var braking := brake > 0.15 and speed > 6.0
	if braking:
		_brake_heat = clampf(_brake_heat + delta * (0.28 + brake * 0.72) * clampf(speed / 45.0, 0.4, 1.5), 0.0, 1.0)
	else:
		_brake_heat = maxf(_brake_heat - delta * 0.20, 0.0)
	var show_discs := _night and _quality >= 1 and wheels.size() >= 4
	for i in _discs.size():
		var disc := _discs[i]
		var hot := show_discs and _brake_heat > 0.035 and i < wheels.size()
		disc.visible = hot
		if hot:
			var w = wheels[i]
			# contact_point is already the world-space wheel contact patch, so
			# only a small outward offset is needed to sit on the brake disc.
			var out_x := xform.basis.x * (-0.12 if i % 2 == 0 else 0.12)
			var base_pos: Vector3 = w.contact_point + w.contact_normal * 0.24 + out_x
			disc.global_position = base_pos
			var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.02 + i)
			var sz := 0.55 + _brake_heat * 0.55
			disc.scale = Vector3.ONE * sz * pulse
			# Additive glow stays translucent so brake heat reads as a hot rim
			# inside the wheel rather than a solid orange sprite.
			disc.transparency = clampf(1.0 - _brake_heat * 0.78 - (0.10 if braking else 0.0), 0.24, 0.92)
			var dp := disc.mesh as PrimitiveMesh
			if dp and dp.material is StandardMaterial3D:
				var dm := dp.material as StandardMaterial3D
				dm.albedo_color = Color(1.0, 0.24 + _brake_heat * 0.20, 0.04 + _brake_heat * 0.06, 1.0)

	# --- tail lights: brightness follows brake pressure ---------------------
	for g in _tail_glows:
		g.visible = (_lit or brake > 0.08) and _quality > 0 or (_lit and _quality == 0)
		# Brake pressure grows the halo moderately; additive sprites are sized
		# so post bloom stays a soft halo instead of flooding the frame.
		var sz := 0.62 + brake * 0.34 + (0.10 if _lit else 0.0)
		g.scale = Vector3.ONE * sz


func get_fx_state() -> Dictionary:
	return {
		"night": _night,
		"rain": _rain,
		"lit": _lit,
		"quality": _quality,
		"smoke_emitting": _smoke_emit.duplicate(),
		"dust_emitting": _dust_emit.duplicate(),
		"brake_heat": _brake_heat,
		"flames": _flames.size(),
		"streaks_emitting": _streaks.emitting if _streaks else false,
		"spray_emitting": _spray.emitting if _spray else false,
		"head_spots_visible": _head_spots.filter(func(sp): return is_instance_valid(sp) and sp.visible).size(),
	}
