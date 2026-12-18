extends CanvasLayer
## Flyby Motorsports - full-screen cinematic post-process.
##
## Sits on CanvasLayer 5: above the 3D viewport, below HUD (10), touch (15)
## and menus (20) so UI stays crisp. A single ColorRect runs
## scripts/shaders/post_process.gdshader. RenderDirector feeds colour-grade
## parameters via apply_preset(); this node adds live speed (radial blur +
## chromatic fringe) from the car telemetry every frame.

const SHADER_PATH := "res://scripts/shaders/post_process.gdshader"

var rect: ColorRect
var mat: ShaderMaterial
var _car: Node
var _director: Node
var _time := 0.0
var _speed_smooth := 0.0
var _blur_strength := 1.0
var _quality := 1
var _rain := 0.0
var _base_chroma := 0.0
var _ready_done := false


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	rect = ColorRect.new()
	rect.name = "PostRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	rect.offset_left = 0.0
	rect.offset_top = 0.0
	rect.offset_right = 0.0
	rect.offset_bottom = 0.0
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1, 1, 1, 1)
	mat = ShaderMaterial.new()
	var sh := load(SHADER_PATH) as Shader
	if sh:
		mat.shader = sh
	rect.material = mat
	add_child(rect)

	var parent := get_parent()
	if parent:
		_car = parent.get("_car") as Node
		_director = parent.get_node_or_null("RenderDirector")
	if get_viewport():
		get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	if _director and _director.has_method("apply_to_post"):
		_director.apply_to_post()
	_ready_done = true


func _on_resize() -> void:
	if mat == null:
		return
	var vs := get_viewport().get_visible_rect().size
	if vs.x < 1.0 or vs.y < 1.0:
		vs = Vector2(1600, 900)
	mat.set_shader_parameter("screen_size", vs)


## Called by RenderDirector whenever time/weather/quality changes.
func apply_preset(grade: Dictionary, quality: int) -> void:
	if mat == null:
		return
	_quality = quality
	_blur_strength = float(grade.get("blur_strength", 1.0))
	_rain = float(grade.get("rain", 0.0))
	mat.set_shader_parameter("contrast", float(grade.get("contrast", 1.1)))
	mat.set_shader_parameter("saturation", float(grade.get("saturation", 1.1)))
	mat.set_shader_parameter("film_curve", float(grade.get("film_curve", 0.25)))
	mat.set_shader_parameter("split", float(grade.get("split", 1.0)))
	mat.set_shader_parameter("tint", grade.get("tint", Color(1, 1, 1)))
	mat.set_shader_parameter("shadow_tint", grade.get("shadow_tint", Color(0.9, 1.0, 1.07)))
	mat.set_shader_parameter("highlight_tint", grade.get("highlight_tint", Color(1.07, 1.0, 0.91)))
	mat.set_shader_parameter("vignette", float(grade.get("vignette", 0.3)))
	mat.set_shader_parameter("grain", float(grade.get("grain", 0.025)))
	mat.set_shader_parameter("bloom", float(grade.get("bloom", 0.0)))
	mat.set_shader_parameter("bloom_threshold", float(grade.get("bloom_threshold", 0.72)))
	_base_chroma = float(grade.get("chroma", 0.0))
	mat.set_shader_parameter("chroma", _base_chroma)
	mat.set_shader_parameter("rain", _rain)
	mat.set_shader_parameter("rain_drops", float(grade.get("rain_drops", 0.0)))
	mat.set_shader_parameter("low_quality", 1.0 if quality <= 0 else 0.0)
	mat.set_shader_parameter("flash", 0.0)


func _process(delta: float) -> void:
	if not _ready_done:
		return
	_time += delta
	mat.set_shader_parameter("time", _time)
	# --- live speed feel from car telemetry ---------------------------------
	var target := 0.0
	if _car and is_instance_valid(_car):
		var speed := float(_car.get("speed_ms")) if _car.get("speed_ms") != null else 0.0
		# starts to bite above ~65 km/h, saturates around 290 km/h
		target = clampf((speed - 18.0) / 62.0, 0.0, 1.0)
		if get_tree().paused:
			target = 0.0
	_speed_smooth = lerpf(_speed_smooth, target, 1.0 - exp(-3.5 * delta))
	mat.set_shader_parameter("speed_blur", _speed_smooth * _blur_strength)
	# Chromatic fringe grows slightly with speed as well.
	mat.set_shader_parameter("chroma", _base_chroma * (1.0 + _speed_smooth * 0.85))
