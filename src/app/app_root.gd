class_name AppRoot
extends Control
## Main application root orchestrating screens, MatchController, SaveManager,
## PlaybackAnimator, WorkerThreadPool AI tasks, TutorialLoader, AudioManager,
## safe-area insets, and pause auto-masking.

var save_manager: SaveManager = null
var balance: BalanceConfig = null
var controller: MatchController = null
var animator: PlaybackAnimator = null
var audio_manager: Node = null

var _maps_cache: Array[Dictionary] = [] # [{path, def: MapDefinition}]
var _tutorials_cache: Array[Dictionary] = [] # [{path, meta, completed}]
var _ai_profiles: Dictionary = {}
var _ai_player_script: GDScript = null

# Screens
var _title_screen: TitleScreen = null
var _setup_sheet: SetupSheet = null
var _gameplay_screen: GameplayScreen = null
var _handover_curtain: HandoverCurtain = null
var _result_screen: ResultScreen = null
var _settings_modal: SettingsModal = null
var _rules_modal: RulesModal = null

# Async AI tracking
var _ai_task_id: int = -1
var _ai_pending_p1_actions: Array[PlayerAction] = []
var _ai_result_ready: bool = false
var _ai_result_actions: Array = []
var _ai_mutex: Mutex = Mutex.new()

# Last resolution / tutorial tracking
var _last_round_result: RoundResult = null
var _hint_shown: bool = false
var _current_tut_path: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	save_manager = SaveManager.new()
	save_manager.load_save()
	balance = DataLoader.load_balance()
	controller = MatchController.new()

	animator = PlaybackAnimator.new()
	animator.name = "PlaybackAnimator"
	animator.phase_changed.connect(_on_playback_phase_changed)
	animator.playback_finished.connect(_on_playback_finished)
	add_child(animator)

	_init_audio_manager()
	_load_maps()
	_load_ai_profiles()
	_refresh_tutorials_cache()
	_build_screens()
	_apply_safe_area_insets()
	_apply_settings_to_systems()
	_show_title()


func _init_audio_manager() -> void:
	if not ResourceLoader.exists("res://src/audio/audio_manager.gd"):
		return
	var script_res: Variant = load("res://src/audio/audio_manager.gd")
	if script_res is GDScript:
		var inst: Variant = (script_res as GDScript).new()
		if inst is Node:
			audio_manager = inst as Node
			audio_manager.name = "AudioManager"
			add_child(audio_manager)


func _load_maps() -> void:
	_maps_cache.clear()
	var paths: Array[String] = DataLoader.list_maps()
	for p: String in paths:
		var mdef: MapDefinition = DataLoader.load_map(p)
		if mdef != null:
			_maps_cache.append({"path": p, "def": mdef})


func _load_ai_profiles() -> void:
	if ResourceLoader.exists("res://src/ai/ai_player.gd"):
		var p_res: Variant = load("res://src/ai/ai_player.gd")
		if p_res is GDScript:
			_ai_player_script = p_res as GDScript
	if not ResourceLoader.exists("res://src/ai/ai_profile.gd"):
		return
	var script_res: Variant = load("res://src/ai/ai_profile.gd")
	if script_res is GDScript and (script_res as GDScript).has_method("load_profiles"):
		var loaded: Variant = (script_res as GDScript).call("load_profiles")
		if loaded is Dictionary:
			_ai_profiles = loaded as Dictionary


func _refresh_tutorials_cache() -> void:
	_tutorials_cache.clear()
	if not ResourceLoader.exists("res://src/data/tutorial_loader.gd"):
		return
	var script_res: Variant = load("res://src/data/tutorial_loader.gd")
	if script_res is GDScript and (script_res as GDScript).has_method("list_tutorials"):
		var raw_list: Variant = (script_res as GDScript).call("list_tutorials")
		if raw_list is Array:
			for item: Variant in raw_list:
				if item is Dictionary:
					var d: Dictionary = item
					var meta: Dictionary = d.get("meta", d)
					var tut_id: String = str(meta.get("id", d.get("id", "")))
					var tut_path: String = str(d.get("path", ""))
					_tutorials_cache.append({
						"path": tut_path,
						"meta": meta,
						"completed": save_manager.is_tutorial_completed(tut_id),
					})


func _build_screens() -> void:
	_title_screen = TitleScreen.new()
	_title_screen.continue_requested.connect(_on_continue_match)
	_title_screen.solo_requested.connect(func() -> void:
		_play_ui_tap()
		_setup_sheet.open_solo(_maps_cache)
		_show_only(_setup_sheet)
	)
	_title_screen.pass_play_requested.connect(func() -> void:
		_play_ui_tap()
		_setup_sheet.open_pnp(_maps_cache)
		_show_only(_setup_sheet)
	)
	_title_screen.tutorial_requested.connect(func() -> void:
		_play_ui_tap()
		_refresh_tutorials_cache()
		_setup_sheet.open_tutorials(_tutorials_cache)
		_show_only(_setup_sheet)
	)
	_title_screen.settings_requested.connect(func() -> void:
		_play_ui_tap()
		_settings_modal.open_with_settings(save_manager.get_settings())
	)
	_title_screen.rules_requested.connect(func() -> void:
		_play_ui_tap()
		_rules_modal.visible = true
	)
	add_child(_title_screen)

	_setup_sheet = SetupSheet.new()
	_setup_sheet.back_requested.connect(func() -> void:
		_play_ui_tap()
		_show_title()
	)
	_setup_sheet.start_solo_requested.connect(_on_start_solo)
	_setup_sheet.start_pnp_requested.connect(_on_start_pnp)
	_setup_sheet.start_tutorial_requested.connect(_on_start_tutorial)
	add_child(_setup_sheet)

	_gameplay_screen = GameplayScreen.new()
	_gameplay_screen.tile_tapped.connect(_on_tile_tapped)
	_gameplay_screen.action_chosen.connect(_on_action_chosen)
	_gameplay_screen.action_canceled.connect(_on_action_canceled)
	_gameplay_screen.undo_pressed.connect(_on_undo)
	_gameplay_screen.clear_pressed.connect(_on_clear)
	_gameplay_screen.preview_pressed.connect(_on_preview_pressed)
	_gameplay_screen.confirm_pressed.connect(_on_confirm_pressed)
	_gameplay_screen.preview_step_pressed.connect(_on_preview_step)
	_gameplay_screen.preview_replay_pressed.connect(_on_preview_replay)
	_gameplay_screen.preview_back_pressed.connect(_on_preview_back)
	_gameplay_screen.playback_speed_toggled.connect(_on_playback_speed_toggled)
	_gameplay_screen.playback_skip_pressed.connect(_on_playback_skip)
	_gameplay_screen.rain_round_toggled.connect(func(off: int, active: bool) -> void:
		_play_ui_tap()
		_gameplay_screen.board_view.set_rain_highlight(off, active)
	)
	_gameplay_screen.hint_toggled.connect(func(active: bool) -> void:
		_play_ui_tap()
		_hint_shown = active
		_gameplay_screen.board_view.set_tutorial_highlights(
			controller.get_tutorial_highlight_indices() if active else ([] as Array[int])
		)
	)
	_gameplay_screen.tutorial_reset_pressed.connect(func() -> void:
		_play_ui_tap()
		_on_start_tutorial(_current_tut_path)
	)
	_gameplay_screen.menu_resume.connect(func() -> void: _play_ui_tap())
	_gameplay_screen.menu_rules.connect(func() -> void:
		_play_ui_tap()
		_rules_modal.visible = true
	)
	_gameplay_screen.menu_settings.connect(func() -> void:
		_play_ui_tap()
		_settings_modal.open_with_settings(save_manager.get_settings())
	)
	_gameplay_screen.menu_quit.connect(_on_quit_to_menu)
	add_child(_gameplay_screen)

	_result_screen = ResultScreen.new()
	_result_screen.rematch_requested.connect(_on_rematch)
	_result_screen.next_tutorial_requested.connect(_on_next_tutorial)
	_result_screen.menu_requested.connect(func() -> void:
		_play_ui_tap()
		_show_title()
	)
	add_child(_result_screen)

	_handover_curtain = HandoverCurtain.new()
	_handover_curtain.confirmed.connect(_on_handover_confirmed)
	add_child(_handover_curtain)

	_settings_modal = SettingsModal.new()
	_settings_modal.setting_changed.connect(_on_setting_changed)
	_settings_modal.closed.connect(func() -> void:
		_play_ui_tap()
		_settings_modal.visible = false
	)
	add_child(_settings_modal)

	_rules_modal = RulesModal.new()
	_rules_modal.closed.connect(func() -> void:
		_play_ui_tap()
		_rules_modal.visible = false
	)
	add_child(_rules_modal)


func _apply_safe_area_insets() -> void:
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var top_px: float = 0.0
	var bot_px: float = 0.0
	if win_size.y > 0 and safe.size.y > 0 and safe.size.y <= win_size.y:
		var scale_y: float = size.y / float(win_size.y) if size.y > 0.0 else 1.0
		top_px = maxf(0.0, float(safe.position.y) * scale_y)
		bot_px = maxf(0.0, float(win_size.y - safe.end.y) * scale_y)
		top_px = clampf(top_px, 0.0, 120.0)
		bot_px = clampf(bot_px, 0.0, 100.0)
	_title_screen.apply_safe_area(top_px, bot_px)
	_setup_sheet.apply_safe_area(top_px, bot_px)
	_gameplay_screen.apply_safe_area(top_px, bot_px)
	_handover_curtain.apply_safe_area(top_px, bot_px)
	_result_screen.apply_safe_area(top_px, bot_px)


func _apply_settings_to_systems() -> void:
	var show_h: bool = bool(save_manager.get_setting("show_height_numerals", true))
	_gameplay_screen.board_view.set_show_height_numerals(show_h)
	var spd: int = int(save_manager.get_setting("anim_speed", 1))
	animator.set_speed(float(spd))
	_gameplay_screen.set_speed_label(spd)
	if audio_manager != null and is_instance_valid(audio_manager):
		if audio_manager.has_method("set_sfx_enabled"):
			audio_manager.call("set_sfx_enabled", bool(save_manager.get_setting("sfx_enabled", true)))
		if audio_manager.has_method("set_music_enabled"):
			audio_manager.call("set_music_enabled", bool(save_manager.get_setting("music_enabled", true)))


func _show_only(target: Control) -> void:
	_title_screen.visible = (target == _title_screen)
	_setup_sheet.visible = (target == _setup_sheet)
	_gameplay_screen.visible = (target == _gameplay_screen)
	_result_screen.visible = (target == _result_screen)
	if target != _gameplay_screen:
		_handover_curtain.hide_curtain()
		_gameplay_screen.hide_popover()


func _show_title() -> void:
	_cancel_ai_task_if_running()
	if audio_manager != null and is_instance_valid(audio_manager) and audio_manager.has_method("set_rain_intensity"):
		audio_manager.call("set_rain_intensity", 0.0)
	_refresh_tutorials_cache()
	_title_screen.refresh(
		save_manager.has_active_match(),
		save_manager.get_active_match_round(),
		save_manager.get_tutorial_completed_count(),
		maxi(4, _tutorials_cache.size())
	)
	_show_only(_title_screen)


func _find_map(path: String) -> MapDefinition:
	for e: Dictionary in _maps_cache:
		if str(e["path"]) == path:
			return e["def"] as MapDefinition
	if not _maps_cache.is_empty():
		return _maps_cache[0]["def"] as MapDefinition
	return null


func _on_start_pnp(map_path: String) -> void:
	_play_ui_tap()
	var mdef: MapDefinition = _find_map(map_path)
	if mdef == null:
		return
	controller.start_pass_and_play(mdef, balance, map_path)
	save_manager.save_active_match(controller.to_save_dict())
	_enter_gameplay()


func _on_start_solo(map_path: String, difficulty: String) -> void:
	_play_ui_tap()
	var mdef: MapDefinition = _find_map(map_path)
	if mdef == null:
		return
	controller.start_solo_ai(mdef, balance, difficulty, map_path)
	save_manager.save_active_match(controller.to_save_dict())
	_enter_gameplay()


func _on_start_tutorial(tut_path: String) -> void:
	_play_ui_tap()
	if not ResourceLoader.exists("res://src/data/tutorial_loader.gd"):
		return
	var tl: GDScript = load("res://src/data/tutorial_loader.gd")
	var bundle_v: Variant = tl.call("load_tutorial", tut_path)
	if not (bundle_v is Dictionary):
		return
	var bundle: Dictionary = bundle_v
	if not bool(bundle.get("ok", false)):
		push_error("Failed to load tutorial: %s" % str(bundle.get("error", "")))
		return
	_current_tut_path = tut_path
	controller.start_tutorial(bundle, balance, tut_path)
	_hint_shown = false
	_enter_gameplay()


func _on_continue_match() -> void:
	_play_ui_tap()
	var saved: Dictionary = save_manager.get_active_match()
	if controller.load_from_save_dict(saved, balance):
		_enter_gameplay()
		if controller.handover_active:
			_play_seal_sfx()
			_handover_curtain.show_for_player(controller.handover_target_player, controller.handover_subtitle)


func _enter_gameplay() -> void:
	_show_only(_gameplay_screen)
	_gameplay_screen.board_view.clear_fx()
	_gameplay_screen.board_view.set_preview_overlay(false)
	_gameplay_screen.board_view.set_tutorial_highlights([] as Array[int])
	_gameplay_screen.rain_ribbon.clear_highlight()
	_gameplay_screen.configure_tutorial_banner(controller.mode == MatchController.MODE_TUTORIAL, controller.tutorial_meta)
	_sync_gameplay_view()


func _sync_gameplay_view() -> void:
	var st: GameState = controller.state
	_gameplay_screen.board_view.set_state(st, balance)
	_gameplay_screen.board_view.set_queued_actions(controller.draft_actions)
	var max_r_ov: int = controller.tutorial_max_rounds if controller.mode == MatchController.MODE_TUTORIAL else 0
	_gameplay_screen.refresh_hud(st, balance, controller.mode, controller.difficulty, controller.current_planning_player, max_r_ov)
	var spd: int = int(save_manager.get_setting("anim_speed", 1))
	if controller.preview_active:
		_gameplay_screen.set_ui_phase("preview", spd)
	elif animator.is_playing:
		_gameplay_screen.set_ui_phase("playback", spd)
	elif _ai_task_id >= 0:
		_gameplay_screen.set_ui_phase("ai_thinking", spd)
	else:
		_gameplay_screen.set_ui_phase("draft", spd)
		_gameplay_screen.update_draft_pips(controller.draft_actions, controller.required_actions(), controller.current_planning_player)


func _on_tile_tapped(tile_idx: int) -> void:
	if animator.is_playing or controller.preview_active or _ai_task_id >= 0 or _handover_curtain.visible:
		return
	_play_ui_tap()
	var existing: int = controller.get_draft_action_at(tile_idx)
	var rem: int = maxi(0, controller.required_actions() - controller.draft_actions.size())
	_gameplay_screen.show_popover_for_tile(tile_idx, controller.state, balance, existing, rem)


func _on_action_chosen(tile_idx: int, kind: int) -> void:
	var res: Dictionary = controller.set_draft_action(tile_idx, kind)
	if bool(res.get("ok", false)):
		_play_sfx("dig_thud" if kind == SimTypes.ActionKind.DIG else "raise_pat", 1.0, -2.0)
		_haptic(25)
		_gameplay_screen.hide_popover()
		_persist_if_match()
		_sync_gameplay_view()
	else:
		_gameplay_screen.set_status_chip("Cannot place action: %s" % str(res.get("error", "")))


func _on_action_canceled(tile_idx: int) -> void:
	_play_ui_tap()
	controller.remove_draft_action(tile_idx)
	_gameplay_screen.hide_popover()
	_persist_if_match()
	_sync_gameplay_view()


func _on_undo() -> void:
	_play_ui_tap()
	if controller.undo_last_action():
		_gameplay_screen.hide_popover()
		_persist_if_match()
		_sync_gameplay_view()


func _on_clear() -> void:
	_play_ui_tap()
	controller.clear_draft_actions()
	_gameplay_screen.hide_popover()
	_persist_if_match()
	_sync_gameplay_view()


func _on_preview_pressed() -> void:
	_play_ui_tap()
	_gameplay_screen.hide_popover()
	var p_out: Dictionary = controller.build_preview()
	if not bool(p_out.get("ok", false)):
		return
	var p_res: RoundResult = p_out["result"] as RoundResult
	var ann: Dictionary = p_out["annotations"] as Dictionary
	var base_w: PackedInt32Array = ann.get("base_water", PackedInt32Array())
	_gameplay_screen.board_view.set_queued_actions(controller.draft_actions)
	_gameplay_screen.board_view.set_preview_overlay(true, base_w, ann)
	_gameplay_screen.board_view.set_state(p_res.state, balance)
	_gameplay_screen.set_ui_phase("preview", int(save_manager.get_setting("anim_speed", 1)))
	_gameplay_screen.set_status_chip("Forecast: %d drained · %d eroded · %d harvests" % [
		p_res.drained_this_round,
		(ann.get("erosion", []) as Array).size(),
		(ann.get("field_outcomes", {}) as Dictionary).values().count("HARVEST★"),
	])


func _on_preview_step() -> void:
	_play_ui_tap()
	if not controller.preview_active or controller.preview_result == null:
		return
	if not animator.is_playing:
		_gameplay_screen.board_view.set_preview_overlay(false)
		animator.start(controller.state, controller.preview_result, _gameplay_screen.board_view, audio_manager, 1.0, true)
	animator.step_once()


func _on_preview_replay() -> void:
	_play_ui_tap()
	if not controller.preview_active or controller.preview_result == null:
		return
	_gameplay_screen.board_view.set_preview_overlay(false)
	var spd: float = float(save_manager.get_setting("anim_speed", 1))
	animator.start(controller.state, controller.preview_result, _gameplay_screen.board_view, audio_manager, spd, false)


func _on_preview_back() -> void:
	_play_ui_tap()
	if animator.is_playing:
		animator.skip()
	controller.close_preview()
	_gameplay_screen.board_view.clear_fx()
	_gameplay_screen.board_view.set_preview_overlay(false)
	_sync_gameplay_view()


func _on_confirm_pressed() -> void:
	_gameplay_screen.hide_popover()
	var step: Dictionary = controller.confirm_current_player()
	var act: String = str(step.get("action", "error"))
	if act == "handover":
		_play_seal_sfx()
		_haptic(35)
		_persist_if_match()
		_gameplay_screen.board_view.set_queued_actions([])
		_handover_curtain.show_for_player(controller.handover_target_player, controller.handover_subtitle)
	elif act == "resolve":
		var p1_acts: Array = step["p1_actions"]
		var p2_acts: Array = step["p2_actions"]
		_begin_round_resolution(p1_acts, p2_acts)
	elif act == "await_ai":
		_ai_pending_p1_actions = []
		for a: PlayerAction in step["p1_actions"]:
			_ai_pending_p1_actions.append(a)
		_launch_ai_thread()


func _launch_ai_thread() -> void:
	_gameplay_screen.set_ui_phase("ai_thinking", int(save_manager.get_setting("anim_speed", 1)))
	_gameplay_screen.set_status_chip("AI Surveyor is plotting ridges…")
	_ai_result_ready = false
	_ai_result_actions = []

	var st_clone: GameState = controller.state.clone()
	var bal_clone: BalanceConfig = balance.clone()
	var diff_str: String = controller.difficulty
	var profiles_copy: Dictionary = _ai_profiles.duplicate()
	var ai_script_ref: GDScript = _ai_player_script

	_ai_task_id = WorkerThreadPool.add_task(func() -> void:
		var chosen: Array = _compute_ai_actions_threadsafe(ai_script_ref, diff_str, st_clone, bal_clone, profiles_copy)
		_ai_mutex.lock()
		_ai_result_actions = chosen
		_ai_result_ready = true
		_ai_mutex.unlock()
	, false, "MonsoonAI")


func _compute_ai_actions_threadsafe(
	ai_script_ref: GDScript,
	diff_str: String,
	st_clone: GameState,
	bal_clone: BalanceConfig,
	profiles_copy: Dictionary
) -> Array:
	if ai_script_ref != null and ai_script_ref.has_method("choose_actions"):
		var out: Variant = ai_script_ref.call(
			"choose_actions",
			diff_str,
			st_clone,
			SimTypes.PlayerId.P2,
			bal_clone,
			profiles_copy,
			-1,
			-1
		)
		if out is Array:
			return out as Array

	# Graceful fallback if AI module isn't present yet: legal deterministic moves.
	var fallback: Array[PlayerAction] = []
	var need: int = st_clone.get_actions_per_round(bal_clone)
	for i: int in range(st_clone.get_size()):
		if fallback.size() >= need:
			break
		if st_clone.tile_type[i] == SimTypes.TileType.SOIL:
			fallback.append(PlayerAction.new(i, SimTypes.ActionKind.DIG if st_clone.tile_height[i] > 1 else SimTypes.ActionKind.RAISE))
	return fallback


func _process(_delta: float) -> void:
	if _ai_task_id < 0:
		return
	var ready: bool = false
	var chosen: Array = []
	_ai_mutex.lock()
	if _ai_result_ready:
		ready = true
		chosen = _ai_result_actions.duplicate()
		_ai_result_ready = false
	_ai_mutex.unlock()

	if ready:
		WorkerThreadPool.wait_for_task_completion(_ai_task_id)
		_ai_task_id = -1
		_begin_round_resolution(_ai_pending_p1_actions, chosen)


func _cancel_ai_task_if_running() -> void:
	if _ai_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_ai_task_id)
		_ai_task_id = -1


func _begin_round_resolution(p1_acts: Array, p2_acts: Array) -> void:
	var before_state: GameState = controller.state.clone()
	var res: RoundResult = controller.apply_resolution(p1_acts, p2_acts)
	_last_round_result = res
	_persist_if_match()
	_gameplay_screen.board_view.set_queued_actions([])
	_gameplay_screen.board_view.set_preview_overlay(false)
	var spd: float = float(save_manager.get_setting("anim_speed", 1))
	_gameplay_screen.set_ui_phase("playback", int(spd))
	animator.start(before_state, res, _gameplay_screen.board_view, audio_manager, spd, false)


func _on_playback_phase_changed(phase_label: String, detail_text: String) -> void:
	_gameplay_screen.set_status_chip("%s — %s" % [phase_label, detail_text])


func _on_playback_speed_toggled() -> void:
	_play_ui_tap()
	var cur: int = int(save_manager.get_setting("anim_speed", 1))
	var nxt: int = 2 if cur == 1 else 1
	save_manager.set_setting("anim_speed", nxt, true)
	animator.set_speed(float(nxt))
	_gameplay_screen.set_speed_label(nxt)


func _on_playback_skip() -> void:
	_play_ui_tap()
	animator.skip()


func _on_playback_finished(_final_state: GameState) -> void:
	# If we were stepping/replaying inside Preview mode, keep user in Preview overlay!
	if controller.preview_active and controller.preview_result != null:
		var ann: Dictionary = controller.preview_annotations
		var base_w: PackedInt32Array = ann.get("base_water", PackedInt32Array())
		_gameplay_screen.board_view.set_queued_actions(controller.draft_actions)
		_gameplay_screen.board_view.set_preview_overlay(true, base_w, ann)
		_gameplay_screen.board_view.set_state(controller.preview_result.state, balance)
		_gameplay_screen.set_ui_phase("preview", int(save_manager.get_setting("anim_speed", 1)))
		return

	var next_phase: String = controller.finish_round_playback(_last_round_result)
	match next_phase:
		"result":
			save_manager.clear_active_match()
			save_manager.record_match_stats(
				controller.state.winner,
				int(controller.stats_tracker.get("rivers_carved", 0)),
				int(controller.stats_tracker.get("bunds_broken", 0)),
				controller.state.harvests[0] + controller.state.harvests[1]
			)
			_result_screen.show_match_result(controller.state, balance, controller.stats_tracker)
			_show_only(_result_screen)
		"tutorial_win":
			save_manager.mark_tutorial_completed(controller.tutorial_id)
			_refresh_tutorials_cache()
			var has_next: bool = _find_next_tutorial_path() != ""
			_result_screen.show_tutorial_result(
				true,
				str(controller.tutorial_meta.get("title", "Lesson")),
				has_next,
				"Well engineered! You mastered: %s" % str(controller.tutorial_meta.get("rule_tag", ""))
			)
			_show_only(_result_screen)
		"tutorial_retry":
			_result_screen.show_tutorial_result(
				false,
				str(controller.tutorial_meta.get("title", "Lesson")),
				false,
				str(controller.tutorial_meta.get("hint_text", "Try adjusting your elevation plan and check Preview!"))
			)
			_show_only(_result_screen)
		"handover":
			_persist_if_match()
			_sync_gameplay_view()
			_play_seal_sfx()
			_handover_curtain.show_for_player(controller.handover_target_player, controller.handover_subtitle)
		_:
			_persist_if_match()
			_sync_gameplay_view()


func _on_handover_confirmed() -> void:
	_play_ui_tap()
	controller.dismiss_handover()
	_persist_if_match()
	_sync_gameplay_view()


func _on_rematch() -> void:
	_play_ui_tap()
	if controller.mode == MatchController.MODE_TUTORIAL:
		_on_start_tutorial(_current_tut_path)
	elif controller.mode == MatchController.MODE_SOLO_AI:
		_on_start_solo(controller.map_path, controller.difficulty)
	else:
		_on_start_pnp(controller.map_path)


func _on_next_tutorial() -> void:
	_play_ui_tap()
	var nxt: String = _find_next_tutorial_path()
	if nxt != "":
		_on_start_tutorial(nxt)
	else:
		_show_title()


func _find_next_tutorial_path() -> String:
	for i: int in range(_tutorials_cache.size()):
		if str(_tutorials_cache[i].get("path", "")) == _current_tut_path:
			if i + 1 < _tutorials_cache.size():
				return str(_tutorials_cache[i + 1].get("path", ""))
	return ""


func _on_quit_to_menu() -> void:
	_play_ui_tap()
	_persist_if_match()
	_show_title()


func _on_setting_changed(key: String, value: Variant) -> void:
	save_manager.set_setting(key, value, true)
	_apply_settings_to_systems()
	_play_ui_tap()


func _persist_if_match() -> void:
	if controller.mode != MatchController.MODE_TUTORIAL and controller.state != null and not controller.state.finished:
		save_manager.save_active_match(controller.to_save_dict())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if controller != null and controller.mode != MatchController.MODE_TUTORIAL:
			_persist_if_match()
		if save_manager != null and bool(save_manager.get_setting("auto_mask_on_pause", true)):
			if _gameplay_screen != null and _gameplay_screen.visible and not animator.is_playing:
				if controller.raise_privacy_mask():
					_handover_curtain.show_for_player(controller.handover_target_player, controller.handover_subtitle)
	elif what == NOTIFICATION_WM_SIZE_CHANGED:
		if _title_screen != null:
			_apply_safe_area_insets()


func _play_ui_tap() -> void:
	_play_sfx("ui_tap", 1.0, -4.0)


func _play_seal_sfx() -> void:
	_play_sfx("handover_seal", 1.0, -2.0)


func _play_sfx(sfx_name: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if audio_manager != null and is_instance_valid(audio_manager) and audio_manager.has_method("play_sfx"):
		audio_manager.call("play_sfx", sfx_name, pitch, vol_db)


func _haptic(duration_ms: int) -> void:
	if save_manager != null and bool(save_manager.get_setting("haptics_enabled", true)):
		if OS.has_feature("mobile"):
			Input.vibrate_handheld(duration_ms)
