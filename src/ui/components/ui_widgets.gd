class_name SurveyUI
extends RefCounted
## Small reusable UI widget builders for Monsoon Lines' survey-map parchment aesthetic.


static func make_label(
	text: String,
	font_size: int = 28,
	color: Color = SurveyPalette.INK,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	autowrap: bool = false
) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if autowrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl


static func make_button(
	text: String,
	bg: Color = SurveyPalette.PAPER_PANEL,
	fg: Color = SurveyPalette.INK,
	border: Color = SurveyPalette.INK_SOFT,
	font_size: int = 30,
	min_height: float = 96.0
) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, min_height)
	SurveyPalette.style_button(btn, bg, fg, border, font_size)
	return btn


static func make_paper_backdrop(animate_drift: bool = false) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = SurveyPalette.PAPER_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader: Shader = load("res://src/view/tile_shader.gdshader")
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("time_drift", 1.0 if animate_drift else 0.0)
		bg.material = mat
	return bg


static func make_player_chip(player: int, score_text: String = "", compact: bool = true) -> PanelContainer:
	var pc := PanelContainer.new()
	var p_col: Color = SurveyPalette.player_color(player)
	var bg: Color = SurveyPalette.player_light(player)
	pc.add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(bg, p_col, 3, 12, 12 if compact else 20, 8 if compact else 14))
	var lbl := make_label(
		"%s %s" % [SurveyPalette.player_glyph(player), score_text],
		28 if compact else 34,
		SurveyPalette.INK,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	lbl.name = "Label"
	pc.add_child(lbl)
	return pc


class HatchedBanner:
	extends Control
	var banner_text: String = "PREVIEW — YOUR MOVES ONLY (Opponent hidden)"
	var bg_col: Color = SurveyPalette.PREVIEW_BANNER_BG
	var stripe_col: Color = SurveyPalette.PREVIEW_BANNER_STRIPE
	var text_col: Color = SurveyPalette.PAPER_PANEL

	func _init() -> void:
		custom_minimum_size = Vector2(0, 62)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), bg_col, true)
		var step: float = 28.0
		var x: float = -size.y
		while x < size.x + size.y:
			var poly := PackedVector2Array([
				Vector2(x, size.y),
				Vector2(x + 12.0, size.y),
				Vector2(x + 12.0 + size.y, 0.0),
				Vector2(x + size.y, 0.0),
			])
			draw_colored_polygon(poly, stripe_col)
			x += step
		draw_line(Vector2(0, size.y - 2.0), Vector2(size.x, size.y - 2.0), SurveyPalette.INK, 2.5)
		var font: Font = ThemeDB.fallback_font
		var fsize: int = 23
		var ty: float = size.y * 0.5 + font.get_ascent(fsize) * 0.34
		draw_string(font, Vector2(12, ty), banner_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 24.0, fsize, text_col)


class InkCompassSpinner:
	extends Control
	var angle_rad: float = 0.0
	var active: bool = false:
		set(v):
			active = v
			visible = v
			set_process(v)

	func _init() -> void:
		custom_minimum_size = Vector2(44, 44)
		visible = false
		set_process(false)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		angle_rad = fmod(angle_rad + delta * 3.2, TAU)
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.44
		draw_circle(c, r, SurveyPalette.PAPER_PANEL)
		draw_arc(c, r, 0.0, TAU, 24, SurveyPalette.P2_COLOR, 2.4, true)
		var dir := Vector2(cos(angle_rad), sin(angle_rad))
		var perp := Vector2(-dir.y, dir.x)
		var north := PackedVector2Array([c + dir * (r * 0.82), c + perp * (r * 0.2), c - perp * (r * 0.2)])
		var south := PackedVector2Array([c - dir * (r * 0.82), c + perp * (r * 0.2), c - perp * (r * 0.2)])
		draw_colored_polygon(north, SurveyPalette.P2_COLOR)
		draw_colored_polygon(south, SurveyPalette.PAPER_EDGE)
		draw_circle(c, 3.0, SurveyPalette.INK)


class TitleContourArt:
	extends Control
	var _t: float = 0.0

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 1.0 or h <= 1.0:
			return
		var contour_col := Color("#5A4B3C2B")
		var accent_col := Color("#2A7FA824")
		# Flowing nested topographic wave rings on the title backdrop
		var centers: Array[Vector2] = [
			Vector2(w * 0.16, h * 0.22),
			Vector2(w * 0.86, h * 0.78),
		]
		for c_idx: int in range(centers.size()):
			var center: Vector2 = centers[c_idx]
			for ring: int in range(1, 9):
				var pts := PackedVector2Array()
				var base_r: float = ring * 68.0
				var steps: int = 44
				for s: int in range(steps + 1):
					var ang: float = float(s) / float(steps) * TAU
					var wobble: float = sin(ang * 3.0 + _t * 0.35 + ring * 0.6 + c_idx) * 14.0
					wobble += cos(ang * 2.0 - _t * 0.25 + ring * 0.4) * 9.0
					var rr: float = base_r + wobble
					pts.append(center + Vector2(cos(ang) * rr * 1.15, sin(ang) * rr * 0.86))
				draw_polyline(pts, contour_col if ring % 2 == 1 else accent_col, 1.8 if ring % 3 == 0 else 1.2, true)
		# Delicate north-arrow compass cross in top-left corner
		var nc := Vector2(w * 0.12, h * 0.08)
		draw_line(nc - Vector2(22, 0), nc + Vector2(22, 0), Color("#5A4B3C44"), 1.6)
		draw_line(nc - Vector2(0, 22), nc + Vector2(0, 22), Color("#5A4B3C44"), 1.6)
		draw_arc(nc, 16.0, 0.0, TAU, 24, Color("#5A4B3C44"), 1.4, true)
