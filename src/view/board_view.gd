class_name BoardView
extends Control
## Flat 2D hand-drawn survey-map board renderer with CVD-safe double encoding,
## marching-style stepped contours, preview overlays, and animated round FX.

signal tile_tapped(tile_idx: int)

var state: GameState = null
var balance: BalanceConfig = null
var show_height_numerals: bool = true
var selected_tile: int = -1
var queued_actions: Dictionary = {} # tile_idx -> ActionKind (DIG=-1 / RAISE=1)
var preview_mode: bool = false
var preview_base_water: PackedInt32Array = PackedInt32Array()
var preview_annotations: Dictionary = {} # {"erosion": PackedInt32Array, "bund_stress": PackedInt32Array, "bund_break": PackedInt32Array, "field_outcomes": Dictionary}
var rain_highlight_round: int = 0 # 0=subtle current-round dots, 0..2=highlight selected forecast round
var rain_highlight_active: bool = false
var tutorial_highlights: Array[int] = []

# Geometry cache
var board_origin: Vector2 = Vector2.ZERO
var tile_size: float = 120.0
var board_rect: Rect2 = Rect2()

# Animation FX state
var _pulse_t: float = 0.0
var _active_water_fx: Array[Dictionary] = [] # {from: Vector2, to: Vector2, t: float, dur: float, color: Color}
var _active_rings: Array[Dictionary] = [] # {pos: Vector2, t: float, dur: float, max_r: float, color: Color}
var _harvest_flash: Dictionary = {} # tile_idx -> remaining_sec
var _floating_texts: Array[Dictionary] = [] # {pos: Vector2, text: String, t: float, dur: float, color: Color}
var _shake_amp: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rng.seed = 9001
	set_process(true)


func set_state(p_state: GameState, p_balance: BalanceConfig = null) -> void:
	state = p_state
	if p_balance != null:
		balance = p_balance
	_recompute_layout()
	queue_redraw()


func set_queued_actions(actions: Array) -> void:
	queued_actions.clear()
	for a_v: Variant in actions:
		if a_v is PlayerAction:
			var a: PlayerAction = a_v
			queued_actions[a.tile_idx] = a.kind
	queue_redraw()


func set_selected_tile(idx: int) -> void:
	selected_tile = idx
	queue_redraw()


func set_show_height_numerals(flag: bool) -> void:
	show_height_numerals = flag
	queue_redraw()


func set_rain_highlight(round_offset: int, active: bool) -> void:
	rain_highlight_round = round_offset
	rain_highlight_active = active
	queue_redraw()


func set_tutorial_highlights(indices: Array[int]) -> void:
	tutorial_highlights = indices.duplicate()
	queue_redraw()


func set_preview_overlay(enabled: bool, base_water: PackedInt32Array = PackedInt32Array(), annotations: Dictionary = {}) -> void:
	preview_mode = enabled
	preview_base_water = base_water.duplicate()
	preview_annotations = annotations.duplicate(true)
	queue_redraw()


func clear_fx() -> void:
	_active_water_fx.clear()
	_active_rings.clear()
	_harvest_flash.clear()
	_floating_texts.clear()
	_shake_amp = 0.0
	_shake_offset = Vector2.ZERO
	queue_redraw()


func spawn_water_slide(from_idx: int, to_idx: int, dur: float = 0.14) -> void:
	if state == null:
		return
	var from_p: Vector2 = get_tile_center(from_idx)
	var to_p: Vector2 = get_tile_center(to_idx) if to_idx >= 0 else from_p + Vector2(0, tile_size * 0.48)
	_active_water_fx.append({
		"from": from_p,
		"to": to_p,
		"t": 0.0,
		"dur": maxf(0.05, dur),
		"color": SurveyPalette.WATER_SOLID,
	})
	queue_redraw()


func spawn_ring(tile_idx: int, color: Color, dur: float = 0.32, scale_mul: float = 0.56) -> void:
	if state == null or tile_idx < 0:
		return
	_active_rings.append({
		"pos": get_tile_center(tile_idx),
		"t": 0.0,
		"dur": maxf(0.08, dur),
		"max_r": tile_size * scale_mul,
		"color": color,
	})
	queue_redraw()


func spawn_floating_text(tile_idx: int, text: String, color: Color, dur: float = 0.65) -> void:
	if state == null or tile_idx < 0:
		return
	_floating_texts.append({
		"pos": get_tile_center(tile_idx),
		"text": text,
		"t": 0.0,
		"dur": maxf(0.2, dur),
		"color": color,
	})
	queue_redraw()


func trigger_harvest_flash(tile_idx: int, dur: float = 0.75) -> void:
	_harvest_flash[tile_idx] = dur
	spawn_ring(tile_idx, SurveyPalette.CROP_GOLD_BRIGHT, 0.55, 0.72)
	spawn_floating_text(tile_idx, "HARVEST★", SurveyPalette.CROP_DARK, 0.85)
	queue_redraw()


func trigger_shake(amp: float = 6.0) -> void:
	_shake_amp = maxf(_shake_amp, amp)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_recompute_layout()
		queue_redraw()


func _recompute_layout() -> void:
	if state == null:
		return
	var cols: int = maxi(1, state.width)
	var rows: int = maxi(1, state.grid_height)
	var pad_x: float = 36.0
	var pad_y: float = 30.0
	var avail_w: float = maxf(64.0, size.x - pad_x * 2.0)
	var avail_h: float = maxf(64.0, size.y - pad_y * 2.0)
	tile_size = floorf(minf(avail_w / float(cols), avail_h / float(rows)))
	var total_w: float = tile_size * float(cols)
	var total_h: float = tile_size * float(rows)
	board_origin = Vector2(
		floorf((size.x - total_w) * 0.5),
		floorf((size.y - total_h) * 0.5)
	)
	board_rect = Rect2(board_origin, Vector2(total_w, total_h))


func get_tile_rect(idx: int) -> Rect2:
	if state == null or idx < 0 or idx >= state.get_size():
		return Rect2()
	var rc: Vector2i = state.get_rc(idx)
	return Rect2(
		board_origin.x + float(rc.x) * tile_size,
		board_origin.y + float(rc.y) * tile_size,
		tile_size,
		tile_size
	)


func get_tile_global_rect(idx: int) -> Rect2:
	var local_r: Rect2 = get_tile_rect(idx)
	return Rect2(global_position + local_r.position, local_r.size)


func get_tile_center(idx: int) -> Vector2:
	var r: Rect2 = get_tile_rect(idx)
	return r.get_center()


func hit_test_tile(local_pos: Vector2) -> int:
	if state == null:
		return -1
	if not board_rect.has_point(local_pos):
		return -1
	var c: int = int(floorf((local_pos.x - board_origin.x) / tile_size))
	var r: int = int(floorf((local_pos.y - board_origin.y) / tile_size))
	if not state.is_in_bounds(r, c):
		return -1
	return state.get_idx(r, c)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var idx: int = hit_test_tile(mb.position)
			if idx >= 0:
				tile_tapped.emit(idx)
				accept_event()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			var idx: int = hit_test_tile(st.position)
			if idx >= 0:
				tile_tapped.emit(idx)
				accept_event()


func _process(delta: float) -> void:
	_pulse_t += delta
	var needs_redraw: bool = false

	# Pulse redraw for stressed bunds, tutorial hints, or harvest flashes
	if state != null:
		if not tutorial_highlights.is_empty():
			needs_redraw = true
		else:
			for p: int in state.bund_pressure:
				if p >= 1:
					needs_redraw = true
					break

	var i: int = _active_water_fx.size() - 1
	while i >= 0:
		var fx: Dictionary = _active_water_fx[i]
		fx["t"] = float(fx["t"]) + delta
		if float(fx["t"]) >= float(fx["dur"]):
			_active_water_fx.remove_at(i)
		needs_redraw = true
		i -= 1

	var r_i: int = _active_rings.size() - 1
	while r_i >= 0:
		var ring: Dictionary = _active_rings[r_i]
		ring["t"] = float(ring["t"]) + delta
		if float(ring["t"]) >= float(ring["dur"]):
			_active_rings.remove_at(r_i)
		needs_redraw = true
		r_i -= 1

	var f_i: int = _floating_texts.size() - 1
	while f_i >= 0:
		var ft: Dictionary = _floating_texts[f_i]
		ft["t"] = float(ft["t"]) + delta
		if float(ft["t"]) >= float(ft["dur"]):
			_floating_texts.remove_at(f_i)
		needs_redraw = true
		f_i -= 1

	var expired_flashes: Array[int] = []
	for k: Variant in _harvest_flash.keys():
		var rem: float = float(_harvest_flash[k]) - delta
		if rem <= 0.0:
			expired_flashes.append(int(k))
		else:
			_harvest_flash[k] = rem
		needs_redraw = true
	for k_exp: int in expired_flashes:
		_harvest_flash.erase(k_exp)

	if _shake_amp > 0.15:
		_shake_offset = Vector2(
			_rng.randf_range(-_shake_amp, _shake_amp),
			_rng.randf_range(-_shake_amp, _shake_amp)
		)
		_shake_amp = lerpf(_shake_amp, 0.0, minf(1.0, delta * 14.0))
		needs_redraw = true
	elif _shake_offset != Vector2.ZERO:
		_shake_amp = 0.0
		_shake_offset = Vector2.ZERO
		needs_redraw = true

	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	if state == null:
		return
	var font: Font = ThemeDB.fallback_font
	var origin: Vector2 = board_origin + _shake_offset
	var total_rect := Rect2(origin, board_rect.size)

	# Outer folio shadow & double-ruled map border frame
	draw_rect(Rect2(total_rect.position + Vector2(0, 6), total_rect.size), Color(0.17, 0.14, 0.11, 0.16), true)
	draw_rect(total_rect.grow(8.0), SurveyPalette.PAPER_PANEL, true)
	draw_rect(total_rect.grow(8.0), SurveyPalette.INK_SOFT, false, 3.0)
	draw_rect(total_rect.grow(2.0), SurveyPalette.INK, false, 2.0)

	var cols: int = state.width
	var rows: int = state.grid_height
	var n: int = cols * rows

	# 1. Elevation fills & soil texture ticks
	for idx: int in range(n):
		var rc: Vector2i = state.get_rc(idx)
		var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
		var h_val: int = int(state.tile_height[idx])
		draw_rect(rect, SurveyPalette.elev_color(h_val), true)
		# Subtle survey dot pattern on soil tiles
		if state.tile_type[idx] == SimTypes.TileType.SOIL and state.is_outflow[idx] == 0:
			var dot_col := Color(0.35, 0.29, 0.23, 0.10 + 0.03 * float(h_val))
			draw_circle(rect.position + Vector2(rect.size.x * 0.28, rect.size.y * 0.72), 1.6, dot_col)
			draw_circle(rect.position + Vector2(rect.size.x * 0.74, rect.size.y * 0.30), 1.4, dot_col)

	# 2. Stepped contour ink lines across whole terrain heightfield
	ContourRenderer.draw_contours(self, origin, tile_size, cols, rows, state.tile_height, state.tile_type)

	# 3. Subtle cell rule grid
	var grid_col := Color("#5A4B3C26")
	for r: int in range(1, rows):
		var gy: float = origin.y + r * tile_size
		draw_line(Vector2(origin.x, gy), Vector2(total_rect.end.x, gy), grid_col, 1.0)
	for c: int in range(1, cols):
		var gx: float = origin.x + c * tile_size
		draw_line(Vector2(gx, origin.y), Vector2(gx, total_rect.end.y), grid_col, 1.0)

	# 4. Special tile bases: Rock, Outflow, Field plots + crops
	for idx: int in range(n):
		var rc: Vector2i = state.get_rc(idx)
		var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
		var t_type: int = int(state.tile_type[idx])
		if t_type == SimTypes.TileType.ROCK:
			ContourRenderer.draw_rock_tile(self, rect)
		elif state.is_outflow[idx] == 1:
			ContourRenderer.draw_outflow_marker(self, rect, rc.y, rc.x, cols, rows)
		elif t_type == SimTypes.TileType.FIELD:
			_draw_field_tile(rect, idx, int(state.tile_owner[idx]), int(state.crop_stage[idx]), font)

	# 5. Water watercolor wash + wave lines + explicit integer depth badge
	for idx: int in range(n):
		var w_val: int = state.water[idx]
		if w_val <= 0:
			continue
		var rc: Vector2i = state.get_rc(idx)
		var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
		var is_ghost: bool = preview_mode and idx < preview_base_water.size() and w_val != preview_base_water[idx]
		_draw_water_overlay(rect, w_val, is_ghost, font)

	# 6. Structural bund borders & pulsing pressure cracks
	for idx: int in range(n):
		if state.is_bund(idx):
			var rc: Vector2i = state.get_rc(idx)
			var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
			ContourRenderer.draw_bund_overlay(self, rect, int(state.bund_pressure[idx]), _pulse_t, font)

	# 7. Corner survey elevation benchmark numerals (0..4) — crisp contrast on deep water & inside bund border
	if show_height_numerals:
		var h_fsize: int = maxi(13, int(round(tile_size * 0.165)))
		for idx: int in range(n):
			var rc: Vector2i = state.get_rc(idx)
			var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
			var h_val: int = int(state.tile_height[idx])
			var is_rock: bool = state.tile_type[idx] == SimTypes.TileType.ROCK
			var is_dark_water: bool = state.water[idx] >= 2
			var num_col: Color = SurveyPalette.PAPER_PANEL if (is_rock or is_dark_water) else Color("#2B241EC8")
			var pad: float = maxf(9.0, tile_size * 0.105)
			draw_string(font, Vector2(rect.position.x + pad, rect.position.y + pad + h_fsize * 0.78), str(h_val), HORIZONTAL_ALIGNMENT_LEFT, -1, h_fsize, num_col)

	# 7b. Crisp field ownership glyph badge rendered over water wash so floods never obscure P1/P2 ownership
	for idx: int in range(n):
		if state.tile_type[idx] == SimTypes.TileType.FIELD and state.water[idx] > 0:
			var rc: Vector2i = state.get_rc(idx)
			var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
			var plot := rect.grow(-maxf(4.0, rect.size.x * 0.05))
			var owner_id: int = int(state.tile_owner[idx])
			var p_col: Color = SurveyPalette.player_color(owner_id)
			var disc_r: float = maxf(11.0, plot.size.x * 0.12)
			var disc_c := Vector2(plot.end.x - disc_r - 5.0, plot.position.y + disc_r + 5.0)
			draw_circle(disc_c, disc_r, Color(0.97, 0.94, 0.89, 0.90))
			var gfsize: int = maxi(14, int(round(plot.size.x * 0.19)))
			draw_string(font, Vector2(disc_c.x - disc_r, disc_c.y + gfsize * 0.34), SurveyPalette.player_glyph(owner_id), HORIZONTAL_ALIGNMENT_CENTER, disc_r * 2.0, gfsize, p_col)

	# 8. Rain forecast indicators on main board
	_draw_rain_overlays(origin, font)

	# 9. Tutorial highlight frames
	if not tutorial_highlights.is_empty():
		var hp: float = 0.55 + 0.45 * sin(_pulse_t * 5.0)
		var h_col := Color(SurveyPalette.CROP_GOLD.r, SurveyPalette.CROP_GOLD.g, SurveyPalette.CROP_GOLD.b, hp)
		for idx: int in tutorial_highlights:
			if idx >= 0 and idx < n:
				var rc: Vector2i = state.get_rc(idx)
				var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size).grow(-3.0)
				ContourRenderer.draw_dashed_rect(self, rect, h_col, 4.5, 12.0, 7.0)

	# 10. Queued action stamps (▼ dig / ▲ raise)
	for q_idx_v: Variant in queued_actions.keys():
		var q_idx: int = int(q_idx_v)
		if q_idx >= 0 and q_idx < n:
			var kind: int = int(queued_actions[q_idx_v])
			var rc: Vector2i = state.get_rc(q_idx)
			var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
			_draw_action_stamp(rect, kind, font)

	# 11. Preview outcome annotations (-1 erosion, ! bund stress, -2! break, field outcome pills)
	if preview_mode and not preview_annotations.is_empty():
		_draw_preview_annotations(origin, font)

	# 12. Selected tile cursor frame
	if selected_tile >= 0 and selected_tile < n:
		var rc: Vector2i = state.get_rc(selected_tile)
		var s_rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size).grow(-2.0)
		draw_rect(s_rect, SurveyPalette.INK, false, 4.5)
		draw_rect(s_rect.grow(-4.0), SurveyPalette.PAPER_PANEL, false, 2.0)

	# 13. Live animated water drops, ripples, and floating callouts
	for fx: Dictionary in _active_water_fx:
		var u: float = clampf(float(fx["t"]) / float(fx["dur"]), 0.0, 1.0)
		var pos: Vector2 = (fx["from"] as Vector2).lerp(fx["to"] as Vector2, u) + _shake_offset
		var arc: float = sin(u * PI) * tile_size * 0.14
		var r_drop: float = maxf(6.0, tile_size * 0.12)
		draw_circle(pos - Vector2(0, arc), r_drop, SurveyPalette.WATER_SOLID)
		draw_circle(pos - Vector2(0, arc) - Vector2(r_drop * 0.28, r_drop * 0.28), r_drop * 0.34, SurveyPalette.WATER_WAVE)

	for ring: Dictionary in _active_rings:
		var ru: float = clampf(float(ring["t"]) / float(ring["dur"]), 0.0, 1.0)
		var r_col: Color = ring["color"]
		r_col.a *= (1.0 - ru)
		var rad: float = lerpf(tile_size * 0.12, float(ring["max_r"]), ru)
		draw_arc((ring["pos"] as Vector2) + _shake_offset, rad, 0.0, TAU, 24, r_col, maxf(2.0, (1.0 - ru) * 5.0), true)

	for ft: Dictionary in _floating_texts:
		var fu: float = clampf(float(ft["t"]) / float(ft["dur"]), 0.0, 1.0)
		var f_pos: Vector2 = (ft["pos"] as Vector2) + Vector2(0, -tile_size * 0.42 * fu) + _shake_offset
		var txt: String = str(ft["text"])
		var f_col: Color = ft["color"]
		f_col.a = 1.0 - smoothstep(0.65, 1.0, fu)
		var bg_c := Color(0.97, 0.94, 0.89, f_col.a * 0.92)
		var fsize: int = maxi(16, int(round(tile_size * 0.19)))
		var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 16.0
		var pill := Rect2(f_pos.x - tw * 0.5, f_pos.y - fsize * 0.95, tw, fsize + 10.0)
		draw_rect(pill, bg_c, true)
		draw_rect(pill, f_col, false, 2.0)
		draw_string(font, Vector2(pill.position.x, pill.position.y + fsize + 1.0), txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, fsize, f_col)

	# 14. Outer margin compass ticks & subtle coordinate lettering (clear of double-ruled frame)
	var tick_fsize: int = 16
	for c: int in range(cols):
		var tx: float = origin.x + (c + 0.5) * tile_size
		var label_c: String = char(65 + c) # A..H
		draw_string(font, Vector2(tx - 8, origin.y - 16), label_c, HORIZONTAL_ALIGNMENT_CENTER, 16, tick_fsize, SurveyPalette.INK_MUTED)
	for r: int in range(rows):
		var ty: float = origin.y + (r + 0.5) * tile_size + 5.0
		draw_string(font, Vector2(origin.x - 32, ty), str(r), HORIZONTAL_ALIGNMENT_RIGHT, 18, tick_fsize, SurveyPalette.INK_MUTED)


func _draw_field_tile(rect: Rect2, idx: int, owner_id: int, stage: int, font: Font) -> void:
	var pad: float = maxf(4.0, rect.size.x * 0.05)
	var plot := rect.grow(-pad)
	var p_col: Color = SurveyPalette.player_color(owner_id)
	var is_flashing: bool = _harvest_flash.has(idx)
	var bg_col: Color = Color("#F9E7A8") if is_flashing else SurveyPalette.player_light(owner_id).lerp(SurveyPalette.PAPER_PANEL, 0.35)
	draw_rect(plot, bg_col, true)

	# Plowed furrow lines
	var furrow_col := Color(SurveyPalette.MUD_FURROW.r, SurveyPalette.MUD_FURROW.g, SurveyPalette.MUD_FURROW.b, 0.38)
	for fy: float in [0.58, 0.72, 0.85]:
		var y_line: float = plot.position.y + plot.size.y * fy
		draw_line(Vector2(plot.position.x + plot.size.x * 0.14, y_line), Vector2(plot.end.x - plot.size.x * 0.14, y_line), furrow_col, 2.0)

	# Double-encoded player ownership border (P1 solid single, P2 double dashed)
	if owner_id == SimTypes.PlayerId.P1:
		draw_rect(plot, p_col, false, maxf(3.0, rect.size.x * 0.036))
	else:
		ContourRenderer.draw_dashed_rect(self, plot, p_col, maxf(2.6, rect.size.x * 0.03), 9.0, 5.0)
		draw_rect(plot.grow(-maxf(4.0, rect.size.x * 0.055)), Color(p_col.r, p_col.g, p_col.b, 0.72), false, 1.8)

	# Hand-drawn crop silhouette based on crop_stage (0..3+)
	var cx: float = plot.get_center().x
	var base_y: float = plot.position.y + plot.size.y * 0.74
	var s: float = plot.size.x
	if is_flashing or stage >= 3:
		# Golden-tipped panicles (harvest-ready / harvest flash)
		_draw_panicle(Vector2(cx - s * 0.14, base_y), s * 0.44, -0.18, SurveyPalette.CROP_GOLD)
		_draw_panicle(Vector2(cx, base_y), s * 0.52, 0.0, SurveyPalette.CROP_GOLD_BRIGHT)
		_draw_panicle(Vector2(cx + s * 0.14, base_y), s * 0.44, 0.18, SurveyPalette.CROP_GOLD)
	elif stage == 1:
		# Single sprout leaf
		draw_line(Vector2(cx, base_y), Vector2(cx, base_y - s * 0.24), SurveyPalette.CROP_DARK, 3.0, true)
		var leaf := PackedVector2Array([
			Vector2(cx, base_y - s * 0.18),
			Vector2(cx + s * 0.14, base_y - s * 0.30),
			Vector2(cx + s * 0.05, base_y - s * 0.10),
		])
		draw_colored_polygon(leaf, SurveyPalette.CROP_GREEN)
		var leaf_l := PackedVector2Array([
			Vector2(cx, base_y - s * 0.14),
			Vector2(cx - s * 0.11, base_y - s * 0.24),
			Vector2(cx - s * 0.04, base_y - s * 0.08),
		])
		draw_colored_polygon(leaf_l, SurveyPalette.CROP_GREEN.lightened(0.08))
	elif stage == 2:
		# Twin tall stalks with arched leaves
		for dx_mul: float in [-0.11, 0.11]:
			var sx: float = cx + s * dx_mul
			var lean: float = -s * 0.05 if dx_mul < 0.0 else s * 0.05
			draw_line(Vector2(sx, base_y), Vector2(sx + lean, base_y - s * 0.40), SurveyPalette.CROP_DARK, 3.2, true)
			var l1 := PackedVector2Array([
				Vector2(sx + lean * 0.55, base_y - s * 0.22),
				Vector2(sx + lean - s * 0.11, base_y - s * 0.34),
				Vector2(sx + lean * 0.3, base_y - s * 0.15),
			])
			draw_colored_polygon(l1, SurveyPalette.CROP_GREEN)
			var l2 := PackedVector2Array([
				Vector2(sx + lean * 0.7, base_y - s * 0.30),
				Vector2(sx + lean + s * 0.12, base_y - s * 0.44),
				Vector2(sx + lean * 0.45, base_y - s * 0.22),
			])
			draw_colored_polygon(l2, SurveyPalette.CROP_GREEN.lightened(0.1))

	# Player glyph badge top-right inside field plot
	var gfsize: int = maxi(14, int(round(s * 0.20)))
	draw_string(font, Vector2(plot.end.x - s * 0.26, plot.position.y + gfsize + 3.0), SurveyPalette.player_glyph(owner_id), HORIZONTAL_ALIGNMENT_CENTER, s * 0.24, gfsize, p_col)

	# Stage pips bottom-center (•, ••, •••)
	var max_pips: int = balance.stages_per_harvest if balance != null else 3
	var pip_r: float = maxf(3.0, s * 0.042)
	var pip_gap: float = pip_r * 3.0
	var pip_start_x: float = cx - pip_gap * float(max_pips - 1) * 0.5
	var pip_y: float = plot.end.y - pip_r - 6.0
	for k: int in range(max_pips):
		var pc := Vector2(pip_start_x + k * pip_gap, pip_y)
		if k < stage or is_flashing:
			draw_circle(pc, pip_r, SurveyPalette.CROP_GOLD if (stage >= max_pips or is_flashing) else SurveyPalette.CROP_DARK)
		else:
			draw_arc(pc, pip_r, 0.0, TAU, 12, Color("#5A4B3C88"), 1.6, true)


func _draw_panicle(base: Vector2, height: float, tilt: float, tip_col: Color) -> void:
	var dir := Vector2(sin(tilt), -cos(tilt))
	var top: Vector2 = base + dir * height
	var perp := Vector2(-dir.y, dir.x)
	draw_line(base, top, SurveyPalette.CROP_DARK, 3.0, true)
	draw_circle(top + dir * 2.0, 5.0, tip_col)
	draw_circle(top - dir * 8.0 + perp * 5.0, 4.0, tip_col)
	draw_circle(top - dir * 10.0 - perp * 5.0, 4.0, tip_col)


func _draw_water_overlay(rect: Rect2, amount: int, is_ghost: bool, font: Font) -> void:
	var pad: float = maxf(4.0, rect.size.x * 0.07)
	var w_rect := rect.grow(-pad)
	var wash: Color = SurveyPalette.water_wash(amount)
	if is_ghost:
		wash.a = minf(0.92, wash.a + 0.08)
	draw_rect(w_rect, wash, true)
	if is_ghost:
		ContourRenderer.draw_dashed_rect(self, w_rect, SurveyPalette.WATER_DEEP, 2.2, 7.0, 5.0)

	# Hand-drawn gentle watercolor ripple lines
	var wave_count: int = mini(3, amount)
	var s: float = w_rect.size.x
	for wk: int in range(wave_count):
		var wy: float = w_rect.position.y + w_rect.size.y * (0.28 + 0.22 * float(wk))
		var pts := PackedVector2Array()
		for seg: int in range(7):
			var u: float = float(seg) / 6.0
			var wx: float = w_rect.position.x + s * (0.12 + 0.76 * u)
			var dy: float = sin(u * PI * 2.0 + float(wk) * 1.4) * (s * 0.032)
			pts.append(Vector2(wx, wy + dy))
		draw_polyline(pts, SurveyPalette.WATER_WAVE, maxf(1.5, s * 0.024), true)

	# Explicit integer badge in bottom-right (or center-right) — never rely on hue alone!
	var flood_thresh: int = balance.field_flood_threshold if balance != null else 3
	var is_danger: bool = amount >= flood_thresh
	var badge_w: float = maxf(30.0, s * (0.48 if is_danger else 0.31))
	var badge_h: float = maxf(24.0, s * 0.27)
	var badge_rect := Rect2(w_rect.end.x - badge_w - 3.0, w_rect.end.y - badge_h - 3.0, badge_w, badge_h)
	var badge_bg: Color = SurveyPalette.DANGER_RED if is_danger else SurveyPalette.WATER_DEEP
	draw_rect(badge_rect, badge_bg, true)
	draw_rect(badge_rect, SurveyPalette.PAPER_PANEL, false, 1.8)
	var badge_txt: String = ("%d!" % amount) if is_danger else str(amount)
	var bfsize: int = maxi(14, int(round(s * 0.19)))
	draw_string(font, Vector2(badge_rect.position.x, badge_rect.position.y + badge_rect.size.y * 0.79), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, badge_rect.size.x, bfsize, SurveyPalette.PAPER_PANEL)


func _draw_rain_overlays(origin: Vector2, font: Font) -> void:
	if state == null or state.rain_queue.is_empty():
		return
	var target_round: int = clampi(rain_highlight_round, 0, state.rain_queue.size() - 1)
	if not rain_highlight_active and target_round != 0:
		return
	var rr: RainRound = state.rain_queue[target_round]
	var pulse: float = 0.65 + 0.35 * sin(_pulse_t * 4.2)
	for entry: Dictionary in rr.drops:
		var t_idx: int = int(entry["tile_idx"])
		var amt: int = int(entry["amount"])
		if amt <= 0 or t_idx < 0 or t_idx >= state.get_size():
			continue
		var rc: Vector2i = state.get_rc(t_idx)
		var rect := Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)
		var s: float = rect.size.x
		if rain_highlight_active:
			var hi_col := Color(SurveyPalette.WATER_SOLID.r, SurveyPalette.WATER_SOLID.g, SurveyPalette.WATER_SOLID.b, 0.36 * pulse)
			draw_rect(rect.grow(-4.0), hi_col, true)
			draw_rect(rect.grow(-4.0), SurveyPalette.WATER_DEEP, false, 3.0)
		# Small crisp rain droplet badge in top-right (offset left slightly if field owns corner)
		var pill_w: float = maxf(32.0, s * 0.36)
		var pill_h: float = maxf(21.0, s * 0.21)
		var is_field: bool = state.tile_type[t_idx] == SimTypes.TileType.FIELD
		var px: float = rect.end.x - pill_w - (s * 0.22 if is_field else 4.0)
		var py: float = rect.position.y + 4.0
		var pill := Rect2(px, py, pill_w, pill_h)
		var bg := Color("#EBF5F9F0") if rain_highlight_active else Color("#EBF5F9C8")
		draw_rect(pill, bg, true)
		draw_rect(pill, SurveyPalette.WATER_SOLID, false, 1.8 if rain_highlight_active else 1.3)
		var fsize: int = maxi(12, int(round(s * 0.145)))
		draw_string(font, Vector2(pill.position.x, pill.position.y + pill.size.y * 0.8), "+%d" % amt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, fsize, SurveyPalette.WATER_DEEP)


func _draw_action_stamp(rect: Rect2, kind: int, font: Font) -> void:
	var pad: float = maxf(5.0, rect.size.x * 0.06)
	var stamp_rect := rect.grow(-pad)
	var is_dig: bool = (kind == SimTypes.ActionKind.DIG)
	var stroke_col: Color = SurveyPalette.WATER_DEEP if is_dig else SurveyPalette.P1_COLOR
	var fill_col: Color = Color(0.16, 0.45, 0.61, 0.20) if is_dig else Color(0.78, 0.35, 0.20, 0.20)
	draw_rect(stamp_rect, fill_col, true)
	draw_rect(stamp_rect, stroke_col, false, 4.0)

	var label_txt: String = "▼ -1" if is_dig else "▲ +1"
	var pill_w: float = maxf(52.0, rect.size.x * 0.56)
	var pill_h: float = maxf(26.0, rect.size.x * 0.24)
	var pill := Rect2(rect.get_center().x - pill_w * 0.5, rect.get_center().y - pill_h * 0.5, pill_w, pill_h)
	draw_rect(pill, SurveyPalette.PAPER_PANEL, true)
	draw_rect(pill, stroke_col, false, 2.2)
	var fsize: int = maxi(14, int(round(rect.size.x * 0.18)))
	draw_string(font, Vector2(pill.position.x, pill.position.y + pill.size.y * 0.77), label_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, fsize, stroke_col)


func _draw_preview_annotations(origin: Vector2, font: Font) -> void:
	var eroded_list: Variant = preview_annotations.get("erosion", [])
	if eroded_list is Array or eroded_list is PackedInt32Array:
		for idx_v: Variant in eroded_list:
			var idx: int = int(idx_v)
			var rect := _rect_at(origin, idx)
			_draw_mini_pill(rect, Vector2(0.0, -0.22), "↓-1", SurveyPalette.DANGER_BG, SurveyPalette.DANGER_RED, font)

	var stressed_list: Variant = preview_annotations.get("bund_stress", [])
	if stressed_list is Array or stressed_list is PackedInt32Array:
		for idx_v: Variant in stressed_list:
			var idx: int = int(idx_v)
			var rect := _rect_at(origin, idx)
			_draw_mini_pill(rect, Vector2(0.0, -0.26), "! 1/2", SurveyPalette.AMBER_BG, SurveyPalette.AMBER_WARN, font)

	var broken_list: Variant = preview_annotations.get("bund_break", [])
	if broken_list is Array or broken_list is PackedInt32Array:
		for idx_v: Variant in broken_list:
			var idx: int = int(idx_v)
			var rect := _rect_at(origin, idx)
			_draw_mini_pill(rect, Vector2(0.0, -0.26), "BREAK-2", SurveyPalette.DANGER_BG, SurveyPalette.DANGER_RED, font)

	var outcomes: Variant = preview_annotations.get("field_outcomes", {})
	if outcomes is Dictionary:
		for k: Variant in (outcomes as Dictionary).keys():
			var idx: int = int(k)
			var tag: String = str((outcomes as Dictionary)[k])
			var rect := _rect_at(origin, idx)
			var bg: Color = SurveyPalette.PAPER_PANEL
			var fg: Color = SurveyPalette.INK
			if tag.contains("HARVEST"):
				bg = Color("#FFF2BE")
				fg = SurveyPalette.CROP_DARK
			elif tag.contains("FLOOD"):
				bg = SurveyPalette.DANGER_BG
				fg = SurveyPalette.DANGER_RED
			elif tag.contains("+1"):
				bg = Color("#E5F2DA")
				fg = SurveyPalette.CROP_DARK
			elif tag.contains("-1"):
				bg = SurveyPalette.AMBER_BG
				fg = SurveyPalette.BUND_COLOR
			_draw_mini_pill(rect, Vector2(0.0, 0.0), tag, bg, fg, font)


func _rect_at(origin: Vector2, idx: int) -> Rect2:
	var rc: Vector2i = state.get_rc(idx)
	return Rect2(origin.x + rc.x * tile_size, origin.y + rc.y * tile_size, tile_size, tile_size)


func _draw_mini_pill(rect: Rect2, offset_frac: Vector2, text: String, bg: Color, fg: Color, font: Font) -> void:
	var s: float = rect.size.x
	var fsize: int = maxi(12, int(round(s * (0.135 if text.length() > 5 else 0.16))))
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 12.0
	var th: float = float(fsize) + 8.0
	var c: Vector2 = rect.get_center() + offset_frac * s
	var pill := Rect2(c.x - tw * 0.5, c.y - th * 0.5, tw, th)
	draw_rect(pill, bg, true)
	draw_rect(pill, fg, false, 2.0)
	draw_string(font, Vector2(pill.position.x, pill.position.y + fsize + 2.0), text, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, fsize, fg)
