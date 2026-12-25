class_name MapValidator
extends RefCounted
## Validates map dimensions, 180-degree rotational symmetry, fields, outflows, and rain legality.


static func validate_map(map_def: MapDefinition, balance: BalanceConfig, require_symmetry: bool = true) -> Dictionary:
	var errors: Array[String] = []
	if map_def == null:
		errors.append("map_def is null")
		return {"ok": false, "errors": errors}

	if map_def.width != balance.grid_width or map_def.grid_height != balance.grid_height:
		errors.append("expected grid %dx%d, got %dx%d" % [
			balance.grid_width,
			balance.grid_height,
			map_def.width,
			map_def.grid_height,
		])

	var n: int = map_def.width * map_def.grid_height
	if map_def.base_height.size() != n or map_def.tile_type.size() != n:
		errors.append("array size mismatch for map %s" % map_def.map_id)
		return {"ok": false, "errors": errors}

	var p1_fields: int = 0
	var p2_fields: int = 0
	var outflow_count: int = 0
	var outflow_indices: PackedInt32Array = PackedInt32Array()

	for i: int in range(n):
		var h: int = int(map_def.base_height[i])
		if h < balance.min_height or h > balance.max_height:
			errors.append("height %d out of [%d..%d] at idx %d" % [h, balance.min_height, balance.max_height, i])

		var t: int = int(map_def.tile_type[i])
		var o: int = int(map_def.tile_owner[i])
		if t == SimTypes.TileType.FIELD:
			if o == SimTypes.PlayerId.P1:
				p1_fields += 1
			elif o == SimTypes.PlayerId.P2:
				p2_fields += 1
			else:
				errors.append("field at idx %d has invalid owner %d" % [i, o])

		if map_def.is_outflow[i] == 1:
			outflow_count += 1
			outflow_indices.append(i)
			if t != SimTypes.TileType.SOIL:
				errors.append("outflow at idx %d must be SOIL" % i)

	if p1_fields != 4 or p2_fields != 4:
		errors.append("expected 4 fields per player, got P1=%d P2=%d" % [p1_fields, p2_fields])

	if outflow_count < 2 or (require_symmetry and outflow_count % 2 != 0):
		errors.append("expected at least 2 mirrored outflows, got %d" % outflow_count)

	# Reachability check: every outflow must have at least one non-rock orthogonal neighbor.
	for o_idx: int in outflow_indices:
		var nbs: PackedInt32Array = FlowSolver.get_orthogonal_neighbors(map_def.width, map_def.grid_height, o_idx)
		var reachable: bool = false
		for nb: int in nbs:
			if map_def.tile_type[nb] != SimTypes.TileType.ROCK:
				reachable = true
				break
		if not reachable:
			errors.append("outflow at idx %d is completely enclosed by rock" % o_idx)

	# 180-degree rotational symmetry check.
	if require_symmetry:
		for i: int in range(n / 2 + (n % 2)):
			var m_idx: int = (n - 1) - i
			if map_def.base_height[i] != map_def.base_height[m_idx]:
				errors.append("height asymmetry at idx %d (%d) vs mirror %d (%d)" % [
					i, int(map_def.base_height[i]), m_idx, int(map_def.base_height[m_idx])
				])
			if map_def.tile_type[i] != map_def.tile_type[m_idx]:
				errors.append("tile_type asymmetry at idx %d vs mirror %d" % [i, m_idx])
			if map_def.is_outflow[i] != map_def.is_outflow[m_idx]:
				errors.append("outflow asymmetry at idx %d vs mirror %d" % [i, m_idx])
			if map_def.tile_type[i] == SimTypes.TileType.FIELD and map_def.tile_type[m_idx] == SimTypes.TileType.FIELD:
				var expected_mirror_owner: int = SimTypes.PlayerId.P2 if map_def.tile_owner[i] == SimTypes.PlayerId.P1 else SimTypes.PlayerId.P1
				if map_def.tile_owner[m_idx] != expected_mirror_owner:
					errors.append("field owner asymmetry at idx %d vs mirror %d" % [i, m_idx])

	# Rain validation: rain must never hit rock or out-of-bounds.
	for r_i: int in range(map_def.authored_rain.size()):
		var rr: RainRound = map_def.authored_rain[r_i]
		for entry: Dictionary in rr.drops:
			var t_idx: int = int(entry["tile_idx"])
			if t_idx < 0 or t_idx >= n:
				errors.append("authored rain round %d targets out-of-bounds idx %d" % [r_i + 1, t_idx])
			elif map_def.tile_type[t_idx] == SimTypes.TileType.ROCK:
				errors.append("authored rain round %d targets ROCK at idx %d" % [r_i + 1, t_idx])

	# Farmer spawn validation (optional on legacy/non-symmetric puzzles, required symmetric on competitive maps).
	if map_def.spawn_p1 >= 0 or map_def.spawn_p2 >= 0:
		if map_def.spawn_p1 < 0 or map_def.spawn_p1 >= n:
			errors.append("spawn_p1 out of bounds: %d" % map_def.spawn_p1)
		else:
			if map_def.tile_type[map_def.spawn_p1] == SimTypes.TileType.ROCK:
				errors.append("spawn_p1 cannot be on ROCK at idx %d" % map_def.spawn_p1)
			if map_def.initial_water[map_def.spawn_p1] >= balance.impassable_water_depth:
				errors.append("spawn_p1 starts in impassable water at idx %d" % map_def.spawn_p1)
		if require_symmetry:
			if map_def.spawn_p2 < 0 or map_def.spawn_p2 >= n:
				errors.append("spawn_p2 out of bounds: %d" % map_def.spawn_p2)
			else:
				if map_def.tile_type[map_def.spawn_p2] == SimTypes.TileType.ROCK:
					errors.append("spawn_p2 cannot be on ROCK at idx %d" % map_def.spawn_p2)
				if map_def.initial_water[map_def.spawn_p2] >= balance.impassable_water_depth:
					errors.append("spawn_p2 starts in impassable water at idx %d" % map_def.spawn_p2)
				if map_def.spawn_p1 >= 0 and map_def.spawn_p2 != (n - 1) - map_def.spawn_p1:
					errors.append("spawn symmetry mismatch: P1=%d vs P2=%d (expected mirror %d)" % [
						map_def.spawn_p1, map_def.spawn_p2, (n - 1) - map_def.spawn_p1
					])

	return {"ok": errors.is_empty(), "errors": errors}


static func validate_rain_round(state: GameState, rr: RainRound, require_symmetry: bool = true) -> Dictionary:
	var errors: Array[String] = []
	var n: int = state.get_size()
	for entry: Dictionary in rr.drops:
		var idx: int = int(entry["tile_idx"])
		var amt: int = int(entry["amount"])
		if idx < 0 or idx >= n:
			errors.append("rain drop out of bounds: %d" % idx)
			continue
		if amt <= 0:
			errors.append("rain drop non-positive amount %d at %d" % [amt, idx])
		if state.tile_type[idx] == SimTypes.TileType.ROCK:
			errors.append("rain targets ROCK at idx %d" % idx)
		if require_symmetry:
			var m_idx: int = (n - 1) - idx
			if rr.get_drop_at(m_idx) != rr.get_drop_at(idx):
				errors.append("rain asymmetry at idx %d (%d) vs mirror %d (%d)" % [
					idx, rr.get_drop_at(idx), m_idx, rr.get_drop_at(m_idx)
				])
	return {"ok": errors.is_empty(), "errors": errors}
