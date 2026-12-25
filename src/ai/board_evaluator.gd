class_name BoardEvaluator
extends RefCounted
## Pure, thread-safe, zero-cheat heuristic evaluator for Monsoon Lines.
## Uses ONLY public GameState arrays and the currently visible rain_queue entries.
## Completely symmetric with respect to 180-degree board rotation.


static func evaluate(
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profile: AIProfile
) -> float:
	var opp: int = SimTypes.PlayerId.P2 if player == SimTypes.PlayerId.P1 else SimTypes.PlayerId.P1
	var p_idx: int = player - 1
	var o_idx: int = opp - 1
	var own_h: int = state.harvests[p_idx]
	var opp_h: int = state.harvests[o_idx]

	if state.finished:
		if state.winner == player:
			return profile.win_score + float(own_h - opp_h) * 10.0 - float(state.round_index) * profile.round_win_urgency
		if state.winner == opp:
			return -profile.win_score + float(own_h - opp_h) * 10.0 + float(state.round_index) * profile.round_win_urgency
		return 0.0

	var score: float = float(own_h - opp_h) * profile.harvest_diff
	var own_pos: float = 0.0
	var opp_pos: float = 0.0

	var w_dim: int = state.width
	var h_dim: int = state.grid_height
	var n: int = w_dim * h_dim
	var t_type: PackedByteArray = state.tile_type
	var t_owner: PackedByteArray = state.tile_owner
	var t_height: PackedByteArray = state.tile_height
	var t_base: PackedByteArray = state.base_height
	var t_water: PackedInt32Array = state.water
	var t_crop: PackedByteArray = state.crop_stage
	var t_bund: PackedByteArray = state.bund_pressure

	var f_flood: int = balance.field_flood_threshold
	var f_max: int = balance.field_water_max
	var stage_near_harvest: int = balance.stages_per_harvest - 1

	var own_fields_buf := PackedInt32Array()
	var opp_fields_buf := PackedInt32Array()

	# 1. Fields: crop progress + stage-2 bonus + standing water health + immediate neighbor supply/threat
	var supply_w: float = profile.standing_water_supply
	var flood_w: float = profile.standing_water_flood_threat
	for i: int in range(n):
		if t_type[i] == SimTypes.TileType.FIELD:
			var owner: int = int(t_owner[i])
			if owner != player and owner != opp:
				continue
			var is_own: bool = (owner == player)
			if is_own:
				own_fields_buf.append(i)
			else:
				opp_fields_buf.append(i)

			var stage: int = int(t_crop[i])
			var w_val: int = t_water[i]
			var f_score: float = float(stage) * profile.crop_stage_progress
			if stage == stage_near_harvest:
				f_score += profile.stage_2_bonus

			if w_val == 0:
				f_score += profile.field_water_0
				if stage > 0:
					f_score -= float(stage) * profile.field_dry_crop_penalty
			elif w_val == 1:
				f_score += profile.field_water_1
			elif w_val <= f_max:
				f_score += profile.field_water_2
			else:
				f_score += profile.field_water_3plus
				f_score -= float(w_val - f_flood) * profile.field_excess_water_penalty

			# Local standing water supply / threat on adjacent soil
			if supply_w > 0.0 or flood_w > 0.0:
				var r: int = i / w_dim
				var c: int = i % w_dim
				var f_h: int = int(t_height[i])
				var f_s: int = f_h + w_val
				var adj_supply: float = 0.0
				var adj_threat: float = 0.0

				if r > 0:
					var nb: int = i - w_dim
					var nw: int = t_water[nb]
					if nw > 0 and t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + nw
						if nw >= f_flood and ns >= f_s:
							adj_threat += 1.0
						elif w_val == 0 and ns >= f_h + 1:
							adj_supply += 1.0
				if r < h_dim - 1:
					var nb: int = i + w_dim
					var nw: int = t_water[nb]
					if nw > 0 and t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + nw
						if nw >= f_flood and ns >= f_s:
							adj_threat += 1.0
						elif w_val == 0 and ns >= f_h + 1:
							adj_supply += 1.0
				if c > 0:
					var nb: int = i - 1
					var nw: int = t_water[nb]
					if nw > 0 and t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + nw
						if nw >= f_flood and ns >= f_s:
							adj_threat += 1.0
						elif w_val == 0 and ns >= f_h + 1:
							adj_supply += 1.0
				if c < w_dim - 1:
					var nb: int = i + 1
					var nw: int = t_water[nb]
					if nw > 0 and t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + nw
						if nw >= f_flood and ns >= f_s:
							adj_threat += 1.0
						elif w_val == 0 and ns >= f_h + 1:
							adj_supply += 1.0

				f_score += adj_supply * supply_w - adj_threat * flood_w

			if is_own:
				own_pos += f_score
			else:
				opp_pos += f_score

	score += own_pos - opp_pos * profile.opponent_denial_factor

	# 2. Stressed bund risk vs attack based on nearest field ownership (180-deg symmetric)
	if profile.bund_pressure_risk > 0.0 or profile.bund_pressure_attack > 0.0:
		for i: int in range(n):
			var bp: int = int(t_bund[i])
			if bp <= 0:
				continue
			if t_type[i] != SimTypes.TileType.SOIL or t_height[i] <= t_base[i]:
				continue
			var br: int = i / w_dim
			var bc: int = i % w_dim
			var min_own_d: int = 999
			var min_opp_d: int = 999
			for fi: int in own_fields_buf:
				var d: int = absi(br - (fi / w_dim)) + absi(bc - (fi % w_dim))
				if d < min_own_d:
					min_own_d = d
			for fi: int in opp_fields_buf:
				var d: int = absi(br - (fi / w_dim)) + absi(bc - (fi % w_dim))
				if d < min_opp_d:
					min_opp_d = d
			if min_own_d < min_opp_d:
				score -= float(bp) * profile.bund_pressure_risk
			elif min_opp_d < min_own_d:
				score += float(bp) * profile.bund_pressure_attack

	# 3. Visible future rain alignment (rain_queue[0] = next round, rain_queue[1] = round after)
	var rq_size: int = state.rain_queue.size()
	if rq_size > 0 and profile.future_rain_n1_alignment > 0.0:
		score += _score_rain_alignment(state, state.rain_queue[0], player, opp, balance, profile) * profile.future_rain_n1_alignment
	if rq_size > 1 and profile.future_rain_n2_alignment > 0.0:
		score += _score_rain_alignment(state, state.rain_queue[1], player, opp, balance, profile) * profile.future_rain_n2_alignment

	# 4. Farmer safety, mobility, and centrality (strictly 180-deg symmetric; skipped if absent)
	var own_f: int = state.get_farmer_pos(player)
	var opp_f: int = state.get_farmer_pos(opp)
	if own_f >= 0 and own_f < n:
		score += _score_farmer_pos(state, own_f, own_fields_buf, balance, profile)
	if opp_f >= 0 and opp_f < n:
		score -= _score_farmer_pos(state, opp_f, opp_fields_buf, balance, profile) * profile.opponent_denial_factor

	return score


static func _score_farmer_pos(
	state: GameState,
	f_idx: int,
	own_fields: PackedInt32Array,
	balance: BalanceConfig,
	profile: AIProfile
) -> float:
	var w_dim: int = state.width
	var h_dim: int = state.grid_height
	var fr: int = f_idx / w_dim
	var fc: int = f_idx % w_dim
	var fh: int = int(state.tile_height[f_idx])
	var s: float = 0.0

	# Penalty for ending on deep impassable water.
	if state.water[f_idx] >= balance.impassable_water_depth:
		s -= profile.farmer_flood_penalty

	# Fast 4-neighbor mobility count.
	var exits: int = 0
	var imp_w: int = balance.impassable_water_depth
	var max_c: int = balance.max_climb_diff
	if fr > 0:
		var nb: int = f_idx - w_dim
		if state.tile_type[nb] != SimTypes.TileType.ROCK and state.water[nb] < imp_w and absi(int(state.tile_height[nb]) - fh) <= max_c:
			exits += 1
	if fr < h_dim - 1:
		var nb: int = f_idx + w_dim
		if state.tile_type[nb] != SimTypes.TileType.ROCK and state.water[nb] < imp_w and absi(int(state.tile_height[nb]) - fh) <= max_c:
			exits += 1
	if fc > 0:
		var nb: int = f_idx - 1
		if state.tile_type[nb] != SimTypes.TileType.ROCK and state.water[nb] < imp_w and absi(int(state.tile_height[nb]) - fh) <= max_c:
			exits += 1
	if fc < w_dim - 1:
		var nb: int = f_idx + 1
		if state.tile_type[nb] != SimTypes.TileType.ROCK and state.water[nb] < imp_w and absi(int(state.tile_height[nb]) - fh) <= max_c:
			exits += 1
	s += float(exits) * profile.farmer_mobility_weight
	if exits == 0:
		s -= profile.farmer_flood_penalty * 0.6

	# Centrality toward own fields.
	if not own_fields.is_empty():
		var min_d: int = 99
		for fi: int in own_fields:
			var d: int = absi(fr - (fi / w_dim)) + absi(fc - (fi % w_dim))
			if d < min_d:
				min_d = d
		s += profile.farmer_centrality_weight * maxf(0.0, 1.0 - float(min_d) / 10.0)
	return s


## Symmetric multi-path downhill propagation estimate for a visible RainRound.
## Does not allocate neighbor arrays and breaks ties identically for P1 and P2.
static func _score_rain_alignment(
	state: GameState,
	rain_round: RainRound,
	player: int,
	opp: int,
	balance: BalanceConfig,
	profile: AIProfile
) -> float:
	if rain_round == null or rain_round.drops.is_empty():
		return 0.0

	var w_dim: int = state.width
	var h_dim: int = state.grid_height
	var n: int = w_dim * h_dim
	var t_type: PackedByteArray = state.tile_type
	var t_owner: PackedByteArray = state.tile_owner
	var t_height: PackedByteArray = state.tile_height
	var t_water: PackedInt32Array = state.water
	var t_outflow: PackedByteArray = state.is_outflow
	var f_flood: int = balance.field_flood_threshold

	var own_align: float = 0.0
	var opp_align: float = 0.0

	# Reuse two pairs of buffers across drops/depths to avoid per-step allocations.
	var mass := PackedFloat32Array()
	var next_mass := PackedFloat32Array()
	var next_in := PackedByteArray()
	mass.resize(n)
	next_mass.resize(n)
	next_in.resize(n)
	var active := PackedInt32Array()
	var next_active := PackedInt32Array()

	for entry: Dictionary in rain_round.drops:
		var drop_idx: int = int(entry["tile_idx"])
		var amt: int = int(entry["amount"])
		if amt <= 0 or drop_idx < 0 or drop_idx >= n:
			continue
		if t_type[drop_idx] == SimTypes.TileType.ROCK:
			continue

		mass.fill(0.0)
		mass[drop_idx] = float(amt)
		active.clear()
		active.append(drop_idx)

		for depth: int in range(4):
			next_active.clear()
			next_mass.fill(0.0)
			next_in.fill(0)

			for idx: int in active:
				var m: float = mass[idx]
				if m < 0.08:
					continue
				if t_outflow[idx] == 1 and int(t_height[idx]) + t_water[idx] >= 2:
					m *= 0.5
				var eff_s: int = int(t_height[idx]) + t_water[idx] + (amt if idx == drop_idx and depth == 0 else int(ceil(m)))
				var r: int = idx / w_dim
				var c: int = idx % w_dim

				var min_s: int = 999
				var nb_count: int = 0
				var nb0: int = -1
				var nb1: int = -1
				var nb2: int = -1
				var nb3: int = -1

				if r > 0:
					var nb: int = idx - w_dim
					if t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + t_water[nb]
						if ns <= eff_s - 1:
							if ns < min_s:
								min_s = ns
								nb0 = nb
								nb_count = 1
							elif ns == min_s:
								nb1 = nb
								nb_count = 2
				if r < h_dim - 1:
					var nb: int = idx + w_dim
					if t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + t_water[nb]
						if ns <= eff_s - 1:
							if ns < min_s:
								min_s = ns
								nb0 = nb
								nb_count = 1
							elif ns == min_s:
								if nb_count == 1: nb1 = nb
								elif nb_count == 2: nb2 = nb
								nb_count += 1
				if c > 0:
					var nb: int = idx - 1
					if t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + t_water[nb]
						if ns <= eff_s - 1:
							if ns < min_s:
								min_s = ns
								nb0 = nb
								nb_count = 1
							elif ns == min_s:
								if nb_count == 1: nb1 = nb
								elif nb_count == 2: nb2 = nb
								elif nb_count == 3: nb3 = nb
								nb_count += 1
				if c < w_dim - 1:
					var nb: int = idx + 1
					if t_type[nb] != SimTypes.TileType.ROCK:
						var ns: int = int(t_height[nb]) + t_water[nb]
						if ns <= eff_s - 1:
							if ns < min_s:
								min_s = ns
								nb0 = nb
								nb_count = 1
							elif ns == min_s:
								if nb_count == 1: nb1 = nb
								elif nb_count == 2: nb2 = nb
								elif nb_count == 3: nb3 = nb
								nb_count += 1

				if nb_count == 0:
					continue
				var flow_ratio: float = 0.72 if (eff_s - min_s) >= balance.flow_diff_threshold else 0.30
				var share: float = (m * flow_ratio) / float(nb_count)

				for k: int in range(nb_count):
					var nb_idx: int = nb0 if k == 0 else (nb1 if k == 1 else (nb2 if k == 2 else nb3))
					var nb_t: int = int(t_type[nb_idx])
					if nb_t == SimTypes.TileType.FIELD:
						var owner: int = int(t_owner[nb_idx])
						var fw: int = t_water[nb_idx]
						var delta: float = 0.0
						if fw == 0:
							delta = share * 1.1
						elif fw == 1:
							if share >= 1.5:
								delta = -share * 0.65
							else:
								delta = share * 0.35
						elif fw >= f_flood - 1:
							delta = -share * 0.9
						if owner == player:
							own_align += delta
						elif owner == opp:
							opp_align += delta
					else:
						next_mass[nb_idx] += share
						if next_in[nb_idx] == 0:
							next_in[nb_idx] = 1
							next_active.append(nb_idx)

			if next_active.is_empty():
				break
			var tmp_a: PackedInt32Array = active
			active = next_active
			next_active = tmp_a
			var tmp_m: PackedFloat32Array = mass
			mass = next_mass
			next_mass = tmp_m

	return own_align - opp_align * profile.opponent_denial_factor
