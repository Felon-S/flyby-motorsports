extends RefCounted
## Flyby Motorsports "Next-Gen Grid" UI FX toolkit.
##
## Loaded through preload("res://scripts/ui/ui_fx.gd") rather than a class_name
## so it works without an editor class-cache rescan. Contains lightweight,
## fully procedural custom-drawn widgets:
##   Glyph     – crisp vector emblem / icon
##   Backdrop  – slow telemetry grid + scan sweep behind the menu
##   ModeCard  – premium mode / action button (primary, glass, ghost)
##   CarCard   – showroom roster card with status pill and accent edge
##   StatBar   – animated segmented performance bar
## Everything is drawn with a handful of 2D primitives, no shaders and no
## per-frame node churn, so the menus stay at 60 FPS.

const ACCENT := Color(1.0, 0.356, 0.078)


static func make_backdrop(mode: String = "main", accent: Color = ACCENT) -> Control:
	var b := Backdrop.new()
	b.mode = mode
	b.accent = accent
	return b


# ---------------------------------------------------------------------------
class Glyph extends Control:
	var kind := "emblem"
	var icon := "flag"
	var color := Color(1.0, 1.0, 1.0)
	var accent := Color(0.035, 0.046, 0.068)
	var glyph_size := 8.0
	var weight := 2.0
	var hole := Color(0, 0, 0, 0)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func _draw() -> void:
		var c := size * 0.5
		if kind == "emblem":
			FlybyUI.draw_emblem(self, c, minf(size.x, size.y) * 0.46, color, accent)
		else:
			FlybyUI.draw_icon(self, icon, c, glyph_size, color, weight, hole)


# ---------------------------------------------------------------------------
class Backdrop extends Control:
	var mode := "main"
	var accent := Color(1.0, 0.356, 0.078)
	var _t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		set_process(true)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		var is_pause := mode == "pause"
		var cool := Color(0.62, 0.76, 0.92)
		# --- fine telemetry grid, fading out toward the live car area ---
		var grid_w := w if is_pause else w * 0.62
		var step := 64.0
		var cols := int(grid_w / step) + 1
		for i in cols:
			var x := float(i) * step
			var fade := 1.0 - pow(float(i) / float(maxi(1, cols - 1)), 2.2)
			draw_line(Vector2(x, 0.0), Vector2(x, h), FlybyUI.with_alpha(cool, (0.050 if is_pause else 0.038) * fade), 1.0)
		var rows := int(h / step) + 1
		for j in rows:
			var y := float(j) * step
			draw_line(Vector2(0.0, y), Vector2(grid_w, y), FlybyUI.with_alpha(cool, 0.022), 1.0)
		# small registration crosses on a sparse grid (keeps draw calls low)
		for i in range(1, cols, 3):
			var fade2 := 1.0 - pow(float(i) / float(maxi(1, cols - 1)), 1.6)
			for j in range(1, rows, 3):
				var p := Vector2(float(i) * step, float(j) * step)
				var mc := FlybyUI.with_alpha(accent, (0.20 if is_pause else 0.16) * fade2)
				draw_line(p + Vector2(-3.5, 0.0), p + Vector2(3.5, 0.0), mc, 1.0)
				draw_line(p + Vector2(0.0, -3.5), p + Vector2(0.0, 3.5), mc, 1.0)
		# --- slow scanning sweep (telemetry read-out) ---
		var sweep_w := w if is_pause else w * 0.56
		var speed := 74.0 if is_pause else 30.0
		var sy := fmod(_t * speed, h + 180.0) - 90.0
		draw_line(Vector2(0.0, sy), Vector2(sweep_w, sy), FlybyUI.with_alpha(accent, 0.10 if is_pause else 0.13), 1.5, true)
		for k in range(1, 5):
			var yy := sy - float(k) * 4.0
			draw_line(Vector2(0.0, yy), Vector2(sweep_w, yy), FlybyUI.with_alpha(accent, (0.050 if is_pause else 0.062) * (1.0 - float(k) / 5.0)), 1.0)
		# --- brand slashes ---
		if is_pause:
			for i in 3:
				draw_line(Vector2(36.0 + float(i) * 16.0, h * 0.17), Vector2(h * 0.17 * 0.55 + 50.0 + float(i) * 16.0, 30.0), FlybyUI.with_alpha(accent, 0.20 - float(i) * 0.055), 2.0, true)
		else:
			for i in 3:
				var x0 := w * 0.615 + float(i) * 24.0
				draw_line(Vector2(x0, h * 0.048 + float(i) * 20.0), Vector2(x0 + h * 0.085, -10.0), FlybyUI.with_alpha(accent, 0.20 - float(i) * 0.055), 2.0, true)
			# corner target bracket, top right
			var bx := w - 44.0
			var by := 30.0
			draw_polyline(PackedVector2Array([Vector2(bx - 16.0, by), Vector2(bx, by), Vector2(bx, by + 16.0)]), FlybyUI.with_alpha(FlybyUI.TEXT, 0.30), 1.4, true)


# ---------------------------------------------------------------------------
class ModeCard extends Button:
	var title := ""
	var subtitle := ""
	var meta := ""
	var badge := ""
	var glyph := "flag"
	var accent := Color(1.0, 0.356, 0.078)
	var variant := "glass"   # primary | glass | ghost
	var trailing := ""
	var title_size := 30
	var show_chevron := true

	var _hover := 0.0
	var _sb: StyleBoxFlat
	var _sb_icon: StyleBoxFlat
	var _sb_badge: StyleBoxFlat
	var _sb_focus: StyleBoxFlat
	var _f_title: Font
	var _f_sub: Font
	var _f_meta: Font
	var _f_badge: Font

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		_sb = StyleBoxFlat.new()
		_sb.anti_aliasing = true
		_sb_icon = StyleBoxFlat.new()
		_sb_icon.anti_aliasing = true
		_sb_badge = StyleBoxFlat.new()
		_sb_badge.anti_aliasing = true
		_sb_focus = StyleBoxFlat.new()
		_sb_focus.anti_aliasing = true
		_f_title = FlybyUI.display()
		_f_sub = FlybyUI.semibold()
		_f_meta = FlybyUI.tracked(1)
		_f_badge = FlybyUI.tracked(1)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)
		set_process(true)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var target := 1.0 if (is_hovered() or has_focus()) and not disabled else 0.0
		if not is_equal_approx(_hover, target):
			_hover = move_toward(_hover, target, delta * 9.0)
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.5 or h <= 0.5:
			return
		var hv := clampf(_hover, 0.0, 1.0)
		var pressed := is_pressed() and not disabled
		var oy := 1.0 if pressed else 0.0
		var ink := Color(0.035, 0.046, 0.068)
		var acc := accent
		var ghost := variant == "ghost"
		var title_col := Color.WHITE
		var sub_col := Color(0.82, 0.88, 0.93, 0.86)
		var meta_col := acc
		var icon_col := acc
		var tile_fill := Color(acc.r, acc.g, acc.b, 0.14)
		var tile_border := Color(acc.r, acc.g, acc.b, 0.45)
		var tile_hole := Color(0.07, 0.095, 0.135, 0.98)
		var arrow_col := Color(0.62, 0.70, 0.79, 0.75)
		var fill := Color.BLACK
		var border := Color.WHITE
		var bw_left := 1
		var radius := 12
		var shadow_col := Color(0, 0, 0, 0)
		var shadow_sz := 0
		var shadow_off := Vector2.ZERO
		var badge_text_col := FlybyUI.brighten(acc, 0.25)
		var badge_fill := Color(acc.r, acc.g, acc.b, 0.14)
		var badge_border := Color(acc.r, acc.g, acc.b, 0.55)
		if variant == "primary":
			fill = FlybyUI.mix_color(Color(1.0, 0.39, 0.085), Color(1.0, 0.53, 0.21), hv)
			if disabled:
				fill = Color(0.20, 0.22, 0.25, 0.85)
			if pressed:
				fill = FlybyUI.mix_color(fill, Color(0.86, 0.29, 0.05), 0.35)
			border = FlybyUI.mix_color(Color(1.0, 0.74, 0.52, 0.60), Color(1.0, 0.90, 0.76, 0.96), hv)
			shadow_col = FlybyUI.mix_color(Color(0.0, 0.0, 0.0, 0.42), Color(1.0, 0.38, 0.08, 0.40), hv)
			shadow_sz = int(round(lerpf(12.0, 24.0, hv)))
			shadow_off = Vector2(0.0, lerpf(6.0, 8.0, hv))
			title_col = ink
			sub_col = Color(ink, 0.82)
			meta_col = Color(ink, 0.72)
			icon_col = Color(1.0, 0.97, 0.94)
			tile_fill = Color(0.06, 0.045, 0.03, 0.22)
			tile_border = Color(1.0, 1.0, 1.0, 0.28)
			tile_hole = Color(0.94, 0.43, 0.12)
			arrow_col = Color(ink, 0.86)
			badge_fill = Color(ink, 0.90)
			badge_border = Color(ink, 0.95)
			badge_text_col = Color(1.0, 0.88, 0.76)
		elif variant == "glass":
			fill = FlybyUI.mix_color(Color(0.036, 0.054, 0.084, 0.86), Color(0.068, 0.096, 0.142, 0.95), hv)
			border = FlybyUI.mix_color(Color(0.42, 0.54, 0.68, 0.25), Color(acc.r, acc.g, acc.b, 0.90), hv)
			bw_left = 3
			shadow_col = FlybyUI.mix_color(Color(0.0, 0.0, 0.0, 0.36), Color(acc.r, acc.g, acc.b, 0.30), hv)
			shadow_sz = int(round(lerpf(10.0, 22.0, hv)))
			shadow_off = Vector2(0.0, 5.0)
			title_col = Color.WHITE
			sub_col = FlybyUI.mix_color(Color(0.82, 0.88, 0.93, 0.86), Color(1.0, 1.0, 1.0, 0.96), hv)
			meta_col = FlybyUI.mix_color(Color(acc.r, acc.g, acc.b, 0.94), FlybyUI.brighten(acc, 0.22), hv)
			icon_col = FlybyUI.brighten(acc, 0.10)
			tile_fill = Color(acc.r, acc.g, acc.b, 0.13 + 0.05 * hv)
			tile_border = Color(acc.r, acc.g, acc.b, 0.42 + 0.25 * hv)
			arrow_col = FlybyUI.mix_color(Color(0.60, 0.68, 0.78, 0.70), Color(1.0, 0.92, 0.86, 1.0), hv)
		else:
			fill = FlybyUI.mix_color(Color(0.030, 0.046, 0.072, 0.62), Color(0.062, 0.090, 0.132, 0.90), hv)
			border = FlybyUI.mix_color(Color(1.0, 1.0, 1.0, 0.075), Color(acc.r, acc.g, acc.b, 0.55), hv)
			radius = 10
			shadow_col = Color(acc.r, acc.g, acc.b, 0.20 * hv)
			shadow_sz = int(round(12.0 * hv))
			shadow_off = Vector2(0.0, 3.0)
			title_col = FlybyUI.mix_color(Color(0.86, 0.90, 0.94, 0.92), Color.WHITE, hv)
			icon_col = FlybyUI.mix_color(Color(acc.r, acc.g, acc.b, 0.85), FlybyUI.brighten(acc, 0.25), hv)
			tile_fill = Color(acc.r, acc.g, acc.b, 0.10 + 0.08 * hv)
			tile_border = Color(acc.r, acc.g, acc.b, 0.30 + 0.30 * hv)
			arrow_col = FlybyUI.mix_color(Color(0.55, 0.64, 0.74, 0.65), Color(1.0, 1.0, 1.0, 0.95), hv)
		if disabled:
			fill = Color(0.044, 0.060, 0.086, 0.88)
			border = Color(0.42, 0.50, 0.60, 0.30)
			bw_left = 3
			radius = 12
			shadow_col = Color(0, 0, 0, 0)
			shadow_sz = 0
			title_col = Color(0.62, 0.68, 0.76)
			sub_col = Color(0.48, 0.55, 0.63)
			meta_col = Color(0.48, 0.55, 0.63)
			icon_col = Color(0.54, 0.62, 0.71)
			tile_fill = Color(1.0, 1.0, 1.0, 0.045)
			tile_border = Color(1.0, 1.0, 1.0, 0.11)
			arrow_col = Color(0.42, 0.49, 0.57)
			badge = ""
		_sb.bg_color = fill
		_sb.border_color = border
		_sb.set_border_width_all(1)
		_sb.border_width_left = bw_left
		_sb.set_corner_radius_all(radius)
		_sb.shadow_color = shadow_col
		_sb.shadow_size = shadow_sz
		_sb.shadow_offset = shadow_off
		draw_style_box(_sb, Rect2(Vector2(0.0, oy), Vector2(w, h)))
		# glass highlight along the top edge
		draw_line(Vector2(float(radius) + 4.0, 1.5 + oy), Vector2(w - float(radius) - 4.0, 1.5 + oy), Color(1.0, 1.0, 1.0, (0.20 if variant == "primary" and not disabled else 0.07) + 0.04 * hv), 1.0, true)
		# --- icon tile ---
		var tile_sz := 38.0 if ghost else 58.0
		var pad_l := 15.0 if ghost else 18.0
		var tile_x := pad_l
		var tile_y := (h - tile_sz) * 0.5 + oy
		var tile_rect := Rect2(tile_x, tile_y, tile_sz, tile_sz)
		_sb_icon.bg_color = tile_fill
		_sb_icon.border_color = tile_border
		_sb_icon.set_border_width_all(1)
		_sb_icon.set_corner_radius_all(int(tile_sz * 0.28) if not ghost else 9)
		draw_style_box(_sb_icon, tile_rect)
		FlybyUI.draw_icon(self, glyph, tile_rect.position + tile_rect.size * 0.5, tile_sz * 0.255, icon_col, 2.1 if ghost else 2.5, tile_hole)
		# --- typography ---
		var pad_r := 14.0 if ghost else 18.0
		var text_x := tile_rect.end.x + (12.0 if ghost else 16.0)
		var arrow_x := w - pad_r - 8.0
		var text_right := (arrow_x - 14.0) if show_chevron else (w - pad_r)
		if ghost:
			var ts := float(title_size)
			var ty := (h - ts) * 0.5 + oy
			var avail_g := text_right - text_x
			draw_string(_f_title, Vector2(text_x, ty + ts * 0.80), FlybyUI.fit_text(_f_title, title, title_size, avail_g), HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, title_col)
			if trailing != "":
				var tw := _f_sub.get_string_size(trailing, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				var tx2 := text_right - tw
				draw_string(_f_sub, Vector2(tx2, h * 0.5 + oy + 4.0), trailing, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, FlybyUI.mix_color(Color(0.55, 0.63, 0.72, 0.82), Color(0.90, 0.94, 0.98, 1.0), hv))
		else:
			var has_sub := subtitle != ""
			var has_meta := meta != ""
			var lt := float(title_size) * 1.04
			var ls := 17.0 if has_sub else 0.0
			var lm := 16.0 if has_meta else 0.0
			var block_h := lt
			if has_sub:
				block_h += 2.0 + ls
			if has_meta:
				block_h += 2.0 + lm
			var y := (h - block_h) * 0.5 + oy
			var avail := arrow_x - 14.0 - text_x
			if badge != "":
				# keep the title clear of the top-right badge on narrow widths
				avail = minf(avail, w - pad_r - 110.0 - text_x)
			draw_string(_f_title, Vector2(text_x, y + float(title_size) * 0.82), FlybyUI.fit_text(_f_title, title, title_size, avail), HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, title_col)
			y += lt
			if has_sub:
				y += 2.0
				draw_string(_f_sub, Vector2(text_x, y + 12.5), FlybyUI.fit_text(_f_sub, subtitle, 12, avail), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sub_col)
				y += ls
			if has_meta:
				y += 2.0
				draw_string(_f_meta, Vector2(text_x, y + 11.5), FlybyUI.fit_text(_f_meta, meta, 11, avail), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, meta_col)
			if badge != "":
				var bw := _f_badge.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 18.0
				var bh := 21.0
				var bx := w - pad_r - bw
				var byy := 13.0 + oy
				_sb_badge.bg_color = badge_fill
				_sb_badge.border_color = badge_border
				_sb_badge.set_border_width_all(1)
				_sb_badge.set_corner_radius_all(6)
				draw_style_box(_sb_badge, Rect2(bx, byy, bw, bh))
				draw_string(_f_badge, Vector2(bx + 9.0, byy + 14.6), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, badge_text_col)
		# --- chevron ---
		if show_chevron:
			var slide := 4.0 * ease(hv, 0.4)
			FlybyUI.draw_icon(self, "chevron_right", Vector2(arrow_x + slide, h * 0.5 + oy), 6.5, arrow_col, 2.3)
		if has_focus() and not disabled:
			_sb_focus.bg_color = Color(0, 0, 0, 0)
			_sb_focus.set_border_width_all(2)
			_sb_focus.border_color = Color(1.0, 1.0, 1.0, 0.94) if variant == "primary" else FlybyUI.brighten(acc, 0.35)
			_sb_focus.set_corner_radius_all(radius + 3)
			draw_style_box(_sb_focus, Rect2(Vector2(-3.0, -3.0), Vector2(w + 6.0, h + 6.0)))


# ---------------------------------------------------------------------------
class CarCard extends Button:
	var car_index := 0
	var car_name := ""
	var class_tag := ""
	var specs := ""
	var unlocked := true
	var accent := Color(1.0, 0.356, 0.078)
	var selected := false
	var name_size := 22

	var _hover := 0.0
	var _sel := 0.0
	var _sb: StyleBoxFlat
	var _sb_pill: StyleBoxFlat
	var _sb_focus: StyleBoxFlat

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		_sb = StyleBoxFlat.new()
		_sb.anti_aliasing = true
		_sb_pill = StyleBoxFlat.new()
		_sb_pill.anti_aliasing = true
		_sb_focus = StyleBoxFlat.new()
		_sb_focus.anti_aliasing = true
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)
		if not selected:
			_sel = 0.0
		set_process(true)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var target := 1.0 if (is_hovered() or has_focus()) else 0.0
		var st := 1.0 if selected else 0.0
		var changed := false
		if not is_equal_approx(_hover, target):
			_hover = move_toward(_hover, target, delta * 9.0)
			changed = true
		if not is_equal_approx(_sel, st):
			_sel = move_toward(_sel, st, delta * 7.0)
			changed = true
		if changed:
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.5 or h <= 0.5:
			return
		var hv := clampf(_hover, 0.0, 1.0)
		var sv := clampf(_sel, 0.0, 1.0)
		var oy := 1.0 if is_pressed() else 0.0
		var acc := accent
		var emphasis := clampf(maxf(sv, hv), 0.0, 1.0)
		var fill_off := FlybyUI.mix_color(Color(0.028, 0.043, 0.068, 0.90), Color(0.050, 0.074, 0.110, 0.96), hv)
		var fill_on := FlybyUI.mix_color(Color(0.052, 0.076, 0.110, 0.96), acc, 0.17)
		var fill := FlybyUI.mix_color(fill_off, FlybyUI.brighten(fill_on, 0.04 * hv), sv)
		var border_off := FlybyUI.mix_color(FlybyUI.mix_color(Color(0.40, 0.52, 0.66, 0.30), acc, 0.45), acc, hv)
		var border := FlybyUI.mix_color(border_off, acc, sv)
		var glow := clampf(maxf(0.30 * sv, 0.14 * hv), 0.0, 0.42)
		_sb.bg_color = fill
		_sb.border_color = border
		_sb.set_border_width_all(1)
		_sb.border_width_left = 3
		_sb.set_corner_radius_all(11)
		_sb.shadow_color = Color(acc.r, acc.g, acc.b, glow)
		_sb.shadow_size = int(round(16.0 * clampf(maxf(sv, hv), 0.0, 1.0)))
		_sb.shadow_offset = Vector2(0.0, 4.0)
		draw_style_box(_sb, Rect2(Vector2(0.0, oy), Vector2(w, h)))
		draw_line(Vector2(14.0, 1.5 + oy), Vector2(w - 14.0, 1.5 + oy), Color(1.0, 1.0, 1.0, 0.06 + 0.05 * hv), 1.0, true)
		var pad_l := 18.0
		var line_class := 14.0
		var line_name := float(name_size) * 1.08
		var line_specs := 15.0
		var gap1 := 5.0
		var gap2 := 2.0
		var total := line_class + gap1 + line_name + gap2 + line_specs
		var top := (h - total) * 0.5 + oy + 1.0
		# status pill
		var st_col := FlybyUI.GREEN if unlocked else FlybyUI.YELLOW
		var st_text := "HAZIR" if unlocked else "YAKINDA"
		var st_font := FlybyUI.tracked(1)
		var tw := st_font.get_string_size(st_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var pill_w := tw + 31.0
		var pill_h := 21.0
		var pill_rect := Rect2(w - pad_l - pill_w, top - 3.0, pill_w, pill_h)
		_sb_pill.bg_color = FlybyUI.with_alpha(st_col, 0.13)
		_sb_pill.border_color = FlybyUI.with_alpha(st_col, 0.48)
		_sb_pill.set_border_width_all(1)
		_sb_pill.set_corner_radius_all(10)
		draw_style_box(_sb_pill, pill_rect)
		draw_circle(Vector2(pill_rect.position.x + 11.5, pill_rect.position.y + pill_h * 0.5), 3.0, st_col)
		draw_string(st_font, Vector2(pill_rect.position.x + 19.0, pill_rect.position.y + 14.7), st_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, FlybyUI.brighten(st_col, 0.12))
		# class tag (left of pill)
		var tag_col := FlybyUI.mix_color(Color(0.56, 0.64, 0.73), FlybyUI.mix_color(Color(0.80, 0.86, 0.92), FlybyUI.brighten(acc, 0.25), 0.45), emphasis)
		draw_string(st_font, Vector2(pad_l, top + 10.5), FlybyUI.fit_text(st_font, class_tag, 10, pill_rect.position.x - pad_l - 10.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tag_col)
		# name
		var name_col := FlybyUI.mix_color(Color(0.84, 0.88, 0.92), Color.WHITE, emphasis)
		if not unlocked:
			name_col = FlybyUI.mix_color(name_col, Color(0.70, 0.77, 0.84), 0.35 * (1.0 - sv))
		var f_title := FlybyUI.display()
		draw_string(f_title, Vector2(pad_l, top + line_class + gap1 + float(name_size) * 0.86), FlybyUI.fit_text(f_title, car_name, name_size, w - pad_l * 2.0), HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, name_col)
		# specs
		var sp_col := FlybyUI.mix_color(Color(0.56, 0.64, 0.73, 0.92), Color(0.82, 0.88, 0.94, 0.98), emphasis)
		var f_spec := FlybyUI.semibold()
		draw_string(f_spec, Vector2(pad_l, top + line_class + gap1 + line_name + gap2 + 11.5), FlybyUI.fit_text(f_spec, specs, 12, w - pad_l * 2.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, sp_col)
		if has_focus():
			_sb_focus.bg_color = Color(0, 0, 0, 0)
			_sb_focus.set_border_width_all(2)
			_sb_focus.border_color = FlybyUI.mix_color(acc, Color.WHITE, 0.45)
			_sb_focus.set_corner_radius_all(13)
			draw_style_box(_sb_focus, Rect2(Vector2(-3.0, -3.0), Vector2(w + 6.0, h + 6.0)))


# ---------------------------------------------------------------------------
class ArrowButton extends Button:
	var glyph := "chevron_left"
	var accent := Color(1.0, 0.356, 0.078)
	var glyph_scale := 8.0

	var _hover := 0.0
	var _sb: StyleBoxFlat
	var _sb_focus: StyleBoxFlat

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
		_sb = StyleBoxFlat.new()
		_sb.anti_aliasing = true
		_sb_focus = StyleBoxFlat.new()
		_sb_focus.anti_aliasing = true
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)
		set_process(true)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var target := 1.0 if (is_hovered() or has_focus()) and not disabled else 0.0
		if not is_equal_approx(_hover, target):
			_hover = move_toward(_hover, target, delta * 10.0)
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.5 or h <= 0.5:
			return
		var hv := clampf(_hover, 0.0, 1.0)
		var oy := 1.0 if (is_pressed() and not disabled) else 0.0
		var acc := accent
		var radius := minf(w, h) * 0.5 - 2.0
		_sb.bg_color = FlybyUI.mix_color(Color(0.028, 0.044, 0.070, 0.84), acc, hv)
		_sb.border_color = FlybyUI.mix_color(Color(1.0, 1.0, 1.0, 0.18), FlybyUI.brighten(acc, 0.38), hv)
		_sb.set_border_width_all(1)
		_sb.set_corner_radius_all(int(radius))
		_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.34 - 0.10 * hv) if hv < 0.5 else Color(acc.r, acc.g, acc.b, 0.30 + 0.18 * hv)
		_sb.shadow_size = int(round(lerpf(12.0, 20.0, hv)))
		_sb.shadow_offset = Vector2(0.0, 4.0)
		draw_style_box(_sb, Rect2(Vector2(0.0, oy), Vector2(w, h)))
		var col := FlybyUI.mix_color(Color(0.82, 0.88, 0.94), Color(1.0, 0.98, 0.95), hv)
		if disabled:
			col = Color(0.46, 0.53, 0.62)
		var slide := 2.0 * hv * (1.0 if glyph == "chevron_right" else -1.0)
		FlybyUI.draw_icon(self, glyph, Vector2(w * 0.5 + slide, h * 0.5 + oy), glyph_scale, col, 2.8)
		if has_focus():
			_sb_focus.bg_color = Color(0, 0, 0, 0)
			_sb_focus.set_border_width_all(2)
			_sb_focus.border_color = Color(1.0, 0.96, 0.90, 0.94)
			_sb_focus.set_corner_radius_all(int(radius) + 3)
			draw_style_box(_sb_focus, Rect2(Vector2(-3.0, -3.0), Vector2(w + 6.0, h + 6.0)))


# ---------------------------------------------------------------------------
class StatBar extends Control:
	var label_text := ""
	var score := 0
	var accent := Color(1.0, 0.356, 0.078)
	var progress := 0.0
	var segments := 14

	func _init() -> void:
		custom_minimum_size = Vector2(0, 27)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process(false)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 1.0:
			return
		var cy := h * 0.5
		draw_string(FlybyUI.tracked(1), Vector2(0.0, cy + 4.2), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.64, 0.72, 0.80))
		var x0 := 112.0
		var val_w := 38.0
		var x1 := w - val_w - 6.0
		var gap := 3.0
		var seg_w := (x1 - x0 - gap * float(segments - 1)) / float(segments)
		if seg_w <= 1.0:
			return
		var p := clampf(progress, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - p, 3.0)
		var lit := (float(score) / 100.0) * float(segments) * eased
		var seg_h := 10.0
		var bg := Color(0.12, 0.17, 0.24, 0.80)
		for i in segments:
			var frac := clampf(lit - float(i), 0.0, 1.0)
			var rect := Rect2(x0 + float(i) * (seg_w + gap), cy - seg_h * 0.5, seg_w, seg_h)
			draw_rect(rect, bg, true)
			if frac > 0.001:
				var t := float(i) / float(maxi(1, segments - 1))
				var col := FlybyUI.mix_color(accent, Color(1.0, 0.93, 0.80, accent.a), 0.26 * t * t)
				col.a = lerpf(0.72, 1.0, t)
				draw_rect(Rect2(rect.position, Vector2(seg_w * frac, seg_h)), col, true)
		var shown := int(round(float(score) * eased))
		var val_col := FlybyUI.mix_color(Color(0.66, 0.74, 0.82), Color.WHITE, eased)
		draw_string(FlybyUI.numerals(), Vector2(x1 + 8.0, cy + 6.6), str(shown), HORIZONTAL_ALIGNMENT_RIGHT, w - x1 - 8.0, 19, val_col)
