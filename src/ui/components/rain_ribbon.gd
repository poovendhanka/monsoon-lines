class_name RainRibbon
extends HBoxContainer
## 3-round rain forecast ribbon displaying mini 8x10 survey thumbnails for R_now, R+1, R+2.
## Tapping a thumbnail toggles highlighting that round's raindrops on the main BoardView.

signal round_selected(round_offset: int, highlight_active: bool)

var _selected_offset: int = 0
var _highlight_active: bool = false
var _cards: Array[RainCard] = []


class RainCard:
	extends Control
	signal card_pressed(offset: int)

	var offset: int = 0
	var state: GameState = null
	var rain_round: RainRound = null
	var round_num: int = 1
	var is_selected: bool = false
	var is_highlighting: bool = false

	func _init(p_offset: int) -> void:
		offset = p_offset
		custom_minimum_size = Vector2(0, 126)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				card_pressed.emit(offset)
				accept_event()
		elif event is InputEventScreenTouch:
			var st: InputEventScreenTouch = event
			if st.pressed:
				card_pressed.emit(offset)
				accept_event()

	func _draw() -> void:
		var bg: Color = Color("#E5F1F6") if is_highlighting else (SurveyPalette.PAPER_PANEL if is_selected else SurveyPalette.PAPER_BG.lightened(0.03))
		var border: Color = SurveyPalette.WATER_DEEP if is_highlighting else (SurveyPalette.INK_SOFT if is_selected else SurveyPalette.PAPER_EDGE)
		var bw: float = 3.0 if (is_selected or is_highlighting) else 2.0
		draw_rect(Rect2(Vector2.ZERO, size), bg, true)
		draw_rect(Rect2(Vector2.ZERO, size), border, false, bw)

		var font: Font = ThemeDB.fallback_font
		var header: String = ("NOW · R%d" % round_num) if offset == 0 else ("+%d · R%d" % [offset, round_num])
		var total_w: int = rain_round.total_water() if rain_round != null else 0
		draw_string(font, Vector2(12, 26), header, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 19, SurveyPalette.INK if offset == 0 else SurveyPalette.INK_SOFT)
		draw_string(font, Vector2(12, 50), "%d drop" % total_w if total_w == 1 else "%d drops" % total_w, HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.56, 17, SurveyPalette.WATER_DEEP)
		if is_highlighting:
			draw_string(font, Vector2(12, 76), "ON MAP", HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.52, 15, SurveyPalette.WATER_SOLID)
		elif offset == 0:
			draw_string(font, Vector2(12, 76), "Tap to pin", HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.52, 14, SurveyPalette.INK_MUTED)
		else:
			draw_string(font, Vector2(12, 76), "Tap preview", HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.52, 14, SurveyPalette.INK_MUTED)

		# Mini 8x10 rain map thumbnail on right side
		var grid_w: int = state.width if state != null else 8
		var grid_h: int = state.grid_height if state != null else 10
		var box_h: float = size.y - 16.0
		var cs: float = floorf(minf((size.x * 0.42) / float(grid_w), box_h / float(grid_h)))
		var mw: float = cs * float(grid_w)
		var mh: float = cs * float(grid_h)
		var ox: float = size.x - mw - 12.0
		var oy: float = floorf((size.y - mh) * 0.5)
		draw_rect(Rect2(ox, oy, mw, mh), SurveyPalette.PAPER_BG, true)
		if state != null:
			for r: int in range(grid_h):
				for c: int in range(grid_w):
					var idx: int = r * grid_w + c
					var t: int = int(state.tile_type[idx])
					var cell := Rect2(ox + c * cs, oy + r * cs, cs, cs)
					if t == SimTypes.TileType.ROCK:
						draw_rect(cell, SurveyPalette.ROCK_BASE, true)
					elif t == SimTypes.TileType.FIELD:
						draw_rect(cell, SurveyPalette.player_color(int(state.tile_owner[idx])).lerp(SurveyPalette.CROP_GREEN, 0.35), true)
		if rain_round != null:
			for entry: Dictionary in rain_round.drops:
				var idx: int = int(entry["tile_idx"])
				var amt: int = int(entry["amount"])
				if amt <= 0 or state == null or idx < 0 or idx >= state.get_size():
					continue
				var rc: Vector2i = state.get_rc(idx)
				var center := Vector2(ox + (rc.x + 0.5) * cs, oy + (rc.y + 0.5) * cs)
				var rad: float = clampf(cs * (0.34 + 0.14 * float(mini(amt, 3))), 2.5, cs * 0.68)
				draw_circle(center, rad, SurveyPalette.WATER_DEEP if amt >= 3 else SurveyPalette.WATER_SOLID)
				if amt >= 2:
					draw_circle(center, rad * 0.35, SurveyPalette.PAPER_PANEL)
		draw_rect(Rect2(ox, oy, mw, mh), SurveyPalette.INK_SOFT, false, 1.4)


func _init() -> void:
	add_theme_constant_override("separation", 10)
	for i: int in range(3):
		var card := RainCard.new(i)
		card.card_pressed.connect(_on_card_pressed)
		add_child(card)
		_cards.append(card)


func update_from_state(state: GameState) -> void:
	for i: int in range(_cards.size()):
		var c: RainCard = _cards[i]
		c.state = state
		c.round_num = (state.round_index + i) if state != null else (1 + i)
		if state != null and i < state.rain_queue.size():
			c.rain_round = state.rain_queue[i]
		else:
			c.rain_round = null
		c.is_selected = (i == _selected_offset)
		c.is_highlighting = (_highlight_active and i == _selected_offset)
		c.queue_redraw()


func clear_highlight() -> void:
	_highlight_active = false
	_selected_offset = 0
	for i: int in range(_cards.size()):
		_cards[i].is_selected = (i == 0)
		_cards[i].is_highlighting = false
		_cards[i].queue_redraw()


func _on_card_pressed(offset: int) -> void:
	if _highlight_active and _selected_offset == offset:
		_highlight_active = false
		_selected_offset = 0
	else:
		_selected_offset = offset
		_highlight_active = true
	for i: int in range(_cards.size()):
		_cards[i].is_selected = (i == _selected_offset)
		_cards[i].is_highlighting = (_highlight_active and i == _selected_offset)
		_cards[i].queue_redraw()
	round_selected.emit(_selected_offset, _highlight_active)
