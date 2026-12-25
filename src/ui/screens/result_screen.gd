class_name ResultScreen
extends Control
## End-of-match / Tutorial completion screen with score, tie-break cascade, valley stats, and actions.

signal rematch_requested()
signal next_tutorial_requested()
signal menu_requested()

var _content_margin: MarginContainer = null
var _banner_lbl: Label = null
var _winner_panel: PanelContainer = null
var _winner_glyph: Label = null
var _winner_title: Label = null
var _score_lbl: Label = null
var _tiebreak_lbl: Label = null
var _stats_lbl: Label = null
var _rematch_btn: Button = null
var _next_tut_btn: Button = null


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(SurveyUI.make_paper_backdrop(false))

	_content_margin = MarginContainer.new()
	_content_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_margin.add_theme_constant_override("margin_left", 52)
	_content_margin.add_theme_constant_override("margin_right", 52)
	_content_margin.add_theme_constant_override("margin_top", 60)
	_content_margin.add_theme_constant_override("margin_bottom", 56)
	add_child(_content_margin)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 26)
	_content_margin.add_child(v)

	_banner_lbl = SurveyUI.make_label("HARVEST WON", 58, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_banner_lbl)

	_winner_panel = PanelContainer.new()
	_winner_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_winner_panel)

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 12)
	_winner_panel.add_child(wv)

	_winner_glyph = SurveyUI.make_label("◇", 72, SurveyPalette.P1_COLOR, HORIZONTAL_ALIGNMENT_CENTER)
	wv.add_child(_winner_glyph)
	_winner_title = SurveyUI.make_label("Player 1 · Terracotta", 36, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
	wv.add_child(_winner_title)
	_score_lbl = SurveyUI.make_label("8 — 5", 52, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
	wv.add_child(_score_lbl)
	_tiebreak_lbl = SurveyUI.make_label("", 24, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true)
	wv.add_child(_tiebreak_lbl)

	var stats_panel := PanelContainer.new()
	stats_panel.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK_SOFT, 2, 14, 24, 20))
	v.add_child(stats_panel)
	_stats_lbl = SurveyUI.make_label("", 26, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true)
	stats_panel.add_child(_stats_lbl)

	var btn_box := VBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 16)
	v.add_child(btn_box)

	_next_tut_btn = SurveyUI.make_button("Next Tutorial ▸", SurveyPalette.CROP_GREEN, SurveyPalette.PAPER_PANEL, SurveyPalette.CROP_DARK, 34, 114.0)
	_next_tut_btn.visible = false
	_next_tut_btn.pressed.connect(func() -> void: next_tutorial_requested.emit())
	btn_box.add_child(_next_tut_btn)

	_rematch_btn = SurveyUI.make_button("Rematch ▸", SurveyPalette.P1_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P1_DARK, 34, 114.0)
	_rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	btn_box.add_child(_rematch_btn)

	var menu_btn := SurveyUI.make_button("Main Menu", SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.INK_SOFT, 30, 104.0)
	menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	btn_box.add_child(menu_btn)


func apply_safe_area(top_px: float, bottom_px: float) -> void:
	_content_margin.add_theme_constant_override("margin_top", int(60.0 + top_px))
	_content_margin.add_theme_constant_override("margin_bottom", int(56.0 + bottom_px))


func show_match_result(state: GameState, balance: BalanceConfig, stats_tracker: Dictionary) -> void:
	var winner: int = state.winner
	_next_tut_btn.visible = false
	_rematch_btn.text = "Rematch ▸"
	_rematch_btn.visible = true

	if winner == SimTypes.PlayerId.NONE:
		_banner_lbl.text = "DRAW"
		_winner_panel.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK_SOFT, 3, 18, 28, 26))
		_winner_glyph.text = "◇  =  ○"
		_winner_glyph.add_theme_color_override("font_color", SurveyPalette.INK_SOFT)
		_winner_title.text = "Both valleys share the monsoon"
	else:
		_banner_lbl.text = "HARVEST WON"
		var p_col: Color = SurveyPalette.player_color(winner)
		_winner_panel.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.player_light(winner), p_col, 4, 18, 28, 26))
		_winner_glyph.text = SurveyPalette.player_glyph(winner)
		_winner_glyph.add_theme_color_override("font_color", p_col)
		_winner_title.text = "%s · %s" % [SurveyPalette.player_name(winner), SurveyPalette.player_label(winner)]

	_score_lbl.text = "%s %d  —  %d %s" % [
		SurveyPalette.P1_GLYPH,
		state.harvests[0],
		state.harvests[1],
		SurveyPalette.P2_GLYPH,
	]

	var p1_c: int = state.get_crop_stage_sum(SimTypes.PlayerId.P1)
	var p2_c: int = state.get_crop_stage_sum(SimTypes.PlayerId.P2)
	var p1_wf: int = state.get_watered_field_count(SimTypes.PlayerId.P1, balance)
	var p2_wf: int = state.get_watered_field_count(SimTypes.PlayerId.P2, balance)
	var decider: String = state.win_tie_break if state.win_tie_break != "" else "harvests"
	_tiebreak_lbl.text = "Decided by: %s\nStanding crops: %d vs %d  ·  Watered fields: %d vs %d" % [
		decider.capitalize(),
		p1_c, p2_c,
		p1_wf, p2_wf,
	]

	var rounds_played: int = maxi(1, int(stats_tracker.get("rounds_played", state.round_index - 1)))
	var carved: int = int(stats_tracker.get("rivers_carved", 0))
	var broken: int = int(stats_tracker.get("bunds_broken", 0))
	_stats_lbl.text = "VALLEY LEDGER\nRounds played: %d  ·  Rivers carved: %d  ·  Bunds broken: %d" % [rounds_played, carved, broken]


func show_tutorial_result(won: bool, title_txt: String, has_next: bool, message: String) -> void:
	_banner_lbl.text = "LESSON COMPLETE" if won else "TRY AGAIN"
	var col: Color = SurveyPalette.CROP_GREEN if won else SurveyPalette.AMBER_WARN
	var bg: Color = Color("#E8F2DF") if won else SurveyPalette.AMBER_BG
	_winner_panel.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(bg, col, 4, 18, 28, 26))
	_winner_glyph.text = "★" if won else "↺"
	_winner_glyph.add_theme_color_override("font_color", col.darkened(0.18))
	_winner_title.text = title_txt
	_score_lbl.text = "PASSED" if won else "NOT YET"
	_tiebreak_lbl.text = message
	_stats_lbl.text = "Tutorial puzzles save progress offline automatically."
	_next_tut_btn.visible = won and has_next
	_rematch_btn.text = "Replay Lesson" if won else "Reset Lesson ▸"
