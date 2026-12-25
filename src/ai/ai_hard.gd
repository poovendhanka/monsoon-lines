class_name AIHard
extends RefCounted
## Pure, thread-safe, zero-cheat 2-round simultaneous maximin lookahead AI.
##
## Stage 1: Beam top K=10 AI plans + top M=6 opponent plans (greedy + anti-AI sabotage).
## Stage 2: K×M Round-N simultaneous matrix scored via 0.65 * min_opp + 0.35 * mean_opp.
## Stage 3: Top B=4 survivors (from worst-case opp reply) expanded on Round N+1 rain
##          (top 3 AI follow-ups × top 2 opp replies), discounted by gamma=0.75 + N+2 alignment.
## Enforces a strict wall-clock Time.get_ticks_msec() budget guard returning the best valid plan so far.


static func choose_actions(
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profile: AIProfile = null,
	budget_ms_override: int = -1,
	rng_seed: int = -1
) -> Array[PlayerAction]:
	if state == null or state.finished:
		return []
	if player != SimTypes.PlayerId.P1 and player != SimTypes.PlayerId.P2:
		return []

	var prof: AIProfile = profile if profile != null else AIProfile.default_hard()
	var needed: int = state.get_actions_per_round(balance)
	var max_per_tile: int = maxi(1, balance.max_actions_per_tile)
	if needed <= 0:
		return []

	var budget_ms: int = budget_ms_override if budget_ms_override > 0 else prof.budget_ms
	var start_ms: int = Time.get_ticks_msec()
	var deadline_ms: int = start_ms + maxi(5, budget_ms)

	var opp: int = SimTypes.PlayerId.P2 if player == SimTypes.PlayerId.P1 else SimTypes.PlayerId.P1
	var search_state: GameState = CandidateGenerator.make_search_state(state)

	# Immediate guaranteed fallback so timeout at any point still returns valid unique actions.
	var best_plan: Array[PlayerAction] = CandidateGenerator.fallback_legal_actions(state, balance)

	var ai_candidates: PackedInt32Array = CandidateGenerator.get_candidates(search_state, player, balance, prof)
	if ai_candidates.is_empty():
		return best_plan

	# --- Stage 1a: Top K AI plans ---
	var k_plans: int = maxi(1, prof.ai_plan_count)
	var ai_entries: Array[Dictionary] = CandidateGenerator.build_beam_plans(
		search_state,
		player,
		balance,
		prof,
		ai_candidates,
		k_plans,
		prof.beam_width_1,
		prof.beam_width_2,
		[],
		false,
		player,
		deadline_ms,
		10
	)
	if ai_entries.is_empty():
		return best_plan

	best_plan = CandidateGenerator.ensure_valid_actions(state, ai_entries[0]["actions"], needed, max_per_tile)

	# Budget check before opponent generation
	if Time.get_ticks_msec() >= deadline_ms or ai_entries.size() == 1:
		return best_plan

	# --- Stage 1b: Top M Opponent plans (greedy + anti-AI sabotage) ---
	var opp_entries: Array[Dictionary] = []
	var opp_used_tiles: Dictionary = {}
	var m_greedy: int = maxi(0, prof.opp_greedy_count)
	var m_sabotage: int = maxi(0, prof.opp_sabotage_count)
	var m_total: int = maxi(1, prof.opp_plan_count)
	var opp_candidates: PackedInt32Array = CandidateGenerator.get_candidates(search_state, opp, balance, prof, mini(12, prof.candidate_cap))

	if m_greedy > 0 and Time.get_ticks_msec() < deadline_ms:
		var greedy_opp: Array[Dictionary] = CandidateGenerator.build_beam_plans(
			search_state,
			opp,
			balance,
			prof,
			opp_candidates,
			m_greedy,
			maxi(4, prof.beam_width_1 - 3),
			maxi(3, prof.beam_width_2 - 2),
			[],
			false,
			opp,
			deadline_ms,
			8
		)
		for entry: Dictionary in greedy_opp:
			var tkey: String = str(entry["tile_key"])
			if not opp_used_tiles.has(tkey):
				opp_used_tiles[tkey] = true
				opp_entries.append(entry)

	if m_sabotage > 0 and Time.get_ticks_msec() < deadline_ms:
		var sab_candidates: PackedInt32Array = _merge_sabotage_candidates(opp_candidates, best_plan, ai_candidates, mini(10, prof.candidate_cap))
		var sab_opp: Array[Dictionary] = CandidateGenerator.build_beam_plans(
			search_state,
			opp,
			balance,
			prof,
			sab_candidates,
			m_sabotage + 2,
			3,
			2,
			best_plan,
			true,
			player,
			deadline_ms,
			7
		)
		var added_sab: int = 0
		for entry: Dictionary in sab_opp:
			if added_sab >= m_sabotage or opp_entries.size() >= m_total:
				break
			var tkey: String = str(entry["tile_key"])
			if not opp_used_tiles.has(tkey):
				opp_used_tiles[tkey] = true
				opp_entries.append(entry)
				added_sab += 1

	if opp_entries.is_empty():
		return best_plan

	# --- Stage 2: K × M Simultaneous Round N matrix ---
	var min_w: float = prof.maximin_min_weight
	var mean_w: float = prof.maximin_mean_weight
	var survivors: Array[Dictionary] = []
	var best_r1_score: float = -1e18

	for i: int in range(ai_entries.size()):
		if Time.get_ticks_msec() >= deadline_ms:
			break
		var a_plan: Array[PlayerAction] = ai_entries[i]["actions"]
		var min_sc: float = 1e18
		var sum_sc: float = 0.0
		var count_j: int = 0
		var worst_state: GameState = null
		var worst_sc: float = 1e18

		for j: int in range(opp_entries.size()):
			if Time.get_ticks_msec() >= deadline_ms:
				break
			var o_plan: Array[PlayerAction] = opp_entries[j]["actions"]
			var res: RoundResult
			if player == SimTypes.PlayerId.P1:
				res = Simulation.resolve_round(search_state, a_plan, o_plan, balance, false)
			else:
				res = Simulation.resolve_round(search_state, o_plan, a_plan, balance, false)
			var sc: float = BoardEvaluator.evaluate(res.state, player, balance, prof)
			sum_sc += sc
			count_j += 1
			if sc < min_sc:
				min_sc = sc
				worst_sc = sc
				worst_state = res.state

		if count_j == 0:
			break
		var mean_sc: float = sum_sc / float(count_j)
		var combined: float = min_w * min_sc + mean_w * mean_sc
		survivors.append({
			"actions": a_plan,
			"r1_score": combined,
			"worst_sc": worst_sc,
			"worst_state": worst_state,
			"key": str(ai_entries[i]["key"]),
		})
		if combined > best_r1_score:
			best_r1_score = combined
			best_plan = CandidateGenerator.ensure_valid_actions(state, a_plan, needed, max_per_tile)

	if survivors.is_empty():
		return best_plan

	survivors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["r1_score"])
		var sb: float = float(b["r1_score"])
		if absf(sa - sb) > 0.0001:
			return sa > sb
		return str(a["key"]) < str(b["key"])
	)
	best_plan = CandidateGenerator.ensure_valid_actions(state, survivors[0]["actions"], needed, max_per_tile)

	# --- Stage 3: 2-round lookahead on top B survivors ---
	var can_lookahead: bool = (
		prof.lookahead_survivors > 0
		and prof.stage3_ai_plans > 0
		and state.round_index < balance.max_rounds
		and search_state.rain_queue.size() > 1
		and Time.get_ticks_msec() < deadline_ms
	)
	if not can_lookahead:
		return best_plan

	var gamma: float = prof.lookahead_gamma
	var num_surv: int = mini(prof.lookahead_survivors, survivors.size())
	var s3_ai_cap: int = maxi(1, prof.stage3_ai_plans)
	var s3_opp_cap: int = maxi(1, prof.stage3_opp_plans)
	var s3_cand_cap: int = maxi(6, mini(8, prof.candidate_cap))
	var final_best_score: float = -1e18
	var final_best_plan: Array[PlayerAction] = best_plan
	var evaluated_any_s3: bool = false

	# Slight optional deterministic tie-break jitter only when rng_seed explicitly provided
	var rng: RandomNumberGenerator = null
	if rng_seed >= 0:
		rng = RandomNumberGenerator.new()
		rng.seed = rng_seed

	for s_idx: int in range(num_surv):
		if Time.get_ticks_msec() >= deadline_ms:
			break
		var surv: Dictionary = survivors[s_idx]
		var r1_score: float = float(surv["r1_score"])
		var worst_sc: float = float(surv["worst_sc"])
		var s1: GameState = surv["worst_state"]
		if s1 == null or s1.finished or s1.rain_queue.is_empty():
			var sc_done: float = r1_score
			if rng != null:
				sc_done += rng.randf_range(-0.0005, 0.0005)
			if not evaluated_any_s3 or sc_done > final_best_score:
				final_best_score = sc_done
				final_best_plan = surv["actions"]
				evaluated_any_s3 = true
			continue

		var s3_ai_cands: PackedInt32Array = CandidateGenerator.get_candidates(s1, player, balance, prof, s3_cand_cap)
		var s3_ai_plans: Array[Dictionary] = CandidateGenerator.build_beam_plans(
			s1,
			player,
			balance,
			prof,
			s3_ai_cands,
			s3_ai_cap,
			3,
			2,
			[],
			false,
			player,
			deadline_ms,
			7
		)
		if s3_ai_plans.is_empty() or Time.get_ticks_msec() >= deadline_ms:
			var sc_fb: float = r1_score
			if not evaluated_any_s3 or sc_fb > final_best_score:
				final_best_score = sc_fb
				final_best_plan = surv["actions"]
				evaluated_any_s3 = true
			continue

		var s3_opp_cands: PackedInt32Array = CandidateGenerator.get_candidates(s1, opp, balance, prof, s3_cand_cap)
		var s3_opp_plans: Array[Dictionary] = CandidateGenerator.build_beam_plans(
			s1,
			opp,
			balance,
			prof,
			s3_opp_cands,
			s3_opp_cap,
			2,
			2,
			[],
			false,
			opp,
			deadline_ms,
			6
		)

		var best_r2_score: float = worst_sc
		if not s3_opp_plans.is_empty():
			var found_r2: bool = false
			for ai2: Dictionary in s3_ai_plans:
				if Time.get_ticks_msec() >= deadline_ms:
					break
				var a2_plan: Array[PlayerAction] = ai2["actions"]
				var min2: float = 1e18
				var sum2: float = 0.0
				var cnt2: int = 0
				for op2: Dictionary in s3_opp_plans:
					if Time.get_ticks_msec() >= deadline_ms:
						break
					var o2_plan: Array[PlayerAction] = op2["actions"]
					var r2: RoundResult
					if player == SimTypes.PlayerId.P1:
						r2 = Simulation.resolve_round(s1, a2_plan, o2_plan, balance, false)
					else:
						r2 = Simulation.resolve_round(s1, o2_plan, a2_plan, balance, false)
					var sc2: float = BoardEvaluator.evaluate(r2.state, player, balance, prof)
					sum2 += sc2
					cnt2 += 1
					if sc2 < min2:
						min2 = sc2
				if cnt2 > 0:
					var comb2: float = min_w * min2 + mean_w * (sum2 / float(cnt2))
					if not found_r2 or comb2 > best_r2_score:
						best_r2_score = comb2
						found_r2 = true
		else:
			best_r2_score = float(s3_ai_plans[0]["score"])

		# Discounted marginal Round N+1 improvement (includes N+2 rain alignment in BoardEvaluator).
		var total_score: float = r1_score + gamma * (best_r2_score - worst_sc)
		if rng != null:
			total_score += rng.randf_range(-0.0005, 0.0005)
		if not evaluated_any_s3 or total_score > final_best_score:
			final_best_score = total_score
			final_best_plan = surv["actions"]
			evaluated_any_s3 = true

	if evaluated_any_s3:
		return CandidateGenerator.ensure_valid_actions(state, final_best_plan, needed, max_per_tile)
	return best_plan


static func _merge_sabotage_candidates(
	opp_candidates: PackedInt32Array,
	ai_best_plan: Array[PlayerAction],
	ai_candidates: PackedInt32Array,
	cap: int
) -> PackedInt32Array:
	var out := PackedInt32Array()
	var seen: Dictionary = {}
	# Prioritize canceling AI's best target tiles first
	for a: PlayerAction in ai_best_plan:
		if not seen.has(a.tile_idx):
			seen[a.tile_idx] = true
			out.append(a.tile_idx)
	# Then top AI-relevant tiles (for flooding/stealing/diverting)
	var take_ai: int = mini(6, ai_candidates.size())
	for k: int in range(take_ai):
		var t: int = ai_candidates[k]
		if not seen.has(t):
			seen[t] = true
			out.append(t)
	# Fill remaining slots from opponent tactical candidates
	for t: int in opp_candidates:
		if out.size() >= cap:
			break
		if not seen.has(t):
			seen[t] = true
			out.append(t)
	return out


## Movement-aware 2-round simultaneous maximin AI returning valid interleaved TurnCommand plans.
static func choose_plan(
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profile: AIProfile = null,
	budget_ms_override: int = -1,
	rng_seed: int = -1
) -> Array[TurnCommand]:
	if state == null or state.finished:
		return []
	if player != SimTypes.PlayerId.P1 and player != SimTypes.PlayerId.P2:
		return []
	if state.get_farmer_pos(player) < 0:
		return []

	var prof: AIProfile = profile if profile != null else AIProfile.default_hard()
	var budget_ms: int = budget_ms_override if budget_ms_override > 0 else prof.budget_ms
	var deadline_ms: int = Time.get_ticks_msec() + maxi(5, budget_ms)

	var opp: int = SimTypes.PlayerId.P2 if player == SimTypes.PlayerId.P1 else SimTypes.PlayerId.P1
	var search_state: GameState = CandidateGenerator.make_search_state(state)

	var rng: RandomNumberGenerator = null
	if rng_seed >= 0:
		rng = RandomNumberGenerator.new()
		rng.seed = rng_seed

	var best_plan: Array[TurnCommand] = []

	# Stage 1a: Beam top K diverse AI plans
	var k_plans: int = maxi(1, prof.ai_plan_count)
	var ai_entries: Array[Dictionary] = PlanGenerator.build_beam_turn_plans(
		search_state,
		player,
		balance,
		prof,
		k_plans,
		maxi(1, prof.beam_width_1),
		maxi(1, prof.beam_width_2),
		[],
		false,
		player,
		deadline_ms,
		mini(9, prof.candidate_cap)
	)
	if ai_entries.is_empty():
		return best_plan
	best_plan = PlanGenerator.ensure_valid_plan(state, player, ai_entries[0]["plan"], balance)
	if Time.get_ticks_msec() >= deadline_ms or ai_entries.size() == 1:
		return best_plan

	# Stage 1b: Beam top M opponent plans (greedy + anti-AI reply)
	var opp_entries: Array[Dictionary] = []
	var m_greedy: int = maxi(1, prof.opp_greedy_count)
	if search_state.get_farmer_pos(opp) >= 0 and Time.get_ticks_msec() < deadline_ms:
		opp_entries = PlanGenerator.build_beam_turn_plans(
			search_state,
			opp,
			balance,
			prof,
			m_greedy,
			maxi(3, prof.beam_width_1 - 2),
			maxi(2, prof.beam_width_2 - 2),
			[],
			false,
			opp,
			deadline_ms,
			mini(7, prof.candidate_cap)
		)
	if search_state.get_farmer_pos(opp) >= 0 and prof.opp_sabotage_count > 0 and Time.get_ticks_msec() < deadline_ms:
		var sab_entries: Array[Dictionary] = PlanGenerator.build_beam_turn_plans(
			search_state,
			opp,
			balance,
			prof,
			prof.opp_sabotage_count,
			3,
			2,
			best_plan,
			true,
			player,
			deadline_ms,
			mini(6, prof.candidate_cap)
		)
		for se: Dictionary in sab_entries:
			if opp_entries.size() >= maxi(1, prof.opp_plan_count):
				break
			opp_entries.append(se)

	if opp_entries.is_empty():
		opp_entries.append({"plan": [] as Array[TurnCommand]})

	# Stage 2: K × M simultaneous payoff matrix scored with maximin blend
	var min_w: float = prof.maximin_min_weight
	var mean_w: float = prof.maximin_mean_weight
	var scored_r1: Array[Dictionary] = []

	for ai_e: Dictionary in ai_entries:
		if Time.get_ticks_msec() >= deadline_ms:
			break
		var a_plan: Array = ai_e["plan"]
		var min_sc: float = 1e18
		var sum_sc: float = 0.0
		var cnt: int = 0
		var worst_state: GameState = null

		for opp_e: Dictionary in opp_entries:
			var o_plan: Array = opp_e["plan"]
			var res: RoundResult
			if player == SimTypes.PlayerId.P1:
				res = Simulation.resolve_round_plans(search_state, a_plan, o_plan, balance, false)
			else:
				res = Simulation.resolve_round_plans(search_state, o_plan, a_plan, balance, false)
			var sc: float = BoardEvaluator.evaluate(res.state, player, balance, prof)
			sum_sc += sc
			cnt += 1
			if sc < min_sc:
				min_sc = sc
				worst_state = res.state

		if cnt > 0:
			var comb: float = min_w * min_sc + mean_w * (sum_sc / float(cnt))
			if rng != null:
				comb += rng.randf_range(-0.001, 0.001)
			scored_r1.append({
				"plan": a_plan,
				"score": comb,
				"worst_sc": min_sc,
				"worst_state": worst_state,
			})

	if scored_r1.is_empty():
		return best_plan

	scored_r1.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["score"]) > float(b["score"])
	)
	best_plan = PlanGenerator.ensure_valid_plan(state, player, scored_r1[0]["plan"], balance)

	# Stage 3: Round N+1 lookahead from carried-over farmer positions of top B survivors
	var survivors_k: int = mini(prof.lookahead_survivors, scored_r1.size())
	var gamma: float = prof.lookahead_gamma
	if survivors_k <= 0 or gamma <= 0.0 or Time.get_ticks_msec() >= deadline_ms:
		return best_plan

	var final_best_score: float = -1e18
	var final_best_plan: Array = scored_r1[0]["plan"]
	var eval_any: bool = false

	for si: int in range(survivors_k):
		if Time.get_ticks_msec() >= deadline_ms:
			break
		var surv: Dictionary = scored_r1[si]
		var s1: GameState = surv["worst_state"]
		var r1_sc: float = float(surv["score"])
		var worst_sc: float = float(surv["worst_sc"])
		if s1 == null or s1.finished or s1.round_index > balance.max_rounds or s1.rain_queue.is_empty():
			if not eval_any or r1_sc > final_best_score:
				final_best_score = r1_sc
				final_best_plan = surv["plan"]
				eval_any = true
			continue

		var s3_ai: Array[Dictionary] = PlanGenerator.build_beam_turn_plans(
			s1, player, balance, prof, maxi(1, prof.stage3_ai_plans), 3, 2, [], false, player, deadline_ms, 5
		)
		if s3_ai.is_empty():
			if not eval_any or r1_sc > final_best_score:
				final_best_score = r1_sc
				final_best_plan = surv["plan"]
				eval_any = true
			continue

		var best_r2: float = float(s3_ai[0]["score"])
		var s3_opp: Array[Dictionary] = []
		if s1.get_farmer_pos(opp) >= 0 and Time.get_ticks_msec() < deadline_ms:
			s3_opp = PlanGenerator.build_beam_turn_plans(
				s1, opp, balance, prof, maxi(1, prof.stage3_opp_plans), 2, 1, [], false, opp, deadline_ms, 4
			)
		if not s3_opp.is_empty():
			var found_r2: bool = false
			for a2_e: Dictionary in s3_ai:
				if Time.get_ticks_msec() >= deadline_ms:
					break
				var min2: float = 1e18
				var sum2: float = 0.0
				var cnt2: int = 0
				for o2_e: Dictionary in s3_opp:
					var r2: RoundResult
					if player == SimTypes.PlayerId.P1:
						r2 = Simulation.resolve_round_plans(s1, a2_e["plan"], o2_e["plan"], balance, false)
					else:
						r2 = Simulation.resolve_round_plans(s1, o2_e["plan"], a2_e["plan"], balance, false)
					var sc2: float = BoardEvaluator.evaluate(r2.state, player, balance, prof)
					sum2 += sc2
					cnt2 += 1
					if sc2 < min2:
						min2 = sc2
				if cnt2 > 0:
					var comb2: float = min_w * min2 + mean_w * (sum2 / float(cnt2))
					if not found_r2 or comb2 > best_r2:
						best_r2 = comb2
						found_r2 = true

		var total_sc: float = r1_sc + gamma * (best_r2 - worst_sc)
		if not eval_any or total_sc > final_best_score:
			final_best_score = total_sc
			final_best_plan = surv["plan"]
			eval_any = true

	if eval_any:
		return PlanGenerator.ensure_valid_plan(state, player, final_best_plan, balance)
	return best_plan
