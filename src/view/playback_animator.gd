class_name PlaybackAnimator
extends Node
## Consumes RoundResult.events phase-by-phase onto a working display GameState copy
## and drives BoardView FX, optional AudioManager foley, adaptive tempo, 1x/2x speed,
## manual Step mode (for Preview), and instant Skip.

signal phase_changed(phase_label: String, detail_text: String)
signal event_applied(ev: SimEvent)
signal playback_finished(final_state: GameState)

var board_view: BoardView = null
var audio_manager: Node = null
var speed_multiplier: float = 1.0 # 1.0 or 2.0

var is_playing: bool = false
var _paused_for_step: bool = false
var _events: Array[SimEvent] = []
var _display_state: GameState = null
var _final_state: GameState = null
var _cursor: int = 0
var _timer: float = 0.0
var _base_flow_step_sec: float = 0.16
var _group_size: int = 1
var _last_phase_key: String = ""


func start(
	initial_state: GameState,
	result: RoundResult,
	p_board_view: BoardView = null,
	p_audio_manager: Node = null,
	p_speed_multiplier: float = 1.0,
	start_paused: bool = false
) -> void:
	board_view = p_board_view
	audio_manager = p_audio_manager
	speed_multiplier = maxf(0.5, p_speed_multiplier)
	_display_state = initial_state.clone()
	_final_state = result.state.clone() if result.state != null else initial_state.clone()
	_events = []
	for ev: SimEvent in result.events:
		_events.append(ev)
	_cursor = 0
	_timer = 0.0
	_last_phase_key = ""
	_paused_for_step = start_paused
	is_playing = true

	# Adaptive tempo: short cascades (~180 ms/step), long 30+ cascades accelerate/group into ~2.5-5s total!
	var flow_count: int = 0
	for ev: SimEvent in _events:
		if ev.kind == SimTypes.EventKind.WATER_MOVE or ev.kind == SimTypes.EventKind.WATER_DRAIN:
			flow_count += 1
	if flow_count <= 12:
		_base_flow_step_sec = 0.18
		_group_size = 1
	elif flow_count <= 28:
		_base_flow_step_sec = 0.095
		_group_size = 1
	elif flow_count <= 60:
		_base_flow_step_sec = 0.065
		_group_size = 2
	else:
		_base_flow_step_sec = 0.048
		_group_size = maxi(2, int(ceilf(float(flow_count) / 55.0)))

	if board_view != null:
		board_view.clear_fx()
		board_view.set_state(_display_state)

	if _audio_has_method("set_rain_intensity"):
		audio_manager.call("set_rain_intensity", 0.35)

	if _events.is_empty():
		_finish()


func set_speed(mult: float) -> void:
	speed_multiplier = maxf(0.5, mult)


func skip() -> void:
	if not is_playing:
		return
	_finish()


func step_once() -> void:
	if not is_playing:
		return
	_paused_for_step = true
	_advance_batch(1)


func get_progress() -> float:
	if _events.is_empty():
		return 1.0
	return clampf(float(_cursor) / float(_events.size()), 0.0, 1.0)


func get_display_state() -> GameState:
	return _display_state


func _process(delta: float) -> void:
	if not is_playing or _paused_for_step:
		return
	_timer -= delta * speed_multiplier
	if _timer > 0.0:
		return
	var delay: float = _advance_batch(0)
	_timer = delay


func _advance_batch(forced_count: int) -> float:
	if _cursor >= _events.size():
		_finish()
		return 0.0

	var first: SimEvent = _events[_cursor]
	var p_key: String = _phase_label_for_event(first)
	if p_key != _last_phase_key:
		_last_phase_key = p_key
		phase_changed.emit(p_key, _detail_text_for_event(first))
		if p_key == "Rain" and _audio_has_method("set_rain_intensity"):
			audio_manager.call("set_rain_intensity", 1.0)
		elif (p_key == "Fields" or p_key == "Result") and _audio_has_method("set_rain_intensity"):
			audio_manager.call("set_rain_intensity", 0.25)

	var applied: int = 0
	var is_flow: bool = (first.kind == SimTypes.EventKind.WATER_MOVE or first.kind == SimTypes.EventKind.WATER_DRAIN)
	var batch_limit: int = forced_count if forced_count > 0 else (_group_size if is_flow else 1)

	# Group simultaneous phase events (rain drops, field updates, erosion, bund checks) when auto-playing.
	if forced_count == 0 and not is_flow and first.kind != SimTypes.EventKind.ACTION_DIG and first.kind != SimTypes.EventKind.ACTION_RAISE and first.kind != SimTypes.EventKind.ACTION_CANCEL:
		var target_step: int = first.phase_step
		while _cursor < _events.size() and _events[_cursor].phase_step == target_step and _events[_cursor].kind == first.kind:
			var ev: SimEvent = _events[_cursor]
			_apply_event_to_display(ev)
			_cursor += 1
			applied += 1
	else:
		while _cursor < _events.size() and applied < batch_limit:
			var ev: SimEvent = _events[_cursor]
			if applied > 0 and _phase_label_for_event(ev) != p_key:
				break
			_apply_event_to_display(ev)
			_cursor += 1
			applied += 1

	if board_view != null:
		board_view.set_state(_display_state)

	if _cursor >= _events.size():
		if forced_count > 0:
			_finish()
		else:
			# Tiny pause after final event so harvest flashes remain readable.
			return 0.38
		return 0.0

	if is_flow:
		return _base_flow_step_sec
	match first.kind:
		SimTypes.EventKind.ACTION_DIG, SimTypes.EventKind.ACTION_RAISE, SimTypes.EventKind.ACTION_CANCEL:
			return 0.22
		SimTypes.EventKind.RAIN_DROP:
			return 0.30
		SimTypes.EventKind.EROSION:
			return 0.34
		SimTypes.EventKind.BUND_STRESS:
			return 0.32
		SimTypes.EventKind.BUND_BREAK:
			return 0.44
		SimTypes.EventKind.FIELD_HARVEST:
			return 0.48
		SimTypes.EventKind.FIELD_FLOOD:
			return 0.38
		_:
			return 0.25


func _apply_event_to_display(ev: SimEvent) -> void:
	if _display_state == null:
		return
	match ev.kind:
		SimTypes.EventKind.ACTION_DIG, SimTypes.EventKind.ACTION_RAISE:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.tile_height[ev.to_idx] = clampi(ev.after_val, 0, 255)
				if board_view != null:
					board_view.spawn_ring(ev.to_idx, SurveyPalette.WATER_DEEP if ev.kind == SimTypes.EventKind.ACTION_DIG else SurveyPalette.P1_COLOR, 0.28, 0.54)
					board_view.spawn_floating_text(ev.to_idx, "DIG %d" % ev.amount if ev.amount < 0 else "RAISE +%d" % ev.amount, SurveyPalette.INK, 0.5)
		SimTypes.EventKind.ACTION_CANCEL:
			if board_view != null and ev.to_idx >= 0:
				board_view.spawn_ring(ev.to_idx, SurveyPalette.INK_MUTED, 0.34, 0.58)
				board_view.spawn_floating_text(ev.to_idx, "CANCEL", SurveyPalette.INK_MUTED, 0.55)
		SimTypes.EventKind.RAIN_DROP:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.water[ev.to_idx] = ev.after_val
				if board_view != null:
					board_view.spawn_ring(ev.to_idx, SurveyPalette.WATER_SOLID, 0.35, 0.56)
		SimTypes.EventKind.WATER_MOVE:
			if ev.from_idx >= 0 and ev.from_idx < _display_state.get_size():
				_display_state.water[ev.from_idx] = maxi(0, _display_state.water[ev.from_idx] - ev.amount)
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.water[ev.to_idx] += ev.amount
			if board_view != null:
				board_view.spawn_water_slide(ev.from_idx, ev.to_idx, _base_flow_step_sec / speed_multiplier)
		SimTypes.EventKind.WATER_DRAIN:
			if ev.from_idx >= 0 and ev.from_idx < _display_state.get_size():
				_display_state.water[ev.from_idx] = maxi(0, _display_state.water[ev.from_idx] - ev.amount)
				_display_state.drained_water_total += ev.amount
			if board_view != null:
				board_view.spawn_water_slide(ev.from_idx, -1, _base_flow_step_sec / speed_multiplier)
				board_view.spawn_ring(ev.from_idx, SurveyPalette.OUTFLOW_COLOR, 0.25, 0.45)
		SimTypes.EventKind.EROSION:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.tile_height[ev.to_idx] = clampi(ev.after_val, 0, 255)
				if board_view != null:
					board_view.spawn_ring(ev.to_idx, SurveyPalette.DANGER_RED, 0.38, 0.62)
					board_view.spawn_floating_text(ev.to_idx, "ERODE -1", SurveyPalette.DANGER_RED, 0.65)
		SimTypes.EventKind.BUND_STRESS:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.bund_pressure[ev.to_idx] = clampi(ev.after_val, 0, 255)
				if board_view != null:
					board_view.spawn_ring(ev.to_idx, SurveyPalette.AMBER_WARN, 0.38, 0.62)
					board_view.spawn_floating_text(ev.to_idx, "CRACK 1/2", SurveyPalette.AMBER_WARN, 0.65)
		SimTypes.EventKind.BUND_BREAK:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.tile_height[ev.to_idx] = clampi(ev.after_val, 0, 255)
				_display_state.bund_pressure[ev.to_idx] = 0
				if board_view != null:
					board_view.trigger_shake(7.5)
					board_view.spawn_ring(ev.to_idx, SurveyPalette.DANGER_RED, 0.46, 0.78)
					board_view.spawn_floating_text(ev.to_idx, "BREACH -2!", SurveyPalette.DANGER_RED, 0.78)
		SimTypes.EventKind.FIELD_DRY:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.crop_stage[ev.to_idx] = clampi(ev.after_val, 0, 255)
				if board_view != null:
					board_view.spawn_floating_text(ev.to_idx, "DRY -1", SurveyPalette.BUND_COLOR, 0.65)
		SimTypes.EventKind.FIELD_GROW:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.water[ev.to_idx] = maxi(0, _display_state.water[ev.to_idx] - 1)
				_display_state.crop_stage[ev.to_idx] = clampi(ev.after_val, 0, 255)
				if board_view != null:
					board_view.spawn_ring(ev.to_idx, SurveyPalette.CROP_GREEN, 0.36, 0.56)
					board_view.spawn_floating_text(ev.to_idx, "+1↑", SurveyPalette.CROP_DARK, 0.65)
		SimTypes.EventKind.FIELD_HARVEST:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.water[ev.to_idx] = maxi(0, _display_state.water[ev.to_idx] - 1)
				_display_state.crop_stage[ev.to_idx] = 0
				if ev.player == SimTypes.PlayerId.P1 or ev.player == SimTypes.PlayerId.P2:
					_display_state.harvests[ev.player - 1] += 1
				if board_view != null:
					board_view.trigger_harvest_flash(ev.to_idx)
		SimTypes.EventKind.FIELD_FLOOD:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.crop_stage[ev.to_idx] = 0
				if board_view != null:
					board_view.trigger_shake(4.0)
					board_view.spawn_ring(ev.to_idx, SurveyPalette.WATER_DEEP, 0.44, 0.68)
					board_view.spawn_floating_text(ev.to_idx, "FLOOD×", SurveyPalette.DANGER_RED, 0.78)
		SimTypes.EventKind.WATER_EVAP:
			if ev.to_idx >= 0 and ev.to_idx < _display_state.get_size():
				_display_state.water[ev.to_idx] = clampi(ev.after_val, 0, 255)
		SimTypes.EventKind.GAME_OVER:
			_display_state.finished = true
			_display_state.winner = ev.player

	if _audio_has_method("play_for_event"):
		audio_manager.call("play_for_event", ev)
	event_applied.emit(ev)


func _finish() -> void:
	is_playing = false
	_paused_for_step = false
	_cursor = _events.size()
	if _audio_has_method("set_rain_intensity"):
		audio_manager.call("set_rain_intensity", 0.2)
	if board_view != null and _final_state != null:
		board_view.set_state(_final_state)
	playback_finished.emit(_final_state)


func _audio_has_method(m_name: String) -> bool:
	return audio_manager != null and is_instance_valid(audio_manager) and audio_manager.has_method(m_name)


static func _phase_label_for_event(ev: SimEvent) -> String:
	match ev.kind:
		SimTypes.EventKind.ACTION_DIG, SimTypes.EventKind.ACTION_RAISE, SimTypes.EventKind.ACTION_CANCEL:
			return "Actions"
		SimTypes.EventKind.RAIN_DROP:
			return "Rain"
		SimTypes.EventKind.WATER_MOVE, SimTypes.EventKind.WATER_DRAIN:
			return "Water Flow"
		SimTypes.EventKind.EROSION:
			return "Erosion"
		SimTypes.EventKind.BUND_STRESS, SimTypes.EventKind.BUND_BREAK:
			return "Bunds"
		SimTypes.EventKind.FIELD_DRY, SimTypes.EventKind.FIELD_GROW, SimTypes.EventKind.FIELD_HARVEST, SimTypes.EventKind.FIELD_FLOOD, SimTypes.EventKind.WATER_EVAP:
			return "Fields"
		SimTypes.EventKind.GAME_OVER:
			return "Result"
		_:
			return "Resolving"


static func _detail_text_for_event(ev: SimEvent) -> String:
	match ev.kind:
		SimTypes.EventKind.ACTION_DIG, SimTypes.EventKind.ACTION_RAISE, SimTypes.EventKind.ACTION_CANCEL:
			return "Simultaneous terraforming revealed"
		SimTypes.EventKind.RAIN_DROP:
			return "Monsoon squall hits the valley"
		SimTypes.EventKind.WATER_MOVE, SimTypes.EventKind.WATER_DRAIN:
			return "Water flows downhill (Δ ≥ 2)"
		SimTypes.EventKind.EROSION:
			return "Fast channels carve soil −1"
		SimTypes.EventKind.BUND_STRESS:
			return "Heavy water cracks raised bunds"
		SimTypes.EventKind.BUND_BREAK:
			return "Overloaded bund collapses −2!"
		SimTypes.EventKind.FIELD_HARVEST:
			return "Paddy harvested!"
		SimTypes.EventKind.FIELD_FLOOD:
			return "Excess water drowns crops"
		SimTypes.EventKind.FIELD_GROW:
			return "Irrigated fields grow"
		SimTypes.EventKind.FIELD_DRY:
			return "Dry fields recede"
		SimTypes.EventKind.GAME_OVER:
			return "Final tally complete"
		_:
			return ""
