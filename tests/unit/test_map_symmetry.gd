extends RefCounted
## Unit tests validating balance.json, all shipped maps, 180-degree symmetry, rain fairness, and validator rejection.


func test_balance_and_all_maps_valid_and_symmetric(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	t.assert_eq(bal.grid_width, 8, "grid_width is 8")
	t.assert_eq(bal.grid_height, 10, "grid_height is 10")
	t.assert_eq(bal.actions_per_round, 3, "actions_per_round is 3")
	t.assert_eq(bal.flow_diff_threshold, 2, "flow_diff_threshold is 2")
	t.assert_eq(bal.harvests_to_win, 8, "harvests_to_win is 8")
	t.assert_eq(bal.max_rounds, 15, "max_rounds is 15")

	var map_paths: Array[String] = DataLoader.list_maps()
	t.assert_eq(map_paths.size(), 3, "3 maps exist under data/maps/")

	for path: String in map_paths:
		var m: MapDefinition = DataLoader.load_map(path)
		t.assert_true(m != null, "loaded map %s" % path)
		var v: Dictionary = MapValidator.validate_map(m, bal, true)
		var errs: Array = v["errors"]
		t.assert_true(bool(v["ok"]), "map %s valid (errors: %s)" % [path, str(errs)])

		# Verify 15 rounds of seeded symmetric rain across multiple seeds.
		for seed_val: int in [101, 202, 303]:
			var s: GameState = m.create_initial_state(bal, seed_val)
			t.assert_eq(s.rain_queue.size(), bal.rain_queue_visible, "3 rain rounds visible initially")
			for r_idx: int in range(1, bal.max_rounds + 1):
				var rr: RainRound = RainGenerator.generate_round(s, r_idx)
				var rv: Dictionary = MapValidator.validate_rain_round(s, rr, true)
				t.assert_true(
					bool(rv["ok"]),
					"rain valid on %s seed %d round %d (errors: %s)" % [m.map_id, seed_val, r_idx, str(rv["errors"])]
				)
				t.assert_gt(float(rr.total_water()), 0.0, "each round drops positive rain")


func test_map_validator_rejects_broken_maps(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	var m: MapDefinition = DataLoader.load_map("res://data/maps/twin_terraces.json")
	t.assert_true(m != null, "base map loads")

	# Break height symmetry.
	var orig_h: int = int(m.base_height[0])
	m.base_height[0] = (orig_h + 1) % 5
	var v_asym: Dictionary = MapValidator.validate_map(m, bal, true)
	t.assert_false(bool(v_asym["ok"]), "validator rejects asymmetric height")
	m.base_height[0] = orig_h

	# Place authored rain on a rock tile.
	var rock_idx: int = -1
	for i: int in range(m.tile_type.size()):
		if m.tile_type[i] == SimTypes.TileType.ROCK:
			rock_idx = i
			break
	t.assert_gt(float(rock_idx), -1.0, "map contains at least one rock tile")
	var bad_rr := RainRound.new([{"tile_idx": rock_idx, "amount": 2}])
	m.authored_rain = [bad_rr]
	var v_rock_rain: Dictionary = MapValidator.validate_map(m, bal, true)
	t.assert_false(bool(v_rock_rain["ok"]), "validator rejects rain targeting rock")
	m.authored_rain = []

	# Break field count (turn one P2 field into soil).
	for i: int in range(m.tile_type.size()):
		if m.tile_type[i] == SimTypes.TileType.FIELD and m.tile_owner[i] == SimTypes.PlayerId.P2:
			m.tile_type[i] = SimTypes.TileType.SOIL
			m.tile_owner[i] = SimTypes.PlayerId.NONE
			break
	var v_fields: Dictionary = MapValidator.validate_map(m, bal, true)
	t.assert_false(bool(v_fields["ok"]), "validator rejects wrong field count")


func test_full_passive_game_conservation_all_maps(t: RefCounted) -> void:
	var bal: BalanceConfig = DataLoader.load_balance()
	for path: String in DataLoader.list_maps():
		var m: MapDefinition = DataLoader.load_map(path)
		var s: GameState = m.create_initial_state(bal, 555)
		var rounds: int = 0
		while not s.finished and rounds < 30:
			var res: RoundResult = Simulation.resolve_round(s, [], [], bal, false)
			s = res.state
			rounds += 1
		t.assert_true(s.finished, "passive game finishes cleanly on %s" % m.map_id)
		t.assert_lte(float(rounds), float(bal.max_rounds), "game finishes within max_rounds")
		t.assert_eq(
			s.total_water() + s.drained_water_total + s.crops_consumed_total + s.evaporated_water_total,
			s.rain_total,
			"full-game water conservation on %s" % m.map_id
		)
