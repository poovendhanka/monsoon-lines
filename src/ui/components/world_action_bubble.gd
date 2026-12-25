class_name WorldActionBubble
extends Control
## Playful floating clay icon bubble anchored over the tapped adjacent 3D soil block.
## Zero jargon / zero coordinates — big tactile Step, Dig (Shovel), Raise (Mound), and Undo icons!

signal step_pressed(tile_idx: int)
signal dig_pressed(tile_idx: int)
signal raise_pressed(tile_idx: int)
signal clear_pressed(tile_idx: int)
signal close_pressed()

var tile_idx: int = -1
var _step_btn: Button = null
var _dig_btn: Button = null
var _raise_btn: Button = null
var _clear_btn: Button = null
var _panel: PanelContainer = null


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FBF5E8")
	sb.border_color = Color("#3A2E26")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(28)
	sb.shadow_color = Color(0.12, 0.08, 0.05, 0.28)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	_panel.add_child(hbox)

	_step_btn = _make_chip("→ Step", Color("#5F8D3E"), Color("#FFFFFF"), 126)
	_step_btn.pressed.connect(func() -> void: step_pressed.emit(tile_idx))
	hbox.add_child(_step_btn)

	_dig_btn = _make_chip("▼ Dig", Color("#2A7FA8"), Color("#FFFFFF"), 124)
	_dig_btn.pressed.connect(func() -> void: dig_pressed.emit(tile_idx))
	hbox.add_child(_dig_btn)

	_raise_btn = _make_chip("▲ Raise", Color("#C85A32"), Color("#FFFFFF"), 138)
	_raise_btn.pressed.connect(func() -> void: raise_pressed.emit(tile_idx))
	hbox.add_child(_raise_btn)

	_clear_btn = _make_chip("✕", Color("#E6DCC6"), Color("#3A2E26"), 66)
	_clear_btn.pressed.connect(func() -> void:
		if _clear_btn.get_meta("is_undo", false):
			clear_pressed.emit(tile_idx)
		else:
			close_pressed.emit()
	)
	hbox.add_child(_clear_btn)


func _make_chip(label_text: String, bg: Color, fg: Color, min_w: int) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = Vector2(min_w, 76)
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_disabled_color", Color("#7C7062"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(20)
	sb.border_color = Color("#2D241E")
	sb.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", sb)
	var sb_p: StyleBoxFlat = sb.duplicate()
	sb_p.bg_color = bg.darkened(0.12)
	b.add_theme_stylebox_override("pressed", sb_p)
	var sb_d: StyleBoxFlat = sb.duplicate()
	sb_d.bg_color = Color("#DDD3BD")
	b.add_theme_stylebox_override("disabled", sb_d)
	return b


func show_for_tile(
	p_tile_idx: int,
	screen_pos: Vector2,
	can_dig: bool,
	can_raise: bool,
	can_step: bool,
	has_existing_action: bool,
	viewport_size: Vector2
) -> void:
	tile_idx = p_tile_idx
	_step_btn.disabled = not can_step
	_dig_btn.disabled = not can_dig
	_raise_btn.disabled = not can_raise
	_clear_btn.set_meta("is_undo", has_existing_action)
	_clear_btn.text = "↺" if has_existing_action else "✕"
	visible = true

	var panel_sz := Vector2(500.0, 96.0)
	var x: float = clampf(screen_pos.x - panel_sz.x * 0.5, 20.0, maxf(20.0, viewport_size.x - panel_sz.x - 20.0))
	var y: float = clampf(screen_pos.y - 134.0, 224.0, maxf(224.0, viewport_size.y - 348.0))
	_panel.position = Vector2(x, y)
	_panel.pivot_offset = panel_sz * 0.5
	_panel.scale = Vector2(0.76, 0.76)
	var tw: Tween = create_tween()
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func hide_bubble() -> void:
	visible = false
	tile_idx = -1
