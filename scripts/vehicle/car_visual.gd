class_name CarVisual
extends Node3D
## Flyby Motorsports multi-car visual.
##
## * flyby_gtp  → the original "Midnight Velocity" Meshy model (car_visual.glb):
##   one Body mesh + WheelR/WheelL meshes mirrored onto four rigs; behaviour is
##   kept identical to the baseline game.
## * TRELLIS.2 cars (apex_v10, monza_lmh, vortex_gt3, aurora_lmh) →
##   res://assets/models/trellis/<id>/<id>.glb with nodes
##   Body, Wheel0..Wheel3 (already centred on their hubs, axle along local X,
##   real-world metres, -Z forward). Each wheel gets its own rig + Spin node
##   so PrototypeCar can steer (rig.rotation.y) and spin (spin.rotation.x).
##
## Switching cars rebuilds the meshes immediately, drops the previous child
## nodes (queue_free) and keeps the rig array in the same Wheel0..3 order:
##   0 = front left (-X), 1 = front right (+X), 2 = rear left (-X), 3 = rear right (+X).

const LEGACY_SCENE: PackedScene = preload("res://assets/models/car_visual.glb")
const BODY_LIFT := 0.03
const FRONT_WHEEL_RADIUS := 0.336
const REAR_WHEEL_RADIUS := 0.35
const TRACK_WIDTH := 1.86

## Local Z offset between the physics axle and the body's wheel arch centre
## (legacy Midnight Velocity model only).
const ARCH_OFFSETS := [-0.017, 0.057, 0.004, 0.014]
const DEFAULT_CAR_ID := "flyby_gtp"
const TRELLIS_ROOT := "res://assets/models/trellis"
const Profiles := preload("res://scripts/vehicle/car_profiles.gd")

var _wheel_rigs: Array[Node3D] = []
var _current_id := DEFAULT_CAR_ID
var _using_legacy := true
var _body_mesh: MeshInstance3D
var _body_lift := BODY_LIFT
var _arch_offsets: Array = ARCH_OFFSETS.duplicate()
var _built := false
var _scene_cache: Dictionary = {}
var _hub_initial: Array[Vector3] = []


func _ready() -> void:
	# Build the default car immediately: PrototypeCar._ready (parent) asks for
	# the four rigs right after its children are ready.
	apply_car_config(_current_id)


func get_wheel_rigs() -> Array[Node3D]:
	return _wheel_rigs


func get_arch_offset(index: int) -> float:
	if index < 0 or index >= _arch_offsets.size():
		return 0.0
	return float(_arch_offsets[index])


func get_current_car_id() -> String:
	return _current_id


func is_using_legacy_model() -> bool:
	return _using_legacy


## Moves the body mesh vertically (PrototypeCar computes the static ride height
## so the body rests on the road for every wheel radius / spring rate).
func set_body_lift(y: float) -> void:
	_body_lift = y
	if is_instance_valid(_body_mesh):
		_body_mesh.position.y = y


func set_brake_lights(_on: bool) -> void:
	pass


func set_reverse_light(_on: bool) -> void:
	pass


## Rebuilds (or keeps) the model for `car_id`. Returns true when a model for the
## requested id is active. Unknown ids fall back to the legacy car.
func apply_car_config(car_id: String) -> bool:
	var resolved := car_id if Profiles.has_profile(car_id) else DEFAULT_CAR_ID
	var vcfg: Dictionary = Profiles.visual(resolved)
	var want_legacy := bool(vcfg.get("legacy", true))
	var want_id := resolved
	var trellis_scene: PackedScene = null
	if not want_legacy:
		trellis_scene = _get_trellis_scene(resolved)
		if trellis_scene == null:
			push_warning("CarVisual: TRELLIS model missing for '%s' — falling back to legacy model" % resolved)
			want_legacy = true
			want_id = DEFAULT_CAR_ID
			vcfg = Profiles.visual(want_id)
	if _built and _current_id == want_id and _using_legacy == want_legacy:
		set_arch_offsets(vcfg)
		return true

	_clear_model()
	if want_legacy:
		_build_legacy()
	else:
		if not _build_trellis(trellis_scene, want_id, vcfg):
			push_warning("CarVisual: %s.glb is malformed — falling back to legacy model" % want_id)
			_clear_model()
			want_legacy = true
			want_id = DEFAULT_CAR_ID
			_build_legacy()
	_current_id = want_id
	_using_legacy = want_legacy
	_built = true
	return true


func set_arch_offsets(vcfg: Dictionary) -> void:
	var arr: Array = vcfg.get("arch_offsets", [0.0, 0.0, 0.0, 0.0])
	_arch_offsets = arr.duplicate()


func _get_trellis_scene(car_id: String) -> PackedScene:
	var path := "%s/%s/%s.glb" % [TRELLIS_ROOT, car_id, car_id]
	return _get_scene(path)


func _get_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path]
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if res is PackedScene:
		_scene_cache[path] = res
		return res as PackedScene
	return null


func _clear_model() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_body_mesh = null
	_wheel_rigs.clear()
	_hub_initial.clear()
	_built = false


func _add_rig(index: int, mesh: Mesh, scale_factor: float, start_pos: Vector3) -> void:
	var rig := Node3D.new()
	rig.name = "Wheel%d" % index
	rig.position = start_pos
	add_child(rig)

	var spin := Node3D.new()
	spin.name = "Spin"
	rig.add_child(spin)

	var wheel := MeshInstance3D.new()
	wheel.name = "WheelMesh"
	wheel.mesh = mesh
	if not is_equal_approx(scale_factor, 1.0):
		wheel.scale = Vector3.ONE * scale_factor
	spin.add_child(wheel)
	_wheel_rigs.append(rig)


func _build_legacy() -> void:
	_body_lift = BODY_LIFT
	var scene := LEGACY_SCENE.instantiate()
	var body_source := scene.find_child("Body", true, false) as MeshInstance3D
	var wheel_neg_source := scene.find_child("WheelR", true, false) as MeshInstance3D
	var wheel_pos_source := scene.find_child("WheelL", true, false) as MeshInstance3D
	if body_source == null or wheel_neg_source == null or wheel_pos_source == null:
		push_error("CarVisual: car_visual.glb is missing Body/WheelR/WheelL nodes")
		scene.free()
		return

	var body_mesh := body_source.mesh
	var wheel_neg_mesh := wheel_neg_source.mesh
	var wheel_pos_mesh := wheel_pos_source.mesh
	scene.free()

	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "BodyMesh"
	_body_mesh.mesh = body_mesh
	_body_mesh.position.y = _body_lift
	add_child(_body_mesh)

	var half_track := TRACK_WIDTH * 0.5
	var rear_scale := REAR_WHEEL_RADIUS / FRONT_WHEEL_RADIUS
	for i in 4:
		var rear := i >= 2
		var neg_x := i % 2 == 0
		var start := Vector3(
			-half_track if neg_x else half_track,
			-0.22,
			(1.38 if rear else -1.38) + ARCH_OFFSETS[i]
		)
		_add_rig(i, wheel_neg_mesh if neg_x else wheel_pos_mesh, rear_scale if rear else 1.0, start)
	_arch_offsets = ARCH_OFFSETS.duplicate()


func _build_trellis(scene_res: PackedScene, car_id: String, vcfg: Dictionary) -> bool:
	_body_lift = 0.0
	var scene := scene_res.instantiate()
	var body_source := scene.find_child("Body", true, false) as MeshInstance3D
	if body_source == null:
		push_error("CarVisual: %s.glb is missing its Body node" % car_id)
		scene.free()
		return false
	var wheel_sources: Array[MeshInstance3D] = []
	var wheel_meshes: Array[Mesh] = []
	var wheel_pos: Array[Vector3] = []
	for i in 4:
		var src := scene.find_child("Wheel%d" % i, true, false) as MeshInstance3D
		if src == null or src.mesh == null:
			push_error("CarVisual: %s.glb is missing Wheel%d" % [car_id, i])
			scene.free()
			return false
		wheel_sources.append(src)
		wheel_meshes.append(src.mesh)
		wheel_pos.append(src.position)
	var body_mesh_res := body_source.mesh
	scene.free()

	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "BodyMesh"
	_body_mesh.mesh = body_mesh_res
	_body_mesh.position.y = _body_lift
	add_child(_body_mesh)

	for i in 4:
		_hub_initial.append(wheel_pos[i])
		_add_rig(i, wheel_meshes[i], 1.0, wheel_pos[i] - Vector3(0.0, _body_lift, 0.0))
	_arch_offsets = (vcfg.get("arch_offsets", [0.0, 0.0, 0.0, 0.0]) as Array).duplicate()
	return true
