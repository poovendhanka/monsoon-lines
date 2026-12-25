class_name FarmerAvatar3D
extends Node3D
## Handcrafted miniature low-poly farmer figurine with 6 expressive animation states:
## IDLE, WALK, DIG, CARRY_SOIL, CELEBRATE, DISAPPOINTED.
## Double-encoded colorblind-safe silhouettes:
##   P1 (Terracotta #C85A32): layered conical bamboo hat + brim trim + Diamond plaque.
##   P2 (Plum-Indigo #4A3F7A): wide pleated rain hat + crown band + Circle ring crest.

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
var _brow_l: MeshInstance3D = null
var _brow_r: MeshInstance3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _sash_tail: Node3D = null
var _shovel: Node3D = null
var _soil_mound: MeshInstance3D = null
var _basket_soil: MeshInstance3D = null
var _shadow_mesh: MeshInstance3D = null
var _anim_time: float = 0.0
var _one_shot_timer: float = 0.0
var _walk_tween: Tween = null
var _ghost_mode: bool = false


func setup(p_player_id: int) -> void:
	player_id = p_player_id
	for ch: Node in get_children():
		ch.queue_free()

	var is_p1: bool = (player_id == SimTypes.PlayerId.P1)
	var tunic_col: Color = Color("#C85A32") if is_p1 else Color("#4A3F7A")
	var tunic_trim_col: Color = Color("#8D381C") if is_p1 else Color("#2F2750")
	var sash_col: Color = Color("#F2C464") if is_p1 else Color("#A7D0E4")
	var scarf_col: Color = Color("#FBF1DF") if is_p1 else Color("#DFDCF2")
	var hat_col: Color = Color("#E7C37B") if is_p1 else Color("#B4AEDB")
	var hat_rim_col: Color = Color("#9B6E35") if is_p1 else Color("#5A5089")
	var trouser_col: Color = Color("#5E4B3E") if is_p1 else Color("#3E3B4B")
	var boot_col: Color = Color("#392820")
	var skin_col: Color = Color("#D0946A")

	var tunic_mat := _mat(tunic_col, 0.76)
	var trim_mat := _mat(tunic_trim_col, 0.80)
	var sash_mat := _mat(sash_col, 0.74)
	var scarf_mat := _mat(scarf_col, 0.84)
	var hat_mat := _mat(hat_col, 0.82)
	var hat_rim_mat := _mat(hat_rim_col, 0.88)
	var trouser_mat := _mat(trouser_col, 0.88)
	var boot_mat := _mat(boot_col, 0.65)
	var skin_mat := _mat(skin_col, 0.76)
	var wood_mat := _mat(Color("#7C5130"), 0.82)
	var bamboo_mat := _mat(Color("#C29D62"), 0.84)
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color("#9EA6AD")
	iron_mat.metallic = 0.55
	iron_mat.roughness = 0.36
	var soil_mat := _mat(Color("#A86A3B"), 0.92)
	var dark_mat := _mat(Color("#241B17"), 0.45)
	var glint_mat := StandardMaterial3D.new()
	glint_mat.albedo_color = Color("#FFFFFF")
	glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var blush_mat := _mat(Color("#D4765C"), 0.90)
	var crest_mat := StandardMaterial3D.new()
	crest_mat.albedo_color = Color("#FFF6E4")
	crest_mat.emission_enabled = true
	crest_mat.emission = Color("#FFF0CC")
	crest_mat.emission_energy_multiplier = 0.30

	# Soft radial contact shadow decal using GradientTexture2D (no hard disc edge!).
	_shadow_mesh = MeshInstance3D.new()
	var sq := PlaneMesh.new()
	sq.size = Vector2(0.76, 0.76)
	_shadow_mesh.mesh = sq
	var grad := Gradient.new()
	grad.set_color(0, Color(0.10, 0.07, 0.05, 0.44))
	grad.set_color(1, Color(0.10, 0.07, 0.05, 0.0))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	var sh_mat := StandardMaterial3D.new()
	sh_mat.albedo_texture = gtex
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mesh.material_override = sh_mat
	_shadow_mesh.position = Vector3(0.0, 0.022, 0.0)
	add_child(_shadow_mesh)

	_body_pivot = Node3D.new()
	add_child(_body_pivot)

	# Articulated legs & mud-ready ankle boots.
	_leg_l = _build_leg(Vector3(-0.085, 0.21, 0.0), trouser_mat, boot_mat)
	_leg_r = _build_leg(Vector3(0.085, 0.21, 0.0), trouser_mat, boot_mat)
	_body_pivot.add_child(_leg_l)
	_body_pivot.add_child(_leg_r)

	# Flared tunic lower skirt + rounded chest torso.
	var skirt := MeshInstance3D.new()
	var sk_m := CylinderMesh.new()
	sk_m.top_radius = 0.145
	sk_m.bottom_radius = 0.215
	sk_m.height = 0.20
	sk_m.radial_segments = 10
	skirt.mesh = sk_m
	skirt.material_override = tunic_mat
	skirt.position = Vector3(0.0, 0.24, 0.0)
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_body_pivot.add_child(skirt)

	var skirt_hem := MeshInstance3D.new()
	var sh_t := TorusMesh.new()
	sh_t.inner_radius = 0.185
	sh_t.outer_radius = 0.220
	sh_t.rings = 10
	sh_t.ring_segments = 6
	skirt_hem.mesh = sh_t
	skirt_hem.material_override = trim_mat
	skirt_hem.position = Vector3(0.0, 0.15, 0.0)
	_body_pivot.add_child(skirt_hem)

	var torso := MeshInstance3D.new()
	var tor_m := CylinderMesh.new()
	tor_m.top_radius = 0.135
	tor_m.bottom_radius = 0.16
	tor_m.height = 0.26
	tor_m.radial_segments = 10
	torso.mesh = tor_m
	torso.material_override = tunic_mat
	torso.position = Vector3(0.0, 0.42, 0.0)
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_body_pivot.add_child(torso)

	# Woven waist sash belt + fluttering knot tail.
	var belt := MeshInstance3D.new()
	var bt := TorusMesh.new()
	bt.inner_radius = 0.13
	bt.outer_radius = 0.175
	bt.rings = 12
	bt.ring_segments = 6
	belt.mesh = bt
	belt.material_override = sash_mat
	belt.position = Vector3(0.0, 0.32, 0.0)
	_body_pivot.add_child(belt)

	_sash_tail = Node3D.new()
	_sash_tail.position = Vector3(0.08, 0.32, 0.14)
	_body_pivot.add_child(_sash_tail)
	var knot := MeshInstance3D.new()
	var kb := SphereMesh.new()
	kb.radius = 0.045
	kb.height = 0.08
	knot.mesh = kb
	knot.material_override = sash_mat
	_sash_tail.add_child(knot)
	var rib := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(0.055, 0.16, 0.02)
	rib.mesh = rb
	rib.material_override = sash_mat
	rib.position = Vector3(0.02, -0.09, 0.02)
	rib.rotation_degrees = Vector3(18.0, 0.0, -14.0)
	_sash_tail.add_child(rib)

	# Draped neck collar / farmer towel (strong front-vs-back cue!).
	var scarf := MeshInstance3D.new()
	var sc_t := TorusMesh.new()
	sc_t.inner_radius = 0.095
	sc_t.outer_radius = 0.155
	sc_t.rings = 12
	sc_t.ring_segments = 6
	scarf.mesh = sc_t
	scarf.material_override = scarf_mat
	scarf.position = Vector3(0.0, 0.54, 0.0)
	_body_pivot.add_child(scarf)

	var scarf_end := MeshInstance3D.new()
	var se_m := BoxMesh.new()
	se_m.size = Vector3(0.085, 0.17, 0.03)
	scarf_end.mesh = se_m
	scarf_end.material_override = scarf_mat
	scarf_end.position = Vector3(-0.085, 0.45, -0.145)
	scarf_end.rotation_degrees = Vector3(-8.0, 0.0, 10.0)
	_body_pivot.add_child(scarf_end)

	# Woven bamboo back basket / soil hod.
	var basket := Node3D.new()
	basket.position = Vector3(0.0, 0.42, 0.185)
	basket.rotation_degrees = Vector3(10.0, 0.0, 0.0)
	_body_pivot.add_child(basket)
	var b_cyl := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.135
	bc.bottom_radius = 0.095
	bc.height = 0.22
	bc.radial_segments = 8
	b_cyl.mesh = bc
	b_cyl.material_override = bamboo_mat
	basket.add_child(b_cyl)
	var b_rim := MeshInstance3D.new()
	var br := TorusMesh.new()
	br.inner_radius = 0.115
	br.outer_radius = 0.145
	br.rings = 10
	br.ring_segments = 5
	b_rim.mesh = br
	b_rim.material_override = hat_rim_mat
	b_rim.position = Vector3(0.0, 0.105, 0.0)
	basket.add_child(b_rim)

	_basket_soil = MeshInstance3D.new()
	var bs_m := SphereMesh.new()
	bs_m.radius = 0.115
	bs_m.height = 0.12
	_basket_soil.mesh = bs_m
	_basket_soil.material_override = soil_mat
	_basket_soil.position = Vector3(0.0, 0.12, 0.0)
	_basket_soil.visible = false
	basket.add_child(_basket_soil)

	# Head pivot & expressive sculpted face.
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.56, 0.0)
	_body_pivot.add_child(_head_pivot)

	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.145
	hs.height = 0.27
	hs.radial_segments = 12
	hs.rings = 7
	head.mesh = hs
	head.material_override = skin_mat
	head.position = Vector3(0.0, 0.12, 0.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_head_pivot.add_child(head)

	# Tiny nose bead
	var nose := MeshInstance3D.new()
	var nm := SphereMesh.new()
	nm.radius = 0.024
	nm.height = 0.044
	nose.mesh = nm
	nose.material_override = skin_mat
	nose.position = Vector3(0.0, 0.105, -0.145)
	_head_pivot.add_child(nose)

	# Soft cheek blush & glossy dark eyes + specular catchlight.
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.024
	eye_mesh.height = 0.048
	var glint_mesh := SphereMesh.new()
	glint_mesh.radius = 0.008
	glint_mesh.height = 0.016
	var blush_mesh := SphereMesh.new()
	blush_mesh.radius = 0.028
	blush_mesh.height = 0.020
	var brow_mesh := BoxMesh.new()
	brow_mesh.size = Vector3(0.055, 0.015, 0.018)

	for side_i: int in [-1, 1]:
		var s: float = float(side_i)
		var eye := MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.material_override = dark_mat
		eye.position = Vector3(s * 0.052, 0.135, -0.128)
		_head_pivot.add_child(eye)

		var glint := MeshInstance3D.new()
		glint.mesh = glint_mesh
		glint.material_override = glint_mat
		glint.position = Vector3(s * 0.046, 0.145, -0.148)
		_head_pivot.add_child(glint)

		var blush := MeshInstance3D.new()
		blush.mesh = blush_mesh
		blush.material_override = blush_mat
		blush.position = Vector3(s * 0.088, 0.095, -0.108)
		blush.rotation_degrees = Vector3(0.0, -s * 32.0, 0.0)
		_head_pivot.add_child(blush)

		var brow := MeshInstance3D.new()
		brow.mesh = brow_mesh
		brow.material_override = dark_mat
		brow.position = Vector3(s * 0.054, 0.178, -0.124)
		_head_pivot.add_child(brow)
		if side_i < 0:
			_brow_l = brow
		else:
			_brow_r = brow

	# Layered CVD-safe woven hats with dark rim binding + chin cord.
	var hat_root := Node3D.new()
	hat_root.position = Vector3(0.0, 0.255, 0.025)
	hat_root.rotation_degrees = Vector3(-11.0, 0.0, 0.0)
	_head_pivot.add_child(hat_root)

	if is_p1:
		# P1: layered conical bamboo sun hat with woven rib ridge + diamond plaque!
		var cone_low := MeshInstance3D.new()
		var c1 := CylinderMesh.new()
		c1.top_radius = 0.135
		c1.bottom_radius = 0.34
		c1.height = 0.12
		c1.radial_segments = 14
		cone_low.mesh = c1
		cone_low.material_override = hat_mat
		cone_low.position = Vector3(0.0, 0.02, 0.0)
		cone_low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		hat_root.add_child(cone_low)

		var cone_top := MeshInstance3D.new()
		var c2 := CylinderMesh.new()
		c2.top_radius = 0.025
		c2.bottom_radius = 0.15
		c2.height = 0.12
		c2.radial_segments = 14
		cone_top.mesh = c2
		cone_top.material_override = hat_mat
		cone_top.position = Vector3(0.0, 0.13, 0.0)
		hat_root.add_child(cone_top)

		var rim := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = 0.315
		rm.outer_radius = 0.345
		rm.rings = 14
		rm.ring_segments = 6
		rim.mesh = rm
		rim.material_override = hat_rim_mat
		rim.position = Vector3(0.0, -0.035, 0.0)
		hat_root.add_child(rim)

		var crest := MeshInstance3D.new()
		var db := BoxMesh.new()
		db.size = Vector3(0.115, 0.055, 0.115)
		crest.mesh = db
		crest.rotation_degrees = Vector3(0.0, 45.0, 0.0)
		crest.position = Vector3(0.0, 0.205, 0.0)
		crest.material_override = crest_mat
		hat_root.add_child(crest)
	else:
		# P2: wide flat-brim rain hat with stepped crown band + circle ring crest!
		var brim := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.19
		bm.bottom_radius = 0.33
		bm.height = 0.075
		bm.radial_segments = 14
		brim.mesh = bm
		brim.material_override = hat_mat
		brim.position = Vector3(0.0, -0.01, 0.0)
		brim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		hat_root.add_child(brim)

		var crown := MeshInstance3D.new()
		var cr := CylinderMesh.new()
		cr.top_radius = 0.125
		cr.bottom_radius = 0.165
		cr.height = 0.12
		cr.radial_segments = 14
		crown.mesh = cr
		crown.material_override = hat_mat
		crown.position = Vector3(0.0, 0.08, 0.0)
		hat_root.add_child(crown)

		var band := MeshInstance3D.new()
		var bd := TorusMesh.new()
		bd.inner_radius = 0.145
		bd.outer_radius = 0.175
		bd.rings = 14
		bd.ring_segments = 5
		band.mesh = bd
		band.material_override = hat_rim_mat
		band.position = Vector3(0.0, 0.04, 0.0)
		hat_root.add_child(band)

		var crest := MeshInstance3D.new()
		var cc := TorusMesh.new()
		cc.inner_radius = 0.05
		cc.outer_radius = 0.085
		cc.rings = 12
		cc.ring_segments = 6
		crest.mesh = cc
		crest.position = Vector3(0.0, 0.15, 0.0)
		crest.material_override = crest_mat
		hat_root.add_child(crest)

	# Sleeved arms + rounded mitten hands.
	_arm_l = _build_arm(Vector3(-0.195, 0.49, 0.0), tunic_mat, skin_mat)
	_arm_r = _build_arm(Vector3(0.195, 0.49, 0.0), tunic_mat, skin_mat)
	_body_pivot.add_child(_arm_l)
	_body_pivot.add_child(_arm_r)

	# Detailed wooden spade/shovel (curved grip, metal ferrule collar, tapered blade).
	_shovel = Node3D.new()
	_shovel.position = Vector3(0.0, -0.17, -0.11)
	_arm_r.add_child(_shovel)

	var handle := MeshInstance3D.new()
	var h_cyl := CylinderMesh.new()
	h_cyl.top_radius = 0.020
	h_cyl.bottom_radius = 0.023
	h_cyl.height = 0.62
	h_cyl.radial_segments = 6
	handle.mesh = h_cyl
	handle.material_override = wood_mat
	handle.rotation_degrees = Vector3(68.0, 0.0, 0.0)
	handle.position = Vector3(0.0, 0.0, -0.19)
	_shovel.add_child(handle)

	var t_grip := MeshInstance3D.new()
	var tg := CylinderMesh.new()
	tg.top_radius = 0.022
	tg.bottom_radius = 0.022
	tg.height = 0.11
	t_grip.mesh = tg
	t_grip.material_override = hat_rim_mat
	t_grip.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	t_grip.position = Vector3(0.0, 0.11, 0.09)
	_shovel.add_child(t_grip)

	var ferrule := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.028
	fm.bottom_radius = 0.032
	fm.height = 0.08
	ferrule.mesh = fm
	ferrule.material_override = iron_mat
	ferrule.rotation_degrees = Vector3(68.0, 0.0, 0.0)
	ferrule.position = Vector3(0.0, -0.095, -0.44)
	_shovel.add_child(ferrule)

	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.155, 0.022, 0.19)
	blade.mesh = bm
	blade.material_override = iron_mat
	blade.position = Vector3(0.0, -0.135, -0.54)
	blade.rotation_degrees = Vector3(24.0, 0.0, 0.0)
	_shovel.add_child(blade)

	# Carried soil mound (front + back basket dirt appear in CARRY_SOIL).
	_soil_mound = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.165
	sm.height = 0.21
	sm.radial_segments = 8
	sm.rings = 5
	_soil_mound.mesh = sm
	_soil_mound.material_override = soil_mat
	_soil_mound.position = Vector3(0.0, 0.50, -0.26)
	_soil_mound.visible = false
	_body_pivot.add_child(_soil_mound)


func _build_leg(pos: Vector3, trouser_mat: StandardMaterial3D, boot_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	var leg := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.056
	lm.bottom_radius = 0.048
	lm.height = 0.16
	lm.radial_segments = 7
	leg.mesh = lm
	leg.material_override = trouser_mat
	leg.position = Vector3(0.0, -0.07, 0.0)
	pivot.add_child(leg)

	var boot := MeshInstance3D.new()
	var b_m := BoxMesh.new()
	b_m.size = Vector3(0.092, 0.082, 0.145)
	boot.mesh = b_m
	boot.material_override = boot_mat
	boot.position = Vector3(0.0, -0.17, -0.025)
	pivot.add_child(boot)
	return pivot


func _build_arm(pos: Vector3, sleeve_mat: StandardMaterial3D, skin_mat: StandardMaterial3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	var sleeve := MeshInstance3D.new()
	var sl := CylinderMesh.new()
	sl.top_radius = 0.052
	sl.bottom_radius = 0.044
	sl.height = 0.20
	sl.radial_segments = 7
	sleeve.mesh = sl
	sleeve.material_override = sleeve_mat
	sleeve.position = Vector3(0.0, -0.085, -0.03)
	sleeve.rotation_degrees = Vector3(22.0, 0.0, 0.0)
	pivot.add_child(sleeve)

	var hand := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.044
	hm.height = 0.082
	hand.mesh = hm
	hand.material_override = skin_mat
	hand.position = Vector3(0.0, -0.175, -0.075)
	pivot.add_child(hand)
	return pivot


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func set_ghost(enabled: bool) -> void:
	_ghost_mode = enabled
	_apply_ghost_recursive(self, enabled)


func _apply_ghost_recursive(node: Node, enabled: bool) -> void:
	if node is MeshInstance3D and node != _shadow_mesh:
		var mi: MeshInstance3D = node
		if mi.material_override is StandardMaterial3D:
			var sm: StandardMaterial3D = (mi.material_override as StandardMaterial3D).duplicate()
			if enabled:
				sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				sm.albedo_color.a = 0.50
			else:
				sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				sm.albedo_color.a = 1.0
			mi.material_override = sm
	for ch: Node in node.get_children():
		_apply_ghost_recursive(ch, enabled)


func set_anim(new_state: int, duration: float = 0.0) -> void:
	anim_state = new_state
	_anim_time = 0.0
	_one_shot_timer = duration
	var carrying: bool = (new_state == AnimState.CARRY_SOIL)
	if _soil_mound != null:
		_soil_mound.visible = carrying
	if _basket_soil != null:
		_basket_soil.visible = carrying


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
			var breath: float = sin(_anim_time * 2.2)
			_body_pivot.position.y = absf(breath) * 0.022
			_body_pivot.rotation = Vector3.ZERO
			_head_pivot.rotation = Vector3(0.0, sin(_anim_time * 0.85) * 0.14, 0.0)
			_leg_l.rotation.x = 0.0
			_leg_r.rotation.x = 0.0
			_arm_l.rotation.x = breath * 0.08
			_arm_r.rotation.x = -breath * 0.08
			_sash_tail.rotation.x = sin(_anim_time * 2.6) * 0.14
			_brow_l.rotation.z = 0.0
			_brow_r.rotation.z = 0.0
			if _soil_mound != null:
				_soil_mound.visible = false
			if _basket_soil != null:
				_basket_soil.visible = false
		AnimState.WALK:
			var stride: float = sin(_anim_time * 16.0)
			_body_pivot.position.y = absf(stride) * 0.055
			_body_pivot.rotation = Vector3(0.11, 0.0, stride * 0.07)
			_head_pivot.rotation = Vector3(-0.04, -stride * 0.08, 0.0)
			_leg_l.rotation.x = stride * 0.65
			_leg_r.rotation.x = -stride * 0.65
			_arm_l.rotation.x = -stride * 0.55
			_arm_r.rotation.x = stride * 0.55
			_sash_tail.rotation.x = 0.45 + absf(stride) * 0.35
			_brow_l.rotation.z = 0.0
			_brow_r.rotation.z = 0.0
		AnimState.DIG:
			var swing: float = sin(_anim_time * 14.0)
			_body_pivot.position.y = maxf(0.0, -swing) * 0.035
			_body_pivot.rotation = Vector3(0.28 + swing * 0.18, 0.0, 0.0)
			_arm_r.rotation.x = -0.85 + swing * 1.15
			_arm_l.rotation.x = -0.45 + swing * 0.45
			_leg_l.rotation.x = -0.18
			_leg_r.rotation.x = 0.22
			_head_pivot.rotation = Vector3(0.18, 0.0, 0.0)
			_brow_l.rotation.z = -0.22
			_brow_r.rotation.z = 0.22
		AnimState.CARRY_SOIL:
			if _soil_mound != null:
				_soil_mound.visible = true
			if _basket_soil != null:
				_basket_soil.visible = true
			_body_pivot.position.y = absf(sin(_anim_time * 4.5)) * 0.025
			_body_pivot.rotation = Vector3(-0.06, 0.0, 0.0)
			_arm_l.rotation.x = -1.12
			_arm_r.rotation.x = -1.12
			_leg_l.rotation.x = 0.0
			_leg_r.rotation.x = 0.0
			_head_pivot.rotation = Vector3.ZERO
			_brow_l.rotation.z = 0.0
			_brow_r.rotation.z = 0.0
		AnimState.CELEBRATE:
			_body_pivot.position.y = absf(sin(_anim_time * 11.0)) * 0.26
			_body_pivot.rotation = Vector3(0.0, _anim_time * 4.2, 0.0)
			_arm_l.rotation.x = -2.45
			_arm_r.rotation.x = -2.45
			_leg_l.rotation.x = 0.28
			_leg_r.rotation.x = -0.28
			_head_pivot.rotation = Vector3(-0.22, 0.0, 0.0)
			_brow_l.rotation.z = 0.22
			_brow_r.rotation.z = -0.22
		AnimState.DISAPPOINTED:
			_body_pivot.position.y = -0.04
			_body_pivot.rotation = Vector3(0.20, 0.0, 0.0)
			_head_pivot.rotation = Vector3(0.30, sin(_anim_time * 16.0) * 0.36, 0.0)
			_arm_l.rotation.x = 0.25
			_arm_r.rotation.x = 0.25
			_leg_l.rotation.x = 0.0
			_leg_r.rotation.x = 0.0
			_brow_l.rotation.z = -0.35
			_brow_r.rotation.z = 0.35
