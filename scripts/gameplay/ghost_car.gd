extends Node3D
## Replay-only "hologram" ghost car for Time Attack.
##
## Reuses the player's CarVisual model with a translucent, glowing cyan
## override material. Samples are rows of
## [t, x, y, z, qx, qy, qz, qw, throttle, brake, steer] at 20 Hz; playback is
## driven by the live lap clock, so restarting a lap (clock back to 0) rewinds
## the ghost instantly.

const CarVisualScript := preload("res://scripts/vehicle/car_visual.gd")
const GHOST_COLOR := Color(0.42, 0.86, 1.0, 0.34)

var _visual: Node3D
var _samples: Array = []
var _duration := 0.0
var _cursor := 0
var _material: StandardMaterial3D
var _built := false


func _ready() -> void:
	_ensure_visual()
	visible = false


func _ensure_visual() -> void:
	if _built:
		return
	_built = true
	_visual = CarVisualScript.new()
	_visual.name = "GhostVisual"
	add_child(_visual)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = GHOST_COLOR
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.no_depth_test = false
	# Soft cyan rim glow so it reads as a hologram rather than a dull grey car.
	_material.emission_enabled = true
	_material.emission = Color(0.30, 0.78, 1.0)
	_material.emission_energy_multiplier = 0.6
	for node in _visual.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		mi.material_override = _material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_samples(samples: Array, duration: float) -> void:
	_samples = samples
	_duration = duration
	_cursor = 0
	if _samples.size() < 2:
		visible = false


func clear_ghost() -> void:
	_samples = []
	_duration = 0.0
	_cursor = 0
	visible = false


func has_ghost() -> bool:
	return _samples.size() >= 2


func get_sample_count() -> int:
	return _samples.size()


func get_ghost_duration() -> float:
	return _duration


## Positions the ghost at lap time `t` (seconds). Returns true when visible.
func play_from(t: float) -> bool:
	if _samples.size() < 2 or t < 0.0 or t > _duration + 0.15:
		visible = false
		return false
	var last := _samples.size() - 1
	while _cursor < last and float(_samples[_cursor + 1][0]) <= t:
		_cursor += 1
	while _cursor > 0 and float(_samples[_cursor][0]) > t:
		_cursor -= 1
	var a: Array = _samples[_cursor]
	var b: Array = _samples[mini(_cursor + 1, last)]
	var t0 := float(a[0])
	var t1 := float(b[0])
	var f := 0.0 if t1 <= t0 else clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	var p0 := Vector3(float(a[1]), float(a[2]), float(a[3]))
	var p1 := Vector3(float(b[1]), float(b[2]), float(b[3]))
	var pos := p0.lerp(p1, f)
	var q0 := Quaternion(float(a[4]), float(a[5]), float(a[6]), float(a[7])).normalized()
	var q1 := Quaternion(float(b[4]), float(b[5]), float(b[6]), float(b[7])).normalized()
	var q := q0.slerp(q1, f)
	global_transform = Transform3D(Basis(q), pos)
	visible = true
	return true


## Sample position/rotation at time t without changing the node (tests).
func sample_pose(t: float) -> Dictionary:
	if _samples.size() < 2:
		return {}
	var idx := 0
	while idx < _samples.size() - 1 and float(_samples[idx + 1][0]) <= t:
		idx += 1
	var a: Array = _samples[idx]
	var b: Array = _samples[mini(idx + 1, _samples.size() - 1)]
	var t0 := float(a[0])
	var t1 := float(b[0])
	var f := 0.0 if t1 <= t0 else clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	var p0 := Vector3(float(a[1]), float(a[2]), float(a[3]))
	var p1 := Vector3(float(b[1]), float(b[2]), float(b[3]))
	return {"pos": p0.lerp(p1, f), "throttle": float(a[8]), "brake": float(a[9]), "steer": float(a[10])}
