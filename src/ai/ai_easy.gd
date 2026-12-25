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


## Movement-aware Easy AI returning interleaved MOVE/DIG/RAISE TurnCommand plan.
static func choose_plan(
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profile: AIProfile = null,
	rng_seed: int = -1
) -> Array[TurnCommand]:
	if state == null or state.finished:
		return []
	if player != SimTypes.PlayerId.P1 and player != SimTypes.PlayerId.P2:
		return []
	if state.get_farmer_pos(player) < 0:
		return []

	var prof: AIProfile = profile if profile != null else AIProfile.default_easy()
	var max_actions: int = state.get_actions_per_round(balance)
	var max_steps: int = state.get_max_steps(balance)
	var search_state: GameState = CandidateGenerator.make_search_state(state)

	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.seed = _derive_public_seed(search_state, player)

	var chosen: Array[TurnCommand] = []
	var used_tiles: Dictionary = {}
	var cur_pos: int = search_state.get_farmer_pos(player)
	var steps_left: int = max_steps
	var scratch_h: PackedByteArray = search_state.tile_height.duplicate()
	var jitter: float = maxf(0.0, prof.easy_jitter)
	var second_chance: float = clampf(prof.easy_second_best_chance, 0.0, 1.0)
	var empty_opp: Array[TurnCommand] = []

	for _step: int in range(max_actions):
		var cands: Array[Dictionary] = PlanGenerator.get_reachable_action_entries(
			search_state, player, cur_pos, steps_left, balance, prof, used_tiles, scratch_h, prof.candidate_cap
		)
		if cands.is_empty():
			break

		var scored: Array[Dictionary] = []
		for info: Dictionary in cands:
			var t_idx: int = int(info["tile_idx"])
			var h_val: int = int(scratch_h[t_idx])
			var path: PackedInt32Array = info["path"]
			var stand_idx: int = int(info["stand_idx"])

			for kind: int in [TurnCommand.Kind.DIG, TurnCommand.Kind.RAISE]:
				if kind == TurnCommand.Kind.DIG and h_val <= balance.min_height:
					continue
				if kind == TurnCommand.Kind.RAISE and h_val >= balance.max_height:
					continue
				var trial: Array[TurnCommand] = []
				for old_c: TurnCommand in chosen:
					trial.append(old_c.clone())
				for s_idx: int in path:
					trial.append(TurnCommand.move(s_idx))
				trial.append(TurnCommand.new(kind, t_idx))

				var res: RoundResult
				if player == SimTypes.PlayerId.P1:
					res = Simulation.resolve_round_plans(search_state, trial, empty_opp, balance, false)
				else:
					res = Simulation.resolve_round_plans(search_state, empty_opp, trial, balance, false)
				var sc: float = BoardEvaluator.evaluate(res.state, player, balance, prof)
				if jitter > 0.0:
					sc += rng.randf_range(-jitter, jitter)
				scored.append({
					"path": path,
					"stand_idx": stand_idx,
					"tile_idx": t_idx,
					"kind": kind,
					"score": sc,
					"tie": t_idx * 2 + kind,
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

		var pick: Dictionary = scored[pick_idx]
		var pick_path: PackedInt32Array = pick["path"]
		var pick_tile: int = int(pick["tile_idx"])
		var pick_kind: int = int(pick["kind"])
		for s_idx: int in pick_path:
			chosen.append(TurnCommand.move(s_idx))
		chosen.append(TurnCommand.new(pick_kind, pick_tile))
		cur_pos = int(pick["stand_idx"])
		steps_left -= pick_path.size()
		used_tiles[pick_tile] = int(used_tiles.get(pick_tile, 0)) + 1
		var delta: int = -1 if pick_kind == TurnCommand.Kind.DIG else 1
		scratch_h[pick_tile] = clampi(int(scratch_h[pick_tile]) + delta, balance.min_height, balance.max_height)

	return PlanGenerator.ensure_valid_plan(state, player, chosen, balance)
