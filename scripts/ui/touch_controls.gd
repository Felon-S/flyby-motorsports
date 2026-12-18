class_name TouchControls
extends Control
## Multitouch driving controls: analog steering pad, analog pedals and a compact
## action bar. Values are published through the TouchInput autoload.

signal pause_requested
signal camera_requested
signal reset_requested
signal reverse_requested
signal tc_requested
signal abs_requested
signal auto_requested
signal ers_requested(active: bool)

const TOP_BUTTON_H := 46.0
const TOP_BUTTON_W := 104.0
const TOP_ASSIST_W := 60.0
const TOP_PAUSE_W := 58.0
const TOP_ERS_W := 88.0
const PEDAL_W := 108.0
const PEDAL_H := 300.0
const STEER_H := 148.0

var car: PrototypeCar
# ERS button state, mirrored by the race director every frame.
var ers_active := false
var ers_energy := 0.0
var ers_ready := false

var _active := false
var _steer_target := 0.0
var _steer := 0.0
var _throttle_target := 0.0
var _throttle := 0.0
var _brake_target := 0.0
var _brake := 0.0

var _steer_pointer := -1
var _throttle_pointer := -1
var _brake_pointer := -1
var _button_pointer := -1
var _mouse_pointer := false

var _panel_style: StyleBoxFlat
var _pill_style: StyleBoxFlat
var _pill_active_style: StyleBoxFlat
var _reverse_active_style: StyleBoxFlat
var _rail_style: StyleBoxFlat
var _pit_pill_style: StyleBoxFlat
var _ers_active_style: StyleBoxFlat


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_style = _style(Color(0.016, 0.026, 0.042, 0.68), Color(0.24, 0.36, 0.48, 0.58), 1, 12)
	_panel_style.shadow_color = Color(0, 0, 0, 0.32)
	_panel_style.shadow_size = 8
	_panel_style.shadow_offset = Vector2(0, 3)

	_pill_style = _style(Color(0.020, 0.032, 0.050, 0.80), Color(0.28, 0.40, 0.52, 0.68), 1, 22)
	_pill_style.shadow_color = Color(0, 0, 0, 0.28)
	_pill_style.shadow_size = 6
	_pill_style.shadow_offset = Vector2(0, 2)

	_pill_active_style = _style(Color(1.0, 0.356, 0.078, 0.94), Color(1.0, 0.68, 0.40, 1.0), 1, 22)
	_pill_active_style.shadow_color = Color(1.0, 0.356, 0.078, 0.30)
	_pill_active_style.shadow_size = 8

	_reverse_active_style = _style(Color(0.92, 0.18, 0.14, 0.95), Color(1.0, 0.55, 0.45), 1, 22)
	_reverse_active_style.shadow_color = Color(0.92, 0.18, 0.14, 0.35)
	_reverse_active_style.shadow_size = 8

	_rail_style = _style(Color(0.008, 0.014, 0.024, 0.88), Color(0.20, 0.30, 0.40, 0.55), 1, 6)
	_pit_pill_style = _style(Color(0.14, 0.10, 0.02, 0.88), FlybyUI.YELLOW, 1, 16)
	_ers_active_style = _style(Color(1.0, 0.40, 0.10, 0.96), Color(1.0, 0.82, 0.55, 1.0), 1, 22)
	_ers_active_style.shadow_color = Color(1.0, 0.42, 0.10, 0.45)
	_ers_active_style.shadow_size = 10
	set_active(false)


func _style(fill: Color, border: Color, width: int, radius: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	return style


func set_active(on: bool) -> void:
	_active = on
	visible = on
	set_process(on)
	set_process_input(on)
	TouchInput.enabled = on
	reset_inputs()


func reset_inputs() -> void:
	_reset_pointers()
	_steer = 0.0
	_steer_target = 0.0
	_throttle = 0.0
	_throttle_target = 0.0
	_brake = 0.0
	_brake_target = 0.0
	TouchInput.reset()
	queue_redraw()


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------
func _top_buttons() -> Array[Dictionary]:
	var gap := 8.0
	var total := TOP_PAUSE_W + 3.0 * TOP_BUTTON_W + 2.0 * TOP_ASSIST_W + TOP_ERS_W + 6.0 * gap
	var x := (size.x - total) * 0.5
	var y := 16.0
	var items: Array[Dictionary] = []
	items.append({"rect": Rect2(x, y, TOP_PAUSE_W, TOP_BUTTON_H), "key": "pause", "text": "II"})
	x += TOP_PAUSE_W + gap
	items.append({"rect": Rect2(x, y, TOP_BUTTON_W, TOP_BUTTON_H), "key": "camera", "text": "KAMERA"})
	x += TOP_BUTTON_W + gap
	items.append({"rect": Rect2(x, y, TOP_BUTTON_W, TOP_BUTTON_H), "key": "reset", "text": "SIFIRLA"})
	x += TOP_BUTTON_W + gap
	items.append({"rect": Rect2(x, y, TOP_BUTTON_W, TOP_BUTTON_H), "key": "reverse", "text": "R · GERİ"})
	x += TOP_BUTTON_W + gap
	items.append({"rect": Rect2(x, y, TOP_ASSIST_W, TOP_BUTTON_H), "key": "tc", "text": "TC"})
	x += TOP_ASSIST_W + gap
	items.append({"rect": Rect2(x, y, TOP_ASSIST_W, TOP_BUTTON_H), "key": "abs", "text": "ABS"})
	x += TOP_ASSIST_W + gap
	items.append({"rect": Rect2(x, y, TOP_ERS_W, TOP_BUTTON_H), "key": "ers", "text": "ERS"})
	return items


func _pedal_rects() -> Array[Rect2]:
	var bottom := size.y - 24.0
	var right := size.x - 26.0
	var throttle := Rect2(right - PEDAL_W, bottom - PEDAL_H, PEDAL_W, PEDAL_H)
	var brake := Rect2(throttle.position.x - PEDAL_W - 16.0, bottom - PEDAL_H, PEDAL_W, PEDAL_H)
	return [brake, throttle]


func _steer_rect() -> Rect2:
	var width := minf(600.0, size.x * 0.42)
	return Rect2(26.0, size.y - 24.0 - STEER_H, width, STEER_H)


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _to_local_pos(raw_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * raw_pos


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if get_tree().paused:
		if event is InputEventScreenTouch:
			var paused_touch := event as InputEventScreenTouch
			if not paused_touch.pressed:
				_pointer_up(paused_touch.index)
		elif event is InputEventMouseButton:
			var paused_button := event as InputEventMouseButton
			if paused_button.button_index == MOUSE_BUTTON_LEFT and not paused_button.pressed:
				_mouse_pointer = false
				_pointer_up(1000)
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var local_pos := _to_local_pos(touch.position)
		if touch.pressed:
			if _pointer_down(touch.index, local_pos):
				get_viewport().set_input_as_handled()
		else:
			if _pointer_up(touch.index):
				get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		var local_pos := _to_local_pos(drag.position)
		if _pointer_move(drag.index, local_pos):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		var local_pos := _to_local_pos(button.position)
		if button.pressed:
			_mouse_pointer = true
			if _pointer_down(1000, local_pos):
				get_viewport().set_input_as_handled()
		else:
			_mouse_pointer = false
			if _pointer_up(1000):
				get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _mouse_pointer:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var local_pos := _to_local_pos(motion.position)
			if _pointer_move(1000, local_pos):
				get_viewport().set_input_as_handled()


func _pointer_down(id: int, pos: Vector2) -> bool:
	for item in _top_buttons():
		if (item["rect"] as Rect2).has_point(pos):
			# A second finger must not steal an action button that is already held.
			if _button_pointer != -1:
				return true
			_button_pointer = id
			_press_button(String(item["key"]))
			queue_redraw()
			return true
	var steer := _steer_rect()
	if steer.has_point(pos):
		# Ignore additional fingers on a control that already owns a pointer;
		# otherwise lifting the newer finger would zero the steering while the
		# original finger is still held down.
		if _steer_pointer != -1:
			return true
		_steer_pointer = id
		_update_steer(pos)
		return true
	var pedals := _pedal_rects()
	if pedals[0].has_point(pos):
		if _brake_pointer != -1:
			return true
		_brake_pointer = id
		_update_pedal(pos, true)
		return true
	if pedals[1].has_point(pos):
		if _throttle_pointer != -1:
			return true
		_throttle_pointer = id
		_update_pedal(pos, false)
		return true
	return false


func _pointer_move(id: int, pos: Vector2) -> bool:
	if id == _button_pointer:
		return true
	if id == _steer_pointer:
		_update_steer(pos)
		return true
	if id == _brake_pointer:
		_update_pedal(pos, true)
		return true
	if id == _throttle_pointer:
		_update_pedal(pos, false)
		return true
	return false


func _pointer_up(id: int) -> bool:
	if id == _button_pointer:
		_button_pointer = -1
	var handled := false
	if id == _steer_pointer:
		_steer_pointer = -1
		_steer_target = 0.0
		handled = true
	if id == _brake_pointer:
		_brake_pointer = -1
		_brake_target = 0.0
		handled = true
	if id == _throttle_pointer:
		_throttle_pointer = -1
		_throttle_target = 0.0
		handled = true
	return handled


func _reset_pointers() -> void:
	_steer_pointer = -1
	_throttle_pointer = -1
	_brake_pointer = -1
	_button_pointer = -1
	_mouse_pointer = false


func _press_button(key: String) -> void:
	match key:
		"pause":
			pause_requested.emit()
		"camera":
			camera_requested.emit()
		"reset":
			reset_requested.emit()
		"reverse":
			reverse_requested.emit()
		"tc":
			tc_requested.emit()
		"abs":
			abs_requested.emit()
		"auto":
			auto_requested.emit()
		"ers":
			ers_requested.emit(not ers_active)


func _update_steer(pos: Vector2) -> void:
	var rect := _steer_rect()
	var center := rect.position.x + rect.size.x * 0.5
	var half := maxf(rect.size.x * 0.5 - 34.0, 1.0)
	var offset := clampf(pos.x - center, -half, half)
	_steer_target = -offset / half


func _update_pedal(pos: Vector2, is_brake: bool) -> void:
	var rect := _pedal_rects()[0] if is_brake else _pedal_rects()[1]
	var travel := rect.size.y * 0.62
	var value := clampf((rect.end.y - pos.y) / travel, 0.0, 1.0)
	if is_brake:
		_brake_target = value
	else:
		_throttle_target = value


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	_steer = lerpf(_steer, _steer_target, 1.0 - exp(-22.0 * delta))
	_throttle = lerpf(_throttle, _throttle_target, 1.0 - exp(-20.0 * delta))
	_brake = lerpf(_brake, _brake_target, 1.0 - exp(-24.0 * delta))
	TouchInput.steer = _steer
	TouchInput.throttle = _throttle
	TouchInput.brake = _brake
	queue_redraw()


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------
func _draw() -> void:
	if not _active:
		return
	_draw_top_bar()
	_draw_steer()
	_draw_pedals()


func _draw_top_bar() -> void:
	var font := FlybyUI.semibold()
	for item in _top_buttons():
		var rect: Rect2 = item["rect"]
		var key := String(item["key"])
		var rev_active := key == "reverse" and is_instance_valid(car) and car.gear == -1
		var tc_on := key == "tc" and is_instance_valid(car) and car.tc_enabled
		var abs_on := key == "abs" and is_instance_valid(car) and car.abs_enabled
		var tc_intervening := tc_on and car.tc_active
		var abs_intervening := abs_on and car.abs_active
		var ers_on := key == "ers" and ers_active
		var style := _pill_style
		if rev_active:
			style = _reverse_active_style
		elif ers_on:
			style = _ers_active_style
		elif tc_intervening or abs_intervening:
			style = _pill_active_style
		draw_style_box(style, rect)
		draw_line(
			Vector2(rect.position.x + 14.0, rect.position.y + 2.0),
			Vector2(rect.end.x - 14.0, rect.position.y + 2.0),
			Color(1.0, 1.0, 1.0, 0.28 if rev_active else (0.30 if ers_on else (0.22 if (tc_on or abs_on) else 0.10))), 1.0, true
		)
		var color := Color(0.88, 0.93, 0.97)
		if rev_active or ers_on or tc_intervening or abs_intervening:
			color = Color.WHITE
		elif key == "ers":
			color = FlybyUI.CYAN if ers_ready and ers_energy > 0.5 else Color(FlybyUI.DIM, 0.55)
		elif key == "tc":
			color = FlybyUI.GREEN if tc_on else Color(FlybyUI.DIM, 0.55)
		elif key == "abs":
			color = FlybyUI.CYAN if abs_on else Color(FlybyUI.DIM, 0.55)
		var label := "R · AKTİF" if rev_active else String(item["text"])
		var label_y := rect.position.y + rect.size.y * 0.5 + (3.0 if key == "ers" else 6.0)
		draw_string(font, Vector2(rect.position.x, label_y),
			label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15 if key != "pause" else 19, color)
		if key == "ers":
			# Slim energy well along the bottom of the pill.
			var well := Rect2(rect.position.x + 12.0, rect.end.y - 11.0, rect.size.x - 24.0, 4.0)
			draw_rect(well, Color(0.0, 0.0, 0.0, 0.45))
			var ratio := clampf(ers_energy / 100.0, 0.0, 1.0)
			if ratio > 0.001:
				var bar_col := Color.WHITE if ers_on else (FlybyUI.CYAN if ratio > 0.2 else FlybyUI.RED)
				draw_rect(Rect2(well.position, Vector2(well.size.x * ratio, well.size.y)), bar_col)


func _draw_steer() -> void:
	var rect := _steer_rect()
	draw_style_box(_panel_style, rect)
	draw_line(
		Vector2(rect.position.x + 12.0, rect.position.y + 2.0),
		Vector2(rect.end.x - 12.0, rect.position.y + 2.0),
		Color(1.0, 1.0, 1.0, 0.12), 1.0, true
	)
	var center := rect.position.x + rect.size.x * 0.5
	var mid_y := rect.position.y + rect.size.y * 0.59
	var half := rect.size.x * 0.5 - 36.0
	var rail_rect := Rect2(center - half - 6.0, mid_y - 7.0, (half + 6.0) * 2.0, 14.0)
	draw_style_box(_rail_style, rail_rect)

	var knob_x := center - _steer * half
	# Active steering sweep bar from center detent
	if absf(knob_x - center) > 2.0:
		var fill_x := minf(center, knob_x)
		var fill_w := absf(knob_x - center)
		draw_rect(Rect2(fill_x, mid_y - 4.0, fill_w, 8.0), Color(FlybyUI.ACCENT, 0.45))

	# Scale ticks & glowing center detent
	for i in range(-4, 5):
		var tx := center + half * float(i) / 4.0
		if i == 0:
			draw_line(Vector2(tx, mid_y - 20.0), Vector2(tx, mid_y + 20.0), Color(FlybyUI.CYAN, 0.24), 6.0, true)
			draw_line(Vector2(tx, mid_y - 16.0), Vector2(tx, mid_y + 16.0), Color(FlybyUI.CYAN, 0.92), 2.0, true)
		else:
			var tick_h := 8.0 if (i % 2 == 0) else 5.0
			draw_line(Vector2(tx, mid_y - tick_h), Vector2(tx, mid_y + tick_h), Color(0.75, 0.85, 0.95, 0.28), 1.5, true)

	# Glowing steering knob
	var knob_pos := Vector2(knob_x, mid_y)
	draw_circle(knob_pos, 29.0, Color(FlybyUI.ACCENT, 0.14))
	draw_circle(knob_pos, 23.0, Color(0.045, 0.072, 0.105, 0.98))
	draw_arc(knob_pos, 23.0, 0.0, TAU, 32, FlybyUI.ACCENT, 2.5, true)
	draw_arc(knob_pos, 17.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.12), 1.0, true)
	draw_circle(knob_pos, 6.5, FlybyUI.ACCENT)
	draw_circle(knob_pos, 2.5, Color.WHITE)

	var font := FlybyUI.semibold()
	draw_string(font, Vector2(rect.position.x + 18.0, rect.position.y + 28.0), "DİREKSİYON",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(FlybyUI.DIM, 0.9))
	draw_string(FlybyUI.numerals(), Vector2(rect.position.x + rect.size.x - 110.0, rect.position.y + 29.0),
		"%+d%%" % int(round(_steer * 100.0)), HORIZONTAL_ALIGNMENT_RIGHT, 92.0, 17, FlybyUI.CYAN)


func _draw_pedals() -> void:
	var rects := _pedal_rects()
	_draw_pedal(rects[0], _brake, "FREN", FlybyUI.RED)
	_draw_pedal(rects[1], _throttle, "GAZ", FlybyUI.GREEN)


func _draw_pedal(rect: Rect2, value: float, label: String, color: Color) -> void:
	draw_style_box(_panel_style, rect)
	draw_line(
		Vector2(rect.position.x + 10.0, rect.position.y + 2.0),
		Vector2(rect.end.x - 10.0, rect.position.y + 2.0),
		Color(color.r, color.g, color.b, 0.45), 2.0, true
	)
	var font := FlybyUI.semibold()
	draw_string(font, Vector2(rect.position.x, rect.position.y + 26.0), label,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, Color(FlybyUI.TEXT, 0.90))

	# Segmented LED well cleanly between top label and bottom numerals
	var well := Rect2(rect.position.x + 14.0, rect.position.y + 38.0, rect.size.x - 28.0, rect.size.y - 78.0)
	draw_rect(well, Color(0.008, 0.013, 0.022, 0.72))

	const SEGMENTS := 12
	var gap := 4.0
	var seg_h := (well.size.y - gap * float(SEGMENTS - 1)) / float(SEGMENTS)
	var clamped := clampf(value, 0.0, 1.0)
	var lit_exact := clamped * float(SEGMENTS)

	for i in SEGMENTS:
		var seg_y := well.end.y - float(i + 1) * seg_h - float(i) * gap
		var seg_rect := Rect2(well.position.x + 2.0, seg_y, well.size.x - 4.0, seg_h)
		var fill_amt := clampf(lit_exact - float(i), 0.0, 1.0)
		if fill_amt > 0.02:
			var intensity := lerpf(0.65, 1.0, float(i) / float(SEGMENTS - 1))
			var glow_col := Color(color.r, color.g, color.b, 0.22 * fill_amt)
			draw_rect(seg_rect.grow(1.5), glow_col)
			var led_col := Color(color.r, color.g, color.b, (0.35 + 0.60 * fill_amt) * intensity)
			draw_rect(seg_rect, led_col)
			draw_line(
				Vector2(seg_rect.position.x, seg_rect.position.y + 1.0),
				Vector2(seg_rect.end.x, seg_rect.position.y + 1.0),
				Color(1.0, 1.0, 1.0, 0.35 * fill_amt), 1.0
			)
		else:
			draw_rect(seg_rect, Color(0.09, 0.14, 0.20, 0.38))

	draw_string(FlybyUI.numerals(), Vector2(rect.position.x, rect.end.y - 12.0),
		"%d%%" % int(round(clamped * 100.0)), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 20, color)
