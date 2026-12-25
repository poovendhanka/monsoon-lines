extends RefCounted
## Seeded strength tournament tests across all 3 maps with alternating sides.
## Uses compact game counts so unit suite stays fast; full 100-game soak runs via tools/balance_soak.gd.


func _load_fixture() -> Dictionary:
	var balance: BalanceConfig = DataLoader.load_balance()
	var profiles: Dictionary = AIProfile.load_profiles()
	var maps: Array[MapDefinition] = []
	for p: String in DataLoader.list_maps():
		var m: MapDefinition = DataLoader.load_map(p)
		if m != null:
			maps.append(m)
	return {"balance": balance, "profiles": profiles, "maps": maps}


func _random_actions(state: GameState, balance: BalanceConfig, rng: RandomNumberGenerator) -> Array[PlayerAction]:
	var soils: Array[int] = []
	for i: int in range(state.get_size()):
		if state.tile_type[i] == SimTypes.TileType.SOIL:
			soils.append(i)
	var needed: int = state.get_actions_per_round(balance)
	var max_per_tile: int = maxi(1, balance.max_actions_per_tile)
	var out: Array[PlayerAction] = []
	var used: Dictionary = {}
	var safety: int = 0
	while out.size() < needed and not soils.is_empty() and safety < 200:
		safety += 1
		var tile_idx: int = soils[rng.randi_range(0, soils.size() - 1)]
		if int(used.get(tile_idx, 0)) >= max_per_tile:
			continue
		used[tile_idx] = int(used.get(tile_idx, 0)) + 1
		var kind: int = SimTypes.ActionKind.DIG if rng.randi_range(0, 1) == 0 else SimTypes.ActionKind.RAISE
		out.append(PlayerAction.new(tile_idx, kind))
	return CandidateGenerator.ensure_valid_actions(state, out, needed, max_per_tile)


func _run_game(
	map_def: MapDefinition,
	balance: BalanceConfig,
	profiles: Dictionary,
	p1_agent: String,
	p2_agent: String,
	seed_val: int
) -> GameState:
	var state: GameState = map_def.create_initial_state(balance, seed_val)
	var rng1 := RandomNumberGenerator.new()
	rng1.seed = seed_val * 37 + 13
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = seed_val * 37 + 29
	var guard: int = 0
	while not state.finished and guard < balance.max_rounds + 2:
		var a1: Array[PlayerAction]
		if p1_agent == "random":
			a1 = _random_actions(state, balance, rng1)
		else:
			a1 = AIPlayer.choose_actions(p1_agent, state, SimTypes.PlayerId.P1, balance, profiles, -1, rng1.randi() & 0x7FFFFFFF)
		var a2: Array[PlayerAction]
		if p2_agent == "random":
			a2 = _random_actions(state, balance, rng2)
		else:
			a2 = AIPlayer.choose_actions(p2_agent, state, SimTypes.PlayerId.P2, balance, profiles, -1, rng2.randi() & 0x7FFFFFFF)
		state = Simulation.resolve_round(state, a1, a2, balance, false).state
		guard += 1
	return state


func test_easy_beats_random(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var profiles: Dictionary = fx["profiles"]
	var maps: Array[MapDefinition] = fx["maps"]

	var games: int = 18
	var easy_wins: int = 0
	var rand_wins: int = 0
	var draws: int = 0
	for g: int in range(games):
		var m: MapDefinition = maps[g % maps.size()]
		var easy_is_p1: bool = (g % 2 == 0)
		var p1: String = "easy" if easy_is_p1 else "random"
		var p2: String = "random" if easy_is_p1 else "easy"
		var end_s: GameState = _run_game(m, balance, profiles, p1, p2, 9100 + g * 43)
		t.assert_true(end_s.finished, "game %d must finish" % g)
		if end_s.winner == SimTypes.PlayerId.NONE:
			draws += 1
		elif (end_s.winner == SimTypes.PlayerId.P1 and easy_is_p1) or (end_s.winner == SimTypes.PlayerId.P2 and not easy_is_p1):
			easy_wins += 1
		else:
			rand_wins += 1

	var rate: float = float(easy_wins) / float(games)
	print("      [Easy vs Random n=%d] Easy=%d (%.1f%%) | Random=%d | Draw=%d" % [games, easy_wins, rate * 100.0, rand_wins, draws])
	t.assert_true(rate >= 0.80, "Easy must beat Random >= 80%% (got %.1f%%)" % (rate * 100.0))


func test_hard_beats_easy(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var profiles: Dictionary = fx["profiles"]
	var maps: Array[MapDefinition] = fx["maps"]

	var games: int = 18
	var hard_wins: int = 0
	var easy_wins: int = 0
	var draws: int = 0
	for g: int in range(games):
		var m: MapDefinition = maps[g % maps.size()]
		var hard_is_p1: bool = (g % 2 == 0)
		var p1: String = "hard" if hard_is_p1 else "easy"
		var p2: String = "easy" if hard_is_p1 else "hard"
		var end_s: GameState = _run_game(m, balance, profiles, p1, p2, 4200 + g * 61)
		t.assert_true(end_s.finished, "game %d must finish" % g)
		if end_s.winner == SimTypes.PlayerId.NONE:
			draws += 1
		elif (end_s.winner == SimTypes.PlayerId.P1 and hard_is_p1) or (end_s.winner == SimTypes.PlayerId.P2 and not hard_is_p1):
			hard_wins += 1
		else:
			easy_wins += 1

	var rate: float = float(hard_wins) / float(games)
	print("      [Hard vs Easy n=%d] Hard=%d (%.1f%%) | Easy=%d | Draw=%d" % [games, hard_wins, rate * 100.0, easy_wins, draws])
	t.assert_true(rate >= 0.75, "Hard must beat Easy >= 75%% (got %.1f%%)" % (rate * 100.0))


func test_hard_vs_hard_completes_balanced(t) -> void:
	var fx: Dictionary = _load_fixture()
	var balance: BalanceConfig = fx["balance"]
	var profiles: Dictionary = fx["profiles"]
	var maps: Array[MapDefinition] = fx["maps"]

	var games: int = 12
	var p1_wins: int = 0
	var p2_wins: int = 0
	var draws: int = 0
	for g: int in range(games):
		var m: MapDefinition = maps[g % maps.size()]
		var end_s: GameState = _run_game(m, balance, profiles, "hard", "hard", 7700 + g * 71)
		t.assert_true(end_s.finished, "HvH game %d must finish" % g)
		if end_s.winner == SimTypes.PlayerId.P1:
			p1_wins += 1
		elif end_s.winner == SimTypes.PlayerId.P2:
			p2_wins += 1
		else:
			draws += 1

	var decided: int = p1_wins + p2_wins
	var p1_share: float = float(p1_wins) / float(maxi(1, decided))
	print("      [Hard vs Hard n=%d] P1=%d | P2=%d | Draw=%d (P1 decided share=%.1f%%)" % [games, p1_wins, p2_wins, draws, p1_share * 100.0])
	# Sanity check on compact sample; strict 40%-60% gate checked in 100-game balance_soak.gd.
	t.assert_true(p1_share >= 0.15 and p1_share <= 0.85, "HvH extreme side skew: P1=%.1f%%" % (p1_share * 100.0))
