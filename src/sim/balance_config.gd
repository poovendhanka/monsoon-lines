class_name BalanceConfig
extends RefCounted
## Immutable simulation tuning loaded from data/balance.json.

var grid_width: int = 8
var grid_height: int = 10
var min_height: int = 0
var max_height: int = 4
var actions_per_round: int = 3
var max_actions_per_tile: int = 1
var flow_diff_threshold: int = 2
var max_flow_steps: int = 500
var erosion_outflow_threshold: int = 3
var erosion_damage: int = 1
var bund_pressure_water_threshold: int = 3
var bund_pressure_collapse: int = 2
var bund_collapse_damage: int = 2
var bund_neighbor_mode: String = "any"
var stages_per_harvest: int = 3
var field_water_min: int = 1
var field_water_max: int = 2
var field_flood_threshold: int = 3
var harvests_to_win: int = 8
var max_rounds: int = 15
var rain_queue_visible: int = 3
var evaporation_per_round: int = 0
var parity_mode: String = "alternating"
var outflow_virtual_surface: int = 0
var outflow_tie_prefer_drain: bool = true
var max_steps_per_round: int = 6
var max_climb_diff: int = 1
var impassable_water_depth: int = 2
var require_adjacency_for_actions: bool = true
var allow_partial_actions: bool = true


static func from_dict(d: Dictionary) -> BalanceConfig:
	var cfg := BalanceConfig.new()
	cfg.grid_width = int(d.get("grid_width", cfg.grid_width))
	cfg.grid_height = int(d.get("grid_height", cfg.grid_height))
	cfg.min_height = int(d.get("min_height", cfg.min_height))
	cfg.max_height = int(d.get("max_height", cfg.max_height))
	cfg.actions_per_round = int(d.get("actions_per_round", cfg.actions_per_round))
	cfg.max_actions_per_tile = int(d.get("max_actions_per_tile", cfg.max_actions_per_tile))
	cfg.flow_diff_threshold = int(d.get("flow_diff_threshold", cfg.flow_diff_threshold))
	cfg.max_flow_steps = int(d.get("max_flow_steps", cfg.max_flow_steps))
	cfg.erosion_outflow_threshold = int(d.get("erosion_outflow_threshold", cfg.erosion_outflow_threshold))
	cfg.erosion_damage = int(d.get("erosion_damage", cfg.erosion_damage))
	cfg.bund_pressure_water_threshold = int(d.get("bund_pressure_water_threshold", cfg.bund_pressure_water_threshold))
	cfg.bund_pressure_collapse = int(d.get("bund_pressure_collapse", cfg.bund_pressure_collapse))
	cfg.bund_collapse_damage = int(d.get("bund_collapse_damage", cfg.bund_collapse_damage))
	cfg.bund_neighbor_mode = str(d.get("bund_neighbor_mode", cfg.bund_neighbor_mode))
	cfg.stages_per_harvest = int(d.get("stages_per_harvest", cfg.stages_per_harvest))
	cfg.field_water_min = int(d.get("field_water_min", cfg.field_water_min))
	cfg.field_water_max = int(d.get("field_water_max", cfg.field_water_max))
	cfg.field_flood_threshold = int(d.get("field_flood_threshold", cfg.field_flood_threshold))
	cfg.harvests_to_win = int(d.get("harvests_to_win", cfg.harvests_to_win))
	cfg.max_rounds = int(d.get("max_rounds", cfg.max_rounds))
	cfg.rain_queue_visible = int(d.get("rain_queue_visible", cfg.rain_queue_visible))
	cfg.evaporation_per_round = int(d.get("evaporation_per_round", cfg.evaporation_per_round))
	cfg.parity_mode = str(d.get("parity_mode", cfg.parity_mode))
	cfg.outflow_virtual_surface = int(d.get("outflow_virtual_surface", cfg.outflow_virtual_surface))
	cfg.outflow_tie_prefer_drain = bool(d.get("outflow_tie_prefer_drain", cfg.outflow_tie_prefer_drain))
	cfg.max_steps_per_round = int(d.get("max_steps_per_round", cfg.max_steps_per_round))
	cfg.max_climb_diff = int(d.get("max_climb_diff", cfg.max_climb_diff))
	cfg.impassable_water_depth = int(d.get("impassable_water_depth", cfg.impassable_water_depth))
	cfg.require_adjacency_for_actions = bool(d.get("require_adjacency_for_actions", cfg.require_adjacency_for_actions))
	cfg.allow_partial_actions = bool(d.get("allow_partial_actions", cfg.allow_partial_actions))
	return cfg


func to_dict() -> Dictionary:
	return {
		"grid_width": grid_width,
		"grid_height": grid_height,
		"min_height": min_height,
		"max_height": max_height,
		"actions_per_round": actions_per_round,
		"max_actions_per_tile": max_actions_per_tile,
		"flow_diff_threshold": flow_diff_threshold,
		"max_flow_steps": max_flow_steps,
		"erosion_outflow_threshold": erosion_outflow_threshold,
		"erosion_damage": erosion_damage,
		"bund_pressure_water_threshold": bund_pressure_water_threshold,
		"bund_pressure_collapse": bund_pressure_collapse,
		"bund_collapse_damage": bund_collapse_damage,
		"bund_neighbor_mode": bund_neighbor_mode,
		"stages_per_harvest": stages_per_harvest,
		"field_water_min": field_water_min,
		"field_water_max": field_water_max,
		"field_flood_threshold": field_flood_threshold,
		"harvests_to_win": harvests_to_win,
		"max_rounds": max_rounds,
		"rain_queue_visible": rain_queue_visible,
		"evaporation_per_round": evaporation_per_round,
		"parity_mode": parity_mode,
		"outflow_virtual_surface": outflow_virtual_surface,
		"outflow_tie_prefer_drain": outflow_tie_prefer_drain,
		"max_steps_per_round": max_steps_per_round,
		"max_climb_diff": max_climb_diff,
		"impassable_water_depth": impassable_water_depth,
		"require_adjacency_for_actions": require_adjacency_for_actions,
		"allow_partial_actions": allow_partial_actions,
	}


func clone() -> BalanceConfig:
	return BalanceConfig.from_dict(to_dict())
