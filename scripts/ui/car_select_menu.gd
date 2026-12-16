class_name CarSelectMenu
extends Control
## Responsive GT3 Showroom Car Selection screen.
## Leaves the left-center 3D viewport open for the live rotating car and
## lets the user orbit the showroom camera by dragging horizontally.

signal car_confirmed(car_id: String)
signal back_requested
signal orbit_dragged(delta_radians: float)

const CATALOG_PATH := "res://scripts/vehicle/car_catalog.gd"
const STAT_DEFS := [
	{"key": "speed", "label": "AZAMİ HIZ"},
	{"key": "accel", "label": "HIZLANMA"},
	{"key": "braking", "label": "FRENLEME"},
	{"key": "grip", "label": "YOL TUTUŞ"},
]
const BAR_SEGMENTS := 12

var best_lap := -1.0

var _cars: Array[Dictionary] = []
var _selected_index := 0

var _drag_touch_idx := -1
var _drag_mouse := false

var _root_margin: MarginContainer
var _top_bar: BoxContainer
var _back_btn: Button
var _title_lbl: Label
var _circuit_lbl: Label
var _record_lbl: Label
var _mid_row: BoxContainer
var _viewport_col: VBoxContainer
var _drag_hint_panel: PanelContainer
var _spec_card: PanelContainer
var _spec_vbox: VBoxContainer
var _car_class_lbl: Label
var _car_name_lbl: Label
var _car_specs_lbl: Label
var _car_desc_lbl: Label
var _stat_rows: Array[Dictionary] = []
var _compound_status: Label
var _compound_row: BoxContainer
var _compound_buttons: Array[Button] = []
var _confirm_btn: Button
var _roster_row: BoxContainer
var _roster_buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = FlybyUI.make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cars = _load_cars()
	_build_layout()
	_select_car(_find_car_index(Settings.selected_car_id))
	_refresh_compound_buttons()
	_update_responsive_layout()
	_update_responsive_layout.call_deferred()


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


func _find_car_index(car_id: String) -> int:
	for i in _cars.size():
		if String(_cars[i].get("id", "")) == car_id:
			return i
	return 0


# ---------------------------------------------------------------------------
# UI Layout
# ---------------------------------------------------------------------------
func _build_layout() -> void:
	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_root_margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	main_vbox.add_theme_constant_override("separation", 12)
	_root_margin.add_child(main_vbox)

	# Top Bar
	_top_bar = BoxContainer.new()
	_top_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_top_bar.add_theme_constant_override("separation", 16)
	main_vbox.add_child(_top_bar)

	var left_top := HBoxContainer.new()
	left_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_top.mouse_filter = Control.MOUSE_FILTER_PASS
	left_top.add_theme_constant_override("separation", 16)
	_top_bar.add_child(left_top)

	_back_btn = FlybyUI.make_button("◂ ANA MENÜ", false)
	_back_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_back_btn.custom_minimum_size = Vector2(156, 44)
	_back_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_btn.add_theme_font_size_override("font_size", 16)
	_back_btn.pressed.connect(func() -> void: back_requested.emit())
	left_top.add_child(_back_btn)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.add_theme_constant_override("separation", 0)
	left_top.add_child(title_col)

	var over_lbl := FlybyUI.text_label("FLYBY MOTORSPORTS  //  GARAJ", 11, FlybyUI.ACCENT, FlybyUI.semibold())
	over_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.add_child(over_lbl)

	_title_lbl = FlybyUI.heading("ARAÇ SEÇİMİ  //  SHOWROOM", 28, Color.WHITE)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_col.add_child(_title_lbl)

	var circuit_badge := PanelContainer.new()
	circuit_badge.mouse_filter = Control.MOUSE_FILTER_PASS
	var badge_style := FlybyUI.button_style(Color(0.018, 0.028, 0.044, 0.86), Color(0.20, 0.30, 0.42, 0.72), 1)
	badge_style.content_margin_left = 14.0
	badge_style.content_margin_right = 14.0
	badge_style.content_margin_top = 6.0
	badge_style.content_margin_bottom = 6.0
	circuit_badge.add_theme_stylebox_override("panel", badge_style)
	_top_bar.add_child(circuit_badge)

	var badge_row := HBoxContainer.new()
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_theme_constant_override("separation", 14)
	circuit_badge.add_child(badge_row)

	_circuit_lbl = FlybyUI.text_label("AUTODROMO NAZIONALE MONZA  ·  5.79 KM", 13, FlybyUI.TEXT, FlybyUI.semibold())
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

	var lap_cap := FlybyUI.text_label("EN İYİ TUR", 11, FlybyUI.DIM, FlybyUI.semibold())
	lap_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lap_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_box.add_child(lap_cap)

	_record_lbl = FlybyUI.text_label("--:--.---", 20, FlybyUI.DIM, FlybyUI.numerals())
	_record_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_record_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_box.add_child(_record_lbl)

	# Middle Row: Open 3D Car Area (left-center) + Spec & Setup Card (right)
	_mid_row = BoxContainer.new()
	_mid_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mid_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mid_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_mid_row.add_theme_constant_override("separation", 20)
	main_vbox.add_child(_mid_row)

	_viewport_col = VBoxContainer.new()
	_viewport_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_col.mouse_filter = Control.MOUSE_FILTER_PASS
	_mid_row.add_child(_viewport_col)

	var open_spacer := Control.new()
	open_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	open_spacer.mouse_filter = Control.MOUSE_FILTER_PASS
	_viewport_col.add_child(open_spacer)

	_drag_hint_panel = PanelContainer.new()
	_drag_hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_drag_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hint_style := FlybyUI.button_style(Color(0.014, 0.022, 0.036, 0.72), Color(0.24, 0.38, 0.50, 0.55), 1)
	hint_style.set_corner_radius_all(18)
	hint_style.content_margin_left = 14.0
	hint_style.content_margin_right = 14.0
	hint_style.content_margin_top = 6.0
	hint_style.content_margin_bottom = 6.0
	_drag_hint_panel.add_theme_stylebox_override("panel", hint_style)
	_viewport_col.add_child(_drag_hint_panel)

	var drag_hint_lbl := FlybyUI.text_label("⟳ ARACI DÖNDÜRMEK İÇİN SÜRÜKLEYİN", 12, Color(FlybyUI.TEXT, 0.88), FlybyUI.semibold())
	drag_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drag_hint_panel.add_child(drag_hint_lbl)

	# Right Spec & Setup Card
	_spec_card = PanelContainer.new()
	_spec_card.custom_minimum_size = Vector2(460, 0)
	_spec_card.size_flags_horizontal = Control.SIZE_SHRINK_END
	_spec_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spec_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_spec_card.add_theme_stylebox_override("panel", FlybyUI.card_style(Color(0.024, 0.038, 0.058, 0.90), FlybyUI.ACCENT))
	_mid_row.add_child(_spec_card)

	var card_root := VBoxContainer.new()
	card_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_root.add_theme_constant_override("separation", 12)
	_spec_card.add_child(card_root)

	var spec_scroll := ScrollContainer.new()
	spec_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	spec_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	spec_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spec_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_root.add_child(spec_scroll)

	_spec_vbox = VBoxContainer.new()
	_spec_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spec_vbox.add_theme_constant_override("separation", 10)
	spec_scroll.add_child(_spec_vbox)

	_car_class_lbl = FlybyUI.text_label("", 12, FlybyUI.ACCENT, FlybyUI.semibold())
	_spec_vbox.add_child(_car_class_lbl)

	_car_name_lbl = FlybyUI.heading("", 28, Color.WHITE)
	_car_name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spec_vbox.add_child(_car_name_lbl)

	_car_specs_lbl = FlybyUI.text_label("", 13, FlybyUI.CYAN, FlybyUI.semibold())
	_car_specs_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spec_vbox.add_child(_car_specs_lbl)

	_car_desc_lbl = FlybyUI.text_label("", 13, Color(FlybyUI.TEXT, 0.84), FlybyUI.body())
	_car_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spec_vbox.add_child(_car_desc_lbl)

	_spec_vbox.add_child(_divider())

	var perf_title := FlybyUI.text_label("PERFORMANS PROFİLİ", 11, FlybyUI.DIM, FlybyUI.semibold())
	_spec_vbox.add_child(perf_title)

	_stat_rows.clear()
	for sdef in STAT_DEFS:
		_stat_rows.append(_build_stat_row(String(sdef["key"]), String(sdef["label"])))

	_spec_vbox.add_child(_divider())

	# Starting Tire Compound selector synced with Settings.starting_compound
	var tire_header := HBoxContainer.new()
	tire_header.add_theme_constant_override("separation", 8)
	_spec_vbox.add_child(tire_header)

	tire_header.add_child(FlybyUI.text_label("BAŞLANGIÇ LASTİĞİ", 13, FlybyUI.TEXT, FlybyUI.semibold()))

	var tire_spacer := Control.new()
	tire_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tire_header.add_child(tire_spacer)

	_compound_status = FlybyUI.text_label("", 12, FlybyUI.YELLOW, FlybyUI.semibold())
	tire_header.add_child(_compound_status)

	_compound_row = BoxContainer.new()
	_compound_row.add_theme_constant_override("separation", 8)
	_spec_vbox.add_child(_compound_row)

	_compound_buttons.clear()
	for i in MainMenu.COMPOUNDS.size():
		var cdata: Dictionary = MainMenu.COMPOUNDS[i]
		var col: Color = cdata["color"]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 56)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		swatch.custom_minimum_size = Vector2(7, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_child(swatch)

		var lbl := FlybyUI.text_label(String(cdata["name"]), 12, Color.WHITE, FlybyUI.semibold())
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		inner.add_child(lbl)

		_compound_buttons.append(btn)

	# Primary Action Button pinned at card bottom
	_confirm_btn = FlybyUI.make_button("PİSTE ÇIK  ▸", true)
	_confirm_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_btn.custom_minimum_size = Vector2(0, 54)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	card_root.add_child(_confirm_btn)

	# Bottom Car Roster Strip
	_roster_row = BoxContainer.new()
	_roster_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_roster_row.add_theme_constant_override("separation", 12)
	main_vbox.add_child(_roster_row)

	_roster_buttons.clear()
	for i in _cars.size():
		var car_data := _cars[i]
		var card_btn := Button.new()
		card_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_btn.custom_minimum_size = Vector2(0, 78)
		card_btn.pressed.connect(_select_car.bind(i))
		_roster_row.add_child(card_btn)

		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 14)
		margin.add_theme_constant_override("margin_right", 14)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_bottom", 10)
		card_btn.add_child(margin)

		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", 3)
		margin.add_child(col)

		var top_line := HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_theme_constant_override("separation", 8)
		col.add_child(top_line)

		var tag_lbl := FlybyUI.text_label(String(car_data.get("class_tag", "")), 11, FlybyUI.DIM, FlybyUI.semibold())
		tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tag_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_child(tag_lbl)

		var unlocked := bool(car_data.get("unlocked", false))
		var status_text := "HAZIR" if unlocked else "YAKINDA"
		var status_col := FlybyUI.GREEN if unlocked else FlybyUI.YELLOW
		var status_lbl := FlybyUI.text_label(status_text, 11, status_col, FlybyUI.semibold())
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_child(status_lbl)

		var name_lbl := FlybyUI.heading(String(car_data.get("name", "")), 19, Color.WHITE if unlocked else Color(0.80, 0.85, 0.90))
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(name_lbl)

		var mini_specs := FlybyUI.text_label(String(car_data.get("specs", "")), 11, Color(FlybyUI.DIM, 0.90), FlybyUI.body())
		mini_specs.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		mini_specs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(mini_specs)

		_roster_buttons.append(card_btn)


func _build_stat_row(key: String, label_text: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_spec_vbox.add_child(row)

	var lbl := FlybyUI.text_label(label_text, 12, FlybyUI.DIM, FlybyUI.semibold())
	lbl.custom_minimum_size = Vector2(96, 18)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	var seg_box := HBoxContainer.new()
	seg_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seg_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seg_box.add_theme_constant_override("separation", 3)
	row.add_child(seg_box)

	var segs: Array[ColorRect] = []
	for i in BAR_SEGMENTS:
		var seg := ColorRect.new()
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.custom_minimum_size = Vector2(0, 10)
		seg.color = Color(0.11, 0.16, 0.23, 0.72)
		seg_box.add_child(seg)
		segs.append(seg)

	var val_lbl := FlybyUI.text_label("0", 16, Color.WHITE, FlybyUI.numerals())
	val_lbl.custom_minimum_size = Vector2(32, 18)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(val_lbl)

	return {"key": key, "segs": segs, "val_lbl": val_lbl}


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.08)
	line.custom_minimum_size = Vector2(0, 1)
	return line


# ---------------------------------------------------------------------------
# Selection & State Sync
# ---------------------------------------------------------------------------
func _select_car(index: int) -> void:
	if _cars.is_empty():
		return
	_selected_index = clampi(index, 0, _cars.size() - 1)
	var data := _cars[_selected_index]
	var accent: Color = data.get("accent", FlybyUI.ACCENT)
	var unlocked := bool(data.get("unlocked", false))

	if _spec_card:
		_spec_card.add_theme_stylebox_override("panel", FlybyUI.card_style(Color(0.024, 0.038, 0.058, 0.90), accent))
	if _car_class_lbl:
		_car_class_lbl.text = String(data.get("class_tag", ""))
		_car_class_lbl.add_theme_color_override("font_color", accent)
	if _car_name_lbl:
		_car_name_lbl.text = String(data.get("name", ""))
	if _car_specs_lbl:
		_car_specs_lbl.text = String(data.get("specs", ""))
	if _car_desc_lbl:
		_car_desc_lbl.text = String(data.get("desc", ""))

	var stats: Dictionary = data.get("stats", {})
	for item in _stat_rows:
		var stat_key := String(item["key"])
		var score := clampi(int(stats.get(stat_key, 0)), 0, 100)
		var lit_count := int(round(float(score) / 100.0 * float(BAR_SEGMENTS)))
		var segs: Array = item["segs"]
		for si in segs.size():
			var seg: ColorRect = segs[si]
			if si < lit_count:
				var alpha := lerpf(0.72, 1.0, float(si) / float(max(1, BAR_SEGMENTS - 1)))
				seg.color = Color(accent.r, accent.g, accent.b, alpha)
			else:
				seg.color = Color(0.11, 0.16, 0.23, 0.60)
		var val_lbl: Label = item["val_lbl"]
		val_lbl.text = str(score)

	if _confirm_btn:
		_confirm_btn.disabled = not unlocked
		if unlocked:
			_confirm_btn.text = "PİSTE ÇIK  ▸"
			_confirm_btn.add_theme_stylebox_override("normal", FlybyUI.primary_button_style())
			var hover := FlybyUI.button_style(Color(1.0, 0.44, 0.13), Color(1.0, 0.68, 0.42), 1)
			hover.content_margin_top = 16.0
			hover.content_margin_bottom = 16.0
			_confirm_btn.add_theme_stylebox_override("hover", hover)
			_confirm_btn.add_theme_color_override("font_color", Color(0.055, 0.03, 0.015))
		else:
			_confirm_btn.text = "YAKINDA EKLENECEK"
			_confirm_btn.remove_theme_stylebox_override("normal")
			_confirm_btn.remove_theme_stylebox_override("hover")
			_confirm_btn.remove_theme_color_override("font_color")

	_refresh_roster_styles()


func _refresh_roster_styles() -> void:
	for i in _roster_buttons.size():
		var btn := _roster_buttons[i]
		var data := _cars[i]
		var accent: Color = data.get("accent", FlybyUI.ACCENT)
		var active := i == _selected_index
		if active:
			var norm := FlybyUI.button_style(Color(accent.r, accent.g, accent.b, 0.16), accent, 2)
			norm.set_corner_radius_all(8)
			var hov := FlybyUI.button_style(Color(accent.r, accent.g, accent.b, 0.22), accent, 2)
			hov.set_corner_radius_all(8)
			btn.add_theme_stylebox_override("normal", norm)
			btn.add_theme_stylebox_override("hover", hov)
			btn.add_theme_stylebox_override("pressed", hov)
		else:
			var norm := FlybyUI.button_style(Color(0.022, 0.034, 0.052, 0.86), Color(0.18, 0.26, 0.35, 0.72), 1)
			norm.set_corner_radius_all(8)
			var hov := FlybyUI.button_style(Color(0.045, 0.068, 0.10, 0.92), Color(accent.r, accent.g, accent.b, 0.65), 1)
			hov.set_corner_radius_all(8)
			btn.add_theme_stylebox_override("normal", norm)
			btn.add_theme_stylebox_override("hover", hov)
			btn.add_theme_stylebox_override("pressed", hov)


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
		if is_active:
			var norm := FlybyUI.button_style(Color(col.r, col.g, col.b, 0.18), col, 2)
			norm.set_corner_radius_all(6)
			var hov := FlybyUI.button_style(Color(col.r, col.g, col.b, 0.26), col, 2)
			hov.set_corner_radius_all(6)
			btn.add_theme_stylebox_override("normal", norm)
			btn.add_theme_stylebox_override("hover", hov)
			btn.add_theme_stylebox_override("pressed", hov)
		else:
			var norm := FlybyUI.button_style(Color(0.025, 0.038, 0.056, 0.86), Color(0.18, 0.26, 0.35, 0.75), 1)
			norm.set_corner_radius_all(6)
			var hov := FlybyUI.button_style(Color(0.05, 0.075, 0.11, 0.94), Color(col.r, col.g, col.b, 0.65), 1)
			hov.set_corner_radius_all(6)
			btn.add_theme_stylebox_override("normal", norm)
			btn.add_theme_stylebox_override("hover", hov)
			btn.add_theme_stylebox_override("pressed", hov)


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

	var compact := w < 980.0
	var short_h := h < 660.0
	var mx := int(clampf(w * 0.036, 14.0, 52.0))
	var my := int(clampf(h * 0.032, 12.0, 34.0))
	_root_margin.add_theme_constant_override("margin_left", mx)
	_root_margin.add_theme_constant_override("margin_right", mx)
	_root_margin.add_theme_constant_override("margin_top", my)
	_root_margin.add_theme_constant_override("margin_bottom", int(clampf(h * 0.028, 12.0, 28.0)))

	if _top_bar:
		_top_bar.vertical = w < 1060.0
		_top_bar.add_theme_constant_override("separation", 8 if w < 1060.0 else 16)
	if _title_lbl:
		_title_lbl.add_theme_font_size_override("font_size", 20 if compact else 28)

	if _mid_row:
		_mid_row.vertical = compact
		_mid_row.add_theme_constant_override("separation", 12 if compact else 20)
	if _viewport_col:
		_viewport_col.custom_minimum_size = Vector2(0, clampf(h * 0.28, 120.0, 220.0)) if compact else Vector2.ZERO
	if _spec_card:
		if compact:
			_spec_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spec_card.custom_minimum_size = Vector2(0, 0)
		else:
			_spec_card.size_flags_horizontal = Control.SIZE_SHRINK_END
			_spec_card.custom_minimum_size = Vector2(clampf(w * 0.34, 410.0, 490.0), 0)

	if _compound_row:
		_compound_row.vertical = w < 440.0
	if _roster_row:
		_roster_row.vertical = w < 740.0
		for btn in _roster_buttons:
			btn.custom_minimum_size = Vector2(0, 68 if (short_h or w < 740.0) else 78)
	if _confirm_btn:
		_confirm_btn.custom_minimum_size = Vector2(0, 46 if short_h else 54)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var top_grad := MainMenu._gradient_tex(Color(0.008, 0.013, 0.024, 0.72), Color(0.008, 0.013, 0.024, 0.0), true)
	draw_texture_rect(top_grad, Rect2(0.0, 0.0, w, h * 0.16), false)
	var bottom_grad := MainMenu._gradient_tex(Color(0.008, 0.012, 0.022, 0.0), Color(0.008, 0.012, 0.022, 0.80), true)
	draw_texture_rect(bottom_grad, Rect2(0.0, h * 0.74, w, h * 0.26), false)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
func show_selector() -> void:
	visible = true
	_drag_touch_idx = -1
	_drag_mouse = false
	_select_car(_find_car_index(Settings.selected_car_id))
	_refresh_compound_buttons()
	_update_responsive_layout()
	if _confirm_btn and not _confirm_btn.disabled:
		_confirm_btn.grab_focus()
	elif _back_btn:
		_back_btn.grab_focus()


func hide_selector() -> void:
	visible = false
	_drag_touch_idx = -1
	_drag_mouse = false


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
