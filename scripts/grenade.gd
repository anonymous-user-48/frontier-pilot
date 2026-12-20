extends RigidBody3D
# Grenade launcher projectile: arc, explode with splash on contact.

var life := 4.0
var exploded := false
# Blast tuning. Defaults are the thrown frag; the grenade
# launcher sets a bigger AOE (radius + damage) when it fires.
var blast_radius := 5.0
var blast_damage := 90.0
var blast_edge_damage := 20.0
var rocket := false  # RPG-7 warhead: fast, flat, smoke trail
var molotov := false  # breaks into a burning fire zone (DoT)
var smoke := false
var arc_star := false
var gravity_star := false
var gravity_t := -1.0  # stuck gravity well timer; expires, never explodes
var stuck := false
var fuse_t := -1.0  # pops a smoke cloud blocking enemy LOS
var source_weapon := "frag"  # profile kill attribution
var direct_body: Node = null  # dummy the projectile physically hit
# Burn-card ordnance / amps (Logan 2026-12-19)
var mine := false  # Personal Alarm: sticks, proximity trigger
var satchel := false  # Surplus Satchels: sticks, remote detonate
var amped_smoke := false  # Amped Smoke: cloud damages + reveals
var homing := false  # Amped Auto GL magnetised grenades
var arm_t := 0.0  # mine arming delay after sticking
var smoke_t := 0.0
var smoke_tick := 0.0
var smoke_pos := Vector3.ZERO
var fire_t := 0.0
var fire_tick := 0.0
var fire_pos := Vector3.ZERO

func _ready() -> void:
	if mine or satchel:
		life = 60.0  # placed charges persist; expiry detonates
	if satchel:
		add_to_group("burn_satchel")
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.09
	col.shape = shape
	add_child(col)
	if mine:
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 0.16; dm.bottom_radius = 0.19; dm.height = 0.07; dm.radial_segments = 16
		var dmat := StandardMaterial3D.new()
		dmat.albedo_color = Color(0.16, 0.18, 0.20)
		dm.material = dmat
		disc.mesh = dm
		add_child(disc)
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.04; em.height = 0.08
		var emat := StandardMaterial3D.new()
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.albedo_color = Color(1.0, 0.2, 0.15)
		em.material = emat
		eye.mesh = em
		eye.position = Vector3(0, 0.06, 0)
		add_child(eye)
	elif satchel:
		var pack := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.30, 0.10, 0.21)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.30, 0.32, 0.22)
		pm.material = pmat
		pack.mesh = pm
		add_child(pack)
		var charge := MeshInstance3D.new()
		var cm2 := BoxMesh.new()
		cm2.size = Vector3(0.15, 0.05, 0.09)
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.albedo_color = Color(0.95, 0.45, 0.12)
		cm2.material = cmat
		charge.mesh = cm2
		charge.position = Vector3(0, 0.07, 0)
		add_child(charge)
	elif molotov or smoke:
		var bottle := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.03; bm.bottom_radius = 0.045; bm.height = 0.22; bm.radial_segments = 12
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.25, 0.45, 0.25) if molotov else Color(0.45, 0.48, 0.5)
		bm.material = bmat
		bottle.mesh = bm
		add_child(bottle)
		if molotov:
			var rag := MeshInstance3D.new()
			var rm := SphereMesh.new()
			rm.radius = 0.035; rm.height = 0.07
			var rmat := StandardMaterial3D.new()
			rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rmat.albedo_color = Color(1.0, 0.55, 0.15)
			rm.material = rmat
			rag.mesh = rm
			rag.position = Vector3(0, 0.14, 0)
			add_child(rag)
	elif rocket:
		gravity_scale = 0.0  # rocket: straight flight, no drop
		continuous_cd = 1  # cast-ray CCD: fast rocket must not tunnel
		linear_damp = 0.0
		var olive := StandardMaterial3D.new()
		olive.albedo_color = Color(0.32, 0.38, 0.22)
		var body := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.085; cm.bottom_radius = 0.095; cm.height = 0.48; cm.radial_segments = 12
		cm.material = olive
		body.mesh = cm
		body.rotation.x = PI / 2.0
		add_child(body)
		var tip := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.005; tm.bottom_radius = 0.085; tm.height = 0.26; tm.radial_segments = 12
		tm.material = olive
		tip.mesh = tm
		tip.rotation.x = -PI / 2.0
		tip.position = Vector3(0, 0, -0.37)
		add_child(tip)
		# No fins (Logan): thick tail/motor section instead.
		var tail := MeshInstance3D.new()
		var tlm := CylinderMesh.new()
		tlm.top_radius = 0.115; tlm.bottom_radius = 0.095; tlm.height = 0.20; tlm.radial_segments = 12
		tlm.material = olive
		tail.mesh = tlm
		tail.rotation.x = PI / 2.0
		tail.position = Vector3(0, 0, 0.30)
		add_child(tail)
		var smoke := CPUParticles3D.new()
		smoke.amount = 90
		smoke.lifetime = 1.1
		smoke.direction = Vector3(0, 0, 1)
		smoke.spread = 12.0
		smoke.initial_velocity_min = 2.0
		smoke.initial_velocity_max = 4.0
		smoke.gravity = Vector3(0, 0.6, 0)
		smoke.scale_amount_min = 0.05
		smoke.scale_amount_max = 0.12
		smoke.color = Color(0.85, 0.85, 0.85, 0.55)
		var quad := QuadMesh.new()
		quad.size = Vector2(1, 1)
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.albedo_color = Color(0.85, 0.85, 0.85, 0.55)
		qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		quad.material = qm
		smoke.mesh = quad
		smoke.position = Vector3(0, 0, 0.3)
		add_child(smoke)
	else:
		var mesh := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.3, 0.35, 0.2)
		sm.material = m
		mesh.mesh = sm
		add_child(mesh)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body)

func _physics_process(delta: float) -> void:
	if rocket and linear_velocity.length() > 3.0:
		look_at(global_position + linear_velocity, Vector3.UP)
	if homing and not exploded and not stuck:
		# Magnetised grenade: slight steer toward nearest enemy
		# dummy/peer within 12m, speed preserved.
		var best: Node3D = null
		var best_d := 12.0
		for d in get_tree().get_nodes_in_group("dummy"):
			var dn := d as Node3D
			if dn == null or not dn.is_visible_in_tree():
				continue
			var dd := global_position.distance_to(dn.global_position)
			if dd < best_d:
				best_d = dd; best = dn
		if best and linear_velocity.length() > 3.0:
			var want := (best.global_position + Vector3(0, 0.4, 0) - global_position).normalized() * linear_velocity.length()
			linear_velocity = linear_velocity.lerp(want, clampf(delta * 1.6, 0.0, 1.0))

func _process(delta: float) -> void:
	if fuse_t > 0.0:
		fuse_t -= delta
		visible = int(fuse_t * 12.0) % 2 == 0
		if fuse_t <= 0.0 and not exploded:
			exploded = true; visible = true; _explode.call_deferred()
		return
	if gravity_star:
		# Gravity Star (Logan 2026-12-19): sticks on impact, pulls
		# enemies in for a few seconds, then expires. NO explosion,
		# no blast damage, no explosion boost -- ever.
		if stuck:
			for d in get_tree().get_nodes_in_group("dummy"):
				var dd := global_position.distance_to(d.global_position)
				if dd < 9.0 and dd > 1.2 and d is Node3D:
					(d as Node3D).global_position += (global_position - d.global_position).normalized() * delta * 5.0
			gravity_t -= delta
			if gravity_t <= 0.0:
				queue_free()  # pull done: expire harmlessly
			return
		life -= delta
		if life <= 0.0:
			queue_free()  # never stuck: fizzle, do not explode
		return
	if fire_t > 0.0:
		fire_t -= delta
		fire_tick -= delta
		if fire_tick <= 0.0:
			fire_tick = 0.5
			var game := get_tree().get_first_node_in_group("game")
			for d in get_tree().get_nodes_in_group("dummy"):
				if fire_pos.distance_to(d.global_position) < 4.0 and game:
					game.damage_dummy(d, 18.0, false, "molotov", false, fire_pos)
			var player := get_tree().get_first_node_in_group("player")
			if player and fire_pos.distance_to(player.global_position) < 4.0 and player.has_method("take_damage"):
				player.take_damage(8.0, fire_pos)
		if fire_t <= 0.0:
			queue_free()
		return
	if smoke_t > 0.0:
		# Amped Smoke cloud: damages + reveals enemies inside.
		smoke_t -= delta
		smoke_tick -= delta
		if smoke_tick <= 0.0:
			smoke_tick = 0.5
			var sgame := get_tree().get_first_node_in_group("game")
			for d in get_tree().get_nodes_in_group("dummy"):
				if smoke_pos.distance_to(d.global_position) < 5.0 and sgame:
					sgame.damage_dummy(d, 12.0, false, "smoke", false, smoke_pos)
			if sgame and sgame.has_method("pulse_reveal"):
				sgame.pulse_reveal(0.7)
		if smoke_t <= 0.0:
			queue_free()
		return
	if mine and stuck and not exploded:
		arm_t = maxf(arm_t - delta, 0.0)
		if arm_t <= 0.0:
			for d in get_tree().get_nodes_in_group("dummy"):
				var dn := d as Node3D
				if dn and dn.is_visible_in_tree() and global_position.distance_to(dn.global_position) < 3.5:
					exploded = true
					_explode.call_deferred()
					break
	life -= delta
	if life <= 0.0 and not exploded:
		exploded = true
		_explode.call_deferred()

func detonate() -> void:
	# Surplus Satchels remote trigger (player lethal press).
	if not exploded:
		exploded = true
		_explode.call_deferred()

func _on_body(b: Node) -> void:
	if (mine or satchel) and not stuck:
		stuck = true; freeze = true; arm_t = 0.6
		linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
		return
	if gravity_star and not stuck:
		stuck = true; freeze = true; gravity_t = 2.5  # stick + pull, no explosion on impact
		linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
		return
	if arc_star and not stuck:
		stuck = true; freeze = true; fuse_t = 0.75  # stick + fuse tell
		if b is Node3D: reparent(b)
		return
	if b.is_in_group("dummy"):
		direct_body = b  # direct hit, not splash
	# body_entered fires during the physics flush; creating the
	# explosion nodes (particles/light/audio) and freeing this body
	# from inside that callback is unsafe on Android/GLES3 and can
	# crash the game. Defer the whole explosion to idle time.
	if not exploded:
		exploded = true
		_explode.call_deferred()

func _explode() -> void:
	# exploded is set by the caller before deferring, so this runs once.
	if not is_inside_tree():
		return
	if molotov:
		_start_fire()
		return
	if smoke:
		_start_smoke()
		return
	if gravity_star:
		queue_free(); return  # defense: gravity stars never explode
	var game := get_tree().get_first_node_in_group("game")
	if game:
		game.play_sfx_3d("explosion", global_position)
	var player := get_tree().get_first_node_in_group("player")
	if player:
		var pd: float = global_position.distance_to(player.global_position)
		if pd < blast_radius and player.has_method("take_damage"):
			player.take_damage(lerpf(13.0, 2.0, pd / blast_radius), global_position)  # reduced self-damage (x~0.37) so explosion boosting is viable; enemy/PvP blast unchanged
			# C1 explosion boosting: own blasts launch the player.
			if player.has_method("apply_explosion_boost"):
				player.apply_explosion_boost(global_position, blast_radius, 2.0 if rocket else 1.0)
	for d in get_tree().get_nodes_in_group("dummy"):
		var dist: float = global_position.distance_to(d.global_position)
		if dist < blast_radius and game:
			# Direct GL (2) / RPG (14) hit: instant kill vs players
			# (host-validated). Everyone else, and all splash, takes
			# normal blast damage (PvP-scaled host-side).
			var direct: bool = d == direct_body and source_weapon in ["2", "13"]
			game.damage_dummy(d, lerpf(blast_damage, blast_edge_damage, dist / blast_radius), false, source_weapon, direct, global_position)
	# Brief flash + particles that fade and free themselves. The old
	# version created the fade tween on the grenade itself, then freed
	# the grenade immediately -- killing the tween and leaving a
	# permanent orange sphere/disc behind. Now the effect node owns
	# its own lifetime via a timer, independent of the grenade.
	var fx := Node3D.new()
	# Add to the tree BEFORE setting global_position: setting it on a
	# node outside the tree errors ("!is_inside_tree()") and leaves
	# the effect at the world origin.
	get_parent().add_child(fx)
	fx.global_position = global_position
	# Core flash sphere: expands and fades out in 0.28s
	var aoe_scale := blast_radius / 5.0
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.55 * aoe_scale
	sm.height = 1.1 * aoe_scale
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 0.6, 0.2, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.material = m
	flash.mesh = sm
	fx.add_child(flash)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 3.0
	light.omni_range = 7.0 * aoe_scale
	fx.add_child(light)
	# Sparks/debris particles, one-shot, fade with the flash.
	# CPUParticles3D, NOT GPUParticles3D: the game runs the GL
	# Compatibility (GLES3) renderer on Android, where GPU particles
	# rely on transform feedback -- a known crash/instability source
	# on mobile drivers (incl. PowerVR). CPU particles are safe on
	# every renderer and 28 sparks cost nothing.
	var parts := CPUParticles3D.new()
	parts.amount = int(28.0 * aoe_scale)
	parts.lifetime = 0.55
	parts.one_shot = true
	parts.explosiveness = 0.95
	parts.direction = Vector3(0, 1, 0)
	parts.spread = 180.0
	parts.initial_velocity_min = 3.0
	parts.initial_velocity_max = 7.5 * aoe_scale
	parts.gravity = Vector3(0, -9.8, 0)
	parts.scale_amount_min = 0.03
	parts.scale_amount_max = 0.07
	parts.color = Color(1.0, 0.65, 0.25)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(1.0, 0.65, 0.25)
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = qm
	parts.mesh = quad
	fx.add_child(parts)
	parts.emitting = true
	# Tween bound to fx (which outlives the grenade); hard timer frees
	# everything regardless, so nothing can linger.
	var tw := fx.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 3.2 * aoe_scale, 0.28)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.28)
	tw.tween_property(light, "light_energy", 0.0, 0.3)
	fx.get_tree().create_timer(0.75).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free())
	queue_free()


# Molotov: burning pool, 4 m radius, 6 s, 18 dmg / 0.5 s tick to
# enemies inside (area denial), 8/tick to the player.
func _start_fire() -> void:
	fire_pos = global_position
	fire_t = 6.0
	fire_tick = 0.0
	freeze = true
	visible = false
	var game := get_tree().get_first_node_in_group("game")
	if game:
		game.play_sfx_3d("explosion", fire_pos)
	var fx := Node3D.new()
	get_parent().add_child(fx)
	fx.global_position = fire_pos + Vector3(0, 0.15, 0)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 4.0; dm.bottom_radius = 4.0; dm.height = 0.08; dm.radial_segments = 28
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.albedo_color = Color(1.0, 0.45, 0.1, 0.55)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.material = dmat
	disc.mesh = dm
	fx.add_child(disc)
	var flames := CPUParticles3D.new()
	flames.amount = 90
	flames.lifetime = 0.8
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 3.4
	flames.direction = Vector3(0, 1, 0)
	flames.spread = 18.0
	flames.initial_velocity_min = 1.6
	flames.initial_velocity_max = 3.2
	flames.gravity = Vector3(0, 1.5, 0)
	flames.scale_amount_min = 0.10
	flames.scale_amount_max = 0.22
	flames.color = Color(1.0, 0.55, 0.15, 0.85)
	var fq := QuadMesh.new()
	fq.size = Vector2(1, 1)
	var fqm := StandardMaterial3D.new()
	fqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fqm.albedo_color = Color(1.0, 0.55, 0.15, 0.85)
	fqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fqm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fqm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fq.material = fqm
	flames.mesh = fq
	fx.add_child(flames)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.2)
	light.light_energy = 3.0
	light.omni_range = 9.0
	light.position = Vector3(0, 1.2, 0)
	fx.add_child(light)
	fx.get_tree().create_timer(6.0).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free())

# Smoke: 5 m cloud, 8 s, registered with the game so enemy LOS
# checks treat it as a blocker.
func _start_smoke() -> void:
	var pos := global_position
	if amped_smoke:
		smoke_pos = pos
		smoke_t = 8.0
		smoke_tick = 0.0
		freeze = true
		visible = false
	var game := get_tree().get_first_node_in_group("game")
	if game and game.has_method("add_smoke"):
		game.add_smoke(pos, 5.0, 8.0)
	var fx := Node3D.new()
	get_parent().add_child(fx)
	fx.global_position = pos + Vector3(0, 0.6, 0)
	for i in 7:
		var puff := MeshInstance3D.new()
		var pm := SphereMesh.new()
		var r := randf_range(1.6, 2.6)
		pm.radius = r; pm.height = r * 1.5; pm.radial_segments = 14; pm.rings = 8
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.albedo_color = Color(0.72, 0.75, 0.78, 0.42)
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.material = pmat
		puff.mesh = pm
		puff.position = Vector3(randf_range(-2.2, 2.2), randf_range(0.0, 1.4), randf_range(-2.2, 2.2))
		puff.scale = Vector3.ONE * 0.3
		fx.add_child(puff)
		var tw := puff.create_tween()
		tw.tween_property(puff, "scale", Vector3.ONE, 1.2)
		tw.tween_interval(5.6)
		tw.tween_property(pmat, "albedo_color:a", 0.0, 1.2)
	fx.get_tree().create_timer(8.2).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.queue_free())
	if not amped_smoke:
		queue_free()  # amped: node lives on ticking damage/reveal, frees at smoke_t end
