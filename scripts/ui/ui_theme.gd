class_name FlybyUI
extends RefCounted
## Shared Flyby Motorsports UI palette, fonts and widget styling.

const ACCENT := Color(1.0, 0.356, 0.078)
const ACCENT_DEEP := Color(0.72, 0.19, 0.03)
const CYAN := Color(0.235, 0.792, 0.945)
const TEXT := Color(0.912, 0.945, 0.965)
const DIM := Color(0.55, 0.62, 0.69)
const PANEL := Color(0.024, 0.036, 0.056, 0.88)
const PANEL_SOLID := Color(0.031, 0.047, 0.070, 0.96)
const STROKE := Color(0.18, 0.26, 0.35, 0.90)
const GREEN := Color(0.36, 0.95, 0.48)
const RED := Color(1.0, 0.24, 0.16)
const YELLOW := Color(1.0, 0.79, 0.20)

static var _display: Font
static var _body: Font
static var _semibold: Font
static var _numerals: Font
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


static func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Font:
			return res
	return ThemeDB.fallback_font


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

	theme.set_stylebox("normal", "Button", button_style(Color(0.042, 0.062, 0.090, 0.94), STROKE))
	theme.set_stylebox("hover", "Button", button_style(Color(0.074, 0.108, 0.150, 0.98), Color(0.42, 0.56, 0.68, 0.92)))
	theme.set_stylebox("pressed", "Button", button_style(Color(0.115, 0.072, 0.038, 1.0), ACCENT))
	theme.set_stylebox("focus", "Button", button_style(Color(0, 0, 0, 0), ACCENT, 2))
	theme.set_stylebox("disabled", "Button", button_style(Color(0.028, 0.038, 0.052, 0.62), Color(0.11, 0.15, 0.20, 0.68)))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(0.38, 0.43, 0.48))
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_font("font", "Button", semibold())
	theme.set_font_size("font_size", "Button", 22)

	theme.set_color("font_color", "Label", TEXT)
	theme.set_font("font", "Label", body())

	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL_SOLID
	panel.border_color = Color(0.22, 0.32, 0.43, 0.85)
	panel.set_border_width_all(1)
	panel.border_width_top = 2
	panel.set_corner_radius_all(8)
	panel.anti_aliasing = true
	panel.shadow_color = Color(0, 0, 0, 0.38)
	panel.shadow_size = 10
	panel.shadow_offset = Vector2(0, 4)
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
	slider_rail.border_color = Color(0.22, 0.31, 0.41, 0.78)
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
	var style := button_style(ACCENT, Color(1.0, 0.58, 0.28), 1)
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
		var hover := button_style(Color(1.0, 0.44, 0.13), Color(1.0, 0.68, 0.42), 1)
		hover.content_margin_top = 16.0
		hover.content_margin_bottom = 16.0
		hover.shadow_color = Color(0, 0, 0, 0.38)
		hover.shadow_size = 10
		hover.shadow_offset = Vector2(0, 4)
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
