class_name TutorialHand
extends Control
## Sleek minimal frosted-glass tap indicator that tracks a 3D world tile or screen control
## cleanly across camera rotation and pinch-zoom, drawing a delicate pulsing ring & pointer.

var target_tile_idx: int = -1
var diorama: DioramaRoot = null
var custom_screen_target: Vector2 = Vector2(-1, -1)
var active: bool = false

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


func hide_hand() -> void:
	active = false
	visible = false


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	if custom_screen_target.x >= 0.0:
		_screen_pos = custom_screen_target
	elif diorama != null and target_tile_idx >= 0:
		_screen_pos = diorama.get_tile_screen_pos(target_tile_idx)
	queue_redraw()


func _draw() -> void:
	if not active or _screen_pos.x < 0.0:
		return
	var phase: float = fmod(_t * 1.05, 1.0)
	var ring_r: float = lerpf(22.0, 82.0, phase)
	var ring_a: float = (1.0 - phase) * 0.85

	# Soft translucent frosted ripple rings.
	draw_arc(_screen_pos, ring_r, 0.0, TAU, 40, Color(1.0, 0.98, 0.92, ring_a), 4.0, true)
	draw_arc(_screen_pos, lerpf(16.0, 44.0, phase), 0.0, TAU, 32, Color(0.95, 0.74, 0.24, ring_a), 3.0, true)
	draw_circle(_screen_pos, 11.0, Color(1.0, 0.98, 0.92, 0.92))
	draw_circle(_screen_pos, 6.0, Color(0.92, 0.68, 0.18, 0.95))

	# Minimal hovering pointer reticle beside the ripple (zero chunky comic outlines).
	var dip: float = sin(phase * PI) * 14.0
	var base: Vector2 = _screen_pos + Vector2(28.0, 34.0 - dip)
	var tip: Vector2 = _screen_pos + Vector2(8.0, 8.0)

	# Translucent shadow
	draw_line(base + Vector2(2, 6), tip + Vector2(2, 6), Color(0.0, 0.0, 0.0, 0.18), 16.0, true)
	# Crisp warm glass stylus/finger pointer
	draw_line(base, tip, Color(1.0, 0.99, 0.96, 0.94), 14.0, true)
	draw_circle(base + Vector2(10.0, 12.0), 21.0, Color(1.0, 0.99, 0.96, 0.88))
	draw_arc(base + Vector2(10.0, 12.0), 21.0, 0.0, TAU, 24, Color(0.92, 0.68, 0.18, 0.55), 2.5, true)
