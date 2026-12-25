class_name ContourRenderer
extends RefCounted
## Pure 2D CanvasItem drawing helpers for hand-drawn survey contour lines,
## rock crosshatching, carved outflow arrows, and structural bund borders/cracks.


## Draws stepped topographic contour ink rings wherever orthogonal/diagonal neighbors differ in elevation.
static func draw_contours(
	ci: CanvasItem,
	origin: Vector2,
	tile_size: float,
	width: int,
	grid_h: int,
	heights: PackedByteArray,
	tile_types: PackedByteArray
) -> void:
	var ink_major := Color("#5A4B3CE0")
	var ink_minor := Color("#5A4B3C80")
	var shadow_col := Color("#2B241E22")

	for r: int in range(grid_h):
		for c: int in range(width):
			var idx: int = r * width + c
			var h_val: int = int(heights[idx])
			var x0: float = origin.x + c * tile_size
			var y0: float = origin.y + r * tile_size
			var x1: float = x0 + tile_size
			var y1: float = y0 + tile_size
			var rad: float = clampf(tile_size * 0.14, 4.0, 18.0)

			# Subtle terrace drop shadow on lower side of cliffs
			var h_n: int = int(heights[(r - 1) * width + c]) if r > 0 else h_val
			var h_s: int = int(heights[(r + 1) * width + c]) if r < grid_h - 1 else h_val
			var h_w: int = int(heights[r * width + (c - 1)]) if c > 0 else h_val
			var h_e: int = int(heights[r * width + (c + 1)]) if c < width - 1 else h_val

			if h_n > h_val:
				var d: int = h_n - h_val
				ci.draw_rect(Rect2(x0, y0, tile_size, clampf(tile_size * 0.08 * minf(d, 2), 4.0, 14.0)), shadow_col)
			if h_w > h_val:
				var dw: int = h_w - h_val
				ci.draw_rect(Rect2(x0, y0, clampf(tile_size * 0.06 * minf(dw, 2), 3.0, 10.0), tile_size), Color(0.17, 0.14, 0.11, 0.08))

			# Draw stepped contour ink strokes along edges separating different elevations.
			# Each elevation step draws extra inset ring lines for a rich topographic map feel.
			if r > 0 and h_val > h_n:
				var diff_n: int = h_val - h_n
				var lw_n: float = clampf(tile_size * 0.022, 1.5, 3.0)
				_draw_edge_contour(ci, Vector2(x0, y0 + 2.0), Vector2(x1, y0 + 2.0), Vector2(0, 1), diff_n, lw_n, ink_major, ink_minor, tile_size)
			if r < grid_h - 1 and h_val > h_s:
				var diff_s: int = h_val - h_s
				var lw_s: float = clampf(tile_size * 0.024, 1.8, 3.2)
				_draw_edge_contour(ci, Vector2(x0, y1 - 2.0), Vector2(x1, y1 - 2.0), Vector2(0, -1), diff_s, lw_s, ink_major, ink_minor, tile_size)
			if c > 0 and h_val > h_w:
				var diff_w: int = h_val - h_w
				var lw_w: float = clampf(tile_size * 0.022, 1.5, 3.0)
				_draw_edge_contour(ci, Vector2(x0 + 2.0, y0), Vector2(x0 + 2.0, y1), Vector2(1, 0), diff_w, lw_w, ink_major, ink_minor, tile_size)
			if c < width - 1 and h_val > h_e:
				var diff_e: int = h_val - h_e
				var lw_e: float = clampf(tile_size * 0.024, 1.8, 3.2)
				_draw_edge_contour(ci, Vector2(x1 - 2.0, y0), Vector2(x1 - 2.0, y1), Vector2(-1, 0), diff_e, lw_e, ink_major, ink_minor, tile_size)

			# Rounded corner ticks where two higher edges meet to soften the boxy grid into survey contours.
			if tile_types[idx] != SimTypes.TileType.ROCK:
				if r > 0 and c > 0 and h_val > h_n and h_val > h_w:
					ci.draw_arc(Vector2(x0 + rad, y0 + rad), rad - 2.0, PI, PI * 1.5, 6, ink_minor, 1.4, true)
				if r > 0 and c < width - 1 and h_val > h_n and h_val > h_e:
					ci.draw_arc(Vector2(x1 - rad, y0 + rad), rad - 2.0, PI * 1.5, TAU, 6, ink_minor, 1.4, true)
				if r < grid_h - 1 and c > 0 and h_val > h_s and h_val > h_w:
					ci.draw_arc(Vector2(x0 + rad, y1 - rad), rad - 2.0, PI * 0.5, PI, 6, ink_minor, 1.4, true)
				if r < grid_h - 1 and c < width - 1 and h_val > h_s and h_val > h_e:
					ci.draw_arc(Vector2(x1 - rad, y1 - rad), rad - 2.0, 0.0, PI * 0.5, 6, ink_minor, 1.4, true)


static func _draw_edge_contour(
	ci: CanvasItem,
	a: Vector2,
	b: Vector2,
	inward: Vector2,
	diff: int,
	line_w: float,
	ink_major: Color,
	ink_minor: Color,
	tile_size: float
) -> void:
	ci.draw_line(a, b, ink_major, line_w, true)
	var extra_rings: int = mini(diff - 1, 3)
	var step_px: float = clampf(tile_size * 0.055, 4.0, 7.5)
	for k: int in range(1, extra_rings + 1):
		var offset: Vector2 = inward * (step_px * k)
		var inset_dir: Vector2 = (b - a).normalized() * (step_px * 0.45 * k)
		ci.draw_line(a + offset + inset_dir, b + offset - inset_dir, ink_minor, maxf(1.0, line_w * 0.62), true)


static func draw_rock_tile(ci: CanvasItem, rect: Rect2) -> void:
	var pad: float = rect.size.x * 0.05
	var inner := rect.grow(-pad)
	ci.draw_rect(inner, SurveyPalette.ROCK_BASE, true)
	# Subtle bevel highlight
	ci.draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.16)), SurveyPalette.ROCK_LIGHT.lightened(0.08), true)
	ci.draw_rect(Rect2(inner.position + Vector2(0, inner.size.y * 0.84), Vector2(inner.size.x, inner.size.y * 0.16)), SurveyPalette.ROCK_DARK, true)

	# Diagonal survey crosshatching clipped cleanly inside `inner`
	var spacing: float = maxf(8.0, inner.size.x * 0.16)
	var hatch_col := Color("#2B241E55")
	var w: float = inner.size.x
	var h: float = inner.size.y
	var d: float = -h
	while d <= w + h:
		var pts: PackedVector2Array = _clip_diag_line(inner.position, w, h, d)
		if pts.size() == 2:
			ci.draw_line(pts[0], pts[1], hatch_col, 1.5, true)
		d += spacing

	# Peaked ridge contour chevrons
	var cx: float = inner.get_center().x
	var cy: float = inner.get_center().y
	var cw: float = inner.size.x * 0.28
	var ch: float = inner.size.y * 0.18
	var chevron := PackedVector2Array([
		Vector2(cx - cw, cy + ch * 0.6),
		Vector2(cx, cy - ch * 0.9),
		Vector2(cx + cw, cy + ch * 0.6),
	])
	ci.draw_polyline(chevron, SurveyPalette.PAPER_BG.darkened(0.06), maxf(2.0, inner.size.x * 0.032), true)
	var chevron2 := PackedVector2Array([
		Vector2(cx - cw * 0.62, cy + ch * 1.15),
		Vector2(cx, cy + ch * 0.25),
		Vector2(cx + cw * 0.62, cy + ch * 1.15),
	])
	ci.draw_polyline(chevron2, Color("#EFE6D288"), maxf(1.4, inner.size.x * 0.02), true)
	ci.draw_rect(inner, SurveyPalette.ROCK_DARK, false, maxf(1.6, rect.size.x * 0.022))


static func _clip_diag_line(pos: Vector2, w: float, h: float, d: float) -> PackedVector2Array:
	# Line equation: y = x - d in local [0..w] x [0..h]
	var pts: Array[Vector2] = []
	var y_at_0: float = -d
	if y_at_0 >= 0.0 and y_at_0 <= h:
		pts.append(pos + Vector2(0.0, y_at_0))
	var y_at_w: float = w - d
	if y_at_w >= 0.0 and y_at_w <= h:
		pts.append(pos + Vector2(w, y_at_w))
	var x_at_0: float = d
	if x_at_0 > 0.0 and x_at_0 < w:
		pts.append(pos + Vector2(x_at_0, 0.0))
	var x_at_h: float = h + d
	if x_at_h > 0.0 and x_at_h < w:
		pts.append(pos + Vector2(x_at_h, h))
	if pts.size() >= 2:
		return PackedVector2Array([pts[0], pts[1]])
	return PackedVector2Array()


static func draw_outflow_marker(ci: CanvasItem, rect: Rect2, r: int, c: int, width: int, grid_h: int) -> void:
	var inset := rect.grow(-rect.size.x * 0.06)
	var col := SurveyPalette.OUTFLOW_COLOR
	var bg := Color("#2C6E8526")
	ci.draw_rect(inset, bg, true)

	# Determine outward drainage direction toward closest border edge.
	var dir := Vector2(0, 1)
	if r == 0 and c == width - 1:
		dir = Vector2(0, -1)
	elif r == grid_h - 1 and c == 0:
		dir = Vector2(0, 1)
	elif r == 0:
		dir = Vector2(0, -1)
	elif r == grid_h - 1:
		dir = Vector2(0, 1)
	elif c == 0:
		dir = Vector2(-1, 0)
	elif c == width - 1:
		dir = Vector2(1, 0)

	var perp := Vector2(-dir.y, dir.x)
	var center := inset.get_center()
	var s: float = inset.size.x

	# Three parallel sluice channel bars + notched outflow chevron arrow
	for off_mul: float in [-0.14, 0.0, 0.14]:
		var p_start: Vector2 = center - dir * (s * 0.24) + perp * (s * off_mul)
		var p_end: Vector2 = center + dir * (s * 0.08) + perp * (s * off_mul)
		ci.draw_line(p_start, p_end, col, maxf(2.0, s * 0.032), true)

	var tip: Vector2 = center + dir * (s * 0.42)
	var base: Vector2 = center + dir * (s * 0.12)
	var arrow := PackedVector2Array([
		base - perp * (s * 0.24),
		tip,
		base + perp * (s * 0.24),
	])
	ci.draw_colored_polygon(arrow, col)
	ci.draw_rect(inset, col, false, maxf(1.8, s * 0.025))


static func draw_dashed_rect(ci: CanvasItem, rect: Rect2, col: Color, width: float = 2.5, dash: float = 10.0, gap: float = 7.0) -> void:
	var tl := rect.position
	var tr := Vector2(rect.end.x, rect.position.y)
	var br := rect.end
	var bl := Vector2(rect.position.x, rect.end.y)
	draw_dashed_segment(ci, tl, tr, col, width, dash, gap)
	draw_dashed_segment(ci, tr, br, col, width, dash, gap)
	draw_dashed_segment(ci, br, bl, col, width, dash, gap)
	draw_dashed_segment(ci, bl, tl, col, width, dash, gap)


static func draw_dashed_segment(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, width: float = 2.5, dash: float = 10.0, gap: float = 7.0) -> void:
	var vec: Vector2 = b - a
	var total: float = vec.length()
	if total <= 0.01:
		return
	var dir: Vector2 = vec / total
	var pos: float = 0.0
	while pos < total:
		var seg_end: float = minf(pos + dash, total)
		ci.draw_line(a + dir * pos, a + dir * seg_end, col, width, true)
		pos += dash + gap


static func draw_bund_overlay(
	ci: CanvasItem,
	rect: Rect2,
	pressure: int,
	pulse_t: float,
	font: Font
) -> void:
	var pad: float = maxf(3.0, rect.size.x * 0.045)
	var border_rect := rect.grow(-pad)
	var dash_len: float = maxf(6.0, rect.size.x * 0.1)
	var gap_len: float = maxf(4.0, rect.size.x * 0.065)
	var stroke_w: float = maxf(2.4, rect.size.x * 0.036)
	draw_dashed_rect(ci, border_rect, SurveyPalette.BUND_COLOR, stroke_w, dash_len, gap_len)

	# Small embankment notch corner ticks
	var tick: float = maxf(5.0, rect.size.x * 0.08)
	var corner_col := SurveyPalette.BUND_COLOR.darkened(0.2)
	ci.draw_line(border_rect.position, border_rect.position + Vector2(tick, tick), corner_col, stroke_w * 0.7, true)
	ci.draw_line(Vector2(border_rect.end.x, border_rect.position.y), Vector2(border_rect.end.x - tick, border_rect.position.y + tick), corner_col, stroke_w * 0.7, true)

	if pressure >= 1:
		var alpha: float = 0.65 + 0.35 * sin(pulse_t * 6.5)
		var amber := Color(SurveyPalette.AMBER_WARN.r, SurveyPalette.AMBER_WARN.g, SurveyPalette.AMBER_WARN.b, alpha)
		var crack_dark := Color(0.17, 0.11, 0.06, alpha)
		var cx: float = rect.get_center().x
		var cy: float = rect.get_center().y
		var s: float = rect.size.x
		var zigzag := PackedVector2Array([
			Vector2(cx - s * 0.28, cy - s * 0.20),
			Vector2(cx - s * 0.08, cy - s * 0.02),
			Vector2(cx - s * 0.16, cy + s * 0.08),
			Vector2(cx + s * 0.10, cy + s * 0.02),
			Vector2(cx + s * 0.24, cy + s * 0.22),
		])
		ci.draw_polyline(zigzag, crack_dark, maxf(4.5, s * 0.06), true)
		ci.draw_polyline(zigzag, amber, maxf(2.4, s * 0.032), true)

		# 1/2 warning pill badge in bottom-left
		var badge_w: float = maxf(34.0, s * 0.36)
		var badge_h: float = maxf(20.0, s * 0.21)
		var badge_rect := Rect2(rect.position.x + pad + 2.0, rect.end.y - pad - badge_h - 2.0, badge_w, badge_h)
		ci.draw_rect(badge_rect, SurveyPalette.AMBER_BG, true)
		ci.draw_rect(badge_rect, SurveyPalette.AMBER_WARN, false, 2.0)
		var fsize: int = maxi(12, int(round(s * 0.145)))
		var text_pos := Vector2(badge_rect.position.x, badge_rect.position.y + badge_rect.size.y * 0.78)
		ci.draw_string(font, text_pos, "%d/2" % pressure, HORIZONTAL_ALIGNMENT_CENTER, badge_rect.size.x, fsize, SurveyPalette.INK)
