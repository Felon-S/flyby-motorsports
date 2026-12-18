extends Control
## End-of-session overlay for Race (classification) and Time Attack (medal and
## sector reward screen). Drawn with CanvasItem primitives in the Flyby UI
## language; sits on the MenuLayer above touch controls and handles its own
## mouse/touch/keyboard input.

signal retry_requested
signal menu_requested

const ACCENT := FlybyUI.ACCENT
const CYAN := FlybyUI.CYAN
const TEXT := FlybyUI.TEXT
const DIM := FlybyUI.DIM
const GREEN := FlybyUI.GREEN
const RED := FlybyUI.RED
const YELLOW := FlybyUI.YELLOW

var _mode := ""
var _race_rows: Array = []
var _race_meta: Dictionary = {}
var _ta_data: Dictionary = {}

var _retry_rect := Rect2()
var _menu_rect := Rect2()
var _hover_retry := false
var _hover_menu := false
var _panel_style: StyleBoxFlat
var _anim := 0.0
var _sc := 1.0
var _time := 0.0
var _body: Font
var _semi: Font
var _display: Font
var _num: Font


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_body = FlybyUI.body()
	_semi = FlybyUI.semibold()
	_display = FlybyUI.display()
	_num = FlybyUI.numerals()
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.016, 0.025, 0.039, 0.985)
	_panel_style.border_color = Color(1.0, 1.0, 1.0, 0.10)
	_panel_style.set_border_width_all(1)
	_panel_style.set_corner_radius_all(12)
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.60)
	_panel_style.shadow_size = 28
	_panel_style.shadow_offset = Vector2(0.0, 10.0)
	_panel_style.anti_aliasing = true
	set_process(false)


func show_race(rows: Array, meta: Dictionary) -> void:
	_mode = "race"
	_race_rows = rows
	_race_meta = meta
	_open()


func show_time_attack(data: Dictionary) -> void:
	_mode = "time_attack"
	_ta_data = data
	_open()


func _open() -> void:
	_anim = 0.0
	_time = 0.0
	_hover_retry = false
	_hover_menu = false
	visible = true
	set_process(true)
	queue_redraw()


func hide_overlay() -> void:
	visible = false
	_mode = ""
	set_process(false)


func is_open() -> bool:
	return visible


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_anim = minf(_anim + delta * 3.4, 1.0)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var lp := get_global_transform_with_canvas().affine_inverse() * mm.position
		_hover_retry = _retry_rect.has_point(lp)
		_hover_menu = _menu_rect.has_point(lp)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var lp := get_global_transform_with_canvas().affine_inverse() * mb.position
			_click(lp)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			var lp := get_global_transform_with_canvas().affine_inverse() * st.position
			_click(lp)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.keycode == KEY_SPACE:
				_emit_retry()
				get_viewport().set_input_as_handled()
			elif key.keycode == KEY_ESCAPE:
				menu_requested.emit()
				get_viewport().set_input_as_handled()


func _click(lp: Vector2) -> void:
	if _retry_rect.has_point(lp):
		_emit_retry()
	elif _menu_rect.has_point(lp):
		menu_requested.emit()


func _emit_retry() -> void:
	retry_requested.emit()


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------
func _draw() -> void:
	if _mode == "" or size.x < 10.0 or size.y < 10.0:
		return
	_sc = clampf(size.y / 900.0, 0.55, 2.0)
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Color(0.006, 0.010, 0.017, 0.80))
	# Soft accent sweep along the top edge for depth.
	draw_rect(Rect2(0, 0, w, 3.0 * _sc), Color(ACCENT, 0.55))
	draw_rect(Rect2(0, 3.0 * _sc, w, 1.0), Color(1, 1, 1, 0.06))
	if _mode == "race":
		_draw_race(w, h)
	else:
		_draw_time_attack(w, h)


func _draw_panel_bg(rect: Rect2, accent: Color) -> void:
	# Entrance: slide up slightly and fade in.
	var ease := 1.0 - pow(1.0 - _anim, 3.0)
	var off := (1.0 - ease) * 26.0 * _sc
	draw_set_transform(Vector2(0.0, off))
	draw_style_box(_panel_style, rect)
	# Header glow strip.
	draw_rect(Rect2(rect.position.x + 1.0, rect.position.y + 1.0, rect.size.x - 2.0, 4.0 * _sc), accent)
	# Faint top sheen.
	draw_rect(Rect2(rect.position.x + 1.0, rect.position.y + 4.0 * _sc, rect.size.x - 2.0, 34.0 * _sc), Color(1, 1, 1, 0.018))


func _draw_race(w: float, h: float) -> void:
	var pw := 960.0 * _sc
	var ph := 668.0 * _sc
	var px := w * 0.5 - pw * 0.5
	var py := h * 0.5 - ph * 0.5
	var panel := Rect2(px, py, pw, ph)
	_draw_panel_bg(panel, ACCENT)
	var x := px + 54.0 * _sc
	var right := px + pw - 54.0 * _sc

	var pos_player := int(_race_meta.get("player_position", 0))
	var laps := int(_race_meta.get("total_laps", 4))
	_text("YARIŞ SONUCU", Vector2(x, py + 64.0 * _sc), 42.0, TEXT, _display)
	_text_right("MONZA  ·  %d TUR  ·  %d ARAÇ" % [laps, _race_rows.size()], Vector2(right, py + 50.0 * _sc), 12.0, DIM, _semi)
	if pos_player > 0:
		var line := "PODİUM!" if pos_player <= 3 else "SIRALAMA TAMAMLANDI"
		_text_right("SEN  ·  P%d  ·  %s" % [pos_player, line], Vector2(right, py + 72.0 * _sc), 15.0,
			YELLOW if pos_player <= 3 else CYAN, _semi)
	draw_line(Vector2(x, py + 92.0 * _sc), Vector2(right, py + 92.0 * _sc), Color(1, 1, 1, 0.10), 1.0)

	# Column headers.
	var col_pos := x + 16.0 * _sc
	var col_name := x + 92.0 * _sc
	var col_team := x + 398.0 * _sc
	var col_time_r := right - 196.0 * _sc
	var col_best_r := right - 4.0 * _sc
	var head_y := py + 120.0 * _sc
	_text("SIRA", Vector2(col_pos, head_y), 10.5, DIM, _semi)
	_text("PİLOT", Vector2(col_name, head_y), 10.5, DIM, _semi)
	_text("TAKIM", Vector2(col_team, head_y), 10.5, DIM, _semi)
	_text_right("TOPLAM SÜRE", Vector2(col_time_r, head_y), 10.5, DIM, _semi)
	_text_right("EN İYİ TUR", Vector2(col_best_r, head_y), 10.5, DIM, _semi)

	var row_top := py + 134.0 * _sc
	var row_h := 70.0 * _sc
	var has_projected := false
	for i in _race_rows.size():
		var r: Dictionary = _race_rows[i]
		var is_player := bool(r.get("is_player", false))
		var projected := bool(r.get("projected", false))
		if projected:
			has_projected = true
		var top := row_top + float(i) * row_h
		var rect := Rect2(px + 34.0 * _sc, top, pw - 68.0 * _sc, row_h - 8.0 * _sc)
		var base := top + row_h * 0.5 + 7.0 * _sc
		if is_player:
			draw_rect(rect, Color(ACCENT, 0.16))
			draw_rect(rect, Color(ACCENT, 0.62), false, 1.4 * _sc)
			draw_rect(Rect2(rect.position.x, rect.position.y, 4.0 * _sc, rect.size.y), ACCENT)
		else:
			draw_rect(rect, Color(1, 1, 1, 0.032 if i % 2 == 0 else 0.014))

		# Position badge.
		var pos := int(r.get("pos", i + 1))
		var pos_col := TEXT
		if pos == 1:
			pos_col = Color(1.0, 0.80, 0.22)
		elif pos == 2:
			pos_col = Color(0.80, 0.86, 0.94)
		elif pos == 3:
			pos_col = Color(0.89, 0.56, 0.30)
		_text("P%d" % pos, Vector2(col_pos, base + 2.0 * _sc), 25.0, pos_col, _num)

		# Team colour chip, number and driver.
		var team_col: Color = r.get("color", Color.WHITE)
		draw_rect(Rect2(col_name, top + 15.0 * _sc, 5.0 * _sc, row_h - 38.0 * _sc), team_col)
		var num_txt := "#%d" % int(r.get("number", 0))
		_text(num_txt, Vector2(col_name + 16.0 * _sc, base - 1.0 * _sc), 14.0, team_col, _num)
		_text(String(r.get("name", "")), Vector2(col_name + 62.0 * _sc, base), 21.0, TEXT, _semi)
		_text(String(r.get("team", "")), Vector2(col_team, base - 1.0 * _sc), 13.5, DIM, _semi)

		# Time / gap.
		var time_val := float(r.get("time", 0.0))
		var gap_val := float(r.get("gap", 0.0))
		if pos == 1:
			_text_right(_fmt(time_val), Vector2(col_time_r, base + 1.0 * _sc), 22.0, TEXT, _num)
		else:
			_text_right("+%.3f%s" % [gap_val, "*" if projected else ""], Vector2(col_time_r, base + 1.0 * _sc), 20.0, TEXT, _num)
		if projected:
			_text_right("TAHMİNİ", Vector2(col_time_r, base + 16.0 * _sc), 8.0, DIM, _semi)
		var best := float(r.get("best_lap", -1.0))
		_text_right(_fmt(best), Vector2(col_best_r, base + 1.0 * _sc), 19.0, CYAN if best > 0.0 else DIM, _num)

	# Footer legend + buttons.
	var footer_y := py + ph - 86.0 * _sc
	draw_line(Vector2(x, footer_y - 12.0 * _sc), Vector2(right, footer_y - 12.0 * _sc), Color(1, 1, 1, 0.08), 1.0)
	if has_projected:
		_text("* Yarış bitmeden tahmini bitiş süresi", Vector2(x, footer_y + 32.0 * _sc), 11.0, DIM, _semi)
	else:
		_text("Tüm araçlar finişi gördü.", Vector2(x, footer_y + 32.0 * _sc), 11.0, DIM, _semi)
	_buttons(py + ph - 84.0 * _sc, px + pw - 48.0 * _sc, "TEKRAR YARIŞ", "ANA MENÜ")
	draw_set_transform(Vector2.ZERO)


func _draw_time_attack(w: float, h: float) -> void:
	var pw := 960.0 * _sc
	var ph := 690.0 * _sc
	var px := w * 0.5 - pw * 0.5
	var py := h * 0.5 - ph * 0.5
	var panel := Rect2(px, py, pw, ph)
	var best := float(_ta_data.get("best_lap", -1.0))
	var medal := String(_ta_data.get("medal", ""))
	var medal_col := _medal_color(medal)
	_draw_panel_bg(panel, CYAN)
	var x := px + 54.0 * _sc
	var right := px + pw - 54.0 * _sc

	_text("ZAMAN SALDIRISI SONUCU", Vector2(x, py + 64.0 * _sc), 42.0, TEXT, _display)
	_text_right("MONZA  ·  %d TUR  ·  EN İYİ TUR" % int(_ta_data.get("total_laps", 3)), Vector2(right, py + 50.0 * _sc), 12.0, DIM, _semi)
	_text_right("SIRALAMA MODU", Vector2(right, py + 72.0 * _sc), 13.0, CYAN, _semi)
	draw_line(Vector2(x, py + 92.0 * _sc), Vector2(right, py + 92.0 * _sc), Color(1, 1, 1, 0.10), 1.0)

	# ---- Left: medal + best lap ----
	var lx := x
	var lw := 352.0 * _sc
	var ring_c := Vector2(lx + lw * 0.5, py + 206.0 * _sc)
	var ring_r := 62.0 * _sc
	draw_circle(ring_c, ring_r + 14.0 * _sc, Color(medal_col, 0.10))
	draw_arc(ring_c, ring_r + 8.0 * _sc, 0.0, TAU, 48, Color(medal_col, 0.22), 5.0 * _sc, true)
	draw_arc(ring_c, ring_r, 0.0, TAU, 48, medal_col, 5.0 * _sc, true)
	draw_circle(ring_c, ring_r - 9.0 * _sc, Color(medal_col, 0.08))
	var medal_text := medal if medal != "" else "YOK"
	_text_centered(medal_text, ring_c.x, ring_c.y + 9.0 * _sc, 27.0, medal_col, _display)
	_text_centered("MADALYA" if medal != "" else "GEÇERLİ TUR YOK", ring_c.x, ring_c.y + ring_r + 34.0 * _sc, 10.5, DIM, _semi)
	_text_centered("EN İYİ TUR", ring_c.x, py + 330.0 * _sc, 10.5, DIM, _semi)
	_text_centered(_fmt(best), ring_c.x, py + 376.0 * _sc, 43.0, TEXT, _num)

	# Goal ladder.
	var goals := [["ALTIN", 96.0], ["GÜMÜŞ", 106.0], ["BRONZ", 118.0]]
	var gvals: Array = _ta_data.get("goals", [])
	if gvals.size() == 3:
		goals = [["ALTIN", float(gvals[0])], ["GÜMÜŞ", float(gvals[1])], ["BRONZ", float(gvals[2])]]
	var gy := py + 408.0 * _sc
	for i in goals.size():
		var gname := String(goals[i][0])
		var gtime := float(goals[i][1])
		var gcol := _medal_color(gname)
		var achieved := best > 0.0 and best < gtime
		var top := gy + float(i) * 40.0 * _sc
		var rect := Rect2(lx, top, lw, 34.0 * _sc)
		draw_rect(rect, Color(gcol, 0.13 if achieved else 0.035))
		if achieved:
			draw_rect(rect, Color(gcol, 0.55), false, 1.0)
		draw_circle(Vector2(lx + 18.0 * _sc, top + 17.0 * _sc), 5.5 * _sc, gcol if achieved else Color(gcol, 0.35))
		_text(gname, Vector2(lx + 36.0 * _sc, top + 22.0 * _sc), 13.0, gcol if achieved else Color(gcol, 0.62), _semi)
		_text_right("< " + _fmt(gtime), Vector2(lx + lw - 72.0 * _sc, top + 22.0 * _sc), 15.0, TEXT if achieved else DIM, _num)
		if achieved:
			_text_right("ALINDI", Vector2(lx + lw - 12.0 * _sc, top + 21.0 * _sc), 9.5, gcol, _semi)

	# ---- Right: sectors + personal bests ----
	var rx := px + 452.0 * _sc
	var rw := px + pw - 54.0 * _sc - rx
	_text("SEANS EN İYİ SEKTÖRLERİ", Vector2(rx, py + 128.0 * _sc), 11.0, DIM, _semi)
	_text_right("KARİYER PB", Vector2(rx + rw, py + 128.0 * _sc), 9.5, DIM, _semi)
	var sectors: Array = _ta_data.get("sectors", [-1.0, -1.0, -1.0])
	var best_sectors: Array = _ta_data.get("best_sectors", [-1.0, -1.0, -1.0])
	for i in 3:
		var top := py + 142.0 * _sc + float(i) * 48.0 * _sc
		draw_rect(Rect2(rx, top, rw, 40.0 * _sc), Color(1, 1, 1, 0.035))
		draw_rect(Rect2(rx, top, 3.0 * _sc, 40.0 * _sc), CYAN if i == 0 else (ACCENT if i == 1 else Color(0.78, 0.60, 1.0)))
		_text("S%d" % (i + 1), Vector2(rx + 16.0 * _sc, top + 26.0 * _sc), 15.0, TEXT, _semi)
		var sec_t := float(sectors[i]) if i < sectors.size() else -1.0
		var sec_b := float(best_sectors[i]) if i < best_sectors.size() else -1.0
		_text(_fmt(sec_t), Vector2(rx + 54.0 * _sc, top + 27.0 * _sc), 24.0, TEXT, _num)
		_text_right(_fmt(sec_b), Vector2(rx + rw - 14.0 * _sc, top + 26.0 * _sc), 15.0, Color(0.78, 0.60, 1.0) if sec_b > 0.0 else DIM, _num)

	draw_line(Vector2(rx, py + 300.0 * _sc), Vector2(rx + rw, py + 300.0 * _sc), Color(1, 1, 1, 0.09), 1.0)
	var pb := float(_ta_data.get("pb", -1.0))
	_text("KİŞİSEL EN İYİ TUR (PB)", Vector2(rx, py + 328.0 * _sc), 10.5, DIM, _semi)
	_text(_fmt(pb), Vector2(rx, py + 362.0 * _sc), 32.0, CYAN if pb > 0.0 else DIM, _num)
	var last_res: Dictionary = _ta_data.get("last_result", {})
	var last_time := float(last_res.get("lap_time", -1.0))
	var last_valid := bool(last_res.get("valid", false))
	_text("SON TUR", Vector2(rx + rw - 190.0 * _sc, py + 328.0 * _sc), 10.5, DIM, _semi)
	_text_right(_fmt(last_time), Vector2(rx + rw, py + 358.0 * _sc), 22.0, TEXT if last_valid else DIM, _num)
	if not last_valid and last_time > 0.0:
		_text_right("GEÇERSİZ", Vector2(rx + rw, py + 328.0 * _sc), 9.5, RED, _semi)

	draw_line(Vector2(rx, py + 384.0 * _sc), Vector2(rx + rw, py + 384.0 * _sc), Color(1, 1, 1, 0.09), 1.0)
	var note := "Hayalet kaydı güncellendi." if bool(_ta_data.get("new_best", false)) else "Hayalet, kişisel en iyi turuyla senkron."
	if not bool(_ta_data.get("ghost", false)):
		note = "Hayalet için geçerli bir tur tamamla."
	_text(note, Vector2(rx, py + 412.0 * _sc), 11.5, DIM, _semi)
	_text("İPUCU: Fren ve kısmi gazda ERS şarj olur; tam gazda dolmaz.", Vector2(rx, py + 436.0 * _sc), 11.0, Color(DIM, 0.85), _body)

	# Footer buttons.
	var footer_y := py + ph - 84.0 * _sc
	draw_line(Vector2(x, footer_y - 12.0 * _sc), Vector2(right, footer_y - 12.0 * _sc), Color(1, 1, 1, 0.08), 1.0)
	_text("Tekrar dene: aynı araçla yeni 3 turluk seans.", Vector2(x, footer_y + 32.0 * _sc), 11.0, DIM, _semi)
	_buttons(footer_y, px + pw - 48.0 * _sc, "TEKRAR DENE", "ANA MENÜ")
	draw_set_transform(Vector2.ZERO)


func _buttons(y: float, right_x: float, retry_text: String, menu_text: String) -> void:
	var bh := 56.0 * _sc
	var menu_w := 188.0 * _sc
	var retry_w := 252.0 * _sc
	_menu_rect = Rect2(right_x - menu_w, y, menu_w, bh)
	_retry_rect = Rect2(_menu_rect.position.x - 16.0 * _sc - retry_w, y, retry_w, bh)
	_draw_button(_retry_rect, retry_text, true, _hover_retry)
	_draw_button(_menu_rect, menu_text, false, _hover_menu)


func _draw_button(rect: Rect2, label: String, primary: bool, hover: bool) -> void:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(6)
	style.anti_aliasing = true
	var text_col := TEXT
	if primary:
		style.bg_color = Color(1.0, 0.46, 0.14) if hover else ACCENT
		style.border_color = Color(1.0, 0.72, 0.46)
		style.set_border_width_all(1)
		style.shadow_color = Color(ACCENT, 0.34)
		style.shadow_size = 10 if hover else 6
		style.shadow_offset = Vector2(0, 3)
		text_col = Color(0.06, 0.03, 0.012)
	else:
		style.bg_color = Color(1, 1, 1, 0.10 if hover else 0.05)
		style.border_color = Color(0.42, 0.56, 0.68, 0.9 if hover else 0.6)
		style.set_border_width_all(1)
	draw_style_box(style, rect)
	var px := 19.0 if primary else 15.0
	_text_centered(label, rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.5 + 7.0 * _sc, px, text_col, _semi)


func _medal_color(medal: String) -> Color:
	match medal:
		"ALTIN":
			return Color(1.0, 0.80, 0.22)
		"GÜMÜŞ":
			return Color(0.80, 0.86, 0.94)
		"BRONZ":
			return Color(0.89, 0.56, 0.30)
	return Color(0.42, 0.48, 0.55)


# ---------------------------------------------------------------------------
# Text helpers
# ---------------------------------------------------------------------------
func _text(text: String, pos: Vector2, px: float, color: Color, font: Font = null) -> void:
	draw_string(font if font != null else _body, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		maxi(8, int(round(px * _sc))), color)


func _text_right(text: String, right: Vector2, px: float, color: Color, font: Font = null) -> void:
	var sz := maxi(8, int(round(px * _sc)))
	var f: Font = font if font != null else _body
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(f, Vector2(right.x - tw, right.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, color)


func _text_centered(text: String, cx: float, baseline: float, px: float, color: Color, font: Font = null) -> void:
	var sz := maxi(8, int(round(px * _sc)))
	var f: Font = font if font != null else _body
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(f, Vector2(cx - tw * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, color)


func _fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var total_ms := int(round(t * 1000.0))
	var mins := int(total_ms / 60000)
	var rem := total_ms % 60000
	return "%d:%02d.%03d" % [mins, int(rem / 1000), rem % 1000]
