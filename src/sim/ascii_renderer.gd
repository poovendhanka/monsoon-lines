class_name AsciiRenderer
extends RefCounted
## Readable text-mode board renderer for headless CLI playtesting and debug dumps.


static func render(state: GameState, balance: BalanceConfig = null) -> String:
	var lines: Array[String] = []
	var target_str: String = str(balance.harvests_to_win) if balance != null else "8"
	var max_r_str: String = str(balance.max_rounds) if balance != null else "15"
	lines.append(
		"=== %s | Round %d/%s | Harvests P1:%d P2:%d (goal %s) | Drained:%d ===" % [
			state.map_id,
			state.round_index,
			max_r_str,
			state.harvests[0],
			state.harvests[1],
			target_str,
			state.drained_water_total,
		]
	)
	if state.finished:
		var w_label: String = "DRAW" if state.winner == 0 else ("P%d" % state.winner)
		lines.append("RESULT: %s (reason=%s, tie_break=%s)" % [w_label, state.win_reason, state.win_tie_break])

	lines.append("Legend: # rock | O outflow | 1/2 field(owner) | B/! bund(stressed) | h<height> w<water> c<crop>")

	var header: String = "    "
	for c: int in range(state.width):
		header += "c%d       " % c
	lines.append(header)

	var next_rain: RainRound = state.rain_queue[0] if state.rain_queue.size() > 0 else null

	for r: int in range(state.grid_height):
		var row_str: String = "r%d: " % r
		for c: int in range(state.width):
			var idx: int = r * state.width + c
			var t_ch: String = "."
			if state.tile_type[idx] == SimTypes.TileType.ROCK:
				t_ch = "#"
			elif state.tile_type[idx] == SimTypes.TileType.FIELD:
				t_ch = "1" if state.tile_owner[idx] == 1 else "2"
			elif state.is_outflow[idx] == 1:
				t_ch = "O"
			elif state.is_bund(idx):
				t_ch = "!" if state.bund_pressure[idx] > 0 else "B"

			var h_val: int = int(state.tile_height[idx])
			var w_val: int = state.water[idx]
			var rain_val: int = next_rain.get_drop_at(idx) if next_rain != null else 0
			var cell: String = ""
			if state.tile_type[idx] == SimTypes.TileType.FIELD:
				cell = "%s:%d~%dc%d" % [t_ch, h_val, w_val, int(state.crop_stage[idx])]
			elif state.tile_type[idx] == SimTypes.TileType.ROCK:
				cell = "#:h%d" % h_val
			else:
				var r_tag: String = "+%d" % rain_val if rain_val > 0 else ""
				cell = "%s:%d~%d%s" % [t_ch, h_val, w_val, r_tag]
			row_str += "%-9s" % cell
		lines.append(row_str)

	if state.rain_queue.size() > 0:
		lines.append("Upcoming rain queue:")
		for q_i: int in range(state.rain_queue.size()):
			var rr: RainRound = state.rain_queue[q_i]
			var parts: Array[String] = []
			for entry: Dictionary in rr.drops:
				var t_idx: int = int(entry["tile_idx"])
				parts.append("(r%d,c%d)+%d" % [state.get_row(t_idx), state.get_col(t_idx), int(entry["amount"])])
			lines.append("  R+%d [total %d]: %s" % [q_i, rr.total_water(), ", ".join(parts)])

	return "\n".join(lines)
