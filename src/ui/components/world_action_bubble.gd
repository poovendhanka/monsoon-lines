class_name WorldActionBubble
extends Control
## Thumb-friendly floating frosted-glass capsule anchored over the tapped adjacent tile.
## Enlarged 104px-tall Android buttons + 32px crisp icons + contextual disabled-tap feedback.

signal step_pressed(tile_idx: int)
signal dig_pressed(tile_idx: int)
signal raise_pressed(tile_idx: int)
signal clear_pressed(tile_idx: int)
signal close_pressed()
signal disabled_reason(msg: String)

var tile_idx: int = -1
var _step_btn: Button = null
var _dig_btn: Button = null
var _raise_btn: Button = null
var _clear_btn: Button = null
var _clear_icon: MinimalIcon = null
var _panel: PanelContainer = null
var _panel_mat: ShaderMaterial = null
var _caret: Control = null
var _meta_lbl: Label = null

var _step_enabled: bool = true
var _dig_enabled: bool = true
var _raise_enabled: bool = true
var _step_block_msg: String = "Can't step here"
var _dig_block_msg: String = "Can't dig here"
var _raise_block_msg: String = "Can't raise here"


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	var res: Dictionary = GlassTheme.make_glass_panel(Color(1.0, 0.992, 0.976, 0.84), GlassTheme.RADIUS_SHEET, 12, 12)
	_panel = res["panel"]
	_panel_mat = res["mat"]
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	(res["content"] as MarginContainer).add_child(vbox)

	_meta_lbl = Label.new()
	_meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meta_lbl.add_theme_font_override("font", GlassTheme.ui_font(600, 1))
	_meta_lbl.add_theme_font_size_override("font_size", 19)
	_meta_lbl.add_theme_color_override("font_color", GlassTheme.SUN_INK_SECONDARY)
	_meta_lbl.text = ""
	_meta_lbl.visible = false
	vbox.add_child(_meta_lbl)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(hbox)

	var s_d: Dictionary = GlassTheme.make_glass_button("Step", MinimalIcon.Kind.STEP, GlassTheme.ACCENT_STEP, Color("#FFFFFF"), 104, 24, GlassTheme.RADIUS_PILL, 600, 22)
	_step_btn = s_d["button"]
	_step_btn.custom_minimum_size = Vector2(162, 104)
	_step_btn.pressed.connect(func() -> void:
		if _step_enabled:
			step_pressed.emit(tile_idx)
		else:
			disabled_reason.emit(_step_block_msg)
	)
	hbox.add_child(_step_btn)

	var d_d: Dictionary = GlassTheme.make_glass_button("Dig", MinimalIcon.Kind.DIG, GlassTheme.ACCENT_WATER, Color("#FFFFFF"), 104, 24, GlassTheme.RADIUS_PILL, 600, 22)
	_dig_btn = d_d["button"]
	_dig_btn.custom_minimum_size = Vector2(154, 104)
	_dig_btn.pressed.connect(func() -> void:
		if _dig_enabled:
			dig_pressed.emit(tile_idx)
		else:
			disabled_reason.emit(_dig_block_msg)
	)
	hbox.add_child(_dig_btn)

	var r_d: Dictionary = GlassTheme.make_glass_button("Raise", MinimalIcon.Kind.RAISE, GlassTheme.ACCENT_P1, Color("#FFFFFF"), 104, 24, GlassTheme.RADIUS_PILL, 600, 22)
	_raise_btn = r_d["button"]
	_raise_btn.custom_minimum_size = Vector2(170, 104)
	_raise_btn.pressed.connect(func() -> void:
		if _raise_enabled:
			raise_pressed.emit(tile_idx)
		else:
			disabled_reason.emit(_raise_block_msg)
	)
	hbox.add_child(_raise_btn)

	var c_d: Dictionary = GlassTheme.make_glass_button("", MinimalIcon.Kind.CLOSE, Color(1.0, 1.0, 1.0, 0.56), GlassTheme.SUN_INK_PRIMARY, 104, 28, GlassTheme.RADIUS_PILL, 600, 16)
	_clear_btn = c_d["button"]
	_clear_icon = c_d["icon"]
	_clear_btn.custom_minimum_size = Vector2(104, 104)
	_clear_btn.pressed.connect(func() -> void:
		if _clear_btn.get_meta("is_undo", false):
			clear_pressed.emit(tile_idx)
		else:
			close_pressed.emit()
	)
	hbox.add_child(_clear_btn)

	_caret = _CaretTriangle.new()
	_caret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caret.custom_minimum_size = Vector2(30, 15)
	_caret.size = Vector2(30, 15)
	add_child(_caret)


func get_button_center_screen(action_name: String) -> Vector2:
	var target: Button = null
	match action_name.to_upper():
		"STEP", "MOVE":
			target = _step_btn
		"DIG":
			target = _dig_btn
		"RAISE":
			target = _raise_btn
		"CLEAR", "CLOSE":
			target = _clear_btn
	if target == null or not is_instance_valid(target):
		return Vector2(-1000.0, -1000.0)
	return target.global_position + target.size * 0.5


func show_for_tile(
	p_tile_idx: int,
	screen_pos: Vector2,
	can_dig: bool,
	can_raise: bool,
	can_step: bool,
	has_existing_action: bool,
	viewport_size: Vector2,
	safe_top: float = 0.0,
	safe_bottom: float = 0.0,
	meta_text: String = "",
	p_step_block: String = "Can't step here",
	p_dig_block: String = "Can't dig here",
	p_raise_block: String = "Can't raise here"
) -> void:
	tile_idx = p_tile_idx
	_step_enabled = can_step
	_dig_enabled = can_dig
	_raise_enabled = can_raise
	_step_block_msg = p_step_block
	_dig_block_msg = p_dig_block
	_raise_block_msg = p_raise_block

	# Keep buttons clickable (not disabled=true) so tapping them explains WHY they're locked!
	_set_btn_visual(_step_btn, can_step)
	_set_btn_visual(_dig_btn, can_dig)
	_set_btn_visual(_raise_btn, can_raise)
	_clear_btn.set_meta("is_undo", has_existing_action)
	if _clear_icon != null:
		_clear_icon.setup(MinimalIcon.Kind.UNDO if has_existing_action else MinimalIcon.Kind.CLOSE, GlassTheme.SUN_INK_PRIMARY, 32.0, 3.0)

	if meta_text != "":
		_meta_lbl.text = meta_text
		_meta_lbl.visible = true
	else:
		_meta_lbl.visible = false

	visible = true

	var extra_h: float = 32.0 if meta_text != "" else 0.0
	var panel_sz := Vector2(662.0, 128.0 + extra_h)
	_panel.size = panel_sz
	var min_x: float = 20.0
	var max_x: float = maxf(min_x, viewport_size.x - panel_sz.x - 20.0)
	var min_y: float = 284.0 + safe_top
	var max_y: float = maxf(min_y, viewport_size.y - 400.0 - safe_bottom)
	var anchor_pos: Vector2 = screen_pos if screen_pos.x > -500.0 else viewport_size * 0.5
	var x: float = clampf(anchor_pos.x - panel_sz.x * 0.5, min_x, max_x)
	var y: float = clampf(anchor_pos.y - panel_sz.y - 46.0, min_y, max_y)
	_panel.position = Vector2(x, y)
	if _caret != null:
		_caret.visible = (screen_pos.x > -500.0)
		_caret.position = Vector2(clampf(anchor_pos.x - 15.0, x + 36.0, x + panel_sz.x - 66.0), y + panel_sz.y - 2.0)

	_panel.pivot_offset = panel_sz * 0.5
	_panel.scale = Vector2(0.88, 0.88)
	_panel.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)


func _set_btn_visual(b: Button, enabled: bool) -> void:
	b.disabled = false
	b.modulate.a = 1.0 if enabled else 0.36


func hide_bubble() -> void:
	visible = false
	tile_idx = -1


class _CaretTriangle extends Control:
	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x * 0.5, size.y)])
		draw_colored_polygon(pts, Color(1.0, 0.992, 0.976, 0.82))
