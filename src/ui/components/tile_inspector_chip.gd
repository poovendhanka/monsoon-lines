class_name TileInspectorChip
extends Control
## Compact frosted-glass read-only tile readout anchored above the bottom dock.
## Ensures every single tap on rocks, fields, water, spillways, or farmers responds
## with exact tactical data (Height, Water, Crop stage, Bund stress, Rain math).

var _panel: PanelContainer = null
var _mat: ShaderMaterial = null
var _icon: MinimalIcon = null
var _title_lbl: Label = null
var _detail_lbl: Label = null
var _math_lbl: Label = null
var _hide_timer: float = 0.0
var _active_tile: int = -1


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	var res: Dictionary = GlassTheme.make_glass_panel(Color(0.99, 0.985, 0.97, 0.88), GlassTheme.RADIUS_PILL, 28, 14)
	_panel = res["panel"]
	_mat = res["mat"]
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(res["content"] as MarginContainer).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 44
	_panel.offset_right = -44
	_panel.offset_top = -356
	_panel.offset_bottom = -246
	add_child(_panel)

	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	(res["content"] as MarginContainer).add_child(h)

	_icon = MinimalIcon.new()
	_icon.setup(MinimalIcon.Kind.CIRCLE, GlassTheme.ACCENT_P1, 36.0, 3.0)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_icon)

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_PRIMARY)
	v.add_child(_title_lbl)

	_detail_lbl = Label.new()
	_detail_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_lbl.add_theme_font_override("font", GlassTheme.ui_font(500))
	_detail_lbl.add_theme_font_size_override("font_size", 20)
	_detail_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	v.add_child(_detail_lbl)

	_math_lbl = Label.new()
	_math_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_math_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_math_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_math_lbl.add_theme_font_override("font", GlassTheme.ui_font(600))
	_math_lbl.add_theme_font_size_override("font_size", 20)
	_math_lbl.add_theme_color_override("font_color", GlassTheme.ACCENT_WATER)
	_math_lbl.visible = false
	h.add_child(_math_lbl)


func set_safe_bottom(safe_bot: float) -> void:
	if _panel != null:
		_panel.offset_top = -356.0 - safe_bot
		_panel.offset_bottom = -246.0 - safe_bot


func show_tile(state: GameState, tile_idx: int, current_player: int, rain_amt: int = 0, reason_note: String = "", duration: float = 3.6) -> void:
	if state == null or tile_idx < 0 or tile_idx >= state.get_size():
		hide_chip()
		return
	_active_tile = tile_idx
	var tt: int = int(state.tile_type[tile_idx])
	var h_val: int = int(state.tile_height[tile_idx])
	var w_val: int = int(state.water[tile_idx])
	var bp: int = int(state.bund_pressure[tile_idx])
	var owner: int = int(state.tile_owner[tile_idx])
	var c_stage: int = int(state.crop_stage[tile_idx])
	var is_outflow_tile: bool = (int(state.is_outflow[tile_idx]) == 1)

	var is_p1: bool = (state.get_farmer_pos(SimTypes.PlayerId.P1) == tile_idx)
	var is_p2: bool = (state.get_farmer_pos(SimTypes.PlayerId.P2) == tile_idx)

	var title: String = "Soil Terrace"
	var ic_kind: int = MinimalIcon.Kind.DIG
	var ic_col: Color = GlassTheme.SUN_INK_PRIMARY
	var parts: Array[String] = ["H %d" % h_val]

	if is_outflow_tile:
		title = "Spillway"
		ic_kind = MinimalIcon.Kind.SKIP
		ic_col = GlassTheme.ACCENT_WATER
		parts.append("Drains water off valley")
	else:
		match tt:
			SimTypes.TileType.ROCK:
				title = "Solid Rock"
				ic_kind = MinimalIcon.Kind.CLOSE
				ic_col = Color("#6B645C")
				parts = ["Blocks water & walking"]
			SimTypes.TileType.FIELD:
				var who: String = "Terracotta" if owner == SimTypes.PlayerId.P1 else ("Indigo" if owner == SimTypes.PlayerId.P2 else "Shared")
				title = "Rice Field · %s" % who
				ic_kind = MinimalIcon.Kind.DIAMOND if owner == SimTypes.PlayerId.P1 else MinimalIcon.Kind.CIRCLE
				ic_col = GlassTheme.ACCENT_P1 if owner == SimTypes.PlayerId.P1 else GlassTheme.ACCENT_P2
				parts.append("Crop %d/3" % c_stage)
				parts.append("Water %d" % w_val)
			_:
				parts.append("Water %d" % w_val)
				if bp > 0:
					parts.append("Cracked %d/2" % bp)
					title = "Stressed Bund"
					ic_col = Color("#C97B18")

	if is_p1 and is_p2:
		title = "Both Farmers"
		ic_kind = MinimalIcon.Kind.CIRCLE
	elif is_p1:
		title = "Your Farmer" if current_player == SimTypes.PlayerId.P1 else "Terracotta Farmer"
		ic_kind = MinimalIcon.Kind.DIAMOND
		ic_col = GlassTheme.ACCENT_P1
	elif is_p2:
		title = "Your Farmer" if current_player == SimTypes.PlayerId.P2 else "Indigo Farmer"
		ic_kind = MinimalIcon.Kind.CIRCLE
		ic_col = GlassTheme.ACCENT_P2

	if reason_note != "":
		parts.append(reason_note)

	_icon.setup(ic_kind, ic_col, 34.0, 3.0)
	_title_lbl.text = title
	_detail_lbl.text = " · ".join(parts)

	if rain_amt > 0 and tt != SimTypes.TileType.ROCK:
		var total_w: int = w_val + rain_amt
		if tt == SimTypes.TileType.FIELD and total_w >= 3:
			_math_lbl.text = "+%d rain → %d FLOOD" % [rain_amt, total_w]
			_math_lbl.add_theme_color_override("font_color", Color("#C43E2C"))
		else:
			_math_lbl.text = "+%d rain" % rain_amt
			_math_lbl.add_theme_color_override("font_color", GlassTheme.ACCENT_WATER)
		_math_lbl.visible = true
	else:
		_math_lbl.visible = false

	visible = true
	_hide_timer = duration
	_panel.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(_panel, "modulate:a", 1.0, 0.14)


func hide_chip() -> void:
	visible = false
	_active_tile = -1
	_hide_timer = 0.0


func _process(delta: float) -> void:
	if _hide_timer > 0.0:
		_hide_timer -= delta
		if _hide_timer <= 0.0:
			hide_chip()
