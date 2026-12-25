class_name DioramaRoot
extends Node3D
## Root 3D diorama world owning lighting (golden sun -> dark monsoon clouds),
## plinth base, rain curtain, camera, terrain, water, crops, path overlay, and farmers.

const PALM_SWAY_SHADER: Shader = preload("res://src/view3d/shaders/palm_sway.gdshader")

var diorama_camera: DioramaCamera = null
var terrain: TerrainGrid3D = null
var water_layer: WaterLayer3D = null
var crops: CropVisuals3D = null
var path_overlay: PathOverlay3D = null
var farmer_p1: FarmerAvatar3D = null
var farmer_p2: FarmerAvatar3D = null

var _sun: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _env: Environment = null
var _rain_particles: CPUParticles3D = null
var _plinth_root: Node3D = null
var _palm_mats: Array[ShaderMaterial] = []

var _storm_cur: float = 0.0
var _storm_target: float = 0.0
var _last_state: GameState = null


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

	farmer_p1 = FarmerAvatar3D.new()
	farmer_p1.name = "FarmerP1"
	farmer_p1.setup(SimTypes.PlayerId.P1)
	add_child(farmer_p1)

	farmer_p2 = FarmerAvatar3D.new()
	farmer_p2.name = "FarmerP2"
	farmer_p2.setup(SimTypes.PlayerId.P2)
	add_child(farmer_p2)

	_setup_rain_particles()
	_apply_lighting(0.0)


func _setup_environment() -> void:
	_world_env = WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("#BDD8E8")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#FFE7C4")
	_env.ambient_light_energy = 0.28
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.fog_enabled = true
	_env.fog_light_color = Color("#BDD8E8")
	_env.fog_density = 0.008
	_world_env.environment = _env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.position = Vector3(6.0, 12.0, 7.0)
	_sun.rotation_degrees = Vector3(-50.0, 34.0, 0.0)
	_sun.light_color = Color("#FFE4B8")
	_sun.light_energy = 0.68
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.4
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 36.0
	add_child(_sun)


func _setup_plinth_and_frame() -> void:
	_plinth_root = Node3D.new()
	_plinth_root.name = "DioramaPlinth"
	add_child(_plinth_root)

	# Carved wooden/stone survey tray holding the entire 8×10 valley floating diorama!
	var rim := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(9.4, 0.42, 11.4)
	rim.mesh = rb
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#5A3E2E")
	wood_mat.roughness = 0.90
	rim.material_override = wood_mat
	rim.position = Vector3(0.0, DioramaMetrics.BASE_FLOOR_Y - 0.21, 0.0)
	_plinth_root.add_child(rim)

	var grass_apron := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(8.9, 0.14, 10.9)
	grass_apron.mesh = gb
	var apron_mat := StandardMaterial3D.new()
	apron_mat.albedo_color = Color("#749451")
	apron_mat.roughness = 0.92
	grass_apron.material_override = apron_mat
	grass_apron.position = Vector3(0.0, DioramaMetrics.BASE_FLOOR_Y + 0.04, 0.0)
	_plinth_root.add_child(grass_apron)

	# Minimal tasteful corner palms on the plinth rim for the Vertical Slice horizon framing.
	var palm_spots: Array[Vector3] = [
		Vector3(-4.22, DioramaMetrics.BASE_FLOOR_Y + 0.10, 5.15),
		Vector3(4.22, DioramaMetrics.BASE_FLOOR_Y + 0.10, 5.05),
		Vector3(-4.22, DioramaMetrics.BASE_FLOOR_Y + 0.10, -5.15),
		Vector3(4.22, DioramaMetrics.BASE_FLOOR_Y + 0.10, -5.05),
	]
	for pi: int in range(palm_spots.size()):
		var palm := _make_stylized_palm(pi)
		palm.position = palm_spots[pi]
		_plinth_root.add_child(palm)


func _make_stylized_palm(idx: int) -> Node3D:
	var p := Node3D.new()
	var trunk := MeshInstance3D.new()
	var tc := CylinderMesh.new()
	tc.top_radius = 0.08
	tc.bottom_radius = 0.14
	tc.height = 1.65
	tc.radial_segments = 6
	trunk.mesh = tc
	var t_mat := StandardMaterial3D.new()
	t_mat.albedo_color = Color("#7D5538")
	trunk.material_override = t_mat
	trunk.position = Vector3(0.0, 0.80, 0.0)
	trunk.rotation_degrees = Vector3(0.0, float(idx * 45), 6.0)
	p.add_child(trunk)

	var frond_mat := ShaderMaterial.new()
	frond_mat.shader = PALM_SWAY_SHADER
	frond_mat.set_shader_parameter("albedo_color", Color("#4E8740"))
	frond_mat.set_shader_parameter("sway_amount", 0.15)
	_palm_mats.append(frond_mat)

	var canopy := Node3D.new()
	canopy.position = Vector3(0.08, 1.58, 0.0)
	p.add_child(canopy)
	var f_mesh := BoxMesh.new()
	f_mesh.size = Vector3(0.95, 0.05, 0.24)
	for fi: int in range(5):
		var frond := MeshInstance3D.new()
		frond.mesh = f_mesh
		frond.material_override = frond_mat
		var ang: float = float(fi) * 72.0 + float(idx * 25)
		frond.rotation_degrees = Vector3(0.0, ang, -22.0)
		frond.position = Vector3(cos(deg_to_rad(ang)) * 0.34, 0.0, -sin(deg_to_rad(ang)) * 0.34)
		canopy.add_child(frond)
	return p


func _setup_rain_particles() -> void:
	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "MonsoonRain"
	_rain_particles.position = Vector3(0.0, 7.6, 0.0)
	_rain_particles.amount = 140
	_rain_particles.lifetime = 0.85
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(4.5, 0.2, 5.5)
	_rain_particles.direction = Vector3(-0.18, -1.0, 0.08)
	_rain_particles.spread = 4.0
	_rain_particles.initial_velocity_min = 9.5
	_rain_particles.initial_velocity_max = 12.0
	_rain_particles.gravity = Vector3(0.0, -4.0, 0.0)
	var drop := BoxMesh.new()
	drop.size = Vector3(0.028, 0.42, 0.028)
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_color = Color(0.75, 0.89, 0.98, 0.62)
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
	_sync_farmers(state, instant_farmers)


func sync_state(state: GameState, instant: bool = false) -> void:
	_last_state = state
	diorama_camera.set_game_state(state)
	terrain.sync_state(state, instant)
	crops.sync_state(state)
	water_layer.sync_state(state, instant)
	_sync_farmers(state, instant)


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


func _apply_lighting(t: float) -> void:
	var sun_sky := Color("#BDD8E8")
	var storm_sky := Color("#2E3D50")
	var sky_col: Color = sun_sky.lerp(storm_sky, t)
	_env.background_color = sky_col
	_env.fog_light_color = sky_col
	_env.fog_density = lerpf(0.008, 0.020, t)
	_env.ambient_light_color = Color("#FFE7C4").lerp(Color("#6A84A8"), t)
	_env.ambient_light_energy = lerpf(0.32, 0.28, t)

	_sun.light_color = Color("#FFE4B8").lerp(Color("#8FA9C7"), t)
	_sun.light_energy = lerpf(0.68, 0.42, t)
	_rain_particles.emitting = (t > 0.35)
	water_layer.set_storm_intensity(t)
	for pm: ShaderMaterial in _palm_mats:
		pm.set_shader_parameter("storm_intensity", t)


func _process(delta: float) -> void:
	if absf(_storm_cur - _storm_target) > 0.004:
		var k: float = 1.0 - exp(-2.4 * delta)
		_storm_cur = lerpf(_storm_cur, _storm_target, k)
		_apply_lighting(_storm_cur)


func get_farmer(player: int) -> FarmerAvatar3D:
	return farmer_p1 if player == SimTypes.PlayerId.P1 else farmer_p2


func get_tile_screen_pos(tile_idx: int) -> Vector2:
	if _last_state == null or tile_idx < 0 or tile_idx >= _last_state.get_size():
		return Vector2.ZERO
	var wpos: Vector3 = DioramaMetrics.tile_center_pos(tile_idx, _last_state) + Vector3(0.0, 0.25, 0.0)
	return diorama_camera.unproject_world(wpos)
