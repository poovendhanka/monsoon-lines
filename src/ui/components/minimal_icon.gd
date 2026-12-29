class_name MinimalIcon
extends Control
## Resolution-independent thin-stroke geometric vector icons (zero broken Unicode glyphs!).

enum Kind {
	HOME = 0,
	COMPASS = 1,
	UNDO = 2,
	PREVIEW = 3,
	PLAY = 4,
	SPEED = 5,
	SKIP = 6,
	STEP = 7,
	DIG = 8,
	RAISE = 9,
	CLOSE = 10,
	CLOUD = 11,
	DIAMOND = 12,
	CIRCLE = 13,
	BACK = 14,
	CHECK = 15,
	SETTINGS = 16,
	BOOK = 17,
	TOUR = 18,
	SOUND_ON = 19,
	SOUND_OFF = 20,
	HELP = 21,
	HINT = 22,
	RESET = 23,
	LAYERS = 24,
}

var icon_kind: int = Kind.HOME
var icon_color: Color = Color("#1E1A17")
var stroke_w: float = 3.0


func setup(p_kind: int, p_color: Color = Color("#1E1A17"), p_size: float = 32.0, p_stroke: float = 3.0) -> void:
	icon_kind = p_kind
	icon_color = p_color
	stroke_w = p_stroke
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func set_color(c: Color) -> void:
	icon_color = c
	queue_redraw()


func _draw() -> void:
	var s: float = minf(size.x, size.y)
	if s <= 1.0:
		return
	var cx: float = size.x * 0.5
	var cy: float = size.y * 0.5
	var r: float = s * 0.38
	var c: Color = icon_color
	var w: float = stroke_w

	match icon_kind:
		Kind.HOME:
			var pts := PackedVector2Array([
				Vector2(cx - r, cy - r * 0.05),
				Vector2(cx, cy - r * 0.92),
				Vector2(cx + r, cy - r * 0.05),
			])
			draw_polyline(pts, c, w, true)
			var base := PackedVector2Array([
				Vector2(cx - r * 0.68, cy - r * 0.08),
				Vector2(cx - r * 0.68, cy + r * 0.85),
				Vector2(cx + r * 0.68, cy + r * 0.85),
				Vector2(cx + r * 0.68, cy - r * 0.08),
			])
			draw_polyline(base, c, w, true)
		Kind.COMPASS:
			draw_arc(Vector2(cx, cy), r * 0.95, 0.0, TAU, 24, c, w, true)
			var dia := PackedVector2Array([
				Vector2(cx, cy - r * 0.56),
				Vector2(cx + r * 0.24, cy),
				Vector2(cx, cy + r * 0.56),
				Vector2(cx - r * 0.24, cy),
				Vector2(cx, cy - r * 0.56),
			])
			draw_polyline(dia, c, w * 0.85, true)
		Kind.UNDO:
			draw_arc(Vector2(cx + r * 0.08, cy + r * 0.06), r * 0.72, deg_to_rad(-160.0), deg_to_rad(115.0), 20, c, w, true)
			draw_line(Vector2(cx - r * 0.60, cy - r * 0.20), Vector2(cx - r * 0.86, cy + r * 0.24), c, w, true)
			draw_line(Vector2(cx - r * 0.60, cy - r * 0.20), Vector2(cx - r * 0.16, cy - r * 0.02), c, w, true)
		Kind.PREVIEW:
			var top := PackedVector2Array()
			var bot := PackedVector2Array()
			for i: int in range(9):
				var t: float = float(i) / 8.0
				var x: float = lerpf(cx - r * 1.05, cx + r * 1.05, t)
				var bend: float = sin(t * PI) * r * 0.62
				top.append(Vector2(x, cy - bend))
				bot.append(Vector2(x, cy + bend))
			draw_polyline(top, c, w, true)
			draw_polyline(bot, c, w, true)
			draw_arc(Vector2(cx, cy), r * 0.28, 0.0, TAU, 16, c, w, true)
		Kind.PLAY:
			var tri := PackedVector2Array([
				Vector2(cx - r * 0.45, cy - r * 0.72),
				Vector2(cx + r * 0.68, cy),
				Vector2(cx - r * 0.45, cy + r * 0.72),
			])
			draw_colored_polygon(tri, c)
		Kind.SKIP:
			var t1 := PackedVector2Array([Vector2(cx - r * 0.85, cy - r * 0.60), Vector2(cx - r * 0.02, cy), Vector2(cx - r * 0.85, cy + r * 0.60)])
			var t2 := PackedVector2Array([Vector2(cx - r * 0.02, cy - r * 0.60), Vector2(cx + r * 0.82, cy), Vector2(cx - r * 0.02, cy + r * 0.60)])
			draw_colored_polygon(t1, c)
			draw_colored_polygon(t2, c)
		Kind.STEP:
			# Clean forward stride arrow
			draw_line(Vector2(cx - r * 0.75, cy), Vector2(cx + r * 0.72, cy), c, w, true)
			draw_line(Vector2(cx + r * 0.14, cy - r * 0.56), Vector2(cx + r * 0.72, cy), c, w, true)
			draw_line(Vector2(cx + r * 0.14, cy + r * 0.56), Vector2(cx + r * 0.72, cy), c, w, true)
		Kind.DIG:
			# Downward earth chevron into flat ground line
			draw_line(Vector2(cx, cy - r * 0.78), Vector2(cx, cy + r * 0.34), c, w, true)
			draw_line(Vector2(cx - r * 0.48, cy - r * 0.14), Vector2(cx, cy + r * 0.34), c, w, true)
			draw_line(Vector2(cx + r * 0.48, cy - r * 0.14), Vector2(cx, cy + r * 0.34), c, w, true)
			draw_line(Vector2(cx - r * 0.72, cy + r * 0.76), Vector2(cx + r * 0.72, cy + r * 0.76), c, w, true)
		Kind.RAISE:
			# Upward mound chevron from flat base line
			draw_line(Vector2(cx, cy + r * 0.38), Vector2(cx, cy - r * 0.74), c, w, true)
			draw_line(Vector2(cx - r * 0.48, cy - r * 0.24), Vector2(cx, cy - r * 0.74), c, w, true)
			draw_line(Vector2(cx + r * 0.48, cy - r * 0.24), Vector2(cx, cy - r * 0.74), c, w, true)
			draw_line(Vector2(cx - r * 0.72, cy + r * 0.76), Vector2(cx + r * 0.72, cy + r * 0.76), c, w, true)
		Kind.CLOSE:
			draw_line(Vector2(cx - r * 0.55, cy - r * 0.55), Vector2(cx + r * 0.55, cy + r * 0.55), c, w, true)
			draw_line(Vector2(cx + r * 0.55, cy - r * 0.55), Vector2(cx - r * 0.55, cy + r * 0.55), c, w, true)
		Kind.CLOUD:
			var base_y: float = cy + r * 0.26
			draw_arc(Vector2(cx - r * 0.46, base_y - r * 0.22), r * 0.34, deg_to_rad(100.0), deg_to_rad(280.0), 10, c, w, true)
			draw_arc(Vector2(cx - r * 0.04, base_y - r * 0.44), r * 0.42, deg_to_rad(190.0), deg_to_rad(355.0), 12, c, w, true)
			draw_arc(Vector2(cx + r * 0.48, base_y - r * 0.20), r * 0.30, deg_to_rad(270.0), deg_to_rad(440.0), 10, c, w, true)
			draw_line(Vector2(cx - r * 0.56, base_y + r * 0.10), Vector2(cx + r * 0.56, base_y + r * 0.10), c, w, true)
			draw_line(Vector2(cx - r * 0.22, base_y + r * 0.34), Vector2(cx - r * 0.32, base_y + r * 0.64), c, w * 0.85, true)
			draw_line(Vector2(cx + r * 0.20, base_y + r * 0.34), Vector2(cx + r * 0.10, base_y + r * 0.64), c, w * 0.85, true)
		Kind.DIAMOND:
			var dpts := PackedVector2Array([
				Vector2(cx, cy - r * 0.78),
				Vector2(cx + r * 0.74, cy),
				Vector2(cx, cy + r * 0.78),
				Vector2(cx - r * 0.74, cy),
			])
			draw_colored_polygon(dpts, c)
		Kind.CIRCLE:
			draw_arc(Vector2(cx, cy), r * 0.68, 0.0, TAU, 20, c, w * 1.15, true)
		Kind.BACK:
			draw_line(Vector2(cx + r * 0.64, cy), Vector2(cx - r * 0.64, cy), c, w, true)
			draw_line(Vector2(cx - r * 0.08, cy - r * 0.56), Vector2(cx - r * 0.64, cy), c, w, true)
			draw_line(Vector2(cx - r * 0.08, cy + r * 0.56), Vector2(cx - r * 0.64, cy), c, w, true)
		Kind.CHECK:
			draw_polyline(PackedVector2Array([
				Vector2(cx - r * 0.65, cy + r * 0.04),
				Vector2(cx - r * 0.16, cy + r * 0.56),
				Vector2(cx + r * 0.72, cy - r * 0.50),
			]), c, w, true)
		Kind.SETTINGS:
			draw_arc(Vector2(cx, cy), r * 0.42, 0.0, TAU, 18, c, w, true)
			for i: int in range(6):
				var a: float = float(i) * TAU / 6.0
				draw_line(Vector2(cx + cos(a) * r * 0.58, cy + sin(a) * r * 0.58), Vector2(cx + cos(a) * r * 0.88, cy + sin(a) * r * 0.88), c, w, true)
		Kind.BOOK:
			var lp := PackedVector2Array([Vector2(cx, cy - r * 0.52), Vector2(cx - r * 0.78, cy - r * 0.66), Vector2(cx - r * 0.78, cy + r * 0.56), Vector2(cx, cy + r * 0.70)])
			var rp := PackedVector2Array([Vector2(cx, cy - r * 0.52), Vector2(cx + r * 0.78, cy - r * 0.66), Vector2(cx + r * 0.78, cy + r * 0.56), Vector2(cx, cy + r * 0.70)])
			draw_polyline(lp, c, w, true)
			draw_polyline(rp, c, w, true)
			draw_line(Vector2(cx, cy - r * 0.52), Vector2(cx, cy + r * 0.70), c, w, true)
		Kind.TOUR:
			# Minimal 4-point compass spark
			var spts := PackedVector2Array([
				Vector2(cx, cy - r * 0.88),
				Vector2(cx + r * 0.24, cy - r * 0.24),
				Vector2(cx + r * 0.88, cy),
				Vector2(cx + r * 0.24, cy + r * 0.24),
				Vector2(cx, cy + r * 0.88),
				Vector2(cx - r * 0.24, cy + r * 0.24),
				Vector2(cx - r * 0.88, cy),
				Vector2(cx - r * 0.24, cy - r * 0.24),
			])
			draw_colored_polygon(spts, c)
		Kind.SOUND_ON:
			var sp := PackedVector2Array([
				Vector2(cx - r * 0.72, cy - r * 0.30),
				Vector2(cx - r * 0.30, cy - r * 0.30),
				Vector2(cx + r * 0.14, cy - r * 0.72),
				Vector2(cx + r * 0.14, cy + r * 0.72),
				Vector2(cx - r * 0.30, cy + r * 0.30),
				Vector2(cx - r * 0.72, cy + r * 0.30),
			])
			draw_colored_polygon(sp, c)
			draw_arc(Vector2(cx + r * 0.16, cy), r * 0.42, deg_to_rad(-55.0), deg_to_rad(55.0), 10, c, w, true)
			draw_arc(Vector2(cx + r * 0.16, cy), r * 0.74, deg_to_rad(-55.0), deg_to_rad(55.0), 12, c, w * 0.9, true)
		Kind.SOUND_OFF:
			var sp2 := PackedVector2Array([
				Vector2(cx - r * 0.72, cy - r * 0.30),
				Vector2(cx - r * 0.30, cy - r * 0.30),
				Vector2(cx + r * 0.14, cy - r * 0.72),
				Vector2(cx + r * 0.14, cy + r * 0.72),
				Vector2(cx - r * 0.30, cy + r * 0.30),
				Vector2(cx - r * 0.72, cy + r * 0.30),
			])
			draw_colored_polygon(sp2, c)
			draw_line(Vector2(cx + r * 0.34, cy - r * 0.34), Vector2(cx + r * 0.86, cy + r * 0.34), c, w, true)
			draw_line(Vector2(cx + r * 0.86, cy - r * 0.34), Vector2(cx + r * 0.34, cy + r * 0.34), c, w, true)
		Kind.HELP:
			draw_arc(Vector2(cx, cy - r * 0.24), r * 0.40, deg_to_rad(190.0), deg_to_rad(445.0), 14, c, w, true)
			draw_line(Vector2(cx + r * 0.16, cy + r * 0.12), Vector2(cx, cy + r * 0.28), c, w, true)
			draw_line(Vector2(cx, cy + r * 0.28), Vector2(cx, cy + r * 0.44), c, w, true)
			draw_circle(Vector2(cx, cy + r * 0.74), maxf(2.2, w * 0.72), c)
		Kind.HINT:
			draw_arc(Vector2(cx, cy - r * 0.16), r * 0.48, deg_to_rad(125.0), deg_to_rad(415.0), 16, c, w, true)
			draw_line(Vector2(cx - r * 0.26, cy + r * 0.28), Vector2(cx - r * 0.22, cy + r * 0.56), c, w, true)
			draw_line(Vector2(cx + r * 0.26, cy + r * 0.28), Vector2(cx + r * 0.22, cy + r * 0.56), c, w, true)
			draw_line(Vector2(cx - r * 0.24, cy + r * 0.60), Vector2(cx + r * 0.24, cy + r * 0.60), c, w, true)
			draw_line(Vector2(cx - r * 0.16, cy + r * 0.84), Vector2(cx + r * 0.16, cy + r * 0.84), c, w, true)
		Kind.RESET:
			draw_arc(Vector2(cx, cy), r * 0.68, deg_to_rad(-110.0), deg_to_rad(205.0), 20, c, w, true)
			draw_line(Vector2(cx - r * 0.26, cy - r * 0.64), Vector2(cx + r * 0.14, cy - r * 0.86), c, w, true)
			draw_line(Vector2(cx - r * 0.26, cy - r * 0.64), Vector2(cx + r * 0.08, cy - r * 0.30), c, w, true)
		Kind.LAYERS:
			var top_d := PackedVector2Array([
				Vector2(cx, cy - r * 0.78),
				Vector2(cx + r * 0.80, cy - r * 0.26),
				Vector2(cx, cy + r * 0.24),
				Vector2(cx - r * 0.80, cy - r * 0.26),
				Vector2(cx, cy - r * 0.78),
			])
			draw_polyline(top_d, c, w, true)
			draw_polyline(PackedVector2Array([
				Vector2(cx - r * 0.76, cy + r * 0.16),
				Vector2(cx, cy + r * 0.60),
				Vector2(cx + r * 0.76, cy + r * 0.16),
			]), c, w, true)
			draw_polyline(PackedVector2Array([
				Vector2(cx - r * 0.68, cy + r * 0.50),
				Vector2(cx, cy + r * 0.90),
				Vector2(cx + r * 0.68, cy + r * 0.50),
			]), c, w, true)
