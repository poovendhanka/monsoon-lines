class_name PathOverlay3D
extends Node3D
## Clean translucent planning & preview overlays: subtle reachable cues,
## vivid adjacent edit halos, connected MOVE path ribbon, queued -1/+1 Label3D
## badges, and Preview outcome callout badges (HARVEST, GROW, FLOOD!, DRY, ERODE).

var _reach_root: Node3D = null
var _adj_root: Node3D = null
var _path_root: Node3D = null
var _stamp_root: Node3D = null
var _tut_root: Node3D = null
var _outcome_root: Node3D = null

var _reach_mat: StandardMaterial3D = null
var _adj_mat: StandardMaterial3D = null
var _dot_mat: StandardMaterial3D = null
var _ribbon_mat: StandardMaterial3D = null
var _dig_mat: StandardMaterial3D = null
var _raise_mat: StandardMaterial3D = null
var _tut_mat: StandardMaterial3D = null
var _selected_ring: MeshInstance3D = null
var _time_acc: float = 0.0


func _ready() -> void:
	# Much calmer reachable rings so the terrain stays clean and adjacent edit tiles pop!
	_reach_mat = _emissive(Color("#FFF6DC"), 0.08, 0.24)
	_adj_mat = _emissive(Color("#F08A4E"), 0.72, 0.62)
	_dot_mat = _emissive(Color("#FFFBF0"), 0.94, 0.72)
	_ribbon_mat = _emissive(Color("#69B46B"), 0.80, 0.50)
	_dig_mat = _emissive(Color("#2D95C4"), 0.92, 0.55)
	_raise_mat = _emissive(Color("#D46738"), 0.92, 0.55)
	_tut_mat = _emissive(Color("#F4BF3E"), 0.92, 0.88)

	_reach_root = Node3D.new()
	_adj_root = Node3D.new()
	_path_root = Node3D.new()
	_stamp_root = Node3D.new()
	_tut_root = Node3D.new()
	_outcome_root = Node3D.new()
	add_child(_reach_root)
	add_child(_adj_root)
	add_child(_path_root)
	add_child(_stamp_root)
	add_child(_tut_root)
	add_child(_outcome_root)

	_selected_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.41
	tor.outer_radius = 0.47
	tor.rings = 24
	tor.ring_segments = 6
	_selected_ring.mesh = tor
	_selected_ring.material_override = _emissive(Color("#FFFFFF"), 0.92, 0.78)
	_selected_ring.visible = false
	add_child(_selected_ring)


func _emissive(c: Color, alpha: float, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.roughness = 0.30
	return m


func _clear_node(n: Node3D) -> void:
	if n == null:
		return
	for ch: Node in n.get_children():
		ch.queue_free()


func _make_badge_label(text: String, fill_col: Color, outline_col: Color, pos: Vector3, fsize: int = 48) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = fsize
	lbl.pixel_size = 0.0080
	lbl.modulate = fill_col
	lbl.outline_modulate = outline_col
	lbl.outline_size = 14
	lbl.position = pos
	return lbl


func show_planning_overlays(
	state: GameState,
	reachable_tiles: PackedInt32Array,
	adjacent_soil: PackedInt32Array,
	draft_plan: Array,
	selected_idx: int,
	tutorial_highlights: Array[int],
	start_pos_idx: int = -1
) -> void:
	_clear_node(_reach_root)
	_clear_node(_adj_root)
	_clear_node(_path_root)
	_clear_node(_stamp_root)
	_clear_node(_tut_root)
	_clear_node(_outcome_root)

	# Soft translucent rings on walkable tiles (subtle so terrain stays calm!).
	var reach_ring := TorusMesh.new()
	reach_ring.inner_radius = 0.35
	reach_ring.outer_radius = 0.39
	reach_ring.rings = 18
	reach_ring.ring_segments = 4
	for r_idx: int in reachable_tiles:
		var plate := MeshInstance3D.new()
		plate.mesh = reach_ring
		plate.material_override = _reach_mat
		plate.position = DioramaMetrics.tile_center_pos(r_idx, state) + Vector3(0.0, 0.036, 0.0)
		_reach_root.add_child(plate)

	var adj_ring := TorusMesh.new()
	adj_ring.inner_radius = 0.39
	adj_ring.outer_radius = 0.44
	adj_ring.rings = 22
	adj_ring.ring_segments = 5
	for a_idx: int in adjacent_soil:
		var r_m := MeshInstance3D.new()
		r_m.mesh = adj_ring
		r_m.material_override = _adj_mat
		r_m.position = DioramaMetrics.tile_center_pos(a_idx, state) + Vector3(0.0, 0.058, 0.0)
		_adj_root.add_child(r_m)

	# Connected green stepping-stone path ribbon + crisp -1 / +1 Dig/Raise badges!
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.095
	dot_mesh.height = 0.065
	dot_mesh.radial_segments = 10
	dot_mesh.rings = 5
	var edit_ring := TorusMesh.new()
	edit_ring.inner_radius = 0.31
	edit_ring.outer_radius = 0.40
	edit_ring.rings = 20
	edit_ring.ring_segments = 5

	var prev_walk_idx: int = start_pos_idx
	var queued_counts: Dictionary = {}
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
			if prev_walk_idx >= 0 and prev_walk_idx != cmd.target_idx:
				var p0: Vector3 = DioramaMetrics.tile_center_pos(prev_walk_idx, state) + Vector3(0.0, 0.09, 0.0)
				var p1: Vector3 = wpos + Vector3(0.0, 0.09, 0.0)
				var seg := MeshInstance3D.new()
				var box_m := BoxMesh.new()
				var dist: float = p0.distance_to(p1)
				box_m.size = Vector3(0.11, 0.03, maxf(0.1, dist))
				seg.mesh = box_m
				seg.material_override = _ribbon_mat
				seg.look_at_from_position((p0 + p1) * 0.5, p1, Vector3.UP)
				_path_root.add_child(seg)
			prev_walk_idx = cmd.target_idx
		elif cmd.is_action():
			var delta_v: int = -1 if cmd.kind == TurnCommand.Kind.DIG else 1
			queued_counts[cmd.target_idx] = int(queued_counts.get(cmd.target_idx, 0)) + delta_v

	for t_idx_v: Variant in queued_counts.keys():
		var t_idx: int = int(t_idx_v)
		var net: int = int(queued_counts[t_idx_v])
		if net == 0:
			continue
		var wpos: Vector3 = DioramaMetrics.tile_center_pos(t_idx, state)
		var is_dig: bool = (net < 0)
		var ring_m := MeshInstance3D.new()
		ring_m.mesh = edit_ring
		ring_m.material_override = _dig_mat if is_dig else _raise_mat
		ring_m.position = wpos + Vector3(0.0, 0.08, 0.0)
		_stamp_root.add_child(ring_m)
		var txt: String = "%d" % net if is_dig else "+%d" % net
		var fill_c: Color = Color("#F0FAFF") if is_dig else Color("#FFF4EC")
		var out_c: Color = Color("#134B69") if is_dig else Color("#7E2F14")
		_stamp_root.add_child(_make_badge_label(txt, fill_c, out_c, wpos + Vector3(0.0, 0.46, 0.0), 56))

	if selected_idx >= 0 and selected_idx < state.get_size():
		_selected_ring.visible = true
		_selected_ring.position = DioramaMetrics.tile_center_pos(selected_idx, state) + Vector3(0.0, 0.095, 0.0)
	else:
		_selected_ring.visible = false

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


## Shows crisp floating outcome badges right over affected tiles during Preview mode.
func show_preview_outcomes(preview_res: RoundResult) -> void:
	_clear_node(_outcome_root)
	if preview_res == null or preview_res.state == null:
		return
	var st: GameState = preview_res.state
	var per_tile: Dictionary = {} # tile_idx -> {txt, fill, out, prio}
	for ev: SimEvent in preview_res.events:
		var idx: int = ev.to_idx
		if idx < 0 or idx >= st.get_size():
			continue
		var entry: Dictionary = {}
		match ev.kind:
			SimTypes.EventKind.FIELD_HARVEST:
				entry = {"txt": "HARVEST", "fill": Color("#FFE88A"), "out": Color("#5B3A08"), "prio": 6}
			SimTypes.EventKind.FIELD_FLOOD:
				entry = {"txt": "FLOOD!", "fill": Color("#FFD3CE"), "out": Color("#7F1D1D"), "prio": 5}
			SimTypes.EventKind.BUND_BREAK:
				entry = {"txt": "BREAK −2", "fill": Color("#FFE0B8"), "out": Color("#6B260C"), "prio": 4}
			SimTypes.EventKind.BUND_STRESS:
				entry = {"txt": "CRACK", "fill": Color("#FFEBB5"), "out": Color("#6B420B"), "prio": 3}
			SimTypes.EventKind.EROSION:
				entry = {"txt": "ERODE −1", "fill": Color("#E0F2FF"), "out": Color("#14425E"), "prio": 2}
			SimTypes.EventKind.FIELD_GROW:
				entry = {"txt": "GROW", "fill": Color("#DCFAD2"), "out": Color("#1E4D1B"), "prio": 2}
			SimTypes.EventKind.FIELD_DRY:
				entry = {"txt": "DRY", "fill": Color("#FDECD2"), "out": Color("#69461E"), "prio": 1}
		if not entry.is_empty():
			if not per_tile.has(idx) or int(entry["prio"]) > int(per_tile[idx]["prio"]):
				per_tile[idx] = entry
	for t_idx_v: Variant in per_tile.keys():
		var t_idx: int = int(t_idx_v)
		var info: Dictionary = per_tile[t_idx_v]
		var wpos: Vector3 = DioramaMetrics.tile_center_pos(t_idx, st)
		var wy: float = DioramaMetrics.water_surface_y(int(st.tile_height[t_idx]), int(st.water[t_idx]))
		_outcome_root.add_child(_make_badge_label(
			str(info["txt"]),
			info["fill"] as Color,
			info["out"] as Color,
			Vector3(wpos.x, maxf(wpos.y, wy) + 0.52, wpos.z),
			44
		))


func clear_all() -> void:
	_clear_node(_reach_root)
	_clear_node(_adj_root)
	_clear_node(_path_root)
	_clear_node(_stamp_root)
	_clear_node(_tut_root)
	_clear_node(_outcome_root)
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
