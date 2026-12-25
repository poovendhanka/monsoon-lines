class_name Simulation
extends RefCounted
## Pure, deterministic, simultaneous-turn rules engine for Monsoon Lines.
##
## Callers should validate human/AI submissions with `validate_actions()` before
## calling `resolve_round()`. `resolve_round()` intentionally allows partial or
## empty action arrays so unit tests, tutorials, and `preview_round()` work cleanly.


static func is_legal_soil_target(state: GameState, idx: int) -> bool:
	if idx < 0 or idx >= state.get_size():
		return false
	return state.tile_type[idx] == SimTypes.TileType.SOIL


static func validate_actions(
	state: GameState,
	player: int,
	actions: Array,
	balance: BalanceConfig
) -> Dictionary:
	if state.finished:
		return {"ok": false, "error": "game_already_finished"}
	if player != SimTypes.PlayerId.P1 and player != SimTypes.PlayerId.P2:
		return {"ok": false, "error": "invalid_player"}

	var required: int = state.get_actions_per_round(balance)
	if actions.size() != required:
		return {
			"ok": false,
			"error": "wrong_action_count: expected %d, got %d" % [required, actions.size()],
		}

	var per_tile: Dictionary = {}
	for i: int in range(actions.size()):
		var act_v: Variant = actions[i]
		if not (act_v is PlayerAction):
			return {"ok": false, "error": "invalid_action_object_at_%d" % i}
		var act: PlayerAction = act_v
		if act.kind != SimTypes.ActionKind.DIG and act.kind != SimTypes.ActionKind.RAISE:
			return {"ok": false, "error": "invalid_action_kind_at_%d" % i}
		if act.tile_idx < 0 or act.tile_idx >= state.get_size():
			return {"ok": false, "error": "out_of_bounds_tile_%d" % act.tile_idx}
		if not is_legal_soil_target(state, act.tile_idx):
			return {
				"ok": false,
				"error": "illegal_target_type_%s_at_%d" % [
					SimTypes.tile_type_name(state.tile_type[act.tile_idx]),
					act.tile_idx,
				],
			}
		var cnt: int = int(per_tile.get(act.tile_idx, 0)) + 1
		if cnt > balance.max_actions_per_tile:
			return {
				"ok": false,
				"error": "tile_action_cap_exceeded_at_%d" % act.tile_idx,
			}
		per_tile[act.tile_idx] = cnt

	return {"ok": true, "error": ""}


## Simulates the current round on a cloned state for a single player's draft actions
## (assuming the opponent plays no actions) so UI previews never mutate live state.
static func preview_round(
	state: GameState,
	player: int,
	actions: Array,
	balance: BalanceConfig,
	fixed_parity: int = -1
) -> RoundResult:
	if player == SimTypes.PlayerId.P1:
		return resolve_round(state, actions, [], balance, true, fixed_parity)
	return resolve_round(state, [], actions, balance, true, fixed_parity)


static func validate_turn_plan(
	state: GameState,
	player: int,
	plan: Array,
	balance: BalanceConfig
) -> Dictionary:
	if state == null:
		return {"ok": false, "error": "no_state"}
	if state.finished:
		return {"ok": false, "error": "game_already_finished"}
	if player != SimTypes.PlayerId.P1 and player != SimTypes.PlayerId.P2:
		return {"ok": false, "error": "invalid_player"}

	var n: int = state.get_size()
	var cur_pos: int = state.get_farmer_pos(player)
	if cur_pos < 0 or cur_pos >= n:
		return {"ok": false, "error": "invalid_farmer_pos"}

	var max_steps: int = state.get_max_steps(balance)
	var max_actions: int = state.get_actions_per_round(balance)
	var steps_used: int = 0
	var actions_used: int = 0
	var per_tile: Dictionary = {}
	var scratch_h: PackedByteArray = state.tile_height.duplicate()

	for i: int in range(plan.size()):
		var cmd_v: Variant = plan[i]
		if not (cmd_v is TurnCommand):
			return {"ok": false, "error": "invalid_command_object_at_%d" % i}
		var cmd: TurnCommand = cmd_v
		if cmd.target_idx < 0 or cmd.target_idx >= n:
			return {"ok": false, "error": "out_of_bounds_tile_%d" % cmd.target_idx}

		if cmd.kind == TurnCommand.Kind.MOVE:
			steps_used += 1
			if steps_used > max_steps:
				return {"ok": false, "error": "step_limit_exceeded"}
			if not Pathfinder.is_step_passable(state, cur_pos, cmd.target_idx, balance, scratch_h):
				var reason: String = Pathfinder.get_step_block_reason(state, cur_pos, cmd.target_idx, balance, scratch_h)
				return {"ok": false, "error": "illegal_move_%s_at_%d" % [reason, cmd.target_idx]}
			cur_pos = cmd.target_idx
		elif cmd.kind == TurnCommand.Kind.DIG or cmd.kind == TurnCommand.Kind.RAISE:
			actions_used += 1
			if actions_used > max_actions:
				return {"ok": false, "error": "action_limit_exceeded"}
			if balance.require_adjacency_for_actions and not Pathfinder.are_orthogonal(state.width, cur_pos, cmd.target_idx):
				return {"ok": false, "error": "not_adjacent_at_%d" % cmd.target_idx}
			if not is_legal_soil_target(state, cmd.target_idx):
				return {"ok": false, "error": "illegal_target_type_at_%d" % cmd.target_idx}
			var cnt: int = int(per_tile.get(cmd.target_idx, 0)) + 1
			if cnt > balance.max_actions_per_tile:
				return {"ok": false, "error": "tile_action_cap_exceeded_at_%d" % cmd.target_idx}
			per_tile[cmd.target_idx] = cnt
			var delta: int = cmd.action_delta()
			scratch_h[cmd.target_idx] = clampi(int(scratch_h[cmd.target_idx]) + delta, balance.min_height, balance.max_height)
		else:
			return {"ok": false, "error": "invalid_command_kind_at_%d" % i}

	if not balance.allow_partial_actions and actions_used != max_actions:
		return {"ok": false, "error": "wrong_action_count: expected %d, got %d" % [max_actions, actions_used]}

	return {
		"ok": true,
		"error": "",
		"steps_used": steps_used,
		"actions_used": actions_used,
		"end_pos": cur_pos,
	}


static func preview_turn_plan(
	state: GameState,
	player: int,
	plan: Array,
	balance: BalanceConfig,
	fixed_parity: int = -1
) -> RoundResult:
	if player == SimTypes.PlayerId.P1:
		return resolve_round_plans(state, plan, [], balance, true, fixed_parity)
	return resolve_round_plans(state, [], plan, balance, true, fixed_parity)


## Resolves one simultaneous round from interleaved MOVE/DIG/RAISE TurnCommand plans.
## At each tick t:
##   1) Check action adjacency against pre-tick farmer positions, combine deltas (DIG+RAISE cancels), clamp 0..4.
##   2) Validate and execute MOVE commands against POST-action heights so newly dug/raised walls apply immediately.
## Any single blocked MOVE/ACTION fizzles cleanly without canceling subsequent commands.
static func resolve_round_plans(
	state: GameState,
	p1_plan: Array,
	p2_plan: Array,
	balance: BalanceConfig,
	record_events: bool = true,
	fixed_parity: int = -1
) -> RoundResult:
	var next: GameState = state.clone()
	var result := RoundResult.new()
	result.state = next
	var events: Array[SimEvent] = []
	result.events = events

	if next.finished:
		result.finished = true
		result.winner = next.winner
		result.reason = next.win_reason
		result.tie_break = next.win_tie_break
		var empty_oc := PackedByteArray()
		empty_oc.resize(next.get_size())
		empty_oc.fill(0)
		result.outflow_counts = empty_oc
		return result

	var n: int = next.get_size()
	var phase_step: int = 0
	var max_ticks: int = maxi(p1_plan.size(), p2_plan.size())

	var max_steps: int = next.get_max_steps(balance)
	var max_actions: int = next.get_actions_per_round(balance)
	var p1_steps: int = 0
	var p2_steps: int = 0
	var p1_acts: int = 0
	var p2_acts: int = 0
	var p1_per_tile: Dictionary = {}
	var p2_per_tile: Dictionary = {}

	for t: int in range(max_ticks):
		var c1: TurnCommand = p1_plan[t] as TurnCommand if t < p1_plan.size() and p1_plan[t] is TurnCommand else null
		var c2: TurnCommand = p2_plan[t] as TurnCommand if t < p2_plan.size() and p2_plan[t] is TurnCommand else null
		if c1 == null and c2 == null:
			continue

		var pos1_pre: int = next.get_farmer_pos(SimTypes.PlayerId.P1)
		var pos2_pre: int = next.get_farmer_pos(SimTypes.PlayerId.P2)
		var tick_emitted: bool = false

		# Phase A: Simultaneous terraforming actions against pre-tick farmer positions.
		var act_deltas: Dictionary = {}
		var act_p1: Dictionary = {}
		var act_p2: Dictionary = {}

		if c1 != null and c1.is_action():
			var ok1: bool = (
				p1_acts < max_actions
				and pos1_pre >= 0 and pos1_pre < n
				and c1.target_idx >= 0 and c1.target_idx < n
				and is_legal_soil_target(next, c1.target_idx)
				and (not balance.require_adjacency_for_actions or Pathfinder.are_orthogonal(next.width, pos1_pre, c1.target_idx))
				and int(p1_per_tile.get(c1.target_idx, 0)) < balance.max_actions_per_tile
			)
			if ok1:
				p1_acts += 1
				p1_per_tile[c1.target_idx] = int(p1_per_tile.get(c1.target_idx, 0)) + 1
				var d1: int = c1.action_delta()
				act_deltas[c1.target_idx] = int(act_deltas.get(c1.target_idx, 0)) + d1
				act_p1[c1.target_idx] = d1
			elif record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.ACTION_BLOCKED,
					phase_step,
					pos1_pre,
					c1.target_idx,
					c1.action_delta(),
					SimTypes.PlayerId.P1,
					int(next.tile_height[c1.target_idx]) if (c1.target_idx >= 0 and c1.target_idx < n) else 0,
					int(next.tile_height[c1.target_idx]) if (c1.target_idx >= 0 and c1.target_idx < n) else 0
				))
				tick_emitted = true

		if c2 != null and c2.is_action():
			var ok2: bool = (
				p2_acts < max_actions
				and pos2_pre >= 0 and pos2_pre < n
				and c2.target_idx >= 0 and c2.target_idx < n
				and is_legal_soil_target(next, c2.target_idx)
				and (not balance.require_adjacency_for_actions or Pathfinder.are_orthogonal(next.width, pos2_pre, c2.target_idx))
				and int(p2_per_tile.get(c2.target_idx, 0)) < balance.max_actions_per_tile
			)
			if ok2:
				p2_acts += 1
				p2_per_tile[c2.target_idx] = int(p2_per_tile.get(c2.target_idx, 0)) + 1
				var d2: int = c2.action_delta()
				act_deltas[c2.target_idx] = int(act_deltas.get(c2.target_idx, 0)) + d2
				act_p2[c2.target_idx] = d2
			elif record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.ACTION_BLOCKED,
					phase_step,
					pos2_pre,
					c2.target_idx,
					c2.action_delta(),
					SimTypes.PlayerId.P2,
					int(next.tile_height[c2.target_idx]) if (c2.target_idx >= 0 and c2.target_idx < n) else 0,
					int(next.tile_height[c2.target_idx]) if (c2.target_idx >= 0 and c2.target_idx < n) else 0
				))
				tick_emitted = true

		for tile_k: Variant in act_deltas.keys():
			var idx: int = int(tile_k)
			var net: int = int(act_deltas[idx])
			var before_h: int = int(next.tile_height[idx])
			if net == 0:
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.ACTION_CANCEL,
						phase_step,
						idx,
						idx,
						0,
						SimTypes.PlayerId.NONE,
						before_h,
						before_h
					))
					tick_emitted = true
			else:
				var after_h: int = clampi(before_h + net, balance.min_height, balance.max_height)
				next.tile_height[idx] = after_h
				if record_events:
					var ev_kind: int = SimTypes.EventKind.ACTION_RAISE if net > 0 else SimTypes.EventKind.ACTION_DIG
					var actor: int = SimTypes.PlayerId.NONE
					var has1: bool = act_p1.has(idx)
					var has2: bool = act_p2.has(idx)
					if has1 and not has2:
						actor = SimTypes.PlayerId.P1
					elif has2 and not has1:
						actor = SimTypes.PlayerId.P2
					events.append(SimEvent.new(
						ev_kind,
						phase_step,
						idx,
						idx,
						net,
						actor,
						before_h,
						after_h
					))
					tick_emitted = true

		# Phase B: Simultaneous moves validated against POST-action heights.
		if c1 != null and c1.kind == TurnCommand.Kind.MOVE:
			if p1_steps < max_steps and Pathfinder.is_step_passable(next, pos1_pre, c1.target_idx, balance):
				p1_steps += 1
				var from_h: int = int(next.tile_height[pos1_pre])
				var to_h: int = int(next.tile_height[c1.target_idx])
				next.set_farmer_pos(SimTypes.PlayerId.P1, c1.target_idx)
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.FARMER_MOVE,
						phase_step,
						pos1_pre,
						c1.target_idx,
						1,
						SimTypes.PlayerId.P1,
						from_h,
						to_h
					))
					tick_emitted = true
			elif record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.FARMER_BLOCKED,
					phase_step,
					pos1_pre,
					c1.target_idx,
					0,
					SimTypes.PlayerId.P1,
					int(next.tile_height[pos1_pre]) if (pos1_pre >= 0 and pos1_pre < n) else 0,
					int(next.tile_height[c1.target_idx]) if (c1.target_idx >= 0 and c1.target_idx < n) else 0
				))
				tick_emitted = true

		if c2 != null and c2.kind == TurnCommand.Kind.MOVE:
			if p2_steps < max_steps and Pathfinder.is_step_passable(next, pos2_pre, c2.target_idx, balance):
				p2_steps += 1
				var from_h2: int = int(next.tile_height[pos2_pre])
				var to_h2: int = int(next.tile_height[c2.target_idx])
				next.set_farmer_pos(SimTypes.PlayerId.P2, c2.target_idx)
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.FARMER_MOVE,
						phase_step,
						pos2_pre,
						c2.target_idx,
						1,
						SimTypes.PlayerId.P2,
						from_h2,
						to_h2
					))
					tick_emitted = true
			elif record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.FARMER_BLOCKED,
					phase_step,
					pos2_pre,
					c2.target_idx,
					0,
					SimTypes.PlayerId.P2,
					int(next.tile_height[pos2_pre]) if (pos2_pre >= 0 and pos2_pre < n) else 0,
					int(next.tile_height[c2.target_idx]) if (c2.target_idx >= 0 and c2.target_idx < n) else 0
				))
				tick_emitted = true

		if tick_emitted and record_events:
			phase_step += 1

	return _resolve_after_actions(next, result, events, phase_step, balance, record_events, fixed_parity)


## Resolves one full simultaneous round on a CLONE of `state` and returns RoundResult.
## Legacy flat-action API retained for hydrology unit tests and backwards compatibility.
static func resolve_round(
	state: GameState,
	p1_actions: Array,
	p2_actions: Array,
	balance: BalanceConfig,
	record_events: bool = true,
	fixed_parity: int = -1
) -> RoundResult:
	var next: GameState = state.clone()
	var result := RoundResult.new()
	result.state = next
	var events: Array[SimEvent] = []
	result.events = events

	if next.finished:
		result.finished = true
		result.winner = next.winner
		result.reason = next.win_reason
		result.tie_break = next.win_tie_break
		var empty_oc := PackedByteArray()
		empty_oc.resize(next.get_size())
		empty_oc.fill(0)
		result.outflow_counts = empty_oc
		return result

	var n: int = next.get_size()
	var phase_step: int = 0

	# --- 1. Reveal & apply simultaneous terraforming actions ---
	var p1_delta := PackedInt32Array()
	var p2_delta := PackedInt32Array()
	var touched := PackedByteArray()
	p1_delta.resize(n)
	p2_delta.resize(n)
	touched.resize(n)
	p1_delta.fill(0)
	p2_delta.fill(0)
	touched.fill(0)

	for act_v: Variant in p1_actions:
		if act_v is PlayerAction:
			var a1: PlayerAction = act_v
			if a1.tile_idx >= 0 and a1.tile_idx < n and next.tile_type[a1.tile_idx] == SimTypes.TileType.SOIL:
				if a1.kind == SimTypes.ActionKind.DIG or a1.kind == SimTypes.ActionKind.RAISE:
					p1_delta[a1.tile_idx] += a1.kind
					touched[a1.tile_idx] = 1

	for act_v: Variant in p2_actions:
		if act_v is PlayerAction:
			var a2: PlayerAction = act_v
			if a2.tile_idx >= 0 and a2.tile_idx < n and next.tile_type[a2.tile_idx] == SimTypes.TileType.SOIL:
				if a2.kind == SimTypes.ActionKind.DIG or a2.kind == SimTypes.ActionKind.RAISE:
					p2_delta[a2.tile_idx] += a2.kind
					touched[a2.tile_idx] = 1

	for i: int in range(n):
		if touched[i] == 0:
			continue
		var d1: int = p1_delta[i]
		var d2: int = p2_delta[i]
		var net: int = d1 + d2
		var before_h: int = int(next.tile_height[i])
		if net == 0:
			# Opposing DIG + RAISE cancels completely without touching bund pressure.
			if record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.ACTION_CANCEL,
					phase_step,
					i,
					i,
					0,
					SimTypes.PlayerId.NONE,
					before_h,
					before_h
				))
				phase_step += 1
		else:
			var after_h: int = clampi(before_h + net, balance.min_height, balance.max_height)
			next.tile_height[i] = after_h
			if record_events:
				var ev_kind: int = SimTypes.EventKind.ACTION_RAISE if net > 0 else SimTypes.EventKind.ACTION_DIG
				var actor: int = SimTypes.PlayerId.NONE
				if d1 != 0 and d2 == 0:
					actor = SimTypes.PlayerId.P1
				elif d2 != 0 and d1 == 0:
					actor = SimTypes.PlayerId.P2
				events.append(SimEvent.new(
					ev_kind,
					phase_step,
					i,
					i,
					net,
					actor,
					before_h,
					after_h
				))
				phase_step += 1

	return _resolve_after_actions(next, result, events, phase_step, balance, record_events, fixed_parity)


static func _resolve_after_actions(
	next: GameState,
	result: RoundResult,
	events: Array[SimEvent],
	phase_step: int,
	balance: BalanceConfig,
	record_events: bool,
	fixed_parity: int
) -> RoundResult:
	var n: int = next.get_size()
	# --- 2. Rain falls & queue shifts/replenishes ---
	var rain_added: int = 0
	if next.rain_queue.size() > 0:
		var current_rain: RainRound = next.rain_queue.pop_front()
		for entry: Dictionary in current_rain.drops:
			var t_idx: int = int(entry["tile_idx"])
			var amt: int = int(entry["amount"])
			if amt <= 0 or t_idx < 0 or t_idx >= n:
				continue
			if next.tile_type[t_idx] == SimTypes.TileType.ROCK:
				continue
			var before_w: int = next.water[t_idx]
			var after_w: int = before_w + amt
			next.water[t_idx] = after_w
			rain_added += amt
			next.rain_total += amt
			if record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.RAIN_DROP,
					phase_step,
					-1,
					t_idx,
					amt,
					SimTypes.PlayerId.NONE,
					before_w,
					after_w
				))
		if current_rain.drops.size() > 0:
			phase_step += 1

	while next.rain_queue.size() < balance.rain_queue_visible:
		if next.rain_mode == "authored" and next.next_rain_round > next.authored_rain.size():
			break
		var upcoming: RainRound = RainGenerator.next_round_for_state(next)
		next.rain_queue.append(upcoming)
		next.next_rain_round += 1

	result.rain_added = rain_added

	# --- 3. Discrete water flow ---
	var parity: int = FlowSolver.get_parity_for_round(next.round_index, balance, fixed_parity)
	var flow_out: Dictionary = FlowSolver.solve_internal(
		next,
		balance,
		parity,
		events,
		record_events,
		phase_step
	)
	var outflow_counts: PackedByteArray = flow_out["outflow_counts"]
	result.outflow_counts = outflow_counts
	result.flow_steps = int(flow_out["steps"])
	result.drained_this_round = int(flow_out["drained"])
	phase_step = int(flow_out["next_phase_step"])

	# --- 4. Erosion (soil only; fields & rocks never erode) ---
	var erosion_thresh: int = balance.erosion_outflow_threshold
	var erosion_dmg: int = balance.erosion_damage
	var min_h: int = balance.min_height
	var eroded_any: bool = false
	for i: int in range(n):
		if next.tile_type[i] == SimTypes.TileType.SOIL and int(outflow_counts[i]) >= erosion_thresh:
			var before_h: int = int(next.tile_height[i])
			var after_h: int = maxi(min_h, before_h - erosion_dmg)
			if after_h < before_h:
				next.tile_height[i] = after_h
				eroded_any = true
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.EROSION,
						phase_step,
						i,
						i,
						after_h - before_h,
						SimTypes.PlayerId.NONE,
						before_h,
						after_h
					))
	if eroded_any and record_events:
		phase_step += 1

	# --- 5. Bund stress & break (post-flow, post-erosion, pre-crop-consumption) ---
	var w_dim: int = next.width
	var h_dim: int = next.grid_height
	var bund_water_thresh: int = balance.bund_pressure_water_threshold
	var bund_collapse_p: int = balance.bund_pressure_collapse
	var bund_collapse_dmg: int = balance.bund_collapse_damage
	var use_sum_mode: bool = (balance.bund_neighbor_mode == "sum")
	var bund_event_any: bool = false

	for i: int in range(n):
		if next.tile_type[i] != SimTypes.TileType.SOIL or next.tile_height[i] <= next.base_height[i]:
			next.bund_pressure[i] = 0
			continue

		var r: int = i / w_dim
		var c: int = i % w_dim
		var stressed: bool = false
		if use_sum_mode:
			var adj_sum: int = 0
			if r > 0:
				adj_sum += next.water[i - w_dim]
			if r < h_dim - 1:
				adj_sum += next.water[i + w_dim]
			if c > 0:
				adj_sum += next.water[i - 1]
			if c < w_dim - 1:
				adj_sum += next.water[i + 1]
			stressed = adj_sum >= bund_water_thresh
		else:
			if r > 0 and next.water[i - w_dim] >= bund_water_thresh:
				stressed = true
			elif r < h_dim - 1 and next.water[i + w_dim] >= bund_water_thresh:
				stressed = true
			elif c > 0 and next.water[i - 1] >= bund_water_thresh:
				stressed = true
			elif c < w_dim - 1 and next.water[i + 1] >= bund_water_thresh:
				stressed = true

		if stressed:
			var before_p: int = int(next.bund_pressure[i])
			var after_p: int = before_p + 1
			if after_p >= bund_collapse_p:
				var before_h: int = int(next.tile_height[i])
				var after_h: int = maxi(min_h, before_h - bund_collapse_dmg)
				next.tile_height[i] = after_h
				next.bund_pressure[i] = 0
				bund_event_any = true
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.BUND_BREAK,
						phase_step,
						i,
						i,
						after_h - before_h,
						SimTypes.PlayerId.NONE,
						before_h,
						after_h
					))
			else:
				next.bund_pressure[i] = after_p
				bund_event_any = true
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.BUND_STRESS,
						phase_step,
						i,
						i,
						1,
						SimTypes.PlayerId.NONE,
						before_p,
						after_p
					))
		else:
			next.bund_pressure[i] = 0

	if bund_event_any and record_events:
		phase_step += 1

	# --- 6. Field resolution + optional non-field evaporation ---
	var f_min: int = balance.field_water_min
	var f_max: int = balance.field_water_max
	var f_flood: int = balance.field_flood_threshold
	var harvest_stages: int = balance.stages_per_harvest
	var crops_consumed: int = 0
	var field_event_any: bool = false

	for i: int in range(n):
		if next.tile_type[i] != SimTypes.TileType.FIELD:
			continue
		var w_val: int = next.water[i]
		var owner: int = int(next.tile_owner[i])
		var before_s: int = int(next.crop_stage[i])
		if w_val == 0:
			var after_s: int = maxi(0, before_s - 1)
			next.crop_stage[i] = after_s
			if after_s < before_s:
				field_event_any = true
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.FIELD_DRY,
						phase_step,
						i,
						i,
						after_s - before_s,
						owner,
						before_s,
						after_s
					))
		elif w_val >= f_min and w_val <= f_max:
			next.water[i] = w_val - 1
			crops_consumed += 1
			next.crops_consumed_total += 1
			var after_s: int = before_s + 1
			field_event_any = true
			if after_s >= harvest_stages:
				if owner == SimTypes.PlayerId.P1 or owner == SimTypes.PlayerId.P2:
					next.harvests[owner - 1] += 1
				next.crop_stage[i] = 0
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.FIELD_HARVEST,
						phase_step,
						i,
						i,
						1,
						owner,
						before_s,
						0
					))
			else:
				next.crop_stage[i] = after_s
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.FIELD_GROW,
						phase_step,
						i,
						i,
						1,
						owner,
						before_s,
						after_s
					))
		elif w_val >= f_flood:
			# Flood destroys crop progress without consuming standing water.
			next.crop_stage[i] = 0
			field_event_any = true
			if record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.FIELD_FLOOD,
					phase_step,
					i,
					i,
					0,
					owner,
					before_s,
					0
				))

	result.crops_consumed_this_round = crops_consumed
	if field_event_any and record_events:
		phase_step += 1

	var evap_amt: int = balance.evaporation_per_round
	var evap_total: int = 0
	if evap_amt > 0:
		for i: int in range(n):
			if next.tile_type[i] == SimTypes.TileType.SOIL and next.water[i] > 0:
				var before_w: int = next.water[i]
				var drop: int = mini(before_w, evap_amt)
				next.water[i] = before_w - drop
				evap_total += drop
				next.evaporated_water_total += drop
				if record_events:
					events.append(SimEvent.new(
						SimTypes.EventKind.WATER_EVAP,
						phase_step,
						i,
						i,
						-drop,
						SimTypes.PlayerId.NONE,
						before_w,
						before_w - drop
					))
		if evap_total > 0 and record_events:
			phase_step += 1
	result.evaporated_this_round = evap_total

	# --- 7. Advance round_index & check win condition (end-of-round only) ---
	next.round_index += 1
	var win_info: Dictionary = check_winner(next, balance)
	if bool(win_info["finished"]):
		next.finished = true
		next.winner = int(win_info["winner"])
		next.win_reason = str(win_info["reason"])
		next.win_tie_break = str(win_info["tie_break"])
		result.finished = true
		result.winner = next.winner
		result.reason = next.win_reason
		result.tie_break = next.win_tie_break
		if record_events:
			events.append(SimEvent.new(
				SimTypes.EventKind.GAME_OVER,
				phase_step,
				-1,
				-1,
				0,
				next.winner,
				next.harvests[0],
				next.harvests[1]
			))

	return result


static func check_winner(state: GameState, balance: BalanceConfig) -> Dictionary:
	var p1_h: int = state.harvests[0]
	var p2_h: int = state.harvests[1]
	var target_reached: bool = (p1_h >= balance.harvests_to_win or p2_h >= balance.harvests_to_win)
	var rounds_done: bool = (state.round_index > balance.max_rounds)

	if not target_reached and not rounds_done:
		return {
			"finished": false,
			"winner": SimTypes.PlayerId.NONE,
			"reason": "",
			"tie_break": "",
		}

	var reason: String = "harvest_target" if target_reached else "max_rounds"

	# 1. Highest exact harvests (e.g., 9 beats 8)
	if p1_h != p2_h:
		return {
			"finished": true,
			"winner": SimTypes.PlayerId.P1 if p1_h > p2_h else SimTypes.PlayerId.P2,
			"reason": reason,
			"tie_break": "harvests",
		}

	# 2. Highest sum of active crop stages across own fields
	var p1_crops: int = state.get_crop_stage_sum(SimTypes.PlayerId.P1)
	var p2_crops: int = state.get_crop_stage_sum(SimTypes.PlayerId.P2)
	if p1_crops != p2_crops:
		return {
			"finished": true,
			"winner": SimTypes.PlayerId.P1 if p1_crops > p2_crops else SimTypes.PlayerId.P2,
			"reason": reason,
			"tie_break": "crop_stage",
		}

	# 3. Most own fields with ideal water (1..2)
	var p1_wf: int = state.get_watered_field_count(SimTypes.PlayerId.P1, balance)
	var p2_wf: int = state.get_watered_field_count(SimTypes.PlayerId.P2, balance)
	if p1_wf != p2_wf:
		return {
			"finished": true,
			"winner": SimTypes.PlayerId.P1 if p1_wf > p2_wf else SimTypes.PlayerId.P2,
			"reason": reason,
			"tie_break": "watered_fields",
		}

	# 4. Draw
	return {
		"finished": true,
		"winner": SimTypes.PlayerId.NONE,
		"reason": reason,
		"tie_break": "draw",
	}
