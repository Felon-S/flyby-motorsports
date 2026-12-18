extends Node3D
## Flyby Motorsports - Render Director (Tur 3 / gorsel).
##
## Owns the cinematic look of the game: procedural sky shader (sun, moon,
## stars, clouds), key/fill lights, ambient + fog, ACES tonemapping, optional
## engine glow, shadow budget, rain particle field and the colour-grade
## parameters handed to PostFX. Presets follow Settings.time_of_day
## ("day" | "sunset" | "night"), Settings.weather ("dry" | "rain") and
## Settings.quality (0 low / 1 medium / 2 high), and re-apply instantly on
## Settings.changed. No autoload is registered: main.gd adds this node from
## _build_environment().

const SKY_SHADER_PATH := "res://scripts/shaders/sky.gdshader"
const STREAK_TEX_PATH := "res://assets/textures/fx_streak.png"

const TODS := ["day", "sunset", "night"]
const WEATHERS := ["dry", "rain"]

var _settings: Node
var _env: Environment
var _world_env: WorldEnvironment
var _sky_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _rain: CPUParticles3D
var _rain_mat: StandardMaterial3D
var _post: Node
var _track: Node

var _time_of_day := "day"
var _weather := "dry"
var _quality := 1
var _applied_frame := -1
var _apply_count := 0


func _ready() -> void:
	_settings = get_node_or_null("/root/Settings")
	_track = get_parent().get_node_or_null("Track")
	_build()
	if _settings and _settings.has_signal("changed"):
		_settings.changed.connect(_on_settings_changed)
	_read_settings()
	_apply()


func _process(_delta: float) -> void:
	if _rain and _rain.visible:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var fwd := -cam.global_transform.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
			# Keep the rain volume ahead of the camera: particles never spawn
			# between the lens and the car, so spray/streaks cannot white out
			# the frame at speed while the rain still surrounds the car.
			_rain.global_position = cam.global_position + fwd * 24.0 + Vector3.UP * 9.0


# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------
func _build() -> void:
	var sky_shader := load(SKY_SHADER_PATH) as Shader
	_sky_mat = ShaderMaterial.new()
	if sky_shader:
		_sky_mat.shader = sky_shader
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.fog_enabled = true
	_env.fog_height = -2.0
	_env.fog_height_density = 0.0
	_env.glow_enabled = false
	_env.adjustment_enabled = false

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = _env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_bias = 0.045
	_sun.shadow_normal_bias = 1.2
	_sun.shadow_blur = 1.2
	add_child(_sun)

	_fill = DirectionalLight3D.new()
	_fill.name = "SkyFill"
	_fill.rotation_degrees = Vector3(-28.0, 148.0, 0.0)
	_fill.shadow_enabled = false
	_fill.light_specular = 0.3
	add_child(_fill)

	_build_rain()


func _build_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "RainFX"
	_rain.emitting = false
	_rain.visible = false
	_rain.amount = 360
	_rain.lifetime = 0.85
	_rain.preprocess = 0.85
	_rain.randomness = 0.55
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(26.0, 12.0, 22.0)
	_rain.direction = Vector3(0.13, -1.0, 0.07)
	_rain.spread = 4.0
	_rain.initial_velocity_min = 32.0
	_rain.initial_velocity_max = 46.0
	_rain.gravity = Vector3(2.5, -9.0, 1.5)
	_rain.scale_amount_min = 0.65
	_rain.scale_amount_max = 1.35
	_rain.color = Color(0.74, 0.84, 1.0, 0.55)
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_rain_mat = StandardMaterial3D.new()
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.albedo_color = Color(0.80, 0.87, 1.0, 0.76)
	_rain_mat.vertex_color_use_as_albedo = true
	_rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_rain_mat.billboard_keep_scale = true
	_rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rain_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_rain_mat.disable_receive_shadows = true
	var streak_tex: Texture2D = null
	if ResourceLoader.exists(STREAK_TEX_PATH):
		streak_tex = load(STREAK_TEX_PATH) as Texture2D
	if streak_tex:
		_rain_mat.albedo_texture = streak_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(0.055, 1.2)
	quad.material = _rain_mat
	_rain.mesh = quad
	add_child(_rain)


# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------
func _read_settings() -> void:
	if _settings == null:
		return
	var tod := "day"
	var weather := "dry"
	var q := 1
	if "time_of_day" in _settings:
		tod = String(_settings.get("time_of_day"))
	if "weather" in _settings:
		weather = String(_settings.get("weather"))
	if "quality" in _settings:
		q = int(_settings.get("quality"))
	_time_of_day = tod if tod in TODS else "day"
	_weather = weather if weather in WEATHERS else "dry"
	_quality = clampi(q, 0, 2)


func _on_settings_changed() -> void:
	var prev_q := _quality
	var prev_tod := _time_of_day
	var prev_weather := _weather
	_read_settings()
	if _settings and _quality != prev_q and _settings.has_method("apply_quality"):
		# Let the viewport follow MSAA / 3D scale changes immediately as well.
		_settings.apply_quality()
	_apply()


func force_refresh() -> void:
	_read_settings()
	_apply()


# ---------------------------------------------------------------------------
# Presets
# ---------------------------------------------------------------------------
func _base_preset(tod: String) -> Dictionary:
	match tod:
		"sunset":
			return {
				"top": Color(0.085, 0.13, 0.38), "horizon": Color(0.93, 0.47, 0.21), "ground": Color(0.15, 0.11, 0.15),
				"gradient_power": 0.58, "horizon_glow_color": Color(1.0, 0.52, 0.18), "horizon_glow": 0.85,
				"sun_color": Color(1.0, 0.74, 0.40), "sun_size": 0.0045, "sun_glow": 0.80,
				"stars": 0.10, "moon": 0.0, "moon_size": 0.04,
				"clouds": 0.56, "cloud_opacity": 0.84, "cloud_color": Color(0.95, 0.55, 0.33),
				"cloud_shadow": Color(0.30, 0.22, 0.43), "cloud_speed": 0.007,
				"sky_exposure": 0.95,
				"sun_rot": Vector3(-9.5, 157.0, 0.0), "sun_light": Color(1.0, 0.60, 0.33), "sun_energy": 1.70,
				"fill_color": Color(0.42, 0.48, 0.90), "fill_energy": 0.44,
				"ambient_color": Color(0.68, 0.54, 0.62), "ambient_energy": 0.78,
				"fog_color": Color(0.90, 0.54, 0.36), "fog_energy": 0.50, "fog_density": 0.00080,
				"fog_sky": 0.28, "fog_aerial": 0.36,
				"tonemap_exposure": 1.0, "tonemap_white": 1.25,
				"glow": 0.12,
				"grade": {
					"tint": Color(1.02, 0.985, 0.96), "contrast": 1.05, "saturation": 1.05, "film_curve": 0.22,
					"split": 1.0, "shadow_tint": Color(0.90, 0.97, 1.07), "highlight_tint": Color(1.08, 1.0, 0.90),
					"vignette": 0.24, "grain": 0.026, "bloom": 0.10, "bloom_threshold": 0.85, "chroma": 0.45,
					"blur_strength": 1.0,
				},
			}
		"night":
			return {
				"top": Color(0.008, 0.018, 0.062), "horizon": Color(0.055, 0.105, 0.235), "ground": Color(0.012, 0.018, 0.035),
				"gradient_power": 0.46, "horizon_glow_color": Color(0.14, 0.22, 0.46), "horizon_glow": 0.55,
				"sun_color": Color(0.62, 0.74, 1.0), "sun_size": 0.004, "sun_glow": 0.16,
				"stars": 1.0, "moon": 1.0, "moon_size": 0.007,
				"clouds": 0.30, "cloud_opacity": 0.62, "cloud_color": Color(0.20, 0.28, 0.48),
				"cloud_shadow": Color(0.035, 0.05, 0.12), "cloud_speed": 0.006,
				"sky_exposure": 1.0,
				"sun_rot": Vector3(-42.0, 154.0, 0.0), "sun_light": Color(0.56, 0.68, 1.0), "sun_energy": 0.95,
				"fill_color": Color(0.32, 0.42, 0.80), "fill_energy": 0.26,
				"ambient_color": Color(0.34, 0.42, 0.72), "ambient_energy": 0.86,
				"fog_color": Color(0.07, 0.11, 0.24), "fog_energy": 0.50, "fog_density": 0.0013,
				"fog_sky": 0.40, "fog_aerial": 0.28,
				"tonemap_exposure": 1.08, "tonemap_white": 1.05,
				"glow": 0.45,
				"grade": {
					"tint": Color(0.985, 1.0, 1.045), "contrast": 1.03, "saturation": 1.0, "film_curve": 0.22,
					"split": 0.80, "shadow_tint": Color(0.92, 0.99, 1.06), "highlight_tint": Color(1.05, 1.0, 0.94),
					"vignette": 0.32, "grain": 0.022, "bloom": 0.34, "bloom_threshold": 0.72, "chroma": 0.45,
					"blur_strength": 1.0,
				},
			}
		_:
			return {
				"top": Color(0.055, 0.175, 0.44), "horizon": Color(0.53, 0.69, 0.84), "ground": Color(0.16, 0.21, 0.24),
				"gradient_power": 0.50, "horizon_glow_color": Color(1.0, 0.84, 0.66), "horizon_glow": 0.28,
				"sun_color": Color(1.0, 0.94, 0.82), "sun_size": 0.0035, "sun_glow": 0.72,
				"stars": 0.0, "moon": 0.0, "moon_size": 0.04,
				"clouds": 0.48, "cloud_opacity": 0.80, "cloud_color": Color(0.97, 0.96, 0.94),
				"cloud_shadow": Color(0.52, 0.60, 0.74), "cloud_speed": 0.012,
				"sky_exposure": 0.955,
				"sun_rot": Vector3(-50.0, -36.0, 0.0), "sun_light": Color(1.0, 0.94, 0.84), "sun_energy": 1.42,
				"fill_color": Color(0.68, 0.80, 1.0), "fill_energy": 0.30,
				"ambient_color": Color(0.68, 0.76, 0.90), "ambient_energy": 0.66,
				"fog_color": Color(0.60, 0.72, 0.84), "fog_energy": 0.52, "fog_density": 0.00052,
				"fog_sky": 0.18, "fog_aerial": 0.28,
				"tonemap_exposure": 0.96, "tonemap_white": 1.15,
				"glow": 0.05,
				"grade": {
					"tint": Color(1.0, 0.995, 0.985), "contrast": 1.07, "saturation": 1.05, "film_curve": 0.20,
					"split": 0.75, "shadow_tint": Color(0.94, 1.0, 1.04), "highlight_tint": Color(1.04, 1.0, 0.95),
					"vignette": 0.24, "grain": 0.022, "bloom": 0.06, "bloom_threshold": 0.86, "chroma": 0.35,
					"blur_strength": 1.0,
				},
			}

func _preset_for(tod: String, weather: String, quality: int) -> Dictionary:
	var p := _base_preset(tod)
	if weather == "rain":
		# Stormy, grey-blue atmosphere layered over the time-of-day base.
		var night := tod == "night"
		var sunset := tod == "sunset"
		p["top"] = Color(0.10, 0.14, 0.21) if not night else Color(0.012, 0.018, 0.045)
		p["horizon"] = Color(0.36, 0.43, 0.52) if not night else Color(0.06, 0.09, 0.16)
		if sunset and not night:
			p["horizon"] = Color(0.46, 0.40, 0.42)
		p["ground"] = Color(0.12, 0.15, 0.18)
		p["horizon_glow_color"] = Color(0.55, 0.62, 0.72) if not sunset else Color(0.85, 0.55, 0.40)
		p["horizon_glow"] = 0.18
		p["sun_color"] = Color(0.75, 0.82, 0.95)
		p["sun_glow"] = 0.18
		p["moon"] = 0.0
		p["stars"] = 0.0 if not night else 0.18
		p["clouds"] = 0.90
		p["cloud_opacity"] = 0.97
		p["cloud_color"] = Color(0.47, 0.53, 0.62) if not night else Color(0.14, 0.19, 0.30)
		p["cloud_shadow"] = Color(0.19, 0.24, 0.32) if not night else Color(0.025, 0.035, 0.075)
		p["cloud_speed"] = 0.045
		p["sky_exposure"] = 1.0
		p["sun_energy"] = float(p["sun_energy"]) * 0.38
		p["sun_light"] = Color(0.70, 0.80, 0.95) if not sunset else Color(0.92, 0.68, 0.55)
		p["fill_energy"] = float(p["fill_energy"]) * 1.2
		p["ambient_color"] = Color(0.46, 0.56, 0.70) if not night else Color(0.22, 0.32, 0.58)
		p["ambient_energy"] = float(p["ambient_energy"]) * (0.90 if not night else 1.05)
		p["fog_color"] = Color(0.40, 0.47, 0.56) if not night else Color(0.07, 0.11, 0.21)
		p["fog_energy"] = 0.68
		p["fog_density"] = 0.0028 if not night else 0.0032
		p["fog_sky"] = 0.62
		p["fog_aerial"] = 0.55
		p["tonemap_exposure"] = float(p["tonemap_exposure"]) * (0.95 if not night else 1.04)
		var g: Dictionary = (p["grade"] as Dictionary).duplicate()
		g["tint"] = Color(0.95, 0.985, 1.05)
		g["saturation"] = 0.92 if not night else 1.0
		g["contrast"] = 1.09
		g["split"] = 0.8
		g["vignette"] = 0.42
		g["bloom"] = 0.38 if not night else 0.70
		g["bloom_threshold"] = 0.66 if not night else 0.46
		g["chroma"] = 0.7
		g["grain"] = 0.038
		p["grade"] = g
	# Quality scaling of post-fx heavy stages.
	var grade: Dictionary = (p["grade"] as Dictionary).duplicate()
	grade["rain"] = 1.0 if weather == "rain" else 0.0
	grade["rain_drops"] = 1.0 if (weather == "rain" and quality >= 2) else 0.0
	grade["quality"] = quality
	if quality == 0:
		grade["bloom"] = 0.0
		grade["chroma"] = 0.0
		grade["grain"] = 0.012
		grade["vignette"] = float(grade["vignette"]) * 0.8
		grade["blur_strength"] = 0.45
	elif quality == 1:
		grade["chroma"] = float(grade["chroma"]) * 0.7
		grade["bloom"] = float(grade["bloom"]) * 0.8
		grade["blur_strength"] = 0.8
	p["grade"] = grade
	return p


# ---------------------------------------------------------------------------
# Apply
# ---------------------------------------------------------------------------
func _apply() -> void:
	if _env == null:
		return
	var p := _preset_for(_time_of_day, _weather, _quality)
	var rain := _weather == "rain"
	_apply_count += 1
	_applied_frame = Engine.get_process_frames()

	# --- sky uniforms --------------------------------------------------------
	_sky_mat.set_shader_parameter("top_color", p["top"])
	_sky_mat.set_shader_parameter("horizon_color", p["horizon"])
	_sky_mat.set_shader_parameter("ground_color", p["ground"])
	_sky_mat.set_shader_parameter("gradient_power", p["gradient_power"])
	_sky_mat.set_shader_parameter("horizon_glow_color", p["horizon_glow_color"])
	_sky_mat.set_shader_parameter("horizon_glow", p["horizon_glow"])
	_sky_mat.set_shader_parameter("sun_color", p["sun_color"])
	_sky_mat.set_shader_parameter("sun_size", p["sun_size"])
	_sky_mat.set_shader_parameter("sun_glow", p["sun_glow"])
	_sky_mat.set_shader_parameter("star_intensity", p["stars"])
	_sky_mat.set_shader_parameter("moon_amount", p["moon"])
	_sky_mat.set_shader_parameter("moon_size", p["moon_size"])
	_sky_mat.set_shader_parameter("cloud_amount", p["clouds"])
	_sky_mat.set_shader_parameter("cloud_opacity", p["cloud_opacity"])
	_sky_mat.set_shader_parameter("cloud_color", p["cloud_color"])
	_sky_mat.set_shader_parameter("cloud_shadow_color", p["cloud_shadow"])
	_sky_mat.set_shader_parameter("cloud_speed", p["cloud_speed"])
	_sky_mat.set_shader_parameter("exposure", p["sky_exposure"])

	# --- lights --------------------------------------------------------------
	_sun.rotation_degrees = p["sun_rot"]
	_sun.light_color = p["sun_light"]
	_sun.light_energy = p["sun_energy"]
	var to_sun := _sun.basis.z.normalized()
	_sky_mat.set_shader_parameter("sun_dir", to_sun)
	# The visible moon disc sits lower-left of the moon key light so it hangs
	# in the chase camera's upper-left sky instead of hiding above the frame.
	var moon_dir := (to_sun + Vector3(-0.55, -0.35, 0.0)).normalized()
	_sky_mat.set_shader_parameter("moon_dir", moon_dir)
	_fill.light_color = p["fill_color"]
	_fill.light_energy = p["fill_energy"]
	_fill.visible = _quality >= 1

	# --- shadows / glow budget ----------------------------------------------
	_sun.shadow_enabled = _quality >= 1
	if _quality >= 2:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun.directional_shadow_max_distance = 230.0
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
	elif _quality == 1:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_max_distance = 180.0
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	else:
		RenderingServer.directional_shadow_atlas_set_size(1024, true)

	# --- environment ---------------------------------------------------------
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = p["tonemap_exposure"]
	_env.tonemap_white = p["tonemap_white"]
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = p["ambient_color"]
	_env.ambient_light_energy = p["ambient_energy"]
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.fog_enabled = true
	_env.fog_light_color = p["fog_color"]
	_env.fog_light_energy = p["fog_energy"]
	_env.fog_density = p["fog_density"]
	_env.fog_sky_affect = p["fog_sky"]
	_env.fog_aerial_perspective = p["fog_aerial"]
	_env.fog_sun_scatter = 0.25 if (_time_of_day != "night" and not rain) else 0.05

	# Real engine glow is optional; the post shader's bright-pass bloom works
	# regardless of renderer support. Enable only on high quality.
	# The engine's HDR glow is kept off: in GL Compatibility it caused runaway
	# bloom with rain streaks / fast camera motion. The single-pass bright-pass
	# in post_process.gdshader is our controllable, cheap bloom instead.
	var glow_on := false
	_env.glow_enabled = glow_on
	if glow_on:
		_env.glow_intensity = float(p["glow"])
		_env.glow_strength = 1.0
		_env.glow_bloom = 0.08
		_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		_env.glow_hdr_threshold = 0.95
		_env.glow_hdr_scale = 2.0

	# --- rain particles ------------------------------------------------------
	if _rain:
		var show_rain := rain
		_rain.visible = show_rain
		_rain.emitting = show_rain
		if show_rain:
			var counts: Array[int] = [180, 420, 760]
			var amt := counts[_quality]
			if _rain.amount != amt:
				_rain.amount = amt
			_rain.lifetime = 0.85
			_rain.color = Color(0.72, 0.82, 0.96, 0.64) if _time_of_day != "night" else Color(0.66, 0.78, 1.0, 0.54)
			_rain_mat.albedo_color = Color(0.84, 0.90, 1.0, 0.86)

	# --- track materials / lights -------------------------------------------
	if _track and _track.has_method("apply_visual_preset"):
		_track.apply_visual_preset(_time_of_day, _weather, _quality)

	# --- post fx -------------------------------------------------------------
	if _post == null or not is_instance_valid(_post):
		_post = get_parent().get_node_or_null("PostFX")
	if _post and _post.has_method("apply_preset"):
		_post.apply_preset(p["grade"], _quality)


func apply_to_post() -> void:
	if _post == null or not is_instance_valid(_post):
		_post = get_parent().get_node_or_null("PostFX")
	if _post and _post.has_method("apply_preset"):
		var p := _preset_for(_time_of_day, _weather, _quality)
		_post.apply_preset(p["grade"], _quality)


func get_visual_state() -> Dictionary:
	return {
		"time_of_day": _time_of_day,
		"weather": _weather,
		"quality": _quality,
		"apply_count": _apply_count,
		"applied_frame": _applied_frame,
		"rain_visible": _rain.visible if _rain else false,
		"rain_amount": _rain.amount if _rain else 0,
		"sun_shadow": _sun.shadow_enabled,
		"tonemap": _env.tonemap_mode,
		"glow_enabled": _env.glow_enabled,
		"fog_density": _env.fog_density,
		"sun_energy": _sun.light_energy,
		"ambient_energy": _env.ambient_light_energy,
	}
