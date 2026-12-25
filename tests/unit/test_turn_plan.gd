extends RefCounted
## Unit tests for interleaved TurnCommand validation, simultaneous tick resolution,
## fizzles, riding elevation changes, preview isolation, farmer carryover, and SaveManager v2 migration.


func _make_state(base_h: int = 1) -> GameState:
	var s := GameState.new()
	s.map_id = "test_plan"
	s.initialize_arrays(8, 10)
	s.base_height.fill(base_h)
	s.tile_height.fill(base_h)
	s.set_farmer_pos(SimTypes.PlayerId.P1, s.get_idx(5, 3))
	s.set_farmer_pos(SimTypes.PlayerId.P2, s.get_idx(2, 3))
	return s


func _bal() -> BalanceConfig:
	return DataLoader.load_balance()


func test_interleaved_dig_then_climb(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var cliff: int = s.get_idx(4, 3)
	s.tile_height[cliff] = 3 # initially diff 2 -> blocked!
	var plan: Array[TurnCommand] = [
		TurnCommand.dig(cliff),    # lowers 3 -> 2 (now diff 1!)
		TurnCommand.move(cliff),   # climbs onto 2
		TurnCommand.raise(s.get_idx(3, 3)), # adjacent raise
	]
	var check: Dictionary = Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, plan, bal)
	t.assert_true(bool(check["ok"]), "dig-then-climb interleaved plan valid: %s" % str(check["error"]))
	t.assert_eq(int(check["steps_used"]), 1, "1 step used")
	t.assert_eq(int(check["actions_used"]), 2, "2 actions used")
	t.assert_eq(int(check["end_pos"]), cliff, "farmer ends on lowered cliff")

	var res: RoundResult = Simulation.resolve_round_plans(s, plan, [], bal, true, 0)
	t.assert_eq(int(res.state.tile_height[cliff]), 2, "cliff lowered to 2")
	t.assert_eq(res.state.get_farmer_pos(SimTypes.PlayerId.P1), cliff, "farmer climbed onto cliff")
	t.assert_eq(int(res.state.tile_height[s.get_idx(3, 3)]), 2, "neighbor raised to 2")
	t.assert_eq(s.get_farmer_pos(SimTypes.PlayerId.P1), s.get_idx(5, 3), "original state unmutated")


func test_validation_rejects_illegal_plans(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	# Non-adjacent dig rejected
	var far_dig: Array[TurnCommand] = [TurnCommand.dig(s.get_idx(0, 0))]
	t.assert_false(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, far_dig, bal)["ok"]), "non-adjacent dig rejected")

	# Standing-tile dig rejected
	var self_dig: Array[TurnCommand] = [TurnCommand.dig(s.get_idx(5, 3))]
	t.assert_false(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, self_dig, bal)["ok"]), "self tile dig rejected")

	# Duplicate action on same tile rejected
	var dup_dig: Array[TurnCommand] = [TurnCommand.dig(s.get_idx(4, 3)), TurnCommand.dig(s.get_idx(4, 3))]
	t.assert_false(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, dup_dig, bal)["ok"]), "duplicate tile action rejected")

	# Exceeding 6 steps rejected
	var too_far: Array[TurnCommand] = [
		TurnCommand.move(s.get_idx(5, 4)),
		TurnCommand.move(s.get_idx(5, 5)),
		TurnCommand.move(s.get_idx(5, 6)),
		TurnCommand.move(s.get_idx(5, 7)),
		TurnCommand.move(s.get_idx(4, 7)),
		TurnCommand.move(s.get_idx(3, 7)),
		TurnCommand.move(s.get_idx(2, 7)),
	]
	t.assert_false(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, too_far, bal)["ok"]), "7th step rejected")

	# Exceeding 3 actions rejected
	var four_acts: Array[TurnCommand] = [
		TurnCommand.dig(s.get_idx(4, 3)),
		TurnCommand.dig(s.get_idx(6, 3)),
		TurnCommand.dig(s.get_idx(5, 2)),
		TurnCommand.dig(s.get_idx(5, 4)),
	]
	t.assert_false(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, four_acts, bal)["ok"]), "4th action rejected")

	# Partial/empty plan allowed (prevents soft-lock when trapped)
	var empty_plan: Array[TurnCommand] = []
	t.assert_true(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, empty_plan, bal)["ok"]), "empty plan allowed")


func test_simultaneous_wall_raise_fizzles_move_only(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var mid: int = s.get_idx(4, 3)
	s.tile_height[mid] = 2 # initially diff 1 from P1(5,3) at h=1
	s.set_farmer_pos(SimTypes.PlayerId.P1, s.get_idx(5, 3))
	s.set_farmer_pos(SimTypes.PlayerId.P2, s.get_idx(3, 3))

	# Tick 0: P2 raises mid (2->3), P1 tries to step onto mid -> fizzles!
	# Tick 1: P1 executes another valid action adjacent to (5,3) -> still succeeds!
	var p1_plan: Array[TurnCommand] = [
		TurnCommand.move(mid),
		TurnCommand.dig(s.get_idx(5, 4)),
	]
	var p2_plan: Array[TurnCommand] = [
		TurnCommand.raise(mid),
	]
	var res: RoundResult = Simulation.resolve_round_plans(s, p1_plan, p2_plan, bal, true, 0)
	t.assert_eq(int(res.state.tile_height[mid]), 3, "P2 raised mid to 3")
	t.assert_eq(res.state.get_farmer_pos(SimTypes.PlayerId.P1), s.get_idx(5, 3), "P1 move fizzled and stayed at (5,3)")
	t.assert_eq(int(res.state.tile_height[s.get_idx(5, 4)]), 0, "P1 subsequent valid dig still executed")

	var saw_blocked: bool = false
	for ev: SimEvent in res.events:
		if ev.kind == SimTypes.EventKind.FARMER_BLOCKED and ev.player == SimTypes.PlayerId.P1:
			saw_blocked = true
	t.assert_true(saw_blocked, "FARMER_BLOCKED event emitted")


func test_farmer_rides_elevation_when_dug_underneath(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(2)
	var p1_tile: int = s.get_idx(4, 3)
	s.set_farmer_pos(SimTypes.PlayerId.P1, p1_tile)
	s.set_farmer_pos(SimTypes.PlayerId.P2, s.get_idx(4, 4))
	s.tile_height[s.get_idx(3, 3)] = 3 # initially diff 1 from P1(h=2)

	# Tick 0: P2 digs under P1 (2 -> 1). Tick 1: P1 tries to climb to (3,3) h=3 (now diff 2!) -> fizzles!
	var res: RoundResult = Simulation.resolve_round_plans(
		s,
		[TurnCommand.move(s.get_idx(4, 3)), TurnCommand.move(s.get_idx(3, 3))],
		[TurnCommand.dig(p1_tile)],
		bal,
		true,
		0
	)
	t.assert_eq(int(res.state.tile_height[p1_tile]), 1, "P1 tile lowered beneath farmer")
	t.assert_eq(res.state.get_farmer_pos(SimTypes.PlayerId.P1), p1_tile, "P1 stays on lowered tile & cannot climb diff 2")


func test_preview_isolation_and_carryover_hash(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var plan: Array[TurnCommand] = [
		TurnCommand.move(s.get_idx(5, 4)),
		TurnCommand.dig(s.get_idx(4, 4)),
	]
	var prev: RoundResult = Simulation.preview_turn_plan(s, SimTypes.PlayerId.P1, plan, bal, 0)
	var live: RoundResult = Simulation.resolve_round_plans(s, plan, [], bal, true, 0)
	t.assert_eq(prev.state.state_hash(), live.state.state_hash(), "preview matches solo resolution bit-for-bit")
	t.assert_eq(live.state.get_farmer_pos(SimTypes.PlayerId.P1), s.get_idx(5, 4), "farmer position carries over")

	# Two farmers can share the exact same tile!
	var shared: int = s.get_idx(4, 3)
	s.set_farmer_pos(SimTypes.PlayerId.P1, s.get_idx(5, 3))
	s.set_farmer_pos(SimTypes.PlayerId.P2, s.get_idx(3, 3))
	var share_res: RoundResult = Simulation.resolve_round_plans(
		s, [TurnCommand.move(shared)], [TurnCommand.move(shared)], bal, true, 0
	)
	t.assert_eq(share_res.state.get_farmer_pos(SimTypes.PlayerId.P1), shared, "P1 on shared tile")
	t.assert_eq(share_res.state.get_farmer_pos(SimTypes.PlayerId.P2), shared, "P2 on same shared tile")


func test_save_manager_v1_to_v2_migration(t: RefCounted) -> void:
	var path: String = "user://test_mig_v1_v2.json"
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"schema_version": 1,
		"tutorial_completed": ["01_dig_and_flow"],
		"settings": {"sfx_enabled": false, "anim_speed": 2},
		"stats": {"matches_played": 7, "crops_harvested": 42},
		"active_match": {"mode": "solo_ai", "state": {"round_index": 5}},
	}))
	f.close()

	var sm := SaveManager.new(path)
	sm.load_save()
	t.assert_false(sm.last_load_recovered, "v1 migration is NOT treated as corruption")
	t.assert_eq(sm.last_migrated_from_version, 1, "records migrated from v1")
	t.assert_eq(int(sm.data["schema_version"]), 2, "upgraded to schema v2")
	t.assert_true(sm.is_tutorial_completed("01_dig_and_flow"), "tutorial progress preserved")
	t.assert_false(bool(sm.get_setting("sfx_enabled", true)), "sfx setting preserved")
	t.assert_eq(int(sm.get_setting("anim_speed", 1)), 2, "anim speed preserved")
	t.assert_eq(int((sm.data["stats"] as Dictionary)["crops_harvested"]), 42, "stats preserved")
	t.assert_false(sm.has_active_match(), "incompatible v1 mid-match draft cleared cleanly")
	t.assert_false(sm.is_live_tour_completed(), "live_tour_completed defaults false")

	# Clean up test file
	var abs_p: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_p)
