class_name PauseMenu
extends Control
## In-race pause overlay: a frosted "Race Control" glass card with quick
## control legend and the three session actions (Devam Et / Yeniden Başlat /
## Ana Menü). Keyboard, mouse and touch friendly; the buttons use the same
## custom-drawn ModeCard language as the main menu.

signal resume_requested
signal restart_requested
signal menu_requested

const UIFX := preload("res://scripts/ui/ui_fx.gd")
const DIM_ALPHA := 0.78
const LEGEND_ROWS := [
	{"keys": "DİREKSİYON", "text": "Direksiyon pedi · gaz / fren pedalları"},
	{"keys": "ÜST BAR", "text": "R: geri vites · sıfırla · kamera"},
	{"keys": "PİT", "text": "Lastik kartına dokun"},
	{"keys": "II / GERİ", "text": "Duraklat ve devam et"},
]

var _dim: ColorRect
var _backdrop: Control
var _margin: MarginContainer
var _scroll: ScrollContainer
var _panel: PanelContainer
var _box: VBoxContainer
var _title: Label
var _sub: Label
var _legend_grid: GridContainer
var _legend_panel: PanelContainer
var _legend_rows: Array[Control] = []
var _resume_button
var _restart_button
var _menu_button
var _open_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = FlybyUI.make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	_dim = ColorRect.new()
	_dim.color = Color(0.004, 0.008, 0.015, DIM_ALPHA)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_backdrop = UIFX.make_backdrop("pause", FlybyUI.ACCENT)
	add_child(_backdrop)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	_margin.add_theme_constant_override("margin_left", 20)
	_margin.add_theme_constant_override("margin_right", 20)
	_margin.add_theme_constant_override("margin_top", 20)
	_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(_margin)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_margin.add_child(_scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(620, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", FlybyUI.glass_style(Color(0.026, 0.042, 0.068, 0.965), FlybyUI.ACCENT, 3.0, 18, 34, 0.58))
	center.add_child(_panel)

	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 13)
	_panel.add_child(_box)

	# --- Header: pause emblem tile + title -----------------------------------
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 16)
	_box.add_child(header_row)

	var emblem_tile := PanelContainer.new()
	emblem_tile.custom_minimum_size = Vector2(64, 64)
	emblem_tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tile_style := FlybyUI.pill_style(Color(1.0, 0.356, 0.078, 0.14), Color(1.0, 0.356, 0.078, 0.62), 16, 1)
	tile_style.shadow_color = Color(1.0, 0.356, 0.078, 0.20)
	tile_style.shadow_size = 12
	tile_style.content_margin_left = 0.0
	tile_style.content_margin_right = 0.0
	tile_style.content_margin_top = 0.0
	tile_style.content_margin_bottom = 0.0
	emblem_tile.add_theme_stylebox_override("panel", tile_style)
	header_row.add_child(emblem_tile)

	var pause_glyph := UIFX.Glyph.new()
	pause_glyph.kind = "icon"
	pause_glyph.icon = "pause"
	pause_glyph.color = FlybyUI.ACCENT_HOT
	pause_glyph.glyph_size = 17.0
	pause_glyph.weight = 3.5
	emblem_tile.add_child(pause_glyph)

	var header_box := VBoxContainer.new()
	header_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_box.add_theme_constant_override("separation", 0)
	header_row.add_child(header_box)

	var over_row := HBoxContainer.new()
	over_row.add_theme_constant_override("separation", 7)
	header_box.add_child(over_row)
	var flag_g := UIFX.Glyph.new()
	flag_g.kind = "icon"
	flag_g.icon = "dot"
	flag_g.color = FlybyUI.ACCENT
	flag_g.glyph_size = 6.5
	flag_g.weight = 1.0
	flag_g.custom_minimum_size = Vector2(10, 14)
	flag_g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	over_row.add_child(flag_g)
	var over := FlybyUI.text_label("RACE CONTROL  //  PİT DUVARI", 10, Color(1.0, 0.60, 0.32), FlybyUI.tracked(1))
	over.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	over_row.add_child(over)

	_title = FlybyUI.heading("DURAKLATILDI", 46, Color.WHITE)
	_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.42))
	_title.add_theme_constant_override("shadow_offset_y", 3)
	header_box.add_child(_title)

	_sub = FlybyUI.text_label("MONZA  ·  5.79 KM  ·  OTURUM BEKLEMEDE", 11, Color(0.66, 0.74, 0.83), FlybyUI.tracked(1))
	header_box.add_child(_sub)

	_box.add_child(_divider())

	# --- Quick controls legend ------------------------------------------------
	_legend_panel = PanelContainer.new()
	var legend_style := FlybyUI.pill_style(Color(0.014, 0.023, 0.038, 0.84), Color(1.0, 1.0, 1.0, 0.08), 11, 1)
	legend_style.content_margin_left = 16.0
	legend_style.content_margin_right = 16.0
	legend_style.content_margin_top = 11.0
	legend_style.content_margin_bottom = 12.0
	_legend_panel.add_theme_stylebox_override("panel", legend_style)
	_box.add_child(_legend_panel)

	var legend_vbox := VBoxContainer.new()
	legend_vbox.add_theme_constant_override("separation", 8)
	_legend_panel.add_child(legend_vbox)

	var legend_head := HBoxContainer.new()
	legend_head.add_theme_constant_override("separation", 7)
	legend_vbox.add_child(legend_head)
	var legend_glyph := UIFX.Glyph.new()
	legend_glyph.kind = "icon"
	legend_glyph.icon = "sliders"
	legend_glyph.color = FlybyUI.CYAN
	legend_glyph.glyph_size = 5.5
	legend_glyph.weight = 1.7
	legend_glyph.custom_minimum_size = Vector2(14, 14)
	legend_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	legend_head.add_child(legend_glyph)
	var legend_title := FlybyUI.text_label("HIZLI KONTROLLER", 10, FlybyUI.CYAN, FlybyUI.tracked(1))
	legend_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	legend_head.add_child(legend_title)

	_legend_grid = GridContainer.new()
	# One tidy list: aligned keycaps, every hint on a single line.
	_legend_grid.columns = 1
	_legend_grid.add_theme_constant_override("h_separation", 16)
	_legend_grid.add_theme_constant_override("v_separation", 7)
	legend_vbox.add_child(_legend_grid)

	_legend_rows.clear()
	for row_data in LEGEND_ROWS:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		_legend_grid.add_child(row)
		_legend_rows.append(row)

		var key_chip := PanelContainer.new()
		key_chip.custom_minimum_size = Vector2(88, 0)
		key_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip_style := FlybyUI.pill_style(Color(1.0, 1.0, 1.0, 0.055), Color(1.0, 1.0, 1.0, 0.16), 5, 1)
		chip_style.content_margin_left = 6.0
		chip_style.content_margin_right = 6.0
		chip_style.content_margin_top = 3.0
		chip_style.content_margin_bottom = 3.0
		key_chip.add_theme_stylebox_override("panel", chip_style)
		row.add_child(key_chip)
		var key_lbl := FlybyUI.text_label(String(row_data["keys"]), 9, Color(0.86, 0.91, 0.96), FlybyUI.tracked(1))
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key_chip.add_child(key_lbl)

		var desc_lbl := FlybyUI.text_label(String(row_data["text"]), 12, Color(0.80, 0.86, 0.92), FlybyUI.semibold())
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(desc_lbl)

	_box.add_child(_divider())

	# --- Actions --------------------------------------------------------------
	_resume_button = UIFX.ModeCard.new()
	_resume_button.variant = "primary"
	_resume_button.glyph = "play"
	_resume_button.title = "DEVAM ET"
	_resume_button.title_size = 27
	_resume_button.accent = FlybyUI.ACCENT
	_resume_button.custom_minimum_size = Vector2(0, 60)
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_box.add_child(_resume_button)

	_restart_button = UIFX.ModeCard.new()
	_restart_button.variant = "ghost"
	_restart_button.glyph = "restart"
	_restart_button.title = "YENİDEN BAŞLAT"
	_restart_button.title_size = 22
	_restart_button.accent = FlybyUI.CYAN
	_restart_button.custom_minimum_size = Vector2(0, 52)
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_box.add_child(_restart_button)

	_menu_button = UIFX.ModeCard.new()
	_menu_button.variant = "ghost"
	_menu_button.glyph = "home"
	_menu_button.title = "ANA MENÜ"
	_menu_button.title_size = 22
	_menu_button.accent = Color(0.72, 0.80, 0.90)
	_menu_button.custom_minimum_size = Vector2(0, 52)
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	_box.add_child(_menu_button)

	_update_responsive_layout()


func _glyph_sized(icon_name: String, color: Color, box: float, glyph_size: float, weight: float) -> Control:
	var g := UIFX.Glyph.new()
	g.kind = "icon"
	g.icon = icon_name
	g.color = color
	g.glyph_size = glyph_size
	g.weight = weight
	g.custom_minimum_size = Vector2(box, box)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.075)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_responsive_layout()


func _update_responsive_layout() -> void:
	if not is_inside_tree() or _panel == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var w := size.x
	var h := size.y
	var compact := h < 640.0 or w < 600.0
	var mx := 10 if compact else 20
	var my := 10 if compact else 20
	if _margin:
		_margin.add_theme_constant_override("margin_left", mx)
		_margin.add_theme_constant_override("margin_right", mx)
		_margin.add_theme_constant_override("margin_top", my)
		_margin.add_theme_constant_override("margin_bottom", my)
	_panel.custom_minimum_size = Vector2(minf(620.0, maxf(280.0, w - float(mx * 2))), 0)
	var card := FlybyUI.glass_style(Color(0.026, 0.042, 0.068, 0.965), FlybyUI.ACCENT, 3.0, 18 if not compact else 14, 34 if not compact else 20, 0.58)
	card.content_margin_left = 20.0 if compact else 34.0
	card.content_margin_right = 20.0 if compact else 34.0
	card.content_margin_top = 16.0 if compact else 26.0
	card.content_margin_bottom = 16.0 if compact else 26.0
	_panel.add_theme_stylebox_override("panel", card)
	if _box:
		_box.add_theme_constant_override("separation", 8 if compact else 13)
	if _title:
		_title.add_theme_font_size_override("font_size", 32 if compact else 46)
	if _legend_grid:
		_legend_grid.columns = 1
	if _resume_button:
		_resume_button.custom_minimum_size = Vector2(0, 50 if compact else 60)
	if _restart_button:
		_restart_button.custom_minimum_size = Vector2(0, 44 if compact else 52)
	if _menu_button:
		_menu_button.custom_minimum_size = Vector2(0, 44 if compact else 52)


func open() -> void:
	visible = true
	_update_responsive_layout()
	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	_dim.color = Color(0.004, 0.008, 0.015, 0.0)
	_panel.modulate.a = 0.0
	_panel.scale = Vector2(0.97, 0.97)
	_panel.pivot_offset = _panel.size * 0.5
	_open_tween = create_tween()
	_open_tween.set_parallel(true)
	_open_tween.tween_property(_dim, "color:a", DIM_ALPHA, 0.18).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_panel, "modulate:a", 1.0, 0.20).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(_panel, "scale", Vector2.ONE, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if _resume_button:
		_resume_button.grab_focus()


func close() -> void:
	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	visible = false
	if _dim:
		_dim.color = Color(0.004, 0.008, 0.015, DIM_ALPHA)
	if _panel:
		_panel.modulate.a = 1.0
		_panel.scale = Vector2.ONE
