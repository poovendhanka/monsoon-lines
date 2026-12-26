class_name DioramaMetrics
extends RefCounted
## Single source of truth mapping 8x10 grid indices to 3D diorama world coordinates.

const TILE_SIZE: float = 1.0
const TILE_GAP: float = 0.04
const STEP_HEIGHT: float = 0.42
const BASE_FLOOR_Y: float = -0.55
const WATER_LAYER_HEIGHT: float = 0.20


static func grid_to_world_xz(r: int, c: int, width: int, height: int) -> Vector2:
	var x: float = (float(c) - (float(width) - 1.0) * 0.5) * TILE_SIZE
	var z: float = (float(r) - (float(height) - 1.0) * 0.5) * TILE_SIZE
	return Vector2(x, z)


static func idx_to_world_xz(idx: int, width: int, height: int) -> Vector2:
	var r: int = idx / width
	var c: int = idx % width
	return grid_to_world_xz(r, c, width, height)


static func tile_top_y(h_val: int) -> float:
	return float(h_val) * STEP_HEIGHT


static func tile_center_pos(idx: int, state: GameState) -> Vector3:
	var xz: Vector2 = idx_to_world_xz(idx, state.width, state.grid_height)
	return Vector3(xz.x, tile_top_y(int(state.tile_height[idx])), xz.y)


static func water_surface_y(h_val: int, water_amt: int) -> float:
	if water_amt <= 0:
		return tile_top_y(h_val)
	# Cap rendered visual height gently at 4 units so deep floods read dramatic without covering the camera.
	var visual_units: float = minf(float(water_amt), 4.0)
	return tile_top_y(h_val) + 0.06 + visual_units * WATER_LAYER_HEIGHT


static func tile_aabb(idx: int, state: GameState) -> AABB:
	var xz: Vector2 = idx_to_world_xz(idx, state.width, state.grid_height)
	var half: float = (TILE_SIZE - TILE_GAP) * 0.5
	var top_y: float = tile_top_y(int(state.tile_height[idx]))
	var size_y: float = maxf(0.1, top_y - BASE_FLOOR_Y)
	return AABB(Vector3(xz.x - half, BASE_FLOOR_Y, xz.y - half), Vector3(half * 2.0, size_y, half * 2.0))


static func tile_pick_aabb(idx: int, state: GameState) -> AABB:
	var xz: Vector2 = idx_to_world_xz(idx, state.width, state.grid_height)
	var half: float = (TILE_SIZE - TILE_GAP) * 0.5
	var h_val: int = int(state.tile_height[idx])
	var top_y: float = tile_top_y(h_val)
	if state.water[idx] > 0 and state.tile_type[idx] != SimTypes.TileType.ROCK:
		top_y = maxf(top_y, water_surface_y(h_val, state.water[idx]))
	if state.get_farmer_pos(SimTypes.PlayerId.P1) == idx or state.get_farmer_pos(SimTypes.PlayerId.P2) == idx:
		top_y = maxf(top_y, tile_top_y(h_val) + 0.92)
	var size_y: float = maxf(0.1, top_y - BASE_FLOOR_Y)
	return AABB(Vector3(xz.x - half, BASE_FLOOR_Y, xz.y - half), Vector3(half * 2.0, size_y, half * 2.0))


static func ray_aabb_distance(origin: Vector3, dir: Vector3, box: AABB) -> float:
	var t_min: float = 0.0
	var t_max: float = 1e9
	var min_p: Vector3 = box.position
	var max_p: Vector3 = box.position + box.size

	for a_i: int in range(3):
		var o_v: float = origin[a_i]
		var d_v: float = dir[a_i]
		var b_min: float = min_p[a_i]
		var b_max: float = max_p[a_i]
		if absf(d_v) < 1e-6:
			if o_v < b_min or o_v > b_max:
				return -1.0
		else:
			var inv_d: float = 1.0 / d_v
			var t1: float = (b_min - o_v) * inv_d
			var t2: float = (b_max - o_v) * inv_d
			if t1 > t2:
				var tmp: float = t1
				t1 = t2
				t2 = tmp
			t_min = maxf(t_min, t1)
			t_max = minf(t_max, t2)
			if t_min > t_max:
				return -1.0
	return t_min if t_min >= 0.0 else -1.0
