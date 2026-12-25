class_name TutorialDirector
extends Node
## Drives the Realtime "Watch & Try" Live Tour (`00_live_tour.json`) and
## live `Show Me` animated replays inside all 5 3D tutorial lessons.

signal beat_updated(badge: String, caption: String, mode_label: String, can_next: bool)
signal request_confirm_round()
signal tour_finished()

enum BeatMode {
	IDLE = 0,
	WATCH = 1,
	TRY = 2,
}

var diorama: DioramaRoot = null
var hand: TutorialHand = null
var active: bool = false
var beat_mode: int = BeatMode.IDLE

var _beats: Array = []
var _beat_idx: int = 0
var _state_ref: GameState = null
var _watch_timer: float = 0.0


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
	if hand != null:
		hand.hide_hand()


func skip_watch_to_try() -> void:
	if not active:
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
	if not active or _beat_idx >= _beats.size():
		return
	var req: Dictionary = get_required_cmd()
	var req_kind: String = str(req.get("kind", "")).to_upper()
	if req_kind == kind_str:
		if req.has("r") and req.has("c") and _state_ref != null and tile_idx >= 0:
			if tile_idx != _state_ref.get_idx(int(req["r"]), int(req["c"])):
				return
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


func _enter_beat(idx: int, mode: int) -> void:
	_beat_idx = idx
	beat_mode = mode
	var b: Dictionary = _beats[idx]
	var badge: String = str(b.get("badge", "%d/%d" % [idx + 1, _beats.size()]))
	var storm: float = float(b.get("storm", 0.0))
	if diorama != null:
		diorama.set_storm_intensity(storm)
		diorama.diorama_camera.set_pose(
			float(b.get("camera_yaw", 14.0)),
			float(b.get("camera_pitch", 50.0)),
			float(b.get("camera_dist", 11.8))
		)

	var ft: Dictionary = b.get("focus_tile", {})
	var target_idx: int = -1
	if ft.has("r") and ft.has("c") and _state_ref != null:
		var r: int = int(ft["r"])
		var c: int = int(ft["c"])
		if _state_ref.is_in_bounds(r, c):
			target_idx = _state_ref.get_idx(r, c)

	if mode == BeatMode.WATCH:
		_watch_timer = 2.6
		if hand != null and target_idx >= 0:
			hand.point_at_tile(diorama, target_idx)
		beat_updated.emit(badge, str(b.get("watch_text", "")), "WATCH", false)
	else:
		var req: Dictionary = b.get("required_cmd", {})
		var r_kind: String = str(req.get("kind", "")).to_upper()
		if hand != null:
			if target_idx >= 0 and (r_kind == "MOVE" or r_kind == "DIG" or r_kind == "RAISE"):
				hand.point_at_tile(diorama, target_idx)
			else:
				hand.hide_hand()
		var can_next: bool = (r_kind == "AUTO" or r_kind == "DONE")
		beat_updated.emit(badge, str(b.get("try_text", "")), "YOUR TURN", can_next)


func _process(delta: float) -> void:
	if not active or beat_mode != BeatMode.WATCH:
		return
	_watch_timer -= delta
	if _watch_timer <= 0.0:
		_enter_beat(_beat_idx, BeatMode.TRY)
