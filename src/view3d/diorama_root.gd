class_name DioramaRoot
extends Node3D
## Root 3D diorama world owning studio gradient sky + lighting (golden sun -> storm),
## brass-clasped carved teak plinth, VillageBorder3D, rain curtain, camera, terrain,
## water, crops, path overlay, farmers, and optional preview ghost farmer.

const SKY_SHADER: Shader = preload("res://src/view3d/shaders/sky_gradient.gdshader")

var diorama_camera: DioramaCamera = null
var terrain: TerrainGrid3D = null
var water_layer: WaterLayer3D = null
var crops: CropVisuals3D = null
var path_overlay: PathOverlay3D = null
var village: VillageBorder3D = null
var farmer_p1: FarmerAvatar3D = null
var farmer_p2: FarmerAvatar3D = null
var ghost_farmer: FarmerAvatar3D = null

var _sun: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _env: Environment = null
var _sky_mat: ShaderMaterial = null
var _rain_particles: CPUParticles3D = null
var _plinth_root: Node3D = null

var _storm_cur: float = 0.0
var _storm_target: float = 0.0
var _last_state: GameState = null
var storm_changed_cb: Callable = Callable()
var _active_ring: MeshInstance3D = null
var _active_ring_mat: StandardMaterial3D = null
var _data_overlay_root: Node3D = null
var _data_overlay_on: bool = false
var _beacon_time: float = 0.0


func _ready() -> void:
	_setup_environment()
	_setup_plinth_and_frame()

	diorama_camera = DioramaCamera.new()
	diorama_camera.name = "DioramaCamera"
	add_child(diorama_camera)

	terrain = TerrainGrid3D.new()
	terrain.name = "TerrainGrid3D"
	add_child(terrain)

	crops = CropVisuals3D.new()
	crops.name = "CropVisuals3D"
	add_child(crops)

	water_layer = WaterLayer3D.new()
	water_layer.name = "WaterLayer3D"
	add_child(water_layer)

	path_overlay = PathOverlay3D.new()
	path_overlay.name = "PathOverlay3D"
	add_child(path_overlay)

	_active_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.36
	tor.outer_radius = 0.45
	tor.rings = 24
	tor.ring_segments = 6
	_active_ring.mesh = tor
	_active_ring_mat = StandardMaterial3D.new()
	_active_ring_mat.albedo_color = Color(0.84, 0.38, 0.22, 0.85)
	_active_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_active_ring_mat.emission_enabled = true
	_active_ring_mat.emission = Color("#E87448")
	_active_ring_mat.emission_energy_multiplier = 0.72
	_active_ring.material_override = _active_ring_mat
	_active_ring.visible = false
	add_child(_active_ring)

	_data_overlay_root = Node3D.new()
	_data_overlay_root.name = "DataOverlayRoot"
	_data_overlay_root.visible = false
	add_child(_data_overlay_root)

	farmer_p1 = FarmerAvatar3D.new()
	farmer_p1.name = "FarmerP1"
	farmer_p1.setup(SimTypes.PlayerId.P1)
	add_child(farmer_p1)

	farmer_p2 = FarmerAvatar3D.new()
	farmer_p2.name = "FarmerP2"
	farmer_p2.setup(SimTypes.PlayerId.P2)
	add_child(farmer_p2)

	ghost_farmer = FarmerAvatar3D.new()
	ghost_farmer.name = "GhostFarmer"
	ghost_farmer.setup(SimTypes.PlayerId.P1)
	ghost_farmer.set_ghost(true)
	ghost_farmer.visible = false
	add_child(ghost_farmer)

	_setup_rain_particles()
	_apply_lighting(0.0)


func _setup_environment() -> void:
	_world_env = WorldEnvironment.new()
	_env = Environment.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#FFE8C8")
	_env.ambient_light_energy = 0.34
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.fog_enabled = true
	_env.fog_light_color = Color("#DFD9CE")
	_env.fog_density = 0.0065
	_world_env.environment = _env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.position = Vector3(6.0, 12.0, 7.0)
	_sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	_sun.light_color = Color("#FFE4BA")
	_sun.light_energy = 0.72
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.6
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 38.0
	add_child(_sun)


func _setup_plinth_and_frame() -> void:
	_plinth_root = Node3D.new()
	_plinth_root.name = "DioramaPlinth"
	add_child(_plinth_root)

	# Carved dark teak survey tray with subtle brass corner clasps!
	var rim := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(9.55, 0.44, 11.55)
	rim.mesh = rb
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#4B3325")
	wood_mat.roughness = 0.86
	rim.material_override = wood_mat
	rim.position = Vector3(0.0, DioramaMetrics.BASE_FLOOR_Y - 0.22, 0.0)
	_plinth_root.add_child(rim)

	var inner_dirt := MeshInstance3D.new()
	var db := BoxMesh.new()
	db.size = Vector3(9.20, 0.16, 11.20)
	inner_dirt.mesh = db
	var dirt_mat := StandardMaterial3D.new()
	dirt_mat.albedo_color = Color("#7A4B31")
	dirt_mat.roughness = 0.92
	inner_dirt.material_override = dirt_mat
	inner_dirt.position = Vector3(0.0, DioramaMetrics.BASE_FLOOR_Y - 0.02, 0.0)
	_plinth_root.add_child(inner_dirt)

	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color("#C9A255")
	brass_mat.metallic = 0.70
	brass_mat.roughness = 0.34
	var clasp_m := BoxMesh.new()
	clasp_m.size = Vector3(0.42, 0.48, 0.42)
	for cx: float in [-4.62, 4.62]:
		for cz: float in [-5.62, 5.62]:
			var cl := MeshInstance3D.new()
			cl.mesh = clasp_m
			cl.material_override = brass_mat
			cl.position = Vector3(cx, DioramaMetrics.BASE_FLOOR_Y - 0.21, cz)
			_plinth_root.add_child(cl)

	var grass_apron := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(9.0, 0.14, 11.0)
	grass_apron.mesh = gb
	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_color = Color("#6D8F4B")
	apron_mat.roughness = 0.92
	grass_apron.material_override = apron_mat
	grass_apron.position = Vector3(0.0, DioramaMetrics.BASE_FLOOR_Y + 0.05, 0.0)
	_plinth_root.add_child(grass_apron)

	village = VillageBorder3D.new()
	village.name = "VillageBorder3D"
	_plinth_root.add_child(village)
	village.build_village(DioramaMetrics.BASE_FLOOR_Y)


func _setup_rain_particles() -> void:
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "MonsoonRain"
	_rain_particles.position = Vector3(0.0, 7.6, 0.0)
	_rain_particles.amount = 160
	_rain_particles.lifetime = 0.80
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(4.6, 0.2, 5.6)
	_rain_particles.direction = Vector3(-0.18, -1.0, 0.08)
	_rain_particles.spread = 3.5
	_rain_particles.initial_velocity_min = 10.5
	_rain_particles.initial_velocity_max = 13.0
	_rain_particles.gravity = Vector3(0.0, -4.5, 0.0)
	var drop := BoxMesh.new()
	drop.size = Vector3(0.022, 0.44, 0.022)
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_color = Color(0.78, 0.90, 0.99, 0.56)
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = r_mat
	_rain_particles.mesh = drop
	_rain_particles.emitting = false
	add_child(_rain_particles)


func load_state(state: GameState, instant_farmers: bool = true) -> void:
	_last_state = state
	diorama_camera.set_game_state(state)
	terrain.build_from_state(state)
	crops.build_from_state(state)
	water_layer.build_from_state(state)
	if ghost_farmer != null:
		ghost_farmer.visible = false
	_sync_farmers(state, instant_farmers)


func sync_state(state: GameState, instant: bool = false) -> void:
	_last_state = state
	diorama_camera.set_game_state(state)
	terrain.sync_state(state, instant)
	crops.sync_state(state)
	water_layer.sync_state(state, instant)
	_sync_farmers(state, instant)


func show_preview_ghost(state: GameState, player: int, tile_idx: int) -> void:
	if ghost_farmer == null or state == null or tile_idx < 0 or tile_idx >= state.get_size():
		if ghost_farmer != null:
			ghost_farmer.visible = false
		return
	if ghost_farmer.player_id != player:
		ghost_farmer.setup(player)
		ghost_farmer.set_ghost(true)
	ghost_farmer.visible = true
	ghost_farmer.position = DioramaMetrics.tile_center_pos(tile_idx, state)


func hide_preview_ghost() -> void:
	if ghost_farmer != null:
		ghost_farmer.visible = false


func sync_farmers_to_positions(state: GameState, p1_idx: int, p2_idx: int, walk_dur: float = 0.0) -> void:
	if state == null:
		return
	var sharing: bool = (p1_idx >= 0 and p1_idx == p2_idx)
	var off1: Vector3 = Vector3(-0.24, 0.0, 0.0) if sharing else Vector3.ZERO
	var off2: Vector3 = Vector3(0.24, 0.0, 0.0) if sharing else Vector3.ZERO

	if p1_idx >= 0 and p1_idx < state.get_size():
		farmer_p1.visible = true
		var dest1: Vector3 = DioramaMetrics.tile_center_pos(p1_idx, state) + off1
		if walk_dur > 0.01 and farmer_p1.position.distance_to(dest1) > 0.05:
			farmer_p1.walk_to(dest1, walk_dur)
		else:
			farmer_p1.position = dest1
	else:
		farmer_p1.visible = false

	if p2_idx >= 0 and p2_idx < state.get_size():
		farmer_p2.visible = true
		var dest2: Vector3 = DioramaMetrics.tile_center_pos(p2_idx, state) + off2
		if walk_dur > 0.01 and farmer_p2.position.distance_to(dest2) > 0.05:
			farmer_p2.walk_to(dest2, walk_dur)
		else:
			farmer_p2.position = dest2
	else:
		farmer_p2.visible = false


func _sync_farmers(state: GameState, instant: bool) -> void:
	var p1: int = state.get_farmer_pos(SimTypes.PlayerId.P1)
	var p2: int = state.get_farmer_pos(SimTypes.PlayerId.P2)
	sync_farmers_to_positions(state, p1, p2, 0.0 if instant else 0.20)


func set_storm_intensity(target: float, instant: bool = false) -> void:
	_storm_target = clampf(target, 0.0, 1.0)
	if instant:
		_storm_cur = _storm_target
		_apply_lighting(_storm_cur)


func get_storm_intensity() -> float:
	return _storm_cur


func _apply_lighting(t: float) -> void:
	var z_col: Color = Color("#74ACCE").lerp(Color("#1A2636"), t)
	var m_col: Color = Color("#BDD8E8").lerp(Color("#2D3F54"), t)
	var h_col: Color = Color("#EFE3D0").lerp(Color("#3C5168"), t)
	var n_col: Color = Color("#D7CBB8").lerp(Color("#253447"), t)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("zenith_color", z_col)
		_sky_mat.set_shader_parameter("mid_color", m_col)
		_sky_mat.set_shader_parameter("horizon_color", h_col)
		_sky_mat.set_shader_parameter("nadir_color", n_col)
		_sky_mat.set_shader_parameter("storm_intensity", t)

	_env.fog_light_color = h_col
	_env.fog_density = lerpf(0.0065, 0.017, t)
	_env.ambient_light_color = Color("#FFE8C8").lerp(Color("#6A84A8"), t)
	_env.ambient_light_energy = lerpf(0.34, 0.28, t)

	_sun.light_color = Color("#FFE4BA").lerp(Color("#8FA9C7"), t)
	_sun.light_energy = lerpf(0.72, 0.42, t)
	_rain_particles.emitting = (t > 0.35)
	water_layer.set_storm_intensity(t)
	if village != null:
		village.set_storm_intensity(t)
	if storm_changed_cb.is_valid():
		storm_changed_cb.call(t)


func _process(delta: float) -> void:
	if absf(_storm_cur - _storm_target) > 0.004:
		var k: float = 1.0 - exp(-2.4 * delta)
		_storm_cur = lerpf(_storm_cur, _storm_target, k)
		_apply_lighting(_storm_cur)
	_beacon_time += delta
	if _active_ring != null and _active_ring.visible:
		var s: float = 1.0 + sin(_beacon_time * 3.8) * 0.09
		_active_ring.scale = Vector3(s, 1.0, s)


func set_active_farmer_beacon(state: GameState, player: int, tile_idx: int) -> void:
	if _active_ring == null or state == null or tile_idx < 0 or tile_idx >= state.get_size():
		hide_active_farmer_beacon()
		return
	var is_p1: bool = (player == SimTypes.PlayerId.P1)
	var col: Color = Color("#D96234") if is_p1 else Color("#5C4FA0")
	_active_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	_active_ring_mat.emission = col
	_active_ring.position = DioramaMetrics.tile_center_pos(tile_idx, state) + Vector3(0.0, 0.065, 0.0)
	_active_ring.visible = true


func hide_active_farmer_beacon() -> void:
	if _active_ring != null:
		_active_ring.visible = false


func is_data_overlay_visible() -> bool:
	return _data_overlay_on


func set_data_overlay_visible(on: bool, state: GameState = null) -> void:
	_data_overlay_on = on
	if _data_overlay_root == null:
		return
	_data_overlay_root.visible = on
	if on:
		refresh_data_overlay(state if state != null else _last_state)


func refresh_data_overlay(state: GameState) -> void:
	if _data_overlay_root == null:
		return
	for ch: Node in _data_overlay_root.get_children():
		ch.queue_free()
	if not _data_overlay_on or state == null:
		return
	for i: int in range(state.get_size()):
		var tt: int = int(state.tile_type[i])
		if tt == SimTypes.TileType.ROCK:
			continue
		var h_val: int = int(state.tile_height[i])
		var w_val: int = int(state.water[i])
		var lbl := Label3D.new()
		if w_val > 0:
			lbl.text = "%d · W%d" % [h_val, w_val]
			lbl.modulate = Color("#E6F7FF")
			lbl.outline_modulate = Color("#123952")
		elif tt == SimTypes.TileType.FIELD:
			lbl.text = "%d · C%d" % [h_val, int(state.crop_stage[i])]
			lbl.modulate = Color("#FFF7D6")
			lbl.outline_modulate = Color("#4B3314")
		else:
			lbl.text = "%d" % h_val
			lbl.modulate = Color("#FFFBF2")
			lbl.outline_modulate = Color("#3F2B1D")
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font_size = 42
		lbl.pixel_size = 0.0072
		lbl.outline_size = 12
		var base_pos: Vector3 = DioramaMetrics.tile_center_pos(i, state)
		var wy: float = DioramaMetrics.water_surface_y(h_val, w_val) if w_val > 0 else base_pos.y
		lbl.position = Vector3(base_pos.x, wy + 0.16, base_pos.z)
		_data_overlay_root.add_child(lbl)


func get_farmer(player: int) -> FarmerAvatar3D:
	return farmer_p1 if player == SimTypes.PlayerId.P1 else farmer_p2


func get_tile_screen_pos(tile_idx: int) -> Vector2:
	if _last_state == null or tile_idx < 0 or tile_idx >= _last_state.get_size():
		return Vector2(-1000.0, -1000.0)
	var wpos: Vector3 = DioramaMetrics.tile_center_pos(tile_idx, _last_state) + Vector3(0.0, 0.25, 0.0)
	if diorama_camera.is_world_behind(wpos):
		return Vector2(-1000.0, -1000.0)
	return diorama_camera.unproject_world(wpos)
