class_name PathOverlay3D
extends Node3D
## Playful diegetic ground highlights: reachable tile glow, stepping-stone path dots,
## adjacent dig/raise rings, selected tile lift beacon, and tutorial target halo.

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
	_reach_mat = _emissive(Color("#FFF0B8"), 0.36)
	_adj_mat = _emissive(Color("#FF9E64"), 0.50)
	_dot_mat = _emissive(Color("#FFF9E0"), 0.90)
	_dig_mat = _emissive(Color("#2D9CDB"), 0.85)
	_raise_mat = _emissive(Color("#E67A45"), 0.85)
	_tut_mat = _emissive(Color("#FFD154"), 0.95)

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
	tor.inner_radius = 0.40
	tor.outer_radius = 0.48
	_selected_ring.mesh = tor
	_selected_ring.material_override = _tut_mat
	_selected_ring.visible = false
	add_child(_selected_ring)


func _emissive(c: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.65
	m.roughness = 0.4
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

	var flat_box := BoxMesh.new()
	flat_box.size = Vector3(0.84, 0.035, 0.84)
	for r_idx: int in reachable_tiles:
		var plate := MeshInstance3D.new()
		plate.mesh = flat_box
		plate.material_override = _reach_mat
		plate.position = DioramaMetrics.tile_center_pos(r_idx, state) + Vector3(0.0, 0.035, 0.0)
		_reach_root.add_child(plate)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.36
	ring_mesh.outer_radius = 0.43
	for a_idx: int in adjacent_soil:
		var r_m := MeshInstance3D.new()
		r_m.mesh = ring_mesh
		r_m.material_override = _adj_mat
		r_m.position = DioramaMetrics.tile_center_pos(a_idx, state) + Vector3(0.0, 0.06, 0.0)
		_adj_root.add_child(r_m)

	# Stepping-stone path breadcrumbs + queued Dig/Raise stamps!
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.11
	dot_mesh.height = 0.10
	var stamp_cone := CylinderMesh.new()
	stamp_cone.top_radius = 0.04
	stamp_cone.bottom_radius = 0.22
	stamp_cone.height = 0.24
	for cmd_v: Variant in draft_plan:
		if not (cmd_v is TurnCommand):
			continue
		var cmd: TurnCommand = cmd_v
		var wpos: Vector3 = DioramaMetrics.tile_center_pos(cmd.target_idx, state)
		if cmd.kind == TurnCommand.Kind.MOVE:
			var dot := MeshInstance3D.new()
			dot.mesh = dot_mesh
			dot.material_override = _dot_mat
			dot.position = wpos + Vector3(0.0, 0.09, 0.0)
			_path_root.add_child(dot)
		elif cmd.is_action():
			var marker := MeshInstance3D.new()
			marker.mesh = stamp_cone
			marker.material_override = _dig_mat if cmd.kind == TurnCommand.Kind.DIG else _raise_mat
			marker.position = wpos + Vector3(0.0, 0.22, 0.0)
			if cmd.kind == TurnCommand.Kind.DIG:
				marker.rotation_degrees = Vector3(180.0, 0.0, 0.0)
			_stamp_root.add_child(marker)

	if selected_idx >= 0 and selected_idx < state.get_size():
		_selected_ring.visible = true
		_selected_ring.position = DioramaMetrics.tile_center_pos(selected_idx, state) + Vector3(0.0, 0.10, 0.0)
	else:
		_selected_ring.visible = false

	# Pulsing golden beacon ring for Live Tour / Tutorial targets!
	for h_idx: int in tutorial_highlights:
		var beacon := MeshInstance3D.new()
		var bt := TorusMesh.new()
		bt.inner_radius = 0.35
		bt.outer_radius = 0.49
		beacon.mesh = bt
		beacon.material_override = _tut_mat
		beacon.position = DioramaMetrics.tile_center_pos(h_idx, state) + Vector3(0.0, 0.14, 0.0)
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
	var pulse: float = 1.0 + sin(_time_acc * 5.2) * 0.09
	if _selected_ring != null and _selected_ring.visible:
		_selected_ring.scale = Vector3(pulse, 1.0, pulse)
	if _tut_root != null:
		for ch: Node in _tut_root.get_children():
			(ch as Node3D).scale = Vector3(pulse, 1.0, pulse)
			(ch as Node3D).position.y += sin(_time_acc * 4.0) * delta * 0.12
