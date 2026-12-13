class_name CarVisual
extends Node3D
## Flyby Motorsports GT car visual.
##
## Uses the "Midnight Velocity" Meshy model, exported as a body mesh plus one
## complete wheel mesh (mirrored for the other side). The wheel meshes are
## recentred on their hub, so the physics wheel rigs can spin and steer them
## directly. Brake light strips sit just outside the rear fascia.

const CAR_SCENE: PackedScene = preload("res://assets/models/car_visual.glb")
const BODY_LIFT := 0.03
const FRONT_WHEEL_RADIUS := 0.336
const REAR_WHEEL_RADIUS := 0.35
const TRACK_WIDTH := 1.86

## Local Z offset between the physics axle and the body's wheel arch centre.
## Wheel order: 0 = front left (-X), 1 = front right (+X),
## 2 = rear left (-X), 3 = rear right (+X).
const ARCH_OFFSETS := [-0.017, 0.057, 0.004, 0.014]

var _wheel_rigs: Array[Node3D] = []
var _brake_light: StandardMaterial3D
var _reverse_light: StandardMaterial3D


func _ready() -> void:
	_build_model()
	_build_lights()


func get_wheel_rigs() -> Array[Node3D]:
	return _wheel_rigs


func get_arch_offset(index: int) -> float:
	if index < 0 or index >= ARCH_OFFSETS.size():
		return 0.0
	return ARCH_OFFSETS[index]


func set_brake_lights(on: bool) -> void:
	if _brake_light:
		_brake_light.emission_energy_multiplier = 4.5 if on else 0.7


func set_reverse_light(on: bool) -> void:
	if _reverse_light:
		_reverse_light.emission_energy_multiplier = 2.6 if on else 0.0


func _build_model() -> void:
	var scene := CAR_SCENE.instantiate()
	var body_source := scene.find_child("Body", true, false) as MeshInstance3D
	var wheel_neg_source := scene.find_child("WheelR", true, false) as MeshInstance3D
	var wheel_pos_source := scene.find_child("WheelL", true, false) as MeshInstance3D
	if body_source == null or wheel_neg_source == null or wheel_pos_source == null:
		push_error("CarVisual: car_visual.glb is missing Body/WheelR/WheelL nodes")
		scene.queue_free()
		return

	var body_mesh := body_source.mesh
	var wheel_neg_mesh := wheel_neg_source.mesh
	var wheel_pos_mesh := wheel_pos_source.mesh
	scene.queue_free()

	var body := MeshInstance3D.new()
	body.name = "BodyMesh"
	body.mesh = body_mesh
	body.position.y = BODY_LIFT
	add_child(body)

	var half_track := TRACK_WIDTH * 0.5
	var rear_scale := REAR_WHEEL_RADIUS / FRONT_WHEEL_RADIUS
	for i in 4:
		var rear := i >= 2
		var neg_x := i % 2 == 0
		var rig := Node3D.new()
		rig.name = "Wheel%d" % i
		add_child(rig)

		var spin := Node3D.new()
		spin.name = "Spin"
		rig.add_child(spin)

		var wheel := MeshInstance3D.new()
		wheel.name = "WheelMesh"
		wheel.mesh = wheel_neg_mesh if neg_x else wheel_pos_mesh
		if rear:
			wheel.scale = Vector3.ONE * rear_scale
		spin.add_child(wheel)

		_wheel_rigs.append(rig)
	# The rigs are positioned every frame by PrototypeCar from the suspension.
	# Start them near the resting position so the first frame is not odd.
	for i in 4:
		var rear := i >= 2
		_wheel_rigs[i].position = Vector3(
			-half_track if i % 2 == 0 else half_track,
			-0.22,
			(1.38 if rear else -1.38) + ARCH_OFFSETS[i]
		)


func _build_lights() -> void:
	_brake_light = _emissive(Color(1.0, 0.025, 0.01), 0.7)
	_reverse_light = _emissive(Color(0.85, 0.92, 1.0), 0.0)
	for side in [-0.54, 0.54]:
		var strip := MeshInstance3D.new()
		strip.name = "BrakeLight"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.34, 0.05, 0.02)
		strip.mesh = mesh
		strip.position = Vector3(side, 0.275 + BODY_LIFT, 2.292)
		strip.material_override = _brake_light
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(strip)
	var reverse := MeshInstance3D.new()
	reverse.name = "ReverseLight"
	var rmesh := BoxMesh.new()
	rmesh.size = Vector3(0.20, 0.04, 0.02)
	reverse.mesh = rmesh
	reverse.position = Vector3(0.0, 0.055 + BODY_LIFT, 2.292)
	reverse.material_override = _reverse_light
	reverse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(reverse)


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
