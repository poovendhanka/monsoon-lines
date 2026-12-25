class_name Pathfinder
extends RefCounted
## Pure, deterministic BFS reachability and shortest-path solver for farmers.
##
## Rules:
## - Orthogonal steps only (Manhattan distance == 1).
## - Climb/descend at most `balance.max_climb_diff` (default 1).
## - Destination tile cannot be ROCK and cannot hold `water >= balance.impassable_water_depth` (default 2).
## - Traversability checks the DESTINATION tile only, so a farmer stranded by rising water
##   can always step back out onto any dry/shallow neighbor on the next round.
## - Farmers do not block each other and may share a tile.


static func are_orthogonal(width: int, idx_a: int, idx_b: int) -> bool:
	if idx_a < 0 or idx_b < 0 or width <= 0:
		return false
	var ra: int = idx_a / width
	var ca: int = idx_a % width
	var rb: int = idx_b / width
	var cb: int = idx_b % width
	return (absi(ra - rb) + absi(ca - cb)) == 1


static func is_step_passable(
	state: GameState,
	from_idx: int,
	to_idx: int,
	balance: BalanceConfig,
	height_override: PackedByteArray = PackedByteArray()
) -> bool:
	if state == null:
		return false
	var n: int = state.get_size()
	if from_idx < 0 or from_idx >= n or to_idx < 0 or to_idx >= n:
		return false
	if not are_orthogonal(state.width, from_idx, to_idx):
		return false
	if state.tile_type[to_idx] == SimTypes.TileType.ROCK:
		return false
	if state.water[to_idx] >= balance.impassable_water_depth:
		return false
	var heights: PackedByteArray = height_override if height_override.size() == n else state.tile_height
	var dh: int = absi(int(heights[to_idx]) - int(heights[from_idx]))
	return dh <= balance.max_climb_diff


## Returns an icon-friendly reason key explaining why a direct step or target tile is blocked:
## "", "out_of_bounds", "rock", "deep_water", "too_steep", or "not_adjacent".
static func get_step_block_reason(
	state: GameState,
	from_idx: int,
	to_idx: int,
	balance: BalanceConfig,
	height_override: PackedByteArray = PackedByteArray()
) -> String:
	if state == null:
		return "out_of_bounds"
	var n: int = state.get_size()
	if from_idx < 0 or from_idx >= n or to_idx < 0 or to_idx >= n:
		return "out_of_bounds"
	if state.tile_type[to_idx] == SimTypes.TileType.ROCK:
		return "rock"
	if state.water[to_idx] >= balance.impassable_water_depth:
		return "deep_water"
	if not are_orthogonal(state.width, from_idx, to_idx):
		return "not_adjacent"
	var heights: PackedByteArray = height_override if height_override.size() == n else state.tile_height
	var dh: int = absi(int(heights[to_idx]) - int(heights[from_idx]))
	if dh > balance.max_climb_diff:
		return "too_steep"
	return ""


## Explains why a tapped destination cannot be reached within `max_steps` from `start_idx`.
static func get_target_block_reason(
	state: GameState,
	start_idx: int,
	goal_idx: int,
	max_steps: int,
	balance: BalanceConfig,
	height_override: PackedByteArray = PackedByteArray()
) -> String:
	if state == null:
		return "out_of_bounds"
	var n: int = state.get_size()
	if start_idx < 0 or start_idx >= n or goal_idx < 0 or goal_idx >= n:
		return "out_of_bounds"
	if goal_idx == start_idx:
		return ""
	if state.tile_type[goal_idx] == SimTypes.TileType.ROCK:
		return "rock"
	if state.water[goal_idx] >= balance.impassable_water_depth:
		return "deep_water"
	var bfs: Dictionary = compute_reachable(state, start_idx, max_steps, balance, height_override)
	var dist: PackedInt32Array = bfs["dist"]
	if dist[goal_idx] >= 0:
		return ""
	# Check if reachable without step cap (distinguishes out_of_steps vs cliff-blocked).
	var full_bfs: Dictionary = compute_reachable(state, start_idx, n, balance, height_override)
	var full_dist: PackedInt32Array = full_bfs["dist"]
	if full_dist[goal_idx] >= 0:
		return "out_of_steps"
	# If orthogonally adjacent to start, report too_steep explicitly.
	if are_orthogonal(state.width, start_idx, goal_idx):
		return "too_steep"
	return "too_steep"


## Runs BFS from `start_idx` up to `max_steps` orthogonal steps.
## Returns {"dist": PackedInt32Array, "parent": PackedInt32Array, "reachable": PackedInt32Array}.
## `dist[i] == -1` means unreachable; `reachable` includes `start_idx` (at dist 0).
static func compute_reachable(
	state: GameState,
	start_idx: int,
	max_steps: int,
	balance: BalanceConfig,
	height_override: PackedByteArray = PackedByteArray()
) -> Dictionary:
	var n: int = state.get_size() if state != null else 0
	var dist := PackedInt32Array()
	var parent := PackedInt32Array()
	var reachable := PackedInt32Array()
	dist.resize(n)
	dist.fill(-1)
	parent.resize(n)
	parent.fill(-1)
	if state == null or start_idx < 0 or start_idx >= n or max_steps < 0:
		return {"dist": dist, "parent": parent, "reachable": reachable}

	var w: int = state.width
	var h: int = state.grid_height
	var heights: PackedByteArray = height_override if height_override.size() == n else state.tile_height
	var t_type: PackedByteArray = state.tile_type
	var t_water: PackedInt32Array = state.water
	var max_climb: int = balance.max_climb_diff
	var imp_water: int = balance.impassable_water_depth

	var queue := PackedInt32Array()
	queue.resize(n)
	var q_head: int = 0
	var q_tail: int = 0
	queue[q_tail] = start_idx
	q_tail += 1
	dist[start_idx] = 0
	reachable.append(start_idx)

	while q_head < q_tail:
		var cur: int = queue[q_head]
		q_head += 1
		var cur_d: int = dist[cur]
		if cur_d >= max_steps:
			continue
		var r: int = cur / w
		var c: int = cur % w
		var cur_h: int = int(heights[cur])

		# Fixed deterministic orthogonal order: N, E, S, W.
		for dir_i: int in range(4):
			var nb: int = -1
			if dir_i == 0 and r > 0:
				nb = cur - w
			elif dir_i == 1 and c < w - 1:
				nb = cur + 1
			elif dir_i == 2 and r < h - 1:
				nb = cur + w
			elif dir_i == 3 and c > 0:
				nb = cur - 1
			if nb < 0 or dist[nb] != -1:
				continue
			if t_type[nb] == SimTypes.TileType.ROCK:
				continue
			if t_water[nb] >= imp_water:
				continue
			if absi(int(heights[nb]) - cur_h) > max_climb:
				continue
			dist[nb] = cur_d + 1
			parent[nb] = cur
			queue[q_tail] = nb
			q_tail += 1
			reachable.append(nb)

	return {"dist": dist, "parent": parent, "reachable": reachable}


## Reconstructs shortest path `[step1, step2, ..., goal_idx]` from precomputed BFS result.
static func reconstruct_path(bfs: Dictionary, start_idx: int, goal_idx: int) -> PackedInt32Array:
	var dist: PackedInt32Array = bfs["dist"]
	var parent: PackedInt32Array = bfs["parent"]
	var empty := PackedInt32Array()
	if goal_idx < 0 or goal_idx >= dist.size():
		return empty
	if goal_idx == start_idx or dist[goal_idx] < 0:
		return empty
	var rev := PackedInt32Array()
	var cur: int = goal_idx
	var guard: int = dist.size() + 1
	while cur != start_idx and cur >= 0 and guard > 0:
		rev.append(cur)
		cur = parent[cur]
		guard -= 1
	if cur != start_idx:
		return empty
	var path := PackedInt32Array()
	path.resize(rev.size())
	var k: int = rev.size()
	for i: int in range(k):
		path[i] = rev[k - 1 - i]
	return path


## Computes shortest path `[step1, ..., goal_idx]` within `max_steps`. Empty if unreachable.
static func find_path(
	state: GameState,
	start_idx: int,
	goal_idx: int,
	max_steps: int,
	balance: BalanceConfig,
	height_override: PackedByteArray = PackedByteArray()
) -> PackedInt32Array:
	if state == null or goal_idx == start_idx:
		return PackedInt32Array()
	var bfs: Dictionary = compute_reachable(state, start_idx, max_steps, balance, height_override)
	return reconstruct_path(bfs, start_idx, goal_idx)


## Returns all orthogonally adjacent SOIL tiles (strictly Manhattan distance == 1).
static func get_adjacent_soil_targets(state: GameState, farmer_idx: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if state == null or farmer_idx < 0 or farmer_idx >= state.get_size():
		return out
	var w: int = state.width
	var h: int = state.grid_height
	var r: int = farmer_idx / w
	var c: int = farmer_idx % w
	if r > 0 and state.tile_type[farmer_idx - w] == SimTypes.TileType.SOIL:
		out.append(farmer_idx - w)
	if c < w - 1 and state.tile_type[farmer_idx + 1] == SimTypes.TileType.SOIL:
		out.append(farmer_idx + 1)
	if r < h - 1 and state.tile_type[farmer_idx + w] == SimTypes.TileType.SOIL:
		out.append(farmer_idx + w)
	if c > 0 and state.tile_type[farmer_idx - 1] == SimTypes.TileType.SOIL:
		out.append(farmer_idx - 1)
	return out
