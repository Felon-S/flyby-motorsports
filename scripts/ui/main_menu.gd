class_name MainMenu
extends Control
## Flyby Motorsports v2.0 "Next-Gen Grid" main menu.
##
## Layout: live 3D garage backdrop + left editorial column (brand, hero title,
## PRATİK / YARIŞ / SIRALAMA mode cards, utility rows) + right-bottom glass
## "Garage & Circuit" summary card with selected car, best lap, tyre compound
## and live time-of-day / weather quick selectors. The settings drawer covers
## quality, camera, shake, visibility (time/weather) and master volume.

signal practice_requested
## GDScript forbids default values on signal parameters, so the optional
## `car_id` contract is expressed as a plain String argument: the menu always
## emits the selected unlocked car id (handlers may declare
## `func _start_race_mode(car_id: String = "")` and still receive it).
signal race_requested(car_id: String)
signal time_attack_requested(car_id: String)
signal quit_requested

const COMPOUNDS := [
	{
		"name": "YUMUŞAK (S)",
		"short": "S",
		"color": Color(1.0, 0.23, 0.19),
		"hint": "Maks. Tutuş\nHızlı Aşınma",
	},
	{
		"name": "ORTA (M)",
		"short": "M",
		"color": Color(1.0, 0.82, 0.16),
		"hint": "Dengeli Tutuş\nOrta Ömür",
	},
	{
		"name": "SERT (H)",
		"short": "H",
		"color": Color(0.90, 0.95, 0.98),
		"hint": "Uzun Stint\nDüşük Aşınma",
	},
]

const VERSION_LABEL := "v2.0 · NEXT-GEN GRID"
const CATALOG_PATH := "res://scripts/vehicle/car_catalog.gd"
const TIME_OPTIONS := [
	{"id": "day", "label": "GÜNDÜZ"},
	{"id": "sunset", "label": "GÜN BATIMI"},
	{"id": "night", "label": "GECE"},
]
const WEATHER_OPTIONS := [
	{"id": "dry", "label": "KURU"},
	{"id": "rain", "label": "YAĞMURLU"},
]
const UIFX := preload("res://scripts/ui/ui_fx.gd")

var best_lap := -1.0

# Mirrors used only while Settings has no time_of_day / weather field yet.
var _time_of_day_fallback := "day"
var _weather_fallback := "dry"
var _selected_car: Dictionary = {}

# Main layout
var _backdrop: Control
var _root_margin: MarginContainer
var _scroll: ScrollContainer
var _columns: BoxContainer
var _left_col: VBoxContainer
var _right_col: VBoxContainer
var _right_spacer: Control
var _brand_row: HBoxContainer
var _title_block: VBoxContainer
var _tagline_row: HBoxContainer
var _title_label: Label
var _word_label: Label
var _tagline_label: Label
var _modes_box: VBoxContainer
var _practice_button: Button
var _race_button: Button
var _time_attack_button: Button
var _settings_button: Button
var _quit_button: Button
var _mode_cards: Array[Button] = []
var _mode_card_heights: Array[float] = [102.0, 98.0, 98.0]
var _utility_cards: Array[Button] = []
var _mode_buttons: Array[Button] = []
var _intro_tween: Tween
var _intro_serial := 0

# Garage card
var _garage_card: PanelContainer
var _garage_car_class: Label
var _garage_car_name: Label
var _garage_car_specs: Label
var _record_label: Label
var _compound_row: BoxContainer
var _compound_status: Label
var _compound_buttons: Array[Button] = []
var _time_buttons: Array[Button] = []
var _weather_buttons: Array[Button] = []
var _conditions_status: Label

# Settings drawer
var _settings_dim: ColorRect
var _settings_margin: MarginContainer
var _settings_left_spacer: Control
var _settings_panel: PanelContainer
var _settings_box: VBoxContainer
var _volume_label: Label
var _volume_slider: HSlider
var _settings_tween: Tween
var _quality_choice_buttons: Array[Button] = []
var _shake_choice_buttons: Array[Button] = []
var _camera_choice_buttons: Array[Button] = []
var _settings_time_buttons: Array[Button] = []
var _settings_weather_buttons: Array[Button] = []
var _settings_hint_labels: Array[Label] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = FlybyUI.make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_environment_from_settings()
	_backdrop = UIFX.make_backdrop("main", FlybyUI.ACCENT)
	add_child(_backdrop)
	_build_layout()
	_build_settings()
	_refresh_compound_buttons()
	_refresh_environment_buttons()
	_refresh_garage_car()
	_set_settings_visible(false)
	_update_responsive_layout()
	_update_responsive_layout.call_deferred()
	_play_intro.call_deferred()


# ---------------------------------------------------------------------------
# Small builder helpers
# ---------------------------------------------------------------------------
func _glyph(icon: String, color: Color, box: float, glyph_size: float, weight: float = 2.0) -> Control:
	var g := UIFX.Glyph.new()
	g.kind = "icon"
	g.icon = icon
	g.color = color
	g.glyph_size = glyph_size
	g.weight = weight
	g.custom_minimum_size = Vector2(box, box)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return g


func _emblem(color: Color, ink: Color, box: float) -> Control:
	var g := UIFX.Glyph.new()
	g.kind = "emblem"
	g.color = color
	g.accent = ink
	g.custom_minimum_size = Vector2(box, box)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return g


func _make_mode_card(title_text: String, subtitle_text: String, meta_text: String, badge_text: String, icon_name: String, style_variant: String, accent_color: Color, size_px: int, height: float, trailing_text: String = "") -> Button:
	var card := UIFX.ModeCard.new()
	card.title = title_text
	card.subtitle = subtitle_text
	card.meta = meta_text
	card.badge = badge_text
	card.glyph = icon_name
	card.variant = style_variant
	card.accent = accent_color
	card.title_size = size_px
	card.trailing = trailing_text
	card.custom_minimum_size = Vector2(0, height)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return card


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.075)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


# ---------------------------------------------------------------------------
# Main Layout
# ---------------------------------------------------------------------------
func _build_layout() -> void:
	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 10)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.add_child(root_vbox)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_scroll)

	_columns = BoxContainer.new()
	_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 28)
	_columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_columns)

	# ----- Left column: identity + mode cards --------------------------------
	_left_col = VBoxContainer.new()
	_left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_col.add_theme_constant_override("separation", 14)
	_left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_columns.add_child(_left_col)

	_brand_row = HBoxContainer.new()
	_brand_row.add_theme_constant_override("separation", 10)
	_brand_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_brand_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(_brand_row)

	_brand_row.add_child(_emblem(FlybyUI.ACCENT, FlybyUI.INK, 25.0))
	var brand_lbl := FlybyUI.text_label("FLYBY MOTORSPORTS", 13, Color(0.93, 0.95, 0.98), FlybyUI.tracked(2))
	brand_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_brand_row.add_child(brand_lbl)
	var brand_sep := ColorRect.new()
	brand_sep.color = Color(1, 1, 1, 0.22)
	brand_sep.custom_minimum_size = Vector2(1, 13)
	brand_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brand_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brand_row.add_child(brand_sep)
	var version_chip := PanelContainer.new()
	version_chip.add_theme_stylebox_override("panel", FlybyUI.pill_style(Color(1.0, 0.356, 0.078, 0.13), Color(1.0, 0.356, 0.078, 0.55), 6, 1))
	version_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	version_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brand_row.add_child(version_chip)
	var version_lbl := FlybyUI.text_label(VERSION_LABEL, 10, Color(1.0, 0.64, 0.38), FlybyUI.tracked(1))
	version_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	version_chip.add_child(version_lbl)

	_title_block = VBoxContainer.new()
	_title_block.add_theme_constant_override("separation", -8)
	_title_block.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_title_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(_title_block)

	_title_label = FlybyUI.heading("FLYBY", 140, Color.WHITE)
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.42))
	_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_title_label.add_theme_constant_override("shadow_offset_y", 6)
	_title_label.add_theme_constant_override("shadow_outline_size", 0)
	_title_block.add_child(_title_label)

	_word_label = FlybyUI.text_label("M O T O R S P O R T S", 25, FlybyUI.ACCENT, FlybyUI.semibold())
	_word_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
	_word_label.add_theme_constant_override("shadow_offset_y", 2)
	_title_block.add_child(_word_label)

	_tagline_row = HBoxContainer.new()
	_tagline_row.add_theme_constant_override("separation", 12)
	_tagline_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_col.add_child(_tagline_row)
	var accent_bar := ColorRect.new()
	accent_bar.color = FlybyUI.ACCENT
	accent_bar.custom_minimum_size = Vector2(34, 3)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tagline_row.add_child(accent_bar)
	_tagline_label = FlybyUI.text_label("FİZİK TABANLI GT YARIŞ SİMÜLASYONU", 14, Color(0.80, 0.86, 0.92), FlybyUI.tracked(1))
	_tagline_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tagline_row.add_child(_tagline_label)

	_modes_box = VBoxContainer.new()
	_modes_box.custom_minimum_size = Vector2(520, 0)
	_modes_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_modes_box.add_theme_constant_override("separation", 10)
	_left_col.add_child(_modes_box)

	_practice_button = _make_mode_card("PRATİK", "SERBEST ANTRENMAN", "GARAJ & PİST · SINIRSIZ TUR", "", "steering", "primary", FlybyUI.ACCENT, 32, 102.0)
	_practice_button.pressed.connect(_on_practice_pressed)
	_modes_box.add_child(_practice_button)

	_race_button = _make_mode_card("YARIŞ", "AI RAKİPLERE KARŞI", "5 ARAÇ · 4 TUR", "YENİ", "flag", "glass", FlybyUI.ACCENT, 31, 98.0)
	_race_button.pressed.connect(_on_race_pressed)
	_modes_box.add_child(_race_button)

	_time_attack_button = _make_mode_card("SIRALAMA", "ZAMAN SALDIRISI · HOT LAP", "SEKTÖRLER · HAYALET · MADALYA", "YENİ", "stopwatch", "glass", FlybyUI.CYAN, 31, 98.0)
	_time_attack_button.pressed.connect(_on_time_attack_pressed)
	_modes_box.add_child(_time_attack_button)

	var utility_gap := Control.new()
	utility_gap.custom_minimum_size = Vector2(0, 2)
	utility_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modes_box.add_child(utility_gap)

	_settings_button = _make_mode_card("AYARLAR", "", "", "", "sliders", "ghost", FlybyUI.ACCENT, 21, 50.0, "GÖRÜNÜM · KAMERA · SES")
	_settings_button.pressed.connect(_on_settings_pressed)
	_modes_box.add_child(_settings_button)

	_quit_button = _make_mode_card("ÇIKIŞ", "", "", "", "power", "ghost", Color(1.0, 0.36, 0.30), 21, 50.0, "OYUNDAN AYRIL")
	_quit_button.pressed.connect(func() -> void: quit_requested.emit())
	_modes_box.add_child(_quit_button)

	_mode_cards = [_practice_button, _race_button, _time_attack_button]
	_utility_cards = [_settings_button, _quit_button]
	_mode_buttons = [_practice_button, _race_button, _time_attack_button, _settings_button, _quit_button]

	# ----- Right column: live garage summary ---------------------------------
	_right_col = VBoxContainer.new()
	_right_col.size_flags_horizontal = Control.SIZE_SHRINK_END
	_right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_columns.add_child(_right_col)

	_right_spacer = Control.new()
	_right_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_col.add_child(_right_spacer)

	_garage_card = _build_garage_card()
	_right_col.add_child(_garage_card)

	# ----- Footer ------------------------------------------------------------
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(footer)

	var info := FlybyUI.text_label("MONZA PİSTİ  ·  5.79 KM  ·  11 VİRAJ  ·  TEK SÜRÜCÜ", 11, Color(0.60, 0.68, 0.77, 0.88), FlybyUI.tracked(1))
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(info)

	var build := FlybyUI.text_label("SEASON 2026  ·  ANDROID & PC", 11, Color(0.58, 0.66, 0.75, 0.62), FlybyUI.tracked(1))
	build.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer.add_child(build)


func _build_garage_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(504, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_END
	card.add_theme_stylebox_override("panel", FlybyUI.glass_style(Color(0.027, 0.043, 0.070, 0.90), FlybyUI.ACCENT, 3.0, 14, 24, 0.45))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 11)
	card.add_child(vbox)

	# Header row
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 7)
	vbox.add_child(top_row)
	top_row.add_child(_glyph("dot", FlybyUI.ACCENT, 9.0, 6.0, 1.0))
	var badge := FlybyUI.text_label("GARAJ & PİST ÖZETİ", 11, FlybyUI.ACCENT, FlybyUI.tracked(1))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(badge)
	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)
	var circuit := FlybyUI.text_label("MONZA 5.79 KM · 11 VİRAJ", 11, Color(0.64, 0.72, 0.81), FlybyUI.tracked(1))
	circuit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(circuit)

	# Selected car (dynamic from the catalog) + best lap
	var spec_row := HBoxContainer.new()
	spec_row.add_theme_constant_override("separation", 16)
	vbox.add_child(spec_row)

	var car_col := VBoxContainer.new()
	car_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	car_col.add_theme_constant_override("separation", 0)
	spec_row.add_child(car_col)

	_garage_car_class = FlybyUI.text_label("", 11, FlybyUI.ACCENT, FlybyUI.tracked(1))
	car_col.add_child(_garage_car_class)

	_garage_car_name = FlybyUI.heading("", 29, Color.WHITE)
	_garage_car_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	car_col.add_child(_garage_car_name)

	_garage_car_specs = FlybyUI.text_label("", 12, Color(0.68, 0.76, 0.85), FlybyUI.semibold())
	_garage_car_specs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	car_col.add_child(_garage_car_specs)

	var lap_col := VBoxContainer.new()
	lap_col.add_theme_constant_override("separation", 0)
	lap_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spec_row.add_child(lap_col)

	var lap_caption := FlybyUI.text_label("EN İYİ TUR", 10, Color(0.60, 0.68, 0.77), FlybyUI.tracked(1))
	lap_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lap_col.add_child(lap_caption)

	_record_label = FlybyUI.text_label("--:--.---", 26, FlybyUI.DIM, FlybyUI.numerals())
	_record_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lap_col.add_child(_record_label)

	vbox.add_child(_divider())

	# Starting tyre compound selector
	var tire_header := HBoxContainer.new()
	tire_header.add_theme_constant_override("separation", 7)
	vbox.add_child(tire_header)
	tire_header.add_child(_glyph("tire", Color(0.86, 0.90, 0.95), 15.0, 5.5, 1.7))
	var tire_title := FlybyUI.text_label("BAŞLANGIÇ LASTİĞİ", 11, Color(0.88, 0.92, 0.96), FlybyUI.tracked(1))
	tire_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tire_header.add_child(tire_title)
	var tire_spacer := Control.new()
	tire_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tire_header.add_child(tire_spacer)
	_compound_status = FlybyUI.text_label("", 11, FlybyUI.YELLOW, FlybyUI.tracked(1))
	_compound_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tire_header.add_child(_compound_status)

	_compound_row = HBoxContainer.new()
	_compound_row.add_theme_constant_override("separation", 8)
	vbox.add_child(_compound_row)

	_compound_buttons.clear()
	for i in COMPOUNDS.size():
		var data: Dictionary = COMPOUNDS[i]
		var col: Color = data["color"]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 68)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_ALL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(_on_compound_selected.bind(i))
		_compound_row.add_child(btn)

		var inner_margin := MarginContainer.new()
		inner_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner_margin.add_theme_constant_override("margin_left", 10)
		inner_margin.add_theme_constant_override("margin_right", 8)
		inner_margin.add_theme_constant_override("margin_top", 8)
		inner_margin.add_theme_constant_override("margin_bottom", 7)
		btn.add_child(inner_margin)

		var inner := VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 2)
		inner_margin.add_child(inner)

		var title_row := HBoxContainer.new()
		title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_theme_constant_override("separation", 6)
		inner.add_child(title_row)

		var swatch := ColorRect.new()
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.color = col
		swatch.custom_minimum_size = Vector2(5, 13)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.add_child(swatch)

		var name_lbl := FlybyUI.text_label(String(data["name"]), 12, Color.WHITE, FlybyUI.semibold())
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_row.add_child(name_lbl)

		var letter_lbl := FlybyUI.text_label(String(data["short"]), 15, Color(col, 0.95), FlybyUI.numerals())
		letter_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(letter_lbl)

		var hint_lbl := FlybyUI.text_label(String(data["hint"]), 10, Color(0.72, 0.79, 0.87, 0.88), FlybyUI.body())
		hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_lbl.add_theme_constant_override("line_spacing", -1)
		inner.add_child(hint_lbl)

		_compound_buttons.append(btn)

	vbox.add_child(_divider())

	# Live circuit conditions: time of day + weather (Settings.time_of_day / weather)
	var cond_header := HBoxContainer.new()
	cond_header.add_theme_constant_override("separation", 7)
	vbox.add_child(cond_header)
	cond_header.add_child(_glyph("sun", Color(0.86, 0.90, 0.95), 15.0, 5.5, 1.6))
	var cond_title := FlybyUI.text_label("PİST KOŞULLARI", 11, Color(0.88, 0.92, 0.96), FlybyUI.tracked(1))
	cond_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cond_header.add_child(cond_title)
	var cond_spacer := Control.new()
	cond_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cond_header.add_child(cond_spacer)
	_conditions_status = FlybyUI.text_label("", 11, FlybyUI.CYAN, FlybyUI.tracked(1))
	_conditions_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cond_header.add_child(_conditions_status)

	_time_buttons = _build_quick_row(vbox, "SAAT", TIME_OPTIONS, "time")
	_weather_buttons = _build_quick_row(vbox, "HAVA", WEATHER_OPTIONS, "weather")

	return card


func _build_quick_row(parent: VBoxContainer, caption: String, options: Array, kind: String) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_theme_constant_override("margin_top", 0)
	parent.add_child(row)
	var label := FlybyUI.text_label(caption, 11, Color(0.62, 0.70, 0.79), FlybyUI.tracked(1))
	label.custom_minimum_size = Vector2(46, 0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var buttons: Array[Button] = []
	for opt in options:
		var button := Button.new()
		button.text = String(opt["label"])
		button.custom_minimum_size = Vector2(0, 33)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", FlybyUI.tracked(1))
		button.add_theme_font_size_override("font_size", 11)
		var opt_id := String(opt["id"])
		if kind == "time":
			button.pressed.connect(func() -> void: _set_time_of_day(opt_id))
		else:
			button.pressed.connect(func() -> void: _set_weather(opt_id))
		row.add_child(button)
		buttons.append(button)
	return buttons


# ---------------------------------------------------------------------------
# Mode handlers / signals
# ---------------------------------------------------------------------------
func _on_practice_pressed() -> void:
	practice_requested.emit()


func _on_race_pressed() -> void:
	_refresh_garage_car()
	race_requested.emit(_selected_car_id())


func _on_time_attack_pressed() -> void:
	_refresh_garage_car()
	time_attack_requested.emit(_selected_car_id())


func _on_settings_pressed() -> void:
	_set_settings_visible(true)


## Currently selected unlocked car id (falls back to the first unlocked car
## in the catalog, e.g. when the stored id refers to a not-yet-unlocked car).
func _selected_car_id() -> String:
	if not _selected_car.is_empty() and bool(_selected_car.get("unlocked", true)):
		return String(_selected_car.get("id", ""))
	for car in _load_catalog_cars():
		if bool(car.get("unlocked", false)):
			return String(car.get("id", ""))
	return ""


# ---------------------------------------------------------------------------
# Tyres
# ---------------------------------------------------------------------------
func _on_compound_selected(idx: int) -> void:
	Settings.starting_compound = clampi(idx, 0, 2)
	Settings.save_settings()
	_refresh_compound_buttons()


func _compound_style(col: Color, active: bool, hover: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if active:
		style.bg_color = Color(col.r, col.g, col.b, 0.20 if hover else 0.15)
		style.border_color = col
		style.set_border_width_all(2)
		style.shadow_color = Color(col.r, col.g, col.b, 0.24)
		style.shadow_size = 8
		style.shadow_offset = Vector2(0.0, 2.0)
	else:
		style.bg_color = Color(0.058, 0.086, 0.122, 0.94) if hover else Color(0.030, 0.047, 0.075, 0.86)
		style.border_color = Color(col.r, col.g, col.b, 0.62) if hover else Color(0.40, 0.52, 0.66, 0.26)
		style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	style.anti_aliasing = true
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style


func _refresh_compound_buttons() -> void:
	var active := clampi(Settings.starting_compound, 0, COMPOUNDS.size() - 1)
	var active_data: Dictionary = COMPOUNDS[active]
	if _compound_status:
		_compound_status.text = "SEÇİLİ: %s" % String(active_data["name"])
		_compound_status.add_theme_color_override("font_color", active_data["color"])

	for i in _compound_buttons.size():
		var btn := _compound_buttons[i]
		var col: Color = COMPOUNDS[i]["color"]
		var is_active := i == active
		btn.add_theme_stylebox_override("normal", _compound_style(col, is_active, false))
		btn.add_theme_stylebox_override("hover", _compound_style(col, is_active, true))
		btn.add_theme_stylebox_override("pressed", _compound_style(col, true, true))
		btn.add_theme_stylebox_override("focus", FlybyUI.pill_style(Color(0, 0, 0, 0), FlybyUI.with_alpha(col, 0.95), 11, 2))


# ---------------------------------------------------------------------------
# Selected car (from catalog)
# ---------------------------------------------------------------------------
func _load_catalog_cars() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if ResourceLoader.exists(CATALOG_PATH):
		var script := load(CATALOG_PATH)
		if script and script.has_method("get_cars"):
			var loaded: Variant = script.get_cars()
			if loaded is Array:
				for item in loaded:
					if item is Dictionary:
						out.append(item)
	return out


func _refresh_garage_car() -> void:
	var cars := _load_catalog_cars()
	var wanted := ""
	if "selected_car_id" in Settings:
		wanted = String(Settings.selected_car_id)
	var chosen: Dictionary = {}
	for car in cars:
		if String(car.get("id", "")) == wanted:
			chosen = car
			break
	if chosen.is_empty():
		for car in cars:
			if bool(car.get("unlocked", false)):
				chosen = car
				break
	if chosen.is_empty() and not cars.is_empty():
		chosen = cars[0]
	if chosen.is_empty():
		chosen = {
			"id": "flyby_gtp",
			"name": "MIDNIGHT VELOCITY GT-P",
			"class_tag": "LM-GT PROTOTİP · RWD",
			"specs": "570 BG  ·  1000 KG  ·  6 İLERİ OTOMATİK",
			"unlocked": true,
			"accent": FlybyUI.ACCENT,
		}
	_selected_car = chosen
	var accent: Color = chosen.get("accent", FlybyUI.ACCENT)
	if _garage_card:
		_garage_card.add_theme_stylebox_override("panel", FlybyUI.glass_style(Color(0.027, 0.043, 0.070, 0.90), accent, 3.0, 14, 24, 0.46))
	if _garage_car_name:
		_garage_car_name.text = String(chosen.get("name", ""))
	if _garage_car_class:
		_garage_car_class.text = String(chosen.get("class_tag", ""))
		_garage_car_class.add_theme_color_override("font_color", FlybyUI.brighten(accent, 0.14))
	if _garage_car_specs:
		_garage_car_specs.text = FlybyUI.clean_specs(String(chosen.get("specs", "")))


# ---------------------------------------------------------------------------
# Time of day / weather (guarded: the fields are added by the visual branch)
# ---------------------------------------------------------------------------
func _get_time_of_day() -> String:
	if "time_of_day" in Settings:
		var raw := String(Settings.time_of_day).to_lower()
		if raw == "day" or raw == "sunset" or raw == "night":
			return raw
	return _time_of_day_fallback


func _get_weather() -> String:
	if "weather" in Settings:
		var raw := String(Settings.weather).to_lower()
		if raw == "dry" or raw == "rain":
			return raw
	return _weather_fallback


func _sync_environment_from_settings() -> void:
	_time_of_day_fallback = _get_time_of_day()
	_weather_fallback = _get_weather()


func _set_time_of_day(value: String) -> void:
	if value != "day" and value != "sunset" and value != "night":
		return
	_time_of_day_fallback = value
	if "time_of_day" in Settings:
		Settings.time_of_day = value
	Settings.save_settings()
	_refresh_environment_buttons()


func _set_weather(value: String) -> void:
	if value != "dry" and value != "rain":
		return
	_weather_fallback = value
	if "weather" in Settings:
		Settings.weather = value
	Settings.save_settings()
	_refresh_environment_buttons()


func _option_label(options: Array, id: String) -> String:
	for opt in options:
		if String(opt["id"]) == id:
			return String(opt["label"])
	return id


func _apply_option_style(button: Button, active: bool, accent: Color = FlybyUI.ACCENT) -> void:
	if button == null:
		return
	if active:
		button.add_theme_stylebox_override("normal", FlybyUI.segment_style(true, accent))
		button.add_theme_stylebox_override("hover", FlybyUI.segment_style(true, FlybyUI.brighten(accent, 0.14)))
		button.add_theme_stylebox_override("pressed", FlybyUI.segment_style(true, FlybyUI.brighten(accent, 0.05)))
		var dark := Color(0.050, 0.032, 0.020)
		button.add_theme_color_override("font_color", dark)
		button.add_theme_color_override("font_hover_color", dark)
		button.add_theme_color_override("font_pressed_color", dark)
		# Selected pills are filled with accent: keep the focused label dark
		# so keyboard focus never washes it out (previous font_focus fix).
		button.add_theme_color_override("font_focus_color", dark)
		button.add_theme_color_override("font_hover_pressed_color", dark)
	else:
		var normal := FlybyUI.segment_style(false, accent)
		var hover := FlybyUI.segment_style(false, accent)
		hover.bg_color = Color(0.064, 0.094, 0.136, 0.95)
		hover.border_color = FlybyUI.with_alpha(FlybyUI.brighten(accent, 0.15), 0.72)
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
		button.add_theme_color_override("font_color", Color(0.80, 0.86, 0.92))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_color_override("font_pressed_color", Color.WHITE)
		button.add_theme_color_override("font_focus_color", Color.WHITE)
		button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)


func _refresh_environment_buttons() -> void:
	var tod := _get_time_of_day()
	var wx := _get_weather()
	for i in _time_buttons.size():
		_apply_option_style(_time_buttons[i], String(TIME_OPTIONS[i]["id"]) == tod)
	for i in _weather_buttons.size():
		_apply_option_style(_weather_buttons[i], String(WEATHER_OPTIONS[i]["id"]) == wx)
	for i in _settings_time_buttons.size():
		_apply_option_style(_settings_time_buttons[i], String(TIME_OPTIONS[i]["id"]) == tod)
	for i in _settings_weather_buttons.size():
		var btn := _settings_weather_buttons[i]
		var active := String(WEATHER_OPTIONS[i]["id"]) == wx
		if String(WEATHER_OPTIONS[i]["id"]) == "rain":
			_apply_option_style(btn, active, FlybyUI.CYAN)
		else:
			_apply_option_style(btn, active)
	if _conditions_status:
		_conditions_status.text = "%s · %s" % [_option_label(TIME_OPTIONS, tod), _option_label(WEATHER_OPTIONS, wx)]


# ---------------------------------------------------------------------------
# Settings drawer
# ---------------------------------------------------------------------------
func _build_settings() -> void:
	_settings_dim = ColorRect.new()
	_settings_dim.color = Color(0.005, 0.009, 0.017, 0.82)
	_settings_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_dim)

	_settings_margin = MarginContainer.new()
	_settings_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_dim.add_child(_settings_margin)

	var align_row := HBoxContainer.new()
	align_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	align_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	align_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_margin.add_child(align_row)

	_settings_left_spacer = Control.new()
	_settings_left_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_left_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	align_row.add_child(_settings_left_spacer)

	_settings_panel = PanelContainer.new()
	_settings_panel.custom_minimum_size = Vector2(680, 0)
	_settings_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_panel.add_theme_stylebox_override("panel", FlybyUI.glass_style(Color(0.030, 0.047, 0.074, 0.975), FlybyUI.ACCENT, 3.0, 16, 30, 0.55))
	align_row.add_child(_settings_panel)

	_settings_box = VBoxContainer.new()
	_settings_box.add_theme_constant_override("separation", 9)
	_settings_panel.add_child(_settings_box)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_settings_box.add_child(header)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var kicker_row := HBoxContainer.new()
	kicker_row.add_theme_constant_override("separation", 7)
	title_box.add_child(kicker_row)
	kicker_row.add_child(_glyph("sliders", FlybyUI.ACCENT, 14.0, 5.5, 1.6))
	kicker_row.add_child(FlybyUI.text_label("SİMÜLASYON TERCİHLERİ", 11, FlybyUI.ACCENT, FlybyUI.tracked(1)))
	title_box.add_child(FlybyUI.heading("AYARLAR", 38, Color.WHITE))

	var close := FlybyUI.make_button("KAPAT", false)
	close.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.custom_minimum_size = Vector2(112, 42)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.add_theme_font_override("font", FlybyUI.tracked(1))
	close.add_theme_font_size_override("font_size", 13)
	close.pressed.connect(_close_settings_from_ui)
	header.add_child(close)

	_settings_box.add_child(_divider())

	# --- GÖRÜNÜM ------------------------------------------------------------
	_settings_box.add_child(_section_header("GÖRÜNÜM", "sun"))

	_settings_time_buttons = _choice_row("ZAMAN DİLİMİ", ["GÜNDÜZ", "GÜN BATIMI", "GECE"], _time_index(_get_time_of_day()),
		func(value: int) -> void: _set_time_of_day(String(TIME_OPTIONS[value]["id"])), "time")

	_settings_weather_buttons = _choice_row("HAVA DURUMU", ["KURU", "YAĞMURLU"], 1 if _get_weather() == "rain" else 0,
		func(value: int) -> void: _set_weather(String(WEATHER_OPTIONS[value]["id"])), "weather")

	_quality_choice_buttons = _choice_row("GRAFİK KALİTESİ", ["DÜŞÜK", "ORTA", "YÜKSEK"], clampi(int(Settings.quality), 0, 2),
		func(value: int) -> void:
			Settings.quality = value
			Settings.save_settings()
			Settings.apply_quality(), "quality")

	var quality_hint := _hint("Orta: dengeli. Yüksek: kalabalık tribün ve 4x MSAA. Zaman ve hava anında uygulanır.")
	_settings_box.add_child(quality_hint)
	_settings_hint_labels.append(quality_hint)

	_shake_choice_buttons = _choice_row("KAMERA SARSINTISI", ["AÇIK", "KAPALI"], 0 if Settings.shake else 1,
		func(value: int) -> void:
			Settings.shake = value == 0
			Settings.save_settings(), "shake")

	_settings_box.add_child(_divider())

	# --- KAMERA -------------------------------------------------------------
	_settings_box.add_child(_section_header("KAMERA", "steering"))
	_camera_choice_buttons = _choice_row("KAMERA", ["TAKİP", "KAPUT", "KOKPİT"], clampi(int(Settings.camera_mode), 0, 2),
		func(value: int) -> void:
			Settings.camera_mode = value
			Settings.save_settings(), "camera")

	_settings_box.add_child(_divider())

	# --- SES ----------------------------------------------------------------
	_settings_box.add_child(_section_header("SES", "sliders"))
	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 14)
	_settings_box.add_child(volume_row)
	var volume_caption := FlybyUI.text_label("ANA SES", 12, Color(0.72, 0.80, 0.88), FlybyUI.tracked(1))
	volume_caption.custom_minimum_size = Vector2(170, 20)
	volume_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_row.add_child(volume_caption)
	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 1.0
	_volume_slider.step = 0.05
	_volume_slider.value = Settings.master_volume
	_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume_slider.custom_minimum_size = Vector2(0, 28)
	_volume_slider.value_changed.connect(_on_volume_changed)
	volume_row.add_child(_volume_slider)
	_volume_label = FlybyUI.text_label("%d%%" % int(Settings.master_volume * 100.0), 20, FlybyUI.TEXT, FlybyUI.numerals())
	_volume_label.custom_minimum_size = Vector2(62, 24)
	_volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_volume_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_row.add_child(_volume_label)

	var done_wrap := MarginContainer.new()
	done_wrap.add_theme_constant_override("margin_top", 5)
	_settings_box.add_child(done_wrap)

	var done := FlybyUI.make_button("TAMAM", true)
	done.alignment = HORIZONTAL_ALIGNMENT_CENTER
	done.custom_minimum_size = Vector2(0, 52)
	done.add_theme_font_override("font", FlybyUI.tracked(1))
	done.add_theme_font_size_override("font_size", 17)
	done.pressed.connect(_close_settings_from_ui)
	done_wrap.add_child(done)


func _time_index(value: String) -> int:
	for i in TIME_OPTIONS.size():
		if String(TIME_OPTIONS[i]["id"]) == value:
			return i
	return 0


func _section_header(title_text: String, icon_name: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	if icon_name != "":
		row.add_child(_glyph(icon_name, FlybyUI.ACCENT, 14.0, 5.5, 1.6))
	var bar := ColorRect.new()
	bar.color = FlybyUI.ACCENT
	bar.custom_minimum_size = Vector2(3, 11)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bar)
	var label := FlybyUI.text_label(title_text, 11, FlybyUI.ACCENT, FlybyUI.tracked(1))
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	return row


func _choice_row(caption: String, options: Array, current: int, callback: Callable, track_as: String = "") -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := FlybyUI.text_label(caption, 12, Color(0.72, 0.80, 0.88), FlybyUI.tracked(1))
	label.custom_minimum_size = Vector2(170, 20)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)

	var group := HBoxContainer.new()
	group.add_theme_constant_override("separation", 6)
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(group)

	var buttons: Array[Button] = []
	for i in options.size():
		var button := Button.new()
		button.text = str(options[i])
		button.custom_minimum_size = Vector2(0, 38)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", FlybyUI.tracked(1))
		button.add_theme_font_size_override("font_size", 11)
		button.pressed.connect(func() -> void:
			_highlight_choice(buttons, i)
			callback.call(i))
		group.add_child(button)
		buttons.append(button)
	_highlight_choice(buttons, current)
	match track_as:
		"camera":
			_camera_choice_buttons = buttons
		"quality":
			_quality_choice_buttons = buttons
		"shake":
			_shake_choice_buttons = buttons
		"time":
			_settings_time_buttons = buttons
		"weather":
			_settings_weather_buttons = buttons
	_settings_box.add_child(row)
	return buttons


func _highlight_choice(buttons: Array[Button], active: int) -> void:
	for i in buttons.size():
		_apply_option_style(buttons[i], i == active)


func _hint(text: String) -> Label:
	var label := FlybyUI.text_label(text, 11, Color(0.62, 0.70, 0.79, 0.86))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _on_volume_changed(value: float) -> void:
	Settings.master_volume = value
	if _volume_label:
		_volume_label.text = "%d%%" % int(round(value * 100.0))
	Settings.apply_audio_volume()
	Settings.save_settings()


func _close_settings_from_ui() -> void:
	_set_settings_visible(false)
	if _settings_button:
		_settings_button.grab_focus()


func _set_settings_visible(on: bool) -> void:
	if _settings_tween and _settings_tween.is_valid():
		_settings_tween.kill()
	_settings_dim.visible = on
	if _garage_card:
		_garage_card.visible = not on
	if on:
		_sync_environment_from_settings()
		_highlight_choice(_quality_choice_buttons, clampi(int(Settings.quality), 0, 2))
		_highlight_choice(_shake_choice_buttons, 0 if Settings.shake else 1)
		_highlight_choice(_camera_choice_buttons, clampi(int(Settings.camera_mode), 0, 2))
		_refresh_environment_buttons()
		if _volume_slider:
			_volume_slider.set_value_no_signal(clampf(Settings.master_volume, 0.0, 1.0))
		if _volume_label:
			_volume_label.text = "%d%%" % int(round(Settings.master_volume * 100.0))
		_settings_dim.modulate.a = 0.0
		_settings_panel.modulate.a = 0.0
		_settings_tween = create_tween()
		_settings_tween.set_parallel(true)
		_settings_tween.tween_property(_settings_dim, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
		_settings_tween.tween_property(_settings_panel, "modulate:a", 1.0, 0.20).set_ease(Tween.EASE_OUT)
	else:
		_settings_dim.modulate.a = 1.0
		_settings_panel.modulate.a = 1.0
		if _volume_slider:
			_volume_slider.release_focus()


func is_settings_open() -> bool:
	return _settings_dim != null and _settings_dim.visible


func close_settings() -> void:
	_set_settings_visible(false)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if is_settings_open() and event.is_action_pressed("ui_cancel"):
		_close_settings_from_ui()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Intro animation
# ---------------------------------------------------------------------------
## Staggered fade + slide-in for the hero column and garage card. Every one of
## these nodes is a direct child of a vertical container, so its resting
## position.x is 0; the latest call wins if several are queued in one frame.
func _intro_items() -> Array[Control]:
	var items: Array[Control] = []
	for node in [_brand_row, _title_block, _tagline_row, _practice_button, _race_button, _time_attack_button, _settings_button, _quit_button, _garage_card]:
		if node is Control:
			items.append(node as Control)
	return items


func _play_intro() -> void:
	_intro_serial += 1
	var serial := _intro_serial
	if _intro_tween and _intro_tween.is_valid():
		_intro_tween.kill()
	var items := _intro_items()
	if items.is_empty() or not is_inside_tree():
		return
	await get_tree().process_frame
	if serial != _intro_serial or not is_inside_tree() or not visible:
		return
	for n in items:
		n.modulate.a = 0.0
		n.position.x = -26.0
	_intro_tween = create_tween()
	_intro_tween.set_parallel(true)
	for i in items.size():
		var n: Control = items[i]
		var delay := 0.035 * float(i)
		_intro_tween.tween_property(n, "modulate:a", 1.0, 0.34).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_intro_tween.tween_property(n, "position:x", 0.0, 0.44).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _reset_intro_state() -> void:
	_intro_serial += 1
	if _intro_tween and _intro_tween.is_valid():
		_intro_tween.kill()
	for n in _intro_items():
		n.modulate.a = 1.0
		n.position.x = 0.0


# ---------------------------------------------------------------------------
# Responsive sizing & background drawing
# ---------------------------------------------------------------------------
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_responsive_layout()
		queue_redraw()


func _update_responsive_layout() -> void:
	if not is_inside_tree() or _root_margin == null:
		return
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return

	var mx := int(clampf(w * 0.050, 22.0, 88.0))
	var my := int(clampf(h * 0.040, 16.0, 40.0))
	_root_margin.add_theme_constant_override("margin_left", mx)
	_root_margin.add_theme_constant_override("margin_right", mx)
	_root_margin.add_theme_constant_override("margin_top", my)
	_root_margin.add_theme_constant_override("margin_bottom", int(clampf(h * 0.028, 12.0, 28.0)))

	var compact := w < 1040.0
	_columns.vertical = compact
	_columns.add_theme_constant_override("separation", 16 if compact else 28)
	_left_col.add_theme_constant_override("separation", 10 if compact else 14)
	_right_spacer.visible = not compact

	if compact:
		_right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_modes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_modes_box.custom_minimum_size = Vector2(0, 0)
		_modes_box.add_theme_constant_override("separation", 8)
		for i in _mode_buttons.size():
			var mb := _mode_buttons[i]
			if i < 3:
				mb.custom_minimum_size = Vector2(0, 88.0)
			else:
				mb.custom_minimum_size = Vector2(0, 46.0)
		_garage_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_garage_card.custom_minimum_size = Vector2(0, 0)
	else:
		_right_col.size_flags_horizontal = Control.SIZE_SHRINK_END
		_modes_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_modes_box.custom_minimum_size = Vector2(clampf(w * 0.33, 440.0, 540.0), 0)
		_modes_box.add_theme_constant_override("separation", 10)
		for i in _mode_buttons.size():
			var mb2 := _mode_buttons[i]
			if i < _mode_card_heights.size():
				mb2.custom_minimum_size = Vector2(0, _mode_card_heights[i])
			else:
				mb2.custom_minimum_size = Vector2(0, 50.0)
		_garage_card.size_flags_horizontal = Control.SIZE_SHRINK_END
		_garage_card.custom_minimum_size = Vector2(clampf(w * 0.33, 470.0, 524.0), 0)

	var title_sz := int(clampf(w * 0.090, 62.0, 98.0)) if compact else int(clampf(minf(h * 0.164, w * 0.092), 96.0, 150.0))
	_title_label.add_theme_font_size_override("font_size", title_sz)
	_word_label.add_theme_font_size_override("font_size", int(clampf(float(title_sz) * 0.19, 15.0, 27.0)))
	_tagline_label.add_theme_font_size_override("font_size", 12 if w < 520.0 else 14)

	if _settings_margin:
		var smx := int(clampf(w * 0.05, 14.0, 72.0))
		var smy := int(clampf(h * 0.04, 12.0, 42.0))
		_settings_margin.add_theme_constant_override("margin_left", smx)
		_settings_margin.add_theme_constant_override("margin_right", smx)
		_settings_margin.add_theme_constant_override("margin_top", smy)
		_settings_margin.add_theme_constant_override("margin_bottom", smy)
		var narrow := w < 780.0
		_settings_left_spacer.visible = not narrow
		_settings_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_SHRINK_END
		_settings_panel.custom_minimum_size = Vector2(0 if narrow else minf(680.0, w - float(smx * 2)), 0)
		var tight := h < 760.0
		for hint_lbl in _settings_hint_labels:
			hint_lbl.visible = not tight
		if _settings_box:
			_settings_box.add_theme_constant_override("separation", 6 if tight else 9)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	# Left readability scrim, a single smooth gradient so the live car stays
	# vivid on the right without any visible seam.
	var side := _gradient_tex(Color(0.010, 0.016, 0.028, 0.96), Color(0.010, 0.016, 0.028, 0.0), false)
	draw_texture_rect(side, Rect2(0.0, 0.0, w * 0.72, h), false)
	var top := _gradient_tex(Color(0.008, 0.012, 0.022, 0.58), Color(0.008, 0.012, 0.022, 0.0), true)
	draw_texture_rect(top, Rect2(0.0, 0.0, w, h * 0.15), false)
	var bottom := _gradient_tex(Color(0.008, 0.012, 0.022, 0.0), Color(0.008, 0.012, 0.022, 0.74), true)
	draw_texture_rect(bottom, Rect2(0.0, h * 0.66, w, h * 0.34), false)


static var _grad_cache := {}


static func _gradient_tex(from: Color, to: Color, vertical: bool) -> GradientTexture2D:
	var key := "%s|%s|%s" % [from.to_html(true), to.to_html(true), vertical]
	if _grad_cache.has(key):
		return _grad_cache[key]
	var grad := Gradient.new()
	grad.set_color(0, from)
	grad.set_color(1, to)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 256
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0) if vertical else Vector2(1.0, 0.0)
	_grad_cache[key] = tex
	return tex


func set_best_lap(time: float) -> void:
	best_lap = time
	if _record_label:
		_record_label.text = _fmt(time)
		_record_label.add_theme_color_override("font_color",
			FlybyUI.CYAN if time > 0.0 else FlybyUI.DIM)


func _fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var total_ms := int(round(t * 1000.0))
	var mins := int(total_ms / 60000)
	var rem := total_ms % 60000
	return "%d:%02d.%03d" % [mins, int(rem / 1000), rem % 1000]


func show_menu() -> void:
	visible = true
	_sync_environment_from_settings()
	_refresh_garage_car()
	_refresh_compound_buttons()
	_refresh_environment_buttons()
	_set_settings_visible(false)
	_update_responsive_layout()
	if _practice_button:
		_practice_button.grab_focus()
	_play_intro.call_deferred()


func hide_menu() -> void:
	visible = false
	_reset_intro_state()
	_set_settings_visible(false)
