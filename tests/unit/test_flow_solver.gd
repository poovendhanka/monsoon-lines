extends RefCounted
## Unit tests for FlowSolver conservation, termination, rock blocking, outflow drainage, and mirror parity.


func test_water_conservation_across_50_seeded_flows(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var rng := RandomNumberGenerator.new()
	for seed_i: int in range(50):
		rng.seed = 9000 + seed_i * 37
		var s := GameState.new()
		s.initialize_arrays(8, 10)
		for i: int in range(s.get_size()):
			s.base_height[i] = rng.randi_range(0, 4)
			s.tile_height[i] = s.base_height[i]
			if rng.randf() < 0.08:
				s.tile_type[i] = SimTypes.TileType.ROCK
			else:
				s.water[i] = rng.randi_range(0, 4)
		# Add 2 outflows.
		var o1: int = s.get_idx(0, 7)
		var o2: int = s.get_idx(9, 0)
		s.tile_type[o1] = SimTypes.TileType.SOIL
		s.tile_type[o2] = SimTypes.TileType.SOIL
		s.tile_height[o1] = 0
		s.tile_height[o2] = 0
		s.is_outflow[o1] = 1
		s.is_outflow[o2] = 1

		var before_w: int = s.total_water()
		var before_drained: int = s.drained_water_total
		var events: Array[SimEvent] = []
		var parity: int = SimTypes.ParityMode.ODD_ASC_NESW if seed_i % 2 == 0 else SimTypes.ParityMode.EVEN_DESC_SWNE
		var oc: PackedByteArray = FlowSolver.solve(s, bal, parity, events)
		var after_w: int = s.total_water()
		var drained_delta: int = s.drained_water_total - before_drained

		t.assert_eq(before_w, after_w + drained_delta, "conservation failed on seed %d" % seed_i)
		t.assert_eq(oc.size(), s.get_size(), "outflow_counts matches grid size")


func test_termination_and_max_flow_steps_cap_with_threshold_1(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	bal.flow_diff_threshold = 1
	bal.max_flow_steps = 25
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	s.water[s.get_idx(4, 4)] = 80
	var events: Array[SimEvent] = []
	var out: Dictionary = FlowSolver.solve_internal(s, bal, SimTypes.ParityMode.ODD_ASC_NESW, events, true)
	t.assert_lte(int(out["steps"]), 25, "solver must respect max_flow_steps cap")
	t.assert_eq(s.total_water(), 80, "capped run still conserves all water")


func test_dry_hill_emits_zero_events_and_rock_blocks(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	s.tile_height[s.get_idx(3, 3)] = 4
	s.base_height[s.get_idx(3, 3)] = 4
	var evs_dry: Array[SimEvent] = []
	var oc_dry: PackedByteArray = FlowSolver.solve(s, bal, SimTypes.ParityMode.ODD_ASC_NESW, evs_dry)
	t.assert_eq(evs_dry.size(), 0, "dry hill emits zero events")
	t.assert_eq(int(oc_dry[s.get_idx(3, 3)]), 0, "dry hill outflow count is 0")

	# Surround (3,3) with rock so water=5 cannot escape.
	s.water[s.get_idx(3, 3)] = 5
	for rc: Vector2i in [Vector2i(2, 3), Vector2i(4, 3), Vector2i(3, 2), Vector2i(3, 4)]:
		s.tile_type[s.get_idx(rc.x, rc.y)] = SimTypes.TileType.ROCK
	var evs_blk: Array[SimEvent] = []
	FlowSolver.solve(s, bal, SimTypes.ParityMode.ODD_ASC_NESW, evs_blk)
	t.assert_eq(evs_blk.size(), 0, "rock ring completely blocks flow")
	t.assert_eq(s.water[s.get_idx(3, 3)], 5, "blocked water stays in place")


func test_outflow_drainage_to_virtual_sea(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	var o_idx: int = s.get_idx(0, 0)
	s.is_outflow[o_idx] = 1
	s.water[o_idx] = 4
	var evs: Array[SimEvent] = []
	var oc: PackedByteArray = FlowSolver.solve(s, bal, SimTypes.ParityMode.ODD_ASC_NESW, evs)
	t.assert_eq(s.water[o_idx], 1, "outflow at h=0 drains until S=1 (< threshold 2)")
	t.assert_eq(s.drained_water_total, 3, "3 units drained to sea")
	t.assert_eq(int(oc[o_idx]), 3, "outflow_count records 3 units leaving drain tile")
	var drain_evs: int = 0
	for ev: SimEvent in evs:
		if ev.kind == SimTypes.EventKind.WATER_DRAIN:
			drain_evs += 1
	t.assert_eq(drain_evs, 3, "3 WATER_DRAIN events emitted")


func test_round_alternating_mirror_parity_symmetry(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	# Place a water spike at (2,2) and test ODD parity vs exact 180-deg mirror at (7,5) with EVEN parity.
	var s_a := GameState.new()
	s_a.initialize_arrays(8, 10)
	var idx_a: int = s_a.get_idx(2, 2)
	s_a.tile_height[idx_a] = 2
	s_a.water[idx_a] = 2

	var s_b := GameState.new()
	s_b.initialize_arrays(8, 10)
	var idx_b: int = s_b.get_mirror_idx(idx_a)
	s_b.tile_height[idx_b] = 2
	s_b.water[idx_b] = 2

	var evs_a: Array[SimEvent] = []
	var evs_b: Array[SimEvent] = []
	FlowSolver.solve(s_a, bal, SimTypes.ParityMode.ODD_ASC_NESW, evs_a)
	FlowSolver.solve(s_b, bal, SimTypes.ParityMode.EVEN_DESC_SWNE, evs_b)

	for i: int in range(s_a.get_size()):
		var mi: int = s_a.get_mirror_idx(i)
		t.assert_eq(s_a.water[i], s_b.water[mi], "mirror parity water mismatch at idx %d vs %d" % [i, mi])

	t.assert_eq(
		FlowSolver.get_parity_for_round(1, bal),
		SimTypes.ParityMode.ODD_ASC_NESW,
		"round 1 uses odd parity"
	)
	t.assert_eq(
		FlowSolver.get_parity_for_round(2, bal),
		SimTypes.ParityMode.EVEN_DESC_SWNE,
		"round 2 uses even parity"
	)


func test_single_sim_benchmark_under_2000us(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var map_def: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	var s: GameState = map_def.create_initial_state(bal, 42)
	var iters: int = 200
	var start_us: int = Time.get_ticks_usec()
	for i: int in range(iters):
		var _res: RoundResult = Simulation.resolve_round(s, [], [], bal, false)
	var elapsed_us: float = float(Time.get_ticks_usec() - start_us) / float(iters)
	print("BENCHMARK single resolve_round (record_events=false, twin_terraces): %.1f us/sim" % elapsed_us)
	t.assert_gt(elapsed_us, 0.0, "benchmark measured positive time")
	t.assert_lte(elapsed_us, 2000.0, "headless sim stays well below 2ms ceiling")
