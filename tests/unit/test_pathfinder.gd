extends RefCounted
## Unit tests for Pathfinder BFS reachability, climb limits, water depth blocking,
## step-out recovery, rock blocking, tile sharing, and adjacency queries.


func _make_state(base_h: int = 1) -> GameState:
	var s := GameState.new()
	s.map_id = "test_pf"
	s.initialize_arrays(8, 10)
	s.base_height.fill(base_h)
	s.tile_height.fill(base_h)
	return s


func _bal() -> BalanceConfig:
	return DataLoader.load_balance()


func test_bfs_six_step_cap(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var start: int = s.get_idx(5, 3)
	var bfs: Dictionary = Pathfinder.compute_reachable(s, start, 6, bal)
	var dist: PackedInt32Array = bfs["dist"]
	t.assert_eq(dist[start], 0, "start tile distance 0")
	t.assert_eq(dist[s.get_idx(5, 7)], 4, "4 tiles east has dist 4")
	t.assert_eq(dist[s.get_idx(0, 2)], 6, "manhattan 6 is reachable")
	t.assert_eq(dist[s.get_idx(0, 1)], -1, "manhattan 7 exceeds 6-step cap")
	var path: PackedInt32Array = Pathfinder.find_path(s, start, s.get_idx(0, 2), 6, bal)
	t.assert_eq(path.size(), 6, "shortest path length == 6")
	t.assert_eq(path[5], s.get_idx(0, 2), "path ends at goal")
	var blocked_path: PackedInt32Array = Pathfinder.find_path(s, start, s.get_idx(0, 1), 6, bal)
	t.assert_eq(blocked_path.size(), 0, "unreachable goal returns empty path")


func test_climb_diff_one_allowed_two_blocked(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var start: int = s.get_idx(4, 3)
	var step_up: int = s.get_idx(4, 4)
	var cliff_up: int = s.get_idx(4, 2)
	s.tile_height[step_up] = 2
	s.tile_height[cliff_up] = 3
	t.assert_true(Pathfinder.is_step_passable(s, start, step_up, bal), "diff +1 passable")
	t.assert_true(Pathfinder.is_step_passable(s, step_up, start, bal), "diff -1 passable")
	t.assert_false(Pathfinder.is_step_passable(s, start, cliff_up, bal), "diff +2 blocked")
	t.assert_eq(Pathfinder.get_step_block_reason(s, start, cliff_up, bal), "too_steep", "reason too_steep")
	t.assert_false(Pathfinder.is_step_passable(s, cliff_up, start, bal), "diff -2 blocked")


func test_rock_and_water_depth_rules(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var start: int = s.get_idx(4, 3)
	var rock_t: int = s.get_idx(4, 4)
	var shallow_t: int = s.get_idx(4, 2)
	var deep_t: int = s.get_idx(3, 3)
	s.tile_type[rock_t] = SimTypes.TileType.ROCK
	s.water[shallow_t] = 1
	s.water[deep_t] = 2
	t.assert_false(Pathfinder.is_step_passable(s, start, rock_t, bal), "rock impassable")
	t.assert_eq(Pathfinder.get_step_block_reason(s, start, rock_t, bal), "rock", "reason rock")
	t.assert_true(Pathfinder.is_step_passable(s, start, shallow_t, bal), "water=1 passable")
	t.assert_false(Pathfinder.is_step_passable(s, start, deep_t, bal), "water=2 impassable")
	t.assert_eq(Pathfinder.get_step_block_reason(s, start, deep_t, bal), "deep_water", "reason deep_water")


func test_flooded_farmer_can_step_out(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var flooded: int = s.get_idx(4, 3)
	var dry_nb: int = s.get_idx(4, 4)
	var deep_nb: int = s.get_idx(4, 2)
	s.water[flooded] = 3
	s.water[dry_nb] = 0
	s.water[deep_nb] = 2
	t.assert_true(Pathfinder.is_step_passable(s, flooded, dry_nb, bal), "farmer can step out of deep water onto dry tile")
	t.assert_false(Pathfinder.is_step_passable(s, flooded, deep_nb, bal), "cannot step into another deep tile")


func test_channel_cuts_off_path(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	# Cut a deep canal across row 4 from col 0 to 7
	for c: int in range(8):
		s.water[s.get_idx(4, c)] = 2
	var start: int = s.get_idx(6, 3)
	var north: int = s.get_idx(2, 3)
	var bfs: Dictionary = Pathfinder.compute_reachable(s, start, 6, bal)
	var dist: PackedInt32Array = bfs["dist"]
	t.assert_eq(dist[north], -1, "deep water canal blocks path across valley")
	t.assert_eq(Pathfinder.get_target_block_reason(s, start, north, 6, bal), "too_steep", "unreachable reports non-empty block reason")


func test_farmers_can_share_tile_and_adjacent_soil(t: RefCounted) -> void:
	var bal: BalanceConfig = _bal()
	var s: GameState = _make_state(1)
	var p1: int = s.get_idx(4, 3)
	var shared: int = s.get_idx(4, 4)
	s.set_farmer_pos(SimTypes.PlayerId.P1, p1)
	s.set_farmer_pos(SimTypes.PlayerId.P2, shared)
	t.assert_true(Pathfinder.is_step_passable(s, p1, shared, bal), "can step onto opponent tile")

	s.tile_type[s.get_idx(3, 3)] = SimTypes.TileType.ROCK
	s.tile_type[s.get_idx(5, 3)] = SimTypes.TileType.FIELD
	var adj_soil: PackedInt32Array = Pathfinder.get_adjacent_soil_targets(s, p1)
	t.assert_eq(adj_soil.size(), 2, "only E and W soil neighbors returned")
	t.assert_true(adj_soil.has(s.get_idx(4, 4)) and adj_soil.has(s.get_idx(4, 2)), "correct orthogonal soil tiles")
