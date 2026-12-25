extends RefCounted
## Unit tests for field growth, drying, flooding, harvests, victory, tie-breaks, and determinism.


func _make_bal() -> BalanceConfig:
	return DataLoader.load_balance()


func _make_isolated_field_state(owner: int, initial_w: int, initial_stage: int) -> Dictionary:
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	var f_idx: int = s.get_idx(4, 4)
	s.tile_type[f_idx] = SimTypes.TileType.FIELD
	s.tile_owner[f_idx] = owner
	s.water[f_idx] = initial_w
	s.crop_stage[f_idx] = initial_stage
	# Surround with rock so water stays exact on the field through FlowSolver.
	for rc: Vector2i in [Vector2i(3, 4), Vector2i(5, 4), Vector2i(4, 3), Vector2i(4, 5)]:
		s.tile_type[s.get_idx(rc.x, rc.y)] = SimTypes.TileType.ROCK
	return {"state": s, "idx": f_idx}


func test_field_dry_floors_at_zero(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	var d1: Dictionary = _make_isolated_field_state(SimTypes.PlayerId.P1, 0, 2)
	var r1: RoundResult = Simulation.resolve_round(d1["state"], [], [], bal)
	t.assert_eq(int(r1.state.crop_stage[int(d1["idx"])]), 1, "dry field decreases crop_stage 2 -> 1")

	var d0: Dictionary = _make_isolated_field_state(SimTypes.PlayerId.P1, 0, 0)
	var r0: RoundResult = Simulation.resolve_round(d0["state"], [], [], bal)
	t.assert_eq(int(r0.state.crop_stage[int(d0["idx"])]), 0, "dry field floors crop_stage at 0")


func test_field_grow_buffer_and_harvest(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	# Water=2 grows by 1, consumes 1, leaves buffer water=1.
	var d2: Dictionary = _make_isolated_field_state(SimTypes.PlayerId.P1, 2, 0)
	var idx: int = int(d2["idx"])
	var r1: RoundResult = Simulation.resolve_round(d2["state"], [], [], bal)
	t.assert_eq(r1.state.water[idx], 1, "water=2 leaves buffer of 1")
	t.assert_eq(int(r1.state.crop_stage[idx]), 1, "crop grows 0 -> 1")
	t.assert_eq(r1.crops_consumed_this_round, 1, "consumes 1 water")

	# Next round with buffer water=1 grows 1 -> 2 and empties field.
	var r2: RoundResult = Simulation.resolve_round(r1.state, [], [], bal)
	t.assert_eq(r2.state.water[idx], 0, "water=1 consumes to 0")
	t.assert_eq(int(r2.state.crop_stage[idx]), 2, "crop grows 1 -> 2")

	# Water=1 at stage=2 triggers harvest and resets crop_stage to 0.
	r2.state.water[idx] = 1
	var r3: RoundResult = Simulation.resolve_round(r2.state, [], [], bal)
	t.assert_eq(r3.state.harvests[0], 1, "P1 harvests increments to 1")
	t.assert_eq(int(r3.state.crop_stage[idx]), 0, "crop_stage resets to 0 on harvest")
	var got_harvest: bool = false
	for ev: SimEvent in r3.events:
		if ev.kind == SimTypes.EventKind.FIELD_HARVEST and ev.from_idx == idx:
			got_harvest = true
	t.assert_true(got_harvest, "FIELD_HARVEST event emitted")


func test_field_flood_destroys_crop_without_consuming_water(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	var d: Dictionary = _make_isolated_field_state(SimTypes.PlayerId.P2, 3, 2)
	var idx: int = int(d["idx"])
	var res: RoundResult = Simulation.resolve_round(d["state"], [], [], bal)
	t.assert_eq(int(res.state.crop_stage[idx]), 0, "flood resets crop_stage to 0")
	t.assert_eq(res.state.water[idx], 3, "flood does NOT consume standing water")
	t.assert_eq(res.crops_consumed_this_round, 0, "zero crop consumption during flood")
	var got_flood: bool = false
	for ev: SimEvent in res.events:
		if ev.kind == SimTypes.EventKind.FIELD_FLOOD and ev.from_idx == idx:
			got_flood = true
	t.assert_true(got_flood, "FIELD_FLOOD event emitted")


func test_simultaneous_8_plus_exact_higher_score_wins(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	s.harvests = PackedInt32Array([8, 9])
	s.round_index = 10
	var info: Dictionary = Simulation.check_winner(s, bal)
	t.assert_true(bool(info["finished"]), "game finishes when harvests >= 8")
	t.assert_eq(int(info["winner"]), SimTypes.PlayerId.P2, "9 harvests beats 8 harvests")
	t.assert_eq(str(info["tie_break"]), "harvests", "decided by exact harvests")


func test_round_15_tie_break_cascade_and_draw(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	s.round_index = 15
	s.harvests = PackedInt32Array([5, 5])
	# Fields for P1 and P2
	var p1_f: int = s.get_idx(8, 2)
	var p2_f: int = s.get_idx(1, 5)
	s.tile_type[p1_f] = SimTypes.TileType.FIELD
	s.tile_owner[p1_f] = SimTypes.PlayerId.P1
	s.tile_type[p2_f] = SimTypes.TileType.FIELD
	s.tile_owner[p2_f] = SimTypes.PlayerId.P2

	# Round 15 has NOT ended yet -> check_winner says unfinished at round_index=15.
	t.assert_false(bool(Simulation.check_winner(s, bal)["finished"]), "round 15 still active before advancing")

	# After round 15 resolves, round_index becomes 16 -> tie-break cascade!
	# Case 1: crop_stage wins (P1 stage 2 vs P2 stage 1)
	s.round_index = 16
	s.crop_stage[p1_f] = 2
	s.crop_stage[p2_f] = 1
	var tb_crop: Dictionary = Simulation.check_winner(s, bal)
	t.assert_true(bool(tb_crop["finished"]), "ends after round 15")
	t.assert_eq(int(tb_crop["winner"]), SimTypes.PlayerId.P1, "crop_stage tie-break selects P1")
	t.assert_eq(str(tb_crop["tie_break"]), "crop_stage", "tie_break reports crop_stage")

	# Case 2: equal crop_stage, watered_fields wins (P2 has water=2, P1 has water=0)
	s.crop_stage[p1_f] = 1
	s.crop_stage[p2_f] = 1
	s.water[p1_f] = 0
	s.water[p2_f] = 2
	var tb_wf: Dictionary = Simulation.check_winner(s, bal)
	t.assert_eq(int(tb_wf["winner"]), SimTypes.PlayerId.P2, "watered_fields tie-break selects P2")
	t.assert_eq(str(tb_wf["tie_break"]), "watered_fields", "tie_break reports watered_fields")

	# Case 3: both equal -> Draw (0)
	s.water[p1_f] = 1
	s.water[p2_f] = 2
	var tb_draw: Dictionary = Simulation.check_winner(s, bal)
	t.assert_eq(int(tb_draw["winner"]), SimTypes.PlayerId.NONE, "tied across all metrics yields Draw (0)")
	t.assert_eq(str(tb_draw["tie_break"]), "draw", "tie_break reports draw")


func test_determinism_hash_and_serialization_roundtrip(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	var map_def: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	var s1: GameState = map_def.create_initial_state(bal, 777)
	var s2: GameState = map_def.create_initial_state(bal, 777)
	t.assert_eq(s1.state_hash(), s2.state_hash(), "same seed yields identical initial hash")

	var a1: Array[PlayerAction] = [
		PlayerAction.create(7, 2, 8, SimTypes.ActionKind.DIG),
		PlayerAction.create(6, 3, 8, SimTypes.ActionKind.RAISE),
		PlayerAction.create(5, 4, 8, SimTypes.ActionKind.DIG),
	]
	var a2: Array[PlayerAction] = [
		PlayerAction.create(2, 5, 8, SimTypes.ActionKind.DIG),
		PlayerAction.create(3, 4, 8, SimTypes.ActionKind.RAISE),
		PlayerAction.create(4, 3, 8, SimTypes.ActionKind.DIG),
	]
	# Ensure rock skipped gracefully or valid soil chosen (twin_terraces (3,4) is rock -> pick (3,2))
	a2[1] = PlayerAction.create(3, 2, 8, SimTypes.ActionKind.RAISE)
	a1[1] = PlayerAction.create(6, 5, 8, SimTypes.ActionKind.RAISE)

	for _r: int in range(6):
		s1 = Simulation.resolve_round(s1, a1, a2, bal, true).state
		s2 = Simulation.resolve_round(s2, a1, a2, bal, false).state
		t.assert_eq(s1.state_hash(), s2.state_hash(), "record_events true vs false must yield identical hash")

	var roundtrip: GameState = GameState.from_dict(s1.to_dict())
	t.assert_eq(roundtrip.state_hash(), s1.state_hash(), "to_dict/from_dict preserves exact state_hash")
	t.assert_eq(
		s1.total_water() + s1.drained_water_total + s1.crops_consumed_total + s1.evaporated_water_total,
		s1.rain_total,
		"global water conservation holds over 6 rounds"
	)
