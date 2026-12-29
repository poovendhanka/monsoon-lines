class_name DioramaCamera
extends Node3D
## Angled top-down orbit camera with free 360-deg yaw drag, pinch-to-zoom,
## 180ms pinch-release cooldown, stepped-AABB tile picking, and soft flood focus glides.

signal tile_tapped(tile_idx: int)
signal camera_moved()

enum GestureState {
	IDLE = 0,
	PENDING_TAP = 1,
	ORBIT_DRAG = 2,
	PINCH_ZOOM = 3,
	PINCH_COOLDOWN = 4,
}

const HOME_YAW_DEG: float = 12.0
const HOME_PITCH_DEG: float = 50.0
const HOME_DIST: float = 28.4
const MIN_PITCH_DEG: float = 34.0
const MAX_PITCH_DEG: float = 68.0
const MIN_DIST: float = 8.0
const MAX_DIST: float = 38.0
const DRAG_THRESHOLD_PX: float = 32.0
const PINCH_COOLDOWN_SEC: float = 0.18

var camera: Camera3D = null
var sensitivity: float = 1.0
var input_enabled: bool = true
var auto_turntable: bool = false
var use_external_input: bool = false

var target_focus: Vector3 = Vector3(0.0, 0.45, 0.0)
var _cur_focus: Vector3 = Vector3(0.0, 0.45, 0.0)
var _target_yaw_deg: float = HOME_YAW_DEG
var _cur_yaw_deg: float = HOME_YAW_DEG
var _target_pitch_deg: float = HOME_PITCH_DEG
var _cur_pitch_deg: float = HOME_PITCH_DEG
var _target_dist: float = HOME_DIST
var _cur_dist: float = HOME_DIST

var _state_ref: GameState = null
var _gesture: int = GestureState.IDLE
var _touches: Dictionary = {} # finger_idx -> Vector2
var _press_pos: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO
var _last_pinch_dist: float = 0.0
var _pinch_cooldown_timer: float = 0.0
var _mouse_down: bool = false
var _focus_restore_timer: float = 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 36.0
	camera.near = 0.5
	camera.far = 90.0
	add_child(camera)
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.size_changed.connect(_on_viewport_size_changed)
	_apply_transform()


func compute_home_dist_for_viewport(vp_size: Vector2) -> float:
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return HOME_DIST
	var aspect: float = vp_size.x / vp_size.y
	# Baseline tuned for 9:16 (0.5625) = 28.4. Narrower tall phones pull back proportionally
	# so horizontal FOV still frames all 4 brass plinth corners & palms cleanly.
	if aspect < 0.5625:
		var scale_f: float = 0.5625 / maxf(aspect, 0.36)
		return clampf(HOME_DIST * scale_f, HOME_DIST, MAX_DIST)
	return HOME_DIST


func get_adaptive_home_dist() -> float:
	var vp: Viewport = get_viewport()
	if vp == null:
		return HOME_DIST
	return compute_home_dist_for_viewport(vp.get_visible_rect().size)


func _on_viewport_size_changed() -> void:
	if _gesture == GestureState.IDLE and _focus_restore_timer <= 0.0:
		var adaptive: float = get_adaptive_home_dist()
		if absf(_target_dist - HOME_DIST) < 4.5 or _target_dist < adaptive * 0.9:
			_target_dist = adaptive
			_cur_dist = adaptive
			_apply_transform()


func set_game_state(s: GameState) -> void:
	_state_ref = s


func set_camera_sensitivity(val: float) -> void:
	sensitivity = clampf(val, 0.4, 2.0)


func reset_gestures() -> void:
	_gesture = GestureState.IDLE
	_touches.clear()
	_mouse_down = false
	_pinch_cooldown_timer = 0.0
	_last_pinch_dist = 0.0


func reset_to_home(instant: bool = false) -> void:
	target_focus = Vector3(0.0, 0.45, 0.0)
	_target_yaw_deg = HOME_YAW_DEG
	_target_pitch_deg = HOME_PITCH_DEG
	_target_dist = get_adaptive_home_dist()
	_focus_restore_timer = 0.0
	if instant:
		_cur_focus = target_focus
		_cur_yaw_deg = _target_yaw_deg
		_cur_pitch_deg = _target_pitch_deg
		_cur_dist = _target_dist
		_apply_transform()


func set_pose(yaw_deg: float, pitch_deg: float, dist: float, focus: Vector3 = Vector3(0.0, 0.45, 0.0), instant: bool = false) -> void:
	_target_yaw_deg = yaw_deg
	_target_pitch_deg = clampf(pitch_deg, MIN_PITCH_DEG, MAX_PITCH_DEG)
	_target_dist = clampf(dist, MIN_DIST, MAX_DIST)
	target_focus = focus
	if instant:
		_cur_yaw_deg = _target_yaw_deg
		_cur_pitch_deg = _target_pitch_deg
		_cur_dist = _target_dist
		_cur_focus = target_focus
		_apply_transform()


## Temporarily eases camera toward a dramatic flood or bund-break event, then glides home.
func focus_event_tile(world_pos: Vector3, hold_sec: float = 0.85) -> void:
	target_focus = Vector3(world_pos.x * 0.48, maxf(0.35, world_pos.y * 0.55), world_pos.z * 0.48)
	_target_dist = clampf(_target_dist - 1.8, MIN_DIST + 0.8, MAX_DIST)
	_focus_restore_timer = hold_sec


func cancel_event_focus() -> void:
	_focus_restore_timer = 0.0
	target_focus = Vector3(0.0, 0.45, 0.0)


func is_world_behind(world_pos: Vector3) -> bool:
	if camera == null:
		return false
	return camera.is_position_behind(world_pos)


func unproject_world(world_pos: Vector3) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	return camera.unproject_position(world_pos)


func _process(delta: float) -> void:
	if _pinch_cooldown_timer > 0.0:
		_pinch_cooldown_timer = maxf(0.0, _pinch_cooldown_timer - delta)
		if _pinch_cooldown_timer == 0.0 and _touches.is_empty():
			_gesture = GestureState.IDLE

	if auto_turntable:
		_target_yaw_deg += delta * 6.5

	if _focus_restore_timer > 0.0:
		_focus_restore_timer -= delta
		if _focus_restore_timer <= 0.0:
			target_focus = Vector3(0.0, 0.45, 0.0)
			_target_dist = get_adaptive_home_dist()

	var k: float = 1.0 - exp(-9.5 * delta)
	_cur_focus = _cur_focus.lerp(target_focus, k)
	_cur_yaw_deg = lerp_angle(deg_to_rad(_cur_yaw_deg), deg_to_rad(_target_yaw_deg), k) * 180.0 / PI
	_cur_pitch_deg = lerpf(_cur_pitch_deg, _target_pitch_deg, k)
	_cur_dist = lerpf(_cur_dist, _target_dist, k)
	_apply_transform()


func _apply_transform() -> void:
	if camera == null:
		return
	var yaw: float = deg_to_rad(_cur_yaw_deg)
	var pitch: float = deg_to_rad(_cur_pitch_deg)
	var horiz: float = cos(pitch) * _cur_dist
	var offset := Vector3(sin(yaw) * horiz, sin(pitch) * _cur_dist, cos(yaw) * horiz)
	camera.global_position = _cur_focus + offset
	camera.look_at(_cur_focus, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if use_external_input:
		return
	handle_input_event(event)


## Direct entry point called by DioramaApp._unhandled_input so Android touch
## events never get lost in SubViewport forwarding.
func handle_input_event(event: InputEvent) -> void:
	if not input_enabled:
		return

	# Ignore synthetic mouse events emulated from touch on Android to prevent double-fires
	# and broken pinch-release cooldown.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# Multi-touch (Android)
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.canceled:
			_touches.erase(st.index)
			if _touches.is_empty():
				_gesture = GestureState.IDLE
			return
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1 and _gesture == GestureState.IDLE:
				_gesture = GestureState.PENDING_TAP
				_press_pos = st.position
				_last_drag_pos = st.position
			elif _touches.size() >= 2:
				_gesture = GestureState.PINCH_ZOOM
				_last_pinch_dist = _compute_pinch_dist()
		else:
			_touches.erase(st.index)
			if _gesture == GestureState.PINCH_ZOOM:
				_gesture = GestureState.PINCH_COOLDOWN
				_pinch_cooldown_timer = PINCH_COOLDOWN_SEC
			elif _gesture == GestureState.PENDING_TAP and _touches.is_empty():
				_gesture = GestureState.IDLE
				_emit_pick(st.position)
			elif _gesture == GestureState.ORBIT_DRAG and _touches.is_empty():
				_gesture = GestureState.IDLE
			elif _gesture == GestureState.PINCH_COOLDOWN and _touches.is_empty():
				_pinch_cooldown_timer = PINCH_COOLDOWN_SEC
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		_touches[sd.index] = sd.position
		if _gesture == GestureState.PINCH_ZOOM and _touches.size() >= 2:
			var cur_d: float = _compute_pinch_dist()
			if _last_pinch_dist > 1.0:
				var delta_d: float = cur_d - _last_pinch_dist
				_target_dist = clampf(_target_dist - delta_d * 0.025 * sensitivity, MIN_DIST, MAX_DIST)
				camera_moved.emit()
			_last_pinch_dist = cur_d
		elif _gesture == GestureState.PENDING_TAP:
			if sd.position.distance_to(_press_pos) > DRAG_THRESHOLD_PX:
				_gesture = GestureState.ORBIT_DRAG
				_last_drag_pos = sd.position
		elif _gesture == GestureState.ORBIT_DRAG:
			var dpos: Vector2 = sd.position - _last_drag_pos
			_target_yaw_deg -= dpos.x * 0.28 * sensitivity
			_target_pitch_deg = clampf(_target_pitch_deg + dpos.y * 0.16 * sensitivity, MIN_PITCH_DEG, MAX_PITCH_DEG)
			_last_drag_pos = sd.position
			camera_moved.emit()
		return

	# Desktop mouse fallback (editor / Xvfb testing)
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_dist = clampf(_target_dist - 1.1 * sensitivity, MIN_DIST, MAX_DIST)
			camera_moved.emit()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_dist = clampf(_target_dist + 1.1 * sensitivity, MIN_DIST, MAX_DIST)
			camera_moved.emit()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_down = true
				_press_pos = mb.position
				_last_drag_pos = mb.position
				_gesture = GestureState.PENDING_TAP
			else:
				_mouse_down = false
				if _gesture == GestureState.PENDING_TAP:
					_emit_pick(mb.position)
				_gesture = GestureState.IDLE
		return

	if event is InputEventMouseMotion and _mouse_down:
		var mm: InputEventMouseMotion = event
		if _gesture == GestureState.PENDING_TAP and mm.position.distance_to(_press_pos) > DRAG_THRESHOLD_PX:
			_gesture = GestureState.ORBIT_DRAG
			_last_drag_pos = mm.position
		elif _gesture == GestureState.ORBIT_DRAG:
			var dm: Vector2 = mm.position - _last_drag_pos
			_target_yaw_deg -= dm.x * 0.30 * sensitivity
			_target_pitch_deg = clampf(_target_pitch_deg + dm.y * 0.16 * sensitivity, MIN_PITCH_DEG, MAX_PITCH_DEG)
			_last_drag_pos = mm.position
			camera_moved.emit()


func _compute_pinch_dist() -> float:
	if _touches.size() < 2:
		return 0.0
	var keys: Array = _touches.keys()
	var a: Vector2 = _touches[keys[0]]
	var b: Vector2 = _touches[keys[1]]
	return a.distance_to(b)


func _emit_pick(screen_pos: Vector2) -> void:
	var idx: int = pick_tile_at(screen_pos)
	if idx >= 0:
		tile_tapped.emit(idx)


## Exact front-to-back stepped-AABB raycasting including water columns & farmers.
func pick_tile_at(screen_pos: Vector2) -> int:
	if camera == null or _state_ref == null:
		return -1
	var origin: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var n: int = _state_ref.get_size()
	var best_idx: int = -1
	var best_t: float = 1e9
	for i: int in range(n):
		var box: AABB = DioramaMetrics.tile_pick_aabb(i, _state_ref)
		var t: float = DioramaMetrics.ray_aabb_distance(origin, dir, box)
		if t >= 0.0 and t < best_t:
			best_t = t
			best_idx = i
	return best_idx
