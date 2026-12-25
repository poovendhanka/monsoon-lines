class_name AIEasy
extends RefCounted
## Pure, thread-safe, zero-cheat Easy AI.
## Sequential greedy 1 action at a time against Round N rain (assuming opp = []),
## with deterministic seeded jitter and configurable 2nd-best pick probability.


static func choose_actions(
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profile: AIProfile = null,
	rng_seed: int = -1
) -> Array[PlayerAction]:
	if state == null or state.finished:
		return []
	if player != SimTypes.PlayerId.P1 and player != SimTypes.PlayerId.P2:
		return []

	var prof: AIProfile = profile if profile != null else AIProfile.default_easy()
	var needed: int = state.get_actions_per_round(balance)
	var max_per_tile: int = maxi(1, balance.max_actions_per_tile)
	var search_state: GameState = CandidateGenerator.make_search_state(state)

	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.seed = _derive_public_seed(search_state, player)

	var candidates: PackedInt32Array = CandidateGenerator.get_candidates(search_state, player, balance, prof)
	var singles: Array[PlayerAction] = CandidateGenerator.get_single_actions(search_state, candidates, balance, false)
	if singles.size() < needed:
		var all_soil := PackedInt32Array()
		for i: int in range(search_state.get_size()):
			if search_state.tile_type[i] == SimTypes.TileType.SOIL:
				all_soil.append(i)
		singles = CandidateGenerator.get_single_actions(search_state, all_soil, balance, true)

	var chosen: Array[PlayerAction] = []
	var tile_counts: Dictionary = {}
	var empty_opp: Array[PlayerAction] = []
	var jitter: float = maxf(0.0, prof.easy_jitter)
	var second_chance: float = clampf(prof.easy_second_best_chance, 0.0, 1.0)

	for _step: int in range(needed):
		var scored: Array[Dictionary] = []
		for act: PlayerAction in singles:
			if int(tile_counts.get(act.tile_idx, 0)) >= max_per_tile:
				continue
			var trial: Array[PlayerAction] = chosen.duplicate()
			trial.append(act)
			var res: RoundResult
			if player == SimTypes.PlayerId.P1:
				res = Simulation.resolve_round(search_state, trial, empty_opp, balance, false)
			else:
				res = Simulation.resolve_round(search_state, empty_opp, trial, balance, false)
			var sc: float = BoardEvaluator.evaluate(res.state, player, balance, prof)
			if jitter > 0.0:
				sc += rng.randf_range(-jitter, jitter)
			scored.append({
				"action": act,
				"score": sc,
				"tie": act.tile_idx * 2 + (0 if act.kind == SimTypes.ActionKind.DIG else 1),
			})

		if scored.is_empty():
			break

		scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: float = float(a["score"])
			var sb: float = float(b["score"])
			if absf(sa - sb) > 0.0001:
				return sa > sb
			return int(a["tie"]) < int(b["tie"])
		)

		var pick_idx: int = 0
		if scored.size() >= 2 and second_chance > 0.0 and rng.randf() < second_chance:
			pick_idx = 1

		var best_act: PlayerAction = scored[pick_idx]["action"]
		chosen.append(PlayerAction.new(best_act.tile_idx, best_act.kind))
		tile_counts[best_act.tile_idx] = int(tile_counts.get(best_act.tile_idx, 0)) + 1

	return CandidateGenerator.ensure_valid_actions(state, chosen, needed, max_per_tile)


static func _derive_public_seed(state: GameState, player: int) -> int:
	# Derived solely from public board state (never uses state.rng_seed).
	var h: int = 2166136261
	h = ((h ^ state.round_index) * 16777619) & 0x7FFFFFFF
	h = ((h ^ player) * 16777619) & 0x7FFFFFFF
	h = ((h ^ state.harvests[0]) * 16777619) & 0x7FFFFFFF
	h = ((h ^ state.harvests[1]) * 16777619) & 0x7FFFFFFF
	for i: int in range(state.tile_height.size()):
		h = ((h ^ (int(state.tile_height[i]) * 31 + state.water[i])) * 16777619) & 0x7FFFFFFF
	return maxi(1, h)
