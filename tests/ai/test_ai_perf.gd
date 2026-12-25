extends RefCounted
## Tests for AI profiles, symmetry, zero-cheat isolation, legality, edge cases,
## budget fallback, WorkerThreadPool thread safety, and AIHard latency.


func _load_fixture() -> Dictionary:
	var balance: BalanceConfig = DataLoader.load_balance()
	var profiles: Dictionary = AIProfile.load_profiles()
	var maps: Array[MapDefinition] = []
	for p: String in DataLoader.list_maps():
		var m: MapDefinition = DataLoader.load_map(p)
		if m != null:
			maps.append(m)
	return {"balance": balance, "profiles": profiles, "maps": maps}


func test_profiles_load(t) -> void:
	var profiles: Dictionary = AIProfile.load_profiles()
	t.assert_true(profiles.has("easy"), "profiles should contain easy")
	t.assert_true(profiles.has("hard"), "profiles should contain hard")
	var easy: AIProfile = profiles["easy"]
	var hard: AIProfile = profiles["hard"]
	t.assert_eq(easy.easy_second_best_chance, 0.2, "easy second best chance should be 0.2")
	t.assert_eq(hard.maximin_min_weight, 0.65, "hard maximin min weight")
	t.assert_eq(hard.maximin_mean_weight, 0.35, "hard maximin mean weight")
	t.assert_eq(hard.lookahead_gamma, 0.75, "hard lookahead gamma")
	t.assert_eq(hard.budget_ms, 2000, "hard default budget_ms")
	t.assert_eq(hard.candidate_cap, 16, "hard candidate cap")


func test_evaluator_symmetry(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var hard: AIProfile = fx["profiles"]["hard"]
	var maps: Array[MapDefinition] = fx["maps"]
	t.assert_true(maps.size() >= 3, "expected at least 3 maps")

	for m: MapDefinition in maps:
		var s: GameState = m.create_initial_state(balance, 4242)
		var e1: float = BoardEvaluator.evaluate(s, SimTypes.PlayerId.P1, balance, hard)
		var e2: float = BoardEvaluator.evaluate(s, SimTypes.PlayerId.P2, balance, hard)
		t.assert_lte(absf(e1 - e2), 0.001, "initial eval symmetric on %s (p1=%.4f p2=%.4f)" % [m.map_id, e1, e2])

		var s_lead: GameState = s.clone()
		s_lead.harvests[0] += 1
		var e1_lead: float = BoardEvaluator.evaluate(s_lead, SimTypes.PlayerId.P1, balance, hard)
		var e2_lead: float = BoardEvaluator.evaluate(s_lead, SimTypes.PlayerId.P2, balance, hard)
		t.assert_lte(absf((e1_lead - e1) - hard.harvest_diff), 0.001, "harvest bonus for P1 on %s" % m.map_id)
		t.assert_lte(absf((e2_lead - e2) + hard.harvest_diff), 0.001, "harvest penalty for P2 on %s" % m.map_id)


func test_zero_cheat_rng_seed_independence_and_no_mutation(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var profiles: Dictionary = fx["profiles"]
	var m: MapDefinition = fx["maps"][0]
	var s_a: GameState = m.create_initial_state(balance, 1001)
	var s_b: GameState = s_a.clone()
	s_b.rng_seed = 987654321

	var hash_a_before: int = s_a.state_hash()
	var hash_b_before: int = s_b.state_hash()

	var e_a: Array[PlayerAction] = AIEasy.choose_actions(s_a, SimTypes.PlayerId.P1, balance, profiles["easy"], 77)
	var e_b: Array[PlayerAction] = AIEasy.choose_actions(s_b, SimTypes.PlayerId.P1, balance, profiles["easy"], 77)
	t.assert_eq(CandidateGenerator.canonical_plan_key(e_a), CandidateGenerator.canonical_plan_key(e_b), "AIEasy must ignore state.rng_seed")

	var h_a: Array[PlayerAction] = AIHard.choose_actions(s_a, SimTypes.PlayerId.P1, balance, profiles["hard"], -1, 77)
	var h_b: Array[PlayerAction] = AIHard.choose_actions(s_b, SimTypes.PlayerId.P1, balance, profiles["hard"], -1, 77)
	t.assert_eq(CandidateGenerator.canonical_plan_key(h_a), CandidateGenerator.canonical_plan_key(h_b), "AIHard must ignore state.rng_seed")

	t.assert_eq(s_a.state_hash(), hash_a_before, "state A must not be mutated")
	t.assert_eq(s_b.state_hash(), hash_b_before, "state B must not be mutated")


func test_validity_all_maps_and_edge_cases(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var profiles: Dictionary = fx["profiles"]
	var maps: Array[MapDefinition] = fx["maps"]

	for m: MapDefinition in maps:
		var s: GameState = m.create_initial_state(balance, 555)
		for player: int in [SimTypes.PlayerId.P1, SimTypes.PlayerId.P2]:
			var ae: Array[PlayerAction] = AIPlayer.choose_actions("easy", s, player, balance, profiles, -1, 123)
			var ve: Dictionary = Simulation.validate_actions(s, player, ae, balance)
			t.assert_true(bool(ve["ok"]), "Easy valid on %s P%d: %s" % [m.map_id, player, ve["error"]])

			var ah: Array[PlayerAction] = AIPlayer.choose_actions("hard", s, player, balance, profiles, -1, 123)
			var vh: Dictionary = Simulation.validate_actions(s, player, ah, balance)
			t.assert_true(bool(vh["ok"]), "Hard valid on %s P%d: %s" % [m.map_id, player, vh["error"]])

	# Round 15 (last round: must skip Stage 3 safely)
	var s15: GameState = maps[0].create_initial_state(balance, 777)
	s15.round_index = balance.max_rounds
	var a15: Array[PlayerAction] = AIHard.choose_actions(s15, SimTypes.PlayerId.P1, balance, profiles["hard"], -1, 9)
	t.assert_true(bool(Simulation.validate_actions(s15, SimTypes.PlayerId.P1, a15, balance)["ok"]), "Hard valid on round 15")

	# Small actions_per_round_override (1 and 2)
	for apr: int in [1, 2]:
		var s_small: GameState = maps[0].create_initial_state(balance, 888)
		s_small.actions_per_round_override = apr
		var as_e: Array[PlayerAction] = AIEasy.choose_actions(s_small, SimTypes.PlayerId.P2, balance, profiles["easy"], 3)
		var as_h: Array[PlayerAction] = AIHard.choose_actions(s_small, SimTypes.PlayerId.P2, balance, profiles["hard"], -1, 3)
		t.assert_eq(as_e.size(), apr, "Easy honors actions_per_round_override=%d" % apr)
		t.assert_eq(as_h.size(), apr, "Hard honors actions_per_round_override=%d" % apr)
		t.assert_true(bool(Simulation.validate_actions(s_small, SimTypes.PlayerId.P2, as_e, balance)["ok"]), "Easy valid apr=%d" % apr)
		t.assert_true(bool(Simulation.validate_actions(s_small, SimTypes.PlayerId.P2, as_h, balance)["ok"]), "Hard valid apr=%d" % apr)

	# Beam plan diversity check (>= 1 tile difference between plans)
	var s_div: GameState = maps[0].create_initial_state(balance, 2026)
	var search_s: GameState = CandidateGenerator.make_search_state(s_div)
	var cands: PackedInt32Array = CandidateGenerator.get_candidates(search_s, SimTypes.PlayerId.P1, balance, profiles["hard"])
	var beam: Array[Dictionary] = CandidateGenerator.build_beam_plans(search_s, SimTypes.PlayerId.P1, balance, profiles["hard"], cands, 10)
	t.assert_true(beam.size() >= 6, "beam should yield diverse plans, got %d" % beam.size())
	var seen_tiles: Dictionary = {}
	for entry: Dictionary in beam:
		var tkey: String = str(entry["tile_key"])
		t.assert_false(seen_tiles.has(tkey), "beam plans must differ by >= 1 tile: dup %s" % tkey)
		seen_tiles[tkey] = true


func test_hard_budget_fallback(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var hard: AIProfile = fx["profiles"]["hard"]
	var s: GameState = fx["maps"][0].create_initial_state(balance, 1337)

	var t0: int = Time.get_ticks_usec()
	var actions: Array[PlayerAction] = AIHard.choose_actions(s, SimTypes.PlayerId.P1, balance, hard, 50, 7)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var v: Dictionary = Simulation.validate_actions(s, SimTypes.PlayerId.P1, actions, balance)
	t.assert_true(bool(v["ok"]), "budget fallback must return valid actions: %s" % v["error"])
	t.assert_lte(elapsed_ms, 500.0, "budget_ms=50 should finish promptly (got %.1f ms)" % elapsed_ms)
	print("      [budget=50ms] elapsed=%.1f ms, valid=%s" % [elapsed_ms, str(v["ok"])])


func test_worker_thread_pool_safety(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var profiles: Dictionary = fx["profiles"]
	var s: GameState = fx["maps"][1].create_initial_state(balance, 31415)
	var orig_hash: int = s.state_hash()

	var results: Array = [[], []]
	var task_hard: int = WorkerThreadPool.add_task(func() -> void:
		results[0] = AIPlayer.choose_actions("hard", s, SimTypes.PlayerId.P1, balance, profiles, -1, 11)
	)
	var task_easy: int = WorkerThreadPool.add_task(func() -> void:
		results[1] = AIPlayer.choose_actions("easy", s, SimTypes.PlayerId.P2, balance, profiles, -1, 22)
	)
	WorkerThreadPool.wait_for_task_completion(task_hard)
	WorkerThreadPool.wait_for_task_completion(task_easy)

	t.assert_true(bool(Simulation.validate_actions(s, SimTypes.PlayerId.P1, results[0], balance)["ok"]), "thread hard valid")
	t.assert_true(bool(Simulation.validate_actions(s, SimTypes.PlayerId.P2, results[1], balance)["ok"]), "thread easy valid")
	t.assert_eq(s.state_hash(), orig_hash, "shared state untouched across WorkerThreadPool tasks")


func test_hard_perf_latency(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var profiles: Dictionary = fx["profiles"]
	var maps: Array[MapDefinition] = fx["maps"]

	var timings: Array[float] = []
	for m_idx: int in range(maps.size()):
		var state: GameState = maps[m_idx].create_initial_state(balance, 6000 + m_idx * 17)
		for r: int in range(6):
			var t0: int = Time.get_ticks_usec()
			var a1: Array[PlayerAction] = AIHard.choose_actions(state, SimTypes.PlayerId.P1, balance, profiles["hard"], -1, r)
			var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
			timings.append(dt_ms)
			var a2: Array[PlayerAction] = AIEasy.choose_actions(state, SimTypes.PlayerId.P2, balance, profiles["easy"], r + 50)
			var res: RoundResult = Simulation.resolve_round(state, a1, a2, balance, false)
			state = res.state
			if state.finished:
				break

	timings.sort()
	var median_ms: float = timings[clampi(int(ceil(0.50 * timings.size())) - 1, 0, timings.size() - 1)]
	var p95_ms: float = timings[clampi(int(ceil(0.95 * timings.size())) - 1, 0, timings.size() - 1)]
	var max_ms: float = timings[timings.size() - 1]
	print("      [AIHard perf n=%d] median=%.1f ms | p95=%.1f ms | max=%.1f ms" % [timings.size(), median_ms, p95_ms, max_ms])
	t.assert_lte(median_ms, 500.0, "AIHard median must be <= 500 ms (got %.1f ms)" % median_ms)
	t.assert_lte(p95_ms, 1500.0, "AIHard p95 must be <= 1500 ms (got %.1f ms)" % p95_ms)
