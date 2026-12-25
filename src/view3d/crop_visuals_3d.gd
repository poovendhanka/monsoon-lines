class_name CropVisuals3D
extends Node3D
## Playful low-poly paddy rice tufts (stage 0..3) with spring grow pops,
## wilt droop feedback, flood swirl markers, and golden harvest bursts.

var _crop_nodes: Dictionary = {} # tile_idx -> {root, stage_meshes[], flood_ring}
var _fx_root: Node3D = null
var _sprout_mat: StandardMaterial3D = null
var _ripe_mat: StandardMaterial3D = null
var _wilt_mat: StandardMaterial3D = null
var _gold_mat: StandardMaterial3D = null
var _flood_mat: StandardMaterial3D = null


func _ready() -> void:
	_init_mats()
	_fx_root = Node3D.new()
	add_child(_fx_root)


func _init_mats() -> void:
	if _sprout_mat != null:
		return
	_sprout_mat = StandardMaterial3D.new()
	_sprout_mat.albedo_color = Color("#6FB345")
	_sprout_mat.roughness = 0.72

	_ripe_mat = StandardMaterial3D.new()
	_ripe_mat.albedo_color = Color("#E6B83A")
	_ripe_mat.roughness = 0.60
	_ripe_mat.emission_enabled = true
	_ripe_mat.emission = Color("#E6B83A")
	_ripe_mat.emission_energy_multiplier = 0.18

	_wilt_mat = StandardMaterial3D.new()
	_wilt_mat.albedo_color = Color("#A88D4B")
	_wilt_mat.roughness = 0.90

	_gold_mat = StandardMaterial3D.new()
	_gold_mat.albedo_color = Color("#FFD154")
	_gold_mat.emission_enabled = true
	_gold_mat.emission = Color("#FFCA3A")
	_gold_mat.emission_energy_multiplier = 0.75

	_flood_mat = StandardMaterial3D.new()
	_flood_mat.albedo_color = Color("#5CD2F5")
	_flood_mat.emission_enabled = true
	_flood_mat.emission = Color("#5CD2F5")
	_flood_mat.emission_energy_multiplier = 0.65


func build_from_state(state: GameState) -> void:
	_init_mats()
	for k: Variant in _crop_nodes.keys():
		var info: Dictionary = _crop_nodes[k]
		if is_instance_valid(info["root"]):
			(info["root"] as Node3D).queue_free()
	_crop_nodes.clear()

	for i: int in range(state.get_size()):
		if state.tile_type[i] != SimTypes.TileType.FIELD:
			continue
		var root := Node3D.new()
		root.position = DioramaMetrics.tile_center_pos(i, state) + Vector3(0.0, 0.04, 0.0)
		add_child(root)

		var tufts := Node3D.new()
		root.add_child(tufts)

		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.24
		tor.outer_radius = 0.30
		ring.mesh = tor
		ring.material_override = _flood_mat
		ring.position = Vector3(0.0, 0.22, 0.0)
		ring.visible = false
		root.add_child(ring)

		_crop_nodes[i] = {"root": root, "tufts": tufts, "flood_ring": ring, "stage": -1}
	sync_state(state)


func sync_state(state: GameState) -> void:
	if _crop_nodes.is_empty():
		build_from_state(state)
		return
	for k: Variant in _crop_nodes.keys():
		var idx: int = int(k)
		var info: Dictionary = _crop_nodes[idx]
		var root: Node3D = info["root"]
		root.position = DioramaMetrics.tile_center_pos(idx, state) + Vector3(0.0, 0.04, 0.0)
		var stage: int = int(state.crop_stage[idx])
		var flooded: bool = (state.water[idx] >= 3)
		(info["flood_ring"] as MeshInstance3D).visible = flooded

		if int(info["stage"]) != stage:
			info["stage"] = stage
			_rebuild_tufts(info["tufts"] as Node3D, stage, state.water[idx] == 0 and stage > 0)
			var tw: Tween = create_tween()
			(info["tufts"] as Node3D).scale = Vector3(0.55, 0.35, 0.55)
			tw.tween_property(info["tufts"] as Node3D, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _rebuild_tufts(tufts: Node3D, stage: int, dry: bool) -> void:
	for ch: Node in tufts.get_children():
		ch.queue_free()
	if stage <= 0:
		# Subtle tilled paddy furrow ridges.
		var f_mesh := BoxMesh.new()
		f_mesh.size = Vector3(0.62, 0.035, 0.08)
		var f_mat := StandardMaterial3D.new()
		f_mat.albedo_color = Color("#594330")
		for fz: float in [-0.18, 0.0, 0.18]:
			var row := MeshInstance3D.new()
			row.mesh = f_mesh
			row.material_override = f_mat
			row.position = Vector3(0.0, 0.02, fz)
			tufts.add_child(row)
		return

	var mat: StandardMaterial3D = _wilt_mat if dry else _sprout_mat
	var count: int = 3 if stage == 1 else 5
	var stalk_h: float = 0.24 if stage == 1 else 0.44
	var stalk_mesh := CylinderMesh.new()
	stalk_mesh.top_radius = 0.022
	stalk_mesh.bottom_radius = 0.038
	stalk_mesh.height = stalk_h
	stalk_mesh.radial_segments = 5

	var panicle_mesh := SphereMesh.new()
	panicle_mesh.radius = 0.068
	panicle_mesh.height = 0.15
	panicle_mesh.radial_segments = 6
	panicle_mesh.rings = 4

	var offsets: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(-0.18, -0.15), Vector2(0.18, 0.14),
		Vector2(-0.17, 0.16), Vector2(0.18, -0.15),
	]
	for si: int in range(count):
		var off: Vector2 = offsets[si]
		var stalk := MeshInstance3D.new()
		stalk.mesh = stalk_mesh
		stalk.material_override = mat
		stalk.position = Vector3(off.x, stalk_h * 0.5, off.y)
		var tilt: float = 28.0 if dry else 6.0
		stalk.rotation_degrees = Vector3(sin(float(si) * 2.1) * tilt, 0.0, cos(float(si) * 1.9) * tilt)
		tufts.add_child(stalk)

		if stage >= 2:
			var tip := MeshInstance3D.new()
			tip.mesh = panicle_mesh
			tip.material_override = _ripe_mat if not dry else _wilt_mat
			tip.position = Vector3(0.0, stalk_h * 0.54, 0.0)
			stalk.add_child(tip)


func spawn_harvest_burst(world_pos: Vector3) -> void:
	var grain_mesh := SphereMesh.new()
	grain_mesh.radius = 0.075
	grain_mesh.height = 0.15
	for gi: int in range(8):
		var g := MeshInstance3D.new()
		g.mesh = grain_mesh
		g.material_override = _gold_mat
		g.position = world_pos + Vector3(0.0, 0.25, 0.0)
		_fx_root.add_child(g)
		var ang: float = float(gi) * TAU / 8.0
		var dest: Vector3 = world_pos + Vector3(cos(ang) * 0.58, 1.05 + float(gi % 2) * 0.25, sin(ang) * 0.58)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(g, "position", dest, 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(g, "scale", Vector3(0.05, 0.05, 0.05), 0.48)
		tw.chain().tween_callback(g.queue_free)


func _process(delta: float) -> void:
	var t: float = Time.get_ticks_msec() * 0.0025
	for k: Variant in _crop_nodes.keys():
		var info: Dictionary = _crop_nodes[k]
		var ring: MeshInstance3D = info["flood_ring"]
		if ring.visible:
			ring.rotate_y(delta * 2.8)
		var tufts: Node3D = info["tufts"]
		tufts.rotation.z = sin(t + float(int(k)) * 0.9) * 0.04
