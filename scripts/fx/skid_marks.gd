class_name SkidMarks
extends MultiMeshInstance3D
## Ring-buffer skid mark renderer. Every wheel leaves a quad on the asphalt
## when its combined slip passes a threshold.

const CAPACITY := 3600
const WIDTH := 0.29
const STEP := 0.38

var _car: PrototypeCar
var _count := 0
var _active := [false, false, false, false]
var _last_point := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _last_forward := [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = CAPACITY
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.015, 0.015, 0.017, 0.42)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func setup(car: PrototypeCar) -> void:
	_car = car
	clear()


func clear() -> void:
	if multimesh:
		multimesh.visible_instance_count = 0
	_count = 0
	for i in 4:
		_active[i] = false


func stop_active_streaks() -> void:
	for i in 4:
		_active[i] = false


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_car) or not multimesh:
		return
	var car_forward := -_car.global_basis.z
	for i in 4:
		var w: PrototypeCar.WheelState = _car.wheels[i]
		var paved_surface: bool = w.surface_name == "asphalt" or w.surface_name == "escape_asphalt"
		var making_marks: bool = w.contact and w.skid > 0.12 and paved_surface and _car.speed_ms > 1.5
		if not making_marks:
			_active[i] = false
			continue

		var forward := car_forward
		if w.front:
			forward = forward.rotated(Vector3.UP, w.steer)
		forward.y = 0.0
		if forward.length_squared() < 0.001:
			forward = Vector3.FORWARD
		forward = forward.normalized()

		var p: Vector3 = w.contact_point + w.contact_normal * 0.012
		if not _active[i]:
			_active[i] = true
			_last_point[i] = p
			_last_forward[i] = forward
			_add_patch(p, forward, 0.55)
			continue

		var prev: Vector3 = _last_point[i]
		var delta_vec := p - prev
		if delta_vec.length() >= STEP:
			var dir := delta_vec
			dir.y = 0.0
			if dir.length_squared() < 0.0001:
				dir = forward
			dir = dir.normalized()
			var length := clampf(delta_vec.length() * 1.12, 0.24, 1.4)
			_add_patch((prev + p) * 0.5, dir, length)
			_last_point[i] = p
			_last_forward[i] = dir


func _add_patch(point: Vector3, forward: Vector3, length: float) -> void:
	var up := Vector3.UP
	var side := forward.cross(up)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var basis := Basis(side * WIDTH, forward * length, up)
	var xform := Transform3D(basis, point)
	var index := _count % CAPACITY
	multimesh.set_instance_transform(index, xform)
	_count += 1
	multimesh.visible_instance_count = mini(_count, CAPACITY)
