class_name HandoverCurtain
extends Control
## 100% opaque parchment "Survey Folio Sealed" curtain for Pass-and-Play privacy
## and pause auto-masking. Includes a 0.3s double-tap guard before unlocking.

signal confirmed()

const GUARD_DURATION: float = 0.3

var _subtitle_lbl: Label = null
var _badge_panel: PanelContainer = null
var _badge_glyph: Label = null
var _badge_name: Label = null
var _confirm_btn: Button = null
var _content_margin: MarginContainer = null
var _guard_remaining: float = 0.0
var _target_player: int = SimTypes.PlayerId.P1


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	# 100% opaque parchment cover — zero board bleed-through
	var bg := ColorRect.new()
	bg.color = SurveyPalette.PAPER_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var textured := SurveyUI.make_paper_backdrop(false)
	add_child(textured)

	_content_margin = MarginContainer.new()
	_content_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_margin.add_theme_constant_override("margin_left", 60)
	_content_margin.add_theme_constant_override("margin_right", 60)
	_content_margin.add_theme_constant_override("margin_top", 80)
	_content_margin.add_theme_constant_override("margin_bottom", 80)
	add_child(_content_margin)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 30)
	_content_margin.add_child(v)

	var seal := FolioSeal.new()
	seal.custom_minimum_size = Vector2(180, 180)
	seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(seal)

	v.add_child(SurveyUI.make_label("SURVEY FOLIO SEALED", 46, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER))

	_subtitle_lbl = SurveyUI.make_label("Round 1 · Actions Locked", 28, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true)
	v.add_child(_subtitle_lbl)

	v.add_child(SurveyUI.make_label("Pass the device to:", 24, SurveyPalette.INK_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	_badge_panel = PanelContainer.new()
	_badge_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_badge_panel)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	_badge_panel.add_child(bv)

	_badge_glyph = SurveyUI.make_label("○", 64, SurveyPalette.P2_COLOR, HORIZONTAL_ALIGNMENT_CENTER)
	bv.add_child(_badge_glyph)
	_badge_name = SurveyUI.make_label("INDIGO — Player 2", 34, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
	bv.add_child(_badge_name)

	var note := SurveyUI.make_label("Board and queued edits stay hidden until you confirm.", 22, SurveyPalette.INK_MUTED, HORIZONTAL_ALIGNMENT_CENTER, true)
	v.add_child(note)

	_confirm_btn = SurveyUI.make_button("I am Player 2 [▸]", SurveyPalette.P2_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P2_DARK, 34, 124.0)
	_confirm_btn.custom_minimum_size = Vector2(0, 124)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	v.add_child(_confirm_btn)

	set_process(false)


func apply_safe_area(top_px: float, bottom_px: float) -> void:
	_content_margin.add_theme_constant_override("margin_top", int(80.0 + top_px))
	_content_margin.add_theme_constant_override("margin_bottom", int(80.0 + bottom_px))


func show_for_player(player: int, subtitle: String) -> void:
	_target_player = player
	_subtitle_lbl.text = subtitle
	var p_col: Color = SurveyPalette.player_color(player)
	var p_light: Color = SurveyPalette.player_light(player)
	var p_dark: Color = SurveyPalette.P1_DARK if player == SimTypes.PlayerId.P1 else SurveyPalette.P2_DARK
	_badge_panel.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(p_light, p_col, 4, 18, 48, 28))
	_badge_glyph.text = SurveyPalette.player_glyph(player)
	_badge_glyph.add_theme_color_override("font_color", p_col)
	_badge_name.text = "%s — %s" % [SurveyPalette.player_label(player), SurveyPalette.player_name(player)]
	_confirm_btn.text = "I am %s  ▸" % SurveyPalette.player_name(player)
	SurveyPalette.style_button(_confirm_btn, p_col, SurveyPalette.PAPER_PANEL, p_dark, 34, 16, 3)

	_guard_remaining = GUARD_DURATION
	_confirm_btn.disabled = true
	visible = true
	set_process(true)


func hide_curtain() -> void:
	visible = false
	_guard_remaining = 0.0
	set_process(false)


func is_guard_active() -> bool:
	return _guard_remaining > 0.0


func _process(delta: float) -> void:
	if _guard_remaining > 0.0:
		_guard_remaining = maxf(0.0, _guard_remaining - delta)
		if _guard_remaining <= 0.0:
			_confirm_btn.disabled = false
			set_process(false)


func _on_confirm_pressed() -> void:
	if _guard_remaining > 0.0:
		return
	hide_curtain()
	confirmed.emit()


class FolioSeal:
	extends Control

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.42
		draw_circle(c, r, SurveyPalette.BUND_COLOR)
		draw_arc(c, r, 0.0, TAU, 36, SurveyPalette.INK, 4.0, true)
		draw_arc(c, r - 12.0, 0.0, TAU, 36, SurveyPalette.PAPER_PANEL.darkened(0.1), 2.2, true)
		# Closed folio clasp icon
		var box := Rect2(c.x - 24, c.y - 6, 48, 34)
		draw_rect(box, SurveyPalette.PAPER_PANEL, true)
		draw_rect(box, SurveyPalette.INK, false, 3.0)
		draw_arc(c + Vector2(0, -6), 16.0, PI, TAU, 16, SurveyPalette.PAPER_PANEL, 6.0, true)
		draw_circle(c + Vector2(0, 11), 5.0, SurveyPalette.INK)
