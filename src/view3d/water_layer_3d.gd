class_name WaterLayer3D
extends Node3D
## Translucent cerulean/deep-indigo water columns using water_ripple.gdshader,
## flowing stream arcs, splash rings, and interactive overhead rain forecast drop pillars.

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


func _ready() -> void:
	_water_box = BoxMesh.new()
	_water_box.size = Vector3(1.0, 1.0, 1.0)
	_fx_root = Node3D.new()
	_fx_root.name = "WaterFX"
	add_child(_fx_root)
	_forecast_root = Node3D.new()
	_forecast_root.name = "RainForecastPillars"
	add_child(_forecast_root)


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
	drop_mat.albedo_color = Color(0.24, 0.56, 0.85, 0.65)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.emission_enabled = true
	drop_mat.emission = Color("#5BB6F5")
	drop_mat.emission_energy_multiplier = 0.55

	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.albedo_color = Color("#516278")
	cloud_mat.roughness = 0.95

	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.12
	drop_mesh.height = 0.28
	drop_mesh.radial_segments = 8
	drop_mesh.rings = 5

	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 0.26
	cloud_mesh.height = 0.34
	cloud_mesh.radial_segments = 8
	cloud_mesh.rings = 4

	for entry: Dictionary in rain_round.drops:
		var idx: int = int(entry["tile_idx"])
		var amt: int = int(entry["amount"])
		if amt <= 0 or idx < 0 or idx >= state.get_size():
			continue
		var pos: Vector3 = DioramaMetrics.tile_center_pos(idx, state)
		var group := Node3D.new()
		group.position = pos + Vector3(0.0, 0.85, 0.0)
		_forecast_root.add_child(group)

		# Cute miniature rain puff hovering above tile
		for off: Vector3 in [Vector3(-0.14, 0.55, 0.0), Vector3(0.14, 0.52, 0.06), Vector3(0.0, 0.62, -0.05)]:
			var puff := MeshInstance3D.new()
			puff.mesh = cloud_mesh
			puff.position = off
			puff.scale = Vector3(1.1, 0.65, 1.0)
			puff.material_override = cloud_mat
			group.add_child(puff)

		# One visible floating water droplet per rain unit!
		for d_i: int in range(mini(amt, 4)):
			var drop := MeshInstance3D.new()
			drop.mesh = drop_mesh
			var angle: float = float(d_i) * TAU / maxf(1.0, float(mini(amt, 4)))
			var rad: float = 0.0 if amt == 1 else 0.19
			drop.position = Vector3(cos(angle) * rad, 0.08 + float(d_i % 2) * 0.16, sin(angle) * rad)
			drop.material_override = drop_mat
			group.add_child(drop)


func clear_rain_forecast() -> void:
	if _forecast_root == null:
		return
	for ch: Node in _forecast_root.get_children():
		ch.queue_free()


func spawn_flow_arc(from_pos: Vector3, to_pos: Vector3) -> void:
	var droplet := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.24
	sm.radial_segments = 8
	sm.rings = 4
	droplet.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#46B3DE")
	mat.emission_enabled = true
	mat.emission = Color("#7BD6F5")
	mat.emission_energy_multiplier = 0.6
	droplet.material_override = mat
	droplet.position = from_pos + Vector3(0.0, 0.16, 0.0)
	_fx_root.add_child(droplet)

	var mid: Vector3 = (from_pos + to_pos) * 0.5 + Vector3(0.0, 0.42, 0.0)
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
	mat.emission_energy_multiplier = 0.5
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
		var bob: float = sin(Time.get_ticks_msec() * 0.0045) * 0.08
		_forecast_root.position.y = bob
