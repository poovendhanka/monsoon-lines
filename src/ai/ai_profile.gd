class_name AIProfile
extends RefCounted
## Pure RefCounted configuration bundle for AI evaluation weights and search knobs.

const DEFAULT_PROFILES_PATH: String = "res://data/ai_profiles.json"

var name: String = "hard"

# Evaluation weights
var win_score: float = 10000.0
var harvest_diff: float = 120.0
var crop_stage_progress: float = 28.0
var stage_2_bonus: float = 14.0
var field_water_1: float = 14.0
var field_water_2: float = 11.0
var field_water_0: float = -5.0
var field_water_3plus: float = -26.0
var field_excess_water_penalty: float = 6.0
var field_dry_crop_penalty: float = 5.0
var opponent_denial_factor: float = 1.0
var bund_pressure_risk: float = 10.0
var bund_pressure_attack: float = 8.0
var future_rain_n1_alignment: float = 4.5
var future_rain_n2_alignment: float = 2.2
var standing_water_supply: float = 1.0
var standing_water_flood_threat: float = 3.0
var round_win_urgency: float = 1.5
var farmer_centrality_weight: float = 4.0
var farmer_flood_penalty: float = 28.0
var farmer_mobility_weight: float = 2.5

# Search & generation knobs
var candidate_cap: int = 16
var beam_width_1: int = 8
var beam_width_2: int = 6
var ai_plan_count: int = 10
var opp_plan_count: int = 6
var opp_greedy_count: int = 4
var opp_sabotage_count: int = 2
var maximin_min_weight: float = 0.65
var maximin_mean_weight: float = 0.35
var lookahead_survivors: int = 4
var stage3_ai_plans: int = 3
var stage3_opp_plans: int = 2
var lookahead_gamma: float = 0.75
var budget_ms: int = 2000

# Easy AI stochasticity knobs
var easy_jitter: float = 0.0
var easy_second_best_chance: float = 0.0


static func from_dict(d: Dictionary) -> AIProfile:
	var p := AIProfile.new()
	p.name = str(d.get("name", p.name))
	p.win_score = float(d.get("win_score", p.win_score))
	p.harvest_diff = float(d.get("harvest_diff", p.harvest_diff))
	p.crop_stage_progress = float(d.get("crop_stage_progress", p.crop_stage_progress))
	p.stage_2_bonus = float(d.get("stage_2_bonus", p.stage_2_bonus))
	p.field_water_1 = float(d.get("field_water_1", p.field_water_1))
	p.field_water_2 = float(d.get("field_water_2", p.field_water_2))
	p.field_water_0 = float(d.get("field_water_0", p.field_water_0))
	p.field_water_3plus = float(d.get("field_water_3plus", p.field_water_3plus))
	p.field_excess_water_penalty = float(d.get("field_excess_water_penalty", p.field_excess_water_penalty))
	p.field_dry_crop_penalty = float(d.get("field_dry_crop_penalty", p.field_dry_crop_penalty))
	p.opponent_denial_factor = float(d.get("opponent_denial_factor", p.opponent_denial_factor))
	p.bund_pressure_risk = float(d.get("bund_pressure_risk", p.bund_pressure_risk))
	p.bund_pressure_attack = float(d.get("bund_pressure_attack", p.bund_pressure_attack))
	p.future_rain_n1_alignment = float(d.get("future_rain_n1_alignment", p.future_rain_n1_alignment))
	p.future_rain_n2_alignment = float(d.get("future_rain_n2_alignment", p.future_rain_n2_alignment))
	p.standing_water_supply = float(d.get("standing_water_supply", p.standing_water_supply))
	p.standing_water_flood_threat = float(d.get("standing_water_flood_threat", p.standing_water_flood_threat))
	p.round_win_urgency = float(d.get("round_win_urgency", p.round_win_urgency))
	p.farmer_centrality_weight = float(d.get("farmer_centrality_weight", p.farmer_centrality_weight))
	p.farmer_flood_penalty = float(d.get("farmer_flood_penalty", p.farmer_flood_penalty))
	p.farmer_mobility_weight = float(d.get("farmer_mobility_weight", p.farmer_mobility_weight))

	p.candidate_cap = int(d.get("candidate_cap", p.candidate_cap))
	p.beam_width_1 = int(d.get("beam_width_1", p.beam_width_1))
	p.beam_width_2 = int(d.get("beam_width_2", p.beam_width_2))
	p.ai_plan_count = int(d.get("ai_plan_count", p.ai_plan_count))
	p.opp_plan_count = int(d.get("opp_plan_count", p.opp_plan_count))
	p.opp_greedy_count = int(d.get("opp_greedy_count", p.opp_greedy_count))
	p.opp_sabotage_count = int(d.get("opp_sabotage_count", p.opp_sabotage_count))
	p.maximin_min_weight = float(d.get("maximin_min_weight", p.maximin_min_weight))
	p.maximin_mean_weight = float(d.get("maximin_mean_weight", p.maximin_mean_weight))
	p.lookahead_survivors = int(d.get("lookahead_survivors", p.lookahead_survivors))
	p.stage3_ai_plans = int(d.get("stage3_ai_plans", p.stage3_ai_plans))
	p.stage3_opp_plans = int(d.get("stage3_opp_plans", p.stage3_opp_plans))
	p.lookahead_gamma = float(d.get("lookahead_gamma", p.lookahead_gamma))
	p.budget_ms = int(d.get("budget_ms", p.budget_ms))

	p.easy_jitter = float(d.get("easy_jitter", p.easy_jitter))
	p.easy_second_best_chance = float(d.get("easy_second_best_chance", p.easy_second_best_chance))
	return p


static func default_easy() -> AIProfile:
	var p := AIProfile.new()
	p.name = "easy"
	p.crop_stage_progress = 26.0
	p.stage_2_bonus = 10.0
	p.field_water_1 = 12.0
	p.field_water_2 = 10.0
	p.field_water_0 = -4.0
	p.field_water_3plus = -18.0
	p.field_excess_water_penalty = 4.0
	p.field_dry_crop_penalty = 3.0
	p.opponent_denial_factor = 0.45
	p.bund_pressure_risk = 5.0
	p.bund_pressure_attack = 3.0
	p.future_rain_n1_alignment = 1.5
	p.future_rain_n2_alignment = 0.0
	p.standing_water_supply = 0.6
	p.standing_water_flood_threat = 1.5
	p.round_win_urgency = 1.0
	p.candidate_cap = 12
	p.beam_width_1 = 1
	p.beam_width_2 = 1
	p.ai_plan_count = 1
	p.opp_plan_count = 0
	p.opp_greedy_count = 0
	p.opp_sabotage_count = 0
	p.lookahead_survivors = 0
	p.stage3_ai_plans = 0
	p.stage3_opp_plans = 0
	p.budget_ms = 500
	p.easy_jitter = 6.0
	p.easy_second_best_chance = 0.20
	return p


static func default_hard() -> AIProfile:
	return AIProfile.new()


static func load_profiles(path: String = DEFAULT_PROFILES_PATH) -> Dictionary:
	var out: Dictionary = {
		"easy": default_easy(),
		"hard": default_hard(),
	}
	var data: Dictionary = DataLoader.load_json(path)
	if data.is_empty():
		return out
	for key: Variant in data.keys():
		var k_str: String = str(key)
		var val: Variant = data[key]
		if val is Dictionary:
			var prof: AIProfile = from_dict(val as Dictionary)
			if prof.name == "":
				prof.name = k_str
			out[k_str] = prof
	return out


func clone() -> AIProfile:
	var c := AIProfile.new()
	c.name = name
	c.win_score = win_score
	c.harvest_diff = harvest_diff
	c.crop_stage_progress = crop_stage_progress
	c.stage_2_bonus = stage_2_bonus
	c.field_water_1 = field_water_1
	c.field_water_2 = field_water_2
	c.field_water_0 = field_water_0
	c.field_water_3plus = field_water_3plus
	c.field_excess_water_penalty = field_excess_water_penalty
	c.field_dry_crop_penalty = field_dry_crop_penalty
	c.opponent_denial_factor = opponent_denial_factor
	c.bund_pressure_risk = bund_pressure_risk
	c.bund_pressure_attack = bund_pressure_attack
	c.future_rain_n1_alignment = future_rain_n1_alignment
	c.future_rain_n2_alignment = future_rain_n2_alignment
	c.standing_water_supply = standing_water_supply
	c.standing_water_flood_threat = standing_water_flood_threat
	c.round_win_urgency = round_win_urgency
	c.farmer_centrality_weight = farmer_centrality_weight
	c.farmer_flood_penalty = farmer_flood_penalty
	c.farmer_mobility_weight = farmer_mobility_weight
	c.candidate_cap = candidate_cap
	c.beam_width_1 = beam_width_1
	c.beam_width_2 = beam_width_2
	c.ai_plan_count = ai_plan_count
	c.opp_plan_count = opp_plan_count
	c.opp_greedy_count = opp_greedy_count
	c.opp_sabotage_count = opp_sabotage_count
	c.maximin_min_weight = maximin_min_weight
	c.maximin_mean_weight = maximin_mean_weight
	c.lookahead_survivors = lookahead_survivors
	c.stage3_ai_plans = stage3_ai_plans
	c.stage3_opp_plans = stage3_opp_plans
	c.lookahead_gamma = lookahead_gamma
	c.budget_ms = budget_ms
	c.easy_jitter = easy_jitter
	c.easy_second_best_chance = easy_second_best_chance
	return c
