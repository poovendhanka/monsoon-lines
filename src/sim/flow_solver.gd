class_name FlowSolver
extends RefCounted
## Discrete pressure-driven water flow solver with exact 180-degree mirror parity.
##
## Outflow semantics:
##   A tile with is_outflow == 1 is a normal grid tile (typically height 0) that also
##   exposes a virtual sea neighbor fixed at `balance.outflow_virtual_surface` (0).
##   Water flows onto outflow tiles normally when S[n] - S[outflow] >= threshold.
##   When water sits on an outflow tile with S[outflow] - virtual_surface >= threshold,
##   it drains out of the map (water -= 1, drained_water_total += 1, outflow_count += 1).
##   If balance.outflow_tie_prefer_drain is true, the virtual sea wins ties against
##   real orthogonal neighbors sharing surface 0.

const VIRTUAL_SEA: int = -2

# Static neighbor lookup cache keyed by (width * 1024 + grid_height).
# Odd parity neighbor order:  [N, E, S, W]
# Even parity neighbor order: [S, W, N, E] (exact 180-degree mirror of odd order)
static var _cache_odd: Dictionary = {}
static var _cache_even: Dictionary = {}


static func get_parity_for_round(round_index: int, balance: BalanceConfig, fixed_parity: int = -1) -> int:
	if fixed_parity >= 0:
		return fixed_parity
	match balance.parity_mode:
		"odd", "asc", "fixed_odd":
			return SimTypes.ParityMode.ODD_ASC_NESW
		"even", "desc", "fixed_even":
			return SimTypes.ParityMode.EVEN_DESC_SWNE
		_:
			if round_index % 2 == 1:
				return SimTypes.ParityMode.ODD_ASC_NESW
			return SimTypes.ParityMode.EVEN_DESC_SWNE


static func _ensure_neighbors(w: int, h: int) -> void:
	var key: int = w * 1024 + h
	if _cache_odd.has(key):
		return
	var n: int = w * h
	var odd := PackedInt32Array()
	var even := PackedInt32Array()
	odd.resize(n * 4)
	even.resize(n * 4)
	for r: int in range(h):
		for c: int in range(w):
			var idx: int = r * w + c
			var base: int = idx * 4
			var north: int = (r - 1) * w + c if r > 0 else -1
			var east: int = r * w + (c + 1) if c < w - 1 else -1
			var south: int = (r + 1) * w + c if r < h - 1 else -1
			var west: int = r * w + (c - 1) if c > 0 else -1
			odd[base] = north
			odd[base + 1] = east
			odd[base + 2] = south
			odd[base + 3] = west
			even[base] = south
			even[base + 1] = west
			even[base + 2] = north
			even[base + 3] = east
	_cache_odd[key] = odd
	_cache_even[key] = even


static func solve(
	state: GameState,
	balance: BalanceConfig,
	parity: int,
	events: Array[SimEvent],
	phase_step_start: int = 0
) -> PackedByteArray:
	return solve_internal(state, balance, parity, events, true, phase_step_start)["outflow_counts"]


## Fast internal entry point allowing Allocation-Free execution when record_events == false.
static func solve_internal(
	state: GameState,
	balance: BalanceConfig,
	parity: int,
	events: Array[SimEvent],
	record_events: bool,
	phase_step_start: int = 0
) -> Dictionary:
	var w: int = state.width
	var h: int = state.grid_height
	var n: int = w * h
	_ensure_neighbors(w, h)
	var key: int = w * 1024 + h
	var is_odd: bool = (parity == SimTypes.ParityMode.ODD_ASC_NESW)
	var neighbors: PackedInt32Array = _cache_odd[key] if is_odd else _cache_even[key]

	var t_height: PackedByteArray = state.tile_height
	var t_water: PackedInt32Array = state.water
	var t_type: PackedByteArray = state.tile_type
	var t_outflow: PackedByteArray = state.is_outflow

	var outflow_counts := PackedByteArray()
	outflow_counts.resize(n)
	outflow_counts.fill(0)

	var threshold: int = balance.flow_diff_threshold
	var max_steps: int = balance.max_flow_steps
	var sea_surface: int = balance.outflow_virtual_surface
	var prefer_drain: bool = balance.outflow_tie_prefer_drain

	var start_idx: int = 0 if is_odd else n - 1
	var end_idx: int = n if is_odd else -1
	var step_dir: int = 1 if is_odd else -1

	var steps: int = 0
	var drained: int = 0
	var phase_step: int = phase_step_start

	while steps < max_steps:
		var best_src: int = -1
		var best_src_s: int = -1
		var best_dst: int = -1

		var i: int = start_idx
		while i != end_idx:
			var wi: int = t_water[i]
			if wi > 0 and t_type[i] != SimTypes.TileType.ROCK:
				var si: int = int(t_height[i]) + wi
				if si > best_src_s:
					var base: int = i * 4
					var min_n_s: int = 2147483647
					var min_n_dst: int = -1

					var nb0: int = neighbors[base]
					if nb0 >= 0 and t_type[nb0] != SimTypes.TileType.ROCK:
						var s0: int = int(t_height[nb0]) + t_water[nb0]
						if s0 < min_n_s:
							min_n_s = s0
							min_n_dst = nb0

					var nb1: int = neighbors[base + 1]
					if nb1 >= 0 and t_type[nb1] != SimTypes.TileType.ROCK:
						var s1: int = int(t_height[nb1]) + t_water[nb1]
						if s1 < min_n_s:
							min_n_s = s1
							min_n_dst = nb1

					var nb2: int = neighbors[base + 2]
					if nb2 >= 0 and t_type[nb2] != SimTypes.TileType.ROCK:
						var s2: int = int(t_height[nb2]) + t_water[nb2]
						if s2 < min_n_s:
							min_n_s = s2
							min_n_dst = nb2

					var nb3: int = neighbors[base + 3]
					if nb3 >= 0 and t_type[nb3] != SimTypes.TileType.ROCK:
						var s3: int = int(t_height[nb3]) + t_water[nb3]
						if s3 < min_n_s:
							min_n_s = s3
							min_n_dst = nb3

					if t_outflow[i] == 1:
						if prefer_drain:
							if sea_surface <= min_n_s:
								min_n_s = sea_surface
								min_n_dst = VIRTUAL_SEA
						else:
							if sea_surface < min_n_s:
								min_n_s = sea_surface
								min_n_dst = VIRTUAL_SEA

					if min_n_dst != -1 and (si - min_n_s) >= threshold:
						best_src = i
						best_src_s = si
						best_dst = min_n_dst
			i += step_dir

		if best_src == -1:
			break

		var src_w_before: int = t_water[best_src]
		t_water[best_src] = src_w_before - 1
		var oc: int = int(outflow_counts[best_src])
		if oc < 255:
			outflow_counts[best_src] = oc + 1

		if best_dst == VIRTUAL_SEA:
			drained += 1
			state.drained_water_total += 1
			if record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.WATER_DRAIN,
					phase_step,
					best_src,
					-1,
					1,
					SimTypes.PlayerId.NONE,
					src_w_before,
					src_w_before - 1
				))
		else:
			var dst_w_before: int = t_water[best_dst]
			t_water[best_dst] = dst_w_before + 1
			if record_events:
				events.append(SimEvent.new(
					SimTypes.EventKind.WATER_MOVE,
					phase_step,
					best_src,
					best_dst,
					1,
					SimTypes.PlayerId.NONE,
					src_w_before,
					dst_w_before + 1
				))

		steps += 1
		phase_step += 1

	return {
		"outflow_counts": outflow_counts,
		"steps": steps,
		"drained": drained,
		"next_phase_step": phase_step,
	}


static func get_orthogonal_neighbors(w: int, h: int, idx: int) -> PackedInt32Array:
	_ensure_neighbors(w, h)
	var arr: PackedInt32Array = _cache_odd[w * 1024 + h]
	var base: int = idx * 4
	var out := PackedInt32Array()
	for k: int in range(4):
		var nb: int = arr[base + k]
		if nb >= 0:
			out.append(nb)
	return out
