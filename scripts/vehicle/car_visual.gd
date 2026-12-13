class_name CarVisual
extends Node3D
## Flyby Motorsports GT car visual.
##
## Uses the "Midnight Velocity" Meshy model, exported as a body mesh plus one
## complete wheel mesh (mirrored for the other side). The wheel meshes are
## recentred on their hub, so the physics wheel rigs can spin and steer them
## directly.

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


func _ready() -> void:
	_build_model()


func get_wheel_rigs() -> Array[Node3D]:
	return _wheel_rigs


func get_arch_offset(index: int) -> float:
	if index < 0 or index >= ARCH_OFFSETS.size():
		return 0.0
	return ARCH_OFFSETS[index]


func set_brake_lights(_on: bool) -> void:
	pass


func set_reverse_light(_on: bool) -> void:
	pass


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
