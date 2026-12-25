class_name PathOverlay3D
extends Node3D
## Delicate translucent glass ground highlights: soft reachable glow rings,
## stepping-stone path dots, subtle adjacent edit halos, sculpted Dig/Raise
## chevrons, and pulsing tutorial beacon.

var _reach_root: Node3D = null
var _adj_root: Node3D = null
var _path_root: Node3D = null
var _stamp_root: Node3D = null
var _tut_root: Node3D = null

var _reach_mat: StandardMaterial3D = null
var _adj_mat: StandardMaterial3D = null
var _dot_mat: StandardMaterial3D = null
var _dig_mat: StandardMaterial3D = null
var _raise_mat: StandardMaterial3D = null
var _tut_mat: StandardMaterial3D = null
var _selected_ring: MeshInstance3D = null
var _time_acc: float = 0.0


func _ready() -> void:
	_reach_mat = _emissive(Color("#FFF6DC"), 0.16, 0.34)
	_adj_mat = _emissive(Color("#F08A4E"), 0.64, 0.56)
	_dot_mat = _emissive(Color("#FFFBF0"), 0.90, 0.65)
	_dig_mat = _emissive(Color("#2D95C4"), 0.88, 0.55)
	_raise_mat = _emissive(Color("#D46738"), 0.88, 0.55)
	_tut_mat = _emissive(Color("#F4BF3E"), 0.90, 0.85)

	_reach_root = Node3D.new()
	_adj_root = Node3D.new()
	_path_root = Node3D.new()
	_stamp_root = Node3D.new()
	_tut_root = Node3D.new()
	add_child(_reach_root)
	add_child(_adj_root)
	add_child(_path_root)
	add_child(_stamp_root)
	add_child(_tut_root)

	_selected_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.41
	tor.outer_radius = 0.46
	tor.rings = 24
	tor.ring_segments = 6
	_selected_ring.mesh = tor
	_selected_ring.material_override = _emissive(Color("#FFFFFF"), 0.88, 0.72)
	_selected_ring.visible = false
	add_child(_selected_ring)


func _emissive(c: Color, alpha: float, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.roughness = 0.32
	return m


func _clear_node(n: Node3D) -> void:
	if n == null:
		return
	for ch: Node in n.get_children():
		ch.queue_free()


func show_planning_overlays(
	state: GameState,
	reachable_tiles: PackedInt32Array,
	adjacent_soil: PackedInt32Array,
	draft_plan: Array,
	selected_idx: int,
	tutorial_highlights: Array[int]
) -> void:
	_clear_node(_reach_root)
	_clear_node(_adj_root)
	_clear_node(_path_root)
	_clear_node(_stamp_root)
	_clear_node(_tut_root)

	# Delicate frosted-glass halo plates on reachable tiles (no chunky opaque yellow squares!).
	var reach_ring := TorusMesh.new()
	reach_ring.inner_radius = 0.32
	reach_ring.outer_radius = 0.39
	reach_ring.rings = 20
	reach_ring.ring_segments = 5
	for r_idx: int in reachable_tiles:
		var plate := MeshInstance3D.new()
		plate.mesh = reach_ring
		plate.material_override = _reach_mat
		plate.position = DioramaMetrics.tile_center_pos(r_idx, state) + Vector3(0.0, 0.036, 0.0)
		_reach_root.add_child(plate)

	var adj_ring := TorusMesh.new()
	adj_ring.inner_radius = 0.39
	adj_ring.outer_radius = 0.43
	adj_ring.rings = 22
	adj_ring.ring_segments = 5
	for a_idx: int in adjacent_soil:
		var r_m := MeshInstance3D.new()
		r_m.mesh = adj_ring
		r_m.material_override = _adj_mat
		r_m.position = DioramaMetrics.tile_center_pos(a_idx, state) + Vector3(0.0, 0.055, 0.0)
		_adj_root.add_child(r_m)

	# Stepping-stone path pearls + clean floating Dig/Raise chevrons!
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.095
	dot_mesh.height = 0.07
	dot_mesh.radial_segments = 10
	dot_mesh.rings = 5
	var stamp_cone := CylinderMesh.new()
	stamp_cone.top_radius = 0.03
	stamp_cone.bottom_radius = 0.19
	stamp_cone.height = 0.22
	stamp_cone.radial_segments = 8
	for cmd_v: Variant in draft_plan:
		if not (cmd_v is TurnCommand):
			continue
		var cmd: TurnCommand = cmd_v
		var wpos: Vector3 = DioramaMetrics.tile_center_pos(cmd.target_idx, state)
		if cmd.kind == TurnCommand.Kind.MOVE:
			var dot := MeshInstance3D.new()
			dot.mesh = dot_mesh
			dot.material_override = _dot_mat
			dot.position = wpos + Vector3(0.0, 0.075, 0.0)
			_path_root.add_child(dot)
		elif cmd.is_action():
			var marker := MeshInstance3D.new()
			marker.mesh = stamp_cone
			marker.material_override = _dig_mat if cmd.kind == TurnCommand.Kind.DIG else _raise_mat
			marker.position = wpos + Vector3(0.0, 0.24, 0.0)
			if cmd.kind == TurnCommand.Kind.DIG:
				marker.rotation_degrees = Vector3(180.0, 0.0, 0.0)
			_stamp_root.add_child(marker)

	if selected_idx >= 0 and selected_idx < state.get_size():
		_selected_ring.visible = true
		_selected_ring.position = DioramaMetrics.tile_center_pos(selected_idx, state) + Vector3(0.0, 0.095, 0.0)
	else:
		_selected_ring.visible = false

	# Soft pulsing amber beacon halo for Tutorial / Live Tour targets.
	var tut_tor := TorusMesh.new()
	tut_tor.inner_radius = 0.37
	tut_tor.outer_radius = 0.45
	tut_tor.rings = 24
	tut_tor.ring_segments = 6
	for h_idx: int in tutorial_highlights:
		var beacon := MeshInstance3D.new()
		beacon.mesh = tut_tor
		beacon.material_override = _tut_mat
		beacon.position = DioramaMetrics.tile_center_pos(h_idx, state) + Vector3(0.0, 0.12, 0.0)
		_tut_root.add_child(beacon)


func clear_all() -> void:
	_clear_node(_reach_root)
	_clear_node(_adj_root)
	_clear_node(_path_root)
	_clear_node(_stamp_root)
	_clear_node(_tut_root)
	if _selected_ring != null:
		_selected_ring.visible = false


func _process(delta: float) -> void:
	_time_acc += delta
	var pulse: float = 1.0 + sin(_time_acc * 4.4) * 0.075
	if _selected_ring != null and _selected_ring.visible:
		_selected_ring.scale = Vector3(pulse, 1.0, pulse)
	if _tut_root != null:
		for ch: Node in _tut_root.get_children():
			(ch as Node3D).scale = Vector3(pulse, 1.0, pulse)
			(ch as Node3D).position.y += sin(_time_acc * 3.8) * delta * 0.09
