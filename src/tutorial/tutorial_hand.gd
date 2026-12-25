class_name TutorialHand
extends Control
## Real-time animated glowing tap-hand cursor that tracks a 3D world tile or screen control
## cleanly across camera rotation and pinch-zoom, drawing a pulsing tap ripple.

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
	# Expanding tap ripple ring on exact target point
	var phase: float = fmod(_t * 1.15, 1.0)
	var ring_r: float = lerpf(24.0, 92.0, phase)
	var ring_a: float = (1.0 - phase) * 0.92
	draw_arc(_screen_pos, ring_r, 0.0, TAU, 36, Color(1.0, 0.84, 0.28, ring_a), 7.0, true)
	draw_circle(_screen_pos, 14.0, Color(1.0, 0.90, 0.44, 0.65))

	# Playful dipping clay pointer hand drawn right beside the ripple
	var dip: float = sin(phase * PI) * 18.0
	var base: Vector2 = _screen_pos + Vector2(30.0, 38.0 - dip)
	var ink := Color("#2B221D")
	var skin := Color("#FFE5C2")
	var sleeve := Color("#C85A32")

	# Shadow
	draw_circle(base + Vector2(8.0, 16.0), 30.0, Color(0.0, 0.0, 0.0, 0.24))
	# Pointer finger pointing straight at _screen_pos
	draw_line(base + Vector2(-4.0, -4.0), _screen_pos + Vector2(6.0, 6.0), ink, 30.0, true)
	draw_line(base + Vector2(-4.0, -4.0), _screen_pos + Vector2(6.0, 6.0), skin, 20.0, true)
	# Palm circle
	draw_circle(base + Vector2(12.0, 14.0), 29.0, ink)
	draw_circle(base + Vector2(12.0, 14.0), 24.0, skin)
	# Cuff accent
	draw_rect(Rect2(base + Vector2(8.0, 32.0), Vector2(40.0, 18.0)), ink)
	draw_rect(Rect2(base + Vector2(12.0, 35.0), Vector2(32.0, 12.0)), sleeve)
