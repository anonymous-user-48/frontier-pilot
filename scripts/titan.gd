extends CharacterBody3D
# BT-style Titan: boxy mech, follows pilot, embark for heavy movement + big gun.

var pilot: Node3D = null
var embarked := false
# Titan starts ABSENT: it only enters the map when the pilot calls it
# (D-pad Up / Titan button / E). Previously it spawned at game start
# and auto-followed the pilot, so it kept "randomly spawning" nearby.
var deployed := false
var dropping := false
var yaw := 0.0
var pitch := 0.0
var cam: Camera3D
var fire_cd := 0.0
var game: Node
var hud: Node
var prev_fire := false
var gun_part: MeshInstance3D
var gun_home := Vector3(1.4, 2.9, -1.15)
var recoil := 0.0
var recoil_vel := 0.0
var cam_kick := 0.0
var cam_kick_vel := 0.0
var flash: Node3D
var flash_t := 0.0

func _ready() -> void:
	add_to_group("titan")
	game = get_tree().get_first_node_in_group("game")
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.9
	shape.height = 4.6
	col.shape = shape
	col.position.y = 2.3
	add_child(col)
	_build_body()
	cam = Camera3D.new()
	cam.position = Vector3(0, 4.1, 0)
	cam.fov = 75.0
	add_child(cam)
	_set_deployed(false)

# Show/hide + enable/disable the whole Titan. Undeployed = invisible,
# no collision, no physics: it is not on the map at all.
func _set_deployed(on: bool) -> void:
	deployed = on
	visible = on
	collision_layer = 1 if on else 0
	collision_mask = 1 if on else 0
	set_physics_process(on)

# Call the Titan in: Titanfall-style drop a few meters in front of the
# pilot, facing them. Only ever triggered by the pilot's call input.
func call_titan(p: Node3D) -> void:
	pilot = p
	var fwd: Vector3 = -p.cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	# Pick a drop spot: in front of the pilot, not inside a wall, and
	# not on top of a crate/roof (ground near the pilot's own height).
	var side := Vector3(-fwd.z, 0, fwd.x)
	var target: Vector3 = p.global_position + fwd * 7.0
	for cand in [fwd * 7.0, fwd * 5.5, fwd * 7.0 + side * 3.0,
			fwd * 7.0 - side * 3.0, fwd * 4.0, -fwd * 5.0]:
		var c: Vector3 = p.global_position + cand
		var wall_q := PhysicsRayQueryParameters3D.create(
			p.global_position + Vector3.UP * 1.6, c + Vector3.UP * 1.6)
		wall_q.exclude = [p.get_rid(), get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(wall_q).is_empty():
			continue
		# Ground under the Titan's whole footprint (center + corners)
		# must sit near the pilot's height: no landing on cover blocks.
		var clear := true
		var ground_y := 0.0
		for off in [Vector3.ZERO, Vector3(1.2, 0, 1.2), Vector3(-1.2, 0, 1.2),
				Vector3(1.2, 0, -1.2), Vector3(-1.2, 0, -1.2)]:
			var down_q := PhysicsRayQueryParameters3D.create(
				c + off + Vector3.UP * 14.0, c + off + Vector3.DOWN * 6.0)
			down_q.exclude = [p.get_rid(), get_rid()]
			var ground := get_world_3d().direct_space_state.intersect_ray(down_q)
			if not ground or absf(ground.position.y - p.global_position.y) >= 2.0:
				clear = false
				break
			ground_y = ground.position.y
		if clear:
			target = c
			target.y = ground_y
			break
	global_position = target + Vector3.UP * 11.0
	rotation.y = atan2(fwd.x, fwd.z)  # face the pilot
	yaw = rotation.y
	velocity = Vector3(0, -16.0, 0)
	dropping = true
	_set_deployed(true)
	get_tree().call_group("hud", "show_message", "Titanfall!")

func _part(pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	bm.material = m
	mesh.mesh = bm
	mesh.position = pos
	add_child(mesh)
	return mesh

func _build_body() -> void:
	var hull := Color(0.32, 0.42, 0.3)   # BT-ish olive
	var dark := Color(0.2, 0.22, 0.2)
	var accent := Color(0.85, 0.55, 0.15)
	_part(Vector3(0, 3.4, 0), Vector3(1.9, 1.5, 1.2), hull)          # torso
	_part(Vector3(0, 4.35, -0.1), Vector3(0.7, 0.5, 0.7), dark)     # head
	_part(Vector3(0, 4.35, -0.48), Vector3(0.34, 0.14, 0.06), accent) # optic eye
	_part(Vector3(-1.35, 3.7, 0), Vector3(0.65, 0.8, 0.9), hull)    # shoulder L
	_part(Vector3(1.35, 3.7, 0), Vector3(0.65, 0.8, 0.9), hull)     # shoulder R
	_part(Vector3(-1.4, 2.5, 0), Vector3(0.5, 1.7, 0.55), dark)     # arm L
	_part(Vector3(1.4, 2.5, -0.3), Vector3(0.5, 1.7, 0.55), dark)   # arm R
	gun_part = _part(gun_home, Vector3(0.22, 0.3, 1.7), dark)  # big gun
	_build_flash()
	_part(Vector3(0, 2.45, 0), Vector3(1.2, 0.6, 0.9), dark)        # waist
	_part(Vector3(-0.55, 1.25, 0), Vector3(0.6, 1.9, 0.7), hull)    # leg L
	_part(Vector3(0.55, 1.25, 0), Vector3(0.6, 1.9, 0.7), hull)     # leg R
	_part(Vector3(-0.55, 0.18, -0.15), Vector3(0.7, 0.36, 1.1), dark) # foot L
	_part(Vector3(0.55, 0.18, -0.15), Vector3(0.7, 0.36, 1.1), dark)  # foot R
	_part(Vector3(0, 3.5, 0.72), Vector3(1.3, 1.1, 0.3), accent)    # back plate

func _build_flash() -> void:
	flash = Node3D.new()
	flash.position = Vector3(1.4, 2.9, -2.15)
	flash.visible = false
	add_child(flash)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.7, 0.25, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 2:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.1, 1.1)
		q.material = mat
		mi.rotation.z = i * PI * 0.5
		flash.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 3.0
	light.omni_range = 10.0
	flash.add_child(light)

func try_embark(p: Node3D) -> void:
	if embarked:
		_disembark()
	elif not deployed or dropping:
		# Not on the map yet (or mid-drop): this press is the call.
		if not dropping:
			call_titan(p)
	elif global_position.distance_to(p.global_position) >= 5.0:
		# Deployed but far away: calling again re-drops it nearby.
		call_titan(p)
	elif global_position.distance_to(p.global_position) < 5.0:
		pilot = p
		embarked = true
		p.embarked = true
		p.visible = false
		p.set_physics_process(false)
		cam.current = true
		yaw = p.yaw
		get_tree().call_group("hud", "set_weapon", "Titan Cannon", 999, 999, -1)
		get_tree().call_group("hud", "show_message", "Embarked.")
		get_tree().call_group("hud", "set_prompt", "[D-pad Up / E] Disembark")

func _disembark() -> void:
	embarked = false
	if pilot:
		pilot.embarked = false
		pilot.visible = true
		pilot.set_physics_process(true)
		pilot.global_position = global_position + transform.basis.x * 3.0 + Vector3.UP * 1.0
		pilot.cam.current = true
		pilot._update_hud()
	get_tree().call_group("hud", "show_message", "Disembarked.")
	get_tree().call_group("hud", "set_prompt", "")

func _unhandled_input(event: InputEvent) -> void:
	if embarked and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0018
		pitch = clamp(pitch - event.relative.y * 0.0018, -1.1, 1.1)

func _touch() -> Dictionary:
	if hud == null:
		hud = get_tree().get_first_node_in_group("hud")
	return hud.touch_state if hud else {}

func _physics_process(delta: float) -> void:
	if not deployed:
		return
	fire_cd -= delta
	if dropping:
		# Titanfall drop: straight down until touchdown, no steering.
		velocity = Vector3(0, -16.0, 0)
		move_and_slide()
		if is_on_floor():
			dropping = false
			velocity = Vector3.ZERO
			get_tree().call_group("hud", "show_message", "Titan ready.")
		return
	if not embarked:
		# Follow pilot at a distance, stop nearby
		if pilot == null:
			pilot = get_tree().get_first_node_in_group("player")
		if pilot:
			var to: Vector3 = pilot.global_position - global_position
			to.y = 0.0
			if to.length() > 7.0:
				velocity.x = to.normalized().x * 5.5
				velocity.z = to.normalized().z * 5.5
				rotation.y = lerpf(rotation.y, atan2(-to.x, -to.z), delta * 3.0)
			else:
				velocity.x = lerpf(velocity.x, 0.0, delta * 6.0)
				velocity.z = lerpf(velocity.z, 0.0, delta * 6.0)
		if not is_on_floor():
			velocity.y -= 22.0 * delta
		move_and_slide()
		return
	# Embarked control
	var t := _touch()
	var look: Vector2 = game.pad_look_vector()
	var inv: float = -1.0 if bool(game.settings["invert_y"]) else 1.0
	if look.length() > 0.0:
		var ls: float = 2.2 * float(game.settings["pad_sens"])
		yaw -= look.x * ls * delta
		pitch = clamp(pitch - look.y * ls * delta * inv, -1.1, 1.1)
	if t.has("look_delta"):
		var ld: Vector2 = t["look_delta"]
		var ts: float = 0.003 * float(game.settings["touch_sens"])
		yaw -= ld.x * ts
		pitch = clamp(pitch - ld.y * ts * inv, -1.1, 1.1)
		t["look_delta"] = Vector2.ZERO
	rotation.y = yaw
	# Cannon recoil spring + recoverable camera kick
	recoil_vel += (-recoil * 90.0 - recoil_vel * 2.0 * sqrt(90.0) * 0.8) * delta
	recoil = clampf(recoil + recoil_vel * delta, 0.0, 0.45)
	if gun_part:
		gun_part.position = gun_home + Vector3(0, recoil * 0.25, recoil)
	cam_kick_vel += (-cam_kick * 140.0 - cam_kick_vel * 2.0 * sqrt(140.0) * 0.85) * delta
	cam_kick += cam_kick_vel * delta
	cam.rotation.x = pitch + cam_kick
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0 and flash:
			flash.visible = false
	var input2: Vector2 = game.pad_move_vector()
	if Input.is_key_pressed(KEY_A): input2.x -= 1.0
	if Input.is_key_pressed(KEY_D): input2.x += 1.0
	if Input.is_key_pressed(KEY_W): input2.y -= 1.0
	if Input.is_key_pressed(KEY_S): input2.y += 1.0
	if t.has("move") and (t["move"] as Vector2).length() > 0.1:
		input2 = t["move"]
	input2 = input2.limit_length(1.0)
	var wish := transform.basis * Vector3(input2.x, 0, input2.y)
	wish.y = 0.0
	var dash: bool = Input.is_key_pressed(KEY_SHIFT) or game.pad_pressed("sprint") or bool(t.get("sprint", false))
	var speed := 10.5 if dash else 6.5
	velocity.x = lerpf(velocity.x, wish.x * speed, clampf(5.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, wish.z * speed, clampf(5.0 * delta, 0.0, 1.0))
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	move_and_slide()
	# Big gun
	var fire_now: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		or game.pad_pressed("fire") or (bool(t.get("fire", false)) and not game.pad_mode())
	if fire_now and fire_cd <= 0.0:
		fire_cd = 0.16
		game.play_sfx("titan", 0.03)
		recoil_vel += 2.6
		cam_kick_vel += 0.16
		if flash:
			flash.rotation.z = randf() * TAU
			flash.scale = Vector3.ONE * randf_range(0.9, 1.3)
			flash.visible = true
			flash_t = 0.05
		var from := cam.global_position
		var dir := -cam.global_transform.basis.z
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * 220.0)
		query.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit and hit.collider.is_in_group("dummy"):
			game.damage_dummy(hit.collider, 45.0)
	if Input.is_key_pressed(KEY_E) or game.pad_pressed("interact") or bool(t.get("interact", false)):
		if not get_meta("e_prev", false):
			_disembark()
		set_meta("e_prev", true)
	else:
		set_meta("e_prev", false)
