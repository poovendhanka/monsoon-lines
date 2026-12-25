class_name TerrainGrid3D
extends Node3D
## Stepped low-poly terracotta diorama blocks with status-driven shaders,
## lashed bamboo paddy rails, irregular mossy boulder outcrops, carved stone
## outflow weirs, bamboo-pegged bund collars, and etched/shuddering cracks.

const EARTH_SHADER: Shader = preload("res://src/view3d/shaders/earth_block.gdshader")
const FIELD_SHADER: Shader = preload("res://src/view3d/shaders/field_pad.gdshader")
const ROCK_SHADER: Shader = preload("res://src/view3d/shaders/rock_stone.gdshader")

var _width: int = 8
var _height: int = 10
var _tile_roots: Array[Node3D] = []
var _block_meshes: Array[MeshInstance3D] = []
var _cap_meshes: Array[MeshInstance3D] = []
var _bund_collars: Array[Node3D] = []
var _crack_nodes: Array[Node3D] = []
var _decor_nodes: Array[Node3D] = []
var _soil_mats: Array[ShaderMaterial] = []
var _field_mats: Dictionary = {} # tile_idx -> ShaderMaterial
var _rock_mats: Dictionary = {} # tile_idx -> ShaderMaterial
var _cur_heights: PackedByteArray = PackedByteArray()
var _cur_display_y: PackedFloat32Array = PackedFloat32Array()
var _target_display_y: PackedFloat32Array = PackedFloat32Array()
var _wobble_timers: PackedFloat32Array = PackedFloat32Array()
var _stress_flags: PackedByteArray = PackedByteArray()

var _unit_box: BoxMesh = null
var _p1_trim_mat: StandardMaterial3D = null
var _p2_trim_mat: StandardMaterial3D = null
var _twine_mat: StandardMaterial3D = null
var _outflow_mat: StandardMaterial3D = null
var _outflow_arrow_mat: StandardMaterial3D = null
var _bund_mat: StandardMaterial3D = null
var _peg_mat: StandardMaterial3D = null
var _crack_mat: StandardMaterial3D = null
var _pebble_mat: StandardMaterial3D = null
var _tuft_mat: StandardMaterial3D = null
var _boulder_meshes: Array[ArrayMesh] = []
var _time_acc: float = 0.0


func _ready() -> void:
	_init_shared_resources()


func _init_shared_resources() -> void:
	if _unit_box != null:
		return
	_unit_box = BoxMesh.new()
	_unit_box.size = Vector3(1.0, 1.0, 1.0)

	_p1_trim_mat = _make_mat(Color("#C85A32"), 0.72) # Terracotta P1
	_p2_trim_mat = _make_mat(Color("#4A3F7A"), 0.72) # Deep Plum-Indigo P2
	_twine_mat = _make_mat(Color("#DBC392"), 0.90)
	_outflow_mat = _make_mat(Color("#456575"), 0.62)
	_outflow_arrow_mat = _make_mat(Color("#E3F5FC"), 0.28, true, 0.55)
	_bund_mat = _make_mat(Color("#A84E2D"), 0.84)
	_peg_mat = _make_mat(Color("#8E693E"), 0.86)
	_crack_mat = _make_mat(Color("#F6AE2D"), 0.32, true, 0.52)
	_pebble_mat = _make_mat(Color("#8C7D6B"), 0.92)
	_tuft_mat = _make_mat(Color("#699344"), 0.84)

	# Pre-generate 3 seeded sculpted low-poly boulder cluster meshes (shared across map!).
	for v: int in range(3):
		_boulder_meshes.append(_generate_boulder_mesh(v + 1))


func _make_mat(c: Color, rough: float, emissive: bool = false, e_mul: float = 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if emissive:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = e_mul
	return m


## Irregular displaced low-poly boulder mesh — far more organic than plain cones!
func _generate_boulder_mesh(seed_val: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 0.34
	sphere.height = 0.56
	sphere.radial_segments = 7
	sphere.rings = 4
	var arrays: Array = sphere.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in range(verts.size()):
		var v: Vector3 = verts[i]
		var n: float = sin(v.x * 9.3 + float(seed_val) * 2.1) * cos(v.z * 8.7 - float(seed_val) * 1.4) + sin(v.y * 7.1 + float(seed_val)) * 0.45
		var scale_f: float = 0.88 + n * 0.16
		var vy: float = maxf(-0.04, v.y * scale_f * 1.15 + 0.18)
		# Slight flat top plateau for mossy boulder character
		if vy > 0.42:
			vy = lerpf(vy, 0.42, 0.42)
		verts[i] = Vector3(v.x * scale_f * 1.08, vy, v.z * scale_f * 1.02)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	return st.commit()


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
	_field_mats.clear()
	_rock_mats.clear()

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
		smat.set_shader_parameter("side_color", Color("#9B6240"))
		smat.set_shader_parameter("band_color", Color("#6B3F28"))
		smat.set_shader_parameter("tile_seed", float(i) * 1.37)
		block.material_override = smat
		root.add_child(block)
		_block_meshes.append(block)
		_soil_mats.append(smat)

		var cap := MeshInstance3D.new()
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cap)
		_cap_meshes.append(cap)

		var collar := _create_bund_collar(block_w)
		collar.visible = false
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


func _create_bund_collar(block_w: float) -> Node3D:
	var n := Node3D.new()
	var skirt := MeshInstance3D.new()
	var c_box := BoxMesh.new()
	c_box.size = Vector3(block_w + 0.03, 0.13, block_w + 0.03)
	skirt.mesh = c_box
	skirt.material_override = _bund_mat
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(skirt)

	# Mini bamboo retaining stakes driven around the packed-earth embankment rim.
	var peg_m := CylinderMesh.new()
	peg_m.top_radius = 0.022
	peg_m.bottom_radius = 0.025
	peg_m.height = 0.22
	peg_m.radial_segments = 5
	var off: float = block_w * 0.49
	var stake_pts: Array[Vector3] = [
		Vector3(-0.22, 0.04, off), Vector3(0.22, 0.04, off),
		Vector3(-0.22, 0.04, -off), Vector3(0.22, 0.04, -off),
		Vector3(off, 0.04, -0.22), Vector3(off, 0.04, 0.22),
		Vector3(-off, 0.04, -0.22), Vector3(-off, 0.04, 0.22),
	]
	for si: int in range(stake_pts.size()):
		var peg := MeshInstance3D.new()
		peg.mesh = peg_m
		peg.material_override = _peg_mat
		peg.position = stake_pts[si]
		peg.rotation_degrees = Vector3(0.0, 0.0, float((si % 3) - 1) * 4.0)
		n.add_child(peg)
	return n


func _create_crack_node(block_w: float) -> Node3D:
	var n := Node3D.new()
	# Subtle thin amber hairline rim accent + tilted warning wedge on stressed bund edges
	# (primary jagged crack pattern is etched directly inside earth_block.gdshader!).
	var rim := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(block_w + 0.04, 0.028, block_w + 0.04)
	rim.mesh = rb
	rim.material_override = _crack_mat
	rim.position = Vector3(0.0, -0.02, 0.0)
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
		var fmat := ShaderMaterial.new()
		fmat.shader = FIELD_SHADER
		fmat.set_shader_parameter("base_color", Color("#729E46") if owner == SimTypes.PlayerId.P1 else Color("#5F8D48"))
		fmat.set_shader_parameter("tile_seed", float(idx) * 2.13)
		cap.material_override = fmat
		cap.visible = true
		_field_mats[idx] = fmat
		_build_bamboo_field_border(decor, owner, block_w)
	elif t_type == SimTypes.TileType.ROCK:
		cap.visible = false
		_build_boulder_outcrop(decor, idx)
	elif state.is_outflow[idx] == 1:
		var out_box := BoxMesh.new()
		out_box.size = Vector3(block_w * 0.92, 0.045, block_w * 0.92)
		cap.mesh = out_box
		cap.material_override = _outflow_mat
		cap.visible = true
		_build_outflow_sluice(decor, idx, state.grid_height, block_w)
	else:
		cap.visible = false
		# Sparse natural pebbles & micro grass tufts for grounded miniature life!
		var h_val: int = int(state.tile_height[idx])
		if (idx * 17) % 5 == 0:
			var p := MeshInstance3D.new()
			var pm := SphereMesh.new()
			pm.radius = 0.055
			pm.height = 0.06
			pm.radial_segments = 5
			pm.rings = 3
			p.mesh = pm
			p.material_override = _pebble_mat
			var ox: float = (float((idx * 13) % 7) - 3.0) * 0.095
			var oz: float = (float((idx * 29) % 7) - 3.0) * 0.095
			p.position = Vector3(ox, 0.015, oz)
			decor.add_child(p)
		if h_val <= 1 and (idx * 11) % 3 == 0:
			var blade := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.025, 0.11, 0.025)
			blade.mesh = bm
			blade.material_override = _tuft_mat
			var gx: float = -0.30 if (idx % 2 == 0) else 0.30
			var gz: float = -0.28 if ((idx / 2) % 2 == 0) else 0.28
			blade.position = Vector3(gx, 0.05, gz)
			blade.rotation_degrees = Vector3(12.0, float(idx * 41), -10.0)
			decor.add_child(blade)


func _build_bamboo_field_border(decor: Node3D, owner: int, block_w: float) -> void:
	var trim_mat: StandardMaterial3D = _p1_trim_mat if owner == SimTypes.PlayerId.P1 else _p2_trim_mat
	var half: float = block_w * 0.455
	var rail_m := CylinderMesh.new()
	rail_m.top_radius = 0.036
	rail_m.bottom_radius = 0.036
	rail_m.height = block_w * 0.94
	rail_m.radial_segments = 7

	# Four round lashed bamboo perimeter rails.
	var rail_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 0.068, -half), "rot": Vector3(0.0, 0.0, 90.0)},
		{"pos": Vector3(0.0, 0.068, half), "rot": Vector3(0.0, 0.0, 90.0)},
		{"pos": Vector3(-half, 0.068, 0.0), "rot": Vector3(90.0, 0.0, 0.0)},
		{"pos": Vector3(half, 0.068, 0.0), "rot": Vector3(90.0, 0.0, 0.0)},
	]
	for rs: Dictionary in rail_specs:
		var rail := MeshInstance3D.new()
		rail.mesh = rail_m
		rail.material_override = trim_mat
		rail.position = rs["pos"]
		rail.rotation_degrees = rs["rot"]
		decor.add_child(rail)

	# Corner posts with twine collar lashings.
	var post_m := CylinderMesh.new()
	post_m.top_radius = 0.048
	post_m.bottom_radius = 0.052
	post_m.height = 0.16 if owner == SimTypes.PlayerId.P2 else 0.13
	post_m.radial_segments = 7
	var tie_m := TorusMesh.new()
	tie_m.inner_radius = 0.038
	tie_m.outer_radius = 0.058
	tie_m.rings = 8
	tie_m.ring_segments = 5

	for px: float in [-half, half]:
		for pz: float in [-half, half]:
			var post := MeshInstance3D.new()
			post.mesh = post_m
			post.material_override = trim_mat
			post.position = Vector3(px, post_m.height * 0.5, pz)
			decor.add_child(post)

			var tie := MeshInstance3D.new()
			tie.mesh = tie_m
			tie.material_override = _twine_mat
			tie.position = Vector3(px, 0.072, pz)
			decor.add_child(tie)

	# Colorblind-safe ownership emblems:
	#   P1 Terracotta: raised diamond corner plaques.
	#   P2 Indigo: double round finial caps.
	if owner == SimTypes.PlayerId.P1:
		var dm := BoxMesh.new()
		dm.size = Vector3(0.16, 0.055, 0.16)
		for pt: Vector3 in [Vector3(half - 0.10, 0.135, half - 0.10), Vector3(-half + 0.10, 0.135, -half + 0.10)]:
			var badge := MeshInstance3D.new()
			badge.mesh = dm
			badge.rotation_degrees = Vector3(0.0, 45.0, 0.0)
			badge.position = pt
			badge.material_override = trim_mat
			decor.add_child(badge)
	else:
		var cap_m := SphereMesh.new()
		cap_m.radius = 0.068
		cap_m.height = 0.12
		cap_m.radial_segments = 8
		cap_m.rings = 4
		for px: float in [-half, half]:
			for pz: float in [-half, half]:
				var finial := MeshInstance3D.new()
				finial.mesh = cap_m
				finial.position = Vector3(px, 0.175, pz)
				finial.material_override = trim_mat
				decor.add_child(finial)


func _build_boulder_outcrop(decor: Node3D, idx: int) -> void:
	var rmat := ShaderMaterial.new()
	rmat.shader = ROCK_SHADER
	rmat.set_shader_parameter("wetness", 0.0)
	_rock_mats[idx] = rmat

	var main := MeshInstance3D.new()
	main.mesh = _boulder_meshes[idx % _boulder_meshes.size()]
	main.material_override = rmat
	main.rotation_degrees = Vector3(0.0, float((idx * 53) % 360), 0.0)
	main.position = Vector3(-0.04, 0.0, -0.02)
	main.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	decor.add_child(main)

	var sub := MeshInstance3D.new()
	sub.mesh = _boulder_meshes[(idx + 1) % _boulder_meshes.size()]
	sub.material_override = rmat
	sub.scale = Vector3(0.58, 0.62, 0.56)
	sub.rotation_degrees = Vector3(8.0, float((idx * 97) % 360), -6.0)
	sub.position = Vector3(0.22, -0.02, 0.18)
	sub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	decor.add_child(sub)

	var crumb := MeshInstance3D.new()
	crumb.mesh = _boulder_meshes[(idx + 2) % _boulder_meshes.size()]
	crumb.material_override = rmat
	crumb.scale = Vector3(0.32, 0.28, 0.30)
	crumb.position = Vector3(-0.24, -0.02, 0.24)
	decor.add_child(crumb)


func _build_outflow_sluice(decor: Node3D, idx: int, grid_h: int, block_w: float) -> void:
	var r: int = idx / _width
	var rot_y: float = 0.0 if r >= grid_h / 2 else 180.0
	var group := Node3D.new()
	group.rotation_degrees = Vector3(0.0, rot_y, 0.0)
	group.position = Vector3(0.0, 0.04, 0.0)
	decor.add_child(group)

	# Carved stone side cheeks framing the spillway weir.
	var cheek_m := BoxMesh.new()
	cheek_m.size = Vector3(0.11, 0.12, block_w * 0.88)
	var stone_mat := _make_mat(Color("#7C7A72"), 0.84)
	for sx: float in [-0.36, 0.36]:
		var cheek := MeshInstance3D.new()
		cheek.mesh = cheek_m
		cheek.material_override = stone_mat
		cheek.position = Vector3(sx, 0.04, 0.0)
		group.add_child(cheek)

	# Crisp directional drainage arrow inlay.
	var head := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = 0.0
	prism.bottom_radius = 0.22
	prism.height = 0.24
	prism.radial_segments = 3
	head.mesh = prism
	head.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	head.scale = Vector3(1.0, 1.0, 0.22)
	head.position = Vector3(0.0, 0.025, 0.13)
	head.material_override = _outflow_arrow_mat
	group.add_child(head)

	var shaft := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.036, 0.24)
	shaft.mesh = bm
	shaft.position = Vector3(0.0, 0.025, -0.09)
	shaft.material_override = _outflow_arrow_mat
	group.add_child(shaft)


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
	var col_i: int = clampi(new_h, 0, TileStatusMapper.SOIL_TOP_PALETTE.size() - 1)
	_soil_mats[idx].set_shader_parameter("top_color", TileStatusMapper.SOIL_TOP_PALETTE[col_i])


func _update_tile_state_visual(idx: int, state: GameState) -> void:
	var p: Dictionary = TileStatusMapper.compute_tile_params(idx, state)
	if idx < _soil_mats.size():
		var sm: ShaderMaterial = _soil_mats[idx]
		sm.set_shader_parameter("top_color", p["top_color"])
		sm.set_shader_parameter("wetness", float(p["wetness"]))
		sm.set_shader_parameter("seepage", float(p["seepage"]))
		sm.set_shader_parameter("erosion_depth", float(p["erosion_depth"]))
		sm.set_shader_parameter("bund_amount", float(p["bund_amount"]))
		sm.set_shader_parameter("crack_amount", float(p["crack_amount"]))
		sm.set_shader_parameter("grass_lip", float(p["grass_lip"]))

	if _field_mats.has(idx):
		var fm: ShaderMaterial = _field_mats[idx]
		fm.set_shader_parameter("field_wet", float(p["field_wet"]))
		fm.set_shader_parameter("field_drought", float(p["field_drought"]))
		fm.set_shader_parameter("field_flood", float(p["field_flood"]))
		fm.set_shader_parameter("field_tilled", float(p["field_tilled"]))

	if _rock_mats.has(idx):
		var rm: ShaderMaterial = _rock_mats[idx]
		rm.set_shader_parameter("wetness", float(p["seepage"]))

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
	_bund_collars[idx].position = Vector3(0.0, top_y - 0.082, 0.0)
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
			ox = sin(_wobble_timers[i] * 55.0) * 0.055 * (_wobble_timers[i] / 0.34)
		elif _stress_flags[i] == 1:
			var pulse: float = sin(_time_acc * 3.8 + float(i) * 1.1)
			if pulse > 0.85:
				ox = sin(_time_acc * 48.0) * 0.016
		_tile_roots[i].position = Vector3(base_xz.x + ox, 0.0, base_xz.y)
