extends RefCounted
# Rigid-bone fallback for the pilot GLBs.
#
# On Logan's phone (PowerVR / GLES3, Godot GL Compatibility) the
# GPU-skinned pilot mesh renders invisible and the menu SubViewport
# version crashes the game in the start menu. Unskinned GLBs (guns)
# render fine, so we convert each pilot to rigid per-bone mesh parts:
# every triangle is assigned to its dominant bone, baked into that
# bone's local space, and hung on a BoneAttachment3D. The skeleton
# and AnimationPlayer / procedural menu pose still drive the bones,
# so animation is unchanged -- there is just no GPU skinning.
# Built ArrayMeshes are cached per source mesh, so the 8 enemies
# share one build.

static var _cache := {}

static func make_rigid(pilot: Node3D, shadows: bool = true) -> void:
	for n in pilot.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin == null or mi.mesh == null:
			continue
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if skel == null:
			continue
		var parts := _parts_for(mi)
		for part in parts:
			var attach := BoneAttachment3D.new()
			attach.name = "Rigid_" + String(part["bone"])
			attach.bone_name = String(part["bone"])
			skel.add_child(attach)
			var pmi := MeshInstance3D.new()
			pmi.mesh = part["mesh"]
			pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Generous cull margin: rigid parts swing with bones, and a
			# too-tight AABB is exactly the kind of thing that makes
			# parts pop out on mobile drivers.
			pmi.extra_cull_margin = 1.0
			attach.add_child(pmi)
		# Original skinned mesh must never draw again.
		mi.visible = false
		mi.skin = null
		mi.queue_free()

static func _parts_for(mi: MeshInstance3D) -> Array:
	var key := mi.mesh.resource_path
	if key == "":
		key = str(mi.mesh.get_rid().get_id())
	if _cache.has(key):
		return _cache[key]
	# bone_name -> surface_index -> {verts, normals, colors}
	var by_bone := {}
	var skin := mi.skin
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arr[Mesh.ARRAY_COLOR] \
			if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if verts.is_empty() or bones.is_empty():
			continue
		# Rigid assignment v2: the source weights are smooth auto-weights,
		# so per-triangle dominant-bone splitting tore the torso, helmet,
		# coat skirt and fur mantle into fragments that separated in the
		# seated pose. Merge near-rigid bone chains into one part
		# (Neck->Head, Spine->Chest, Shoulder->UpperArm, Toe->Foot),
		# score triangles by summed remapped weights, and prefer a
		# parent bone (Hips over Thigh, Chest over UpperArm) when it has
		# a real share -- that keeps the coat skirt hanging from the
		# hips and the fur mantle on the chest instead of splitting
		# them across the limbs.
		var remap := {}
		for b in skin.get_bind_count():
			var bn := skin.get_bind_name(b)
			var target := bn
			if bn == "Neck":
				target = "Head"
			elif bn == "Spine":
				target = "Chest"
			elif bn.begins_with("Shoulder_"):
				target = "UpperArm_" + bn.right(1)
			elif bn.begins_with("Toe_"):
				target = "Foot_" + bn.right(1)
			remap[b] = target
		var tri_count := index.size() / 3 if not index.is_empty() else verts.size() / 3
		# Component assignment: the robot is built from small rigid
		# plates (max ~196 tris) with smooth weights across them, so
		# per-triangle splitting tears plates apart in bent poses.
		# Assign each small connected component (<=300 tris) whole to
		# its dominant bone. Large welded components (olive body)
		# keep per-triangle assignment.
		var comp_parent: Array = []
		comp_parent.resize(tri_count)
		for t in tri_count:
			comp_parent[t] = t
		var find_root := func(x: int) -> int:
			var r := x
			while comp_parent[r] != r:
				r = comp_parent[r]
			while comp_parent[x] != r:
				var nxt: int = comp_parent[x]
				comp_parent[x] = r
				x = nxt
			return r
		var seen_pos := {}
		for t in tri_count:
			for k in 3:
				var vi2: int = index[t * 3 + k] if not index.is_empty() else t * 3 + k
				var key2 := "%0.4f,%0.4f,%0.4f" % [verts[vi2].x, verts[vi2].y, verts[vi2].z]
				if seen_pos.has(key2):
					var ra: int = find_root.call(t)
					var rb: int = find_root.call(int(seen_pos[key2]))
					if ra != rb:
						comp_parent[ra] = rb
				else:
					seen_pos[key2] = t
		var comp_size := {}
		var comp_score := {}
		for t in tri_count:
			var r: int = find_root.call(t)
			comp_size[r] = int(comp_size.get(r, 0)) + 1
			if not comp_score.has(r):
				comp_score[r] = {}
			var cs: Dictionary = comp_score[r]
			for k in 3:
				var vi3: int = index[t * 3 + k] if not index.is_empty() else t * 3 + k
				for kk in 4:
					var w2 := weights[vi3 * 4 + kk]
					if w2 <= 0.001:
						continue
					var bn4: String = remap[bones[vi3 * 4 + kk]]
					cs[bn4] = float(cs.get(bn4, 0.0)) + w2
		var comp_bone := {}
		for r in comp_score.keys():
			if int(comp_size[r]) > 300:
				continue
			var bb := ""
			var bv := -1.0
			for bn5 in (comp_score[r] as Dictionary).keys():
				if float(comp_score[r][bn5]) > bv:
					bv = float(comp_score[r][bn5])
					bb = bn5
			comp_bone[r] = bb
		for t in tri_count:
			var i0 := index[t * 3] if not index.is_empty() else t * 3
			var i1 := index[t * 3 + 1] if not index.is_empty() else t * 3 + 1
			var i2 := index[t * 3 + 2] if not index.is_empty() else t * 3 + 2
			var score := {}
			for vi in [i0, i1, i2]:
				for k in 4:
					var w := weights[vi * 4 + k]
					if w <= 0.001:
						continue
					var bn2: String = remap[bones[vi * 4 + k]]
					score[bn2] = float(score.get(bn2, 0.0)) + w
			var bone_name := ""
			var best := -1.0
			for bn3 in score.keys():
				if float(score[bn3]) > best:
					best = float(score[bn3])
					bone_name = bn3
			# Small rigid component: whole plate follows one bone.
			var root_t: int = find_root.call(t)
			if comp_bone.has(root_t):
				bone_name = String(comp_bone[root_t])
			# Parent preference (score is summed over 3 verts, max 3).
			if bone_name.begins_with("Thigh_") and float(score.get("Hips", 0.0)) >= 0.55:
				bone_name = "Hips"
			elif bone_name.begins_with("UpperArm_") and float(score.get("Chest", 0.0)) >= 0.55:
				bone_name = "Chest"
			elif bone_name.begins_with("Hand_") and float(score.get("Forearm_" + bone_name.right(1), 0.0)) >= 0.9:
				bone_name = "Forearm_" + bone_name.right(1)
			var bind := -1
			for b in skin.get_bind_count():
				if skin.get_bind_name(b) == bone_name:
					bind = b
					break
			if bind < 0:
				continue
			var bind_pose := skin.get_bind_pose(bind)
			if not by_bone.has(bone_name):
				by_bone[bone_name] = {}
			var surfs: Dictionary = by_bone[bone_name]
			if not surfs.has(s):
				# Plain Arrays: packed arrays fetched from a Dictionary
				# append to a copy, silently losing every vertex.
				surfs[s] = {"v": [], "n": [], "c": []}
			var bucket: Dictionary = surfs[s]
			for vi in [i0, i1, i2]:
				(bucket["v"] as Array).append(bind_pose * verts[vi])
				if not normals.is_empty():
					(bucket["n"] as Array).append(
						(bind_pose.basis * normals[vi]).normalized())
				if not colors.is_empty():
					(bucket["c"] as Array).append(colors[vi])
	var parts: Array = []
	for bone_name in by_bone.keys():
		var mesh := ArrayMesh.new()
		var surfs: Dictionary = by_bone[bone_name]
		var surf_keys := surfs.keys()
		surf_keys.sort()
		for s in surf_keys:
			var bucket: Dictionary = surfs[s]
			var out := []
			out.resize(Mesh.ARRAY_MAX)
			out[Mesh.ARRAY_VERTEX] = PackedVector3Array(bucket["v"])
			if not (bucket["n"] as Array).is_empty():
				out[Mesh.ARRAY_NORMAL] = PackedVector3Array(bucket["n"])
			if not (bucket["c"] as Array).is_empty():
				out[Mesh.ARRAY_COLOR] = PackedColorArray(bucket["c"])
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
			mesh.surface_set_material(mesh.get_surface_count() - 1,
				mi.mesh.surface_get_material(s))
		parts.append({"bone": bone_name, "mesh": mesh})
	_cache[key] = parts
	return parts
