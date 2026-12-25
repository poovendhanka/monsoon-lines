class_name TitleScreen
extends Control
## Survey-map title screen with animated topographic contour rings, emblem,
## Continue Match (conditional), Solo vs AI, Pass & Play, Tutorial (x/4), Settings & Rules.

signal continue_requested()
signal solo_requested()
signal pass_play_requested()
signal tutorial_requested()
signal settings_requested()
signal rules_requested()

var _continue_btn: Button = null
var _tutorial_btn: Button = null
var _content_margin: MarginContainer = null


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(SurveyUI.make_paper_backdrop(true))
	add_child(SurveyUI.TitleContourArt.new())

	_content_margin = MarginContainer.new()
	_content_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_margin.add_theme_constant_override("margin_left", 52)
	_content_margin.add_theme_constant_override("margin_right", 52)
	_content_margin.add_theme_constant_override("margin_top", 44)
	_content_margin.add_theme_constant_override("margin_bottom", 42)
	add_child(_content_margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 24)
	_content_margin.add_child(root_v)

	# Top utility bar (Settings & Rules pocket card)
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 14)
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	root_v.add_child(top_bar)

	var rules_btn := SurveyUI.make_button("Rules Card", SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.INK_SOFT, 24, 96.0)
	rules_btn.custom_minimum_size = Vector2(180, 96)
	rules_btn.pressed.connect(func() -> void: rules_requested.emit())
	top_bar.add_child(rules_btn)

	var settings_btn := SurveyUI.make_button("Settings", SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.INK_SOFT, 24, 96.0)
	settings_btn.custom_minimum_size = Vector2(160, 96)
	settings_btn.pressed.connect(func() -> void: settings_requested.emit())
	top_bar.add_child(settings_btn)

	var spacer_top := Control.new()
	spacer_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer_top.size_flags_stretch_ratio = 0.8
	root_v.add_child(spacer_top)

	# Survey emblem + Title block
	var emblem := TitleEmblem.new()
	emblem.custom_minimum_size = Vector2(220, 220)
	emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root_v.add_child(emblem)

	var title_lbl := SurveyUI.make_label("MONSOON LINES", 68, SurveyPalette.INK, HORIZONTAL_ALIGNMENT_CENTER)
	root_v.add_child(title_lbl)

	var sub_lbl := SurveyUI.make_label("Carve ridges. Guide the rain. Hold the bunds.", 28, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true)
	root_v.add_child(sub_lbl)

	var legend_row := HBoxContainer.new()
	legend_row.alignment = BoxContainer.ALIGNMENT_CENTER
	legend_row.add_theme_constant_override("separation", 20)
	root_v.add_child(legend_row)
	legend_row.add_child(SurveyUI.make_player_chip(SimTypes.PlayerId.P2, "INDIGO", true))
	legend_row.add_child(SurveyUI.make_label("vs", 24, SurveyPalette.INK_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	legend_row.add_child(SurveyUI.make_player_chip(SimTypes.PlayerId.P1, "TERRACOTTA", true))

	var spacer_mid := Control.new()
	spacer_mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer_mid.size_flags_stretch_ratio = 0.9
	root_v.add_child(spacer_mid)

	# Main action stack
	var btn_stack := VBoxContainer.new()
	btn_stack.add_theme_constant_override("separation", 18)
	root_v.add_child(btn_stack)

	_continue_btn = SurveyUI.make_button("Continue Match · R1", Color("#E6F0DA"), SurveyPalette.CROP_DARK, SurveyPalette.CROP_GREEN, 34, 112.0)
	_continue_btn.visible = false
	_continue_btn.pressed.connect(func() -> void: continue_requested.emit())
	btn_stack.add_child(_continue_btn)

	var solo_btn := SurveyUI.make_button("Solo vs AI", SurveyPalette.P1_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P1_DARK, 36, 118.0)
	solo_btn.pressed.connect(func() -> void: solo_requested.emit())
	btn_stack.add_child(solo_btn)

	var pnp_btn := SurveyUI.make_button("Pass & Play", SurveyPalette.P2_COLOR, SurveyPalette.PAPER_PANEL, SurveyPalette.P2_DARK, 36, 118.0)
	pnp_btn.pressed.connect(func() -> void: pass_play_requested.emit())
	btn_stack.add_child(pnp_btn)

	_tutorial_btn = SurveyUI.make_button("Tutorial (0/4)", SurveyPalette.PAPER_PANEL, SurveyPalette.INK, SurveyPalette.INK_SOFT, 32, 108.0)
	_tutorial_btn.pressed.connect(func() -> void: tutorial_requested.emit())
	btn_stack.add_child(_tutorial_btn)

	var spacer_bot := Control.new()
	spacer_bot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer_bot.size_flags_stretch_ratio = 0.7
	root_v.add_child(spacer_bot)

	var footer := SurveyUI.make_label("Offline · No Ads · Two Farmers, One Valley", 23, SurveyPalette.INK_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	root_v.add_child(footer)


func apply_safe_area(top_px: float, bottom_px: float) -> void:
	_content_margin.add_theme_constant_override("margin_top", int(44.0 + top_px))
	_content_margin.add_theme_constant_override("margin_bottom", int(42.0 + bottom_px))


func refresh(has_continue: bool, continue_round: int, tut_done: int, tut_total: int) -> void:
	_continue_btn.visible = has_continue
	if has_continue:
		_continue_btn.text = "Continue Match · R%d" % maxi(1, continue_round)
	_tutorial_btn.text = "Tutorial (%d/%d)" % [tut_done, maxi(1, tut_total)]


class TitleEmblem:
	extends Control

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.44
		# Warm folio seal circle
		draw_circle(c, r, SurveyPalette.PAPER_PANEL)
		draw_arc(c, r, 0.0, TAU, 48, SurveyPalette.INK, 4.0, true)
		draw_arc(c, r - 10.0, 0.0, TAU, 48, SurveyPalette.INK_SOFT, 1.8, true)

		# Three stepped contour terraces inside emblem
		var band_cols: Array[Color] = [
			SurveyPalette.elev_color(4),
			SurveyPalette.elev_color(2),
			SurveyPalette.elev_color(0),
		]
		for k: int in range(3):
			var br: float = r * (0.76 - 0.16 * float(k))
			var y_off: float = -16.0 + 18.0 * float(k)
			draw_arc(c + Vector2(0, y_off), br, PI * 0.08, PI * 0.92, 28, SurveyPalette.INK_SOFT, 2.2, true)
			var poly := PackedVector2Array()
			for s: int in range(17):
				var u: float = float(s) / 16.0
				var x: float = c.x + lerpf(-br * 0.9, br * 0.9, u)
				var y: float = c.y + y_off + sin(u * PI) * br * 0.42
				poly.append(Vector2(x, y))
			draw_polyline(poly, band_cols[k].darkened(0.35), 2.8, true)

		# Monsoon river ribbon curving smoothly between terracotta diamond and indigo circle
		var p0 := c + Vector2(-4, -r * 0.72)
		var p1 := c + Vector2(-34, -r * 0.28)
		var p2 := c + Vector2(34, r * 0.22)
		var p3 := c + Vector2(-4, r * 0.72)
		var river := PackedVector2Array()
		for s: int in range(25):
			var u: float = float(s) / 24.0
			var mu: float = 1.0 - u
			var pt: Vector2 = p0 * (mu * mu * mu) + p1 * (3.0 * mu * mu * u) + p2 * (3.0 * mu * u * u) + p3 * (u * u * u)
			river.append(pt)
		draw_polyline(river, SurveyPalette.WATER_SOLID, 13.0, true)
		draw_polyline(river, SurveyPalette.WATER_WAVE, 2.8, true)

		# Top-left Indigo circle glyph, bottom-right Terracotta diamond glyph
		draw_circle(c + Vector2(-r * 0.38, -r * 0.30), 14.0, SurveyPalette.P2_COLOR)
		draw_circle(c + Vector2(-r * 0.38, -r * 0.30), 7.0, SurveyPalette.PAPER_PANEL)
		var dc := c + Vector2(r * 0.38, r * 0.30)
		var diamond := PackedVector2Array([dc + Vector2(0, -16), dc + Vector2(16, 0), dc + Vector2(0, 16), dc + Vector2(-16, 0)])
		draw_colored_polygon(diamond, SurveyPalette.P1_COLOR)
		var inner_d := PackedVector2Array([dc + Vector2(0, -8), dc + Vector2(8, 0), dc + Vector2(0, 8), dc + Vector2(-8, 0)])
		draw_colored_polygon(inner_d, SurveyPalette.PAPER_PANEL)
