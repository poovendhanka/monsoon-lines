class_name PlanGenerator
extends RefCounted
## Pure, thread-safe reachability-anchored interleaved TurnPlan generator.
## Discovers mixed MOVE + DIG/RAISE combos (including dig-to-lower-cliff-then-climb!).


static func get_reachable_action_entries(
	state: GameState,
	player: int,
	cur_pos: int,
	steps_left: int,
	balance: BalanceConfig,
	profile: AIProfile,
	used_tiles: Dictionary,
	scratch_h: PackedByteArray,
	limit_override: int = -1
) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if state == null or cur_pos < 0:
		return entries

	var w: int = state.width
	var h: int = state.grid_height
	var n: int = w * h
	var max_per_tile: int = maxi(1, balance.max_actions_per_tile)
	var limit: int = limit_override if limit_override > 0 else profile.candidate_cap

	var bfs: Dictionary = Pathfinder.compute_reachable(state, cur_pos, steps_left, balance, scratch_h)
	var dist: PackedInt32Array = bfs["dist"]
	var reachable: PackedInt32Array = bfs["reachable"]

	# Map each reachable adjacent soil tile -> cheapest standing tile.
	var best_stand: Dictionary = {} # tile_idx -> {stand_idx, dist}
	for stand_idx: int in reachable:
		var d: int = dist[stand_idx]
		var r: int = stand_idx / w
		var c: int = stand_idx % w
		for dir_i: int in range(4):
			var nb: int = -1
			if dir_i == 0 and r > 0:
				nb = stand_idx - w
			elif dir_i == 1 and c < w - 1:
				nb = stand_idx + 1
			elif dir_i == 2 and r < h - 1:
				nb = stand_idx + w
			elif dir_i == 3 and c > 0:
				nb = stand_idx - 1
			if nb < 0 or state.tile_type[nb] != SimTypes.TileType.SOIL:
				continue
			if int(used_tiles.get(nb, 0)) >= max_per_tile:
				continue
			if not best_stand.has(nb) or d < int((best_stand[nb] as Dictionary)["dist"]):
				best_stand[nb] = {"stand_idx": stand_idx, "dist": d}

	if best_stand.is_empty():
		return entries

	# Reuse CandidateGenerator heuristic ranking for tile relevance!
	var temp_state: GameState = state
	if scratch_h.size() == n and scratch_h != state.tile_height:
		temp_state = state.clone()
		temp_state.tile_height = scratch_h.duplicate()
	var ranked_tiles: PackedInt32Array = CandidateGenerator.get_candidates(temp_state, player, balance, profile, n)

	var rank_score: Dictionary = {}
	var r_len: int = ranked_tiles.size()
	for idx_r: int in range(r_len):
		rank_score[ranked_tiles[idx_r]] = float(r_len - idx_r)

	for t_key: Variant in best_stand.keys():
		var t_idx: int = int(t_key)
		var info: Dictionary = best_stand[t_idx]
		var s_idx: int = int(info["stand_idx"])
		var d: int = int(info["dist"])
		var prio: float = float(rank_score.get(t_idx, 0.0)) - float(d) * 1.4
		var path: PackedInt32Array = Pathfinder.reconstruct_path(bfs, cur_pos, s_idx)
		entries.append({
			"tile_idx": t_idx,
			"stand_idx": s_idx,
			"dist": d,
			"path": path,
			"prio": prio,
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: float = float(a["prio"])
		var pb: float = float(b["prio"])
		if absf(pa - pb) > 0.0001:
			return pa > pb
		return int(a["tile_idx"]) < int(b["tile_idx"])
	)

	if entries.size() > limit:
		entries.resize(limit)
	return entries


static func build_beam_turn_plans(
	search_state: GameState,
	player: int,
	balance: BalanceConfig,
	profile: AIProfile,
	max_plans: int,
	bw1: int,
	bw2: int,
	opp_plan: Array,
	maximize_against_opp: bool,
	eval_player: int,
	deadline_ms: int,
	cand_limit: int
) -> Array[Dictionary]:
	var max_actions: int = search_state.get_actions_per_round(balance)
	var max_steps: int = search_state.get_max_steps(balance)
	var start_pos: int = search_state.get_farmer_pos(player)
	var out: Array[Dictionary] = []

	if start_pos < 0:
		return out

	# Beam node: {plan, used_tiles, end_pos, steps_left, heights, action_key, score}
	var beam: Array[Dictionary] = [{
		"plan": [] as Array[TurnCommand],
		"used": {},
		"end_pos": start_pos,
		"steps_left": max_steps,
		"heights": search_state.tile_height.duplicate(),
		"key": "",
		"score": 0.0,
	}]

	var completed: Array[Dictionary] = []

	for depth: int in range(maxi(1, max_actions)):
		if Time.get_ticks_msec() >= deadline_ms:
			break
		var next_beam: Array[Dictionary] = []
		var seen_keys: Dictionary = {}
		var keep_w: int = maxi(1, bw1 if depth == 0 else bw2)

		for node: Dictionary in beam:
			if Time.get_ticks_msec() >= deadline_ms:
				break
			var base_plan: Array = node["plan"]
			var used: Dictionary = node["used"]
			var cur_pos: int = int(node["end_pos"])
			var steps_left: int = int(node["steps_left"])
			var cur_h: PackedByteArray = node["heights"]

			var cands: Array[Dictionary] = get_reachable_action_entries(
				search_state, player, cur_pos, steps_left, balance, profile, used, cur_h, cand_limit
			)
			if cands.is_empty():
				completed.append(node)
				continue

			for c_info: Dictionary in cands:
				var t_idx: int = int(c_info["tile_idx"])
				var h_val: int = int(cur_h[t_idx])
				var path: PackedInt32Array = c_info["path"]
				var new_pos: int = int(c_info["stand_idx"])
				var new_steps: int = steps_left - path.size()

				for kind: int in [TurnCommand.Kind.DIG, TurnCommand.Kind.RAISE]:
					if kind == TurnCommand.Kind.DIG and h_val <= balance.min_height:
						continue
					if kind == TurnCommand.Kind.RAISE and h_val >= balance.max_height:
						continue

					var new_plan: Array[TurnCommand] = []
					for old_c: Variant in base_plan:
						new_plan.append((old_c as TurnCommand).clone())
					for step_idx: int in path:
						new_plan.append(TurnCommand.move(step_idx))
					new_plan.append(TurnCommand.new(kind, t_idx))

					var new_used: Dictionary = used.duplicate()
					new_used[t_idx] = int(new_used.get(t_idx, 0)) + 1
					var a_key: String = _canonical_action_key(new_plan)
					if seen_keys.has(a_key):
						continue
					seen_keys[a_key] = true

					var new_h: PackedByteArray = cur_h.duplicate()
					var delta: int = -1 if kind == TurnCommand.Kind.DIG else 1
					new_h[t_idx] = clampi(h_val + delta, balance.min_height, balance.max_height)

					var res: RoundResult
					if player == SimTypes.PlayerId.P1:
						res = Simulation.resolve_round_plans(search_state, new_plan, opp_plan, balance, false)
					else:
						res = Simulation.resolve_round_plans(search_state, opp_plan, new_plan, balance, false)

					var sc: float = BoardEvaluator.evaluate(res.state, eval_player, balance, profile)
					if maximize_against_opp:
						sc = -sc

					var child: Dictionary = {
						"plan": new_plan,
						"used": new_used,
						"end_pos": new_pos,
						"steps_left": new_steps,
						"heights": new_h,
						"key": a_key,
						"score": sc,
					}
					next_beam.append(child)

		if next_beam.is_empty():
			break

		next_beam.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: float = float(a["score"])
			var sb: float = float(b["score"])
			if absf(sa - sb) > 0.0001:
				return sa > sb
			return str(a["key"]) < str(b["key"])
		)

		if next_beam.size() > keep_w:
			next_beam.resize(keep_w)
		beam = next_beam

	# Gather final candidates (full-length + any early-stopped partial plans)
	var pool: Array[Dictionary] = []
	for b_node: Dictionary in beam:
		pool.append(b_node)
	for c_node: Dictionary in completed:
		pool.append(c_node)

	# Always include an empty stay-put option as a valid fallback if trapped.
	if pool.is_empty():
		var stay_plan: Array[TurnCommand] = []
		pool.append({"plan": stay_plan, "used": {}, "end_pos": start_pos, "steps_left": max_steps, "heights": search_state.tile_height.duplicate(), "key": "", "score": -9999.0})

	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		return str(a["key"]) < str(b["key"])
	)

	# Enforce >= 1 tile difference between final plans for tactical diversity.
	var picked_sets: Array[String] = []
	for entry: Dictionary in pool:
		if out.size() >= max_plans:
			break
		var tk: String = _tile_set_key(entry["plan"])
		if not picked_sets.has(tk):
			picked_sets.append(tk)
			out.append(entry)
	for entry: Dictionary in pool:
		if out.size() >= max_plans:
			break
		if not out.has(entry):
			out.append(entry)
	return out


static func _canonical_action_key(plan: Array) -> String:
	var parts: Array[String] = []
	for cmd_v: Variant in plan:
		if cmd_v is TurnCommand:
			var cmd: TurnCommand = cmd_v
			if cmd.is_action():
				parts.append("%d:%d" % [cmd.target_idx, cmd.kind])
	parts.sort()
	return ",".join(parts)


static func _tile_set_key(plan: Array) -> String:
	var seen: Dictionary = {}
	var ids: Array[int] = []
	for cmd_v: Variant in plan:
		if cmd_v is TurnCommand:
			var cmd: TurnCommand = cmd_v
			if cmd.is_action() and not seen.has(cmd.target_idx):
				seen[cmd.target_idx] = true
				ids.append(cmd.target_idx)
	ids.sort()
	var parts: Array[String] = []
	for i: int in ids:
		parts.append(str(i))
	return ",".join(parts)


static func ensure_valid_plan(
	state: GameState,
	player: int,
	plan: Array,
	balance: BalanceConfig
) -> Array[TurnCommand]:
	var clean: Array[TurnCommand] = []
	if state == null:
		return clean
	var n: int = state.get_size()
	var cur_pos: int = state.get_farmer_pos(player)
	if cur_pos < 0 or cur_pos >= n:
		return clean
	var max_steps: int = state.get_max_steps(balance)
	var max_actions: int = state.get_actions_per_round(balance)
	var steps_used: int = 0
	var acts_used: int = 0
	var used_tiles: Dictionary = {}
	var scratch_h: PackedByteArray = state.tile_height.duplicate()

	for cmd_v: Variant in plan:
		if not (cmd_v is TurnCommand):
			continue
		var cmd: TurnCommand = cmd_v
		if cmd.target_idx < 0 or cmd.target_idx >= n:
			continue
		if cmd.kind == TurnCommand.Kind.MOVE:
			if steps_used < max_steps and Pathfinder.is_step_passable(state, cur_pos, cmd.target_idx, balance, scratch_h):
				clean.append(cmd.clone())
				cur_pos = cmd.target_idx
				steps_used += 1
		elif cmd.is_action():
			if (
				acts_used < max_actions
				and (not balance.require_adjacency_for_actions or Pathfinder.are_orthogonal(state.width, cur_pos, cmd.target_idx))
				and Simulation.is_legal_soil_target(state, cmd.target_idx)
				and int(used_tiles.get(cmd.target_idx, 0)) < balance.max_actions_per_tile
			):
				clean.append(cmd.clone())
				used_tiles[cmd.target_idx] = int(used_tiles.get(cmd.target_idx, 0)) + 1
				acts_used += 1
				scratch_h[cmd.target_idx] = clampi(int(scratch_h[cmd.target_idx]) + cmd.action_delta(), balance.min_height, balance.max_height)
	return clean
