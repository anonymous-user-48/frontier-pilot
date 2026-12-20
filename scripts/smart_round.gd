extends Node3D
# Smart Pistol homing round: steers into its locked dummy, glowing
# tracer. Damage on arrival (or when it gets close enough).
var target: Node3D
var vel := Vector3.ZERO
var life := 2.5
var damage := 38.0  # NPCs: 3 hits = 114. Players: host fixes 34/hit = exactly 3 (Logan)

func _ready() -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.018, 0.018, 0.22)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.35, 0.95, 1.0)
	bm.material = m
	mesh.mesh = bm
	add_child(mesh)
	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 0.9, 1.0)
	light.light_energy = 1.2
	light.omni_range = 3.0
	add_child(light)

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	# Target died / hid / went down mid-flight: stop homing and
	# fizzle on arrival instead of damaging a corpse or nothing.
	var target_live: bool = target != null and is_instance_valid(target) \
		and target.is_visible_in_tree() \
		and float(target.get_meta("hp", 0.0)) > 0.0 \
		and not (target.has_meta("gauntlet_target") and bool(target.get_meta("gauntlet_down")))
	if target_live:
		var aim: Vector3 = target.global_position + Vector3(0, 0.15, 0)
		var want := (aim - global_position).normalized() * 55.0
		vel = vel.lerp(want, clampf(delta * 7.0, 0.0, 1.0))
		if global_position.distance_to(aim) < 0.7:
			var game := get_tree().get_first_node_in_group("game")
			if game:
				game.damage_dummy(target, damage, false, "7", false, aim, global_position)
			queue_free()
			return
	global_position += vel * delta
	if vel.length() > 0.5:
		look_at(global_position + vel, Vector3.UP)
