class_name TileActionPopover
extends PanelContainer
## Inline anchored popover for DIG (-1), CANCEL, RAISE (+1), or non-soil explanation tooltip.

signal action_chosen(tile_idx: int, kind: int)
signal cancel_chosen(tile_idx: int)
signal dismissed()

var tile_idx: int = -1
var _title_lbl: Label = null
var _meta_lbl: Label = null
var _dig_btn: Button = null
var _cancel_btn: Button = null
var _raise_btn: Button = null
var _buttons_row: HBoxContainer = null
var _info_lbl: Label = null
var _header_close_btn: Button = null


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", SurveyPalette.make_panel_style(SurveyPalette.PAPER_PANEL, SurveyPalette.INK, 3, 14, 14, 12))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	vbox.add_child(hdr)

	_title_lbl = SurveyUI.make_label("Tile", 24, SurveyPalette.INK)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	_meta_lbl = SurveyUI.make_label("", 22, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_RIGHT)
	hdr.add_child(_meta_lbl)

	_header_close_btn = SurveyUI.make_button("✕", SurveyPalette.PAPER_BG, SurveyPalette.INK_SOFT, SurveyPalette.INK_SOFT, 22, 52.0)
	_header_close_btn.custom_minimum_size = Vector2(56, 52)
	_header_close_btn.visible = false
	_header_close_btn.pressed.connect(func() -> void: dismissed.emit())
	hdr.add_child(_header_close_btn)

	_buttons_row = HBoxContainer.new()
	_buttons_row.add_theme_constant_override("separation", 10)
	vbox.add_child(_buttons_row)

	_dig_btn = SurveyUI.make_button("▼ DIG −1", Color("#E3EFF4"), SurveyPalette.WATER_DEEP, SurveyPalette.WATER_DEEP, 24, 96.0)
	_dig_btn.custom_minimum_size = Vector2(150, 96)
	_dig_btn.pressed.connect(func() -> void:
		if tile_idx >= 0:
			action_chosen.emit(tile_idx, SimTypes.ActionKind.DIG)
	)
	_buttons_row.add_child(_dig_btn)

	_cancel_btn = SurveyUI.make_button("✕", SurveyPalette.PAPER_BG, SurveyPalette.INK_SOFT, SurveyPalette.INK_SOFT, 26, 96.0)
	_cancel_btn.custom_minimum_size = Vector2(96, 96)
	_cancel_btn.tooltip_text = "Clear or close"
	_cancel_btn.pressed.connect(func() -> void:
		if tile_idx >= 0:
			cancel_chosen.emit(tile_idx)
		else:
			dismissed.emit()
	)
	_buttons_row.add_child(_cancel_btn)

	_raise_btn = SurveyUI.make_button("▲ RAISE +1", SurveyPalette.P1_LIGHT, SurveyPalette.P1_DARK, SurveyPalette.P1_COLOR, 24, 96.0)
	_raise_btn.custom_minimum_size = Vector2(156, 96)
	_raise_btn.pressed.connect(func() -> void:
		if tile_idx >= 0:
			action_chosen.emit(tile_idx, SimTypes.ActionKind.RAISE)
	)
	_buttons_row.add_child(_raise_btn)

	_info_lbl = SurveyUI.make_label("", 22, SurveyPalette.INK_SOFT, HORIZONTAL_ALIGNMENT_CENTER, true)
	_info_lbl.visible = false
	vbox.add_child(_info_lbl)


func show_for_tile(
	p_tile_idx: int,
	state: GameState,
	balance: BalanceConfig,
	existing_action: int, # 0=none, -1=DIG, 1=RAISE
	actions_remaining: int,
	anchor_rect_in_parent: Rect2,
	parent_size: Vector2
) -> void:
	tile_idx = p_tile_idx
	if state == null or tile_idx < 0 or tile_idx >= state.get_size():
		hide_popover()
		return

	var rc: Vector2i = state.get_rc(tile_idx)
	var coord_str: String = "%s%d" % [char(65 + rc.x), rc.y]
	var h_val: int = int(state.tile_height[tile_idx])
	var w_val: int = state.water[tile_idx]
	var t_type: int = int(state.tile_type[tile_idx])
	var is_bund: bool = state.is_bund(tile_idx)
	var bp: int = int(state.bund_pressure[tile_idx])

	_title_lbl.text = "%s · %s" % [coord_str, _tile_label(state, tile_idx)]
	var meta_parts: Array[String] = ["h=%d" % h_val]
	if w_val > 0:
		meta_parts.append("w=%d" % w_val)
	if is_bund:
		meta_parts.append("bund %d/2" % bp if bp > 0 else "bund")
	_meta_lbl.text = " · ".join(meta_parts)

	if t_type == SimTypes.TileType.SOIL:
		_header_close_btn.visible = false
		_buttons_row.visible = true
		var can_add_new: bool = (existing_action != 0 or actions_remaining > 0)
		var dig_clamped: bool = (h_val <= balance.min_height)
		var raise_clamped: bool = (h_val >= balance.max_height)

		_dig_btn.disabled = (not can_add_new) or dig_clamped
		_dig_btn.text = "▼ DIG (min 0)" if dig_clamped else ("▼ DIG ✓" if existing_action == SimTypes.ActionKind.DIG else "▼ DIG −1")

		_raise_btn.disabled = (not can_add_new) or raise_clamped
		_raise_btn.text = "▲ RAISE (max 4)" if raise_clamped else ("▲ RAISE ✓" if existing_action == SimTypes.ActionKind.RAISE else "▲ RAISE +1")

		_cancel_btn.text = "UNDO" if existing_action != 0 else "CLOSE"
		_cancel_btn.disabled = false

		if not can_add_new:
			_info_lbl.visible = true
			_info_lbl.text = "All moves queued — tap a stamped tile to change or press Undo."
		elif state.is_outflow[tile_idx] == 1:
			_info_lbl.visible = true
			_info_lbl.text = "Outflow sluice: water at surface ≥ 2 drains off the valley."
		elif is_bund and bp >= 1:
			_info_lbl.visible = true
			_info_lbl.text = "Stressed bund (1/2)! Raise won't clear crack — drain adjacent 3+ water."
		else:
			_info_lbl.visible = false
	else:
		_header_close_btn.visible = true
		_buttons_row.visible = false
		_info_lbl.visible = true
		if t_type == SimTypes.TileType.ROCK:
			_info_lbl.text = "Rock ridge — immutable terrain. Blocks water and cannot be dug or raised."
		else:
			var owner_id: int = int(state.tile_owner[tile_idx])
			var cs: int = int(state.crop_stage[tile_idx])
			_info_lbl.text = "%s %s paddy (stage %d/%d) — fields cannot be terraformed or eroded. Ideal water: 1–2." % [
				SurveyPalette.player_glyph(owner_id),
				SurveyPalette.player_label(owner_id),
				cs,
				balance.stages_per_harvest,
			]

	visible = true
	reset_size()
	var pop_size: Vector2 = get_combined_minimum_size()
	var target_x: float = anchor_rect_in_parent.get_center().x - pop_size.x * 0.5
	target_x = clampf(target_x, 18.0, maxf(18.0, parent_size.x - pop_size.x - 18.0))
	var above_y: float = anchor_rect_in_parent.position.y - pop_size.y - 14.0
	var below_y: float = anchor_rect_in_parent.end.y + 14.0
	var min_top_y: float = maxf(290.0, parent_size.y * 0.175)
	var target_y: float = above_y if above_y >= min_top_y else below_y
	target_y = clampf(target_y, min_top_y, maxf(min_top_y, parent_size.y - pop_size.y - 170.0))
	position = Vector2(floorf(target_x), floorf(target_y))


func hide_popover() -> void:
	tile_idx = -1
	visible = false


static func _tile_label(state: GameState, idx: int) -> String:
	var t: int = int(state.tile_type[idx])
	if t == SimTypes.TileType.ROCK:
		return "ROCK"
	if t == SimTypes.TileType.FIELD:
		return "FIELD"
	if state.is_outflow[idx] == 1:
		return "OUTFLOW"
	if state.is_bund(idx):
		return "BUND"
	return "SOIL"
