class_name TutorialDirector
extends Node
## Drives the interactive "Watch & Try" Live Tour (`00_live_tour.json`) with genuine
## animated WATCH demos, safe WAIT_PLAYBACK sequencing, Confirm button hand guidance,
## and proper Replay / Skip behavior.

signal beat_updated(badge: String, caption: String, mode_label: String, can_next: bool, show_replay: bool)
signal beat_demo_rain(show: bool)
signal tour_finished()

enum BeatMode {
	IDLE = 0,
	WATCH = 1,
	TRY = 2,
	WAIT_PLAYBACK = 3,
}

var diorama: DioramaRoot = null
var hand: TutorialHand = null
var active: bool = false
var beat_mode: int = BeatMode.IDLE
var confirm_btn_pos_cb: Callable = Callable()

var _beats: Array = []
var _beat_idx: int = 0
var _state_ref: GameState = null
var _watch_timer: float = 0.0
var _demo_pulse_timer: float = 0.0


func start_tour(beats: Array, state: GameState, p_diorama: DioramaRoot, p_hand: TutorialHand) -> void:
	diorama = p_diorama
	hand = p_hand
	_beats = beats.duplicate(true)
	_beat_idx = 0
	_state_ref = state
	active = not _beats.is_empty()
	if active:
		_enter_beat(0, BeatMode.WATCH)


func stop_tour() -> void:
	active = false
	beat_mode = BeatMode.IDLE
	_watch_timer = 0.0
	_demo_pulse_timer = 0.0
	if hand != null:
		hand.hide_hand()


func is_waiting_playback() -> bool:
	return active and beat_mode == BeatMode.WAIT_PLAYBACK


func has_more_beats_after_current() -> bool:
	return active and _beat_idx < _beats.size() - 1


func set_state_ref(s: GameState) -> void:
	_state_ref = s


func skip_watch_to_try() -> void:
	if not active or beat_mode != BeatMode.WATCH:
		return
	_enter_beat(_beat_idx, BeatMode.TRY)


func replay_current_beat() -> void:
	if not active:
		return
	_enter_beat(_beat_idx, BeatMode.WATCH)


func get_required_cmd() -> Dictionary:
	if not active or _beat_idx >= _beats.size():
		return {}
	var b: Dictionary = _beats[_beat_idx]
	return b.get("required_cmd", {})


func get_highlight_indices() -> Array[int]:
	var out: Array[int] = []
	if not active or _state_ref == null or _beat_idx >= _beats.size():
		return out
	var b: Dictionary = _beats[_beat_idx]
	var ft: Dictionary = b.get("focus_tile", {})
	if ft.has("r") and ft.has("c"):
		var r: int = int(ft["r"])
		var c: int = int(ft["c"])
		if _state_ref.is_in_bounds(r, c):
			out.append(_state_ref.get_idx(r, c))
	return out


func notify_user_action(kind_str: String, tile_idx: int = -1) -> void:
	if not active or _beat_idx >= _beats.size() or beat_mode == BeatMode.WAIT_PLAYBACK:
		return
	var req: Dictionary = get_required_cmd()
	var req_kind: String = str(req.get("kind", "")).to_upper()
	if req_kind == kind_str:
		if req.has("r") and req.has("c") and _state_ref != null and tile_idx >= 0:
			if tile_idx != _state_ref.get_idx(int(req["r"]), int(req["c"])):
				return
		if req_kind == "CONFIRM":
			# Wait for PlaybackDirector3D to show rain -> flow -> harvest before advancing!
			beat_mode = BeatMode.WAIT_PLAYBACK
			if hand != null:
				hand.hide_hand()
			return
		advance_beat()


func notify_playback_finished(new_state: GameState) -> void:
	if not active:
		return
	_state_ref = new_state
	if beat_mode == BeatMode.WAIT_PLAYBACK:
		advance_beat()


func advance_beat() -> void:
	if not active:
		return
	_beat_idx += 1
	if _beat_idx >= _beats.size():
		stop_tour()
		tour_finished.emit()
		return
	_enter_beat(_beat_idx, BeatMode.WATCH)


func _build_beat_arrows(b: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _state_ref == null:
		return out
	var raw_arr: Variant = b.get("flow_arrows", [])
	if raw_arr is Array:
		for item_v: Variant in raw_arr:
			if item_v is Dictionary:
				var d: Dictionary = item_v
				var fr: int = int(d.get("fr", -1))
				var fc: int = int(d.get("fc", -1))
				var tr: int = int(d.get("tr", -1))
				var tc: int = int(d.get("tc", -1))
				if _state_ref.is_in_bounds(fr, fc) and _state_ref.is_in_bounds(tr, tc):
					out.append({
						"from": _state_ref.get_idx(fr, fc),
						"to": _state_ref.get_idx(tr, tc),
					})
	return out


func _trigger_watch_demo(b: Dictionary, target_idx: int) -> void:
	if diorama == null or _state_ref == null:
		return
	var req: Dictionary = b.get("required_cmd", {})
	var r_kind: String = str(req.get("kind", "")).to_upper()
	var beat_id: String = str(b.get("id", ""))
	if r_kind == "DIG" or r_kind == "RAISE":
		if target_idx >= 0:
			diorama.terrain.trigger_wobble(target_idx)
			var f: FarmerAvatar3D = diorama.get_farmer(SimTypes.PlayerId.P1)
			f.face_toward(DioramaMetrics.tile_center_pos(target_idx, _state_ref))
			f.set_anim(FarmerAvatar3D.AnimState.DIG if r_kind == "DIG" else FarmerAvatar3D.AnimState.CARRY_SOIL, 0.7)
	elif r_kind == "MOVE":
		if target_idx >= 0:
			var f: FarmerAvatar3D = diorama.get_farmer(SimTypes.PlayerId.P1)
			f.face_toward(DioramaMetrics.tile_center_pos(target_idx, _state_ref))
			f.set_anim(FarmerAvatar3D.AnimState.WALK, 0.7)
	elif r_kind == "CONFIRM" or beat_id == "rain":
		beat_demo_rain.emit(true)
	elif beat_id == "bund" and target_idx >= 0:
		diorama.terrain.trigger_wobble(target_idx)
	elif beat_id == "harvest":
		diorama.get_farmer(SimTypes.PlayerId.P1).set_anim(FarmerAvatar3D.AnimState.CELEBRATE, 0.9)


func _enter_beat(idx: int, mode: int) -> void:
	_beat_idx = idx
	beat_mode = mode
	var b: Dictionary = _beats[idx]
	var badge: String = str(b.get("badge", "%d / %d" % [idx + 1, _beats.size()]))
	var storm: float = float(b.get("storm", 0.0))
	var req: Dictionary = b.get("required_cmd", {})
	var r_kind: String = str(req.get("kind", "")).to_upper()
	var arrows: Array[Dictionary] = _build_beat_arrows(b)

	if diorama != null:
		diorama.set_storm_intensity(storm)
		diorama.diorama_camera.set_pose(
			float(b.get("camera_yaw", 14.0)),
			float(b.get("camera_pitch", 52.0)),
			float(b.get("camera_dist", 16.5))
		)

	var ft: Dictionary = b.get("focus_tile", {})
	var target_idx: int = -1
	if ft.has("r") and ft.has("c") and _state_ref != null:
		var r: int = int(ft["r"])
		var c: int = int(ft["c"])
		if _state_ref.is_in_bounds(r, c):
			target_idx = _state_ref.get_idx(r, c)

	var show_rain_flag: bool = (r_kind == "CONFIRM" or str(b.get("id", "")) == "rain")
	beat_demo_rain.emit(show_rain_flag)

	if hand != null:
		hand.set_flow_arrows(diorama, arrows)

	if mode == BeatMode.WATCH:
		_watch_timer = 2.8
		_demo_pulse_timer = 0.25
		if hand != null:
			if r_kind == "CONFIRM" and confirm_btn_pos_cb.is_valid():
				hand.point_at_screen(confirm_btn_pos_cb.call())
			elif target_idx >= 0:
				hand.point_at_tile(diorama, target_idx)
		_trigger_watch_demo(b, target_idx)
		beat_updated.emit(badge, str(b.get("watch_text", "")), "WATCH", false, false)
	else:
		if hand != null:
			if r_kind == "CONFIRM" and confirm_btn_pos_cb.is_valid():
				hand.point_at_screen(confirm_btn_pos_cb.call())
			elif target_idx >= 0 and (r_kind == "MOVE" or r_kind == "DIG" or r_kind == "RAISE" or r_kind == "AUTO" or r_kind == "DONE"):
				hand.point_at_tile(diorama, target_idx)
			else:
				hand.hide_hand()
		var can_next: bool = (r_kind == "AUTO" or r_kind == "DONE")
		beat_updated.emit(badge, str(b.get("try_text", "")), "YOUR TURN", can_next, true)


func _process(delta: float) -> void:
	if not active or beat_mode != BeatMode.WATCH:
		return
	_watch_timer -= delta
	_demo_pulse_timer -= delta
	if _demo_pulse_timer <= 0.0 and _beat_idx < _beats.size():
		_demo_pulse_timer = 1.2
		var b: Dictionary = _beats[_beat_idx]
		var ft: Dictionary = b.get("focus_tile", {})
		var target_idx: int = -1
		if ft.has("r") and ft.has("c") and _state_ref != null:
			var r: int = int(ft["r"])
			var c: int = int(ft["c"])
			if _state_ref.is_in_bounds(r, c):
				target_idx = _state_ref.get_idx(r, c)
		_trigger_watch_demo(b, target_idx)
	if _watch_timer <= 0.0:
		_enter_beat(_beat_idx, BeatMode.TRY)
