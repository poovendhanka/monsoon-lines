extends RefCounted
## Unit tests for PlanController interleaved draft flow, move-leg undo,
## non-softlock confirm nudge, preview isolation, and v2 save round-trip.


func test_plan_controller_tap_move_dig_undo_preview_and_save(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var mdef: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	var pc := PlanController.new()
	pc.start_pass_and_play(mdef, bal, "res://data/maps/twin_terraces.json", 555)

	var p1_start: int = pc.state.get_farmer_pos(SimTypes.PlayerId.P1) # (8,3)
	t.assert_true(p1_start >= 0, "P1 spawned")

	# Tap adjacent soil (7,3) -> opens bubble with Step/Dig/Raise options!
	var goal_move: int = pc.state.get_idx(7, 3)
	var m_resp: Dictionary = pc.try_tap_tile(goal_move)
	t.assert_eq(str(m_resp["result"]), "open_action", "tap adjacent soil opens Step/Dig/Raise bubble")
	t.assert_true(bool(m_resp["can_step"]), "bubble allows stepping onto (7,3)")
	t.assert_true(pc.step_onto(goal_move), "step_onto moves farmer 1 step")
	var snap1: Dictionary = pc.get_draft_snapshot()
	t.assert_eq(int(snap1["pos"]), goal_move, "draft pos updated to (7,3)")
	t.assert_eq(int(snap1["steps_used"]), 1, "1 step used")

	# Tap adjacent soil (7,4) -> opens clay action bubble!
	var soil_nb: int = pc.state.get_idx(7, 4)
	var a_resp: Dictionary = pc.try_tap_tile(soil_nb)
	t.assert_eq(str(a_resp["result"]), "open_action", "tap adjacent soil opens bubble")
	t.assert_true(pc.set_action_at(soil_nb, TurnCommand.Kind.RAISE), "queue raise")

	# Preview must not mutate live state
	var pre_hash: int = pc.state.state_hash()
	var pr: RoundResult = pc.build_preview()
	t.assert_true(pr != null, "preview succeeds")
	t.assert_eq(pc.state.state_hash(), pre_hash, "preview never mutates live state")
	pc.close_preview()

	# Unused actions nudge reported without hard-blocking confirm
	t.assert_true(pc.has_unused_reachable_actions(), "nudge detects remaining reachable shovels")

	# Undo action, then undo move leg cleanly
	t.assert_true(pc.undo_last(), "undo action")
	t.assert_eq(int(pc.get_draft_snapshot()["acts_used"]), 0, "action removed")
	t.assert_true(pc.undo_last(), "undo move leg")
	t.assert_eq(int(pc.get_draft_snapshot()["pos"]), p1_start, "returned to spawn")

	# Distant reachable tile auto-pathfinds in a single tap!
	var far_resp: Dictionary = pc.try_tap_tile(pc.state.get_idx(7, 5))
	t.assert_eq(str(far_resp["result"]), "moved", "distant tap auto-paths immediately")
	t.assert_true(int(pc.get_draft_snapshot()["steps_used"]) >= 2, "multi-step path queued")
	pc.undo_last()

	# Round-trip v2 save with draft plan + farmer_pos
	pc.step_onto(goal_move)
	pc.set_action_at(soil_nb, TurnCommand.Kind.RAISE)
	var out: Dictionary = pc.confirm_turn()
	t.assert_eq(str(out["action"]), "handover", "P1 confirm triggers handover")

	var sm := SaveManager.new("user://test_plan_ctrl_save.json")
	sm.save_active_match(pc.to_save_dict())
	var sm2 := SaveManager.new("user://test_plan_ctrl_save.json")
	sm2.load_save()
	var pc2 := PlanController.new()
	t.assert_true(pc2.load_from_save_dict(sm2.get_active_match(), bal), "v2 save loads cleanly")
	t.assert_true(pc2.handover_active, "resumed Pass & Play stays masked behind handover")
	t.assert_eq(pc2.p1_locked_plan.size(), 2, "P1 locked plan preserved")
	t.assert_eq(pc2.state.get_farmer_pos(SimTypes.PlayerId.P1), p1_start, "farmer pos preserved")

	var abs_p: String = ProjectSettings.globalize_path("user://test_plan_ctrl_save.json")
	if FileAccess.file_exists("user://test_plan_ctrl_save.json"):
		DirAccess.remove_absolute(abs_p)
