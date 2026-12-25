class_name FarmerAvatar3D
extends Node3D
## Expressive articulated low-poly farmer character with 6 animation states:
## IDLE, WALK, DIG, CARRY_SOIL, CELEBRATE, DISAPPOINTED.
## Double-encoded colorblind-safe silhouette:
##   P1 (Terracotta #C85A32): conical bamboo sun hat + Diamond crest.
##   P2 (Deep Plum-Indigo #4A3F7A): wide flat brim hat + Circle crest.

enum AnimState {
	IDLE = 0,
	WALK = 1,
	DIG = 2,
	CARRY_SOIL = 3,
	CELEBRATE = 4,
	DISAPPOINTED = 5,
}

var player_id: int = SimTypes.PlayerId.P1
var anim_state: int = AnimState.IDLE
var _body_pivot: Node3D = null
var _head_pivot: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _shovel: Node3D = null
var _soil_mound: MeshInstance3D = null
var _anim_time: float = 0.0
var _one_shot_timer: float = 0.0
var _walk_tween: Tween = null


func setup(p_player_id: int) -> void:
	player_id = p_player_id
	for ch: Node in get_children():
		ch.queue_free()

	var is_p1: bool = (player_id == SimTypes.PlayerId.P1)
	var tunic_col: Color = Color("#C85A32") if is_p1 else Color("#4A3F7A")
	var hat_col: Color = Color("#E7C582") if is_p1 else Color("#B5AED8")
	var crest_col: Color = Color("#FFF4E2")

	var tunic_mat := StandardMaterial3D.new()
	tunic_mat.albedo_color = tunic_col
	tunic_mat.roughness = 0.72

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color("#C98F66")
	skin_mat.roughness = 0.80

	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = hat_col
	hat_mat.roughness = 0.82

	var crest_mat := StandardMaterial3D.new()
	crest_mat.albedo_color = crest_col
	crest_mat.emission_enabled = true
	crest_mat.emission = crest_col
	crest_mat.emission_energy_multiplier = 0.35

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color("#2C221D")

	# Soft ground shadow disc for crisp readability above stepped blocks
	var shadow := MeshInstance3D.new()
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = 0.25
	s_cyl.bottom_radius = 0.25
	s_cyl.height = 0.02
	shadow.mesh = s_cyl
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_color = Color(0.12, 0.09, 0.07, 0.38)
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow.material_override = sh_mat
	shadow.position = Vector3(0.0, 0.02, 0.0)
	add_child(shadow)

	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Tunic torso (chunky friendly toy-diorama proportions!)
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.17
	cap.height = 0.44
	cap.radial_segments = 10
	torso.mesh = cap
	torso.material_override = tunic_mat
	torso.position = Vector3(0.0, 0.30, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_body_pivot.add_child(torso)

	# Head pivot
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.56, 0.0)
	_body_pivot.add_child(_head_pivot)

	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.14
	hs.height = 0.26
	hs.radial_segments = 10
	hs.rings = 6
	head.mesh = hs
	head.material_override = skin_mat
	head.position = Vector3(0.0, 0.09, 0.0)
	_head_pivot.add_child(head)

	# Tiny expressive eyes
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.022
	eye_mesh.height = 0.044
	for ex: float in [-0.05, 0.05]:
		var eye := MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.material_override = dark_mat
		eye.position = Vector3(ex, 0.10, -0.125)
		_head_pivot.add_child(eye)

	# Distinct CVD-safe hat silhouettes!
	var hat := MeshInstance3D.new()
	var h_mesh := CylinderMesh.new()
	if is_p1:
		h_mesh.top_radius = 0.02
		h_mesh.bottom_radius = 0.30
		h_mesh.height = 0.18
	else:
		h_mesh.top_radius = 0.15
		h_mesh.bottom_radius = 0.28
		h_mesh.height = 0.11
	h_mesh.radial_segments = 12
	hat.mesh = h_mesh
	hat.material_override = hat_mat
	hat.position = Vector3(0.0, 0.23, 0.0)
	hat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_head_pivot.add_child(hat)

	# Crest badge (Diamond for P1, Circle for P2)
	var crest := MeshInstance3D.new()
	if is_p1:
		var db := BoxMesh.new()
		db.size = Vector3(0.11, 0.06, 0.11)
		crest.mesh = db
		crest.rotation_degrees = Vector3(0.0, 45.0, 0.0)
		crest.position = Vector3(0.0, 0.34, 0.0)
	else:
		var cc := TorusMesh.new()
		cc.inner_radius = 0.045
		cc.outer_radius = 0.075
		crest.mesh = cc
		crest.position = Vector3(0.0, 0.30, 0.0)
	crest.material_override = crest_mat
	_head_pivot.add_child(crest)

	# Arms
	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.20, 0.42, 0.0)
	_body_pivot.add_child(_arm_l)
	var al_m := MeshInstance3D.new()
	var arm_box := CapsuleMesh.new()
	arm_box.radius = 0.055
	arm_box.height = 0.26
	al_m.mesh = arm_box
	al_m.material_override = tunic_mat
	al_m.position = Vector3(0.0, -0.09, -0.06)
	_arm_l.add_child(al_m)

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.20, 0.42, 0.0)
	_body_pivot.add_child(_arm_r)
	var ar_m := MeshInstance3D.new()
	ar_m.mesh = arm_box
	ar_m.material_override = tunic_mat
	ar_m.position = Vector3(0.0, -0.09, -0.06)
	_arm_r.add_child(ar_m)

	# Wooden shovel held in right hand
	_shovel = Node3D.new()
	_shovel.position = Vector3(0.0, -0.14, -0.16)
	_arm_r.add_child(_shovel)
	var handle := MeshInstance3D.new()
	var h_cyl := CylinderMesh.new()
	h_cyl.top_radius = 0.022
	h_cyl.bottom_radius = 0.022
	h_cyl.height = 0.56
	handle.mesh = h_cyl
	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color("#7A5130")
	handle.material_override = wood_mat
	handle.rotation_degrees = Vector3(68.0, 0.0, 0.0)
	handle.position = Vector3(0.0, 0.0, -0.16)
	_shovel.add_child(handle)
	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, 0.025, 0.16)
	blade.mesh = bm
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#9FA5AB")
	iron_mat.metallic = 0.4
	iron_mat.roughness = 0.45
	blade.material_override = iron_mat
	blade.position = Vector3(0.0, -0.10, -0.44)
	blade.rotation_degrees = Vector3(22.0, 0.0, 0.0)
	_shovel.add_child(blade)

	# Carried soil mound (shown during CARRY_SOIL state!)
	_soil_mound = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.22
	_soil_mound.mesh = sm
	var soil_m := StandardMaterial3D.new()
	soil_m.albedo_color = Color("#B57444")
	_soil_mound.material_override = soil_m
	_soil_mound.position = Vector3(0.0, 0.48, -0.26)
	_soil_mound.visible = false
	_body_pivot.add_child(_soil_mound)


func set_anim(new_state: int, duration: float = 0.0) -> void:
	anim_state = new_state
	_anim_time = 0.0
	_one_shot_timer = duration
	if _soil_mound != null:
		_soil_mound.visible = (new_state == AnimState.CARRY_SOIL)


func face_toward(world_target: Vector3) -> void:
	var flat_dir: Vector3 = Vector3(world_target.x - global_position.x, 0.0, world_target.z - global_position.z)
	if flat_dir.length_squared() > 0.001:
		rotation.y = atan2(-flat_dir.x, -flat_dir.z)


func walk_to(world_dest: Vector3, duration: float = 0.24) -> void:
	if _walk_tween != null and _walk_tween.is_running():
		_walk_tween.kill()
	face_toward(world_dest)
	set_anim(AnimState.WALK, duration)
	var start_pos: Vector3 = position
	var peak_y: float = maxf(start_pos.y, world_dest.y) + 0.30
	_walk_tween = create_tween()
	_walk_tween.tween_method(func(t: float) -> void:
		var xz: Vector3 = start_pos.lerp(world_dest, t)
		var arc_y: float = lerpf(start_pos.y, world_dest.y, t) + sin(t * PI) * maxf(0.18, peak_y - lerpf(start_pos.y, world_dest.y, t))
		position = Vector3(xz.x, arc_y, xz.z)
	, 0.0, 1.0, duration).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	if _body_pivot == null:
		return
	_anim_time += delta
	if _one_shot_timer > 0.0:
		_one_shot_timer -= delta
		if _one_shot_timer <= 0.0 and anim_state != AnimState.CARRY_SOIL:
			anim_state = AnimState.IDLE

	match anim_state:
		AnimState.IDLE:
			_body_pivot.position.y = absf(sin(_anim_time * 2.2)) * 0.025
			_body_pivot.rotation = Vector3.ZERO
			_head_pivot.rotation = Vector3(0.0, sin(_anim_time * 0.9) * 0.12, 0.0)
			_arm_l.rotation.x = sin(_anim_time * 2.0) * 0.08
			_arm_r.rotation.x = -sin(_anim_time * 2.0) * 0.08
			_soil_mound.visible = false
		AnimState.WALK:
			_body_pivot.position.y = absf(sin(_anim_time * 16.0)) * 0.06
			_body_pivot.rotation = Vector3(0.12, 0.0, sin(_anim_time * 16.0) * 0.08)
			_head_pivot.rotation = Vector3.ZERO
			_arm_l.rotation.x = sin(_anim_time * 16.0) * 0.55
			_arm_r.rotation.x = -sin(_anim_time * 16.0) * 0.55
		AnimState.DIG:
			var swing: float = sin(_anim_time * 14.0)
			_body_pivot.position.y = maxf(0.0, -swing) * 0.04
			_body_pivot.rotation = Vector3(0.28 + swing * 0.18, 0.0, 0.0)
			_arm_r.rotation.x = -0.85 + swing * 1.15
			_arm_l.rotation.x = -0.45 + swing * 0.45
			_head_pivot.rotation = Vector3(0.20, 0.0, 0.0)
		AnimState.CARRY_SOIL:
			_soil_mound.visible = true
			_body_pivot.position.y = absf(sin(_anim_time * 4.5)) * 0.03
			_body_pivot.rotation = Vector3(-0.06, 0.0, 0.0)
			_arm_l.rotation.x = -1.15
			_arm_r.rotation.x = -1.15
			_head_pivot.rotation = Vector3.ZERO
		AnimState.CELEBRATE:
			_body_pivot.position.y = absf(sin(_anim_time * 11.0)) * 0.28
			_body_pivot.rotation = Vector3(0.0, _anim_time * 4.0, 0.0)
			_arm_l.rotation.x = -2.4
			_arm_r.rotation.x = -2.4
			_head_pivot.rotation = Vector3(-0.2, 0.0, 0.0)
		AnimState.DISAPPOINTED:
			_body_pivot.position.y = -0.05
			_body_pivot.rotation = Vector3(0.22, 0.0, 0.0)
			_head_pivot.rotation = Vector3(0.32, sin(_anim_time * 16.0) * 0.42, 0.0)
			_arm_l.rotation.x = 0.25
			_arm_r.rotation.x = 0.25
