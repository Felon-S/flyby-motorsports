class_name PauseMenu
extends Control
## In-race pause overlay styled as a centered GT3/WEC motorsport glass card.

signal resume_requested
signal restart_requested
signal menu_requested

const LEGEND_ITEMS := [
	"1/2/3: Pit Lastik Seçimi",
	"G: Geri Vites (R)",
	"R: Piste Dön (Sıfırla)",
	"C: Kamera  ·  T/B: TC/ABS",
]

var _margin: MarginContainer
var _panel: PanelContainer
var _box: VBoxContainer
var _title: Label
var _legend_grid: GridContainer
var _resume_button: Button
var _restart_button: Button
var _menu_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = FlybyUI.make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.004, 0.008, 0.015, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_PASS
	_margin.add_theme_constant_override("margin_left", 20)
	_margin.add_theme_constant_override("margin_right", 20)
	_margin.add_theme_constant_override("margin_top", 20)
	_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(_margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_margin.add_child(scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(520, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", FlybyUI.card_style(FlybyUI.PANEL_SOLID, FlybyUI.ACCENT))
	center.add_child(_panel)

	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	_panel.add_child(_box)

	var accent_bar := ColorRect.new()
	accent_bar.color = FlybyUI.ACCENT
	accent_bar.custom_minimum_size = Vector2(0, 3)
	_box.add_child(accent_bar)

	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 2)
	_box.add_child(header_box)

	var over := FlybyUI.text_label("FLYBY MOTORSPORTS  //  PİT DUVARI", 12, FlybyUI.ACCENT, FlybyUI.semibold())
	header_box.add_child(over)

	_title = FlybyUI.heading("DURAKLATILDI", 44, Color.WHITE)
	header_box.add_child(_title)

	var sub := FlybyUI.text_label("MONZA  ·  SERBEST ANTRENMAN", 13, FlybyUI.DIM, FlybyUI.semibold())
	header_box.add_child(sub)

	# Quick controls legend card
	var legend_panel := PanelContainer.new()
	var legend_style := FlybyUI.button_style(Color(0.015, 0.024, 0.038, 0.88), Color(0.18, 0.27, 0.37, 0.72), 1)
	legend_style.set_corner_radius_all(6)
	legend_style.content_margin_left = 14.0
	legend_style.content_margin_right = 14.0
	legend_style.content_margin_top = 10.0
	legend_style.content_margin_bottom = 10.0
	legend_panel.add_theme_stylebox_override("panel", legend_style)
	_box.add_child(legend_panel)

	var legend_vbox := VBoxContainer.new()
	legend_vbox.add_theme_constant_override("separation", 6)
	legend_panel.add_child(legend_vbox)

	legend_vbox.add_child(FlybyUI.text_label("HIZLI KONTROLLER", 11, FlybyUI.CYAN, FlybyUI.semibold()))

	_legend_grid = GridContainer.new()
	_legend_grid.columns = 2
	_legend_grid.add_theme_constant_override("h_separation", 18)
	_legend_grid.add_theme_constant_override("v_separation", 6)
	legend_vbox.add_child(_legend_grid)

	for item_text in LEGEND_ITEMS:
		var lbl := FlybyUI.text_label(item_text, 13, FlybyUI.TEXT, FlybyUI.semibold())
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_legend_grid.add_child(lbl)

	var divider := ColorRect.new()
	divider.color = Color(1, 1, 1, 0.08)
	divider.custom_minimum_size = Vector2(0, 1)
	_box.add_child(divider)

	_resume_button = FlybyUI.make_button("DEVAM ET", true)
	_resume_button.custom_minimum_size = Vector2(0, 54)
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_box.add_child(_resume_button)

	_restart_button = FlybyUI.make_button("YENİDEN BAŞLAT", false)
	_restart_button.custom_minimum_size = Vector2(0, 48)
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_box.add_child(_restart_button)

	_menu_button = FlybyUI.make_button("ANA MENÜ", false)
	_menu_button.custom_minimum_size = Vector2(0, 48)
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	_box.add_child(_menu_button)

	var hint := FlybyUI.text_label("ESC / P  ·  DEVAM", 12, Color(FlybyUI.DIM, 0.72), FlybyUI.semibold())
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(hint)
	_update_responsive_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_responsive_layout()


func _update_responsive_layout() -> void:
	if not is_inside_tree() or _panel == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var compact := size.y < 600.0 or size.x < 520.0
	var mx := 12 if compact else 20
	var my := 10 if compact else 20
	if _margin:
		_margin.add_theme_constant_override("margin_left", mx)
		_margin.add_theme_constant_override("margin_right", mx)
		_margin.add_theme_constant_override("margin_top", my)
		_margin.add_theme_constant_override("margin_bottom", my)
	_panel.custom_minimum_size = Vector2(minf(520.0, maxf(260.0, size.x - float(mx * 2))), 0)
	var card := FlybyUI.card_style(FlybyUI.PANEL_SOLID, FlybyUI.ACCENT)
	if compact:
		card.content_margin_left = 16.0
		card.content_margin_right = 16.0
		card.content_margin_top = 12.0
		card.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", card)
	if _box:
		_box.add_theme_constant_override("separation", 8 if compact else 12)
	if _title:
		_title.add_theme_font_size_override("font_size", 30 if compact else 44)
	if _legend_grid:
		_legend_grid.columns = 1 if size.x < 460.0 else 2
	if _resume_button:
		_resume_button.custom_minimum_size = Vector2(0, 44 if compact else 54)
	if _restart_button:
		_restart_button.custom_minimum_size = Vector2(0, 40 if compact else 48)
	if _menu_button:
		_menu_button.custom_minimum_size = Vector2(0, 40 if compact else 48)


func open() -> void:
	visible = true
	_update_responsive_layout()
	if _resume_button:
		_resume_button.grab_focus()


func close() -> void:
	visible = false
