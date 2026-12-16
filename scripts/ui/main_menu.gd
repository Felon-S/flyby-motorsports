class_name MainMenu
extends Control
## Flyby Motorsports main menu. Responsive container layout with a GT3/WEC
## garage & starting tire compound selector card and a polished settings modal.

signal practice_requested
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

var best_lap := -1.0

var _root_margin: MarginContainer
var _scroll: ScrollContainer
var _columns: BoxContainer
var _left_col: VBoxContainer
var _right_col: VBoxContainer
var _right_spacer: Control
var _title_label: Label
var _word_label: Label
var _modes_box: VBoxContainer
var _practice_button: Button
var _mode_buttons: Array[Button] = []
var _garage_card: PanelContainer
var _compound_row: BoxContainer
var _record_label: Label
var _compound_status: Label
var _compound_buttons: Array[Button] = []

var _settings_dim: ColorRect
var _settings_margin: MarginContainer
var _settings_left_spacer: Control
var _settings_panel: PanelContainer
var _volume_label: Label
var _volume_slider: HSlider
var _settings_tween: Tween
var _camera_choice_buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = FlybyUI.make_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_layout()
	_build_settings()
	_refresh_compound_buttons()
	_set_settings_visible(false)
	_update_responsive_layout()
	_update_responsive_layout.call_deferred()


# ---------------------------------------------------------------------------
# Responsive Main Layout
# ---------------------------------------------------------------------------
func _build_layout() -> void:
	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 12)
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
	_columns.add_theme_constant_override("separation", 24)
	_scroll.add_child(_columns)

	# Left column: Identity + Mode buttons
	_left_col = VBoxContainer.new()
	_left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_col.add_theme_constant_override("separation", 18)
	_columns.add_child(_left_col)

	var identity := VBoxContainer.new()
	identity.add_theme_constant_override("separation", 2)
	_left_col.add_child(identity)

	var over := FlybyUI.text_label("FLYBY MOTORSPORTS  //  GT PROTOTİP", 14, FlybyUI.ACCENT, FlybyUI.semibold())
	identity.add_child(over)

	_title_label = FlybyUI.heading("FLYBY", 112, Color.WHITE)
	_title_label.add_theme_constant_override("outline_size", 0)
	identity.add_child(_title_label)

	_word_label = FlybyUI.text_label("M O T O R S P O R T S", 26, FlybyUI.ACCENT, FlybyUI.semibold())
	identity.add_child(_word_label)

	var line_wrap := MarginContainer.new()
	line_wrap.add_theme_constant_override("margin_top", 8)
	line_wrap.add_theme_constant_override("margin_bottom", 6)
	identity.add_child(line_wrap)

	var line := ColorRect.new()
	line.color = FlybyUI.ACCENT
	line.custom_minimum_size = Vector2(128, 3)
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	line_wrap.add_child(line)

	var tagline := FlybyUI.text_label("FİZİK TABANLI GT YARIŞ SİMÜLASYONU", 16, FlybyUI.DIM, FlybyUI.semibold())
	identity.add_child(tagline)

	_modes_box = VBoxContainer.new()
	_modes_box.custom_minimum_size = Vector2(390, 0)
	_modes_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_modes_box.add_theme_constant_override("separation", 10)
	_left_col.add_child(_modes_box)

	_practice_button = FlybyUI.make_button("PRATİK  ▸", true)
	_practice_button.custom_minimum_size = Vector2(0, 56)
	_practice_button.pressed.connect(func() -> void: practice_requested.emit())
	_modes_box.add_child(_practice_button)

	_mode_buttons.clear()
	var race_button := FlybyUI.make_button("YARIŞ     ·  YAKINDA", false)
	race_button.custom_minimum_size = Vector2(0, 50)
	race_button.disabled = true
	_modes_box.add_child(race_button)
	_mode_buttons.append(race_button)

	var quali_button := FlybyUI.make_button("SIRALAMA     ·  YAKINDA", false)
	quali_button.custom_minimum_size = Vector2(0, 50)
	quali_button.disabled = true
	_modes_box.add_child(quali_button)
	_mode_buttons.append(quali_button)

	var settings_button := FlybyUI.make_button("AYARLAR", false)
	settings_button.custom_minimum_size = Vector2(0, 50)
	settings_button.pressed.connect(func() -> void: _set_settings_visible(true))
	_modes_box.add_child(settings_button)
	_mode_buttons.append(settings_button)

	var quit_button := FlybyUI.make_button("ÇIKIŞ", false)
	quit_button.custom_minimum_size = Vector2(0, 50)
	quit_button.pressed.connect(func() -> void: quit_requested.emit())
	_modes_box.add_child(quit_button)
	_mode_buttons.append(quit_button)

	# Right column: Garage & Circuit Spec + Starting Tire Selector
	_right_col = VBoxContainer.new()
	_right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_child(_right_col)

	_right_spacer = Control.new()
	_right_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_col.add_child(_right_spacer)

	_garage_card = _build_garage_card()
	_right_col.add_child(_garage_card)

	# Footer bar
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	root_vbox.add_child(footer)

	var info := FlybyUI.text_label("MONZA PİSTİ  ·  TEK SÜRÜCÜ  ·  SERBEST ANTRENMAN", 13, Color(FlybyUI.DIM, 0.85), FlybyUI.semibold())
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(info)

	var build := FlybyUI.text_label("PROTOTİP v0.1  ·  ANDROID", 12, Color(FlybyUI.DIM, 0.65), FlybyUI.semibold())
	build.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	footer.add_child(build)


func _build_garage_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(468, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_END
	card.add_theme_stylebox_override("panel", FlybyUI.card_style(Color(0.024, 0.038, 0.058, 0.90), FlybyUI.ACCENT))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	# Circuit header
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vbox.add_child(top_row)

	var badge := FlybyUI.text_label("GARAJ & PİST ÖZETİ", 12, FlybyUI.ACCENT, FlybyUI.semibold())
	top_row.add_child(badge)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)

	var circuit := FlybyUI.text_label("MONZA 5.79 KM · 11 VİRAJ", 12, FlybyUI.DIM, FlybyUI.semibold())
	top_row.add_child(circuit)

	# Car specs & best lap
	var spec_row := HBoxContainer.new()
	spec_row.add_theme_constant_override("separation", 14)
	vbox.add_child(spec_row)

	var car_col := VBoxContainer.new()
	car_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	car_col.add_theme_constant_override("separation", 2)
	spec_row.add_child(car_col)

	car_col.add_child(FlybyUI.heading("GT PROTOTİP", 24, Color.WHITE))
	car_col.add_child(FlybyUI.text_label("570 HP · 1000 KG · RWD LSD", 13, FlybyUI.DIM, FlybyUI.semibold()))

	var lap_col := VBoxContainer.new()
	lap_col.add_theme_constant_override("separation", 1)
	spec_row.add_child(lap_col)

	var lap_caption := FlybyUI.text_label("EN İYİ TUR", 11, FlybyUI.DIM, FlybyUI.semibold())
	lap_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lap_col.add_child(lap_caption)

	_record_label = FlybyUI.text_label("--:--.---", 24, FlybyUI.DIM, FlybyUI.numerals())
	_record_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lap_col.add_child(_record_label)

	vbox.add_child(_divider())

	# Starting Tire Compound selector
	var tire_header := HBoxContainer.new()
	tire_header.add_theme_constant_override("separation", 8)
	vbox.add_child(tire_header)

	tire_header.add_child(FlybyUI.text_label("BAŞLANGIÇ LASTİĞİ", 14, FlybyUI.TEXT, FlybyUI.semibold()))

	var tire_spacer := Control.new()
	tire_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tire_header.add_child(tire_spacer)

	_compound_status = FlybyUI.text_label("", 12, FlybyUI.YELLOW, FlybyUI.semibold())
	tire_header.add_child(_compound_status)

	_compound_row = BoxContainer.new()
	_compound_row.add_theme_constant_override("separation", 8)
	vbox.add_child(_compound_row)

	_compound_buttons.clear()
	for i in COMPOUNDS.size():
		var data: Dictionary = COMPOUNDS[i]
		var col: Color = data["color"]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 74)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_compound_selected.bind(i))
		_compound_row.add_child(btn)

		var inner_margin := MarginContainer.new()
		inner_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner_margin.add_theme_constant_override("margin_left", 10)
		inner_margin.add_theme_constant_override("margin_right", 10)
		inner_margin.add_theme_constant_override("margin_top", 8)
		inner_margin.add_theme_constant_override("margin_bottom", 8)
		btn.add_child(inner_margin)

		var inner := VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 4)
		inner_margin.add_child(inner)

		var title_row := HBoxContainer.new()
		title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_theme_constant_override("separation", 6)
		inner.add_child(title_row)

		var swatch := ColorRect.new()
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.color = col
		swatch.custom_minimum_size = Vector2(8, 14)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.add_child(swatch)

		var name_lbl := FlybyUI.text_label(String(data["name"]), 13, Color.WHITE, FlybyUI.semibold())
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_row.add_child(name_lbl)

		var hint_lbl := FlybyUI.text_label(String(data["hint"]), 11, Color(FlybyUI.TEXT, 0.78), FlybyUI.body())
		hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(hint_lbl)

		_compound_buttons.append(btn)

	return card


func _on_compound_selected(idx: int) -> void:
	Settings.starting_compound = clampi(idx, 0, 2)
	Settings.save_settings()
	_refresh_compound_buttons()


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


# ---------------------------------------------------------------------------
# Settings Modal
# ---------------------------------------------------------------------------
func _build_settings() -> void:
	_settings_dim = ColorRect.new()
	_settings_dim.color = Color(0.005, 0.009, 0.017, 0.78)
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
	_settings_panel.custom_minimum_size = Vector2(590, 0)
	_settings_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_settings_panel.add_theme_stylebox_override("panel", FlybyUI.card_style(FlybyUI.PANEL_SOLID, FlybyUI.ACCENT))
	align_row.add_child(_settings_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 11)
	_settings_panel.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 0)
	header.add_child(title_box)
	title_box.add_child(FlybyUI.text_label("SİMÜLASYON TERCİHLERİ", 11, FlybyUI.ACCENT, FlybyUI.semibold()))
	title_box.add_child(FlybyUI.heading("AYARLAR", 36))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var close := FlybyUI.make_button("KAPAT", false)
	close.custom_minimum_size = Vector2(108, 42)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func() -> void: _set_settings_visible(false))
	header.add_child(close)

	box.add_child(_divider())
	box.add_child(_section_header("GÖRÜNTÜ"))

	box.add_child(_choice_row("GRAFİK KALİTESİ", ["DÜŞÜK", "ORTA", "YÜKSEK"], Settings.quality,
		func(value: int) -> void:
			Settings.quality = value
			Settings.save_settings()
			Settings.apply_quality()))
	box.add_child(_hint("Orta: dengeli. Yüksek: kalabalık tribün ve 4x MSAA."))

	box.add_child(_choice_row("KAMERA SARSINTISI", ["AÇIK", "KAPALI"], 0 if Settings.shake else 1,
		func(value: int) -> void:
			Settings.shake = value == 0
			Settings.save_settings()))

	box.add_child(_divider())
	box.add_child(_section_header("KAMERA"))

	box.add_child(_choice_row("KAMERA", ["TAKİP", "KAPUT", "KOKPİT"], Settings.camera_mode,
		func(value: int) -> void:
			Settings.camera_mode = value
			Settings.save_settings(), "camera"))

	box.add_child(_divider())
	box.add_child(_section_header("SES"))

	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 14)
	box.add_child(volume_row)
	var volume_caption := FlybyUI.text_label("ANA SES", 14, FlybyUI.DIM, FlybyUI.semibold())
	volume_caption.custom_minimum_size = Vector2(200, 20)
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
	_volume_label = FlybyUI.text_label("%d%%" % int(Settings.master_volume * 100.0), 18, FlybyUI.TEXT, FlybyUI.numerals())
	_volume_label.custom_minimum_size = Vector2(60, 24)
	_volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_row.add_child(_volume_label)

	var done_wrap := MarginContainer.new()
	done_wrap.add_theme_constant_override("margin_top", 6)
	box.add_child(done_wrap)

	var done := FlybyUI.make_button("TAMAM", true)
	done.custom_minimum_size = Vector2(0, 52)
	done.pressed.connect(func() -> void: _set_settings_visible(false))
	done_wrap.add_child(done)


func _section_header(title: String) -> Label:
	return FlybyUI.text_label(title, 12, FlybyUI.ACCENT, FlybyUI.semibold())


func _choice_row(caption: String, options: Array, current: int, callback: Callable, track_as: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := FlybyUI.text_label(caption, 14, FlybyUI.DIM, FlybyUI.semibold())
	label.custom_minimum_size = Vector2(200, 20)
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
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(func() -> void:
			_highlight_choice(buttons, i)
			callback.call(i))
		group.add_child(button)
		buttons.append(button)
	_highlight_choice(buttons, current)
	if track_as == "camera":
		_camera_choice_buttons = buttons
	return row


func _highlight_choice(buttons: Array[Button], active: int) -> void:
	for i in buttons.size():
		var button := buttons[i]
		if i == active:
			button.add_theme_stylebox_override("normal", FlybyUI.button_style(FlybyUI.ACCENT, FlybyUI.ACCENT))
			button.add_theme_stylebox_override("hover", FlybyUI.button_style(Color(1.0, 0.45, 0.14), FlybyUI.ACCENT))
			button.add_theme_color_override("font_color", Color(0.06, 0.03, 0.015))
			button.add_theme_color_override("font_hover_color", Color(0.06, 0.03, 0.015))
			button.add_theme_color_override("font_focus_color", Color(0.06, 0.03, 0.015))
		else:
			button.remove_theme_stylebox_override("normal")
			button.remove_theme_stylebox_override("hover")
			button.remove_theme_color_override("font_color")
			button.remove_theme_color_override("font_hover_color")
			button.remove_theme_color_override("font_focus_color")


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.08)
	line.custom_minimum_size = Vector2(0, 1)
	return line


func _hint(text: String) -> Label:
	var label := FlybyUI.text_label(text, 12, Color(FlybyUI.DIM, 0.78))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _on_volume_changed(value: float) -> void:
	Settings.master_volume = value
	_volume_label.text = "%d%%" % int(round(value * 100.0))
	Settings.apply_audio_volume()
	Settings.save_settings()


func _set_settings_visible(on: bool) -> void:
	if _settings_tween and _settings_tween.is_valid():
		_settings_tween.kill()
	_settings_dim.visible = on
	if _garage_card:
		_garage_card.visible = not on
	if on:
		# The camera can also be switched from the in-race KAMERA button, so
		# re-sync the modal's highlighted option from the saved setting.
		if not _camera_choice_buttons.is_empty():
			_highlight_choice(_camera_choice_buttons, clampi(int(Settings.camera_mode), 0, 2))
		if _volume_slider:
			_volume_slider.set_value_no_signal(clampf(Settings.master_volume, 0.0, 1.0))
		if _volume_label:
			_volume_label.text = "%d%%" % int(round(Settings.master_volume * 100.0))
		_settings_dim.modulate.a = 0.0
		_settings_tween = create_tween()
		_settings_tween.tween_property(_settings_dim, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT)
	else:
		_settings_dim.modulate.a = 1.0
		if _volume_slider:
			_volume_slider.release_focus()


func is_settings_open() -> bool:
	return _settings_dim != null and _settings_dim.visible


func close_settings() -> void:
	_set_settings_visible(false)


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

	var mx := int(clampf(w * 0.055, 22.0, 88.0))
	var my := int(clampf(h * 0.045, 18.0, 48.0))
	_root_margin.add_theme_constant_override("margin_left", mx)
	_root_margin.add_theme_constant_override("margin_right", mx)
	_root_margin.add_theme_constant_override("margin_top", my)
	_root_margin.add_theme_constant_override("margin_bottom", int(clampf(h * 0.036, 14.0, 38.0)))

	var compact := w < 1020.0
	_columns.vertical = compact
	_columns.add_theme_constant_override("separation", 14 if compact else 24)
	_left_col.add_theme_constant_override("separation", 12 if compact else 18)
	_right_spacer.visible = not compact
	if _compound_row:
		_compound_row.vertical = w < 440.0

	if compact:
		_modes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_modes_box.custom_minimum_size = Vector2(0, 0)
		_modes_box.add_theme_constant_override("separation", 8)
		_practice_button.custom_minimum_size = Vector2(0, 48)
		for mb in _mode_buttons:
			mb.custom_minimum_size = Vector2(0, 42)
		_garage_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_garage_card.custom_minimum_size = Vector2(0, 0)
	else:
		_modes_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_modes_box.custom_minimum_size = Vector2(clampf(w * 0.27, 340.0, 420.0), 0)
		_modes_box.add_theme_constant_override("separation", 10)
		_practice_button.custom_minimum_size = Vector2(0, 56)
		for mb in _mode_buttons:
			mb.custom_minimum_size = Vector2(0, 50)
		_garage_card.size_flags_horizontal = Control.SIZE_SHRINK_END
		_garage_card.custom_minimum_size = Vector2(clampf(w * 0.34, 440.0, 500.0), 0)

	var title_sz := int(clampf(w * 0.11, 48.0, 78.0)) if compact else int(clampf(minf(h * 0.135, w * 0.085), 64.0, 120.0))
	_title_label.add_theme_font_size_override("font_size", title_sz)
	_word_label.add_theme_font_size_override("font_size", int(clampf(title_sz * 0.24, 14.0, 28.0)))

	if _settings_margin:
		var smx := int(clampf(w * 0.05, 16.0, 72.0))
		var smy := int(clampf(h * 0.04, 14.0, 42.0))
		_settings_margin.add_theme_constant_override("margin_left", smx)
		_settings_margin.add_theme_constant_override("margin_right", smx)
		_settings_margin.add_theme_constant_override("margin_top", smy)
		_settings_margin.add_theme_constant_override("margin_bottom", smy)
		var narrow := w < 760.0
		_settings_left_spacer.visible = not narrow
		_settings_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_SHRINK_END
		_settings_panel.custom_minimum_size = Vector2(0 if narrow else minf(590.0, w - float(smx * 2)), 0)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var side := _gradient_tex(Color(0.010, 0.016, 0.028, 0.94), Color(0.010, 0.016, 0.028, 0.0), false)
	draw_texture_rect(side, Rect2(0.0, 0.0, w * 0.78, h), false)
	var bottom := _gradient_tex(Color(0.008, 0.012, 0.022, 0.0), Color(0.008, 0.012, 0.022, 0.66), true)
	draw_texture_rect(bottom, Rect2(0.0, h * 0.68, w, h * 0.32), false)
	for i in 3:
		var y := h * 0.11 + float(i) * 28.0
		draw_line(Vector2(w * 0.40, y), Vector2(w * 0.62, y - 180.0),
			Color(FlybyUI.ACCENT, 0.055 - float(i) * 0.014), 1.0, true)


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
	_refresh_compound_buttons()
	_set_settings_visible(false)
	_update_responsive_layout()
	if _practice_button:
		_practice_button.grab_focus()


func hide_menu() -> void:
	visible = false
	_set_settings_visible(false)
