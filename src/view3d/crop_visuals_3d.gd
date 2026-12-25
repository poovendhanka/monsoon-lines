class_name CropVisuals3D
extends Node3D
## Detailed low-poly paddy rice tufts built from reusable curved ArrayMesh blades
## and drooping golden grain panicles (stages 0..3), plus drought curl, flood swirl,
## and golden grain harvest bursts.

var _crop_nodes: Dictionary = {} # tile_idx -> {root, tufts, flood_ring, state_key}
var _fx_root: Node3D = null

var _blade_mesh: ArrayMesh = null
var _panicle_mesh: ArrayMesh = null
var _seed_mesh: SphereMesh = null
var _furrow_mesh: BoxMesh = null

var _young_mat: StandardMaterial3D = null
var _lush_mat: StandardMaterial3D = null
var _ripe_stalk_mat: StandardMaterial3D = null
var _panicle_gold_mat: StandardMaterial3D = null
var _wilt_mat: StandardMaterial3D = null
var _furrow_mat: StandardMaterial3D = null
var _furrow_wet_mat: StandardMaterial3D = null
var _gold_fx_mat: StandardMaterial3D = null
var _flood_ring_mat: StandardMaterial3D = null
var _bubble_mat: StandardMaterial3D = null


func _ready() -> void:
	_init_resources()
	_fx_root = Node3D.new()
	add_child(_fx_root)


func _init_resources() -> void:
	if _blade_mesh != null:
		return
	_blade_mesh = _build_curved_blade_mesh()
	_panicle_mesh = _build_drooping_panicle_mesh()

	_seed_mesh = SphereMesh.new()
	_seed_mesh.radius = 0.028
	_seed_mesh.height = 0.036
	_seed_mesh.radial_segments = 5
	_seed_mesh.rings = 3

	_furrow_mesh = BoxMesh.new()
	_furrow_mesh.size = Vector3(0.68, 0.042, 0.095)

	_young_mat = _make_mat(Color("#7AC44B"), 0.72)
	_young_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_lush_mat = _make_mat(Color("#5DA63F"), 0.68)
	_lush_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_ripe_stalk_mat = _make_mat(Color("#BFA144"), 0.76)
	_ripe_stalk_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_panicle_gold_mat = _make_mat(Color("#F2BE3A"), 0.56)
	_panicle_gold_mat.emission_enabled = true
	_panicle_gold_mat.emission = Color("#EAB434")
	_panicle_gold_mat.emission_energy_multiplier = 0.14

	_wilt_mat = _make_mat(Color("#A88D4B"), 0.92)
	_wilt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_furrow_mat = _make_mat(Color("#664C35"), 0.92)
	_furrow_wet_mat = _make_mat(Color("#3F2E21"), 0.42)

	_gold_fx_mat = _make_mat(Color("#FFD35C"), 0.45)
	_gold_fx_mat.emission_enabled = true
	_gold_fx_mat.emission = Color("#FFCA3A")
	_gold_fx_mat.emission_energy_multiplier = 0.72

	_flood_ring_mat = StandardMaterial3D.new()
	_flood_ring_mat.albedo_color = Color(0.45, 0.86, 0.98, 0.82)
	_flood_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flood_ring_mat.emission_enabled = true
	_flood_ring_mat.emission = Color("#5FD4F6")
	_flood_ring_mat.emission_energy_multiplier = 0.55

	_bubble_mat = StandardMaterial3D.new()
	_bubble_mat.albedo_color = Color(0.86, 0.96, 1.0, 0.75)
	_bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


## Slender curved grass/rice blade arching naturally outward from its root.
func _build_curved_blade_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 4
	var prev_l := Vector3(-0.024, 0.0, 0.0)
	var prev_r := Vector3(0.024, 0.0, 0.0)
	for i: int in range(1, segs + 1):
		var t: float = float(i) / float(segs)
		var y: float = t * 0.42 - t * t * 0.05
		var z: float = t * t * 0.14
		var half_w: float = lerpf(0.026, 0.002, t)
		var cur_l := Vector3(-half_w, y, z)
		var cur_r := Vector3(half_w, y, z)
		st.add_vertex(prev_l)
		st.add_vertex(prev_r)
		st.add_vertex(cur_r)
		st.add_vertex(prev_l)
		st.add_vertex(cur_r)
		st.add_vertex(cur_l)
		prev_l = cur_l
		prev_r = cur_r
	st.generate_normals()
	return st.commit()


## Arching segmented golden rice panicle made from clustered angled grain pods.
func _build_drooping_panicle_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nodes: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.055, 0.042),
		Vector3(0.0, 0.082, 0.105),
		Vector3(0.0, 0.052, 0.172),
		Vector3(0.0, -0.005, 0.215),
	]
	for i: int in range(nodes.size() - 1):
		var a: Vector3 = nodes[i]
		var b: Vector3 = nodes[i + 1]
		var rad: float = lerpf(0.032, 0.017, float(i) / 3.0)
		_append_grain_segment(st, a, b, rad)
	st.generate_normals()
	return st.commit()


func _append_grain_segment(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var mid: Vector3 = (a + b) * 0.5
	var sides: Array[Vector3] = [
		Vector3(r, 0.0, 0.0),
		Vector3(0.0, r * 0.85, 0.0),
		Vector3(-r, 0.0, 0.0),
		Vector3(0.0, -r * 0.85, 0.0),
	]
	for si: int in range(4):
		var n0: Vector3 = sides[si]
		var n1: Vector3 = sides[(si + 1) % 4]
		# Front pyramid cap to a
		st.add_vertex(a)
		st.add_vertex(mid + n0)
		st.add_vertex(mid + n1)
		# Back pyramid cap to b
		st.add_vertex(b)
		st.add_vertex(mid + n1)
		st.add_vertex(mid + n0)


func _make_mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func build_from_state(state: GameState) -> void:
	_init_resources()
	for k: Variant in _crop_nodes.keys():
		var info: Dictionary = _crop_nodes[k]
		if is_instance_valid(info["root"]):
			(info["root"] as Node3D).queue_free()
	_crop_nodes.clear()

	for i: int in range(state.get_size()):
		if state.tile_type[i] != SimTypes.TileType.FIELD:
			continue
		var root := Node3D.new()
		root.position = DioramaMetrics.tile_center_pos(i, state) + Vector3(0.0, 0.045, 0.0)
		add_child(root)

		var tufts := Node3D.new()
		root.add_child(tufts)

		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.25
		tor.outer_radius = 0.31
		tor.rings = 16
		tor.ring_segments = 6
		ring.mesh = tor
		ring.material_override = _flood_ring_mat
		ring.position = Vector3(0.0, 0.24, 0.0)
		ring.visible = false
		root.add_child(ring)

		_crop_nodes[i] = {"root": root, "tufts": tufts, "flood_ring": ring, "state_key": ""}
	sync_state(state)


func sync_state(state: GameState) -> void:
	if _crop_nodes.is_empty():
		build_from_state(state)
		return
	for k: Variant in _crop_nodes.keys():
		var idx: int = int(k)
		var info: Dictionary = _crop_nodes[idx]
		var root: Node3D = info["root"]
		root.position = DioramaMetrics.tile_center_pos(idx, state) + Vector3(0.0, 0.045, 0.0)

		var stage: int = int(state.crop_stage[idx])
		var w_val: int = int(state.water[idx])
		var dry: bool = (w_val == 0 and stage >= 1)
		var flooded: bool = (w_val >= 3)
		(info["flood_ring"] as MeshInstance3D).visible = flooded

		var skey: String = "%d_%d_%d" % [stage, 1 if dry else 0, 1 if flooded else 0]
		if str(info["state_key"]) != skey:
			info["state_key"] = skey
			_rebuild_tufts(info["tufts"] as Node3D, stage, dry, flooded, w_val > 0, idx)
			var tw: Tween = create_tween()
			(info["tufts"] as Node3D).scale = Vector3(0.60, 0.38, 0.60)
			tw.tween_property(info["tufts"] as Node3D, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _append_transformed_mesh(dst: SurfaceTool, src: ArrayMesh, xform: Transform3D) -> void:
	var arr: Array = src.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for vi: int in range(verts.size()):
		if norms.size() == verts.size():
			dst.set_normal((xform.basis * norms[vi]).normalized())
		dst.add_vertex(xform * verts[vi])


func _rebuild_tufts(tufts: Node3D, stage: int, dry: bool, flooded: bool, wet: bool, seed_i: int) -> void:
	for ch: Node in tufts.get_children():
		ch.queue_free()

	if stage <= 0:
		# Sculpted tilled paddy ridges + sprouting seed dots if watered.
		var fm: StandardMaterial3D = _furrow_wet_mat if wet else _furrow_mat
		for fz: float in [-0.20, 0.0, 0.20]:
			var row := MeshInstance3D.new()
			row.mesh = _furrow_mesh
			row.material_override = fm
			row.position = Vector3(0.0, 0.02, fz)
			tufts.add_child(row)
			if wet:
				for sx: float in [-0.18, 0.0, 0.18]:
					var sd := MeshInstance3D.new()
					sd.mesh = _seed_mesh
					sd.material_override = _young_mat
					sd.position = Vector3(sx, 0.048, fz)
					tufts.add_child(sd)
		return

	var clump_offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(-0.19, -0.17),
		Vector2(0.19, 0.16),
		Vector2(-0.18, 0.17),
		Vector2(0.19, -0.16),
	]
	var num_clumps: int = 3 if stage == 1 else 5
	var blades_per_clump: int = 4 if stage == 1 else (5 if stage == 2 else 6)
	var base_scale: float = 0.66 if stage == 1 else (0.96 if stage == 2 else 1.15)
	var leaf_mat: StandardMaterial3D = _wilt_mat if dry else (_young_mat if stage == 1 else (_lush_mat if stage == 2 else _ripe_stalk_mat))

	var blade_st := SurfaceTool.new()
	blade_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pan_st := SurfaceTool.new()
	pan_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_pans: bool = false

	for ci: int in range(num_clumps):
		var c_pos: Vector2 = clump_offsets[ci]
		var c_basis := Basis.IDENTITY
		var c_origin := Vector3(c_pos.x, 0.0, c_pos.y)
		if flooded:
			c_origin.y = 0.16
			c_basis = Basis.from_euler(Vector3(deg_to_rad(58.0), deg_to_rad(float((ci * 77 + seed_i * 19) % 360)), deg_to_rad(18.0)))
		var clump_xf := Transform3D(c_basis, c_origin)

		for bi: int in range(blades_per_clump):
			var ang: float = float(bi) * (TAU / float(blades_per_clump)) + float(ci + seed_i) * 0.43
			var droop: float = 34.0 if dry else (10.0 if stage == 1 else 16.0)
			var sc: float = base_scale * (0.86 + float((bi * 13 + ci * 7) % 10) * 0.032)
			var b_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(droop), ang, 0.0)).scaled(Vector3(sc, sc, sc))
			_append_transformed_mesh(blade_st, _blade_mesh, clump_xf * Transform3D(b_basis, Vector3.ZERO))

		if stage >= 2:
			has_pans = true
			var pan_count: int = 1 if stage == 2 else 2
			for pi: int in range(pan_count):
				var p_ang: float = float(pi) * PI + float(ci * 1.3 + seed_i * 0.7)
				var ps: float = 0.76 if stage == 2 else 1.06
				var p_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(28.0 if dry else 12.0), p_ang, 0.0)).scaled(Vector3(ps, ps, ps))
				_append_transformed_mesh(pan_st, _panicle_mesh, clump_xf * Transform3D(p_basis, Vector3(0.0, 0.34 * base_scale, 0.0)))

	var blades_mi := MeshInstance3D.new()
	blades_mi.mesh = blade_st.commit()
	blades_mi.material_override = leaf_mat
	tufts.add_child(blades_mi)

	if has_pans:
		var pan_mi := MeshInstance3D.new()
		pan_mi.mesh = pan_st.commit()
		pan_mi.material_override = _wilt_mat if dry else (_young_mat if stage == 2 else _panicle_gold_mat)
		tufts.add_child(pan_mi)

	if flooded:
		for bi: int in range(4):
			var bub := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.048
			bm.height = 0.072
			bub.mesh = bm
			bub.material_override = _bubble_mat
			var ba: float = float(bi) * TAU * 0.25 + float(seed_i)
			bub.position = Vector3(cos(ba) * 0.24, 0.28, sin(ba) * 0.24)
			tufts.add_child(bub)


func spawn_harvest_burst(world_pos: Vector3) -> void:
	var grain_mesh := CapsuleMesh.new()
	grain_mesh.radius = 0.038
	grain_mesh.height = 0.14
	for gi: int in range(10):
		var g := MeshInstance3D.new()
		g.mesh = grain_mesh
		g.material_override = _gold_fx_mat
		g.position = world_pos + Vector3(0.0, 0.30, 0.0)
		g.rotation_degrees = Vector3(float(gi * 37), float(gi * 52), 25.0)
		_fx_root.add_child(g)
		var ang: float = float(gi) * TAU / 10.0
		var dest: Vector3 = world_pos + Vector3(cos(ang) * 0.62, 1.10 + float(gi % 3) * 0.18, sin(ang) * 0.62)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(g, "position", dest, 0.50).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(g, "scale", Vector3(0.05, 0.05, 0.05), 0.50)
		tw.chain().tween_callback(g.queue_free)


func _process(delta: float) -> void:
	var t: float = Time.get_ticks_msec() * 0.0024
	for k: Variant in _crop_nodes.keys():
		var info: Dictionary = _crop_nodes[k]
		var ring: MeshInstance3D = info["flood_ring"]
		if ring.visible:
			ring.rotate_y(delta * 2.5)
		var tufts: Node3D = info["tufts"]
		tufts.rotation.z = sin(t + float(int(k)) * 0.85) * 0.048
