extends RefCounted
## Verification tests for all 6 tutorials (Live Tour + Walk & Reach + 4 hydrology lessons),
## validating both legacy action replay and farmer TurnPlan replay.


func _load_bal() -> BalanceConfig:
	return DataLoader.load_balance()


func _replay_tutorial_plan(
	tut: Dictionary,
	balance: BalanceConfig,
	plan_rounds: Array
) -> Dictionary:
	var state: GameState = TutorialLoader.create_initial_state(tut, balance, 12345)
	var meta: Dictionary = tut["meta"]
	var max_rounds: int = int(meta["max_rounds"])
	var fixed_parity: int = int(meta["fixed_parity"])
	var progress: Dictionary = TutorialLoader.create_progress()
	var won: bool = false
	var all_events: Array[SimEvent] = []
	var errors: Array[String] = []

	for r_idx: int in range(max_rounds):
		var step: Array = []
		if r_idx < plan_rounds.size():
			step = plan_rounds[r_idx]
		var plan: Array[TurnCommand] = TutorialLoader.plan_from_step(step, state.width)
		if not plan.is_empty():
			var val: Dictionary = Simulation.validate_turn_plan(state, SimTypes.PlayerId.P1, plan, balance)
			if not bool(val["ok"]):
				errors.append("round %d illegal plan: %s" % [r_idx + 1, str(val["error"])])
		var res: RoundResult = Simulation.resolve_round_plans(state, plan, [], balance, true, fixed_parity)
		state = res.state
		for ev: SimEvent in res.events:
			all_events.append(ev)
		progress = TutorialLoader.update_progress(progress, state, res.events)
		won = TutorialLoader.evaluate_tutorial_win(state, res.events, tut["win_condition"], balance, progress)

	return {
		"won": won,
		"state": state,
		"events": all_events,
		"progress": progress,
		"errors": errors,
	}


func test_list_tutorials_returns_six_sorted(t: RefCounted) -> void:
	var list: Array[Dictionary] = TutorialLoader.list_tutorials()
	t.assert_eq(list.size(), 6, "expected 6 tutorials (live tour + 5 lessons)")
	var expected_ids: Array[String] = [
		"live_tour",
		"walk_and_reach",
		"01_dig_and_flow",
		"02_rain_and_harvest",
		"03_erosion_channels",
		"04_bund_break",
	]
	for i: int in range(mini(list.size(), expected_ids.size())):
		t.assert_eq(int(list[i]["order"]), i, "tutorial order matches index")
		t.assert_eq(str(list[i]["id"]), expected_ids[i], "tutorial id matches expected")
		t.assert_true(str(list[i]["title"]) != "", "tutorial title non-empty")
		t.assert_true(str(list[i]["rule_tag"]) != "", "tutorial rule_tag non-empty")


func test_all_tutorials_schema_and_plan_replay(t: RefCounted) -> void:
	var balance: BalanceConfig = _load_bal()
	var list: Array[Dictionary] = TutorialLoader.list_tutorials()
	t.assert_eq(list.size(), 6, "6 tutorials present")

	for entry: Dictionary in list:
		var path: String = str(entry["path"])
		var tut: Dictionary = TutorialLoader.load_tutorial(path)
		var id: String = str(entry["id"])
		t.assert_true(bool(tut["ok"]), "%s loads ok: %s" % [id, str(tut.get("error", ""))])
		if not bool(tut["ok"]):
			continue

		var meta: Dictionary = tut["meta"]
		t.assert_true(str(meta["subtitle"]) != "", "%s has subtitle" % id)
		t.assert_true(str(meta["hint_text"]) != "", "%s has hint_text" % id)
		t.assert_gt((meta["highlight_tiles"] as Array).size(), 0, "%s has highlight_tiles" % id)
		var map_def: MapDefinition = tut["map_def"]
		t.assert_eq(map_def.width, balance.grid_width, "%s width=8" % id)
		t.assert_eq(map_def.grid_height, balance.grid_height, "%s height=10" % id)
		t.assert_true(map_def.spawn_p1 >= 0, "%s has valid spawn_p1" % id)
		t.assert_eq(map_def.rain_mode, "authored", "%s uses authored rain" % id)

		# 1. Golden TurnPlan MUST validate legally & win!
		var g_plan: Array = tut["golden_plan"]
		t.assert_gt(g_plan.size(), 0, "%s has golden_plan" % id)
		var golden_out: Dictionary = _replay_tutorial_plan(tut, balance, g_plan)
		t.assert_eq((golden_out["errors"] as Array).size(), 0, "%s golden plan legal: %s" % [id, str(golden_out["errors"])])
		if not bool(golden_out["won"]):
			var ev_dump: Array[String] = []
			for ev: SimEvent in golden_out["events"]:
				ev_dump.append("%s(%d->%d)" % [SimTypes.event_kind_name(ev.kind), ev.from_idx, ev.to_idx])
			print("DEBUG %s golden failed! progress=%s events=%s" % [id, str(golden_out["progress"]), str(ev_dump)])
		t.assert_true(bool(golden_out["won"]), "%s golden_plan MUST win" % id)

		# 2. Empty/no-op plan MUST fail without crashing.
		var noop_rounds: Array = []
		for _i: int in range(int(meta["max_rounds"])):
			noop_rounds.append([])
		var noop_out: Dictionary = _replay_tutorial_plan(tut, balance, noop_rounds)
		t.assert_false(bool(noop_out["won"]), "%s no-op MUST fail" % id)

		# 3. Wrong plan MUST fail without crashing.
		var wrong_out: Dictionary = _replay_tutorial_plan(tut, balance, tut["wrong_plan"])
		t.assert_false(bool(wrong_out["won"]), "%s wrong_plan MUST fail" % id)


func test_tutorial_3_erosion_lowers_tile_height(t: RefCounted) -> void:
	var balance: BalanceConfig = _load_bal()
	var tut: Dictionary = TutorialLoader.load_tutorial("res://data/tutorials/03_erosion_channels.json")
	var state_before: GameState = TutorialLoader.create_initial_state(tut, balance, 12345)
	var sluice_idx: int = state_before.get_idx(3, 3)
	t.assert_eq(int(state_before.tile_height[sluice_idx]), 3, "sluice starts at h=3")

	var out: Dictionary = _replay_tutorial_plan(tut, balance, tut["golden_plan"])
	var state_after: GameState = out["state"]
	t.assert_true(bool(out["won"]), "tutorial 3 golden plan wins")
	t.assert_eq(int(state_after.tile_height[sluice_idx]), 1, "sluice dug 3->2 then eroded 2->1")


func test_tutorial_4_cracked_bund_breaks_on_noop_and_raise(t: RefCounted) -> void:
	var balance: BalanceConfig = _load_bal()
	var tut: Dictionary = TutorialLoader.load_tutorial("res://data/tutorials/04_bund_break.json")
	var state_before: GameState = TutorialLoader.create_initial_state(tut, balance, 12345)
	var bund_idx: int = state_before.get_idx(4, 3)
	t.assert_true(state_before.is_bund(bund_idx), "D4 starts as structural bund")
	t.assert_eq(int(state_before.bund_pressure[bund_idx]), 1, "D4 starts cracked (1/2)")

	var noop_out: Dictionary = _replay_tutorial_plan(tut, balance, [[]])
	var s_noop: GameState = noop_out["state"]
	t.assert_false(bool(noop_out["won"]), "no-op fails to save bund")
	t.assert_eq(int(s_noop.tile_height[bund_idx]), 0, "bund collapsed 2->0")

	var golden_out: Dictionary = _replay_tutorial_plan(tut, balance, tut["golden_plan"])
	var s_gold: GameState = golden_out["state"]
	t.assert_true(bool(golden_out["won"]), "golden plan saves bund")
	t.assert_eq(int(s_gold.tile_height[bund_idx]), 2, "bund intact at 2")
	t.assert_eq(int(s_gold.bund_pressure[bund_idx]), 0, "pressure reset to 0")


func test_audio_manager_loads_all_streams_and_events(t: RefCounted) -> void:
	var am := AudioManager.new()
	am._ready()
	var expected_sfx: Array[String] = [
		"dig_thud", "raise_pat", "water_trickle", "water_drain",
		"erosion_carve", "bund_stress", "bund_break", "crop_grow",
		"harvest_chime", "crop_flood", "ui_tap", "handover_seal",
	]
	for sfx: String in expected_sfx:
		t.assert_true(am.has_sfx(sfx), "AudioManager has SFX: %s" % sfx)
	am.free()
