class_name CarSelectMenu
extends Control
## Flyby Motorsports v2.0 Showroom / car selection screen.
##
## The left-center of the screen stays open for the live 3D rotating car
## (dragging horizontally still orbits the camera through orbit_dragged).
## Every car in the catalog is generated dynamically into the bottom roster;
## selecting a car (roster card, prev/next arrows or keyboard left/right)
## emits car_previewed(car_id) so main.gd can swap the 3D model, and confirming
## an unlocked car emits car_confirmed(car_id).

signal car_confirmed(car_id: String)
signal back_requested
signal orbit_dragged(delta_radians: float)
signal car_previewed(car_id: String)

const CATALOG_PATH := "res://scripts/vehicle/car_catalog.gd"
const STAT_DEFS := [
	{"key": "speed", "label": "AZAMİ HIZ"},
	{"key": "accel", "label": "HIZLANMA"},
	{"key": "braking", "label": "FRENLEME"},
	{"key": "grip", "label": "YOL TUTUŞ"},
]
const BAR_SEGMENTS := 12
const UIFX := preload("res://scripts/ui/ui_fx.gd")
const GHOST_CODES := {
	"flyby_gtp": "GT-P",
	"apex_v10": "GT3",
	"monza_lmh": "LMH",
}

var best_lap := -1.0

var _cars: Array[Dictionary] = []
var _selected_index := 0
var _has_selection := false
var _catalog_sig := ""
var _stat_anim := 0.0
var _stat_tween: Tween

var _drag_touch_idx := -1
var _drag_mouse := false

var _root_margin: MarginContainer
var _main_vbox: VBoxContainer
var _top_bar: BoxContainer
var _back_btn: Button
var _title_lbl: Label
var _circuit_lbl: Label
var _record_lbl: Label
var _mid_row: BoxContainer
var _viewport_col: VBoxContainer
var _prev_btn
var _next_btn
var _drag_hint_panel: PanelContainer
var _counter_lbl: Label
var _spec_card: PanelContainer
var _spec_vbox: VBoxContainer
var _status_chip: PanelContainer
var _status_dot
var _status_lbl: Label
var _car_index_lbl: Label
var _car_class_lbl: Label
var _car_name_lbl: Label
var _car_specs_lbl: Label
var _car_desc_lbl: Label
var _stat_rows: Array[Dictionary] = []
var _compound_status: Label
var _compound_row: BoxContainer
var _compound_buttons: Array[Button] = []
var _confirm_btn
var _confirm_hint: Label
var _roster_row: BoxContainer
var _roster_buttons: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = FlybyUI.make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cars = _load_cars()
	_catalog_sig = _signature(_cars)
	_build_layout()
	_refresh_compound_buttons()
	_update_responsive_layout()
	_update_responsive_layout.call_deferred()
	_select_car(_find_car_index(Settings.selected_car_id), false)


# ---------------------------------------------------------------------------
# Car Catalog
# ---------------------------------------------------------------------------
func _load_cars() -> Array[Dictionary]:
	if ResourceLoader.exists(CATALOG_PATH):
		var script := load(CATALOG_PATH)
		if script and script.has_method("get_cars"):
			var loaded: Variant = script.get_cars()
			if loaded is Array and not loaded.is_empty():
				var out: Array[Dictionary] = []
				for item in loaded:
					if item is Dictionary:
						out.append(item)
				if not out.is_empty():
					return out
	return _fallback_cars()


func _fallback_cars() -> Array[Dictionary]:
	return [
		{
			"id": "flyby_gtp",
			"name": "MIDNIGHT VELOCITY GT-P",
			"class_tag": "LM-GT PROTOTİP · RWD",
			"specs": "570 BG  ·  1000 KG  ·  6 İLERİ OTOMATİK",
			"desc": "Karbon monokok şasi, yüksek yere basma kuvveti ve dengeli Monza aerodinamik paketi.",
			"unlocked": true,
			"accent": Color(1.0, 0.356, 0.078),
			"stats": {"speed": 88, "accel": 86, "braking": 76, "grip": 91},
		},
		{
			"id": "apex_v10",
			"name": "APEX V10 GT3",
			"class_tag": "FIA GT3 · RWD",
			"specs": "540 BG  ·  1245 KG  ·  YAKINDA",
			"desc": "Atmosferik V10 motorlu dayanıklılık yarışçısı. Gelecek güncellemede eklenecek.",
			"unlocked": false,
			"accent": Color(0.235, 0.792, 0.945),
			"stats": {"speed": 83, "accel": 81, "braking": 80, "grip": 87},
		},
		{
			"id": "monza_lmh",
			"name": "FLYBY HYPERCAR LMH",
			"class_tag": "LE MANS HYPERCAR · AWD",
			"specs": "680 BG  ·  1030 KG  ·  YAKINDA",
			"desc": "Hibrit hiper prototip. Gelecek güncellemede eklenecek.",
			"unlocked": false,
			"accent": Color(1.0, 0.79, 0.20),
			"stats": {"speed": 96, "accel": 94, "braking": 84, "grip": 95},
		},
	]


func _signature(cars: Array[Dictionary]) -> String:
	var parts := PackedStringArray()
	for car in cars:
		parts.append("%s|%s|%s|%s|%s" % [
			str(car.get("id", "")), str(car.get("name", "")),
			str(car.get("unlocked", false)), str(car.get("specs", "")),
			str(car.get("accent", FlybyUI.ACCENT)),
		])
	return "\n".join(parts)


func _find_car_index(car_id: String) -> int:
	for i in _cars.size():
		if String(_cars[i].get("id", "")) == car_id:
			return i
	return 0


func _ghost_code_for(data: Dictionary) -> String:
	var id := String(data.get("id", ""))
	if GHOST_CODES.has(id):
		return String(GHOST_CODES[id])
	var explicit := String(data.get("short_code", data.get("code", "")))
	if explicit != "":
		return explicit.to_upper()
	var parts := String(data.get("name", "")).strip_edges().split(" ", false)
	if parts.is_empty():
		return ""
	return String(parts[parts.size() - 1]).to_upper()


# ---------------------------------------------------------------------------
# UI Layout
# ---------------------------------------------------------------------------
func _glyph(icon_name: String, color: Color, box: float, glyph_size: float, weight: float = 2.0) -> Control:
	var g := UIFX.Glyph.new()
	g.kind = "icon"
	g.icon = icon_name
	g.color = color
	g.glyph_size = glyph_size
	g.weight = weight
	g.custom_minimum_size = Vector2(box, box)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return g


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.075)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _build_layout() -> void:
	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root_margin)

	_main_vbox = VBoxContainer.new()
	_main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_main_vbox.add_theme_constant_override("separation", 12)
	_root_margin.add_child(_main_vbox)

	# ----- Top bar ----------------------------------------------------------
	_top_bar = BoxContainer.new()
	_top_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_top_bar.add_theme_constant_override("separation", 18)
	_main_vbox.add_child(_top_bar)

	var left_top := HBoxContainer.new()
	left_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_top.mouse_filter = Control.MOUSE_FILTER_PASS
	left_top.add_theme_constant_override("separation", 18)
	_top_bar.add_child(left_top)

	_back_btn = UIFX.ModeCard.new()
	_back_btn.variant = "ghost"
	_back_btn.glyph = "chevron_left"
	_back_btn.title = "ANA MENÜ"
	_back_btn.title_size = 16
	_back_btn.accent = FlybyUI.CYAN
	_back_btn.show_chevron = false
	_back_btn.custom_minimum_size = Vector2(154, 46)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_back_btn.pressed.connect(func() -> void: back_requested.emit())
	left_top.add_child(_back_btn)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.add_theme_constant_override("separation", 0)
	left_top.add_child(title_col)

	var kicker_row := HBoxContainer.new()
	kicker_row.add_theme_constant_override("separation", 7)
	kicker_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.add_child(kicker_row)
	kicker_row.add_child(_glyph("dot", FlybyUI.ACCENT, 10.0, 6.5, 1.0))
	var over_lbl := FlybyUI.text_label("FLYBY MOTORSPORTS  //  GARAJ & ARAÇ SEÇİMİ", 10, Color(1.0, 0.60, 0.32), FlybyUI.tracked(1))
	over_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	over_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kicker_row.add_child(over_lbl)

	_title_lbl = FlybyUI.heading("SHOWROOM", 36, Color.WHITE)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.42))
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	title_col.add_child(_title_lbl)

	var circuit_badge := PanelContainer.new()
	circuit_badge.mouse_filter = Control.MOUSE_FILTER_PASS
	circuit_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge_style := FlybyUI.pill_style(Color(0.020, 0.032, 0.052, 0.84), Color(1.0, 1.0, 1.0, 0.13), 12, 1)
	badge_style.content_margin_left = 16.0
	badge_style.content_margin_right = 16.0
	badge_style.content_margin_top = 9.0
	badge_style.content_margin_bottom = 9.0
	circuit_badge.add_theme_stylebox_override("panel", badge_style)
	_top_bar.add_child(circuit_badge)

	var badge_row := HBoxContainer.new()
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_theme_constant_override("separation", 11)
	circuit_badge.add_child(badge_row)
	badge_row.add_child(_glyph("flag", FlybyUI.ACCENT, 16.0, 6.0, 1.8))

	_circuit_lbl = FlybyUI.text_label("AUTODROMO NAZIONALE MONZA  ·  5.79 KM", 12, Color(0.88, 0.92, 0.96), FlybyUI.tracked(1))
	_circuit_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_circuit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_child(_circuit_lbl)

	var vsep := ColorRect.new()
	vsep.color = Color(1, 1, 1, 0.14)
	vsep.custom_minimum_size = Vector2(1, 22)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_child(vsep)

	var lap_box := HBoxContainer.new()
	lap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_box.add_theme_constant_override("separation", 8)
	badge_row.add_child(lap_box)

	var lap_cap := FlybyUI.text_label("EN İYİ TUR", 10, Color(0.62, 0.70, 0.79), FlybyUI.tracked(1))
	lap_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lap_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_box.add_child(lap_cap)

	_record_lbl = FlybyUI.text_label("--:--.---", 22, FlybyUI.DIM, FlybyUI.numerals())
	_record_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_record_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_box.add_child(_record_lbl)

	# ----- Middle row: open 3D stage (left) + spec card (right) -------------
	_mid_row = BoxContainer.new()
	_mid_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mid_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mid_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_mid_row.add_theme_constant_override("separation", 22)
	_main_vbox.add_child(_mid_row)

	_viewport_col = VBoxContainer.new()
	_viewport_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_col.mouse_filter = Control.MOUSE_FILTER_PASS
	_viewport_col.add_theme_constant_override("separation", 8)
	_mid_row.add_child(_viewport_col)

	var stage := HBoxContainer.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_PASS
	stage.add_theme_constant_override("separation", 6)
	_viewport_col.add_child(stage)

	_prev_btn = UIFX.ArrowButton.new()
	_prev_btn.glyph = "chevron_left"
	_prev_btn.accent = FlybyUI.ACCENT
	_prev_btn.custom_minimum_size = Vector2(52, 52)
	_prev_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_prev_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_prev_btn.tooltip_text = "Önceki araç (Sol ok)"
	_prev_btn.pressed.connect(func() -> void: _step_car(-1))
	stage.add_child(_prev_btn)

	var open_spacer := Control.new()
	open_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	open_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(open_spacer)

	_next_btn = UIFX.ArrowButton.new()
	_next_btn.glyph = "chevron_right"
	_next_btn.accent = FlybyUI.ACCENT
	_next_btn.custom_minimum_size = Vector2(52, 52)
	_next_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	_next_btn.tooltip_text = "Sonraki araç (Sağ ok)"
	_next_btn.pressed.connect(func() -> void: _step_car(1))
	stage.add_child(_next_btn)

	# Stage footer row: drag hint + position counter
	var nav_row := HBoxContainer.new()
	nav_row.mouse_filter = Control.MOUSE_FILTER_PASS
	nav_row.add_theme_constant_override("separation", 10)
	_viewport_col.add_child(nav_row)

	_drag_hint_panel = PanelContainer.new()
	_drag_hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_drag_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hint_style := FlybyUI.pill_style(Color(0.018, 0.028, 0.046, 0.78), Color(1.0, 1.0, 1.0, 0.14), 14, 1)
	hint_style.content_margin_left = 12.0
	hint_style.content_margin_right = 14.0
	hint_style.content_margin_top = 6.0
	hint_style.content_margin_bottom = 6.0
	_drag_hint_panel.add_theme_stylebox_override("panel", hint_style)
	nav_row.add_child(_drag_hint_panel)

	var hint_row := HBoxContainer.new()
	hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_row.add_theme_constant_override("separation", 7)
	_drag_hint_panel.add_child(hint_row)
	hint_row.add_child(_glyph("restart", FlybyUI.ACCENT, 14.0, 5.0, 1.6))
	var drag_hint_lbl := FlybyUI.text_label("SÜRÜKLE · 360° İNCELE", 10, Color(0.88, 0.92, 0.96), FlybyUI.tracked(1))
	drag_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_hint_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_row.add_child(drag_hint_lbl)

	var nav_spacer := Control.new()
	nav_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_row.add_child(nav_spacer)

	var key_left := _glyph("chevron_left", Color(0.60, 0.68, 0.77), 14.0, 4.4, 2.0)
	nav_row.add_child(key_left)
	var key_right := _glyph("chevron_right", Color(0.60, 0.68, 0.77), 14.0, 4.4, 2.0)
	nav_row.add_child(key_right)
	var key_lbl := FlybyUI.text_label("İLE GEZİN", 10, Color(0.60, 0.68, 0.77), FlybyUI.tracked(1))
	key_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nav_row.add_child(key_lbl)
	var nav_sep := Control.new()
	nav_sep.custom_minimum_size = Vector2(8, 0)
	nav_row.add_child(nav_sep)
	var counter_cap := FlybyUI.text_label("KATALOG", 10, Color(0.60, 0.68, 0.77), FlybyUI.tracked(1))
	counter_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nav_row.add_child(counter_cap)
	_counter_lbl = FlybyUI.text_label("01 / 03", 22, Color.WHITE, FlybyUI.numerals())
	_counter_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nav_row.add_child(_counter_lbl)

	# ----- Right Spec & Setup Card ------------------------------------------
	_spec_card = PanelContainer.new()
	_spec_card.custom_minimum_size = Vector2(472, 0)
	_spec_card.size_flags_horizontal = Control.SIZE_SHRINK_END
	_spec_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spec_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_spec_card.add_theme_stylebox_override("panel", FlybyUI.glass_style(Color(0.024, 0.038, 0.060, 0.93), FlybyUI.ACCENT, 3.0, 16, 26, 0.55))
	_mid_row.add_child(_spec_card)

	var card_root := VBoxContainer.new()
	card_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_root.add_theme_constant_override("separation", 11)
	_spec_card.add_child(card_root)

	var spec_scroll := ScrollContainer.new()
	spec_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	spec_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	spec_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spec_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_root.add_child(spec_scroll)

	_spec_vbox = VBoxContainer.new()
	_spec_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spec_vbox.add_theme_constant_override("separation", 9)
	spec_scroll.add_child(_spec_vbox)

	# Status chip + catalog index
	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 8)
	_spec_vbox.add_child(meta_row)

	_status_chip = PanelContainer.new()
	_status_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_status_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_chip.add_theme_stylebox_override("panel", FlybyUI.pill_style(Color(0.36, 0.95, 0.48, 0.12), Color(0.36, 0.95, 0.48, 0.50), 9))
	meta_row.add_child(_status_chip)

	var status_row := HBoxContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 6)
	_status_chip.add_child(status_row)

	_status_dot = _glyph("dot", FlybyUI.GREEN, 9.0, 6.0, 1.0)
	status_row.add_child(_status_dot)
	_status_lbl = FlybyUI.text_label("HAZIR", 10, FlybyUI.GREEN, FlybyUI.tracked(1))
	_status_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_status_lbl)

	var meta_spacer := Control.new()
	meta_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_row.add_child(meta_spacer)

	_car_index_lbl = FlybyUI.text_label("01 / 03", 16, Color(0.62, 0.70, 0.79), FlybyUI.numerals())
	_car_index_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_car_index_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	meta_row.add_child(_car_index_lbl)

	_car_class_lbl = FlybyUI.text_label("", 11, FlybyUI.ACCENT, FlybyUI.tracked(1))
	_car_class_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spec_vbox.add_child(_car_class_lbl)

	_car_name_lbl = FlybyUI.heading("", 34, Color.WHITE)
	_car_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spec_vbox.add_child(_car_name_lbl)

	_car_specs_lbl = FlybyUI.text_label("", 12, FlybyUI.CYAN, FlybyUI.tracked(1))
	_car_specs_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spec_vbox.add_child(_car_specs_lbl)

	_car_desc_lbl = FlybyUI.text_label("", 13, Color(0.82, 0.88, 0.94, 0.92), FlybyUI.body())
	_car_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_car_desc_lbl.add_theme_constant_override("line_spacing", 3)
	_spec_vbox.add_child(_car_desc_lbl)

	_spec_vbox.add_child(_divider())

	var perf_title := FlybyUI.text_label("PERFORMANS PROFİLİ", 10, Color(0.64, 0.72, 0.81), FlybyUI.tracked(1))
	_spec_vbox.add_child(perf_title)

	_stat_rows.clear()
	for sdef in STAT_DEFS:
		_stat_rows.append(_build_stat_row(String(sdef["key"]), String(sdef["label"])))

	_spec_vbox.add_child(_divider())

	# Starting tyre compound selector (synced with Settings.starting_compound)
	var tire_header := HBoxContainer.new()
	tire_header.add_theme_constant_override("separation", 7)
	_spec_vbox.add_child(tire_header)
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

	_compound_row = BoxContainer.new()
	_compound_row.add_theme_constant_override("separation", 8)
	_spec_vbox.add_child(_compound_row)

	_compound_buttons.clear()
	for i in MainMenu.COMPOUNDS.size():
		var cdata: Dictionary = MainMenu.COMPOUNDS[i]
		var col: Color = cdata["color"]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 50)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_ALL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.pressed.connect(_on_compound_selected.bind(i))
		_compound_row.add_child(btn)

		var inner := HBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.add_theme_constant_override("separation", 6)
		btn.add_child(inner)

		var swatch := ColorRect.new()
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.color = col
		swatch.custom_minimum_size = Vector2(5, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_child(swatch)

		var lbl := FlybyUI.text_label(String(cdata["name"]), 11, Color.WHITE, FlybyUI.semibold())
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_child(lbl)

		_compound_buttons.append(btn)

	# Primary action pinned at the card bottom
	_confirm_btn = UIFX.ModeCard.new()
	_confirm_btn.variant = "primary"
	_confirm_btn.glyph = "flag"
	_confirm_btn.title = "PİSTE ÇIK"
	_confirm_btn.title_size = 25
	_confirm_btn.accent = FlybyUI.ACCENT
	_confirm_btn.custom_minimum_size = Vector2(0, 58)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	card_root.add_child(_confirm_btn)

	_confirm_hint = FlybyUI.text_label("SEÇİLİ ARACI ONAYLA VE PİSTE ÇIK", 10, Color(0.62, 0.70, 0.79), FlybyUI.tracked(1))
	_confirm_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_root.add_child(_confirm_hint)

	# ----- Bottom car roster strip (dynamic, all catalog cars) --------------
	_roster_row = BoxContainer.new()
	_roster_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_roster_row.add_theme_constant_override("separation", 12)
	_main_vbox.add_child(_roster_row)
	_rebuild_roster()


func _build_stat_row(key: String, label_text: String) -> Dictionary:
	var bar := UIFX.StatBar.new()
	bar.label_text = label_text
	bar.score = 0
	bar.accent = FlybyUI.ACCENT
	bar.progress = 0.0
	bar.segments = 14
	_spec_vbox.add_child(bar)
	return {"key": key, "bar": bar}


func _rebuild_roster() -> void:
	if _roster_row == null:
		return
	for child in _roster_row.get_children():
		_roster_row.remove_child(child)
		child.queue_free()
	_roster_buttons.clear()
	var count := _cars.size()
	var name_sz := 22 if count <= 3 else (20 if count == 4 else 18)
	for i in count:
		var car_data: Dictionary = _cars[i]
		var acc: Color = car_data.get("accent", FlybyUI.ACCENT)
		var card := UIFX.CarCard.new()
		card.car_index = i
		card.car_name = String(car_data.get("name", ""))
		card.class_tag = String(car_data.get("class_tag", ""))
		card.specs = FlybyUI.clean_specs(String(car_data.get("specs", "")))
		card.unlocked = bool(car_data.get("unlocked", false))
		card.accent = acc
		card.name_size = name_sz
		card.selected = false
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 96)
		card.pressed.connect(_select_car.bind(i))
		_roster_row.add_child(card)
		_roster_buttons.append(card)


# ---------------------------------------------------------------------------
# Selection & State Sync
# ---------------------------------------------------------------------------
func _step_car(direction: int) -> void:
	if _cars.is_empty():
		return
	_select_car(posmod(_selected_index + direction, _cars.size()))


func _select_car(index: int, emit_preview: bool = true) -> void:
	if _cars.is_empty():
		return
	var new_index := posmod(index, _cars.size())
	var changed := (new_index != _selected_index) or not _has_selection
	_selected_index = new_index
	_has_selection = true
	var data: Dictionary = _cars[_selected_index]
	var accent: Color = data.get("accent", FlybyUI.ACCENT)
	var unlocked := bool(data.get("unlocked", false))
	var car_id := String(data.get("id", "flyby_gtp"))

	if _spec_card:
		_spec_card.add_theme_stylebox_override("panel", FlybyUI.glass_style(Color(0.024, 0.038, 0.060, 0.93), accent, 3.0, 16, 26, 0.55))
	if _car_class_lbl:
		_car_class_lbl.text = String(data.get("class_tag", ""))
		_car_class_lbl.add_theme_color_override("font_color", FlybyUI.brighten(accent, 0.16))
	if _car_name_lbl:
		_car_name_lbl.text = String(data.get("name", ""))
	if _car_specs_lbl:
		_car_specs_lbl.text = FlybyUI.clean_specs(String(data.get("specs", "")))
		_car_specs_lbl.add_theme_color_override("font_color", FlybyUI.mix_color(accent, Color(0.92, 0.96, 1.0), 0.22))

	# Availability chip
	var status_col: Color = FlybyUI.GREEN if unlocked else FlybyUI.YELLOW
	if _status_chip:
		_status_chip.add_theme_stylebox_override("panel", FlybyUI.pill_style(Color(status_col.r, status_col.g, status_col.b, 0.12), Color(status_col.r, status_col.g, status_col.b, 0.50), 9))
	if _status_dot:
		_status_dot.color = status_col
		_status_dot.queue_redraw()
	if _status_lbl:
		_status_lbl.text = "HAZIR" if unlocked else "YAKINDA"
		_status_lbl.add_theme_color_override("font_color", FlybyUI.brighten(status_col, 0.12))

	var counter_text := "%02d / %02d" % [_selected_index + 1, _cars.size()]
	if _car_index_lbl:
		_car_index_lbl.text = counter_text
	if _counter_lbl:
		_counter_lbl.text = counter_text

	# Description
	if _car_desc_lbl:
		var desc_text := String(data.get("desc", ""))
		if not unlocked and desc_text != "" and desc_text.find("Gelecek") < 0:
			desc_text += "\nBu araç henüz kullanıma açılmadı."
		_car_desc_lbl.text = desc_text

	# Performance bars: restart the fill animation for the newly selected car
	var stats: Dictionary = data.get("stats", {})
	for item in _stat_rows:
		var stat_key := String(item["key"])
		var score := clampi(int(stats.get(stat_key, 0)), 0, 100)
		var bar = item["bar"]
		bar.score = score
		bar.accent = accent
	if _stat_tween and _stat_tween.is_valid():
		_stat_tween.kill()
	_apply_stat_anim(0.0)
	_stat_tween = create_tween()
	_stat_tween.tween_method(_apply_stat_anim, 0.0, 1.0, 0.78).set_delay(0.05).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

	# Primary action state
	if _confirm_btn:
		_confirm_btn.disabled = not unlocked
		_confirm_btn.title = "PİSTE ÇIK" if unlocked else "YAKINDA EKLENECEK"
		_confirm_btn.glyph = "flag" if unlocked else "lock"
		_confirm_btn.title_size = 25 if unlocked else 23
		_confirm_btn.queue_redraw()
	if _confirm_hint:
		_confirm_hint.text = "SEÇİLİ ARACI ONAYLA VE PİSTE ÇIK" if unlocked else "BU ARAÇ HENÜZ KULLANIMA AÇILMADI"
		_confirm_hint.add_theme_color_override("font_color", Color(0.62, 0.70, 0.79) if unlocked else Color(0.76, 0.66, 0.36))

	_refresh_roster_styles()
	# A disabled CTA cannot keep keyboard focus: hand it to the selected card.
	if not unlocked and _confirm_btn and _confirm_btn.has_focus() and _selected_index < _roster_buttons.size():
		_roster_buttons[_selected_index].grab_focus()
	queue_redraw()

	if emit_preview and changed:
		car_previewed.emit(car_id)


func _apply_stat_anim(value: float) -> void:
	_stat_anim = value
	var count := _stat_rows.size()
	for i in count:
		var row: Dictionary = _stat_rows[i]
		var bar = row["bar"]
		var local := clampf(value * (1.0 + float(count - 1) * 0.08) - float(i) * 0.08, 0.0, 1.0)
		bar.progress = local
		bar.queue_redraw()


func _refresh_roster_styles() -> void:
	for i in _roster_buttons.size():
		var btn = _roster_buttons[i]
		btn.selected = i == _selected_index
		btn.queue_redraw()


func _compound_style(col: Color, active: bool, hover: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	if active:
		style.bg_color = Color(col.r, col.g, col.b, 0.20 if hover else 0.15)
		style.border_color = col
		style.set_border_width_all(2)
		style.shadow_color = Color(col.r, col.g, col.b, 0.22)
		style.shadow_size = 7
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


func _on_compound_selected(idx: int) -> void:
	Settings.starting_compound = clampi(idx, 0, 2)
	Settings.save_settings()
	_refresh_compound_buttons()


func _refresh_compound_buttons() -> void:
	var active := clampi(Settings.starting_compound, 0, MainMenu.COMPOUNDS.size() - 1)
	var active_data: Dictionary = MainMenu.COMPOUNDS[active]
	if _compound_status:
		_compound_status.text = "SEÇİLİ: %s" % String(active_data["name"])
		_compound_status.add_theme_color_override("font_color", active_data["color"])

	for i in _compound_buttons.size():
		var btn := _compound_buttons[i]
		var col: Color = MainMenu.COMPOUNDS[i]["color"]
		var is_active := i == active
		btn.add_theme_stylebox_override("normal", _compound_style(col, is_active, false))
		btn.add_theme_stylebox_override("hover", _compound_style(col, is_active, true))
		btn.add_theme_stylebox_override("pressed", _compound_style(col, true, true))
		btn.add_theme_stylebox_override("focus", FlybyUI.pill_style(Color(0, 0, 0, 0), FlybyUI.with_alpha(col, 0.95), 11, 2))


func _on_confirm_pressed() -> void:
	if _cars.is_empty():
		return
	var data := _cars[_selected_index]
	if not bool(data.get("unlocked", false)):
		return
	var car_id := String(data.get("id", "flyby_gtp"))
	Settings.selected_car_id = car_id
	Settings.save_settings()
	car_confirmed.emit(car_id)


# ---------------------------------------------------------------------------
# Input & Orbit Drag
# ---------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if not visible or _cars.is_empty():
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if event.is_action_pressed("ui_left"):
		_step_car(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right"):
		_step_car(1)
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			# Track one orbit finger at a time; a resting second finger must
			# not steal the drag or cut the orbit when it lifts.
			if _drag_touch_idx == -1:
				_drag_touch_idx = touch.index
		elif touch.index == _drag_touch_idx:
			_drag_touch_idx = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _drag_touch_idx:
			orbit_dragged.emit(-drag.relative.x * 0.008)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_drag_mouse = mb.pressed
	elif event is InputEventMouseMotion and _drag_mouse:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			orbit_dragged.emit(-mm.relative.x * 0.008)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		back_requested.emit()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Responsive Sizing & Background Drawing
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

	var compact := w < 1000.0
	var short_h := h < 700.0
	var mx := int(clampf(w * 0.036, 14.0, 58.0))
	var my := int(clampf(h * 0.032, 12.0, 30.0))
	_root_margin.add_theme_constant_override("margin_left", mx)
	_root_margin.add_theme_constant_override("margin_right", mx)
	_root_margin.add_theme_constant_override("margin_top", my)
	_root_margin.add_theme_constant_override("margin_bottom", int(clampf(h * 0.028, 12.0, 26.0)))

	if _top_bar:
		_top_bar.vertical = w < 1100.0
		_top_bar.add_theme_constant_override("separation", 10 if w < 1100.0 else 18)
	if _title_lbl:
		_title_lbl.add_theme_font_size_override("font_size", 27 if compact else 36)

	if _mid_row:
		_mid_row.vertical = compact
		_mid_row.add_theme_constant_override("separation", 12 if compact else 22)
	if _viewport_col:
		_viewport_col.custom_minimum_size = Vector2(0, clampf(h * 0.26, 120.0, 200.0)) if compact else Vector2.ZERO
	if _spec_card:
		if compact:
			_spec_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spec_card.custom_minimum_size = Vector2(0, 0)
		else:
			_spec_card.size_flags_horizontal = Control.SIZE_SHRINK_END
			_spec_card.custom_minimum_size = Vector2(clampf(w * 0.315, 440.0, 492.0), 0)

	if _compound_row:
		_compound_row.vertical = w < 420.0
	if _roster_row:
		_roster_row.vertical = w < 760.0
		for btn in _roster_buttons:
			btn.custom_minimum_size = Vector2(0, 84 if (short_h or w < 760.0) else 96)
	if _confirm_btn:
		_confirm_btn.custom_minimum_size = Vector2(0, 52 if short_h else 58)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var top_grad := MainMenu._gradient_tex(Color(0.008, 0.013, 0.024, 0.80), Color(0.008, 0.013, 0.024, 0.0), true)
	draw_texture_rect(top_grad, Rect2(0.0, 0.0, w, h * 0.18), false)
	var bottom_grad := MainMenu._gradient_tex(Color(0.008, 0.012, 0.022, 0.0), Color(0.008, 0.012, 0.022, 0.86), true)
	draw_texture_rect(bottom_grad, Rect2(0.0, h * 0.66, w, h * 0.34), false)
	var left_grad := MainMenu._gradient_tex(Color(0.008, 0.013, 0.024, 0.42), Color(0.008, 0.013, 0.024, 0.0), false)
	draw_texture_rect(left_grad, Rect2(0.0, 0.0, w * 0.26, h), false)
	var right_grad := MainMenu._gradient_tex(Color(0.008, 0.012, 0.022, 0.0), Color(0.008, 0.012, 0.022, 0.46), false)
	draw_texture_rect(right_grad, Rect2(w * 0.62, 0.0, w * 0.38, h), false)

	# Big ghost model-code typography behind the 3D car (poster watermark).
	if not _cars.is_empty():
		var data: Dictionary = _cars[clampi(_selected_index, 0, _cars.size() - 1)]
		var code := _ghost_code_for(data)
		var accent: Color = data.get("accent", FlybyUI.ACCENT)
		if code != "":
			var gs := int(clampf(w * 0.118, 120.0, 196.0))
			var font := FlybyUI.display()
			var gx := clampf(w * 0.075, 42.0, 122.0)
			var gy := clampf(h * 0.36, 220.0, 330.0)
			draw_string_outline(font, Vector2(gx, gy), code, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, 2, Color(accent.r, accent.g, accent.b, 0.24))
			draw_string(font, Vector2(gx, gy), code, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, Color(accent.r, accent.g, accent.b, 0.060))
			var tw := font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, gs).x
			var ul_y := gy + 16.0
			draw_line(Vector2(gx + 3.0, ul_y), Vector2(gx + minf(tw * 0.55, 132.0), ul_y), Color(accent, 0.70), 3.0, true)
			draw_line(Vector2(gx + minf(tw * 0.55, 132.0) + 10.0, ul_y), Vector2(gx + minf(tw * 0.55, 132.0) + 38.0, ul_y), Color(1.0, 1.0, 1.0, 0.24), 2.0, true)
			# small target ticks underneath the watermark
			var ticks_y := ul_y + 12.0
			for i in 10:
				var tx := gx + 3.0 + float(i) * 13.0
				var th := 6.0 if i % 5 == 0 else 3.0
				draw_line(Vector2(tx, ticks_y), Vector2(tx, ticks_y + th), Color(1.0, 1.0, 1.0, 0.16), 1.2)
	# decorative diagonal brand slashes, lower left, tinted by the selected car
	var slash_col: Color = _selected_car_accent()
	for i in 3:
		draw_line(Vector2(w * 0.036 + float(i) * 16.0, h * 0.80), Vector2(w * 0.036 + float(i) * 16.0 + h * 0.085, h * 0.70), Color(slash_col, 0.20 - float(i) * 0.055), 2.0, true)


func _selected_car_accent() -> Color:
	if _cars.is_empty():
		return FlybyUI.ACCENT
	var data: Dictionary = _cars[clampi(_selected_index, 0, _cars.size() - 1)]
	return data.get("accent", FlybyUI.ACCENT)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
func show_selector() -> void:
	visible = true
	_drag_touch_idx = -1
	_drag_mouse = false
	# Pick up catalog changes (new cars unlocked / added) without a restart.
	var fresh := _load_cars()
	var fresh_sig := _signature(fresh)
	if fresh_sig != _catalog_sig:
		_cars = fresh
		_catalog_sig = fresh_sig
		_rebuild_roster()
	_update_responsive_layout()
	_select_car(_find_car_index(Settings.selected_car_id), true)
	_refresh_compound_buttons()
	if _confirm_btn and not _confirm_btn.disabled:
		_confirm_btn.grab_focus()
	elif _back_btn:
		_back_btn.grab_focus()


func hide_selector() -> void:
	visible = false
	_drag_touch_idx = -1
	_drag_mouse = false
	if _stat_tween and _stat_tween.is_valid():
		_stat_tween.kill()


func set_best_lap(time: float) -> void:
	best_lap = time
	if _record_lbl:
		_record_lbl.text = _fmt(time)
		_record_lbl.add_theme_color_override("font_color",
			FlybyUI.CYAN if time > 0.0 else FlybyUI.DIM)


func _fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var total_ms := int(round(t * 1000.0))
	var mins := int(total_ms / 60000)
	var rem := total_ms % 60000
	return "%d:%02d.%03d" % [mins, int(rem / 1000), rem % 1000]
