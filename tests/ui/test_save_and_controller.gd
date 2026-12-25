extends RefCounted
## Headless UI/App logic tests for SaveManager, MatchController, preview isolation,
## handover/privacy masking, and PlaybackAnimator completion.


func _load_twin() -> Dictionary:
	var bal: BalanceConfig = DataLoader.load_balance("res://data/balance.json")
	var mdef: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	return {"balance": bal, "map": mdef}


func _find_soil_tiles(state: GameState, count: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in range(state.get_size()):
		if state.tile_type[i] == SimTypes.TileType.SOIL and state.is_outflow[i] == 0:
			out.append(i)
			if out.size() >= count:
				break
	return out


func _cleanup_test_file(path: String) -> void:
	var abs_p: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_p)
	var tmp_p: String = SaveManager._derive_tmp_path(path)
	if FileAccess.file_exists(tmp_p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_p))


func test_save_manager_atomic_roundtrip(t: Object) -> void:
	var path: String = "user://test_save_roundtrip_v1.json"
	_cleanup_test_file(path)

	var sm := SaveManager.new(path)
	sm.set_setting("sfx_enabled", false, false)
	sm.set_setting("anim_speed", 2, false)
	sm.set_setting("show_height_numerals", false, true)
	sm.mark_tutorial_completed("01_dig_and_flow")
	sm.record_match_stats(SimTypes.PlayerId.P1, 4, 1, 8)

	var loaded := _load_twin()
	var ctrl := MatchController.new()
	ctrl.start_pass_and_play(loaded["map"], loaded["balance"], "res://data/maps/twin_terraces.json", 777)
	var soils: Array[int] = _find_soil_tiles(ctrl.state, 3)
	ctrl.set_draft_action(soils[0], SimTypes.ActionKind.DIG)
	ctrl.set_draft_action(soils[1], SimTypes.ActionKind.RAISE)
	ctrl.set_draft_action(soils[2], SimTypes.ActionKind.DIG)
	var step: Dictionary = ctrl.confirm_current_player()
	t.assert_eq(str(step["action"]), "handover", "P1 confirm triggers handover")
	var saved_ok: bool = sm.save_active_match(ctrl.to_save_dict())
	t.assert_true(saved_ok, "atomic save succeeds")
	t.assert_false(FileAccess.file_exists(SaveManager._derive_tmp_path(path)), "tmp file renamed away")

	var sm2 := SaveManager.new(path)
	sm2.load_save()
	t.assert_false(sm2.last_load_recovered, "clean save does not trigger recovery")
	t.assert_eq(bool(sm2.get_setting("sfx_enabled", true)), false, "sfx_enabled persisted")
	t.assert_eq(int(sm2.get_setting("anim_speed", 1)), 2, "anim_speed persisted")
	t.assert_eq(bool(sm2.get_setting("show_height_numerals", true)), false, "show_height_numerals persisted")
	t.assert_true(sm2.is_tutorial_completed("01_dig_and_flow"), "tutorial completion persisted")
	t.assert_true(sm2.has_active_match(), "active_match persisted")

	var ctrl2 := MatchController.new()
	var resumed: bool = ctrl2.load_from_save_dict(sm2.get_active_match(), loaded["balance"])
	t.assert_true(resumed, "controller resumes saved match")
	t.assert_eq(ctrl2.current_planning_player, SimTypes.PlayerId.P2, "resumed on P2 turn")
	t.assert_eq(ctrl2.p1_locked_actions.size(), 3, "P1 locked actions restored")
	t.assert_true(ctrl2.handover_active, "privacy curtain active on resume with P1 locked actions")
	t.assert_eq(ctrl2.state.state_hash(), ctrl.state.state_hash(), "state hash exact match after save/load")

	_cleanup_test_file(path)


func test_save_manager_corruption_recovery(t: Object) -> void:
	var path: String = "user://test_save_corrupt_v1.json"
	_cleanup_test_file(path)

	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{not valid json ::: !!!")
	f.close()

	var sm := SaveManager.new(path)
	sm.load_save()
	t.assert_true(sm.last_load_recovered, "corruption recovery flagged")
	t.assert_true(sm.last_backup_path != "", "corrupt save backed up")
	t.assert_false(sm.has_active_match(), "active_match reset to null")
	t.assert_eq(int(sm.get_setting("anim_speed", 1)), 1, "settings reset to defaults")
	if sm.last_backup_path != "" and FileAccess.file_exists(sm.last_backup_path):
		DirAccess.remove_absolute(sm.last_backup_path)

	# Schema mismatch recovery
	var f2: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f2.store_string("{\"schema_version\": 99, \"settings\": {}}")
	f2.close()
	var sm2 := SaveManager.new(path)
	sm2.load_save()
	t.assert_true(sm2.last_load_recovered, "schema mismatch recovered")
	if sm2.last_backup_path != "" and FileAccess.file_exists(sm2.last_backup_path):
		DirAccess.remove_absolute(sm2.last_backup_path)

	_cleanup_test_file(path)


func test_controller_draft_undo_clear_and_validation(t: Object) -> void:
	var loaded := _load_twin()
	var ctrl := MatchController.new()
	ctrl.start_pass_and_play(loaded["map"], loaded["balance"], "res://data/maps/twin_terraces.json", 101)
	var soils: Array[int] = _find_soil_tiles(ctrl.state, 4)

	# Reject rock tile if present
	for i: int in range(ctrl.state.get_size()):
		if ctrl.state.tile_type[i] == SimTypes.TileType.ROCK:
			var bad: Dictionary = ctrl.set_draft_action(i, SimTypes.ActionKind.DIG)
			t.assert_false(bool(bad["ok"]), "cannot terraform rock")
			break
		if ctrl.state.tile_type[i] == SimTypes.TileType.FIELD:
			var bad_f: Dictionary = ctrl.set_draft_action(i, SimTypes.ActionKind.RAISE)
			t.assert_false(bool(bad_f["ok"]), "cannot terraform field")

	t.assert_false(ctrl.can_confirm(), "cannot confirm with 0 actions")
	t.assert_true(bool(ctrl.set_draft_action(soils[0], SimTypes.ActionKind.DIG)["ok"]), "queue 1")
	t.assert_true(bool(ctrl.set_draft_action(soils[0], SimTypes.ActionKind.RAISE)["ok"]), "replace same tile")
	t.assert_eq(ctrl.draft_actions.size(), 1, "replace does not duplicate count")
	t.assert_eq(ctrl.get_draft_action_at(soils[0]), SimTypes.ActionKind.RAISE, "kind replaced to RAISE")

	t.assert_true(bool(ctrl.set_draft_action(soils[1], SimTypes.ActionKind.DIG)["ok"]), "queue 2")
	t.assert_true(bool(ctrl.set_draft_action(soils[2], SimTypes.ActionKind.DIG)["ok"]), "queue 3")
	t.assert_true(ctrl.can_confirm(), "can confirm with 3 actions")

	var over: Dictionary = ctrl.set_draft_action(soils[3], SimTypes.ActionKind.DIG)
	t.assert_false(bool(over["ok"]), "4th distinct action rejected")

	t.assert_true(ctrl.undo_last_action(), "undo works")
	t.assert_eq(ctrl.draft_actions.size(), 2, "undo drops to 2")
	t.assert_false(ctrl.can_confirm(), "cannot confirm with 2 actions")

	ctrl.clear_draft_actions()
	t.assert_eq(ctrl.draft_actions.size(), 0, "clear removes all queued actions")


func test_preview_isolation_and_annotations(t: Object) -> void:
	var loaded := _load_twin()
	var ctrl := MatchController.new()
	ctrl.start_pass_and_play(loaded["map"], loaded["balance"], "res://data/maps/twin_terraces.json", 303)
	var before_hash: int = ctrl.state.state_hash()
	var soils: Array[int] = _find_soil_tiles(ctrl.state, 2)
	ctrl.set_draft_action(soils[0], SimTypes.ActionKind.DIG)
	ctrl.set_draft_action(soils[1], SimTypes.ActionKind.RAISE)

	var p_out: Dictionary = ctrl.build_preview()
	t.assert_true(bool(p_out["ok"]), "preview succeeds on partial draft")
	t.assert_true(ctrl.preview_active, "preview_active set")
	t.assert_false(ctrl.can_confirm(), "cannot confirm while preview overlay open")
	t.assert_eq(ctrl.state.state_hash(), before_hash, "live state strictly unmutated by preview")
	var p_res: RoundResult = p_out["result"] as RoundResult
	t.assert_ne(p_res.state.state_hash(), before_hash, "preview result reflects simulated round")

	ctrl.close_preview()
	t.assert_false(ctrl.preview_active, "preview closed cleanly")
	t.assert_eq(ctrl.state.state_hash(), before_hash, "live state still unmutated after closing preview")


func test_pass_play_turn_flow_and_privacy_mask(t: Object) -> void:
	var loaded := _load_twin()
	var ctrl := MatchController.new()
	ctrl.start_pass_and_play(loaded["map"], loaded["balance"], "res://data/maps/twin_terraces.json", 555)
	var soils: Array[int] = _find_soil_tiles(ctrl.state, 6)

	ctrl.set_draft_action(soils[0], SimTypes.ActionKind.DIG)
	ctrl.set_draft_action(soils[1], SimTypes.ActionKind.RAISE)
	ctrl.set_draft_action(soils[2], SimTypes.ActionKind.DIG)

	# Pause mask while P1 drafting
	t.assert_true(ctrl.raise_privacy_mask(), "privacy mask activates in Pass & Play")
	t.assert_true(ctrl.handover_active, "handover curtain raised on pause")
	t.assert_eq(ctrl.handover_target_player, SimTypes.PlayerId.P1, "masks for active P1")
	ctrl.dismiss_handover()
	t.assert_false(ctrl.handover_active, "dismiss clears curtain")

	# P1 confirms -> handover to P2 with draft cleared
	var s1: Dictionary = ctrl.confirm_current_player()
	t.assert_eq(str(s1["action"]), "handover", "P1 triggers handover")
	t.assert_eq(ctrl.current_planning_player, SimTypes.PlayerId.P2, "now P2 planning")
	t.assert_eq(ctrl.draft_actions.size(), 0, "P1 draft hidden/cleared from active draft")
	t.assert_true(ctrl.handover_active, "curtain seals P1 moves")
	ctrl.dismiss_handover()

	# P2 drafts & confirms -> resolve round
	ctrl.set_draft_action(soils[3], SimTypes.ActionKind.DIG)
	ctrl.set_draft_action(soils[4], SimTypes.ActionKind.RAISE)
	ctrl.set_draft_action(soils[5], SimTypes.ActionKind.DIG)
	var s2: Dictionary = ctrl.confirm_current_player()
	t.assert_eq(str(s2["action"]), "resolve", "P2 confirm triggers resolution")

	var before_round: int = ctrl.state.round_index
	var res: RoundResult = ctrl.apply_resolution(s2["p1_actions"], s2["p2_actions"])
	t.assert_eq(ctrl.state.round_index, before_round + 1, "round incremented")
	t.assert_eq(ctrl.p1_locked_actions.size(), 0, "locked actions cleared after resolution")

	# Verify PlaybackAnimator completes cleanly and matches final state hash
	var anim := PlaybackAnimator.new()
	var completed_hash: Array[int] = [0]
	anim.playback_finished.connect(func(fs: GameState) -> void:
		completed_hash[0] = fs.state_hash()
	)
	anim.start(loaded["map"].create_initial_state(loaded["balance"], 555), res, null, null, 2.0, false)
	t.assert_true(anim.is_playing or res.events.is_empty(), "animator started")
	var guard: int = 0
	while anim.is_playing and guard < 2000:
		anim._process(0.05)
		guard += 1
	t.assert_false(anim.is_playing, "animator finished within bounded time")
	t.assert_eq(completed_hash[0], res.state.state_hash(), "playback final state hash matches simulation")
	anim.free()

	var next_step: String = ctrl.finish_round_playback(res)
	t.assert_eq(next_step, "handover", "after resolution, P&P raises handover for next round P1")
	t.assert_eq(ctrl.handover_target_player, SimTypes.PlayerId.P1, "next handover targets P1")


func test_solo_ai_await_signal(t: Object) -> void:
	var loaded := _load_twin()
	var ctrl := MatchController.new()
	ctrl.start_solo_ai(loaded["map"], loaded["balance"], "hard", "res://data/maps/twin_terraces.json", 888)
	var soils: Array[int] = _find_soil_tiles(ctrl.state, 3)
	ctrl.set_draft_action(soils[0], SimTypes.ActionKind.DIG)
	ctrl.set_draft_action(soils[1], SimTypes.ActionKind.RAISE)
	ctrl.set_draft_action(soils[2], SimTypes.ActionKind.DIG)
	var step: Dictionary = ctrl.confirm_current_player()
	t.assert_eq(str(step["action"]), "await_ai", "solo mode dispatches async AI")
	t.assert_false(ctrl.raise_privacy_mask(), "privacy mask disabled in Solo vs AI")


func test_tutorial_controller_integration(t: Object) -> void:
	if not ResourceLoader.exists("res://src/data/tutorial_loader.gd"):
		t.assert_true(true, "TutorialLoader absent")
		return
	var bal: BalanceConfig = DataLoader.load_balance("res://data/balance.json")
	# Tutorial 4: bund starts raised at h=2 with pressure=1
	var t4: Dictionary = TutorialLoader.load_tutorial("res://data/tutorials/04_bund_break.json")
	t.assert_true(bool(t4["ok"]), "tutorial 4 loads")
	var ctrl4 := MatchController.new()
	t.assert_true(ctrl4.start_tutorial(t4, bal, "res://data/tutorials/04_bund_break.json"), "start tutorial 4")
	var bund_idx: int = ctrl4.state.get_idx(4, 3)
	t.assert_eq(int(ctrl4.state.tile_height[bund_idx]), 2, "tutorial 4 initial bund height applied")
	t.assert_eq(int(ctrl4.state.bund_pressure[bund_idx]), 1, "tutorial 4 initial bund pressure applied")
	t.assert_true(ctrl4.state.is_bund(bund_idx), "tutorial 4 bund tile recognized as structural bund")
	var g4: Array = t4["golden_solution"][0]
	var acts4: Array[PlayerAction] = TutorialLoader.actions_from_step(g4, ctrl4.state.width)
	for a: PlayerAction in acts4:
		ctrl4.set_draft_action(a.tile_idx, a.kind)
	var step4: Dictionary = ctrl4.confirm_current_player()
	var res4: RoundResult = ctrl4.apply_resolution(step4["p1_actions"], step4["p2_actions"])
	t.assert_eq(ctrl4.finish_round_playback(res4), "tutorial_win", "tutorial 4 golden wins via MatchController")

	# Tutorial 3: 2-round cumulative erosion progress
	var t3: Dictionary = TutorialLoader.load_tutorial("res://data/tutorials/03_erosion_channels.json")
	var ctrl3 := MatchController.new()
	t.assert_true(ctrl3.start_tutorial(t3, bal, "res://data/tutorials/03_erosion_channels.json"), "start tutorial 3")
	for r_i: int in range(t3["golden_solution"].size()):
		var acts3: Array[PlayerAction] = TutorialLoader.actions_from_step(t3["golden_solution"][r_i], ctrl3.state.width)
		for a: PlayerAction in acts3:
			ctrl3.set_draft_action(a.tile_idx, a.kind)
		var st3: Dictionary = ctrl3.confirm_current_player()
		var res3: RoundResult = ctrl3.apply_resolution(st3["p1_actions"], st3["p2_actions"])
		var outcome: String = ctrl3.finish_round_playback(res3)
		if r_i == 0:
			t.assert_eq(outcome, "planning", "tutorial 3 continues to round 2")
		else:
			t.assert_eq(outcome, "tutorial_win", "tutorial 3 golden wins on round 2")


func test_worker_thread_ai_integration(t: Object) -> void:
	if not ResourceLoader.exists("res://src/ai/ai_player.gd") or not ResourceLoader.exists("res://src/ai/ai_profile.gd"):
		t.assert_true(true, "AI module absent")
		return
	var loaded := _load_twin()
	var bal: BalanceConfig = loaded["balance"]
	var mdef: MapDefinition = loaded["map"]
	var prof_script: GDScript = load("res://src/ai/ai_profile.gd")
	var ai_script: GDScript = load("res://src/ai/ai_player.gd")
	var profiles: Dictionary = prof_script.call("load_profiles")
	t.assert_true(profiles.has("easy") and profiles.has("hard"), "AI profiles easy & hard loaded")

	for diff: String in ["easy", "hard"]:
		var ctrl := MatchController.new()
		ctrl.start_solo_ai(mdef, bal, diff, "res://data/maps/twin_terraces.json", 4242)
		var soils: Array[int] = _find_soil_tiles(ctrl.state, 3)
		for s_idx: int in soils:
			ctrl.set_draft_action(s_idx, SimTypes.ActionKind.DIG)
		var step: Dictionary = ctrl.confirm_current_player()
		t.assert_eq(str(step["action"]), "await_ai", "solo %s dispatches await_ai" % diff)

		var st_clone: GameState = ctrl.state.clone()
		var bal_clone: BalanceConfig = bal.clone()
		var result_box: Array = []
		var task_id: int = WorkerThreadPool.add_task(func() -> void:
			var acts: Variant = ai_script.call("choose_actions", diff, st_clone, SimTypes.PlayerId.P2, bal_clone, profiles, -1, 4242)
			result_box.append(acts)
		)
		WorkerThreadPool.wait_for_task_completion(task_id)
		t.assert_eq(result_box.size(), 1, "worker thread returned result for %s" % diff)
		var p2_acts: Array = result_box[0]
		var valid: Dictionary = Simulation.validate_actions(ctrl.state, SimTypes.PlayerId.P2, p2_acts, bal)
		t.assert_true(bool(valid["ok"]), "AI %s actions valid (%s)" % [diff, str(valid["error"])])
		var res: RoundResult = ctrl.apply_resolution(step["p1_actions"], p2_acts)
		t.assert_eq(res.state.round_index, 2, "round resolved cleanly with AI %s" % diff)


