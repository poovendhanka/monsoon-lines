class_name PlaybackDirector3D
extends Node
## Synchronized 3D round playback choreographer consuming Array[SimEvent].
## Drives farmer animations, water stream arcs, rain storm lighting shifts,
## erosion drops, bund collapse hitstop + flood camera focus, harvest bursts, and audio.
## Always supports 1x, 2x, and instant Skip reconciliation!

signal playback_started()
signal event_step_played(label: String)
signal harvest_popped(player: int, new_count: int)
signal playback_finished(result: RoundResult)

var diorama: DioramaRoot = null
var audio_manager: Node = null
var speed_mult: float = 1.0

var _playing: bool = false
var _skip_requested: bool = false
var _result: RoundResult = null
var _working_state: GameState = null
var _steps: Array = [] # Array[Array[SimEvent]]
var _step_idx: int = 0
var _timer: float = 0.0


func is_playing() -> bool:
	return _playing


func set_speed(mult: float) -> void:
	speed_mult = 2.0 if mult >= 1.5 else 1.0


func start_playback(before_state: GameState, res: RoundResult) -> void:
	if diorama == null or res == null:
		playback_finished.emit(res)
		return
	_result = res
	_working_state = before_state.clone()
	_steps = _group_by_phase(res.events)
	_step_idx = 0
	_timer = 0.02
	_skip_requested = false
	_playing = true
	diorama.path_overlay.clear_all()
	diorama.water_layer.clear_rain_forecast()
	diorama.hide_active_farmer_beacon()
	diorama.sync_state(_working_state, true)
	playback_started.emit()


func skip_to_end() -> void:
	if not _playing:
		return
	_skip_requested = true
	_finish_playback()


func cancel_playback() -> void:
	_playing = false
	_skip_requested = false
	_result = null
	_steps.clear()
	_step_idx = 0
	if diorama != null:
		diorama.diorama_camera.cancel_event_focus()
		diorama.set_storm_intensity(0.0)
	if audio_manager != null and audio_manager.has_method("set_rain_intensity"):
		audio_manager.call("set_rain_intensity", 0.0)


func _group_by_phase(events: Array[SimEvent]) -> Array:
	var groups: Array = []
	var cur_step: int = -9999
	var bucket: Array[SimEvent] = []
	for ev: SimEvent in events:
		if ev.phase_step != cur_step:
			if not bucket.is_empty():
				groups.append(bucket)
			bucket = []
			cur_step = ev.phase_step
		bucket.append(ev)
	if not bucket.is_empty():
		groups.append(bucket)
	return groups


func _process(delta: float) -> void:
	if not _playing or _skip_requested:
		return
	_timer -= delta * speed_mult
	if _timer > 0.0:
		return
	if _step_idx >= _steps.size():
		_finish_playback()
		return

	var batch: Array = _steps[_step_idx]
	_step_idx += 1
	var delay: float = _execute_batch(batch)
	_timer = delay


func _execute_batch(batch: Array) -> float:
	var has_rain: bool = false
	var has_flow: bool = false
	var has_move: bool = false
	var has_dig: bool = false
	var has_drama: bool = false
	var label: String = ""

	for ev_v: Variant in batch:
		var ev: SimEvent = ev_v
		if audio_manager != null and audio_manager.has_method("play_for_event"):
			audio_manager.call("play_for_event", ev)

		match ev.kind:
			SimTypes.EventKind.FARMER_MOVE:
				has_move = true
				label = "1/4 · Moving & shaping"
				_working_state.set_farmer_pos(ev.player, ev.to_idx)
				var f: FarmerAvatar3D = diorama.get_farmer(ev.player)
				var dest: Vector3 = DioramaMetrics.tile_center_pos(ev.to_idx, _working_state)
				f.walk_to(dest, 0.22 / speed_mult)
			SimTypes.EventKind.FARMER_BLOCKED:
				has_move = true
				label = "1/4 · Path blocked"
				diorama.get_farmer(ev.player).set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED, 0.45)
				diorama.terrain.trigger_wobble(ev.to_idx)
				_spawn_popup(ev.to_idx, "Blocked", Color("#FFE0D8"), Color("#6B1E14"))
			SimTypes.EventKind.ACTION_DIG:
				has_dig = true
				label = "1/4 · Digging"
				_working_state.tile_height[ev.to_idx] = ev.after_val
				diorama.terrain.set_tile_height_anim(ev.to_idx, ev.after_val)
				if ev.player != SimTypes.PlayerId.NONE:
					var f: FarmerAvatar3D = diorama.get_farmer(ev.player)
					f.face_toward(DioramaMetrics.tile_center_pos(ev.to_idx, _working_state))
					f.set_anim(FarmerAvatar3D.AnimState.DIG, 0.34)
				_spawn_popup(ev.to_idx, "−1", Color("#DCF3FF"), Color("#124663"))
			SimTypes.EventKind.ACTION_RAISE:
				has_dig = true
				label = "1/4 · Raising"
				_working_state.tile_height[ev.to_idx] = ev.after_val
				diorama.terrain.set_tile_height_anim(ev.to_idx, ev.after_val)
				if ev.player != SimTypes.PlayerId.NONE:
					var f: FarmerAvatar3D = diorama.get_farmer(ev.player)
					f.face_toward(DioramaMetrics.tile_center_pos(ev.to_idx, _working_state))
					f.set_anim(FarmerAvatar3D.AnimState.CARRY_SOIL, 0.34)
				_spawn_popup(ev.to_idx, "+1", Color("#FFF0E4"), Color("#7E2F14"))
			SimTypes.EventKind.ACTION_CANCEL:
				has_dig = true
				label = "1/4 · Edits canceled"
				diorama.terrain.trigger_wobble(ev.to_idx)
				_spawn_popup(ev.to_idx, "Canceled", Color("#FFF4D4"), Color("#5C4012"))
			SimTypes.EventKind.ACTION_BLOCKED:
				has_dig = true
				label = "1/4 · Out of reach"
				if ev.player != SimTypes.PlayerId.NONE:
					diorama.get_farmer(ev.player).set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED, 0.40)
			SimTypes.EventKind.RAIN_DROP:
				has_rain = true
				label = "2/4 · Rain falling"
				_working_state.water[ev.to_idx] = ev.after_val
				diorama.water_layer.spawn_splash_ring(DioramaMetrics.tile_center_pos(ev.to_idx, _working_state))
			SimTypes.EventKind.WATER_MOVE:
				has_flow = true
				label = "3/4 · Water flowing"
				_working_state.water[ev.from_idx] = maxi(0, _working_state.water[ev.from_idx] - ev.amount)
				_working_state.water[ev.to_idx] = _working_state.water[ev.to_idx] + ev.amount
				if batch.size() <= 16:
					diorama.water_layer.spawn_flow_arc(
						DioramaMetrics.tile_center_pos(ev.from_idx, _working_state),
						DioramaMetrics.tile_center_pos(ev.to_idx, _working_state)
					)
			SimTypes.EventKind.WATER_DRAIN:
				has_flow = true
				label = "3/4 · Draining"
				_working_state.water[ev.from_idx] = maxi(0, _working_state.water[ev.from_idx] - ev.amount)
				diorama.water_layer.spawn_splash_ring(DioramaMetrics.tile_center_pos(ev.from_idx, _working_state), Color("#9CE3FA"))
			SimTypes.EventKind.EROSION:
				has_dig = true
				label = "4/4 · Channel eroded"
				_working_state.tile_height[ev.to_idx] = ev.after_val
				diorama.terrain.set_tile_height_anim(ev.to_idx, ev.after_val)
				diorama.terrain.trigger_wobble(ev.to_idx)
				_spawn_popup(ev.to_idx, "Eroded −1", Color("#DCF3FF"), Color("#123F5C"))
			SimTypes.EventKind.BUND_STRESS:
				has_drama = true
				label = "4/4 · Wall stressed"
				_working_state.bund_pressure[ev.to_idx] = ev.after_val
				diorama.terrain.trigger_wobble(ev.to_idx)
				_spawn_popup(ev.to_idx, "Cracked", Color("#FFEBA8"), Color("#6B3E09"))
			SimTypes.EventKind.BUND_BREAK:
				has_drama = true
				label = "4/4 · Wall collapsed"
				_working_state.tile_height[ev.to_idx] = ev.after_val
				_working_state.bund_pressure[ev.to_idx] = 0
				diorama.terrain.set_tile_height_anim(ev.to_idx, ev.after_val)
				diorama.terrain.trigger_wobble(ev.to_idx)
				diorama.diorama_camera.focus_event_tile(DioramaMetrics.tile_center_pos(ev.to_idx, _working_state), 0.72)
				diorama.water_layer.spawn_splash_ring(DioramaMetrics.tile_center_pos(ev.to_idx, _working_state), Color("#FFD154"))
				_spawn_popup(ev.to_idx, "Break −2", Color("#FFD8B0"), Color("#6B1E0B"))
			SimTypes.EventKind.FIELD_GROW:
				label = "4/4 · Crop grew"
				_working_state.crop_stage[ev.to_idx] = ev.after_val
				_working_state.water[ev.to_idx] = maxi(0, _working_state.water[ev.to_idx] - 1)
				_spawn_popup(ev.to_idx, "Grow", Color("#DCFAD2"), Color("#1E4D1B"))
			SimTypes.EventKind.FIELD_HARVEST:
				has_drama = true
				label = "4/4 · Harvest!"
				_working_state.crop_stage[ev.to_idx] = 0
				_working_state.water[ev.to_idx] = maxi(0, _working_state.water[ev.to_idx] - 1)
				if ev.player == SimTypes.PlayerId.P1 or ev.player == SimTypes.PlayerId.P2:
					_working_state.harvests[ev.player - 1] += 1
					diorama.get_farmer(ev.player).set_anim(FarmerAvatar3D.AnimState.CELEBRATE, 0.70)
					harvest_popped.emit(ev.player, _working_state.harvests[ev.player - 1])
				diorama.crops.spawn_harvest_burst(DioramaMetrics.tile_center_pos(ev.to_idx, _working_state))
				_spawn_popup(ev.to_idx, "+1 Harvest", Color("#FFE88A"), Color("#5B3A08"))
			SimTypes.EventKind.FIELD_DRY:
				label = "4/4 · Field dry"
				_working_state.crop_stage[ev.to_idx] = ev.after_val
				_spawn_popup(ev.to_idx, "Dry", Color("#FDECD2"), Color("#69461E"))
			SimTypes.EventKind.FIELD_FLOOD:
				has_drama = true
				label = "4/4 · Field flooded"
				_working_state.crop_stage[ev.to_idx] = 0
				if ev.player == SimTypes.PlayerId.P1 or ev.player == SimTypes.PlayerId.P2:
					diorama.get_farmer(ev.player).set_anim(FarmerAvatar3D.AnimState.DISAPPOINTED, 0.60)
				diorama.diorama_camera.focus_event_tile(DioramaMetrics.tile_center_pos(ev.to_idx, _working_state), 0.75)
				_spawn_popup(ev.to_idx, "Flooded!", Color("#FFD0CA"), Color("#7F1D1D"))

	if has_rain or has_flow:
		diorama.set_storm_intensity(0.95)
		if audio_manager != null and audio_manager.has_method("set_rain_intensity"):
			audio_manager.call("set_rain_intensity", 0.85)
	elif label.begins_with("4/4 · Harvest") or label.begins_with("4/4 · Crop grew"):
		diorama.set_storm_intensity(0.0)
		if audio_manager != null and audio_manager.has_method("set_rain_intensity"):
			audio_manager.call("set_rain_intensity", 0.12)

	diorama.sync_state(_working_state, false)
	if label != "":
		event_step_played.emit(label)

	if has_drama:
		return 0.56
	if has_rain:
		return 0.42
	if has_move:
		return 0.25
	if has_dig:
		return 0.28
	if has_flow:
		# Adaptive tempo so long cascades never drag!
		return 0.09 if _steps.size() > 14 else 0.18
	return 0.14


func _spawn_popup(tile_idx: int, text: String, fill_col: Color, outline_col: Color) -> void:
	if diorama == null or _working_state == null or tile_idx < 0 or tile_idx >= _working_state.get_size():
		return
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 50
	lbl.pixel_size = 0.0085
	lbl.modulate = fill_col
	lbl.outline_modulate = outline_col
	lbl.outline_size = 14
	var base: Vector3 = DioramaMetrics.tile_center_pos(tile_idx, _working_state)
	var wy: float = DioramaMetrics.water_surface_y(int(_working_state.tile_height[tile_idx]), int(_working_state.water[tile_idx]))
	lbl.position = Vector3(base.x, maxf(base.y, wy) + 0.42, base.z)
	diorama.add_child(lbl)
	var dur: float = 0.92 / maxf(1.0, speed_mult)
	var tw: Tween = lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 0.95, dur).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw.chain().tween_callback(lbl.queue_free)


func _finish_playback() -> void:
	_playing = false
	diorama.diorama_camera.cancel_event_focus()
	diorama.set_storm_intensity(0.0)
	if audio_manager != null and audio_manager.has_method("set_rain_intensity"):
		audio_manager.call("set_rain_intensity", 0.08)
	if _result != null and _result.state != null:
		diorama.sync_state(_result.state, true)
	playback_finished.emit(_result)
