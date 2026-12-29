class_name TutorialHand
extends Control
## Minimal animated tap guide and directional water-flow arrow overlay that tracks
## 3D world tiles or screen buttons cleanly across camera orbit and pinch-zoom.

var target_tile_idx: int = -1
var diorama: DioramaRoot = null
var custom_screen_target: Vector2 = Vector2(-1, -1)
var active: bool = false
var flow_arrows: Array[Dictionary] = [] # [{from: int, to: int}]

var _t: float = 0.0
var _screen_pos: Vector2 = Vector2(-200, -200)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func point_at_tile(p_diorama: DioramaRoot, tile_idx: int) -> void:
	diorama = p_diorama
	target_tile_idx = tile_idx
	custom_screen_target = Vector2(-1, -1)
	active = true
	visible = true


func point_at_screen(pos: Vector2) -> void:
	target_tile_idx = -1
	custom_screen_target = pos
	active = true
	visible = true


func set_flow_arrows(p_diorama: DioramaRoot, arrows: Array[Dictionary]) -> void:
	diorama = p_diorama
	flow_arrows = arrows.duplicate(true)
	if not flow_arrows.is_empty():
		visible = true
	queue_redraw()


func clear_flow_arrows() -> void:
	flow_arrows.clear()
	if not active:
		visible = false
	queue_redraw()


func hide_hand() -> void:
	active = false
	target_tile_idx = -1
	custom_screen_target = Vector2(-1, -1)
	flow_arrows.clear()
	visible = false
	queue_redraw()


func _process(delta: float) -> void:
	if not active and flow_arrows.is_empty():
		return
	_t += delta
	if active:
		if custom_screen_target.x >= 0.0:
			_screen_pos = custom_screen_target
		elif diorama != null and target_tile_idx >= 0:
			_screen_pos = diorama.get_tile_screen_pos(target_tile_idx)
	queue_redraw()


func _draw() -> void:
	# 1. Animated water-flow direction arrows (downhill preview guides).
	if diorama != null and not flow_arrows.is_empty():
		var dash_t: float = fmod(_t * 1.1, 1.0)
		for arr: Dictionary in flow_arrows:
			var fi: int = int(arr.get("from", -1))
			var ti: int = int(arr.get("to", -1))
			if fi < 0 or ti < 0:
				continue
			var p0: Vector2 = diorama.get_tile_screen_pos(fi)
			var p1: Vector2 = diorama.get_tile_screen_pos(ti)
			if p0.x < -500.0 or p1.x < -500.0:
				continue
			var dir: Vector2 = (p1 - p0).normalized()
			var s_p: Vector2 = p0 + dir * 18.0
			var e_p: Vector2 = p1 - dir * 18.0
			draw_line(s_p, e_p, Color(0.18, 0.62, 0.88, 0.42), 10.0, true)
			draw_line(s_p, e_p, Color(0.86, 0.96, 1.0, 0.78), 4.0, true)
			var head_p: Vector2 = s_p.lerp(e_p, dash_t)
			var perp := Vector2(-dir.y, dir.x)
			var tri := PackedVector2Array([
				head_p + dir * 16.0,
				head_p - dir * 10.0 + perp * 12.0,
				head_p - dir * 10.0 - perp * 12.0,
			])
			draw_colored_polygon(tri, Color(0.95, 0.99, 1.0, 0.94))
			draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.14, 0.48, 0.72, 0.85), 2.5, true)

	# 2. Pulsing golden tap ripple + stylus pointer.
	if not active or _screen_pos.x < 0.0:
		return
	var phase: float = fmod(_t * 1.15, 1.0)
	var ring_r: float = lerpf(24.0, 92.0, phase)
	var ring_a: float = (1.0 - phase) * 0.88

	draw_arc(_screen_pos, ring_r, 0.0, TAU, 40, Color(1.0, 0.98, 0.92, ring_a), 4.5, true)
	draw_arc(_screen_pos, lerpf(16.0, 48.0, phase), 0.0, TAU, 32, Color(0.95, 0.72, 0.22, ring_a), 3.5, true)
	draw_circle(_screen_pos, 12.0, Color(1.0, 0.98, 0.92, 0.94))
	draw_circle(_screen_pos, 6.5, Color(0.92, 0.64, 0.16, 0.96))

	var dip: float = sin(phase * PI) * 14.0
	var base: Vector2 = _screen_pos + Vector2(30.0, 36.0 - dip)
	var tip: Vector2 = _screen_pos + Vector2(9.0, 9.0)

	draw_line(base + Vector2(2, 6), tip + Vector2(2, 6), Color(0.0, 0.0, 0.0, 0.20), 18.0, true)
	draw_line(base, tip, Color(1.0, 0.99, 0.96, 0.95), 14.0, true)
	draw_circle(base + Vector2(10.0, 12.0), 22.0, Color(1.0, 0.99, 0.96, 0.90))
	draw_arc(base + Vector2(10.0, 12.0), 22.0, 0.0, TAU, 24, Color(0.92, 0.66, 0.18, 0.60), 2.5, true)
