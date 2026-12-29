class_name WaterLayer3D
extends Node3D
## Translucent cerulean/deep-indigo water columns using water_ripple.gdshader,
## flowing stream arcs, splash rings, and sculpted cumulus rain forecast clouds
## with teardrop indicators and subtle ground target rings.

const WATER_SHADER: Shader = preload("res://src/view3d/shaders/water_ripple.gdshader")

var _width: int = 8
var _height: int = 10
var _water_meshes: Array[MeshInstance3D] = []
var _water_mats: Array[ShaderMaterial] = []
var _cur_h: PackedFloat32Array = PackedFloat32Array()
var _target_h: PackedFloat32Array = PackedFloat32Array()
var _base_y: PackedFloat32Array = PackedFloat32Array()
var _fx_root: Node3D = null
var _forecast_root: Node3D = null
var _storm_intensity: float = 0.0
var _water_box: BoxMesh = null
var _teardrop_mesh: ArrayMesh = null


func _ready() -> void:
	_water_box = BoxMesh.new()
	_water_box.size = Vector3(1.0, 1.0, 1.0)
	_teardrop_mesh = _build_teardrop_mesh()
	_fx_root = Node3D.new()
	_fx_root.name = "WaterFX"
	add_child(_fx_root)
	_forecast_root = Node3D.new()
	_forecast_root.name = "RainForecastPillars"
	add_child(_forecast_root)


func _build_teardrop_mesh() -> ArrayMesh:
	var sp := SphereMesh.new()
	sp.radius = 0.088
	sp.height = 0.21
	sp.radial_segments = 8
	sp.rings = 5
	var arr: Array = sp.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i: int in range(verts.size()):
		var v: Vector3 = verts[i]
		if v.y > 0.0:
			var t: float = clampf(v.y / 0.105, 0.0, 1.0)
			var pinch: float = lerpf(1.0, 0.16, t)
			verts[i] = Vector3(v.x * pinch, v.y * 1.28, v.z * pinch)
	arr[Mesh.ARRAY_VERTEX] = verts
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	return st.commit()


func build_from_state(state: GameState) -> void:
	for m: MeshInstance3D in _water_meshes:
		m.queue_free()
	_water_meshes.clear()
	_water_mats.clear()

	_width = state.width
	_height = state.grid_height
	var n: int = _width * _height
	_cur_h.resize(n)
	_target_h.resize(n)
	_base_y.resize(n)

	var tile_w: float = DioramaMetrics.TILE_SIZE - DioramaMetrics.TILE_GAP - 0.02
	for i: int in range(n):
		var xz: Vector2 = DioramaMetrics.idx_to_world_xz(i, _width, _height)
		var mesh_i := MeshInstance3D.new()
		mesh_i.mesh = _water_box
		mesh_i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wmat := ShaderMaterial.new()
		wmat.shader = WATER_SHADER
		wmat.set_shader_parameter("storm_intensity", _storm_intensity)
		mesh_i.material_override = wmat
		mesh_i.position = Vector3(xz.x, 0.0, xz.y)
		mesh_i.scale = Vector3(tile_w, 0.01, tile_w)
		mesh_i.visible = false
		add_child(mesh_i)
		_water_meshes.append(mesh_i)
		_water_mats.append(wmat)
		_cur_h[i] = 0.0
		_target_h[i] = 0.0
		_base_y[i] = DioramaMetrics.tile_top_y(int(state.tile_height[i]))
	sync_state(state, true)


func set_storm_intensity(val: float) -> void:
	_storm_intensity = clampf(val, 0.0, 1.0)
	for wm: ShaderMaterial in _water_mats:
		wm.set_shader_parameter("storm_intensity", _storm_intensity)


func sync_state(state: GameState, instant: bool = false) -> void:
	if _water_meshes.size() != state.get_size():
		build_from_state(state)
		return
	for i: int in range(state.get_size()):
		var h_val: int = int(state.tile_height[i])
		var w_val: int = state.water[i]
		_base_y[i] = DioramaMetrics.tile_top_y(h_val)
		var desired_h: float = 0.0
		if w_val > 0 and state.tile_type[i] != SimTypes.TileType.ROCK:
			desired_h = 0.06 + minf(float(w_val), 4.0) * DioramaMetrics.WATER_LAYER_HEIGHT
		_target_h[i] = desired_h
		var depth_f: float = clampf((float(w_val) - 1.0) * 0.55, 0.0, 1.0)
		_water_mats[i].set_shader_parameter("depth_factor", depth_f)
		if instant:
			_cur_h[i] = desired_h
			_apply_water_mesh(i)


func show_rain_forecast(state: GameState, rain_round: RainRound) -> void:
	clear_rain_forecast()
	if state == null or rain_round == null:
		return
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.24, 0.62, 0.88, 0.82)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.emission_enabled = true
	drop_mat.emission = Color("#63C3FA")
	drop_mat.emission_energy_multiplier = 0.45

	var cloud_top_mat := StandardMaterial3D.new()
	cloud_top_mat.albedo_color = Color("#E7EFF7")
	cloud_top_mat.roughness = 0.94

	var cloud_belly_mat := StandardMaterial3D.new()
	cloud_belly_mat.albedo_color = Color("#6F839B")
	cloud_belly_mat.roughness = 0.95

	var target_mat := StandardMaterial3D.new()
	target_mat.albedo_color = Color(0.32, 0.72, 0.96, 0.55)
	target_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	target_mat.emission_enabled = true
	target_mat.emission = Color("#5EC0F5")
	target_mat.emission_energy_multiplier = 0.35

	var cloud_lobe := SphereMesh.new()
	cloud_lobe.radius = 0.21
	cloud_lobe.height = 0.29
	cloud_lobe.radial_segments = 10
	cloud_lobe.rings = 5

	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.28
	ring_m.outer_radius = 0.33
	ring_m.rings = 16
	ring_m.ring_segments = 5

	for entry: Dictionary in rain_round.drops:
		var idx: int = int(entry["tile_idx"])
		var amt: int = int(entry["amount"])
		if amt <= 0 or idx < 0 or idx >= state.get_size():
			continue
		var pos: Vector3 = DioramaMetrics.tile_center_pos(idx, state)

		# Subtle translucent landing ring directly on receiving tile.
		var ring := MeshInstance3D.new()
		ring.mesh = ring_m
		ring.material_override = target_mat
		ring.position = pos + Vector3(0.0, 0.055, 0.0)
		_forecast_root.add_child(ring)

		var group := Node3D.new()
		group.position = pos + Vector3(0.0, 0.92, 0.0)
		_forecast_root.add_child(group)

		# Billowing cumulus cloud puff: cool shadowed underside + bright sunlit top lobes!
		for b_off: Vector3 in [Vector3(-0.14, 0.45, 0.0), Vector3(0.14, 0.45, 0.04), Vector3(0.0, 0.44, -0.05)]:
			var belly := MeshInstance3D.new()
			belly.mesh = cloud_lobe
			belly.position = b_off
			belly.scale = Vector3(1.15, 0.62, 1.0)
			belly.material_override = cloud_belly_mat
			group.add_child(belly)
		for t_off: Vector3 in [Vector3(-0.10, 0.56, 0.01), Vector3(0.08, 0.60, -0.02), Vector3(0.17, 0.52, 0.03), Vector3(-0.20, 0.51, -0.02)]:
			var top_l := MeshInstance3D.new()
			top_l.mesh = cloud_lobe
			top_l.position = t_off
			top_l.scale = Vector3(0.95, 0.78, 0.90)
			top_l.material_override = cloud_top_mat
			group.add_child(top_l)

		# Crisp teardrop droplet per rain unit.
		var count: int = mini(amt, 4)
		for d_i: int in range(count):
			var drop := MeshInstance3D.new()
			drop.mesh = _teardrop_mesh
			var angle: float = float(d_i) * TAU / maxf(1.0, float(count))
			var rad: float = 0.0 if count == 1 else 0.18
			drop.position = Vector3(cos(angle) * rad, 0.08 + float(d_i % 2) * 0.14, sin(angle) * rad)
			drop.material_override = drop_mat
			group.add_child(drop)

		# High-contrast billboarded drop count badge so rainfall math is always readable.
		var badge := Label3D.new()
		badge.text = "+%d" % amt
		badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		badge.no_depth_test = true
		badge.font_size = 56
		badge.pixel_size = 0.0085
		badge.modulate = Color("#F8FCFF")
		badge.outline_modulate = Color("#163950")
		badge.outline_size = 14
		badge.position = Vector3(0.0, 0.92, 0.0)
		group.add_child(badge)


func clear_rain_forecast() -> void:
	if _forecast_root == null:
		return
	for ch: Node in _forecast_root.get_children():
		ch.queue_free()


func spawn_flow_arc(from_pos: Vector3, to_pos: Vector3) -> void:
	var droplet := MeshInstance3D.new()
	droplet.mesh = _teardrop_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#46B3DE")
	mat.emission_enabled = true
	mat.emission = Color("#7BD6F5")
	mat.emission_energy_multiplier = 0.55
	droplet.material_override = mat
	droplet.position = from_pos + Vector3(0.0, 0.16, 0.0)
	_fx_root.add_child(droplet)

	var mid: Vector3 = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.44, 0.0)
	var tw: Tween = create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(droplet):
			var a: Vector3 = from_pos.lerp(mid, t)
			var b: Vector3 = mid.lerp(to_pos, t)
			droplet.position = a.lerp(b, t) + Vector3(0.0, 0.12, 0.0)
	, 0.0, 1.0, 0.22)
	tw.tween_callback(droplet.queue_free)


func spawn_splash_ring(world_pos: Vector3, color: Color = Color("#DDF3FB")) -> void:
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.18
	tor.outer_radius = 0.25
	tor.rings = 14
	tor.ring_segments = 6
	ring.mesh = tor
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.45
	ring.material_override = mat
	ring.position = world_pos + Vector3(0.0, 0.12, 0.0)
	ring.scale = Vector3(0.4, 0.35, 0.4)
	_fx_root.add_child(ring)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(2.1, 0.25, 2.1), 0.34).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.34)
	tw.chain().tween_callback(ring.queue_free)


func _apply_water_mesh(idx: int) -> void:
	var h: float = _cur_h[idx]
	var m: MeshInstance3D = _water_meshes[idx]
	if h < 0.015:
		m.visible = false
		return
	m.visible = true
	var tile_w: float = DioramaMetrics.TILE_SIZE - DioramaMetrics.TILE_GAP - 0.02
	m.scale = Vector3(tile_w, h, tile_w)
	m.position.y = _base_y[idx] + h * 0.5 + 0.01


func _process(delta: float) -> void:
	var k: float = 1.0 - exp(-10.0 * delta)
	for i: int in range(_water_meshes.size()):
		if absf(_cur_h[i] - _target_h[i]) > 0.004:
			_cur_h[i] = lerpf(_cur_h[i], _target_h[i], k)
			_apply_water_mesh(i)
	if _forecast_root != null:
		var bob: float = sin(Time.get_ticks_msec() * 0.0042) * 0.06
		_forecast_root.position.y = bob
