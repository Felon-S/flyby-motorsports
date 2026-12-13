class_name RaceHud
extends Control
## Flyby Motorsports race HUD. Drawn with CanvasItem primitives, using the
## project fonts. Responsive: a full desktop layout plus a compact touch layout
## and a cockpit dashboard overlay for the first-person camera.

const ACCENT := FlybyUI.ACCENT
const CYAN := FlybyUI.CYAN
const TEXT := FlybyUI.TEXT
const DIM := FlybyUI.DIM
const GREEN := FlybyUI.GREEN
const RED := FlybyUI.RED
const YELLOW := FlybyUI.YELLOW
const PANEL := FlybyUI.PANEL
const PANEL_SOLID := FlybyUI.PANEL_SOLID

const COMPOUND_NAMES := ["YUMUŞAK", "ORTA", "SERT"]
const COMPOUND_SHORTS := ["S", "M", "H"]
const COMPOUND_COLORS := [
	Color(1.0, 0.23, 0.19),
	Color(1.0, 0.82, 0.16),
	Color(0.90, 0.95, 0.98),
]
const COMPOUND_GRIP_LEVELS := [1.0, 0.78, 0.58]
const COMPOUND_LIFE_LEVELS := [0.44, 0.72, 1.0]

var main
var car: PrototypeCar
var track: RaceTrack

var _body: Font
var _semi: Font
var _display: Font
var _num: Font
var _sc := 1.0
var _time := 0.0
var _show_telemetry := false
var _map_points := PackedVector2Array()
var _map_bounds := Rect2()
var _map_ready := false
var _compact := false
var _panel_style: StyleBoxFlat
var _plate_style: StyleBoxFlat
var _pit_card_rects: Array[Rect2] = []
var _pit_confirm_rect := Rect2()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body = FlybyUI.body()
	_semi = FlybyUI.semibold()
	_display = FlybyUI.display()
	_num = FlybyUI.numerals()
	_panel_style = FlybyUI.button_style(Color(0.020, 0.030, 0.046, 0.88), Color(1, 1, 1, 0.11))
	_panel_style.set_corner_radius_all(6)
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	_panel_style.shadow_size = 10
	_panel_style.shadow_offset = Vector2(0.0, 3.0)
	_plate_style = FlybyUI.button_style(Color(0.01, 0.016, 0.024, 0.76), Color(1, 1, 1, 0.09))
	_plate_style.set_corner_radius_all(5)


func setup(main_node: Node, track_node: RaceTrack, car_node: PrototypeCar) -> void:
	main = main_node
	track = track_node
	car = car_node
	if is_instance_valid(track):
		_map_points = track.get_minimap_points(5)
		_build_map_bounds()
		_map_ready = not _map_points.is_empty()
	queue_redraw()


func _process(delta: float) -> void:
	if not get_tree().paused:
		_time += delta
		if Input.is_action_just_pressed("telemetry"):
			_show_telemetry = not _show_telemetry
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused or not is_instance_valid(main):
		return
	if not (main.in_pit_lane or main.pit_awaiting_choice or main.pit_service_active):
		return

	var click_pos := Vector2.ZERO
	var clicked := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			click_pos = mb.position
			clicked = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			click_pos = st.position
			clicked = true
	if not clicked:
		return

	var local_pos := get_global_transform_with_canvas().affine_inverse() * click_pos
	for i in _pit_card_rects.size():
		if _pit_card_rects[i].has_point(local_pos):
			main.select_pit_compound(i, true)
			get_viewport().set_input_as_handled()
			return
	if _pit_confirm_rect.size.x > 0.0 and _pit_confirm_rect.has_point(local_pos):
		main.select_pit_compound(int(main.selected_pit_compound), true)
		get_viewport().set_input_as_handled()


func _build_map_bounds() -> void:
	if _map_points.is_empty():
		return
	var mn := _map_points[0]
	var mx := _map_points[0]
	for p in _map_points:
		mn.x = minf(mn.x, p.x)
		mn.y = minf(mn.y, p.y)
		mx.x = maxf(mx.x, p.x)
		mx.y = maxf(mx.y, p.y)
	_map_bounds = Rect2(mn, mx - mn)


func _current_compound() -> int:
	if is_instance_valid(car):
		var c = car.get("tire_compound")
		if c is int:
			return clampi(c, 0, 2)
	if is_instance_valid(main):
		return clampi(int(main.selected_pit_compound), 0, 2)
	return 1


# ---------------------------------------------------------------------------
# Root
# ---------------------------------------------------------------------------
func _draw() -> void:
	if not is_instance_valid(car) or not is_instance_valid(main):
		return
	if size.x < 10.0 or size.y < 10.0:
		return
	_sc = clampf(size.y / 900.0, 0.55, 2.0)
	var touch := false
	var settings := get_node_or_null("/root/Settings")
	if settings:
		touch = settings.is_touch_enabled()
	_compact = touch or size.x / maxf(size.y, 1.0) < 1.5
	var w := size.x
	var h := size.y
	var m := 22.0 * _sc

	_draw_lap_panel(Vector2(m, m), Vector2((330.0 if _compact else 382.0) * _sc, (158.0 if _compact else 200.0) * _sc))
	var map_size := (176.0 if _compact else 228.0) * _sc
	_draw_minimap(Vector2(w - m - map_size, m), Vector2(map_size, map_size))

	if _compact:
		_draw_tire_panel(Vector2(m, m + 168.0 * _sc), Vector2(280.0 * _sc, 114.0 * _sc))
		if main.camera_mode != 2:
			_draw_compact_cluster(Vector2(w * 0.5 - 152.0 * _sc, h - 150.0 * _sc), Vector2(304.0 * _sc, 126.0 * _sc))
	else:
		if main.camera_mode != 2:
			_draw_input_panel(Vector2(m, h - m - 232.0 * _sc), Vector2(376.0 * _sc, 232.0 * _sc))
			_draw_tach(Vector2(w - m - 360.0 * _sc, h - m - 286.0 * _sc), Vector2(360.0 * _sc, 286.0 * _sc))

	if main.camera_mode == 2:
		_draw_cockpit(w, h)

	_draw_pit_banner(w, h)
	_draw_messages(w, h)
	if not _compact and main.camera_mode != 2:
		_draw_help(w, h)
	if _show_telemetry and not _compact:
		_draw_telemetry(Vector2(m, m + 212.0 * _sc), Vector2(382.0 * _sc, 368.0 * _sc))


# ---------------------------------------------------------------------------
# Panels
# ---------------------------------------------------------------------------
func _panel(pos: Vector2, panel: Vector2, accent: Color = ACCENT) -> void:
	draw_style_box(_panel_style, Rect2(pos, panel))
	# Subtle header highlight strip & top inner glass sheen.
	var strip_h := minf(26.0 * _sc, panel.y * 0.35)
	draw_rect(Rect2(pos.x + 3.0 * _sc, pos.y + 1.0 * _sc, maxf(panel.x - 4.0 * _sc, 0.0), strip_h),
		Color(1.0, 1.0, 1.0, 0.032))
	draw_line(Vector2(pos.x + 4.0 * _sc, pos.y + 1.5 * _sc),
		Vector2(pos.x + panel.x - 4.0 * _sc, pos.y + 1.5 * _sc), Color(1.0, 1.0, 1.0, 0.075), 1.0)
	# Crisp 3px left accent bar.
	draw_rect(Rect2(pos.x, pos.y + 2.0 * _sc, 3.0 * _sc, maxf(panel.y - 4.0 * _sc, 0.0)), accent)


func _draw_lap_panel(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel)
	var x := pos.x + 18.0 * _sc
	var right_x := pos.x + panel.x - 18.0 * _sc

	# Header strip.
	_text("SERBEST ANTRENMAN", Vector2(x, pos.y + 19.0 * _sc), 11.5, CYAN, _semi)
	_text_right("MONZA", Vector2(right_x, pos.y + 19.0 * _sc), 11.5, DIM, _semi)

	# Lap number & status.
	var lap_y := pos.y + (45.0 if _compact else 52.0) * _sc
	_text("TUR", Vector2(x, lap_y - 3.0 * _sc), 12.0, DIM, _semi)
	_text("%02d" % int(main.current_lap), Vector2(x + 42.0 * _sc, lap_y + 4.0 * _sc), 28.0 if _compact else 32.0, TEXT, _num)
	if main.lap_invalid:
		_badge("GEÇERSİZ", Vector2(x + 98.0 * _sc, lap_y - 16.0 * _sc), RED)
	elif main.race_active:
		draw_circle(Vector2(right_x - 36.0 * _sc, lap_y - 6.0 * _sc), 3.5 * _sc, GREEN)
		_text_right("CANLI", Vector2(right_x, lap_y - 2.0 * _sc), 10.0, GREEN, _semi)

	# Current lap time.
	var time_label_y := pos.y + (71.0 if _compact else 82.0) * _sc
	var time_val_y := pos.y + (98.0 if _compact else 116.0) * _sc
	_text("TUR ZAMANI", Vector2(x, time_label_y), 10.5 if _compact else 11.0, DIM, _semi)
	_text(_fmt(main.current_lap_time), Vector2(x, time_val_y), 28.0 if _compact else 35.0, TEXT, _num)

	# Clean divider ABOVE the EN İYİ / SON TUR footer.
	var div_y := pos.y + (109.0 if _compact else 132.0) * _sc
	draw_line(Vector2(x, div_y), Vector2(right_x, div_y), Color(1.0, 1.0, 1.0, 0.10), 1.0)

	# Aligned footer: labels on same baseline, values on same baseline.
	var footer_label_y := pos.y + (125.0 if _compact else 151.0) * _sc
	var footer_val_y := pos.y + (146.0 if _compact else 179.0) * _sc
	var col2_x := x + (156.0 if _compact else 184.0) * _sc
	var val_px := 17.0 if _compact else 20.5

	_text("EN İYİ", Vector2(x, footer_label_y), 10.0 if _compact else 11.0, DIM, _semi)
	_text(_fmt(main.best_lap_time), Vector2(x, footer_val_y), val_px, CYAN, _num)

	_text("SON TUR", Vector2(col2_x, footer_label_y), 10.0 if _compact else 11.0, DIM, _semi)
	_text(_fmt(main.last_lap_time), Vector2(col2_x, footer_val_y), val_px, TEXT, _num)


func _draw_input_panel(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel, CYAN)
	var x := pos.x + 18.0 * _sc
	var right_x := pos.x + panel.x - 18.0 * _sc
	var y := pos.y + 20.0 * _sc
	_text("SÜRÜCÜ GİRDİSİ", Vector2(x, y), 11.0, DIM, _semi)

	var bar_x := x + 72.0 * _sc
	var bar_w := panel.x - 108.0 * _sc
	_draw_bar("GAZ", car.throttle_input, Vector2(bar_x, y + 11.0 * _sc), bar_w, 7.0 * _sc, GREEN)
	_draw_bar("FREN", car.brake_input, Vector2(bar_x, y + 30.0 * _sc), bar_w, 7.0 * _sc, RED)

	var sy := y + 56.0 * _sc
	_text("DİREKSİYON", Vector2(x, sy + 4.0 * _sc), 10.0, DIM, _semi)
	var track_w := 164.0 * _sc
	var center := Vector2(bar_x + track_w * 0.5, sy)
	draw_rect(Rect2(center - Vector2(track_w * 0.5, 2.0 * _sc), Vector2(track_w, 4.0 * _sc)), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(center - Vector2(1.0 * _sc, 4.0 * _sc), Vector2(2.0 * _sc, 8.0 * _sc)), Color(1, 1, 1, 0.25))
	draw_rect(Rect2(center + Vector2(car.steer_input * (track_w * 0.48) - 2.5 * _sc, -6.0 * _sc), Vector2(5.0 * _sc, 12.0 * _sc)), CYAN)

	var div_y := pos.y + 92.0 * _sc
	draw_line(Vector2(x, div_y), Vector2(right_x, div_y), Color(1, 1, 1, 0.08), 1.0)

	# Tire compound + wear block inside the panel.
	var ty := pos.y + 114.0 * _sc
	_text("LASTİK", Vector2(x, ty), 11.0, DIM, _semi)
	_draw_compound_badge(Vector2(x + 56.0 * _sc, ty - 14.0 * _sc), _current_compound(), true)
	_text_right("%d%%" % int(round(car.get_average_wear() * 100.0)),
		Vector2(right_x, ty), 15.0, TEXT, _num)
	_draw_wear_bars(Vector2(x, ty + 14.0 * _sc), panel.x - 36.0 * _sc, true)

	var chip_y := pos.y + panel.y - 34.0 * _sc
	var chip_x := x
	chip_x = _chip("TC", chip_x, chip_y, car.tc_enabled, YELLOW if car.tc_active else GREEN, car.tc_active)
	chip_x = _chip("ABS", chip_x + 6.0 * _sc, chip_y, car.abs_enabled, CYAN, car.abs_active)
	var rev_active: bool = car.gear == -1
	chip_x = _chip("R · GERİ", chip_x + 6.0 * _sc, chip_y, rev_active, RED, rev_active)
	_chip("PİT" if car.pit_limiter_enabled else "YARIŞ", chip_x + 6.0 * _sc, chip_y,
		car.pit_limiter_enabled, YELLOW, car.pit_limiter_enabled)


func _draw_tire_panel(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel, CYAN)
	var x := pos.x + 16.0 * _sc
	var right_x := pos.x + panel.x - 16.0 * _sc
	var y := pos.y + 20.0 * _sc
	_text("LASTİK", Vector2(x, y), 10.5, DIM, _semi)
	_draw_compound_badge(Vector2(x + 50.0 * _sc, y - 13.5 * _sc), _current_compound(), true)
	_text_right("%d%%" % int(round(car.get_average_wear() * 100.0)),
		Vector2(right_x, y), 14.0, TEXT, _num)
	_draw_wear_bars(Vector2(x, y + 14.0 * _sc), panel.x - 32.0 * _sc, true)


func _draw_compound_badge(pos: Vector2, compound: int, show_name: bool = true) -> float:
	var c := clampi(compound, 0, 2)
	var col: Color = COMPOUND_COLORS[c]
	var short: String = COMPOUND_SHORTS[c]
	var cname: String = COMPOUND_NAMES[c]
	var h := 19.0 * _sc
	var w := (30.0 * _sc + _width(cname, 10.0, _semi)) if show_name else 22.0 * _sc

	draw_rect(Rect2(pos, Vector2(w, h)), Color(col, 0.13))
	draw_rect(Rect2(pos, Vector2(w, h)), Color(col, 0.55), false, 1.0)
	var ring_center := pos + Vector2(11.0 * _sc, h * 0.5)
	draw_circle(ring_center, 6.8 * _sc, Color(0.02, 0.03, 0.04, 0.92))
	draw_arc(ring_center, 6.8 * _sc, 0.0, TAU, 20, col, 2.0 * _sc, true)
	_text_centered(short, ring_center.x, pos.y + 13.2 * _sc, 9.5, col, _semi)
	if show_name:
		_text(cname, Vector2(pos.x + 22.0 * _sc, pos.y + 13.5 * _sc), 10.0, TEXT, _semi)
	return w


func _draw_wear_bars(pos: Vector2, width: float, two_columns: bool = true) -> void:
	var labels := ["ÖN SOL", "ÖN SAĞ", "ARKA SOL", "ARKA SAĞ"]
	var col_w := (width - 16.0 * _sc) * 0.5 if two_columns else width
	for i in 4:
		var col := i % 2 if two_columns else 0
		var row := i / 2 if two_columns else i
		var bx := pos.x + float(col) * (col_w + 16.0 * _sc)
		var by := pos.y + float(row) * 26.0 * _sc
		var wear := clampf(car.wheels[i].wear, 0.0, 1.0)
		_text(labels[i], Vector2(bx, by + 8.0 * _sc), 8.5, DIM, _semi)
		if two_columns:
			_text_right("%d%%" % int(round((1.0 - wear) * 100.0)), Vector2(bx + col_w, by + 8.0 * _sc), 10.5,
				TEXT, _num)
			var bar := Rect2(bx, by + 12.0 * _sc, col_w, 5.5 * _sc)
			draw_rect(bar, Color(1, 1, 1, 0.08))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 - wear), bar.size.y)),
				_wear_color(wear))
		else:
			var bar := Rect2(bx + 72.0 * _sc, by, col_w - 78.0 * _sc, 6.0 * _sc)
			draw_rect(bar, Color(1, 1, 1, 0.08))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 - wear), bar.size.y)),
				_wear_color(wear))


func _wear_color(wear: float) -> Color:
	if wear > 0.62:
		return RED
	if wear > 0.35:
		return YELLOW
	return GREEN


func _draw_bar(label: String, value: float, pos: Vector2, bar_w: float, bar_h: float, color: Color) -> void:
	_text(label, Vector2(pos.x - 72.0 * _sc, pos.y + bar_h + 1.0 * _sc), 10.0, DIM, _semi)
	draw_rect(Rect2(pos, Vector2(bar_w, bar_h)), Color(1, 1, 1, 0.1))
	draw_rect(Rect2(pos, Vector2(clampf(value, 0.0, 1.0) * bar_w, bar_h)), color)
	for i in range(1, 8):
		var tx := pos.x + bar_w * float(i) / 8.0
		draw_line(Vector2(tx, pos.y), Vector2(tx, pos.y + bar_h), Color(0, 0, 0, 0.25), 1.0)


func _chip(text: String, x: float, y: float, active: bool, active_color: Color, bright_pill: bool = false) -> float:
	var pad := 9.0 * _sc
	var w := _width(text, 10.5, _semi) + pad * 2.0
	var h := 21.0 * _sc
	var rect := Rect2(Vector2(x, y), Vector2(w, h))
	if bright_pill:
		draw_rect(rect, Color(active_color, 0.88))
		draw_rect(rect, Color(1.0, 1.0, 1.0, 0.7), false, 1.2)
		_text(text, Vector2(x + pad, y + 14.5 * _sc), 10.5, Color(0.02, 0.04, 0.06), _semi)
	else:
		draw_rect(rect, Color(1, 1, 1, 0.085 if active else 0.03))
		if active:
			draw_rect(rect, Color(active_color, 0.58), false, 1.0)
		_text(text, Vector2(x + pad, y + 14.5 * _sc), 10.5, active_color if active else DIM, _semi)
	return x + w


func _badge(text: String, pos: Vector2, color: Color) -> void:
	var pad := 8.0 * _sc
	var w := _width(text, 10.0, _semi) + pad * 2.0
	draw_rect(Rect2(pos, Vector2(w, 20.0 * _sc)), Color(color, 0.18))
	draw_rect(Rect2(pos, Vector2(w, 20.0 * _sc)), Color(color, 0.7), false, 1.0)
	_text(text, pos + Vector2(pad, 14.0 * _sc), 10.0, color, _semi)


# ---------------------------------------------------------------------------
# Tachometer
# ---------------------------------------------------------------------------
func _draw_tach(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel)
	var rpm_ratio := clampf(car.rpm / maxf(car.redline_rpm, 1.0), 0.0, 1.0)

	# Top row of 10 LED shift lights.
	var led_w := 15.0 * _sc
	var led_h := 5.5 * _sc
	var led_gap := 5.0 * _sc
	var leds_total := 10.0 * led_w + 9.0 * led_gap
	var led_x0 := pos.x + (panel.x - leds_total) * 0.5
	var led_y := pos.y + 13.0 * _sc
	var flash_off := rpm_ratio > 0.94 and int(_time * 16.0) % 2 == 1
	for i in 10:
		var lit := rpm_ratio >= (0.48 + float(i) * 0.048) and not flash_off
		var col := GREEN if i < 4 else (YELLOW if i < 7 else RED)
		var r := Rect2(led_x0 + float(i) * (led_w + led_gap), led_y, led_w, led_h)
		if lit:
			draw_rect(Rect2(r.position - Vector2(1.0 * _sc, 1.0 * _sc), r.size + Vector2(2.0 * _sc, 2.0 * _sc)),
				Color(col, 0.30))
			draw_rect(r, col)
		else:
			draw_rect(r, Color(1, 1, 1, 0.08))

	# Outer 240-degree glowing RPM arc (135 deg -> 375 deg, clear of lower-right Gear Box).
	var center := pos + Vector2(panel.x * 0.44, 146.0 * _sc)
	var radius := 96.0 * _sc
	var start_angle := deg_to_rad(135.0)
	var sweep := deg_to_rad(240.0)

	draw_arc(center, radius, start_angle, start_angle + sweep, 72, Color(1, 1, 1, 0.08), 8.5 * _sc, true)
	var red_start := start_angle + sweep * 0.84
	draw_arc(center, radius, red_start, start_angle + sweep, 24, Color(0.95, 0.16, 0.10, 0.72), 8.5 * _sc, true)

	var arc_col := RED if rpm_ratio > 0.86 else ACCENT
	if rpm_ratio > 0.005:
		var active_end := start_angle + sweep * rpm_ratio
		draw_arc(center, radius, start_angle, active_end, 64, Color(arc_col, 0.24), 14.0 * _sc, true)
		draw_arc(center, radius, start_angle, active_end, 64, arc_col, 5.0 * _sc, true)

	# 1..8 RPM ticks (0..8 scale, labels 1..8 clear of lower-right Gear Box).
	for i in 9:
		var a := start_angle + sweep * float(i) / 8.0
		var dir := Vector2(cos(a), sin(a))
		draw_line(center + dir * (radius - 11.0 * _sc), center + dir * (radius + 2.5 * _sc),
			Color(1, 1, 1, 0.55), 1.6 * _sc, true)
		if i >= 1:
			var lp := center + dir * (radius - 23.0 * _sc)
			var tick_col := RED if i >= 7 else DIM
			_text_centered("%d" % i, lp.x, lp.y + 3.5 * _sc, 9.5, tick_col, _num)

	# Glowing tip marker on the outer RPM arc (no center-crossing needle).
	var tip_angle := start_angle + sweep * rpm_ratio
	var tip_dir := Vector2(cos(tip_angle), sin(tip_angle))
	var tip_pos := center + tip_dir * radius
	draw_circle(tip_pos, 8.5 * _sc, Color(arc_col, 0.30))
	draw_line(center + tip_dir * (radius - 9.0 * _sc), center + tip_dir * (radius + 5.0 * _sc),
		Color.WHITE, 2.8 * _sc, true)
	draw_circle(tip_pos, 3.6 * _sc, Color.WHITE)

	# Crisp central KM/H speed readout.
	_text_centered("x1000 RPM", center.x, center.y - 30.0 * _sc, 8.5, DIM, _semi)
	_text_centered("%d" % int(round(car.speed_kmh)), center.x, center.y + 15.0 * _sc, 48.0, TEXT, _display)
	_text_centered("KM/H", center.x, center.y + 33.0 * _sc, 10.5, DIM, _semi)

	# Lower-right framed Gear Box (clear of tick 8).
	var gear_col := RED if car.gear == -1 else ACCENT
	var gear_rect := Rect2(pos.x + panel.x - 84.0 * _sc, pos.y + 178.0 * _sc, 68.0 * _sc, 64.0 * _sc)
	draw_rect(gear_rect, Color(0.012, 0.018, 0.028, 0.92))
	draw_rect(gear_rect, Color(gear_col, 0.50), false, 1.2)
	draw_rect(Rect2(gear_rect.position, Vector2(gear_rect.size.x, 2.5 * _sc)), gear_col)
	var gcx := gear_rect.position.x + gear_rect.size.x * 0.5
	_text_centered("VİTES", gcx, gear_rect.position.y + 15.0 * _sc, 8.5, DIM, _semi)
	_text_centered(car.get_gear_text(), gcx, gear_rect.position.y + 53.0 * _sc, 40.0, gear_col, _display)

	# Bottom AERO / G-FORCE / RPM telemetry footer.
	var footer_div_y := pos.y + panel.y - 34.0 * _sc
	draw_line(Vector2(pos.x + 14.0 * _sc, footer_div_y),
		Vector2(pos.x + panel.x - 14.0 * _sc, footer_div_y), Color(1, 1, 1, 0.08), 1.0)
	var footer_y := pos.y + panel.y - 13.0 * _sc
	_text("AERO %.1f kN" % ((car.downforce_front + car.downforce_rear) / 1000.0),
		Vector2(pos.x + 16.0 * _sc, footer_y), 9.5, DIM, _num)
	_text_centered("YAN %.2f g" % absf(car.lat_accel / 9.81),
		pos.x + panel.x * 0.52, footer_y, 9.5, DIM, _num)
	_text_right("RPM %d" % int(car.rpm),
		Vector2(pos.x + panel.x - 16.0 * _sc, footer_y), 9.5, DIM, _num)


func _draw_compact_cluster(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel)
	var x := pos.x + 18.0 * _sc
	var y := pos.y + 18.0 * _sc
	_text("HIZ", Vector2(x, y), 9.5, DIM, _semi)
	_text("%d" % int(round(car.speed_kmh)), Vector2(x, y + 40.0 * _sc), 48.0, TEXT, _display)
	_text("KM/H", Vector2(x + 94.0 * _sc, y + 40.0 * _sc), 10.0, DIM, _semi)

	var gx := pos.x + panel.x - 86.0 * _sc
	var gear_col := RED if car.gear == -1 else ACCENT
	_text("VİTES", Vector2(gx, y), 9.5, DIM, _semi)
	_text_centered(car.get_gear_text(), gx + 24.0 * _sc, y + 40.0 * _sc, 44.0, gear_col, _display)

	var bar := Rect2(x, pos.y + 72.0 * _sc, panel.x - 36.0 * _sc, 9.0 * _sc)
	var rpm_ratio := clampf(car.rpm / maxf(car.redline_rpm, 1.0), 0.0, 1.0)
	draw_rect(bar, Color(1, 1, 1, 0.08))
	var lit_count := int(ceil(rpm_ratio * 14.0))
	for i in 14:
		var seg := Rect2(bar.position.x + bar.size.x * float(i) / 14.0 + 1.0, bar.position.y,
			bar.size.x / 14.0 - 2.0, bar.size.y)
		var col := GREEN if i < 5 else (YELLOW if i < 10 else RED)
		if i >= lit_count:
			col = Color(1, 1, 1, 0.07)
		draw_rect(seg, col)
	_text_right("%d rpm" % int(car.rpm), Vector2(pos.x + panel.x - 18.0 * _sc, pos.y + panel.y - 12.0 * _sc),
		10.0, DIM, _num)
	_text("TUR %02d" % int(main.current_lap), Vector2(x, pos.y + panel.y - 12.0 * _sc), 10.0, DIM, _semi)
	if car.abs_active:
		_text_centered("ABS", pos.x + panel.x * 0.5, pos.y + panel.y - 12.0 * _sc, 10.0, CYAN, _semi)
	elif car.pit_limiter_enabled:
		_text_right("PİT", Vector2(pos.x + panel.x - 18.0 * _sc, y), 10.0, YELLOW, _semi)


# ---------------------------------------------------------------------------
# Minimap
# ---------------------------------------------------------------------------
func _draw_minimap(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel)
	_text("PİST", pos + Vector2(14.0 * _sc, 19.0 * _sc), 10.0, DIM, _semi)
	_text_right("MONZA", Vector2(pos.x + panel.x - 14.0 * _sc, pos.y + 19.0 * _sc), 10.0, Color(1, 1, 1, 0.45), _semi)
	if not _map_ready:
		return

	var pad := 16.0 * _sc
	var map_rect := Rect2(pos + Vector2(pad, pad + 12.0 * _sc), panel - Vector2(pad * 2.0, pad * 2.0 + 12.0 * _sc))
	var scale := minf(map_rect.size.x / maxf(_map_bounds.size.x, 1.0), map_rect.size.y / maxf(_map_bounds.size.y, 1.0))
	var offset := map_rect.position + (map_rect.size - _map_bounds.size * scale) * 0.5

	if is_instance_valid(track):
		var pit := track.get_pit_minimap_points(10)
		if pit.size() > 1:
			var pit_pts := PackedVector2Array()
			for p in pit:
				pit_pts.append(offset + (p - _map_bounds.position) * scale)
			draw_polyline(pit_pts, Color(1.0, 0.42, 0.06, 0.7), 2.0 * _sc, true)
		if track.has_method("get_escape_minimap_points"):
			var esc: PackedVector2Array = track.get_escape_minimap_points()
			if esc.size() > 1:
				var esc_pts := PackedVector2Array()
				for p in esc:
					esc_pts.append(offset + (p - _map_bounds.position) * scale)
				draw_polyline(esc_pts, Color(0.36, 0.95, 0.48, 0.75), 2.0 * _sc, true)

	var pts := PackedVector2Array()
	for p in _map_points:
		pts.append(offset + (p - _map_bounds.position) * scale)
	if pts.size() > 1:
		pts.append(pts[0])
		draw_polyline(pts, Color(1, 1, 1, 0.12), 5.0 * _sc, true)
		draw_polyline(pts, Color(0.35, 0.72, 0.82, 0.9), 1.6 * _sc, true)

	if is_instance_valid(track) and track.centerline.size() > 0:
		var s := track.centerline[0]
		var r := track.right_vectors[0]
		var a := offset + (Vector2(s.x - r.x * 7.0, s.z - r.z * 7.0) - _map_bounds.position) * scale
		var b := offset + (Vector2(s.x + r.x * 7.0, s.z + r.z * 7.0) - _map_bounds.position) * scale
		draw_line(a, b, Color.WHITE, 2.5 * _sc, true)

	var forward := -car.global_basis.z
	var fwd2 := Vector2(forward.x, forward.z)
	if fwd2.length_squared() < 0.001:
		fwd2 = Vector2.DOWN
	fwd2 = fwd2.normalized()
	var side2 := Vector2(-fwd2.y, fwd2.x)
	var cp := offset + (Vector2(car.global_position.x, car.global_position.z) - _map_bounds.position) * scale
	var tri := PackedVector2Array([
		cp + fwd2 * 7.0 * _sc,
		cp - fwd2 * 3.5 * _sc + side2 * 4.5 * _sc,
		cp - fwd2 * 3.5 * _sc - side2 * 4.5 * _sc,
	])
	draw_colored_polygon(tri, ACCENT)
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0, 0, 0, 0.5), 1.0, true)


# ---------------------------------------------------------------------------
# Cockpit dashboard
# ---------------------------------------------------------------------------
func _draw_cockpit(w: float, h: float) -> void:
	var top := h - (206.0 if not _compact else 226.0) * _sc
	var segments := 26
	var edge := PackedVector2Array()
	for i in segments + 1:
		var t := float(i) / float(segments)
		var x := w * t
		var y := top - sin(t * PI) * 16.0 * _sc
		edge.append(Vector2(x, y))
	var poly := edge.duplicate()
	poly.append(Vector2(w, h))
	poly.append(Vector2(0, h))
	draw_colored_polygon(poly, Color(0.012, 0.018, 0.026, 0.97))
	draw_polyline(edge, Color(1, 1, 1, 0.10), 1.5 * _sc, true)
	# Carbon weave hint.
	for i in 7:
		var ly := top + 16.0 * _sc + float(i) * 22.0 * _sc
		draw_line(Vector2(0, ly), Vector2(w, ly - 6.0 * _sc), Color(1, 1, 1, 0.018), 1.0)

	# Steering rim.
	var wheel_center := Vector2(w * 0.5, h + 40.0 * _sc)
	var wheel_radius := 198.0 * _sc
	draw_arc(wheel_center, wheel_radius, PI, TAU, 72, Color(0.085, 0.10, 0.125, 1.0), 19.0 * _sc, true)
	draw_arc(wheel_center, wheel_radius - 10.0 * _sc, PI, TAU, 72, Color(1, 1, 1, 0.07), 1.6 * _sc, true)
	# Grip markers and a top centre stripe so the wheel reads as a wheel.
	for side: float in [-1.0, 1.0]:
		var ang := PI + 0.38 * side
		var gp := wheel_center + Vector2(cos(ang), sin(ang)) * wheel_radius
		draw_circle(gp, 9.0 * _sc, Color(0.16, 0.18, 0.21, 1.0))
		draw_arc(gp, 9.0 * _sc, 0.0, TAU, 18, Color(ACCENT, 0.55), 2.0 * _sc, true)
	draw_rect(Rect2(w * 0.5 - 2.0 * _sc, wheel_center.y - wheel_radius - 9.0 * _sc,
		4.0 * _sc, 18.0 * _sc), ACCENT)
	var hub := Rect2(w * 0.5 - 74.0 * _sc, h - 92.0 * _sc, 148.0 * _sc, 70.0 * _sc)
	draw_rect(hub, Color(0.035, 0.045, 0.058, 1.0))
	draw_rect(hub, Color(1, 1, 1, 0.06), false, 1.0)

	var cx := w * 0.5
	var rpm_ratio := clampf(car.rpm / maxf(car.redline_rpm, 1.0), 0.0, 1.0)
	var bar := Rect2(cx - 150.0 * _sc, h - 196.0 * _sc, 300.0 * _sc, 8.0 * _sc)
	for i in 18:
		var seg := Rect2(bar.position.x + bar.size.x * float(i) / 18.0 + 1.0, bar.position.y,
			bar.size.x / 18.0 - 2.0, bar.size.y)
		var col := GREEN if i < 7 else (YELLOW if i < 13 else RED)
		if i >= int(ceil(rpm_ratio * 18.0)):
			col = Color(1, 1, 1, 0.06)
		draw_rect(seg, col)

	_text_centered("%d" % int(round(car.speed_kmh)), cx - 42.0 * _sc, h - 120.0 * _sc, 60.0, TEXT, _display)
	_text_centered("KM/H", cx - 42.0 * _sc, h - 100.0 * _sc, 9.0, DIM, _semi)
	var gear_col := RED if car.gear == -1 else ACCENT
	_text_centered(car.get_gear_text(), cx + 96.0 * _sc, h - 118.0 * _sc, 52.0, gear_col, _display)
	_text_centered("VİTES", cx + 96.0 * _sc, h - 99.0 * _sc, 8.5, DIM, _semi)

	_text(_fmt(main.current_lap_time), Vector2(cx - 252.0 * _sc, h - 108.0 * _sc), 18.0, TEXT, _num)
	_text("TUR %02d" % int(main.current_lap), Vector2(cx - 252.0 * _sc, h - 128.0 * _sc), 9.0, DIM, _semi)
	_text_right(_fmt(main.best_lap_time), Vector2(cx + 252.0 * _sc, h - 108.0 * _sc), 16.0, CYAN, _num)
	_text_right("EN İYİ", Vector2(cx + 252.0 * _sc, h - 128.0 * _sc), 9.0, DIM, _semi)
	_draw_compound_badge(Vector2(cx - 252.0 * _sc, h - 84.0 * _sc), _current_compound(), true)

	if car.pit_limiter_enabled:
		_text_centered("PİT LİMİTÖRÜ  ·  60 KM/S", cx, h - 158.0 * _sc, 11.0, YELLOW, _semi)
	if car.tc_active:
		_chip("TC", cx - 214.0 * _sc, h - 168.0 * _sc, true, YELLOW, true)
	if car.abs_active:
		_chip("ABS", cx + 174.0 * _sc, h - 168.0 * _sc, true, CYAN, true)


# ---------------------------------------------------------------------------
# Interactive Pit Tire Selector
# ---------------------------------------------------------------------------
func _draw_pit_banner(w: float, _h: float) -> void:
	_pit_card_rects.clear()
	_pit_confirm_rect = Rect2()
	if not (main.in_pit_lane or main.pit_awaiting_choice or main.pit_service_active):
		return

	var touch_active := TouchInput.enabled
	var settings := get_node_or_null("/root/Settings")
	if settings:
		touch_active = touch_active or settings.is_touch_enabled()

	var m := 22.0 * _sc
	var panel_w := minf(478.0 * _sc, w - 2.0 * m)
	var panel_h := 164.0 * _sc
	var panel := Vector2(panel_w, panel_h)
	var top_y := maxf(74.0, 74.0 * _sc) if touch_active else 22.0 * _sc
	if _compact and w < (330.0 + 176.0 + 478.0 + 80.0) * _sc:
		top_y = maxf(top_y, 192.0 * _sc)
	var pos := Vector2(w * 0.5 - panel.x * 0.5, top_y)

	var accent := ACCENT if (main.pit_awaiting_choice or main.pit_service_active) else YELLOW
	_panel(pos, panel, accent)

	var x := pos.x + 16.0 * _sc
	var right_x := pos.x + panel.x - 16.0 * _sc
	var header_y := pos.y + 20.0 * _sc

	if main.pit_awaiting_choice:
		_text("P%d PİT SERVİSİ — LASTİK HAMURU SEÇİN" % (maxi(main.pit_box_index, 0) + 1),
			Vector2(x, header_y), 11.5, ACCENT, _semi)
		_text_right("60 KM/S", Vector2(right_x, header_y), 10.5, DIM, _semi)
	elif main.pit_service_active:
		var progress := clampf(main.pit_service_progress / maxf(main.pit_service_total, 0.01), 0.0, 1.0)
		_text("P%d PİT SERVİSİ — LASTİK DEĞİŞİMİ" % (maxi(main.pit_box_index, 0) + 1),
			Vector2(x, header_y), 11.5, GREEN, _semi)
		_text_right("%d%%" % int(round(progress * 100.0)), Vector2(right_x, header_y), 12.0, TEXT, _num)
	else:
		_text("PİT YOLU · LİMİTÖR 60 KM/S", Vector2(x, header_y), 12.0, YELLOW, _semi)
		if car.speed_kmh > 65.0:
			_text_right("HIZ LİMİTİ!", Vector2(right_x, header_y), 11.0, RED, _semi)
		else:
			_text_right("P1 · P2 · P3", Vector2(right_x, header_y), 10.5, DIM, _semi)

	# 3 clickable/touchable tire compound cards.
	var card_gap := 10.0 * _sc
	var cards_w := panel.x - 32.0 * _sc
	var card_w := (cards_w - card_gap * 2.0) / 3.0
	var card_h := 84.0 * _sc
	var card_y := pos.y + 32.0 * _sc
	var mounted_c := _current_compound()
	var sel_c := clampi(int(main.selected_pit_compound), 0, 2)

	for i in 3:
		var card_x := x + float(i) * (card_w + card_gap)
		var rect := Rect2(card_x, card_y, card_w, card_h)
		_pit_card_rects.append(rect)

		var col: Color = COMPOUND_COLORS[i]
		var is_sel := i == sel_c
		var is_mounted := i == mounted_c

		var fill := Color(col, 0.16) if is_sel else Color(1.0, 1.0, 1.0, 0.04)
		var border := col if is_sel else Color(1.0, 1.0, 1.0, 0.12)
		draw_rect(rect, fill)
		draw_rect(rect, border, false, 2.0 * _sc if is_sel else 1.0)
		if is_sel:
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0 * _sc)), col)

		# Compound color ring + letter.
		var ring_center := Vector2(card_x + 17.0 * _sc, card_y + 20.0 * _sc)
		draw_circle(ring_center, 8.5 * _sc, Color(0.02, 0.03, 0.04, 0.94))
		draw_arc(ring_center, 8.5 * _sc, 0.0, TAU, 20, col, 2.2 * _sc, true)
		_text_centered(COMPOUND_SHORTS[i], ring_center.x, card_y + 24.0 * _sc, 10.5, col, _semi)

		_text("[%d] %s" % [i + 1, COMPOUND_NAMES[i]],
			Vector2(card_x + 30.0 * _sc, card_y + 24.0 * _sc), 10.5, TEXT if is_sel else DIM, _semi)

		if is_mounted:
			var tag_w := 44.0 * _sc
			var tag_rect := Rect2(card_x + card_w - tag_w - 6.0 * _sc, card_y + 30.0 * _sc, tag_w, 14.0 * _sc)
			draw_rect(tag_rect, Color(CYAN, 0.22))
			draw_rect(tag_rect, Color(CYAN, 0.72), false, 1.0)
			_text_centered("TAKILI", tag_rect.position.x + tag_w * 0.5, tag_rect.position.y + 10.5 * _sc, 8.0, CYAN, _semi)

		# Grip & Life mini bars.
		var bar_x := card_x + 8.0 * _sc
		var bar_w := card_w - 16.0 * _sc
		var g_y := card_y + 56.0 * _sc
		_text("TUTUŞ", Vector2(bar_x, g_y), 8.0, DIM, _semi)
		var g_rect := Rect2(bar_x + 36.0 * _sc, g_y - 6.0 * _sc, bar_w - 36.0 * _sc, 4.5 * _sc)
		draw_rect(g_rect, Color(1, 1, 1, 0.09))
		draw_rect(Rect2(g_rect.position, Vector2(g_rect.size.x * COMPOUND_GRIP_LEVELS[i], g_rect.size.y)), col)

		var l_y := card_y + 72.0 * _sc
		_text("ÖMÜR", Vector2(bar_x, l_y), 8.0, DIM, _semi)
		var l_rect := Rect2(bar_x + 36.0 * _sc, l_y - 6.0 * _sc, bar_w - 36.0 * _sc, 4.5 * _sc)
		draw_rect(l_rect, Color(1, 1, 1, 0.09))
		draw_rect(Rect2(l_rect.position, Vector2(l_rect.size.x * COMPOUND_LIFE_LEVELS[i], l_rect.size.y)), CYAN)

	# Footer.
	var footer_y := pos.y + 126.0 * _sc
	var footer_h := 26.0 * _sc
	if main.pit_awaiting_choice:
		var prompt_text := "HAMUR KARTINA DOKUNARAK SEÇİN" if touch_active else "1 / 2 / 3 SEÇ  ·  ENTER / F ONAYLA"
		var confirm_text := "SERVİSİ BAŞLAT" if touch_active else "ONAYLA [ENTER]"
		_text(prompt_text, Vector2(x, footer_y + 17.0 * _sc), 10.0, DIM, _semi)
		var btn_w := 134.0 * _sc
		_pit_confirm_rect = Rect2(right_x - btn_w, footer_y, btn_w, footer_h)
		draw_rect(_pit_confirm_rect, ACCENT)
		draw_rect(_pit_confirm_rect, Color(1.0, 0.72, 0.45), false, 1.2)
		_text_centered(confirm_text, _pit_confirm_rect.position.x + btn_w * 0.5,
			footer_y + 17.0 * _sc, 10.5, Color.WHITE, _semi)
	elif main.pit_service_active:
		var progress := clampf(main.pit_service_progress / maxf(main.pit_service_total, 0.01), 0.0, 1.0)
		_text("SERVİS: %s" % COMPOUND_NAMES[sel_c], Vector2(x, footer_y + 17.0 * _sc), 10.5, TEXT, _semi)
		var bar_x := x + 118.0 * _sc
		var bar := Rect2(bar_x, footer_y + 8.0 * _sc, right_x - bar_x - 42.0 * _sc, 9.0 * _sc)
		draw_rect(bar, Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), GREEN)
		_text_right("%d%%" % int(round(progress * 100.0)), Vector2(right_x, footer_y + 17.0 * _sc), 11.5, TEXT, _num)
	elif main.pit_box_index >= 0:
		_text("P%d  ·  SERVİS İÇİN DURUN" % (main.pit_box_index + 1),
			Vector2(x, footer_y + 17.0 * _sc), 10.5, TEXT, _semi)
		if car.speed_kmh > 8.0:
			_text_right("YAVAŞLA", Vector2(right_x, footer_y + 17.0 * _sc), 10.5, RED, _semi)
		else:
			_text_right("DUR", Vector2(right_x, footer_y + 17.0 * _sc), 10.5, GREEN, _semi)
	else:
		_text("P1 · P2 · P3 BOXLARINDAN BİRİNDE DURUN", Vector2(x, footer_y + 17.0 * _sc), 10.0, DIM, _semi)
		_text_right("SEÇİLİ: %s" % COMPOUND_NAMES[sel_c], Vector2(right_x, footer_y + 17.0 * _sc), 10.0, COMPOUND_COLORS[sel_c], _semi)


# ---------------------------------------------------------------------------
# Messages / help
# ---------------------------------------------------------------------------
func _draw_messages(w: float, h: float) -> void:
	var cx := w * 0.5
	if not main.race_active:
		var n := maxi(1, int(ceil(main.countdown_left)))
		_text_centered(str(n), cx, h * 0.40 + 30.0 * _sc, 120.0, TEXT, _display)
		_text_centered("HAZIR", cx, h * 0.40 + 66.0 * _sc, 15.0, DIM, _semi)
	elif main.go_flash > 0.0:
		var a := clampf(main.go_flash / 1.2, 0.0, 1.0)
		_text_centered("GİT!", cx, h * 0.40, 110.0, Color(GREEN, a), _display)

	if main.wrong_way and int(_time * 4.0) % 2 == 0:
		_text_centered("TERS YÖN!", cx, h * 0.25, 32.0, RED, _display)

	if main.record_flash > 0.0:
		var a := clampf(main.record_flash / 2.5, 0.0, 1.0)
		_text_centered("YENİ TUR REKORU  %s" % _fmt(main.best_lap_time), cx, h * 0.30, 26.0, Color(ACCENT, a), _display)

	if main.message_timer > 0.0:
		var a := clampf(main.message_timer / 0.8, 0.0, 1.0)
		var text := String(main.message_text)
		var tw := _width(text, 14.0, _semi)
		var msg_y := h * 0.62
		var plate := Rect2(cx - tw * 0.5 - 18.0 * _sc, msg_y - 26.0 * _sc, tw + 36.0 * _sc, 38.0 * _sc)
		draw_rect(plate, Color(0.01, 0.015, 0.022, 0.78 * a))
		draw_rect(Rect2(plate.position.x, plate.position.y, 2.5 * _sc, plate.size.y), Color(ACCENT, a))
		_text_centered(text, cx, msg_y - 2.0 * _sc, 14.0, Color(TEXT, a), _semi)

	if car.is_airborne and car.speed_ms > 8.0 and main.race_active and main.camera_mode != 2:
		_text_centered("HAVALANDI", cx, h * 0.35, 14.0, YELLOW, _semi)


func _draw_help(w: float, h: float) -> void:
	var a := clampf((20.0 - _time) / 4.0, 0.0, 1.0)
	if a <= 0.0 or get_tree().paused:
		return
	var text := "W/S GAZ-FREN   A/D DİREKSİYON   G GERİ VİTES (R)   SPACE EL FRENİ   1/2/3 PİT LASTİK   T TC   B ABS   C KAMERA   F3 TELEMETRİ   R SIFIRLA   ESC DURAKLAT"
	var tw := _width(text, 10.0, _body)
	var x := w * 0.5 - tw * 0.5
	var y := h - 18.0 * _sc
	draw_rect(Rect2(x - 12.0 * _sc, y - 14.0 * _sc, tw + 24.0 * _sc, 22.0 * _sc), Color(0.01, 0.015, 0.022, 0.5 * a))
	_text(text, Vector2(x, y), 10.0, Color(DIM, a))


# ---------------------------------------------------------------------------
# Telemetry
# ---------------------------------------------------------------------------
func _draw_telemetry(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel, CYAN)
	var x := pos.x + 16.0 * _sc
	var y := pos.y + 20.0 * _sc
	var c := _current_compound()
	_text("TELEMETRİ  ·  F3", Vector2(x, y), 11.0, CYAN, _semi)
	_text_right("LASTİK: [%s] %s" % [COMPOUND_SHORTS[c], COMPOUND_NAMES[c]],
		Vector2(pos.x + panel.x - 16.0 * _sc, y), 10.0, COMPOUND_COLORS[c], _semi)
	y += 22.0 * _sc
	var tel: Dictionary = car.get_telemetry()
	_text("HIZ %3d km/h   VİTES %s   RPM %4d" % [int(car.speed_kmh), car.get_gear_text(), int(car.rpm)], Vector2(x, y), 9.5, TEXT)
	y += 15.0 * _sc
	_text("AERO %5.1f kN   DRAG %5.1f kN" % [float(tel["downforce"]) / 1000.0, float(tel["drag"]) / 1000.0], Vector2(x, y), 9.5, TEXT)
	y += 15.0 * _sc
	_text("YAN %5.2f g     BOY %5.2f g" % [absf(float(tel["lat_accel"])), float(tel["long_accel"])], Vector2(x, y), 9.5, TEXT)
	y += 20.0 * _sc
	_text("TEKER      YÜK     SLIP    KAYMA", Vector2(x, y), 9.0, DIM, _semi)
	draw_line(Vector2(x, y + 5.0 * _sc), Vector2(pos.x + panel.x - 14.0 * _sc, y + 5.0 * _sc), Color(1, 1, 1, 0.1), 1.0)
	y += 15.0 * _sc
	var labels := ["FL", "FR", "RL", "RR"]
	var wheel_data: Array = tel["wheels"]
	for i in 4:
		var wd: Dictionary = wheel_data[i]
		var col := TEXT if bool(wd["contact"]) else RED
		var surf_name := String(wd["surface"])
		var surf := "ASFALT"
		match surf_name:
			"asphalt":
				surf = "ASFALT"
			"escape_asphalt":
				surf = "KAÇIŞ"
			"kerb":
				surf = "KERB"
			"air":
				surf = "HAVA"
			_:
				surf = "ÇAKIL"
		_text("%s  %04d N  %+5.2f  %5.2f  %s" % [
			labels[i], int(float(wd["load"])), float(wd["slip_ratio"]),
			float(wd["slip_angle"]), surf], Vector2(x, y), 9.0, col)
		y += 14.0 * _sc
	y += 4.0 * _sc
	_text("TC %s   ABS %s   VİTES %s   %s" % [
		"AKTİF" if car.tc_active else ("HAZIR" if car.tc_enabled else "KAPALI"),
		"AKTİF" if car.abs_active else ("HAZIR" if car.abs_enabled else "KAPALI"),
		"GERİ (R)" if car.gear == -1 else "OTOMATİK",
		"HAVA" if car.is_airborne else "TEMAS"],
		Vector2(x, y + 4.0 * _sc), 9.0, DIM)


# ---------------------------------------------------------------------------
# Text helpers
# ---------------------------------------------------------------------------
func _text(text: String, pos: Vector2, px: float, color: Color, font: Font = null) -> void:
	draw_string(font if font != null else _body, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		maxi(8, int(round(px * _sc))), color)


func _text_right(text: String, right: Vector2, px: float, color: Color, font: Font = null) -> void:
	var sz := maxi(8, int(round(px * _sc)))
	var f := font if font != null else _body
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(f, Vector2(right.x - tw, right.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, color)


func _text_centered(text: String, cx: float, baseline: float, px: float, color: Color, font: Font = null) -> void:
	var sz := maxi(8, int(round(px * _sc)))
	var f := font if font != null else _body
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(f, Vector2(cx - tw * 0.5 + 2.0 * _sc, baseline + 2.0 * _sc), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0, 0, 0, color.a * 0.55))
	draw_string(f, Vector2(cx - tw * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, color)


func _width(text: String, px: float, font: Font) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(round(px * _sc)))).x


func _fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var total_ms := int(round(t * 1000.0))
	var mins := int(total_ms / 60000)
	var rem := total_ms % 60000
	return "%d:%02d.%03d" % [mins, int(rem / 1000), rem % 1000]


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
