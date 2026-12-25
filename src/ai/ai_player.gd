class_name AIPlayer
extends RefCounted
## Convenience thread-safe facade for invoking Easy or Hard AI from UI or WorkerThreadPool.


static func choose_actions(
	difficulty: String,
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profiles: Dictionary = {},
	budget_ms_override: int = -1,
	rng_seed: int = -1
) -> Array[PlayerAction]:
	var key: String = difficulty.strip_edges().to_lower()
	if key == "easy":
		var prof_easy: AIProfile = _resolve_profile(profiles, "easy")
		return AIEasy.choose_actions(state, player, balance, prof_easy, rng_seed)
	var prof_hard: AIProfile = _resolve_profile(profiles, "hard")
	return AIHard.choose_actions(state, player, balance, prof_hard, budget_ms_override, rng_seed)


static func choose_plan(
	difficulty: String,
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profiles: Dictionary = {},
	budget_ms_override: int = -1,
	rng_seed: int = -1
) -> Array[TurnCommand]:
	var key: String = difficulty.strip_edges().to_lower()
	if key == "easy":
		var prof_easy: AIProfile = _resolve_profile(profiles, "easy")
		return AIEasy.choose_plan(state, player, balance, prof_easy, rng_seed)
	var prof_hard: AIProfile = _resolve_profile(profiles, "hard")
	return AIHard.choose_plan(state, player, balance, prof_hard, budget_ms_override, rng_seed)


static func _resolve_profile(profiles: Dictionary, key: String) -> AIProfile:
	if profiles.has(key):
		var v: Variant = profiles[key]
		if v is AIProfile:
			return v as AIProfile
		if v is Dictionary:
			return AIProfile.from_dict(v as Dictionary)
	var loaded: Dictionary = AIProfile.load_profiles()
	if loaded.has(key) and loaded[key] is AIProfile:
		return loaded[key] as AIProfile
	return AIProfile.default_easy() if key == "easy" else AIProfile.default_hard()
