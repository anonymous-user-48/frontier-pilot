extends Node3D
# Thrown axe: spins end over end, gravity arc, sticks into walls /
# dummies (100 damage), then fades out. Manual swept raycast so it
# can't tunnel at throw speed.
var vel := Vector3.ZERO
var stuck := false
var life := 6.0
var spin: Node3D

func _ready() -> void:
	spin = Node3D.new()
	add_child(spin)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.13, 0.15, 0.18)
	wood.roughness = 0.6
	wood.metallic = 0.4
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.45, 0.52, 0.60)
	steel.metallic = 0.7
	steel.roughness = 0.35
	var handle := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.016
	cm.bottom_radius = 0.019
	cm.height = 0.46
	cm.radial_segments = 10
	cm.material = wood
	handle.mesh = cm
	spin.add_child(handle)
	# Head: wedge block + cutting edge at the top of the handle
	var head := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.035, 0.13, 0.16)
	bm.material = steel
	head.mesh = bm
	head.position = Vector3(0, 0.20, -0.05)
	spin.add_child(head)
	var edge := MeshInstance3D.new()
	var em := BoxMesh.new()
	em.size = Vector3(0.012, 0.19, 0.035)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.30, 0.95, 1.0)
	em.material = glow
	edge.mesh = em
	edge.position = Vector3(0, 0.20, -0.13)
	edge.rotation.x = -0.25
	spin.add_child(edge)
	var spike := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.02, 0.05, 0.10)
	sm.material = steel
	spike.mesh = sm
	spike.position = Vector3(0, 0.20, 0.07)
	spin.add_child(spike)
	var orange := StandardMaterial3D.new()
	orange.albedo_color = Color(0.878, 0.482, 0.165)
	for i in 4:
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.021; rm.bottom_radius = 0.021; rm.height = 0.015; rm.radial_segments = 12
		rm.material = orange if i == 1 else steel
		ring.mesh = rm
		ring.position = Vector3(0, -0.16 + i * 0.055, 0)
		spin.add_child(ring)
	var fin := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.008, 0.035, 0.06)
	fm.material = glow
	fin.mesh = fm
	fin.position = Vector3(0, 0.28, -0.02)
	fin.rotation.x = -0.4
	spin.add_child(fin)

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if stuck:
		return
	vel.y -= 14.0 * delta
	var from := global_position
	var to := from + vel * delta
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		global_position = hit.position - vel.normalized() * 0.06
		stuck = true
		add_to_group("stuck_axe")  # walk over it to pick it back up
		life = 60.0
		if hit.collider.is_in_group("dummy"):
			var game := get_tree().get_first_node_in_group("game")
			if game:
				game.damage_dummy(hit.collider, 100.0, false, "axe", false, hit.position, from)
				game.play_sfx("hit", 0.0)
		return
	global_position = to
	# Face travel direction, spin end-over-end around local X
	if vel.length() > 0.5:
		look_at(global_position + vel, Vector3.UP)
	spin.rotation.x -= 16.0 * delta
