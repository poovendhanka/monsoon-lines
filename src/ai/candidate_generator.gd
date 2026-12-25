class_name CandidateGenerator
extends RefCounted
## Pure, thread-safe tactical candidate tile filter and canonical beam plan builder.
## Uses ONLY public GameState and visible rain_queue. Completely 180-deg symmetric.


static func make_search_state(state: GameState) -> GameState:
	## Clones `state` while locking `rain_queue` to currently visible rounds only
	## and wiping `rng_seed`, guaranteeing zero-cheat lookahead and faster sims.
	var s: GameState = state.clone()
	s.rng_seed = 0
	s.rain_mode = "authored"
	s.authored_rain = []
	s.next_rain_round = 1
	return s


static func get_candidates(
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profile: AIProfile,
	limit_override: int = -1
) -> PackedInt32Array:
	var w_dim: int = state.width
	var h_dim: int = state.grid_height
	var n: int = w_dim * h_dim
	var limit: int = limit_override if limit_override > 0 else profile.candidate_cap
	var opp: int = SimTypes.PlayerId.P2 if player == SimTypes.PlayerId.P1 else SimTypes.PlayerId.P1

	var t_type: PackedByteArray = state.tile_type
	var t_owner: PackedByteArray = state.tile_owner
	var t_height: PackedByteArray = state.tile_height
	var t_base: PackedByteArray = state.base_height
	var t_water: PackedInt32Array = state.water
	var t_crop: PackedByteArray = state.crop_stage
	var t_bund: PackedByteArray = state.bund_pressure
	var t_outflow: PackedByteArray = state.is_outflow

	var scores := PackedFloat32Array()
	scores.resize(n)
	scores.fill(-100000.0)

	# Initialize all legal soil tiles with a tiny baseline so fallback never misses them.
	for i: int in range(n):
		if t_type[i] == SimTypes.TileType.SOIL:
			scores[i] = 0.0

	# Collect field, wet, and outflow seeds
	var own_fields := PackedInt32Array()
	var opp_fields := PackedInt32Array()
	var wet_tiles := PackedInt32Array()
	var outflows := PackedInt32Array()
	for i: int in range(n):
		var tt: int = int(t_type[i])
		if tt == SimTypes.TileType.FIELD:
			var ow: int = int(t_owner[i])
			if ow == player:
				own_fields.append(i)
			elif ow == opp:
				opp_fields.append(i)
		if t_water[i] > 0 and tt != SimTypes.TileType.ROCK:
			wet_tiles.append(i)
		if t_outflow[i] == 1:
			outflows.append(i)

	# 1. Proximity to own fields (highest priority) and opponent fields
	for i: int in range(n):
		if t_type[i] != SimTypes.TileType.SOIL:
			continue
		var r: int = i / w_dim
		var c: int = i % w_dim
		var s: float = 0.0

		for fi: int in own_fields:
			var d: int = absi(r - (fi / w_dim)) + absi(c - (fi % w_dim))
			var urgency: float = 1.0 + float(t_crop[fi]) * 0.25
			if t_water[fi] == 0 or t_water[fi] >= balance.field_flood_threshold:
				urgency += 0.35
			if d == 1:
				s += 42.0 * urgency
			elif d == 2:
				s += 14.0 * urgency
			elif d == 3:
				s += 4.0

		for fi: int in opp_fields:
			var d: int = absi(r - (fi / w_dim)) + absi(c - (fi % w_dim))
			var opp_urg: float = 1.0 + float(t_crop[fi]) * 0.25
			if t_water[fi] >= balance.field_flood_threshold - 1:
				opp_urg += 0.30
			if d == 1:
				s += 28.0 * opp_urg * (0.5 + 0.5 * profile.opponent_denial_factor)
			elif d == 2:
				s += 9.0 * opp_urg * (0.5 + 0.5 * profile.opponent_denial_factor)

		# Standing water & adjacent to water
		var tw: int = t_water[i]
		if tw > 0:
			s += 18.0 + float(tw) * 5.0
		else:
			var adj_w: int = 0
			if r > 0 and t_water[i - w_dim] > 0:
				adj_w += t_water[i - w_dim]
			if r < h_dim - 1 and t_water[i + w_dim] > 0:
				adj_w += t_water[i + w_dim]
			if c > 0 and t_water[i - 1] > 0:
				adj_w += t_water[i - 1]
			if c < w_dim - 1 and t_water[i + 1] > 0:
				adj_w += t_water[i + 1]
			if adj_w > 0:
				s += 15.0 + minf(float(adj_w) * 3.0, 15.0)

		# Stressed bunds & neighbors of bunds
		if t_height[i] > t_base[i]:
			s += 4.0
			if t_bund[i] > 0:
				s += 26.0 * float(t_bund[i])
		else:
			if (r > 0 and t_bund[i - w_dim] > 0) or (r < h_dim - 1 and t_bund[i + w_dim] > 0) or (c > 0 and t_bund[i - 1] > 0) or (c < w_dim - 1 and t_bund[i + 1] > 0):
				s += 14.0

		# Outflow control
		if t_outflow[i] == 1:
			s += 6.0
		else:
			for oi: int in outflows:
				if absi(r - (oi / w_dim)) + absi(c - (oi % w_dim)) == 1:
					s += 5.0

		scores[i] = s

	# 2. Visible rain targets in N, N+1, N+2 and downhill BFS paths to fields/outflows
	var q_weights: Array[float] = [48.0, 22.0, 10.0]
	var rq_count: int = mini(state.rain_queue.size(), q_weights.size())
	var rain_seeds := PackedInt32Array()
	for q: int in range(rq_count):
		var rr: RainRound = state.rain_queue[q]
		if rr == null:
			continue
		var qw: float = q_weights[q]
		for entry: Dictionary in rr.drops:
			var t_idx: int = int(entry["tile_idx"])
			var amt: int = int(entry["amount"])
			if amt <= 0 or t_idx < 0 or t_idx >= n:
				continue
			if q == 0:
				rain_seeds.append(t_idx)
			var boost: float = qw * (0.7 + 0.18 * float(amt))
			if t_type[t_idx] == SimTypes.TileType.SOIL:
				scores[t_idx] += boost
			var tr: int = t_idx / w_dim
			var tc: int = t_idx % w_dim
			if tr > 0 and t_type[t_idx - w_dim] == SimTypes.TileType.SOIL:
				scores[t_idx - w_dim] += boost * 0.65
			if tr < h_dim - 1 and t_type[t_idx + w_dim] == SimTypes.TileType.SOIL:
				scores[t_idx + w_dim] += boost * 0.65
			if tc > 0 and t_type[t_idx - 1] == SimTypes.TileType.SOIL:
				scores[t_idx - 1] += boost * 0.65
			if tc < w_dim - 1 and t_type[t_idx + 1] == SimTypes.TileType.SOIL:
				scores[t_idx + 1] += boost * 0.65

	# 3. Downhill BFS from Round-N rain targets and wet tiles (depth <= 4)
	var bfs_seeds := PackedInt32Array()
	for ri: int in rain_seeds:
		bfs_seeds.append(ri)
	for wi: int in wet_tiles:
		bfs_seeds.append(wi)

	if not bfs_seeds.is_empty():
		var visited := PackedByteArray()
		visited.resize(n)
		visited.fill(0)
		var frontier := PackedInt32Array()
		for si: int in bfs_seeds:
			if visited[si] == 0:
				visited[si] = 1
				frontier.append(si)

		var depth_bonus: Array[float] = [20.0, 14.0, 9.0, 5.0]
		for depth: int in range(depth_bonus.size()):
			var next_f := PackedInt32Array()
			var bonus: float = depth_bonus[depth]
			for cur: int in frontier:
				var cr: int = cur / w_dim
				var cc: int = cur % w_dim
				var cs: int = int(t_height[cur]) + t_water[cur]
				if cr > 0:
					var nb: int = cur - w_dim
					if t_type[nb] == SimTypes.TileType.SOIL and int(t_height[nb]) + t_water[nb] <= cs + 1:
						scores[nb] += bonus
						if visited[nb] == 0:
							visited[nb] = 1
							next_f.append(nb)
				if cr < h_dim - 1:
					var nb: int = cur + w_dim
					if t_type[nb] == SimTypes.TileType.SOIL and int(t_height[nb]) + t_water[nb] <= cs + 1:
						scores[nb] += bonus
						if visited[nb] == 0:
							visited[nb] = 1
							next_f.append(nb)
				if cc > 0:
					var nb: int = cur - 1
					if t_type[nb] == SimTypes.TileType.SOIL and int(t_height[nb]) + t_water[nb] <= cs + 1:
						scores[nb] += bonus
						if visited[nb] == 0:
							visited[nb] = 1
							next_f.append(nb)
				if cc < w_dim - 1:
					var nb: int = cur + 1
					if t_type[nb] == SimTypes.TileType.SOIL and int(t_height[nb]) + t_water[nb] <= cs + 1:
						scores[nb] += bonus
						if visited[nb] == 0:
							visited[nb] = 1
							next_f.append(nb)
			frontier = next_f
			if frontier.is_empty():
				break

	# Rank all legal soil tiles descending by score; symmetric tie-break via distance from board center
	var ranked: Array[Dictionary] = []
	var center_r: float = float(h_dim - 1) * 0.5
	var center_c: float = float(w_dim - 1) * 0.5
	for i: int in range(n):
		if t_type[i] == SimTypes.TileType.SOIL:
			var r: int = i / w_dim
			var c: int = i % w_dim
			var center_d: float = absf(float(r) - center_r) + absf(float(c) - center_c)
			# Small deterministic score perturbation favoring inner tiles on exact ties
			ranked.append({
				"idx": i,
				"score": scores[i] - center_d * 0.001,
				"tie": i if player == SimTypes.PlayerId.P1 else (n - 1 - i),
			})

	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		return int(a["tie"]) < int(b["tie"])
	)

	var out := PackedInt32Array()
	var count: int = mini(limit, ranked.size())
	for k: int in range(count):
		out.append(int(ranked[k]["idx"]))
	return out


static func get_single_actions(
	state: GameState,
	candidates: PackedInt32Array,
	balance: BalanceConfig,
	include_clamped: bool = false
) -> Array[PlayerAction]:
	var out: Array[PlayerAction] = []
	var min_h: int = balance.min_height
	var max_h: int = balance.max_height
	for idx: int in candidates:
		if state.tile_type[idx] != SimTypes.TileType.SOIL:
			continue
		var h: int = int(state.tile_height[idx])
		if include_clamped or h > min_h:
			out.append(PlayerAction.new(idx, SimTypes.ActionKind.DIG))
		if include_clamped or h < max_h:
			out.append(PlayerAction.new(idx, SimTypes.ActionKind.RAISE))
	return out


static func canonical_plan_key(actions: Array[PlayerAction]) -> String:
	var codes: Array[int] = []
	for a: PlayerAction in actions:
		var k_code: int = 0 if a.kind == SimTypes.ActionKind.DIG else 1
		codes.append(a.tile_idx * 2 + k_code)
	codes.sort()
	var parts: PackedStringArray = PackedStringArray()
	for code: int in codes:
		parts.append(str(code))
	return ",".join(parts)


static func canonical_tile_set_key(actions: Array[PlayerAction]) -> String:
	var tiles: Array[int] = []
	for a: PlayerAction in actions:
		tiles.append(a.tile_idx)
	tiles.sort()
	var parts: PackedStringArray = PackedStringArray()
	for t: int in tiles:
		parts.append(str(t))
	return ",".join(parts)


static func _count_on_tile(plan: Array[PlayerAction], tile_idx: int) -> int:
	var cnt: int = 0
	for a: PlayerAction in plan:
		if a.tile_idx == tile_idx:
			cnt += 1
	return cnt


static func _can_append_action(plan: Array[PlayerAction], act: PlayerAction, max_per_tile: int) -> bool:
	return _count_on_tile(plan, act.tile_idx) < max_per_tile


static func _eval_plan_score(
	search_state: GameState,
	actor_player: int,
	eval_player: int,
	actor_plan: Array[PlayerAction],
	opp_fixed_actions: Array,
	balance: BalanceConfig,
	profile: AIProfile
) -> float:
	var res: RoundResult
	if actor_player == SimTypes.PlayerId.P1:
		res = Simulation.resolve_round(search_state, actor_plan, opp_fixed_actions, balance, false)
	else:
		res = Simulation.resolve_round(search_state, opp_fixed_actions, actor_plan, balance, false)
	return BoardEvaluator.evaluate(res.state, eval_player, balance, profile)


## Builds up to `num_plans` diverse full-round plans using beam search.
## Each element returned is a Dictionary: {"actions": Array[PlayerAction], "score": float, "tile_key": String}.
## Guarantees >= 1 tile difference between kept plans whenever enough distinct tile sets exist.
static func build_beam_plans(
	search_state: GameState,
	actor_player: int,
	balance: BalanceConfig,
	profile: AIProfile,
	candidates: PackedInt32Array,
	num_plans: int,
	beam_width_1: int = -1,
	beam_width_2: int = -1,
	opp_fixed_actions: Array = [],
	minimize_eval: bool = false,
	eval_player: int = -1,
	deadline_ms: int = -1,
	expand_pool_cap: int = -1
) -> Array[Dictionary]:
	var target_eval_player: int = eval_player if eval_player > 0 else actor_player
	var needed: int = search_state.get_actions_per_round(balance)
	var max_per_tile: int = maxi(1, balance.max_actions_per_tile)

	var singles: Array[PlayerAction] = get_single_actions(search_state, candidates, balance, false)
	if singles.size() < needed:
		# Include clamped soil tiles or widen to full board if needed
		var all_soil := PackedInt32Array()
		for i: int in range(search_state.get_size()):
			if search_state.tile_type[i] == SimTypes.TileType.SOIL:
				all_soil.append(i)
		singles = get_single_actions(search_state, all_soil, balance, true)

	if needed <= 0 or singles.is_empty():
		return []

	var bw1: int = beam_width_1 if beam_width_1 > 0 else maxi(profile.beam_width_1, num_plans)
	var bw2: int = beam_width_2 if beam_width_2 > 0 else maxi(profile.beam_width_2, num_plans)
	var pool_target: int = expand_pool_cap if expand_pool_cap > 0 else maxi(10, bw2 * 2)
	var expand_pool_size: int = mini(singles.size(), pool_target)

	# Depth 1
	var beam: Array[Dictionary] = []
	for act: PlayerAction in singles:
		if deadline_ms > 0 and Time.get_ticks_msec() >= deadline_ms and not beam.is_empty():
			break
		var plan: Array[PlayerAction] = [act]
		var sc: float = _eval_plan_score(search_state, actor_player, target_eval_player, plan, opp_fixed_actions, balance, profile)
		beam.append({
			"actions": plan,
			"score": sc,
			"key": canonical_plan_key(plan),
			"tile_key": canonical_tile_set_key(plan),
		})

	_sort_entries(beam, minimize_eval)

	# Keep top ranked singles as the action pool for subsequent depths (fast & strong)
	var action_pool: Array[PlayerAction] = []
	var pool_limit: int = mini(expand_pool_size, beam.size())
	for k: int in range(pool_limit):
		var p_acts: Array[PlayerAction] = beam[k]["actions"]
		action_pool.append(p_acts[0])
	# Also ensure every top single tile isn't completely dropped if needed > action_pool distinct tiles
	if action_pool.size() < needed * 2:
		for act: PlayerAction in singles:
			if action_pool.size() >= singles.size():
				break
			var dup: bool = false
			for existing: PlayerAction in action_pool:
				if existing.tile_idx == act.tile_idx and existing.kind == act.kind:
					dup = true
					break
			if not dup:
				action_pool.append(act)

	if needed == 1:
		return _select_diverse(beam, num_plans, minimize_eval)

	var cur_beam: Array[Dictionary] = []
	var keep_d1: int = mini(bw1, beam.size())
	for k: int in range(keep_d1):
		cur_beam.append(beam[k])

	# Depths 2..needed
	for depth: int in range(2, needed + 1):
		var seen: Dictionary = {}
		var next_beam: Array[Dictionary] = []
		var is_last: bool = (depth == needed)
		var timed_out: bool = false

		for entry: Dictionary in cur_beam:
			var base_plan: Array[PlayerAction] = entry["actions"]
			for act: PlayerAction in action_pool:
				if not _can_append_action(base_plan, act, max_per_tile):
					continue
				if deadline_ms > 0 and Time.get_ticks_msec() >= deadline_ms:
					timed_out = true
					break
				var cand_plan: Array[PlayerAction] = base_plan.duplicate()
				cand_plan.append(act)
				var ckey: String = canonical_plan_key(cand_plan)
				if seen.has(ckey):
					continue
				seen[ckey] = true
				var sc: float = _eval_plan_score(search_state, actor_player, target_eval_player, cand_plan, opp_fixed_actions, balance, profile)
				next_beam.append({
					"actions": cand_plan,
					"score": sc,
					"key": ckey,
					"tile_key": canonical_tile_set_key(cand_plan),
				})
			if timed_out:
				break

		if next_beam.is_empty():
			# Pad existing partial beam greedily so we still return exact legal count
			return _pad_partial_beam(cur_beam, search_state, needed, max_per_tile, num_plans)

		_sort_entries(next_beam, minimize_eval)
		if is_last:
			if timed_out and next_beam.size() < num_plans:
				var padded: Array[Dictionary] = _select_diverse(next_beam, num_plans, minimize_eval)
				return padded
			return _select_diverse(next_beam, num_plans, minimize_eval)

		var keep_n: int = mini(bw2, next_beam.size())
		cur_beam = []
		for k: int in range(keep_n):
			cur_beam.append(next_beam[k])

	return _select_diverse(cur_beam, num_plans, minimize_eval)


static func _sort_entries(entries: Array[Dictionary], minimize_eval: bool) -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if absf(sa - sb) > 0.0001:
			return sa < sb if minimize_eval else sa > sb
		return str(a["key"]) < str(b["key"])
	)


static func _select_diverse(entries: Array[Dictionary], num_plans: int, minimize_eval: bool) -> Array[Dictionary]:
	if entries.is_empty() or num_plans <= 0:
		return []
	_sort_entries(entries, minimize_eval)
	var chosen: Array[Dictionary] = []
	var used_tile_sets: Dictionary = {}
	var used_keys: Dictionary = {}

	# Pass 1: strictly require >= 1 tile difference between plans
	for entry: Dictionary in entries:
		if chosen.size() >= num_plans:
			break
		var tkey: String = str(entry["tile_key"])
		if used_tile_sets.has(tkey):
			continue
		used_tile_sets[tkey] = true
		used_keys[str(entry["key"])] = true
		chosen.append(entry)

	# Pass 2: if fewer distinct tile sets exist than num_plans (tiny board), allow distinct action kinds
	if chosen.size() < num_plans:
		for entry: Dictionary in entries:
			if chosen.size() >= num_plans:
				break
			var k: String = str(entry["key"])
			if used_keys.has(k):
				continue
			used_keys[k] = true
			chosen.append(entry)

	return chosen


static func _pad_partial_beam(
	cur_beam: Array[Dictionary],
	state: GameState,
	needed: int,
	max_per_tile: int,
	num_plans: int
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in cur_beam:
		if out.size() >= num_plans:
			break
		var acts: Array[PlayerAction] = (entry["actions"] as Array[PlayerAction]).duplicate()
		acts = ensure_valid_actions(state, acts, needed, max_per_tile)
		out.append({
			"actions": acts,
			"score": float(entry["score"]),
			"key": canonical_plan_key(acts),
			"tile_key": canonical_tile_set_key(acts),
		})
	return out


static func ensure_valid_actions(
	state: GameState,
	actions: Array[PlayerAction],
	needed: int,
	max_per_tile: int
) -> Array[PlayerAction]:
	var valid: Array[PlayerAction] = []
	var counts: Dictionary = {}
	var n: int = state.get_size()
	for a: PlayerAction in actions:
		if valid.size() >= needed:
			break
		if a == null or a.tile_idx < 0 or a.tile_idx >= n:
			continue
		if state.tile_type[a.tile_idx] != SimTypes.TileType.SOIL:
			continue
		if a.kind != SimTypes.ActionKind.DIG and a.kind != SimTypes.ActionKind.RAISE:
			continue
		var c: int = int(counts.get(a.tile_idx, 0))
		if c >= max_per_tile:
			continue
		counts[a.tile_idx] = c + 1
		valid.append(PlayerAction.new(a.tile_idx, a.kind))

	if valid.size() < needed:
		for i: int in range(n):
			if valid.size() >= needed:
				break
			if state.tile_type[i] != SimTypes.TileType.SOIL:
				continue
			while int(counts.get(i, 0)) < max_per_tile and valid.size() < needed:
				counts[i] = int(counts.get(i, 0)) + 1
				var kind: int = SimTypes.ActionKind.DIG if int(state.tile_height[i]) > 0 else SimTypes.ActionKind.RAISE
				valid.append(PlayerAction.new(i, kind))
	return valid


static func fallback_legal_actions(state: GameState, balance: BalanceConfig) -> Array[PlayerAction]:
	var empty: Array[PlayerAction] = []
	return ensure_valid_actions(state, empty, state.get_actions_per_round(balance), maxi(1, balance.max_actions_per_tile))
