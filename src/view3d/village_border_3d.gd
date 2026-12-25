class_name VillageBorder3D
extends Node3D
## Handcrafted miniature village border surrounding the 8x10 valley plinth:
## curved ringed coconut palms with coconuts & arched pinnate fronds, two
## thatched stilt huts (Terracotta P1 / Indigo P2 awnings), bamboo fences,
## riverside stones, reeds, and gliding low-poly valley birds.

const PALM_SWAY_SHADER: Shader = preload("res://src/view3d/shaders/palm_sway.gdshader")

var _palm_mats: Array[ShaderMaterial] = []
var _birds: Array[Dictionary] = []
var _frond_mesh: ArrayMesh = null
var _storm_cur: float = 0.0
var _time_acc: float = 0.0


func build_village(base_y: float) -> void:
	for ch: Node in get_children():
		ch.queue_free()
	_palm_mats.clear()
	_birds.clear()
	_frond_mesh = _build_arched_frond_mesh()

	# Curved coconut palms ringing outer apron corners (never occluding playable grid!)
	var palm_specs: Array[Dictionary] = [
		{"pos": Vector3(-4.26, base_y + 0.10, 5.10), "scale": 1.05, "yaw": 35.0},
		{"pos": Vector3(-3.35, base_y + 0.10, 5.26), "scale": 0.78, "yaw": -28.0},
		{"pos": Vector3(4.26, base_y + 0.10, 4.95), "scale": 1.00, "yaw": -125.0},
		{"pos": Vector3(-4.26, base_y + 0.10, -5.12), "scale": 0.96, "yaw": 120.0},
		{"pos": Vector3(4.26, base_y + 0.10, -5.05), "scale": 1.08, "yaw": -45.0},
		{"pos": Vector3(3.38, base_y + 0.10, -5.24), "scale": 0.76, "yaw": 68.0},
	]
	for pi: int in range(palm_specs.size()):
		var spec: Dictionary = palm_specs[pi]
		var palm := _make_curved_palm(pi)
		palm.position = spec["pos"]
		palm.rotation_degrees = Vector3(0.0, float(spec["yaw"]), 0.0)
		var sc: float = float(spec["scale"])
		palm.scale = Vector3(sc, sc, sc)
		add_child(palm)

	# Two charming miniature thatched stilt huts (one per farmer side).
	var hut_p1 := _make_stilt_hut(Color("#C85A32")) # Terracotta awning (south/P1)
	hut_p1.position = Vector3(2.90, base_y + 0.12, 5.20)
	hut_p1.rotation_degrees = Vector3(0.0, -18.0, 0.0)
	add_child(hut_p1)

	var hut_p2 := _make_stilt_hut(Color("#4A3F7A")) # Indigo awning (north/P2)
	hut_p2.position = Vector3(-2.85, base_y + 0.12, -5.18)
	hut_p2.rotation_degrees = Vector3(0.0, 162.0, 0.0)
	add_child(hut_p2)

	# Subtle bamboo fence runs along outer edges.
	_add_bamboo_fence(Vector3(-4.22, base_y + 0.12, 1.2), 0.0, 2.2)
	_add_bamboo_fence(Vector3(4.22, base_y + 0.12, -1.4), 0.0, 2.2)

	# Small hay stack & river stone clusters.
	_add_haystack(Vector3(1.90, base_y + 0.12, 5.24))
	_add_pebble_cluster(Vector3(-1.45, base_y + 0.12, 5.22))
	_add_pebble_cluster(Vector3(1.55, base_y + 0.12, -5.22))

	# Gliding valley birds circling softly above the diorama.
	_build_birds()


func set_storm_intensity(t: float) -> void:
	_storm_cur = clampf(t, 0.0, 1.0)
	for pm: ShaderMaterial in _palm_mats:
		pm.set_shader_parameter("storm_intensity", _storm_cur)


func _build_arched_frond_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 5
	var prev_l := Vector3(0.0, 0.0, -0.04)
	var prev_r := Vector3(0.0, 0.0, 0.04)
	for i: int in range(1, segs + 1):
		var t: float = float(i) / float(segs)
		var x: float = t * 1.08
		var y: float = sin(t * PI * 0.85) * 0.22 - t * t * 0.42
		var half_w: float = sin(t * PI) * 0.18 + 0.015
		var cur_l := Vector3(x, y, -half_w)
		var cur_r := Vector3(x, y, half_w)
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


func _make_curved_palm(idx: int) -> Node3D:
	var root := Node3D.new()
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color("#875C3B")
	trunk_mat.roughness = 0.90
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("#634129")
	ring_mat.roughness = 0.94

	# 6-segment curved ringed coconut trunk.
	var cur := Vector3.ZERO
	var lean_x: float = 0.08 + float(idx % 3) * 0.03
	for si: int in range(6):
		var t: float = float(si) / 5.0
		var seg_h: float = 0.30
		var r_bot: float = lerpf(0.14, 0.075, t)
		var r_top: float = lerpf(0.125, 0.068, t)
		var seg := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.bottom_radius = r_bot
		cm.top_radius = r_top
		cm.height = seg_h + 0.04
		cm.radial_segments = 7
		seg.mesh = cm
		seg.material_override = trunk_mat if (si % 2 == 0) else ring_mat
		var tilt: float = (float(si) * 5.2)
		seg.position = cur + Vector3(0.0, seg_h * 0.45, 0.0)
		seg.rotation_degrees = Vector3(0.0, 0.0, -tilt)
		root.add_child(seg)
		cur += Vector3(sin(deg_to_rad(tilt)) * seg_h * 0.92 + lean_x * 0.12, cos(deg_to_rad(tilt)) * seg_h * 0.92, 0.0)

	# 3 small dark coconuts nestled beneath the crown.
	var coco_mat := StandardMaterial3D.new()
	coco_mat.albedo_color = Color("#5A3E24")
	coco_mat.roughness = 0.85
	var coco_m := SphereMesh.new()
	coco_m.radius = 0.078
	coco_m.height = 0.15
	for ci: int in range(3):
		var a: float = float(ci) * TAU / 3.0
		var c := MeshInstance3D.new()
		c.mesh = coco_m
		c.material_override = coco_mat
		c.position = cur + Vector3(cos(a) * 0.09, -0.06, sin(a) * 0.09)
		root.add_child(c)

	# 7 arched pinnate fronds with vertex wind sway.
	var frond_mat := ShaderMaterial.new()
	frond_mat.shader = PALM_SWAY_SHADER
	frond_mat.set_shader_parameter("albedo_color", Color("#4B873C") if (idx % 2 == 0) else Color("#589641"))
	frond_mat.set_shader_parameter("sway_amount", 0.13)
	_palm_mats.append(frond_mat)

	var canopy := Node3D.new()
	canopy.position = cur
	root.add_child(canopy)
	for fi: int in range(7):
		var frond := MeshInstance3D.new()
		frond.mesh = _frond_mesh
		frond.material_override = frond_mat
		var ang: float = float(fi) * (360.0 / 7.0) + float(idx * 23)
		var lift: float = 12.0 if (fi % 2 == 0) else -6.0
		frond.rotation_degrees = Vector3(0.0, ang, lift)
		canopy.add_child(frond)
	return root


func _make_stilt_hut(accent_col: Color) -> Node3D:
	var hut := Node3D.new()
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("#E7D8BD")
	wall_mat.roughness = 0.90
	var thatch_mat := StandardMaterial3D.new()
	thatch_mat.albedo_color = Color("#B5894A")
	thatch_mat.roughness = 0.94
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#6D482C")
	wood_mat.roughness = 0.88
	var awning_mat := StandardMaterial3D.new()
	awning_mat.albedo_color = accent_col
	awning_mat.roughness = 0.78
	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color("#FFD685")
	win_mat.emission_enabled = true
	win_mat.emission = Color("#FFCA66")
	win_mat.emission_energy_multiplier = 0.35

	# Tiny timber stilts
	var stilt_m := CylinderMesh.new()
	stilt_m.top_radius = 0.04
	stilt_m.bottom_radius = 0.04
	stilt_m.height = 0.24
	for sx: float in [-0.34, 0.34]:
		for sz: float in [-0.24, 0.24]:
			var st := MeshInstance3D.new()
			st.mesh = stilt_m
			st.material_override = wood_mat
			st.position = Vector3(sx, 0.10, sz)
			hut.add_child(st)

	# Raised floor deck + cozy plaster walls
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.84, 0.50, 0.62)
	body.mesh = bm
	body.material_override = wall_mat
	body.position = Vector3(0.0, 0.44, 0.0)
	hut.add_child(body)

	# Warm glowing doorway window
	var win := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(0.20, 0.28, 0.04)
	win.mesh = wm
	win.material_override = win_mat
	win.position = Vector3(0.0, 0.38, -0.32)
	hut.add_child(win)

	# Player-colored front cloth awning!
	var awning := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.46, 0.04, 0.28)
	awning.mesh = am
	awning.material_override = awning_mat
	awning.position = Vector3(0.0, 0.58, -0.40)
	awning.rotation_degrees = Vector3(22.0, 0.0, 0.0)
	hut.add_child(awning)

	# Layered pitched thatch roof
	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.06
	rm.bottom_radius = 0.68
	rm.height = 0.48
	rm.radial_segments = 4
	roof.mesh = rm
	roof.material_override = thatch_mat
	roof.rotation_degrees = Vector3(0.0, 45.0, 0.0)
	roof.scale = Vector3(1.16, 1.0, 0.90)
	roof.position = Vector3(0.0, 0.90, 0.0)
	hut.add_child(roof)
	return hut


func _add_bamboo_fence(center: Vector3, yaw_deg: float, length: float) -> void:
	var f := Node3D.new()
	f.position = center
	f.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	add_child(f)
	var bam_mat := StandardMaterial3D.new()
	bam_mat.albedo_color = Color("#BFA065")
	bam_mat.roughness = 0.86
	var post_m := CylinderMesh.new()
	post_m.top_radius = 0.032
	post_m.bottom_radius = 0.038
	post_m.height = 0.34
	post_m.radial_segments = 6
	for pi: int in range(4):
		var pz: float = lerpf(-length * 0.5, length * 0.5, float(pi) / 3.0)
		var post := MeshInstance3D.new()
		post.mesh = post_m
		post.material_override = bam_mat
		post.position = Vector3(0.0, 0.16, pz)
		f.add_child(post)
	for ry: float in [0.12, 0.26]:
		var rail := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.022
		rm.bottom_radius = 0.022
		rm.height = length
		rm.radial_segments = 6
		rail.mesh = rm
		rail.material_override = bam_mat
		rail.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		rail.position = Vector3(0.0, ry, 0.0)
		f.add_child(rail)


func _add_haystack(pos: Vector3) -> void:
	var hs := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.06
	m.bottom_radius = 0.26
	m.height = 0.32
	m.radial_segments = 8
	hs.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#CFA752")
	mat.roughness = 0.94
	hs.material_override = mat
	hs.position = pos + Vector3(0.0, 0.14, 0.0)
	add_child(hs)


func _add_pebble_cluster(pos: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#7A736A")
	mat.roughness = 0.92
	var pm := SphereMesh.new()
	pm.radius = 0.14
	pm.height = 0.16
	pm.radial_segments = 6
	pm.rings = 3
	for off: Vector3 in [Vector3(0.0, 0.05, 0.0), Vector3(0.18, 0.03, 0.06), Vector3(-0.14, 0.04, -0.05)]:
		var p := MeshInstance3D.new()
		p.mesh = pm
		p.material_override = mat
		p.position = pos + off
		p.scale = Vector3(1.1, 0.72, 0.9)
		add_child(p)


func _build_birds() -> void:
	var bird_mat := StandardMaterial3D.new()
	bird_mat.albedo_color = Color("#FDFBF6")
	bird_mat.roughness = 0.65
	bird_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wing_m := BoxMesh.new()
	wing_m.size = Vector3(0.26, 0.02, 0.08)
	for bi: int in range(4):
		var pivot := Node3D.new()
		var wl := MeshInstance3D.new()
		wl.mesh = wing_m
		wl.material_override = bird_mat
		wl.position = Vector3(-0.12, 0.0, 0.0)
		pivot.add_child(wl)
		var wr := MeshInstance3D.new()
		wr.mesh = wing_m
		wr.material_override = bird_mat
		wr.position = Vector3(0.12, 0.0, 0.0)
		pivot.add_child(wr)
		add_child(pivot)
		_birds.append({
			"node": pivot,
			"wl": wl,
			"wr": wr,
			"angle": float(bi) * TAU * 0.25,
			"radius": 4.9 + float(bi % 2) * 0.85,
			"height": 2.9 + float(bi % 2) * 0.7,
			"speed": 0.30 + float(bi % 3) * 0.07,
		})


func _process(delta: float) -> void:
	_time_acc += delta
	for b: Dictionary in _birds:
		var ang: float = float(b["angle"]) + _time_acc * float(b["speed"]) * (1.0 + _storm_cur * 1.4)
		var r: float = float(b["radius"]) + _storm_cur * 3.8
		var y: float = float(b["height"]) + sin(_time_acc * 1.5 + float(b["angle"])) * 0.22 + _storm_cur * 2.2
		var node: Node3D = b["node"]
		node.position = Vector3(cos(ang) * r, y, sin(ang) * r * 1.15)
		node.rotation = Vector3(0.0, -ang, 0.16)
		node.visible = (_storm_cur < 0.72)
		var flap: float = sin(_time_acc * 9.0 + float(b["angle"]) * 3.0) * 0.48
		(b["wl"] as MeshInstance3D).rotation.z = flap
		(b["wr"] as MeshInstance3D).rotation.z = -flap
