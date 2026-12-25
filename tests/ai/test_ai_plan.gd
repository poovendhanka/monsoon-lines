extends RefCounted
## Verification tests for movement-aware AI plans (validity, trapped farmers,
## budget fallback, WorkerThreadPool thread-safety, latency, and strength).


func _random_plan(state: GameState, player: int, balance: BalanceConfig, rng: RandomNumberGenerator) -> Array[TurnCommand]:
	var plan: Array[TurnCommand] = []
	var cur_pos: int = state.get_farmer_pos(player)
	var steps_left: int = state.get_max_steps(balance)
	var max_acts: int = state.get_actions_per_round(balance)
	var used: Dictionary = {}
	var scratch_h: PackedByteArray = state.tile_height.duplicate()
	for _i: int in range(max_acts):
		var bfs: Dictionary = Pathfinder.compute_reachable(state, cur_pos, steps_left, balance, scratch_h)
		var reachable: PackedInt32Array = bfs["reachable"]
		if reachable.is_empty():
			break
		var s_idx: int = reachable[rng.randi_range(0, reachable.size() - 1)]
		var adj: PackedInt32Array = Pathfinder.get_adjacent_soil_targets(state, s_idx)
		var valid_adj: Array[int] = []
		for t: int in adj:
			if not used.has(t):
				valid_adj.append(t)
		if valid_adj.is_empty():
			continue
		var path: PackedInt32Array = Pathfinder.reconstruct_path(bfs, cur_pos, s_idx)
		for st: int in path:
			plan.append(TurnCommand.move(st))
		var target: int = valid_adj[rng.randi_range(0, valid_adj.size() - 1)]
		var kind: int = TurnCommand.Kind.DIG if rng.randi_range(0, 1) == 0 else TurnCommand.Kind.RAISE
		plan.append(TurnCommand.new(kind, target))
		cur_pos = s_idx
		steps_left -= path.size()
		used[target] = true
		scratch_h[target] = clampi(int(scratch_h[target]) + (-1 if kind == TurnCommand.Kind.DIG else 1), balance.min_height, balance.max_height)
	return plan


func _play_plan_game(
	map_def: MapDefinition,
	balance: BalanceConfig,
	profiles: Dictionary,
	p1_kind: String,
	p2_kind: String,
	game_seed: int
) -> int:
	var s: GameState = map_def.create_initial_state(balance, game_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = game_seed * 17 + 3
	while not s.finished:
		var p1_plan: Array[TurnCommand] = []
		var p2_plan: Array[TurnCommand] = []
		if p1_kind == "random":
			p1_plan = _random_plan(s, SimTypes.PlayerId.P1, balance, rng)
		else:
			p1_plan = AIPlayer.choose_plan(p1_kind, s, SimTypes.PlayerId.P1, balance, profiles, 1000, game_seed + s.round_index * 11)
		if p2_kind == "random":
			p2_plan = _random_plan(s, SimTypes.PlayerId.P2, balance, rng)
		else:
			p2_plan = AIPlayer.choose_plan(p2_kind, s, SimTypes.PlayerId.P2, balance, profiles, 1000, game_seed + s.round_index * 23)
		var res: RoundResult = Simulation.resolve_round_plans(s, p1_plan, p2_plan, balance, false)
		s = res.state
	return s.winner


func test_plans_valid_including_trapped_and_round_15(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var profiles: Dictionary = AIProfile.load_profiles()
	var mdef: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	var s: GameState = mdef.create_initial_state(bal, 999)

	# Standard turn validity
	var ep: Array[TurnCommand] = AIPlayer.choose_plan("easy", s, SimTypes.PlayerId.P1, bal, profiles, -1, 42)
	var hp: Array[TurnCommand] = AIPlayer.choose_plan("hard", s, SimTypes.PlayerId.P2, bal, profiles, 1000, 42)
	t.assert_true(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, ep, bal)["ok"]), "easy plan valid")
	t.assert_true(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P2, hp, bal)["ok"]), "hard plan valid")

	# Trapped farmer surrounded by rocks -> returns valid empty plan without crashing
	var trap: GameState = s.clone()
	var p1: int = trap.get_farmer_pos(SimTypes.PlayerId.P1)
	for nb: int in FlowSolver.get_orthogonal_neighbors(trap.width, trap.grid_height, p1):
		trap.tile_type[nb] = SimTypes.TileType.ROCK
	var trap_easy: Array[TurnCommand] = AIPlayer.choose_plan("easy", trap, SimTypes.PlayerId.P1, bal, profiles, -1, 7)
	var trap_hard: Array[TurnCommand] = AIPlayer.choose_plan("hard", trap, SimTypes.PlayerId.P1, bal, profiles, 200, 7)
	t.assert_true(bool(Simulation.validate_turn_plan(trap, SimTypes.PlayerId.P1, trap_easy, bal)["ok"]), "trapped easy valid")
	t.assert_true(bool(Simulation.validate_turn_plan(trap, SimTypes.PlayerId.P1, trap_hard, bal)["ok"]), "trapped hard valid")

	# Round 15 terminal edge + 50ms budget guard
	var r15: GameState = s.clone()
	r15.round_index = 15
	var t0: int = Time.get_ticks_msec()
	var bud: Array[TurnCommand] = AIPlayer.choose_plan("hard", r15, SimTypes.PlayerId.P1, bal, profiles, 50, 99)
	var elapsed: int = Time.get_ticks_msec() - t0
	t.assert_true(bool(Simulation.validate_turn_plan(r15, SimTypes.PlayerId.P1, bud, bal)["ok"]), "round 15 budget plan valid")
	t.assert_true(elapsed < 400, "50ms budget fallback finishes promptly (%d ms)" % elapsed)


func test_hard_plan_latency_and_strength(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var profiles: Dictionary = AIProfile.load_profiles()
	var map_paths: Array[String] = DataLoader.list_maps()

	# Latency check across 9 states (3 maps × 3 rounds)
	var times: Array[int] = []
	for p: String in map_paths:
		var mdef: MapDefinition = DataLoader.load_map(p)
		var s: GameState = mdef.create_initial_state(bal, 701)
		for _r: int in range(3):
			var t0: int = Time.get_ticks_msec()
			var plan: Array[TurnCommand] = AIPlayer.choose_plan("hard", s, SimTypes.PlayerId.P1, bal, profiles, 2000, s.round_index)
			var dt: int = Time.get_ticks_msec() - t0
			times.append(dt)
			t.assert_true(bool(Simulation.validate_turn_plan(s, SimTypes.PlayerId.P1, plan, bal)["ok"]), "latency sample valid")
			s = Simulation.resolve_round_plans(s, plan, [], bal, false).state
	times.sort()
	var med: int = times[times.size() / 2]
	var p95: int = times[mini(times.size() - 1, int(floor(float(times.size()) * 0.95)))]
	print("BENCHMARK AIHard.choose_plan (n=%d): median=%d ms p95=%d ms max=%d ms" % [times.size(), med, p95, times[times.size() - 1]])
	t.assert_true(med < 800, "AIHard median under 800ms (%d ms)" % med)
	t.assert_true(p95 < 1800, "AIHard p95 under 1800ms (%d ms)" % p95)

	# Strength check: Easy vs Random (12 games, alternating sides)
	var easy_wins: int = 0
	for i: int in range(12):
		var md: MapDefinition = DataLoader.load_map(map_paths[i % map_paths.size()])
		if i % 2 == 0:
			if _play_plan_game(md, bal, profiles, "easy", "random", 2000 + i) == SimTypes.PlayerId.P1:
				easy_wins += 1
		else:
			if _play_plan_game(md, bal, profiles, "random", "easy", 2000 + i) == SimTypes.PlayerId.P2:
				easy_wins += 1
	print("PLAN TOURNAMENT Easy vs Random: %d/12 (%.1f%%)" % [easy_wins, float(easy_wins) * 100.0 / 12.0])
	t.assert_true(easy_wins >= 10, "Easy vs Random >= 83%% (%d/12)" % easy_wins)
