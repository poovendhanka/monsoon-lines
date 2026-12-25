extends RefCounted
## Unit tests for action validation, simultaneous deltas, clamping, and cancellation.


func _make_blank_state(base_h: int = 2) -> GameState:
	var s := GameState.new()
	s.map_id = "test_actions"
	s.initialize_arrays(8, 10)
	s.base_height.fill(base_h)
	s.tile_height.fill(base_h)
	s.tile_type[s.get_idx(0, 0)] = SimTypes.TileType.ROCK
	s.tile_type[s.get_idx(9, 7)] = SimTypes.TileType.FIELD
	s.tile_owner[s.get_idx(9, 7)] = SimTypes.PlayerId.P1
	return s


func _make_balance() -> BalanceConfig:
	return DataLoader.load_balance()


func test_dig_dig_clamps_to_zero(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_balance()
	var s: GameState = _make_blank_state(1)
	var idx: int = s.get_idx(4, 4)
	var res: RoundResult = Simulation.resolve_round(
		s,
		[PlayerAction.new(idx, SimTypes.ActionKind.DIG)],
		[PlayerAction.new(idx, SimTypes.ActionKind.DIG)],
		bal
	)
	t.assert_eq(int(res.state.tile_height[idx]), 0, "Dig+Dig from height 1 clamps to 0")
	t.assert_eq(int(s.tile_height[idx]), 1, "original state must not be mutated")
	var found_dig: bool = false
	for ev: SimEvent in res.events:
		if ev.kind == SimTypes.EventKind.ACTION_DIG and ev.from_idx == idx:
			found_dig = true
			t.assert_eq(ev.amount, -2, "combined dig delta should be -2")
			t.assert_eq(ev.player, SimTypes.PlayerId.NONE, "joint action reports NONE player")
	t.assert_true(found_dig, "ACTION_DIG event emitted")


func test_raise_raise_clamps_to_four(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_balance()
	var s: GameState = _make_blank_state(3)
	var idx: int = s.get_idx(4, 4)
	var res: RoundResult = Simulation.resolve_round(
		s,
		[PlayerAction.new(idx, SimTypes.ActionKind.RAISE)],
		[PlayerAction.new(idx, SimTypes.ActionKind.RAISE)],
		bal
	)
	t.assert_eq(int(res.state.tile_height[idx]), 4, "Raise+Raise from height 3 clamps to 4")
	var found_raise: bool = false
	for ev: SimEvent in res.events:
		if ev.kind == SimTypes.EventKind.ACTION_RAISE and ev.from_idx == idx:
			found_raise = true
			t.assert_eq(ev.amount, 2, "combined raise delta should be +2")
	t.assert_true(found_raise, "ACTION_RAISE event emitted")


func test_dig_raise_cancels_without_touching_bund_state(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_balance()
	var s: GameState = _make_blank_state(0)
	var idx: int = s.get_idx(4, 4)
	s.tile_height[idx] = 2
	s.bund_pressure[idx] = 1
	var res: RoundResult = Simulation.resolve_round(
		s,
		[PlayerAction.new(idx, SimTypes.ActionKind.DIG)],
		[PlayerAction.new(idx, SimTypes.ActionKind.RAISE)],
		bal
	)
	t.assert_eq(int(res.state.tile_height[idx]), 2, "DIG+RAISE leaves height unchanged")
	# No neighbor has water >= 3, so Phase 5 resets pressure normally; verify cancel event emitted
	var found_cancel: bool = false
	for ev: SimEvent in res.events:
		if ev.kind == SimTypes.EventKind.ACTION_CANCEL and ev.from_idx == idx:
			found_cancel = true
			t.assert_eq(ev.amount, 0, "cancel delta must be 0")
	t.assert_true(found_cancel, "ACTION_CANCEL event emitted")

	# Also verify with wet neighbor contained in a pocket that pressure is preserved and progresses to collapse (not reset by cancel).
	s.water[s.get_idx(4, 3)] = 3
	for rc: Vector2i in [Vector2i(3, 3), Vector2i(5, 3), Vector2i(4, 2)]:
		s.tile_type[s.get_idx(rc.x, rc.y)] = SimTypes.TileType.ROCK
	var res_wet: RoundResult = Simulation.resolve_round(
		s,
		[PlayerAction.new(idx, SimTypes.ActionKind.DIG)],
		[PlayerAction.new(idx, SimTypes.ActionKind.RAISE)],
		bal
	)
	t.assert_eq(int(res_wet.state.tile_height[idx]), 0, "cancelled actions leave stressed bund intact so pressure 1->2 collapses -2")
	t.assert_eq(int(res_wet.state.bund_pressure[idx]), 0, "collapse resets bund_pressure to 0")


func test_validation_rejects_rock_field_duplicate_and_wrong_count(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_balance()
	var s: GameState = _make_blank_state(1)

	var valid: Dictionary = Simulation.validate_actions(s, SimTypes.PlayerId.P1, [
		PlayerAction.create(2, 2, 8, SimTypes.ActionKind.DIG),
		PlayerAction.create(2, 3, 8, SimTypes.ActionKind.RAISE),
		PlayerAction.create(2, 4, 8, SimTypes.ActionKind.DIG),
	], bal)
	t.assert_true(bool(valid["ok"]), "3 distinct soil actions should be valid")

	var rock_res: Dictionary = Simulation.validate_actions(s, SimTypes.PlayerId.P1, [
		PlayerAction.create(0, 0, 8, SimTypes.ActionKind.DIG),
		PlayerAction.create(2, 3, 8, SimTypes.ActionKind.RAISE),
		PlayerAction.create(2, 4, 8, SimTypes.ActionKind.DIG),
	], bal)
	t.assert_false(bool(rock_res["ok"]), "rock target must be rejected")

	var field_res: Dictionary = Simulation.validate_actions(s, SimTypes.PlayerId.P1, [
		PlayerAction.create(9, 7, 8, SimTypes.ActionKind.RAISE),
		PlayerAction.create(2, 3, 8, SimTypes.ActionKind.RAISE),
		PlayerAction.create(2, 4, 8, SimTypes.ActionKind.DIG),
	], bal)
	t.assert_false(bool(field_res["ok"]), "field target must be rejected")

	var dup_res: Dictionary = Simulation.validate_actions(s, SimTypes.PlayerId.P1, [
		PlayerAction.create(2, 2, 8, SimTypes.ActionKind.DIG),
		PlayerAction.create(2, 2, 8, SimTypes.ActionKind.RAISE),
		PlayerAction.create(2, 4, 8, SimTypes.ActionKind.DIG),
	], bal)
	t.assert_false(bool(dup_res["ok"]), "duplicate tile by same player must be rejected")

	var count_res: Dictionary = Simulation.validate_actions(s, SimTypes.PlayerId.P1, [
		PlayerAction.create(2, 2, 8, SimTypes.ActionKind.DIG),
		PlayerAction.create(2, 3, 8, SimTypes.ActionKind.RAISE),
	], bal)
	t.assert_false(bool(count_res["ok"]), "wrong action count must be rejected")

	# Tutorial override allows fewer actions when configured.
	s.actions_per_round_override = 2
	var override_res: Dictionary = Simulation.validate_actions(s, SimTypes.PlayerId.P1, [
		PlayerAction.create(2, 2, 8, SimTypes.ActionKind.DIG),
		PlayerAction.create(2, 3, 8, SimTypes.ActionKind.RAISE),
	], bal)
	t.assert_true(bool(override_res["ok"]), "actions_per_round_override=2 allows 2 actions")
