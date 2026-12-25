extends SceneTree
## Headless balance & AI soak runner for Monsoon Lines.
##
## Usage:
##   godot --headless --path /home/antigravity/monsoon_lines -s tools/balance_soak.gd -- --games=100 --map=all --csv=user://soak.csv
##   godot --headless --path /home/antigravity/monsoon_lines -s tools/balance_soak.gd -- --games=20 --map=twin_terraces --matchup=he --budget-ms=1500


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())

	var num_games: int = 100
	var map_filter: String = "all"
	var matchup_filter: String = "all"
	var csv_path: String = ""
	var base_seed: int = 20260101
	var budget_override: int = -1

	for arg: String in args:
		if arg.begins_with("--games="):
			num_games = maxi(1, int(arg.substr(8)))
		elif arg.begins_with("--map="):
			map_filter = arg.substr(6).strip_edges()
		elif arg.begins_with("--matchup="):
			matchup_filter = arg.substr(10).strip_edges().to_lower()
		elif arg.begins_with("--csv="):
			csv_path = arg.substr(6).strip_edges()
		elif arg.begins_with("--seed="):
			base_seed = int(arg.substr(7))
		elif arg.begins_with("--budget-ms="):
			budget_override = int(arg.substr(12))

	var balance: BalanceConfig = DataLoader.load_balance()
	var profiles: Dictionary = AIProfile.load_profiles()
	var maps: Array[MapDefinition] = _load_maps(map_filter)
	if maps.is_empty():
		printerr("No maps matched --map=%s" % map_filter)
		quit(1)
		return

	var matchups: Array[Dictionary] = [
		{"id": "hh", "label": "Hard vs Hard", "a": "hard", "b": "hard", "alternate": false},
		{"id": "he", "label": "Hard vs Easy", "a": "hard", "b": "easy", "alternate": true},
		{"id": "er", "label": "Easy vs Random", "a": "easy", "b": "random", "alternate": true},
	]

	var csv_lines: PackedStringArray = PackedStringArray()
	csv_lines.append("matchup,game_idx,map_id,seed,p1_agent,p2_agent,winner,winner_agent,reason,tie_break,rounds,p1_harvests,p2_harvests,erosions,bund_breaks,flood_destroys,p1_avg_ms,p2_avg_ms")

	print("============================================================")
	print("MONSOON LINES BALANCE SOAK | games/matchup=%d | map=%s | maps=%d" % [num_games, map_filter, maps.size()])
	print("============================================================")

	var total_start_ms: int = Time.get_ticks_msec()

	for mu: Dictionary in matchups:
		var mu_id: String = str(mu["id"])
		if matchup_filter != "all" and matchup_filter != mu_id:
			continue
		var label: String = str(mu["label"])
		var agent_a: String = str(mu["a"])
		var agent_b: String = str(mu["b"])
		var alternate: bool = bool(mu["alternate"])

		var a_wins: int = 0
		var b_wins: int = 0
		var p1_wins: int = 0
		var p2_wins: int = 0
		var draws: int = 0
		var harvest_target_wins: int = 0
		var max_round_wins: int = 0
		var rounds_arr: Array[float] = []
		var total_erosions: int = 0
		var total_bund_breaks: int = 0
		var total_floods: int = 0
		var hard_times_ms: Array[float] = []
		var easy_times_ms: Array[float] = []
		var map_stats: Dictionary = {}

		var mu_start_ms: int = Time.get_ticks_msec()

		for g: int in range(num_games):
			var map_def: MapDefinition = maps[g % maps.size()]
			var seed_val: int = base_seed + g * 97 + (100003 if mu_id == "he" else (200003 if mu_id == "er" else 0))
			var p1_agent: String = agent_a
			var p2_agent: String = agent_b
			if alternate and (g % 2 == 1):
				p1_agent = agent_b
				p2_agent = agent_a

			var mres: Dictionary = _play_match(map_def, balance, profiles, p1_agent, p2_agent, seed_val, budget_override)
			var winner: int = int(mres["winner"])
			var winner_agent: String = "draw"
			if winner == SimTypes.PlayerId.P1:
				p1_wins += 1
				winner_agent = p1_agent
				if p1_agent == agent_a:
					a_wins += 1
				else:
					b_wins += 1
			elif winner == SimTypes.PlayerId.P2:
				p2_wins += 1
				winner_agent = p2_agent
				if p2_agent == agent_a:
					a_wins += 1
				else:
					b_wins += 1
			else:
				draws += 1

			var reason: String = str(mres["reason"])
			if reason == "harvest_target":
				harvest_target_wins += 1
			elif reason == "max_rounds":
				max_round_wins += 1

			var rounds_played: int = int(mres["rounds"])
			rounds_arr.append(float(rounds_played))
			total_erosions += int(mres["erosions"])
			total_bund_breaks += int(mres["bund_breaks"])
			total_floods += int(mres["flood_destroys"])

			for ms_v: float in mres["p1_times_ms"]:
				if p1_agent == "hard":
					hard_times_ms.append(ms_v)
				elif p1_agent == "easy":
					easy_times_ms.append(ms_v)
			for ms_v: float in mres["p2_times_ms"]:
				if p2_agent == "hard":
					hard_times_ms.append(ms_v)
				elif p2_agent == "easy":
					easy_times_ms.append(ms_v)

			var mid: String = map_def.map_id
			if not map_stats.has(mid):
				map_stats[mid] = {"games": 0, "p1": 0, "p2": 0, "draws": 0, "rounds": 0.0, "erosions": 0, "bunds": 0, "floods": 0, "a": 0, "b": 0}
			var ms_d: Dictionary = map_stats[mid]
			ms_d["games"] = int(ms_d["games"]) + 1
			ms_d["rounds"] = float(ms_d["rounds"]) + float(rounds_played)
			ms_d["erosions"] = int(ms_d["erosions"]) + int(mres["erosions"])
			ms_d["bunds"] = int(ms_d["bunds"]) + int(mres["bund_breaks"])
			ms_d["floods"] = int(ms_d["floods"]) + int(mres["flood_destroys"])
			if winner == SimTypes.PlayerId.P1:
				ms_d["p1"] = int(ms_d["p1"]) + 1
				if p1_agent == agent_a:
					ms_d["a"] = int(ms_d["a"]) + 1
				else:
					ms_d["b"] = int(ms_d["b"]) + 1
			elif winner == SimTypes.PlayerId.P2:
				ms_d["p2"] = int(ms_d["p2"]) + 1
				if p2_agent == agent_a:
					ms_d["a"] = int(ms_d["a"]) + 1
				else:
					ms_d["b"] = int(ms_d["b"]) + 1
			else:
				ms_d["draws"] = int(ms_d["draws"]) + 1

			csv_lines.append("%s,%d,%s,%d,%s,%s,%d,%s,%s,%s,%d,%d,%d,%d,%d,%d,%.2f,%.2f" % [
				mu_id,
				g,
				mid,
				seed_val,
				p1_agent,
				p2_agent,
				winner,
				winner_agent,
				reason,
				str(mres["tie_break"]),
				rounds_played,
				int(mres["p1_harvests"]),
				int(mres["p2_harvests"]),
				int(mres["erosions"]),
				int(mres["bund_breaks"]),
				int(mres["flood_destroys"]),
				_mean(mres["p1_times_ms"]),
				_mean(mres["p2_times_ms"]),
			])

		var wall_s: float = float(Time.get_ticks_msec() - mu_start_ms) / 1000.0
		var denom: float = float(num_games)
		print("\n--- %s (%d games, %.1fs) ---" % [label, num_games, wall_s])
		if mu_id == "hh":
			print("  Side1(P1): %d (%.1f%%) | Side2(P2): %d (%.1f%%) | Draw: %d (%.1f%%)" % [
				p1_wins, 100.0 * p1_wins / denom,
				p2_wins, 100.0 * p2_wins / denom,
				draws, 100.0 * draws / denom,
			])
		else:
			print("  %s: %d (%.1f%%) | %s: %d (%.1f%%) | Draw: %d (%.1f%%)" % [
				agent_a.capitalize(), a_wins, 100.0 * a_wins / denom,
				agent_b.capitalize(), b_wins, 100.0 * b_wins / denom,
				draws, 100.0 * draws / denom,
			])
			print("  Side1(P1): %d (%.1f%%) | Side2(P2): %d (%.1f%%)" % [
				p1_wins, 100.0 * p1_wins / denom,
				p2_wins, 100.0 * p2_wins / denom,
			])
		print("  Endings: harvest_target=%d (%.1f%%) | max_rounds=%d (%.1f%%)" % [
			harvest_target_wins, 100.0 * harvest_target_wins / denom,
			max_round_wins, 100.0 * max_round_wins / denom,
		])
		print("  Rounds: avg=%.2f | median=%.1f" % [_mean(rounds_arr), _percentile(rounds_arr, 50.0)])
		print("  Events/match: erosions=%.2f | bund_breaks=%.2f | flood_destroys=%.2f" % [
			total_erosions / denom,
			total_bund_breaks / denom,
			total_floods / denom,
		])
		if not hard_times_ms.is_empty():
			print("  AIHard think ms: avg=%.1f | median=%.1f | p95=%.1f | max=%.1f (n=%d)" % [
				_mean(hard_times_ms),
				_percentile(hard_times_ms, 50.0),
				_percentile(hard_times_ms, 95.0),
				_max_val(hard_times_ms),
				hard_times_ms.size(),
			])
		if not easy_times_ms.is_empty():
			print("  AIEasy think ms: avg=%.1f | median=%.1f | p95=%.1f | max=%.1f (n=%d)" % [
				_mean(easy_times_ms),
				_percentile(easy_times_ms, 50.0),
				_percentile(easy_times_ms, 95.0),
				_max_val(easy_times_ms),
				easy_times_ms.size(),
			])
		print("  Per-map:")
		var map_keys: Array = map_stats.keys()
		map_keys.sort()
		for mk: Variant in map_keys:
			var d: Dictionary = map_stats[mk]
			var mg: float = float(d["games"])
			if mu_id == "hh":
				print("    %-15s n=%d | P1=%.0f%% P2=%.0f%% D=%.0f%% | R=%.1f | ero=%.1f bnd=%.1f fld=%.1f" % [
					str(mk), int(d["games"]),
					100.0 * int(d["p1"]) / mg, 100.0 * int(d["p2"]) / mg, 100.0 * int(d["draws"]) / mg,
					float(d["rounds"]) / mg, int(d["erosions"]) / mg, int(d["bunds"]) / mg, int(d["floods"]) / mg,
				])
			else:
				print("    %-15s n=%d | %s=%.0f%% %s=%.0f%% D=%.0f%% | R=%.1f | ero=%.1f bnd=%.1f fld=%.1f" % [
					str(mk), int(d["games"]),
					agent_a.to_upper(), 100.0 * int(d["a"]) / mg,
					agent_b.to_upper(), 100.0 * int(d["b"]) / mg,
					100.0 * int(d["draws"]) / mg,
					float(d["rounds"]) / mg, int(d["erosions"]) / mg, int(d["bunds"]) / mg, int(d["floods"]) / mg,
				])

	if csv_path != "":
		var abs_csv: String = ProjectSettings.globalize_path(csv_path) if csv_path.begins_with("res://") or csv_path.begins_with("user://") else csv_path
		var base_dir: String = abs_csv.get_base_dir()
		if base_dir != "":
			DirAccess.make_dir_recursive_absolute(base_dir)
		var out_file: FileAccess = FileAccess.open(abs_csv, FileAccess.WRITE)
		if out_file != null:
			out_file.store_string("\n".join(csv_lines) + "\n")
			out_file.close()
			print("\nCSV written: %s (%d rows)" % [abs_csv, csv_lines.size() - 1])
		else:
			printerr("Failed to write CSV: %s (err=%d)" % [abs_csv, FileAccess.get_open_error()])

	print("\nTotal soak time: %.1fs" % (float(Time.get_ticks_msec() - total_start_ms) / 1000.0))
	quit(0)


func _load_maps(map_filter: String) -> Array[MapDefinition]:
	var out: Array[MapDefinition] = []
	var paths: Array[String] = DataLoader.list_maps()
	for p: String in paths:
		var m: MapDefinition = DataLoader.load_map(p)
		if m == null:
			continue
		if map_filter == "all" or m.map_id == map_filter or p.get_file().get_basename() == map_filter:
			out.append(m)
	return out


func _play_match(
	map_def: MapDefinition,
	balance: BalanceConfig,
	profiles: Dictionary,
	p1_agent: String,
	p2_agent: String,
	match_seed: int,
	budget_override: int
) -> Dictionary:
	var state: GameState = map_def.create_initial_state(balance, match_seed)
	var erosions: int = 0
	var bund_breaks: int = 0
	var flood_destroys: int = 0
	var p1_times: Array[float] = []
	var p2_times: Array[float] = []
	var rounds_played: int = 0

	var rng_p1 := RandomNumberGenerator.new()
	rng_p1.seed = match_seed * 31 + 11
	var rng_p2 := RandomNumberGenerator.new()
	rng_p2.seed = match_seed * 31 + 29

	while not state.finished and rounds_played < balance.max_rounds + 2:
		var t0: int = Time.get_ticks_usec()
		var p1_plan: Array[TurnCommand] = _choose_plan_for_agent(p1_agent, state, SimTypes.PlayerId.P1, balance, profiles, budget_override, rng_p1)
		var t1: int = Time.get_ticks_usec()
		p1_times.append(float(t1 - t0) / 1000.0)

		var t2: int = Time.get_ticks_usec()
		var p2_plan: Array[TurnCommand] = _choose_plan_for_agent(p2_agent, state, SimTypes.PlayerId.P2, balance, profiles, budget_override, rng_p2)
		var t3: int = Time.get_ticks_usec()
		p2_times.append(float(t3 - t2) / 1000.0)

		var res: RoundResult = Simulation.resolve_round_plans(state, p1_plan, p2_plan, balance, true)
		for ev: SimEvent in res.events:
			if ev.kind == SimTypes.EventKind.EROSION:
				erosions += 1
			elif ev.kind == SimTypes.EventKind.BUND_BREAK:
				bund_breaks += 1
			elif ev.kind == SimTypes.EventKind.FIELD_FLOOD:
				flood_destroys += 1
		state = res.state
		rounds_played += 1

	return {
		"winner": state.winner,
		"reason": state.win_reason,
		"tie_break": state.win_tie_break,
		"rounds": rounds_played,
		"p1_harvests": state.harvests[0],
		"p2_harvests": state.harvests[1],
		"erosions": erosions,
		"bund_breaks": bund_breaks,
		"flood_destroys": flood_destroys,
		"p1_times_ms": p1_times,
		"p2_times_ms": p2_times,
	}


func _choose_plan_for_agent(
	agent: String,
	state: GameState,
	player: int,
	balance: BalanceConfig,
	profiles: Dictionary,
	budget_override: int,
	rng: RandomNumberGenerator
) -> Array[TurnCommand]:
	if agent == "random":
		return _random_plan(state, player, balance, rng)
	var sub_seed: int = rng.randi() & 0x7FFFFFFF
	return AIPlayer.choose_plan(agent, state, player, balance, profiles, budget_override, sub_seed)


func _random_plan(state: GameState, player: int, balance: BalanceConfig, rng: RandomNumberGenerator) -> Array[TurnCommand]:
	var out: Array[TurnCommand] = []
	var start_pos: int = state.get_farmer_pos(player)
	var cur_pos: int = start_pos
	var steps_left: int = state.get_max_steps(balance)
	var acts_left: int = state.get_actions_per_round(balance)
	var reach: Dictionary = Pathfinder.compute_reachable(state, cur_pos, steps_left, balance)
	var dists: PackedInt32Array = reach.get("dist", PackedInt32Array())
	var keys: Array[int] = []
	for ti: int in range(dists.size()):
		if dists[ti] >= 0 and ti != start_pos:
			keys.append(ti)
	if not keys.is_empty() and rng.randf() < 0.75:
		var pick: int = keys[rng.randi_range(0, keys.size() - 1)]
		var path: PackedInt32Array = Pathfinder.reconstruct_path(reach, start_pos, pick)
		for p_idx: int in path:
			out.append(TurnCommand.move(p_idx))
			cur_pos = p_idx
			steps_left -= 1
	var adj: PackedInt32Array = Pathfinder.get_adjacent_soil_targets(state, cur_pos)
	var ai: int = 0
	while acts_left > 0 and not adj.is_empty() and ai < 3:
		ai += 1
		var t_idx: int = adj[rng.randi_range(0, adj.size() - 1)]
		var cmd: TurnCommand = TurnCommand.dig(t_idx) if rng.randi_range(0, 1) == 0 else TurnCommand.raise(t_idx)
		out.append(cmd)
		acts_left -= 1
	return out


func _mean(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var s: float = 0.0
	for v: float in arr:
		s += v
	return s / float(arr.size())


func _percentile(arr: Array[float], pct: float) -> float:
	if arr.is_empty():
		return 0.0
	var copy: Array[float] = arr.duplicate()
	copy.sort()
	var idx: int = clampi(int(ceil((pct / 100.0) * float(copy.size()))) - 1, 0, copy.size() - 1)
	return copy[idx]


func _max_val(arr: Array[float]) -> float:
	var m: float = 0.0
	for v: float in arr:
		if v > m:
			m = v
	return m
