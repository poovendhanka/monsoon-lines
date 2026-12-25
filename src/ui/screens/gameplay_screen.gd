class_name GameplayScreen
extends Control
## Active gameplay screen: compact top HUD, 3-round Rain Forecast Ribbon, optional Tutorial Banner,
## Preview hatched banner, BoardView, floating TileActionPopover, Action Pips / Playback chip,
## AI thinking compass, bottom thumb bar, and in-match quick menu overlay.

signal tile_tapped(tile_idx: int)
signal action_chosen(tile_idx: int, kind: int)
signal action_canceled(tile_idx: int)
signal undo_pressed()
signal clear_pressed()
signal preview_pressed()
signal confirm_pressed()
signal preview_step_pressed()
signal preview_replay_pressed()
signal preview_back_pressed()
signal playback_speed_toggled()
signal playback_skip_pressed()
signal rain_round_toggled(offset: int, active: bool)
signal hint_toggled(active: bool)
signal tutorial_reset_pressed()
signal menu_resume()
signal menu_rules()
signal menu_settings()
signal menu_quit()

var board_view: BoardView = null
var rain_ribbon: RainRibbon = null
var popover: TileActionPopover = null

var _content_margin: MarginContainer = null
var _p2_chip: PanelContainer = null
var _p1_chip: PanelContainer = null
var _round_lbl: Label = null
var _mode_badge_lbl: Label = null

var _tut_panel: PanelContainer = null
var _tut_tag_lbl: Label = null
var _tut_title_lbl: Label = null
var _tut_hint_lbl: Label = null
var _tut_hint_btn: Button = null
var _hint_active: bool = false

var _preview_banner: SurveyUI.HatchedBanner = null

var _status_row: HBoxContainer = null
var _pips_row: HBoxContainer = null
var _status_lbl: Label = null
var _ai_spinner: SurveyUI.InkCompassSpinner = null

var _draft_bar: HBoxContainer = null
var _undo_btn: Button = null
var _clear_btn: Button = null
var _preview_btn: Button = null
var _confirm_btn: Button = null

var _preview_bar: HBoxContainer = null
var _step_btn: Button = null
var _replay_btn: Button = null
var _back_edit_btn: Button = null

var _playback_bar: HBoxContainer = null
var _speed_btn: Button = null
var _skip_btn: Button = null

var _quick_menu: Control = null


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(SurveyUI.make_paper_backdrop(false))

	_content_margin = MarginContainer.new()
	_content_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_margin.add_theme_constant_override("margin_left", 20)
	_content_margin.add_theme_constant_override("margin_right", 20)
	_content_margin.add_theme_constant_override("margin_top", 16)
	_content_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(_content_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	_content_margin.add_child(root_v)

	# 1. Top compact HUD
	var hud := HBoxContainer.new()
	hud.add_theme_constant_override("separation", 10)
	hud.custom_minimum_size = Vector2(0, 96)
	root_v.add_child(hud)

	_p2_chip = SurveyUI.make_player_chip(SimTypes.PlayerId.P2, "0/8", true)
	_p2_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.add_child(_p2_chip)

	var mid_v := VBoxContainer.new()
	mid_v.custom_minimum_size = Vector2(180, 96)
	mid_v.alignment = BoxContainer.ALIGNMENT_CENTER
	hud.add_child(mid_v)
	_round_lbl = SurveyUI.make_label("R 01/15", 28, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
	mid_v.add_child(_round_lbl)
	_mode_badge_lbl = SurveyUI.make_label("PASS & PLAY", 16, SurveyPalette.INK_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	mid_v.add_child(_mode_badge_lbl)

	_p1_chip = SurveyUI.make_player_chip(SimTypes.PlayerId.P1, "0/8", true)
	_p1_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.add_child(_p1_chip)

	var menu_btn := SurveyUI.make_button("≡", SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.INK_SOFT, 40, 96.0)
	menu_btn.custom_minimum_size = Vector2(96, 96)
	menu_btn.pressed.connect(func() -> void: _quick_menu.visible = true)
	hud.add_child(menu_btn)

	# 2. 3-Round Rain Forecast Ribbon
	rain_ribbon = RainRibbon.new()
	rain_ribbon.round_selected.connect(func(off: int, active: bool) -> void:
		rain_round_toggled.emit(off, active)
	)
	root_v.add_child(rain_ribbon)

	# 3. Tutorial banner (hidden outside tutorial mode)
	_tut_panel = PanelContainer.new()
	_tut_panel.visible = false
	_tut_panel.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(Color("#FFF9E6"), SurveyPalette.CROP_GOLD, 3, 12, 16, 10))
	root_v.add_child(_tut_panel)

	var tut_h := HBoxContainer.new()
	tut_h.add_theme_constant_override("separation", 10)
	_tut_panel.add_child(tut_h)

	var tut_text_v := VBoxContainer.new()
	tut_text_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_text_v.add_theme_constant_override("separation", 2)
	tut_h.add_child(tut_text_v)

	var tut_hdr := HBoxContainer.new()
	tut_hdr.add_theme_constant_override("separation", 10)
	tut_text_v.add_child(tut_hdr)
	_tut_tag_lbl = SurveyUI.make_label("RULE", 16, SurveyPalette.CROP_DARK)
	tut_hdr.add_child(_tut_tag_lbl)
	_tut_title_lbl = SurveyUI.make_label("Tutorial", 24, SurveyPalette.INK)
	tut_hdr.add_child(_tut_title_lbl)

	_tut_hint_lbl = SurveyUI.make_label("", 19, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_LEFT, true)
	tut_text_v.add_child(_tut_hint_lbl)

	_tut_hint_btn = SurveyUI.make_button("Hint", SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.CROP_GOLD, 22, 96.0)
	_tut_hint_btn.custom_minimum_size = Vector2(104, 96)
	_tut_hint_btn.pressed.connect(func() -> void:
		_hint_active = not _hint_active
		_update_hint_btn_style()
		hint_toggled.emit(_hint_active)
	)
	tut_h.add_child(_tut_hint_btn)

	var tut_reset_btn := SurveyUI.make_button("Reset", SurveyPalette.PAPER_BG, SurveyPalette.INK_SOFT, SurveyPalette.INK_SOFT, 22, 96.0)
	tut_reset_btn.custom_minimum_size = Vector2(104, 96)
	tut_reset_btn.pressed.connect(func() -> void: tutorial_reset_pressed.emit())
	tut_h.add_child(tut_reset_btn)

	# 4. Preview hatched banner (hidden outside preview mode)
	_preview_banner = SurveyUI.HatchedBanner.new()
	_preview_banner.visible = false
	root_v.add_child(_preview_banner)

	# 5. Main survey-map board
	board_view = BoardView.new()
	board_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_view.tile_tapped.connect(func(idx: int) -> void: tile_tapped.emit(idx))
	root_v.add_child(board_view)

	# 6. Action Pips / Playback event chip / AI compass row
	_status_row = HBoxContainer.new()
	_status_row.custom_minimum_size = Vector2(0, 62)
	_status_row.add_theme_constant_override("separation", 12)
	_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	root_v.add_child(_status_row)

	_pips_row = HBoxContainer.new()
	_pips_row.add_theme_constant_override("separation", 8)
	_status_row.add_child(_pips_row)

	_ai_spinner = SurveyUI.InkCompassSpinner.new()
	_status_row.add_child(_ai_spinner)

	_status_lbl = SurveyUI.make_label("", 25, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_row.add_child(_status_lbl)

	# 7. Bottom thumb bar (>= 130px height!)
	var bar_holder := PanelContainer.new()
	bar_holder.custom_minimum_size = Vector2(0, 134)
	bar_holder.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK_SOFT, 2, 16, 12, 12))
	root_v.add_child(bar_holder)

	# Drafting bar
	_draft_bar = HBoxContainer.new()
	_draft_bar.add_theme_constant_override("separation", 10)
	bar_holder.add_child(_draft_bar)

	_undo_btn = SurveyUI.make_button("Undo", SurveyPalette.PAPER_BG, SurveyPalette.INK, SurveyPalette.INK_SOFT, 27, 108.0)
	_undo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_undo_btn.pressed.connect(func() -> void: undo_pressed.emit())
	_draft_bar.add_child(_undo_btn)

	_clear_btn = SurveyUI.make_button("Clear", SurveyPalette.PAPER_BG, SurveyPalette.INK_SOFT, SurveyPalette.INK_SOFT, 27, 108.0)
	_clear_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear_btn.pressed.connect(func() -> void: clear_pressed.emit())
	_draft_bar.add_child(_clear_btn)

	_preview_btn = SurveyUI.make_button("Preview", Color("#E3EFF4"), SurveyPalette.WATER_DEEP, SurveyPalette.WATER_DEEP, 27, 108.0)
	_preview_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_btn.pressed.connect(func() -> void: preview_pressed.emit())
	_draft_bar.add_child(_preview_btn)

	_confirm_btn = SurveyUI.make_button("Confirm ▸", SurveyPalette.P1_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P1_DARK, 30, 108.0)
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.size_flags_stretch_ratio = 1.45
	_confirm_btn.pressed.connect(func() -> void: confirm_pressed.emit())
	_draft_bar.add_child(_confirm_btn)

	# Preview bar
	_preview_bar = HBoxContainer.new()
	_preview_bar.add_theme_constant_override("separation", 12)
	_preview_bar.visible = false
	bar_holder.add_child(_preview_bar)

	_step_btn = SurveyUI.make_button("Step", SurveyPalette.PAPER_BG, SurveyPalette.INK, SurveyPalette.INK_SOFT, 28, 108.0)
	_step_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_btn.pressed.connect(func() -> void: preview_step_pressed.emit())
	_preview_bar.add_child(_step_btn)

	_replay_btn = SurveyUI.make_button("Replay", Color("#E3EFF4"), SurveyPalette.WATER_DEEP, SurveyPalette.WATER_DEEP, 28, 108.0)
	_replay_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_replay_btn.pressed.connect(func() -> void: preview_replay_pressed.emit())
	_preview_bar.add_child(_replay_btn)

	_back_edit_btn = SurveyUI.make_button("Back to Edit", SurveyPalette.P1_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P1_DARK, 28, 108.0)
	_back_edit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_back_edit_btn.size_flags_stretch_ratio = 1.4
	_back_edit_btn.pressed.connect(func() -> void: preview_back_pressed.emit())
	_preview_bar.add_child(_back_edit_btn)

	# Playback bar
	_playback_bar = HBoxContainer.new()
	_playback_bar.add_theme_constant_override("separation", 14)
	_playback_bar.visible = false
	bar_holder.add_child(_playback_bar)

	_speed_btn = SurveyUI.make_button("Speed: 1×", SurveyPalette.PAPER_BG, SurveyPalette.INK, SurveyPalette.INK_SOFT, 30, 108.0)
	_speed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_btn.pressed.connect(func() -> void: playback_speed_toggled.emit())
	_playback_bar.add_child(_speed_btn)

	_skip_btn = SurveyUI.make_button("Skip ▸▸", SurveyPalette.P2_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P2_DARK, 30, 108.0)
	_skip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skip_btn.size_flags_stretch_ratio = 1.3
	_skip_btn.pressed.connect(func() -> void: playback_skip_pressed.emit())
	_playback_bar.add_child(_skip_btn)

	# 8. Inline anchored TileActionPopover (overlay above board)
	popover = TileActionPopover.new()
	popover.action_chosen.connect(func(idx: int, kind: int) -> void: action_chosen.emit(idx, kind))
	popover.cancel_chosen.connect(func(idx: int) -> void: action_canceled.emit(idx))
	popover.dismissed.connect(func() -> void: hide_popover())
	add_child(popover)

	# 9. In-match Quick Menu Overlay
	_quick_menu = _build_quick_menu()
	add_child(_quick_menu)


func apply_safe_area(top_px: float, bottom_px: float) -> void:
	_content_margin.add_theme_constant_override("margin_top", int(16.0 + top_px))
	_content_margin.add_theme_constant_override("margin_bottom", int(20.0 + bottom_px))


func _build_quick_menu() -> Control:
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.16, 0.13, 0.10, 0.56)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			overlay.visible = false
			menu_resume.emit()
	)
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 0)
	card.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK, 4, 20, 34, 30))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	card.add_child(v)
	v.add_child(SurveyUI.make_label("SURVEY MENU", 38, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER))

	var b_resume := SurveyUI.make_button("Resume Match", SurveyPalette.P1_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P1_DARK, 32, 108.0)
	b_resume.pressed.connect(func() -> void:
		overlay.visible = false
		menu_resume.emit()
	)
	v.add_child(b_resume)

	var b_rules := SurveyUI.make_button("Rules Pocket Card", SurveyPalette.PAPER_BG, SurveyPalette.INK, SurveyPalette.INK_SOFT, 30, 100.0)
	b_rules.pressed.connect(func() -> void:
		overlay.visible = false
		menu_rules.emit()
	)
	v.add_child(b_rules)

	var b_settings := SurveyUI.make_button("Settings", SurveyPalette.PAPER_BG, SurveyPalette.INK, SurveyPalette.INK_SOFT, 30, 100.0)
	b_settings.pressed.connect(func() -> void:
		overlay.visible = false
		menu_settings.emit()
	)
	v.add_child(b_settings)

	var b_quit := SurveyUI.make_button("Save & Main Menu", SurveyPalette.DANGER_BG, SurveyPalette.DANGER_RED, SurveyPalette.DANGER_RED, 30, 100.0)
	b_quit.pressed.connect(func() -> void:
		overlay.visible = false
		menu_quit.emit()
	)
	v.add_child(b_quit)
	return overlay


func refresh_hud(state: GameState, balance: BalanceConfig, mode: String, difficulty: String, active_player: int, max_rounds_override: int = 0) -> void:
	if state == null:
		return
	var target: int = balance.harvests_to_win
	(_p2_chip.get_node("Label") as Label).text = "%s %d/%d" % [SurveyPalette.P2_GLYPH, state.harvests[1], target]
	(_p1_chip.get_node("Label") as Label).text = "%s %d/%d" % [SurveyPalette.P1_GLYPH, state.harvests[0], target]
	_p1_chip.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(
		SurveyPalette.P1_LIGHT,
		SurveyPalette.P1_COLOR,
		5 if active_player == SimTypes.PlayerId.P1 else 2,
		12, 12, 8
	))
	_p2_chip.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(
		SurveyPalette.P2_LIGHT,
		SurveyPalette.P2_COLOR,
		5 if active_player == SimTypes.PlayerId.P2 else 2,
		12, 12, 8
	))
	var max_r: int = max_rounds_override if max_rounds_override > 0 else balance.max_rounds
	_round_lbl.text = "R %02d/%d" % [mini(state.round_index, max_r), max_r]
	match mode:
		MatchController.MODE_SOLO_AI:
			_mode_badge_lbl.text = "SOLO · %s AI" % difficulty.to_upper()
		MatchController.MODE_TUTORIAL:
			_mode_badge_lbl.text = "TUTORIAL"
		_:
			_mode_badge_lbl.text = "PASS & PLAY"
	rain_ribbon.update_from_state(state)


func configure_tutorial_banner(visible_flag: bool, meta: Dictionary = {}) -> void:
	_tut_panel.visible = visible_flag
	if not visible_flag:
		_hint_active = false
		return
	_tut_tag_lbl.text = str(meta.get("rule_tag", "RULE")).to_upper()
	_tut_title_lbl.text = str(meta.get("title", "Tutorial"))
	_tut_hint_lbl.text = str(meta.get("hint_text", meta.get("subtitle", "")))
	_hint_active = false
	_update_hint_btn_style()


func _update_hint_btn_style() -> void:
	if _hint_active:
		SurveyPalette.style_button(_tut_hint_btn, SurveyPalette.CROP_GOLD_BRIGHT, SurveyPalette.INK, SurveyPalette.INK, 22, 12, 3)
	else:
		SurveyPalette.style_button(_tut_hint_btn, SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.CROP_GOLD, 22, 12, 2)


func set_ui_phase(phase_name: String, anim_speed: int = 1) -> void:
	# phase_name: "draft", "preview", "playback", "ai_thinking"
	_preview_banner.visible = (phase_name == "preview")
	_draft_bar.visible = (phase_name == "draft" or phase_name == "ai_thinking")
	_preview_bar.visible = (phase_name == "preview")
	_playback_bar.visible = (phase_name == "playback")
	_speed_btn.text = "Speed: %d×" % anim_speed

	_ai_spinner.active = (phase_name == "ai_thinking")
	_pips_row.visible = (phase_name == "draft")

	var controls_enabled: bool = (phase_name == "draft")
	_undo_btn.disabled = not controls_enabled
	_clear_btn.disabled = not controls_enabled
	_preview_btn.disabled = not controls_enabled
	_confirm_btn.disabled = not controls_enabled
	if phase_name != "draft":
		hide_popover()


func update_draft_pips(draft_actions: Array, required_count: int, planning_player: int) -> void:
	for child: Node in _pips_row.get_children():
		child.queue_free()

	for i: int in range(required_count):
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(54, 48)
		var txt: String = " "
		var bg: Color = SurveyPalette.PAPER_BG
		var border: Color = SurveyPalette.INK_FAINT
		var fg: Color = SurveyPalette.INK_MUTED
		if i < draft_actions.size():
			var act: PlayerAction = draft_actions[i]
			if act.kind == SimTypes.ActionKind.DIG:
				txt = "▼"
				bg = Color("#E3EFF4")
				border = SurveyPalette.WATER_DEEP
				fg = SurveyPalette.WATER_DEEP
			else:
				txt = "▲"
				bg = SurveyPalette.P1_LIGHT
				border = SurveyPalette.P1_COLOR
				fg = SurveyPalette.P1_DARK
		slot.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(bg, border, 2, 10, 4, 2))
		var lbl := SurveyUI.make_label(txt, 24, fg, HORIZONTAL_ALIGNMENT_CENTER)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot.add_child(lbl)
		_pips_row.add_child(slot)

	var rem: int = maxi(0, required_count - draft_actions.size())
	_status_lbl.text = "%s %s · %d/%d queued%s" % [
		SurveyPalette.player_glyph(planning_player),
		SurveyPalette.player_name(planning_player),
		draft_actions.size(),
		required_count,
		" — Ready!" if rem == 0 else "",
	]

	var has_any: bool = not draft_actions.is_empty()
	_undo_btn.disabled = not has_any
	_clear_btn.disabled = not has_any
	_confirm_btn.disabled = (rem > 0)
	var p_col: Color = SurveyPalette.player_color(planning_player)
	var p_dark: Color = SurveyPalette.P1_DARK if planning_player == SimTypes.PlayerId.P1 else SurveyPalette.P2_DARK
	SurveyPalette.style_button(_confirm_btn, p_col, SurveyPalette.PAPER_PANEL, p_dark, 30, 12, 2)


func set_status_chip(text: String) -> void:
	_status_lbl.text = text


func set_speed_label(speed_mult: int) -> void:
	_speed_btn.text = "Speed: %d×" % speed_mult


func show_popover_for_tile(tile_idx: int, state: GameState, balance: BalanceConfig, existing_action: int, actions_remaining: int) -> void:
	if board_view == null:
		return
	var tile_global: Rect2 = board_view.get_tile_global_rect(tile_idx)
	var anchor_local := Rect2(tile_global.position - global_position, tile_global.size)
	board_view.set_selected_tile(tile_idx)
	popover.show_for_tile(tile_idx, state, balance, existing_action, actions_remaining, anchor_local, size)


func hide_popover() -> void:
	popover.hide_popover()
	if board_view != null:
		board_view.set_selected_tile(-1)
