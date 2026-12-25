class_name TerrainGrid3D
extends Node3D
## Stepped low-poly terracotta diorama blocks, paddy basins, rock peaks,
## outflow spillways, structural bund collars, and animated amber crack fissures.

const EARTH_SHADER: Shader = preload("res://src/view3d/shaders/earth_block.gdshader")

var _width: int = 8
var _height: int = 10
var _tile_roots: Array[Node3D] = []
var _block_meshes: Array[MeshInstance3D] = []
var _cap_meshes: Array[MeshInstance3D] = []
var _bund_collars: Array[MeshInstance3D] = []
var _crack_nodes: Array[Node3D] = []
var _decor_nodes: Array[Node3D] = []
var _soil_mats: Array[ShaderMaterial] = []
var _cur_heights: PackedByteArray = PackedByteArray()
var _cur_display_y: PackedFloat32Array = PackedFloat32Array()
var _target_display_y: PackedFloat32Array = PackedFloat32Array()
var _wobble_timers: PackedFloat32Array = PackedFloat32Array()
var _stress_flags: PackedByteArray = PackedByteArray()

var _unit_box: BoxMesh = null
var _p1_field_mat: StandardMaterial3D = null
var _p2_field_mat: StandardMaterial3D = null
var _p1_trim_mat: StandardMaterial3D = null
var _p2_trim_mat: StandardMaterial3D = null
var _rock_mat: StandardMaterial3D = null
var _rock_cap_mat: StandardMaterial3D = null
var _outflow_mat: StandardMaterial3D = null
var _outflow_arrow_mat: StandardMaterial3D = null
var _bund_mat: StandardMaterial3D = null
var _crack_mat: StandardMaterial3D = null
var _lip_mat: StandardMaterial3D = null
var _time_acc: float = 0.0


func _ready() -> void:
	_init_shared_resources()


func _init_shared_resources() -> void:
	if _unit_box != null:
		return
	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3(1.0, 1.0, 1.0)

	_p1_field_mat = _make_mat(Color("#7C9E4F"), 0.85)
	_p2_field_mat = _make_mat(Color("#698C4E"), 0.85)
	_p1_trim_mat = _make_mat(Color("#C85A32"), 0.72) # Terracotta P1
	_p2_trim_mat = _make_mat(Color("#4A3F7A"), 0.72) # Deep Plum-Indigo P2
	_rock_mat = _make_mat(Color("#6A635C"), 0.92)
	_rock_cap_mat = _make_mat(Color("#9A9389"), 0.90)
	_outflow_mat = _make_mat(Color("#416375"), 0.70)
	_outflow_arrow_mat = _make_mat(Color("#D8F0F8"), 0.35, true)
	_bund_mat = _make_mat(Color("#B8502C"), 0.78)
	_crack_mat = _make_mat(Color("#F6AE2D"), 0.30, true)
	_lip_mat = _make_mat(Color("#86A255"), 0.88)


func _make_mat(c: Color, rough: float, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emissive:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.65
	return m


func build_from_state(state: GameState) -> void:
	_init_shared_resources()
	for child: Node in get_children():
		child.queue_free()
	_tile_roots.clear()
	_block_meshes.clear()
	_cap_meshes.clear()
	_bund_collars.clear()
	_crack_nodes.clear()
	_decor_nodes.clear()
	_soil_mats.clear()

	_width = state.width
	_height = state.grid_height
	var n: int = _width * _height
	_cur_heights = state.tile_height.duplicate()
	_cur_display_y.resize(n)
	_target_display_y.resize(n)
	_wobble_timers.resize(n)
	_wobble_timers.fill(0.0)
	_stress_flags.resize(n)
	_stress_flags.fill(0)

	var block_w: float = DioramaMetrics.TILE_SIZE - DioramaMetrics.TILE_GAP
	var soil_top_palette: Array[Color] = [
		Color("#D6AD7E"), # h=0 warm sand-loam
		Color("#CC9668"), # h=1 pale terracotta
		Color("#C08253"), # h=2 warm terracotta
		Color("#AE6E43"), # h=3 rich sienna
		Color("#985B38"), # h=4 deep ridge umber
	]

	for i: int in range(n):
		var xz: Vector2 = DioramaMetrics.idx_to_world_xz(i, _width, _height)
		var h_val: int = int(state.tile_height[i])
		var top_y: float = DioramaMetrics.tile_top_y(h_val)
		_cur_display_y[i] = top_y
		_target_display_y[i] = top_y

		var root := Node3D.new()
		root.position = Vector3(xz.x, 0.0, xz.y)
		add_child(root)
		_tile_roots.append(root)

		var block := MeshInstance3D.new()
		block.mesh = _unit_box
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var smat := ShaderMaterial.new()
		smat.shader = EARTH_SHADER
		var col_i: int = clampi(h_val, 0, 4)
		smat.set_shader_parameter("top_color", soil_top_palette[col_i])
		smat.set_shader_parameter("side_color", Color("#9B6240"))
		smat.set_shader_parameter("band_color", Color("#6E412A"))
		block.material_override = smat
		root.add_child(block)
		_block_meshes.append(block)
		_soil_mats.append(smat)

		var cap := MeshInstance3D.new()
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cap)
		_cap_meshes.append(cap)

		var collar := MeshInstance3D.new()
		var c_box := BoxMesh.new()
		c_box.size = Vector3(block_w + 0.03, 0.14, block_w + 0.03)
		collar.mesh = c_box
		collar.material_override = _bund_mat
		collar.visible = false
		collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(collar)
		_bund_collars.append(collar)

		var crack := _create_crack_node(block_w)
		crack.visible = false
		root.add_child(crack)
		_crack_nodes.append(crack)

		var decor := Node3D.new()
		root.add_child(decor)
		_decor_nodes.append(decor)

		_populate_tile_decor(i, state, decor, cap, block_w)
		_apply_block_height_visual(i, top_y, block_w)
		_update_tile_state_visual(i, state)


func _create_crack_node(block_w: float) -> Node3D:
	var n := Node3D.new()
	var zig1 := MeshInstance3D.new()
	var b1 := BoxMesh.new()
	b1.size = Vector3(0.56, 0.045, 0.08)
	zig1.mesh = b1
	zig1.material_override = _crack_mat
	zig1.rotation_degrees = Vector3(0.0, 28.0, 0.0)
	zig1.position = Vector3(-0.08, 0.025, -0.05)
	n.add_child(zig1)

	var zig2 := MeshInstance3D.new()
	var b2 := BoxMesh.new()
	b2.size = Vector3(0.46, 0.045, 0.08)
	zig2.mesh = b2
	zig2.material_override = _crack_mat
	zig2.rotation_degrees = Vector3(0.0, -34.0, 0.0)
	zig2.position = Vector3(0.12, 0.025, 0.10)
	n.add_child(zig2)

	# Glowing warning edge strips on side walls so crack reads from any yaw!
	var rim := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(block_w + 0.05, 0.05, block_w + 0.05)
	rim.mesh = rb
	rim.material_override = _crack_mat
	rim.position = Vector3(0.0, -0.09, 0.0)
	n.add_child(rim)
	return n


func _populate_tile_decor(idx: int, state: GameState, decor: Node3D, cap: MeshInstance3D, block_w: float) -> void:
	for ch: Node in decor.get_children():
		ch.queue_free()
	var t_type: int = int(state.tile_type[idx])
	var owner: int = int(state.tile_owner[idx])

	if t_type == SimTypes.TileType.FIELD:
		var cap_box := BoxMesh.new()
		cap_box.size = Vector3(block_w * 0.90, 0.055, block_w * 0.90)
		cap.mesh = cap_box
		cap.material_override = _p1_field_mat if owner == SimTypes.PlayerId.P1 else _p2_field_mat
		cap.visible = true
		_build_field_border(decor, owner, block_w)
	elif t_type == SimTypes.TileType.ROCK:
		cap.visible = false
		_build_rock_peak(decor, idx)
	elif state.is_outflow[idx] == 1:
		var out_box := BoxMesh.new()
		out_box.size = Vector3(block_w * 0.92, 0.04, block_w * 0.92)
		cap.mesh = out_box
		cap.material_override = _outflow_mat
		cap.visible = true
		_build_outflow_chevron(decor, idx, state.grid_height)
	else:
		# Subtle grassy lip patch on flat soil terraces for playful warmth!
		var lip_box := BoxMesh.new()
		lip_box.size = Vector3(block_w * 0.94, 0.032, block_w * 0.94)
		cap.mesh = lip_box
		cap.material_override = _lip_mat
		cap.visible = (int(state.tile_height[idx]) <= 1)


func _build_field_border(decor: Node3D, owner: int, block_w: float) -> void:
	var trim_mat: StandardMaterial3D = _p1_trim_mat if owner == SimTypes.PlayerId.P1 else _p2_trim_mat
	var half: float = block_w * 0.46
	var h_bar: float = 0.095
	var thick: float = 0.075
	# Four bamboo / clay rim walls
	var sides: Array[Vector3] = [
		Vector3(0.0, h_bar * 0.5, -half),
		Vector3(0.0, h_bar * 0.5, half),
		Vector3(-half, h_bar * 0.5, 0.0),
		Vector3(half, h_bar * 0.5, 0.0),
	]
	var sizes: Array[Vector3] = [
		Vector3(block_w * 0.96, h_bar, thick),
		Vector3(block_w * 0.96, h_bar, thick),
		Vector3(thick, h_bar, block_w * 0.96),
		Vector3(thick, h_bar, block_w * 0.96),
	]
	for si: int in range(4):
		var wall := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = sizes[si]
		wall.mesh = bm
		wall.material_override = trim_mat
		wall.position = sides[si]
		decor.add_child(wall)

	# Colorblind-safe identity posts: P1 diamond badge corner vs P2 double round posts!
	if owner == SimTypes.PlayerId.P1:
		var badge := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.18, 0.07, 0.18)
		badge.mesh = bm
		badge.rotation_degrees = Vector3(0.0, 45.0, 0.0)
		badge.position = Vector3(half - 0.12, h_bar + 0.02, half - 0.12)
		badge.material_override = trim_mat
		decor.add_child(badge)
	else:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.075
		cyl.bottom_radius = 0.075
		cyl.height = 0.16
		for px: float in [-half, half]:
			for pz: float in [-half, half]:
				var post := MeshInstance3D.new()
				post.mesh = cyl
				post.position = Vector3(px, 0.10, pz)
				post.material_override = trim_mat
				decor.add_child(post)


func _build_rock_peak(decor: Node3D, idx: int) -> void:
	var main_peak := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.08
	cone.bottom_radius = 0.42
	cone.height = 0.72
	cone.radial_segments = 6
	main_peak.mesh = cone
	main_peak.position = Vector3(0.0, 0.34, 0.0)
	main_peak.rotation_degrees = Vector3(0.0, float((idx * 37) % 60), 0.0)
	main_peak.material_override = _rock_mat
	main_peak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	decor.add_child(main_peak)

	var cap := MeshInstance3D.new()
	var c2 := CylinderMesh.new()
	c2.top_radius = 0.04
	c2.bottom_radius = 0.21
	c2.height = 0.24
	c2.radial_segments = 6
	cap.mesh = c2
	cap.position = Vector3(0.0, 0.62, 0.0)
	cap.rotation_degrees = main_peak.rotation_degrees
	cap.material_override = _rock_cap_mat
	decor.add_child(cap)

	var shoulder := MeshInstance3D.new()
	var s_mesh := CylinderMesh.new()
	s_mesh.top_radius = 0.06
	s_mesh.bottom_radius = 0.26
	s_mesh.height = 0.42
	s_mesh.radial_segments = 5
	shoulder.mesh = s_mesh
	shoulder.position = Vector3(0.20, 0.19, 0.14)
	shoulder.material_override = _rock_mat
	decor.add_child(shoulder)


func _build_outflow_chevron(decor: Node3D, idx: int, grid_h: int) -> void:
	var r: int = idx / _width
	var rot_y: float = 0.0 if r >= grid_h / 2 else 180.0
	var arrow := Node3D.new()
	arrow.rotation_degrees = Vector3(0.0, rot_y, 0.0)
	arrow.position = Vector3(0.0, 0.05, 0.0)
	decor.add_child(arrow)

	var head := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = 0.0
	prism.bottom_radius = 0.24
	prism.height = 0.26
	prism.radial_segments = 3
	head.mesh = prism
	head.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	head.scale = Vector3(1.0, 1.0, 0.25)
	head.position = Vector3(0.0, 0.02, 0.12)
	head.material_override = _outflow_arrow_mat
	arrow.add_child(head)

	var shaft := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.04, 0.26)
	shaft.mesh = bm
	shaft.position = Vector3(0.0, 0.02, -0.10)
	shaft.material_override = _outflow_arrow_mat
	arrow.add_child(shaft)


func sync_state(state: GameState, instant: bool = false) -> void:
	if _tile_roots.size() != state.get_size():
		build_from_state(state)
		return
	var block_w: float = DioramaMetrics.TILE_SIZE - DioramaMetrics.TILE_GAP
	for i: int in range(state.get_size()):
		var h_val: int = int(state.tile_height[i])
		var top_y: float = DioramaMetrics.tile_top_y(h_val)
		_cur_heights[i] = h_val
		_target_display_y[i] = top_y
		if instant:
			_cur_display_y[i] = top_y
			_apply_block_height_visual(i, top_y, block_w)
		_update_tile_state_visual(i, state)


func trigger_wobble(idx: int) -> void:
	if idx >= 0 and idx < _wobble_timers.size():
		_wobble_timers[idx] = 0.34


func set_tile_height_anim(idx: int, new_h: int) -> void:
	if idx < 0 or idx >= _target_display_y.size():
		return
	_cur_heights[idx] = clampi(new_h, 0, 4)
	_target_display_y[idx] = DioramaMetrics.tile_top_y(int(_cur_heights[idx]))
	# Update soil tint smoothly.
	var soil_top_palette: Array[Color] = [
		Color("#D6AD7E"), Color("#CC9668"), Color("#C08253"), Color("#AE6E43"), Color("#985B38")
	]
	_soil_mats[idx].set_shader_parameter("top_color", soil_top_palette[clampi(new_h, 0, 4)])


func _update_tile_state_visual(idx: int, state: GameState) -> void:
	var h_val: int = int(state.tile_height[idx])
	var soil_top_palette: Array[Color] = [
		Color("#D6AD7E"), Color("#CC9668"), Color("#C08253"), Color("#AE6E43"), Color("#985B38")
	]
	if idx < _soil_mats.size():
		_soil_mats[idx].set_shader_parameter("top_color", soil_top_palette[clampi(h_val, 0, 4)])
		var wet: float = 0.0
		if state.water[idx] > 0:
			wet = clampf(float(state.water[idx]) * 0.45, 0.0, 1.0)
		_soil_mats[idx].set_shader_parameter("wetness", wet)

	if idx < _cap_meshes.size() and state.tile_type[idx] == SimTypes.TileType.SOIL and state.is_outflow[idx] == 0:
		_cap_meshes[idx].visible = (h_val <= 1 and state.water[idx] == 0)

	var is_b: bool = state.is_bund(idx)
	if idx < _bund_collars.size():
		_bund_collars[idx].visible = is_b
	var stressed: bool = is_b and int(state.bund_pressure[idx]) > 0
	if idx < _stress_flags.size():
		_stress_flags[idx] = 1 if stressed else 0
	if idx < _crack_nodes.size():
		_crack_nodes[idx].visible = stressed


func _apply_block_height_visual(idx: int, top_y: float, block_w: float) -> void:
	var total_h: float = maxf(0.14, top_y - DioramaMetrics.BASE_FLOOR_Y)
	var block: MeshInstance3D = _block_meshes[idx]
	block.scale = Vector3(block_w, total_h, block_w)
	block.position = Vector3(0.0, DioramaMetrics.BASE_FLOOR_Y + total_h * 0.5, 0.0)
	_cap_meshes[idx].position = Vector3(0.0, top_y + 0.015, 0.0)
	_bund_collars[idx].position = Vector3(0.0, top_y - 0.06, 0.0)
	_crack_nodes[idx].position = Vector3(0.0, top_y, 0.0)
	_decor_nodes[idx].position = Vector3(0.0, top_y, 0.0)


func _process(delta: float) -> void:
	_time_acc += delta
	var block_w: float = DioramaMetrics.TILE_SIZE - DioramaMetrics.TILE_GAP
	var n: int = _tile_roots.size()
	var k: float = 1.0 - exp(-12.0 * delta)

	for i: int in range(n):
		if absf(_cur_display_y[i] - _target_display_y[i]) > 0.002:
			_cur_display_y[i] = lerpf(_cur_display_y[i], _target_display_y[i], k)
			_apply_block_height_visual(i, _cur_display_y[i], block_w)

		var base_xz: Vector2 = DioramaMetrics.idx_to_world_xz(i, _width, _height)
		var ox: float = 0.0
		if _wobble_timers[i] > 0.0:
			_wobble_timers[i] = maxf(0.0, _wobble_timers[i] - delta)
			ox = sin(_wobble_timers[i] * 55.0) * 0.06 * (_wobble_timers[i] / 0.34)
		elif _stress_flags[i] == 1:
			# Subtle periodic shudder on cracked bunds so danger reads without words!
			var pulse: float = sin(_time_acc * 3.8 + float(i) * 1.1)
			if pulse > 0.85:
				ox = sin(_time_acc * 48.0) * 0.018
		_tile_roots[i].position = Vector3(base_xz.x + ox, 0.0, base_xz.y)
