class_name RulesModal
extends Control
## Visual 1-page Rules Pocket Card explaining Flow (diff >= 2), Fields (0/1-2/3+),
## Erosion (3+ outflow -> -1), and Bund Break (2 rounds adj 3+ water -> -2).

signal closed()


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
	card.custom_minimum_size = Vector2(960, 0)
	card.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK, 4, 20, 32, 28))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	card.add_child(v)

	v.add_child(SurveyUI.make_label("FIELD SURVEYOR'S POCKET CARD", 36, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(SurveyUI.make_label("Each round, secretly pick 3 soil tiles to DIG (−1) or RAISE (+1). Moves resolve together before monsoon rain falls.", 22, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true))

	v.add_child(_make_rule_row("flow", "1. Water Flow  (Surface Δ ≥ 2)", "Water slides downhill to the lowest neighbor when (height + water) is at least 2 higher. Outflows drain water off the map."))
	v.add_child(_make_rule_row("fields", "2. Paddy Fields  (0 · 1–2 · 3+)", "Dry (0): crop slips −1. Ideal (1–2): drinks 1 water, grows +1 (3 = Harvest!). Flood (3+): drowns crop to 0, water stays."))
	v.add_child(_make_rule_row("erosion", "3. Channel Erosion  (3+ Outflow)", "Any soil tile that passes 3 or more water units in one round carves down −1 height permanently. Fields never erode."))
	v.add_child(_make_rule_row("bund", "4. Bund Break  (2 Rounds Adj 3+)", "A raised soil wall (height > base) cracks next to 3+ water (1/2). Next wet round it collapses −2 height! Raise won't clear crack."))

	var win_note := PanelContainer.new()
	win_note.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_BG, SurveyPalette.INK_SOFT, 2, 12, 18, 12))
	win_note.add_child(SurveyUI.make_label("Victory: First to 8 Harvests (or after Round 15). Tie-break: Exact harvests → Standing crops → Watered fields → Draw.", 21, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER, true))
	v.add_child(win_note)

	var close_btn := SurveyUI.make_button("Close Card", SurveyPalette.P2_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P2_DARK, 30, 102.0)
	close_btn.pressed.connect(func() -> void: closed.emit())
	v.add_child(close_btn)


func _make_rule_row(diagram_kind: String, heading: String, body: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_BG, SurveyPalette.PAPER_EDGE, 2, 14, 16, 14))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	pc.add_child(h)

	var diag := RuleDiagram.new(diagram_kind)
	diag.custom_minimum_size = Vector2(180, 126)
	h.add_child(diag)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 4)
	h.add_child(tv)

	tv.add_child(SurveyUI.make_label(heading, 26, SurveyPalette.INK))
	tv.add_child(SurveyUI.make_label(body, 21, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_LEFT, true))
	return pc


class RuleDiagram:
	extends Control
	var kind: String = "flow"

	func _init(p_kind: String) -> void:
		kind = p_kind

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		draw_rect(Rect2(Vector2.ZERO, size), SurveyPalette.PAPER_PANEL, true)
		draw_rect(Rect2(Vector2.ZERO, size), SurveyPalette.INK_SOFT, false, 1.8)
		match kind:
			"flow":
				# Left tall tile (h2 + w2 = S4) -> arrow -> right low tile (h1 = S1)
				draw_rect(Rect2(16, 26, 62, 66), SurveyPalette.elev_color(3), true)
				draw_rect(Rect2(20, 44, 54, 44), SurveyPalette.WATER_2, true)
				draw_string(font, Vector2(16, 22), "S=4", HORIZONTAL_ALIGNMENT_CENTER, 62, 15, SurveyPalette.INK)
				draw_string(font, Vector2(20, 74), "w:2", HORIZONTAL_ALIGNMENT_CENTER, 54, 15, SurveyPalette.PAPER_PANEL)
				draw_line(Vector2(82, 59), Vector2(102, 59), SurveyPalette.WATER_DEEP, 4.0)
				draw_colored_polygon(PackedVector2Array([Vector2(98, 49), Vector2(114, 59), Vector2(98, 69)]), SurveyPalette.WATER_DEEP)
				draw_rect(Rect2(116, 54, 48, 38), SurveyPalette.elev_color(1), true)
				draw_string(font, Vector2(116, 48), "S=1", HORIZONTAL_ALIGNMENT_CENTER, 48, 15, SurveyPalette.INK)
				draw_string(font, Vector2(0, 114), "Δ=3 ≥ 2 → FLOW", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, SurveyPalette.WATER_DEEP)
			"fields":
				for i: int in range(3):
					var rx: float = 12.0 + i * 54.0
					var col: Color = SurveyPalette.AMBER_BG if i == 0 else (Color("#E3F0D8") if i == 1 else SurveyPalette.DANGER_BG)
					var lbl: String = "0" if i == 0 else ("1–2" if i == 1 else "3+")
					var sub: String = "−1" if i == 0 else ("+1↑" if i == 1 else "×0")
					var fc: Color = SurveyPalette.BUND_COLOR if i == 0 else (SurveyPalette.CROP_DARK if i == 1 else SurveyPalette.DANGER_RED)
					draw_rect(Rect2(rx, 18, 46, 62), col, true)
					draw_rect(Rect2(rx, 18, 46, 62), fc, false, 2.2)
					draw_string(font, Vector2(rx, 46), lbl, HORIZONTAL_ALIGNMENT_CENTER, 46, 17, fc)
					draw_string(font, Vector2(rx, 70), sub, HORIZONTAL_ALIGNMENT_CENTER, 46, 18, fc)
				draw_string(font, Vector2(0, 112), "DRY · GROW · FLOOD", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, SurveyPalette.INK_SOFT)
			"erosion":
				draw_rect(Rect2(34, 24, 112, 54), SurveyPalette.elev_color(2), true)
				draw_rect(Rect2(34, 24, 112, 54), SurveyPalette.WATER_2, true)
				draw_string(font, Vector2(34, 58), "OUT ≥ 3", HORIZONTAL_ALIGNMENT_CENTER, 112, 18, SurveyPalette.PAPER_PANEL)
				draw_line(Vector2(90, 82), Vector2(90, 96), SurveyPalette.DANGER_RED, 4.0)
				draw_string(font, Vector2(0, 114), "SOIL HEIGHT −1", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, SurveyPalette.DANGER_RED)
			"bund":
				var r_box := Rect2(20, 20, 62, 68)
				draw_rect(r_box, SurveyPalette.WATER_3, true)
				draw_string(font, Vector2(20, 60), "3+!", HORIZONTAL_ALIGNMENT_CENTER, 62, 20, SurveyPalette.PAPER_PANEL)
				var b_box := Rect2(94, 20, 66, 68)
				draw_rect(b_box, SurveyPalette.elev_color(3), true)
				ContourRenderer.draw_bund_overlay(self, b_box, 1, 0.4, font)
				draw_string(font, Vector2(0, 113), "2 ROUNDS → −2", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, SurveyPalette.BUND_COLOR)
