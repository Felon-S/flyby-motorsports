class_name RaceHud
extends Control
## Flyby Motorsports mobile race HUD. Drawn with CanvasItem primitives, using the
## project fonts with a compact touch-first layout and cockpit dashboard overlay.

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
var _map_points := PackedVector2Array()
var _map_bounds := Rect2()
var _map_ready := false
var _compact := true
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
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused or not is_instance_valid(main):
		return
	if main.has_method("is_results_open") and main.is_results_open():
		return
	if not (main.in_pit_lane or main.pit_awaiting_choice or main.pit_service_active):
		return
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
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
			# Tapping a compound card only selects it; the separate
			# "SERVİSİ BAŞLAT" button commits the choice and starts service.
			main.select_pit_compound(i, false)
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
	if main.has_method("is_results_open") and main.is_results_open():
		return
	_sc = clampf(size.y / 900.0, 0.55, 2.0)
	_compact = true
	var w := size.x
	var h := size.y
	var m := 22.0 * _sc
	var mode := String(main.get("game_mode"))
	var race_extra := 30.0 * _sc if mode == "race" else 0.0

	_draw_lap_panel(Vector2(m, m), Vector2(330.0 * _sc, 158.0 * _sc + race_extra))
	var map_size := 176.0 * _sc
	_draw_minimap(Vector2(w - m - map_size, m), Vector2(map_size, map_size))
	_draw_ers_panel(Vector2(w - m - map_size, m + map_size + 10.0 * _sc), Vector2(map_size, 58.0 * _sc))
	if mode == "time_attack":
		_draw_ta_panel(w)

	_draw_tire_panel(Vector2(m, m + 168.0 * _sc + race_extra), Vector2(280.0 * _sc, 114.0 * _sc))
	if main.camera_mode != 2:
		_draw_compact_cluster(Vector2(w * 0.5 - 152.0 * _sc, h - 150.0 * _sc), Vector2(304.0 * _sc, 126.0 * _sc))
	else:
		_draw_cockpit(w, h)

	_draw_pit_banner(w, h)
	_draw_messages(w, h)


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
	var mode := String(main.get("game_mode"))
	var x := pos.x + 18.0 * _sc
	var right_x := pos.x + panel.x - 18.0 * _sc
	var gaps: Dictionary = {}

	# Header strip.
	var header := "SERBEST ANTRENMAN"
	if mode == "race":
		header = "YARIŞ"
	elif mode == "time_attack":
		header = "SIRALAMA · ZAMAN SALDIRISI"
	_text(header, Vector2(x, pos.y + 19.0 * _sc), 11.5, CYAN if mode != "time_attack" else ACCENT, _semi)
	_text_right("MONZA", Vector2(right_x, pos.y + 19.0 * _sc), 11.5, DIM, _semi)

	# Lap number & status.
	var lap_y := pos.y + (45.0 if _compact else 52.0) * _sc
	if mode == "race":
		gaps = main.get_race_gaps()
		var pos_now := int(gaps.get("position", 1))
		var total_cars := int(gaps.get("total", 5))
		var pos_col := TEXT
		if pos_now == 1:
			pos_col = Color(1.0, 0.80, 0.22)
		elif pos_now <= 3:
			pos_col = ACCENT
		_text("SIRA", Vector2(x, lap_y - 3.0 * _sc), 11.0, DIM, _semi)
		var p_txt := "P%d" % pos_now
		_text(p_txt, Vector2(x + 40.0 * _sc, lap_y + 4.0 * _sc), 28.0, pos_col, _num)
		_text("/%d" % total_cars, Vector2(x + 44.0 * _sc + _width(p_txt, 28.0, _num), lap_y + 1.0 * _sc), 13.0, DIM, _num)
		var total_laps := int(main.get_race_total_laps())
		var shown_lap := clampi(int(main.current_lap), 1, total_laps)
		var lap_txt := "TUR %d/%d" % [shown_lap, total_laps]
		_text_right(lap_txt, Vector2(right_x, lap_y + 2.0 * _sc), 21.0, TEXT, _num)
		if main.lap_invalid:
			_badge("GEÇERSİZ", Vector2(right_x - _width(lap_txt, 21.0, _num) - 76.0 * _sc, lap_y - 16.0 * _sc), RED)
		elif main.race_active:
			draw_circle(Vector2(right_x - _width(lap_txt, 21.0, _num) - 12.0 * _sc, lap_y - 6.0 * _sc), 3.2 * _sc, GREEN)
	else:
		_text("TUR", Vector2(x, lap_y - 3.0 * _sc), 12.0, DIM, _semi)
		if mode == "time_attack":
			var total_ta := 3
			if is_instance_valid(main.time_attack):
				total_ta = int(main.time_attack.total_laps)
			var lap_txt_ta := "%d" % clampi(int(main.current_lap), 1, total_ta)
			_text(lap_txt_ta, Vector2(x + 42.0 * _sc, lap_y + 4.0 * _sc), 28.0, TEXT, _num)
			_text("/%d" % total_ta, Vector2(x + 48.0 * _sc + _width(lap_txt_ta, 28.0, _num), lap_y + 1.0 * _sc), 14.0, DIM, _num)
		else:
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

	# Live gap strip (race mode only): gap to the car ahead and the car behind.
	if mode == "race":
		var gap_y := pos.y + 173.0 * _sc
		draw_line(Vector2(x, gap_y - 17.0 * _sc), Vector2(right_x, gap_y - 17.0 * _sc), Color(1.0, 1.0, 1.0, 0.07), 1.0)
		var ahead := float(gaps.get("ahead", -1.0))
		var behind := float(gaps.get("behind", -1.0))
		_text("ÖNDEKİ", Vector2(x, gap_y), 9.5, DIM, _semi)
		var ahead_txt := "LİDER" if ahead < 0.0 else "+%.3f" % ahead
		var ahead_col := Color(1.0, 0.80, 0.22) if ahead < 0.0 else YELLOW
		_text(ahead_txt, Vector2(x + 52.0 * _sc, gap_y + 1.0 * _sc), 15.0, ahead_col, _num)
		var behind_txt := "SON" if behind < 0.0 else "+%.3f" % behind
		var bw := _width(behind_txt, 15.0, _num)
		_text_right(behind_txt, Vector2(right_x, gap_y + 1.0 * _sc), 15.0, TEXT if behind >= 0.0 else DIM, _num)
		_text_right("ARKADAKİ", Vector2(right_x - bw - 6.0 * _sc, gap_y), 9.5, DIM, _semi)


func _draw_tire_panel(pos: Vector2, panel: Vector2) -> void:
	_panel(pos, panel, CYAN)
	var x := pos.x + 16.0 * _sc
	var right_x := pos.x + panel.x - 16.0 * _sc
	var y := pos.y + 20.0 * _sc
	_text("LASTİK", Vector2(x, y), 10.5, DIM, _semi)
	_draw_compound_badge(Vector2(x + 50.0 * _sc, y - 13.5 * _sc), _current_compound(), true)
	# Show remaining tire life so the headline agrees with the four wheel bars
	# below (which also display remaining life, 100% = fresh).
	var avg_wear := clampf(car.get_average_wear(), 0.0, 1.0)
	_text_right("%d%%" % int(round((1.0 - avg_wear) * 100.0)),
		Vector2(right_x, y), 14.0, _wear_color(avg_wear), _num)
	_draw_wear_bars(Vector2(x, y + 14.0 * _sc), panel.x - 32.0 * _sc, true)


# ---------------------------------------------------------------------------
# Time Attack strip (sectors, live delta, next medal target)
# ---------------------------------------------------------------------------
func _draw_ta_panel(w: float) -> void:
	if not is_instance_valid(main.time_attack):
		return
	var ta = main.time_attack
	var panel_w := 464.0 * _sc
	var panel_h := 94.0 * _sc
	var pos := Vector2(w * 0.5 - panel_w * 0.5, 72.0 * _sc)
	_panel(pos, Vector2(panel_w, panel_h), CYAN)
	var x := pos.x + 16.0 * _sc
	var right_x := pos.x + panel_w - 16.0 * _sc

	# Live delta against the personal-best lap.
	_text("CANLI DELTA", Vector2(x, pos.y + 18.0 * _sc), 9.5, DIM, _semi)
	var delta_txt := "--.---"
	var delta_col := Color(DIM, 0.8)
	if bool(ta.delta_available):
		if main.lap_invalid:
			delta_txt = "--.---"
			delta_col = Color(DIM, 0.65)
		else:
			var d := float(ta.delta)
			delta_txt = "%+.3f" % d
			delta_col = GREEN if d <= 0.0 else RED
	elif main.race_active and not main._ta_timing_started:
		delta_txt = "HAZIR"
		delta_col = DIM
	_text(delta_txt, Vector2(x, pos.y + 46.0 * _sc), 27.0, delta_col, _num)
	if main.lap_invalid and main.race_active:
		_badge("GEÇERSİZ", Vector2(x + 132.0 * _sc, pos.y + 28.0 * _sc), RED)

	# Next medal target to chase.
	var goal: Dictionary = ta.hud_goal()
	var gcol: Color = goal.get("color", YELLOW)
	_text_right(String(goal.get("label", "HEDEF ALTIN")), Vector2(right_x, pos.y + 18.0 * _sc), 9.5, gcol, _semi)
	_text_right(String(goal.get("value", "")), Vector2(right_x, pos.y + 43.0 * _sc), 19.0, gcol, _num)

	# Sector boxes.
	var gap := 8.0 * _sc
	var box_w := (panel_w - 32.0 * _sc - gap * 2.0) / 3.0
	var box_h := 26.0 * _sc
	var box_y := pos.y + 56.0 * _sc
	for i in 3:
		var info: Dictionary = ta.sector_display(i)
		var bx := x + float(i) * (box_w + gap)
		var rect := Rect2(bx, box_y, box_w, box_h)
		var is_best := bool(info.get("is_best", false))
		var done := bool(info.get("done", false))
		draw_rect(rect, Color(0.78, 0.60, 1.0, 0.16) if is_best else Color(1, 1, 1, 0.045))
		draw_rect(rect, Color(0.78, 0.60, 1.0, 0.78) if is_best else Color(1, 1, 1, 0.10), false, 1.0)
		_text("S%d" % (i + 1), Vector2(bx + 7.0 * _sc, box_y + 17.5 * _sc), 10.0, CYAN, _semi)
		var show_t := -1.0
		var tcol := TEXT
		if done:
			show_t = float(info.get("time", -1.0))
			tcol = Color(0.84, 0.72, 1.0) if is_best else TEXT
		else:
			# Not completed yet: show the personal-best split to beat, dimmed.
			show_t = float(info.get("best", -1.0))
			tcol = Color(0.78, 0.60, 1.0, 0.66)
		_text_right(_fmt(show_t) if show_t > 0.0 else "--:--.---", Vector2(bx + box_w - 8.0 * _sc, box_y + 18.0 * _sc), 13.0, tcol, _num)


# ---------------------------------------------------------------------------
# ERS energy gauge (shown in every driving mode)
# ---------------------------------------------------------------------------
func _draw_ers_panel(pos: Vector2, panel: Vector2) -> void:
	var ers = main.get("ers")
	if ers == null:
		return
	var active := bool(ers.active)
	var charging := bool(ers.charging)
	var ready := bool(ers.ready_for_session)
	var energy := clampf(float(ers.energy), 0.0, 100.0)
	var depleted := bool(ers.depleted)
	var accent := ACCENT if active else (CYAN if ready else Color(DIM, 0.5))
	_panel(pos, panel, accent)
	if active:
		var pulse := 0.7 + 0.3 * sin(_time * 10.0)
		draw_rect(Rect2(pos - Vector2(2.0, 2.0) * _sc, panel + Vector2(4.0, 4.0) * _sc), Color(ACCENT, 0.36 * pulse), false, 2.0 * _sc)
	var x := pos.x + 14.0 * _sc
	var right_x := pos.x + panel.x - 14.0 * _sc
	var title_col := ACCENT if active else (CYAN if ready else DIM)
	_text("ERS", Vector2(x, pos.y + 18.0 * _sc), 11.5, title_col, _semi)
	if active:
		_text("BOOST ×%.2f" % float(ers.boost_scale), Vector2(x + 31.0 * _sc, pos.y + 18.0 * _sc), 8.8, Color(1.0, 0.74, 0.44), _semi)
	_text_right("%d%%" % int(round(energy)), Vector2(right_x, pos.y + 19.0 * _sc), 14.0, TEXT if energy > 0.0 else DIM, _num)

	var bar := Rect2(x, pos.y + 25.0 * _sc, panel.x - 28.0 * _sc, 9.0 * _sc)
	draw_rect(bar, Color(0.0, 0.0, 0.0, 0.42))
	draw_rect(bar, Color(1.0, 1.0, 1.0, 0.07), false, 1.0)
	var ratio := energy / 100.0
	if ratio > 0.001:
		var fill_col := ACCENT if active else (RED if energy < 20.0 else CYAN)
		var segs := 20
		var lit := ratio * float(segs)
		for i in segs:
			var amt := clampf(lit - float(i), 0.0, 1.0)
			if amt <= 0.01:
				continue
			var seg := Rect2(bar.position.x + bar.size.x * float(i) / float(segs) + 1.0, bar.position.y + 1.5 * _sc,
				bar.size.x / float(segs) - 2.0, bar.size.y - 3.0 * _sc)
			draw_rect(seg, Color(fill_col, 0.35 + 0.65 * amt))
		if active:
			draw_rect(Rect2(bar.position - Vector2(1.0, 1.0) * _sc, bar.size + Vector2(2.0, 2.0) * _sc), Color(1.0, 0.80, 0.48, 0.60), false, 1.0)

	var status := String(ers.status_text())
	var status_col := DIM
	if active:
		status_col = Color(1.0, 0.74, 0.44)
	elif charging:
		status_col = CYAN
	elif depleted:
		status_col = RED
	elif not ready:
		status_col = Color(DIM, 0.55)
	_text(status, Vector2(x, pos.y + 50.0 * _sc), 9.0, status_col, _semi)
	if ready and not active:
		_text_right("SHIFT", Vector2(right_x, pos.y + 50.0 * _sc), 8.5, Color(DIM, 0.75), _semi)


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
# Compact Cluster
# ---------------------------------------------------------------------------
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

	if car.pit_limiter_enabled:
		_text_centered("PİT", pos.x + panel.x * 0.5, y, 10.0, YELLOW, _semi)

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

	var chip_y := pos.y + panel.y - 28.0 * _sc
	var chip_x := pos.x + panel.x * 0.5 - 40.0 * _sc
	chip_x = _chip("TC", chip_x, chip_y, car.tc_enabled, YELLOW if car.tc_active else GREEN, car.tc_active)
	_chip("ABS", chip_x + 5.0 * _sc, chip_y, car.abs_enabled, CYAN, car.abs_active)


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

	# Rival dots (race) and the Time Attack ghost.
	if main.has_method("get_minimap_blips"):
		var blips: Array = main.get_minimap_blips()
		for blip in blips:
			var bp: Vector3 = blip.get("pos", Vector3.ZERO)
			var p2 := offset + (Vector2(bp.x, bp.z) - _map_bounds.position) * scale
			var col: Color = blip.get("color", Color.WHITE)
			if bool(blip.get("ghost", false)):
				draw_circle(p2, 4.8 * _sc, Color(0.02, 0.05, 0.08, 0.55))
				draw_arc(p2, 4.8 * _sc, 0.0, TAU, 18, Color(col, 0.95), 1.8 * _sc, true)
				draw_circle(p2, 1.5 * _sc, Color(col, 0.95))
			else:
				draw_circle(p2, 7.0 * _sc, Color(0.0, 0.0, 0.0, 0.55))
				draw_circle(p2, 5.2 * _sc, col)
				draw_arc(p2, 5.2 * _sc, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.72), 1.1 * _sc, true)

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
	# Centre the instrument cluster in the gap between the touch steering pad
	# (left) and the two pedals (right). Centring on w*0.5 put the lap time and
	# compound badge underneath the steering pad and the rim under the pad edge.
	var free_left := 26.0 + minf(600.0, w * 0.42)
	var free_right := w - 26.0 - 216.0 - 16.0
	var cx := (free_left + free_right) * 0.5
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
	var wheel_center := Vector2(cx, h + 40.0 * _sc)
	var wheel_radius := 198.0 * _sc
	draw_arc(wheel_center, wheel_radius, PI, TAU, 72, Color(0.085, 0.10, 0.125, 1.0), 19.0 * _sc, true)
	draw_arc(wheel_center, wheel_radius - 10.0 * _sc, PI, TAU, 72, Color(1, 1, 1, 0.07), 1.6 * _sc, true)
	# Grip markers and a top centre stripe so the wheel reads as a wheel.
	for side: float in [-1.0, 1.0]:
		var ang := PI + 0.38 * side
		var gp := wheel_center + Vector2(cos(ang), sin(ang)) * wheel_radius
		draw_circle(gp, 9.0 * _sc, Color(0.16, 0.18, 0.21, 1.0))
		draw_arc(gp, 9.0 * _sc, 0.0, TAU, 18, Color(ACCENT, 0.55), 2.0 * _sc, true)
	draw_rect(Rect2(cx - 2.0 * _sc, wheel_center.y - wheel_radius - 9.0 * _sc,
		4.0 * _sc, 18.0 * _sc), ACCENT)
	var hub := Rect2(cx - 74.0 * _sc, h - 92.0 * _sc, 148.0 * _sc, 70.0 * _sc)
	draw_rect(hub, Color(0.035, 0.045, 0.058, 1.0))
	draw_rect(hub, Color(1, 1, 1, 0.06), false, 1.0)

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

	var m := 22.0 * _sc
	var panel_w := minf(478.0 * _sc, w - 2.0 * m)
	var panel_h := 164.0 * _sc
	var panel := Vector2(panel_w, panel_h)
	var top_y := maxf(74.0, 74.0 * _sc)
	if w < (330.0 + 176.0 + 478.0 + 80.0) * _sc:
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

		_text(COMPOUND_NAMES[i],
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
		_text("HAMUR KARTINA DOKUNARAK SEÇİN", Vector2(x, footer_y + 17.0 * _sc), 10.0, DIM, _semi)
		var btn_w := 134.0 * _sc
		_pit_confirm_rect = Rect2(right_x - btn_w, footer_y, btn_w, footer_h)
		draw_rect(_pit_confirm_rect, ACCENT)
		draw_rect(_pit_confirm_rect, Color(1.0, 0.72, 0.45), false, 1.2)
		_text_centered("SERVİSİ BAŞLAT", _pit_confirm_rect.position.x + btn_w * 0.5,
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
