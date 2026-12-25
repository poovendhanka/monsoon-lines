extends RefCounted
## Unit tests for soil erosion, structural bund detection, pressure accumulation, collapse, and stacking.


func _make_bal() -> BalanceConfig:
	return DataLoader.load_balance()


func test_erosion_threshold_2_vs_3_and_fields_never_erode(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()

	# Setup A: soil at (4,4) h=2 with water=2 -> max 2 outflows -> no erosion.
	var s2 := GameState.new()
	s2.initialize_arrays(8, 10)
	var c_idx: int = s2.get_idx(4, 4)
	s2.base_height[c_idx] = 2
	s2.tile_height[c_idx] = 2
	s2.water[c_idx] = 2
	var r2: RoundResult = Simulation.resolve_round(s2, [], [], bal)
	t.assert_eq(int(r2.outflow_counts[c_idx]), 2, "2 units flow off h=2")
	t.assert_eq(int(r2.state.tile_height[c_idx]), 2, "outflow 2 must NOT erode")

	# Setup B: soil at (4,4) h=2 with water=3 -> 3 outflows -> erodes by -1 to h=1.
	var s3 := GameState.new()
	s3.initialize_arrays(8, 10)
	s3.base_height[c_idx] = 2
	s3.tile_height[c_idx] = 2
	s3.water[c_idx] = 3
	var r3: RoundResult = Simulation.resolve_round(s3, [], [], bal)
	t.assert_eq(int(r3.outflow_counts[c_idx]), 3, "3 units flow off h=2")
	t.assert_eq(int(r3.state.tile_height[c_idx]), 1, "outflow 3 erodes soil by 1")

	var found_erosion: bool = false
	for ev: SimEvent in r3.events:
		if ev.kind == SimTypes.EventKind.EROSION and ev.from_idx == c_idx:
			found_erosion = true
	t.assert_true(found_erosion, "EROSION event emitted")

	# Setup C: FIELD at (4,4) h=2 with water=3 -> 3 outflows -> NEVER erodes.
	var sf := GameState.new()
	sf.initialize_arrays(8, 10)
	sf.tile_type[c_idx] = SimTypes.TileType.FIELD
	sf.tile_owner[c_idx] = SimTypes.PlayerId.P1
	sf.base_height[c_idx] = 2
	sf.tile_height[c_idx] = 2
	sf.water[c_idx] = 3
	var rf: RoundResult = Simulation.resolve_round(sf, [], [], bal)
	t.assert_eq(int(rf.outflow_counts[c_idx]), 3, "3 units flow off field")
	t.assert_eq(int(rf.state.tile_height[c_idx]), 2, "fields never erode")


func test_structural_bund_check_and_collapse_and_reset(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	var b_idx: int = s.get_idx(4, 4)
	var w_idx: int = s.get_idx(4, 3)

	# Non-bund (height == base_height == 2) surrounded by standing water=3 must NOT accrue pressure.
	s.base_height[b_idx] = 2
	s.tile_height[b_idx] = 2
	# Contain water=3 in a rock pocket next to bund so water stays at 3 post-flow.
	s.base_height[w_idx] = 0
	s.tile_height[w_idx] = 0
	s.water[w_idx] = 3
	for rc: Vector2i in [Vector2i(3, 3), Vector2i(5, 3), Vector2i(4, 2)]:
		s.tile_type[s.get_idx(rc.x, rc.y)] = SimTypes.TileType.ROCK
	var r0: RoundResult = Simulation.resolve_round(s, [], [], bal)
	t.assert_eq(int(r0.state.bund_pressure[b_idx]), 0, "natural terrain (h==base_h) is not a structural bund")

	# Raise bund above base_height (base 1, h 2) -> wait, raise to h=4 so water=3 at h=0 cannot overtop S=3 vs 4?
	# Even cleaner: base 0, bund h=3; pocket wall on east keeps water=3 sitting at (4,3) (S=3 vs bund S=3 -> no flow).
	var sb := GameState.new()
	sb.initialize_arrays(8, 10)
	sb.base_height[b_idx] = 0
	sb.tile_height[b_idx] = 3
	sb.water[w_idx] = 3
	for rc: Vector2i in [Vector2i(3, 3), Vector2i(5, 3), Vector2i(4, 2)]:
		sb.tile_type[sb.get_idx(rc.x, rc.y)] = SimTypes.TileType.ROCK
	t.assert_true(sb.is_bund(b_idx), "h > base_height is a structural bund")

	# Round 1: stress 0 -> 1.
	var r1: RoundResult = Simulation.resolve_round(sb, [], [], bal)
	t.assert_eq(int(r1.state.bund_pressure[b_idx]), 1, "first stressed round sets pressure to 1")
	t.assert_eq(int(r1.state.tile_height[b_idx]), 3, "bund stands on pressure 1")

	# If water drops below 3, pressure resets to 0.
	var dry_mid: GameState = r1.state.clone()
	dry_mid.water[w_idx] = 2
	var r_dry: RoundResult = Simulation.resolve_round(dry_mid, [], [], bal)
	t.assert_eq(int(r_dry.state.bund_pressure[b_idx]), 0, "pressure resets when water drops below 3")

	# Raise while wet must NOT reset pressure -> 1 -> 2 -> collapse (-2: 4 -> 2)!
	var r2_raise: RoundResult = Simulation.resolve_round(
		r1.state,
		[PlayerAction.new(b_idx, SimTypes.ActionKind.RAISE)],
		[],
		bal
	)
	t.assert_eq(int(r2_raise.state.tile_height[b_idx]), 2, "RAISE 3->4 while stressed collapses -2 to 2")
	t.assert_eq(int(r2_raise.state.bund_pressure[b_idx]), 0, "collapse resets bund_pressure to 0")
	var found_break: bool = false
	for ev: SimEvent in r2_raise.events:
		if ev.kind == SimTypes.EventKind.BUND_BREAK and ev.from_idx == b_idx:
			found_break = true
	t.assert_true(found_break, "BUND_BREAK event emitted")


func test_erosion_and_bund_collapse_stack_same_round_clamped_zero(t: RefCounted) -> void:
	var bal: BalanceConfig = _make_bal()
	var s := GameState.new()
	s.initialize_arrays(8, 10)
	var b_idx: int = s.get_idx(4, 4)
	var w_idx: int = s.get_idx(4, 3)

	# Bund starts at base=0, h=3, already stressed (pressure=1).
	# Put water=3 on the bund itself so 3 units drain out into (3,4)/(5,4)/(4,5) -> triggers erosion -1 (3->2).
	# Wait: if water drains into (4,3), (4,3) stays wet at 3! Put rock on north/west/south of (4,3) and h=0, water=3 at (4,3).
	# Put water=3 on bund (4,4) at h=3 (S=6), rock at (3,4),(5,4) so all 3 units drain east to (4,5) at h=0 (S=0)!
	# That gives outflow_count[b_idx] = 3 (erodes 3->2), AND (4,3) still has water=3 (since S=3 vs 3? No, after flow (4,4) h=3 w=0 so S=3!).
	# Oh! Let's double check: (4,3) has S=3, (4,4) ends at h=3,w=0 -> S=3, diff=0 -> (4,3) keeps water=3!
	s.base_height[b_idx] = 0
	s.tile_height[b_idx] = 3
	s.bund_pressure[b_idx] = 1
	s.water[b_idx] = 3
	s.water[w_idx] = 3
	# Pocket (4,3) except east (which is bund b_idx)
	for rc: Vector2i in [Vector2i(3, 3), Vector2i(5, 3), Vector2i(4, 2)]:
		s.tile_type[s.get_idx(rc.x, rc.y)] = SimTypes.TileType.ROCK
	# Funnel bund outflow strictly east to (4,5) (h=0)
	for rc: Vector2i in [Vector2i(3, 4), Vector2i(5, 4)]:
		s.tile_type[s.get_idx(rc.x, rc.y)] = SimTypes.TileType.ROCK

	var res: RoundResult = Simulation.resolve_round(s, [], [], bal)
	t.assert_eq(int(res.outflow_counts[b_idx]), 3, "bund drained 3 units east")
	t.assert_eq(int(res.state.water[w_idx]), 3, "neighbor pocket retained water=3")
	t.assert_eq(int(res.state.tile_height[b_idx]), 0, "erosion (-1) + bund collapse (-2) stacks: 3 -> 2 -> 0")
	t.assert_eq(int(res.state.bund_pressure[b_idx]), 0, "pressure cleared after collapse")

	var has_erosion: bool = false
	var has_break: bool = false
	for ev: SimEvent in res.events:
		if ev.kind == SimTypes.EventKind.EROSION and ev.from_idx == b_idx:
			has_erosion = true
		elif ev.kind == SimTypes.EventKind.BUND_BREAK and ev.from_idx == b_idx:
			has_break = true
	t.assert_true(has_erosion and has_break, "both EROSION and BUND_BREAK events emitted same round")
