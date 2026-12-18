class_name FlybyUI
extends RefCounted
## Shared Flyby Motorsports UI palette, fonts, widget styling and procedural
## vector glyphs ("Next-Gen Grid" design language).
##
## The HUD and touch controls reuse the constants, fonts and button_style()
## below, so their values and signatures are kept stable. Everything added for
## the v2.0 menus is additive.

const ACCENT := Color(1.0, 0.356, 0.078)
const ACCENT_DEEP := Color(0.72, 0.19, 0.03)
const ACCENT_HOT := Color(1.0, 0.50, 0.19)
const CYAN := Color(0.235, 0.792, 0.945)
const TEXT := Color(0.912, 0.945, 0.965)
const DIM := Color(0.55, 0.62, 0.69)
const PANEL := Color(0.024, 0.036, 0.056, 0.88)
const PANEL_SOLID := Color(0.031, 0.047, 0.070, 0.96)
const STROKE := Color(0.18, 0.26, 0.35, 0.90)
const GREEN := Color(0.36, 0.95, 0.48)
const RED := Color(1.0, 0.24, 0.16)
const YELLOW := Color(1.0, 0.79, 0.20)

# --- v2.0 additions -------------------------------------------------------
const GOLD := Color(1.0, 0.80, 0.26)
const SILVER := Color(0.80, 0.86, 0.93)
const BRONZE := Color(0.88, 0.56, 0.35)
const BG_DEEP := Color(0.024, 0.035, 0.054)
const GLASS := Color(0.035, 0.055, 0.086, 0.88)
const GLASS_HI := Color(0.060, 0.092, 0.136, 0.94)
const STROKE_SOFT := Color(0.42, 0.54, 0.68, 0.26)
const INK := Color(0.035, 0.046, 0.068)

static var _display: Font
static var _body: Font
static var _semibold: Font
static var _numerals: Font
static var _tracked: Dictionary = {}
static var _theme: Theme


static func display() -> Font:
	if _display == null:
		_display = _load_font("res://assets/fonts/Rajdhani-Bold.ttf")
	return _display


static func body() -> Font:
	if _body == null:
		_body = _load_font("res://assets/fonts/TitilliumWeb-Regular.ttf")
	return _body


static func semibold() -> Font:
	if _semibold == null:
		_semibold = _load_font("res://assets/fonts/TitilliumWeb-SemiBold.ttf")
	return _semibold


static func numerals() -> Font:
	if _numerals == null:
		_numerals = _load_font("res://assets/fonts/Rajdhani-SemiBold.ttf")
	return _numerals


## Letter-spaced variant of a font (micro-labels / kickers). Cached per spacing.
static func tracked(spacing: int = 1, base: Font = null) -> Font:
	var src: Font = base if base != null else semibold()
	var key := "%s|%d" % [str(src.get_instance_id()), spacing]
	if _tracked.has(key):
		return _tracked[key]
	var fv := FontVariation.new()
	fv.base_font = src
	fv.spacing_glyph = spacing
	_tracked[key] = fv
	return fv


static func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Font:
			return res
	return ThemeDB.fallback_font


# ---------------------------------------------------------------------------
# Colour helpers
# ---------------------------------------------------------------------------
static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))


static func mix_color(a: Color, b: Color, t: float) -> Color:
	var k := clampf(t, 0.0, 1.0)
	return Color(lerpf(a.r, b.r, k), lerpf(a.g, b.g, k), lerpf(a.b, b.b, k), lerpf(a.a, b.a, k))


static func brighten(color: Color, amount: float) -> Color:
	return mix_color(color, Color(1.0, 1.0, 1.0, color.a), clampf(amount, 0.0, 1.0))


## Catalog spec strings of locked cars end with " · YAKINDA"; the menus show
## availability in a dedicated badge, so strip that token from the spec line.
static func clean_specs(specs: String) -> String:
	var parts := specs.split("·")
	var kept := PackedStringArray()
	for part in parts:
		var token := part.strip_edges()
		if token.is_empty() or token == "YAKINDA":
			continue
		kept.append(token)
	return "  ·  ".join(kept)


## Uppercase Turkish-aware label compare helper (locale-insensitive).
static func label_is(text: String, expected: String) -> bool:
	return text.strip_edges().to_upper() == expected.strip_edges().to_upper()


## Shorten text with a trailing ellipsis so it fits a pixel width.
static func fit_text(font: Font, text: String, px: int, max_width: float) -> String:
	if max_width <= 0.0 or text.is_empty():
		return ""
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_width:
		return text
	var out := text
	while out.length() > 1 and font.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > max_width:
		out = out.substr(0, out.length() - 1)
	return out.strip_edges() + "…"


# ---------------------------------------------------------------------------
# Style boxes
# ---------------------------------------------------------------------------
## Legacy generic button/panel box. HUD and touch controls depend on its exact
## geometry – leave the defaults untouched and add new helpers below instead.
static func button_style(fill: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(6)
	style.anti_aliasing = true
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	return style


static func card_style(fill: Color, accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color(accent.r, accent.g, accent.b, 0.72)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(8)
	style.anti_aliasing = true
	style.shadow_color = Color(0, 0, 0, 0.38)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 18.0
	style.content_margin_bottom = 18.0
	return style


## Frosted-glass card: tinted hairline border, optional accent side bar, soft
## drop shadow and generous padding. Used by the v2.0 garage/spec/pause cards.
static func glass_style(fill: Color = GLASS, accent: Color = ACCENT, left_bar: float = 3.0, radius: int = 14, shadow_size: int = 22, border_alpha: float = 0.42) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color(accent.r, accent.g, accent.b, border_alpha)
	style.border_width_left = int(round(left_bar))
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.46)
	style.shadow_size = shadow_size
	style.shadow_offset = Vector2(0.0, 8.0)
	style.content_margin_left = 24.0
	style.content_margin_right = 24.0
	style.content_margin_top = 20.0
	style.content_margin_bottom = 20.0
	return style


## Small rounded chip / pill box.
static func pill_style(fill: Color, border: Color, radius: int = 10, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


## Segmented option button (settings + quick condition selectors).
static func segment_style(active: bool, accent: Color = ACCENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if active:
		style.bg_color = accent
		style.border_color = Color(1.0, 1.0, 1.0, 0.34)
		style.shadow_color = Color(accent.r, accent.g, accent.b, 0.34)
		style.shadow_size = 8
		style.shadow_offset = Vector2(0.0, 2.0)
	else:
		style.bg_color = Color(0.036, 0.058, 0.090, 0.86)
		style.border_color = Color(0.40, 0.52, 0.66, 0.28)
		style.shadow_color = Color(0, 0, 0, 0)
		style.shadow_size = 0
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	style.anti_aliasing = true
	return style


static func _make_slider_grabber(ring_color: Color, core_color: Color) -> ImageTexture:
	var size := 20
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(9.5, 9.5)
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(center)
			var col := Color(0, 0, 0, 0)
			if d <= 4.2:
				col = core_color
			elif d <= 7.8:
				col = ring_color
			elif d <= 9.2:
				var alpha := clampf(1.0 - (d - 7.8) / 1.4, 0.0, 1.0)
				col = Color(ring_color.r, ring_color.g, ring_color.b, alpha * 0.45)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func make_theme() -> Theme:
	if _theme != null:
		return _theme
	var theme := Theme.new()
	theme.default_font = body()
	theme.default_font_size = 20

	theme.set_stylebox("normal", "Button", button_style(Color(0.040, 0.060, 0.092, 0.94), Color(0.32, 0.43, 0.56, 0.55)))
	theme.set_stylebox("hover", "Button", button_style(Color(0.072, 0.108, 0.152, 0.98), Color(1.0, 0.50, 0.20, 0.86)))
	theme.set_stylebox("pressed", "Button", button_style(Color(0.115, 0.072, 0.038, 1.0), ACCENT))
	theme.set_stylebox("focus", "Button", button_style(Color(0, 0, 0, 0), Color(1.0, 0.62, 0.36, 0.95), 2))
	theme.set_stylebox("disabled", "Button", button_style(Color(0.028, 0.038, 0.052, 0.62), Color(0.18, 0.24, 0.31, 0.55)))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(0.42, 0.48, 0.55))
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_font("font", "Button", semibold())
	theme.set_font_size("font_size", "Button", 22)

	theme.set_color("font_color", "Label", TEXT)
	theme.set_font("font", "Label", body())

	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL_SOLID
	panel.border_color = Color(0.30, 0.42, 0.56, 0.55)
	panel.set_border_width_all(1)
	panel.border_width_top = 2
	panel.set_corner_radius_all(12)
	panel.anti_aliasing = true
	panel.shadow_color = Color(0, 0, 0, 0.44)
	panel.shadow_size = 18
	panel.shadow_offset = Vector2(0, 6)
	panel.content_margin_left = 28.0
	panel.content_margin_right = 28.0
	panel.content_margin_top = 24.0
	panel.content_margin_bottom = 24.0
	theme.set_stylebox("panel", "PanelContainer", panel)

	theme.set_color("font_color", "CheckButton", TEXT)
	theme.set_color("font_pressed_color", "CheckButton", ACCENT)
	theme.set_font("font", "CheckButton", semibold())
	theme.set_font_size("font_size", "CheckButton", 20)

	var slider_rail := StyleBoxFlat.new()
	slider_rail.bg_color = Color(0.016, 0.025, 0.040, 0.96)
	slider_rail.border_color = Color(0.24, 0.34, 0.45, 0.72)
	slider_rail.set_border_width_all(1)
	slider_rail.set_corner_radius_all(4)
	slider_rail.content_margin_top = 4.0
	slider_rail.content_margin_bottom = 4.0
	theme.set_stylebox("slider", "HSlider", slider_rail)

	var slider_fill := StyleBoxFlat.new()
	slider_fill.bg_color = ACCENT
	slider_fill.set_corner_radius_all(4)
	slider_fill.content_margin_top = 4.0
	slider_fill.content_margin_bottom = 4.0
	theme.set_stylebox("grabber_area", "HSlider", slider_fill)

	var slider_fill_hot := StyleBoxFlat.new()
	slider_fill_hot.bg_color = Color(1.0, 0.48, 0.18)
	slider_fill_hot.set_corner_radius_all(4)
	slider_fill_hot.content_margin_top = 4.0
	slider_fill_hot.content_margin_bottom = 4.0
	theme.set_stylebox("grabber_area_highlight", "HSlider", slider_fill_hot)

	theme.set_icon("grabber", "HSlider", _make_slider_grabber(Color(0.07, 0.11, 0.16), ACCENT))
	theme.set_icon("grabber_highlight", "HSlider", _make_slider_grabber(ACCENT, Color.WHITE))
	theme.set_icon("grabber_disabled", "HSlider", _make_slider_grabber(Color(0.14, 0.18, 0.22), DIM))
	theme.set_color("font_color", "HSlider", TEXT)
	_theme = theme
	return theme


static func primary_button_style() -> StyleBoxFlat:
	var style := button_style(ACCENT, Color(1.0, 0.72, 0.48), 1)
	style.content_margin_top = 16.0
	style.content_margin_bottom = 16.0
	style.shadow_color = Color(0, 0, 0, 0.38)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 4)
	return style


static func heading(text: String, size_px: int, color: Color = TEXT) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", display())
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label


static func text_label(text: String, size_px: int, color: Color = TEXT, font: Font = null) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font if font != null else body())
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label


static func make_button(text: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 58)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_override("font", semibold())
	button.add_theme_font_size_override("font_size", 22)
	if primary:
		button.add_theme_stylebox_override("normal", primary_button_style())
		var hover := button_style(Color(1.0, 0.46, 0.15), Color(1.0, 0.72, 0.48), 1)
		hover.content_margin_top = 16.0
		hover.content_margin_bottom = 16.0
		hover.shadow_color = Color(1.0, 0.38, 0.10, 0.34)
		hover.shadow_size = 18
		hover.shadow_offset = Vector2(0, 5)
		button.add_theme_stylebox_override("hover", hover)
		var pressed := button_style(ACCENT_DEEP, ACCENT, 2)
		pressed.content_margin_top = 16.0
		pressed.content_margin_bottom = 16.0
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_color_override("font_color", Color(0.055, 0.03, 0.015))
		button.add_theme_color_override("font_hover_color", Color(0.05, 0.02, 0.0))
		button.add_theme_color_override("font_pressed_color", Color.WHITE)
		# Keep the CTA label dark when the button owns keyboard focus (the
		# shared theme's focus colour is white, which washed out on orange).
		button.add_theme_color_override("font_focus_color", Color(0.055, 0.03, 0.015))
	return button


# ---------------------------------------------------------------------------
# Procedural vector glyphs (no bitmap / SVG import dependency, crisp at any DPI)
# ---------------------------------------------------------------------------
## Brand crest: chamfered hexagon plate with a bold angular "F".
static func draw_emblem(canvas: CanvasItem, center: Vector2, r: float, main_color: Color = ACCENT, ink: Color = INK) -> void:
	var hex := PackedVector2Array([
		center + Vector2(-r * 0.62, -r), center + Vector2(r * 0.62, -r),
		center + Vector2(r, 0.0), center + Vector2(r * 0.62, r),
		center + Vector2(-r * 0.62, r), center + Vector2(-r, 0.0),
	])
	canvas.draw_colored_polygon(hex, main_color)
	var hi := PackedVector2Array([
		center + Vector2(-r * 0.62, -r), center + Vector2(r * 0.62, -r),
		center + Vector2(r, 0.0), center + Vector2(0.0, 0.0),
	])
	canvas.draw_colored_polygon(hi, Color(1.0, 1.0, 1.0, 0.10))
	# Angular F
	var f := PackedVector2Array([
		center + Vector2(-r * 0.36, -r * 0.58), center + Vector2(-r * 0.12, -r * 0.58),
		center + Vector2(-r * 0.12, r * 0.58), center + Vector2(-r * 0.36, r * 0.58),
	])
	canvas.draw_colored_polygon(f, ink)
	canvas.draw_rect(Rect2(center + Vector2(-r * 0.14, -r * 0.58), Vector2(r * 0.66, r * 0.21)), ink, true)
	canvas.draw_rect(Rect2(center + Vector2(-r * 0.14, -r * 0.15), Vector2(r * 0.50, r * 0.2)), ink, true)
	# Speed notch on the right
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(r * 0.50, -r * 0.58), center + Vector2(r * 0.76, -r * 0.58),
		center + Vector2(r * 0.76, -r * 0.30), center + Vector2(r * 0.50, -r * 0.30),
	]), Color(ink, 0.92))


## Line-art icon centred on `center`, fitting roughly in a 2*s box.
## `hole` lets ring/hollow details punch through coloured tiles.
static func draw_icon(canvas: CanvasItem, icon: String, center: Vector2, s: float, color: Color, weight: float = 2.0, hole: Color = Color(0, 0, 0, 0)) -> void:
	var w := maxf(weight, 1.0)
	match icon:
		"steering":
			canvas.draw_arc(center, s, 0.0, TAU, 40, color, w, true)
			canvas.draw_line(center + Vector2(-s * 0.94, s * 0.14), center + Vector2(-s * 0.3, s * 0.14), color, w * 0.9, true)
			canvas.draw_line(center + Vector2(s * 0.94, s * 0.14), center + Vector2(s * 0.3, s * 0.14), color, w * 0.9, true)
			canvas.draw_line(center + Vector2(0.0, s * 0.94), center + Vector2(0.0, s * 0.32), color, w * 0.9, true)
			canvas.draw_circle(center + Vector2(0.0, s * 0.08), s * 0.34, color)
			if hole.a > 0.0:
				canvas.draw_circle(center + Vector2(0.0, s * 0.08), s * 0.14, hole)
		"flag":
			canvas.draw_line(center + Vector2(-s * 0.66, -s * 0.98), center + Vector2(-s * 0.66, s * 0.98), color, w * 1.05, true)
			var x0 := -s * 0.66
			var y0 := -s * 0.88
			var cell := s * 0.46
			for row in 3:
				for col in 3:
					if (row + col) % 2 == 0:
						canvas.draw_rect(Rect2(center + Vector2(x0 + col * cell, y0 + row * cell), Vector2(cell + 0.6, cell + 0.6)), color, true)
			var outline := PackedVector2Array([
				center + Vector2(x0, y0), center + Vector2(x0 + cell * 3.0, y0),
				center + Vector2(x0 + cell * 3.0, y0 + cell * 3.0), center + Vector2(x0, y0 + cell * 3.0),
				center + Vector2(x0, y0),
			])
			canvas.draw_polyline(outline, color, w * 0.7, true)
		"stopwatch":
			var c2 := center + Vector2(0.0, s * 0.13)
			var rr := s * 0.78
			canvas.draw_arc(c2, rr, 0.0, TAU, 40, color, w, true)
			canvas.draw_line(c2 + Vector2(0.0, -rr), c2 + Vector2(0.0, -rr - s * 0.28), color, w * 1.1, true)
			canvas.draw_line(c2 + Vector2(-s * 0.24, -rr - s * 0.28), c2 + Vector2(s * 0.24, -rr - s * 0.28), color, w * 1.25, true)
			canvas.draw_line(c2 + Vector2(s * 0.55, -s * 0.58), c2 + Vector2(s * 0.80, -s * 0.82), color, w * 1.25, true)
			canvas.draw_line(c2, c2 + Vector2(s * 0.42, -s * 0.34), color, w, true)
			canvas.draw_circle(c2, s * 0.11, color)
		"sliders":
			var ys := [-s * 0.62, 0.0, s * 0.62]
			var xs := [s * 0.34, -s * 0.3, s * 0.12]
			for i in 3:
				var y: float = ys[i]
				canvas.draw_line(center + Vector2(-s * 0.95, y), center + Vector2(s * 0.95, y), color, w * 0.95, true)
				var kp := center + Vector2(xs[i], y)
				canvas.draw_circle(kp, s * 0.30, color)
				if hole.a > 0.0:
					canvas.draw_circle(kp, s * 0.12, hole)
		"play":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(-s * 0.55, -s * 0.82), center + Vector2(s * 0.86, 0.0),
				center + Vector2(-s * 0.55, s * 0.82),
			]), color)
		"pause":
			canvas.draw_line(center + Vector2(-s * 0.36, -s * 0.72), center + Vector2(-s * 0.36, s * 0.72), color, s * 0.42, true)
			canvas.draw_line(center + Vector2(s * 0.36, -s * 0.72), center + Vector2(s * 0.36, s * 0.72), color, s * 0.42, true)
		"restart":
			var r2 := s * 0.76
			var start_a := deg_to_rad(-24.0)
			var end_a := deg_to_rad(270.0)
			canvas.draw_arc(center, r2, start_a, end_a, 44, color, w * 1.15, true)
			var p := center + Vector2(cos(end_a), sin(end_a)) * r2
			# tangent at 270deg points right
			canvas.draw_colored_polygon(PackedVector2Array([
				p + Vector2(-s * 0.05, -s * 0.43), p + Vector2(s * 0.48, 0.0),
				p + Vector2(-s * 0.05, s * 0.43),
			]), color)
		"home":
			var roof := PackedVector2Array([
				center + Vector2(-s * 0.92, 0.0), center + Vector2(0.0, -s * 0.92),
				center + Vector2(s * 0.92, 0.0),
			])
			canvas.draw_polyline(roof, color, w, true)
			var walls := PackedVector2Array([
				center + Vector2(-s * 0.66, -s * 0.08), center + Vector2(-s * 0.66, s * 0.86),
				center + Vector2(s * 0.66, s * 0.86), center + Vector2(s * 0.66, -s * 0.08),
			])
			canvas.draw_polyline(walls, color, w, true)
			canvas.draw_rect(Rect2(center + Vector2(-s * 0.16, s * 0.32), Vector2(s * 0.32, s * 0.54)), color, true)
		"power":
			canvas.draw_arc(center, s * 0.82, deg_to_rad(-58.0), deg_to_rad(238.0), 44, color, w * 1.05, true)
			canvas.draw_line(center + Vector2(0.0, -s * 1.0), center + Vector2(0.0, s * 0.10), color, w * 1.15, true)
		"chevron_right":
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(-s * 0.36, -s * 0.70), center + Vector2(s * 0.36, 0.0),
				center + Vector2(-s * 0.36, s * 0.70),
			]), color, w, true)
		"chevron_left":
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(s * 0.36, -s * 0.70), center + Vector2(-s * 0.36, 0.0),
				center + Vector2(s * 0.36, s * 0.70),
			]), color, w, true)
		"arrow_right":
			canvas.draw_line(center + Vector2(-s * 0.85, 0.0), center + Vector2(s * 0.80, 0.0), color, w, true)
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(s * 0.25, -s * 0.52), center + Vector2(s * 0.82, 0.0),
				center + Vector2(s * 0.25, s * 0.52),
			]), color, w, true)
		"check":
			canvas.draw_polyline(PackedVector2Array([
				center + Vector2(-s * 0.78, 0.05 * s), center + Vector2(-s * 0.18, s * 0.60),
				center + Vector2(s * 0.86, -s * 0.62),
			]), color, w * 1.25, true)
		"lock":
			canvas.draw_arc(center + Vector2(0.0, -s * 0.14), s * 0.44, PI, TAU, 24, color, w, true)
			canvas.draw_line(center + Vector2(-s * 0.44, -s * 0.14), center + Vector2(-s * 0.44, s * 0.06), color, w, true)
			canvas.draw_line(center + Vector2(s * 0.44, -s * 0.14), center + Vector2(s * 0.44, s * 0.06), color, w, true)
			canvas.draw_rect(Rect2(center + Vector2(-s * 0.72, s * 0.0), Vector2(s * 1.44, s * 0.92)), color, true)
			if hole.a > 0.0:
				canvas.draw_circle(center + Vector2(0.0, s * 0.42), s * 0.14, hole)
		"sun":
			canvas.draw_circle(center, s * 0.38, color)
			for i in 8:
				var ang := float(i) * PI / 4.0
				var d := Vector2(cos(ang), sin(ang))
				canvas.draw_line(center + d * s * 0.62, center + d * s * 0.94, color, w * 0.95, true)
		"sunset":
			var hz := center + Vector2(0.0, s * 0.52)
			canvas.draw_arc(hz, s * 0.46, PI, TAU, 24, color, w * 1.5, true)
			canvas.draw_line(hz + Vector2(-s * 0.96, s * 0.16), hz + Vector2(s * 0.96, s * 0.16), color, w, true)
			for i in 5:
				var ang2 := deg_to_rad(-155.0 + float(i) * 32.5)
				var d2 := Vector2(cos(ang2), sin(ang2))
				canvas.draw_line(hz + d2 * s * 0.72, hz + d2 * s * 1.04, color, w * 0.9, true)
		"moon":
			canvas.draw_arc(center + Vector2(s * 0.08, 0.0), s * 0.76, deg_to_rad(42.0), deg_to_rad(318.0), 36, color, s * 0.40, true)
		"rain":
			for i in 3:
				var x := -s * 0.58 + float(i) * s * 0.56
				var y0 := -s * 0.52 + (float(i % 2) * s * 0.30)
				canvas.draw_line(center + Vector2(x + s * 0.18, y0), center + Vector2(x - s * 0.10, y0 + s * 1.02), color, w * 1.15, true)
				canvas.draw_circle(center + Vector2(x + s * 0.18, y0), w * 0.55, color)
		"tire":
			canvas.draw_arc(center, s * 0.92, 0.0, TAU, 40, color, w * 1.25, true)
			canvas.draw_arc(center, s * 0.50, 0.0, TAU, 32, color, w * 0.95, true)
			canvas.draw_circle(center, s * 0.11, color)
			for i in 8:
				var ang3 := float(i) * PI / 4.0 + PI / 8.0
				var d3 := Vector2(cos(ang3), sin(ang3))
				canvas.draw_line(center + d3 * s * 0.74, center + d3 * s * 0.92, color, w * 0.75, true)
		"dot":
			canvas.draw_circle(center, s * 0.5, color)
		_:
			canvas.draw_arc(center, s * 0.8, 0.0, TAU, 32, color, w, true)
