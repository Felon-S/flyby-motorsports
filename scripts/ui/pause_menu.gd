class_name PauseMenu
extends Control
## In-race pause overlay styled as a centered GT3/WEC motorsport glass card.

signal resume_requested
signal restart_requested
signal menu_requested

const LEGEND_ITEMS := [
	"1/2/3: Pit Lastik Seçimi",
	"C: Kamera",
	"T/B: TC/ABS",
	"F3: Telemetri",
]

var _resume_button: Button
var _panel: PanelContainer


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

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(520, 0)
	_panel.add_theme_stylebox_override("panel", FlybyUI.card_style(FlybyUI.PANEL_SOLID, FlybyUI.ACCENT))
	center.add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)

	var accent_bar := ColorRect.new()
	accent_bar.color = FlybyUI.ACCENT
	accent_bar.custom_minimum_size = Vector2(0, 3)
	box.add_child(accent_bar)

	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 2)
	box.add_child(header_box)

	var over := FlybyUI.text_label("FLYBY MOTORSPORTS  //  PİT DUVARI", 12, FlybyUI.ACCENT, FlybyUI.semibold())
	header_box.add_child(over)

	var title := FlybyUI.heading("DURAKLATILDI", 44, Color.WHITE)
	header_box.add_child(title)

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
	box.add_child(legend_panel)

	var legend_vbox := VBoxContainer.new()
	legend_vbox.add_theme_constant_override("separation", 6)
	legend_panel.add_child(legend_vbox)

	legend_vbox.add_child(FlybyUI.text_label("HIZLI KONTROLLER", 11, FlybyUI.CYAN, FlybyUI.semibold()))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	legend_vbox.add_child(grid)

	for item_text in LEGEND_ITEMS:
		var lbl := FlybyUI.text_label(item_text, 13, FlybyUI.TEXT, FlybyUI.semibold())
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(lbl)

	var divider := ColorRect.new()
	divider.color = Color(1, 1, 1, 0.08)
	divider.custom_minimum_size = Vector2(0, 1)
	box.add_child(divider)

	_resume_button = FlybyUI.make_button("DEVAM ET", true)
	_resume_button.custom_minimum_size = Vector2(0, 54)
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	box.add_child(_resume_button)

	var restart := FlybyUI.make_button("YENİDEN BAŞLAT", false)
	restart.custom_minimum_size = Vector2(0, 48)
	restart.pressed.connect(func() -> void: restart_requested.emit())
	box.add_child(restart)

	var menu := FlybyUI.make_button("ANA MENÜ", false)
	menu.custom_minimum_size = Vector2(0, 48)
	menu.pressed.connect(func() -> void: menu_requested.emit())
	box.add_child(menu)

	var hint := FlybyUI.text_label("ESC / P  ·  DEVAM", 12, Color(FlybyUI.DIM, 0.72), FlybyUI.semibold())
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	_update_panel_width()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_panel_width()


func _update_panel_width() -> void:
	if _panel and size.x > 0.0:
		_panel.custom_minimum_size = Vector2(minf(520.0, maxf(260.0, size.x - 40.0)), 0)


func open() -> void:
	visible = true
	_update_panel_width()
	if _resume_button:
		_resume_button.grab_focus()


func close() -> void:
	visible = false
