class_name SettingsModal
extends Control
## Modal sheet for SFX, Rain Ambience, Haptics, Animation Speed, Height Numerals, and Auto-Mask on Pause.

signal setting_changed(key: String, value: Variant)
signal closed()

var _toggles: Dictionary = {} # key -> Button
var _speed_1x: Button = null
var _speed_2x: Button = null
var _settings: Dictionary = {}


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.16, 0.13, 0.10, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			closed.emit()
	)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(920, 0)
	card.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK, 4, 20, 36, 32))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	card.add_child(v)

	v.add_child(SurveyUI.make_label("SETTINGS", 40, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER))

	_add_toggle_row(v, "sfx_enabled", "Sound Effects", "Shovel, water ripples, bund cracks & chimes")
	_add_toggle_row(v, "music_enabled", "Rain Ambience", "Gentle monsoon background bed")
	_add_toggle_row(v, "haptics_enabled", "Haptics", "Subtle vibration on taps, breaks & harvests")
	_add_toggle_row(v, "show_height_numerals", "Height Numerals (0–4)", "Corner elevation benchmark numbers on tiles")
	_add_toggle_row(v, "auto_mask_on_pause", "Auto-Mask on Pause", "Seal Pass & Play draft when leaving the app")

	# Animation speed selector
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 14)
	v.add_child(speed_row)
	var sp_v := VBoxContainer.new()
	sp_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_v.alignment = BoxContainer.ALIGNMENT_CENTER
	sp_v.add_child(SurveyUI.make_label("Resolution Speed", 28, SurveyPalette.INK))
	sp_v.add_child(SurveyUI.make_label("Playback pace for water cascades", 20, SurveyPalette.INK_SOFT))
	speed_row.add_child(sp_v)

	_speed_1x = SurveyUI.make_button("1×", SurveyPalette.PAPER_BG, SurveyPalette.INK, SurveyPalette.INK_SOFT, 28, 96.0)
	_speed_1x.custom_minimum_size = Vector2(110, 96)
	_speed_1x.pressed.connect(func() -> void: _set_speed(1))
	speed_row.add_child(_speed_1x)

	_speed_2x = SurveyUI.make_button("2×", SurveyPalette.PAPER_BG, SurveyPalette.INK, SurveyPalette.INK_SOFT, 28, 96.0)
	_speed_2x.custom_minimum_size = Vector2(110, 96)
	_speed_2x.pressed.connect(func() -> void: _set_speed(2))
	speed_row.add_child(_speed_2x)

	var done_btn := SurveyUI.make_button("Done", SurveyPalette.P1_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P1_DARK, 32, 106.0)
	done_btn.pressed.connect(func() -> void: closed.emit())
	v.add_child(done_btn)


func open_with_settings(p_settings: Dictionary) -> void:
	_settings = p_settings.duplicate(true)
	_sync_visuals()
	visible = true


func _add_toggle_row(parent: VBoxContainer, key: String, title_txt: String, desc_txt: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent.add_child(row)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_child(SurveyUI.make_label(title_txt, 28, SurveyPalette.INK))
	tv.add_child(SurveyUI.make_label(desc_txt, 20, SurveyPalette.INK_SOFT))
	row.add_child(tv)

	var btn := SurveyUI.make_button("ON", SurveyPalette.CROP_GREEN, SurveyPalette.PAPER_PANEL, SurveyPalette.CROP_DARK, 26, 96.0)
	btn.custom_minimum_size = Vector2(140, 96)
	btn.pressed.connect(func() -> void:
		var next_val: bool = not bool(_settings.get(key, true))
		_settings[key] = next_val
		_sync_visuals()
		setting_changed.emit(key, next_val)
	)
	row.add_child(btn)
	_toggles[key] = btn


func _set_speed(mult: int) -> void:
	_settings["anim_speed"] = mult
	_sync_visuals()
	setting_changed.emit("anim_speed", mult)


func _sync_visuals() -> void:
	for k: Variant in _toggles.keys():
		var btn: Button = _toggles[k]
		var on: bool = bool(_settings.get(str(k), true))
		btn.text = "ON" if on else "OFF"
		if on:
			SurveyPalette.style_button(btn, SurveyPalette.CROP_GREEN, SurveyPalette.PAPER_PANEL, SurveyPalette.CROP_DARK, 26, 12, 2)
		else:
			SurveyPalette.style_button(btn, SurveyPalette.PAPER_BG, SurveyPalette.INK_SOFT, SurveyPalette.PAPER_EDGE, 26, 12, 2)

	var spd: int = 2 if int(_settings.get("anim_speed", 1)) >= 2 else 1
	SurveyPalette.style_button(
		_speed_1x,
		SurveyPalette.P2_COLOR if spd == 1 else SurveyPalette.PAPER_BG,
		SurveyPalette.PAPER_PANEL if spd == 1 else SurveyPalette.INK,
		SurveyPalette.P2_DARK if spd == 1 else SurveyPalette.PAPER_EDGE,
		28, 12, 3 if spd == 1 else 2
	)
	SurveyPalette.style_button(
		_speed_2x,
		SurveyPalette.P2_COLOR if spd == 2 else SurveyPalette.PAPER_BG,
		SurveyPalette.PAPER_PANEL if spd == 2 else SurveyPalette.INK,
		SurveyPalette.P2_DARK if spd == 2 else SurveyPalette.PAPER_EDGE,
		28, 12, 3 if spd == 2 else 2
	)
