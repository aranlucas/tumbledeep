extends SceneTree
## Run after import with godot --headless --path game --script res://characters/verify_models.gd


func _initialize():
	call_deferred("_check")


func _check():
	var count := 0
	var ids := {}
	for kind in CharacterModel.HEIGHTS:
		var actor := CharacterModel.create(kind, Color("4d9be6"))
		root.add_child(actor)
		actor.position = Vector3(1, 2, 3)
		actor.rotation.y = 0.86
		var initial := actor.transform
		if kind == "bard":
			assert(actor._hero)
		var oid = actor._meshes[0].get_instance_shader_parameter("oid")
		ids[oid] = true
		var tinted := false
		for m in actor._meshes:
			assert(m.get_instance_shader_parameter("oid") == oid)
			for j in m.mesh.get_surface_count():
				var mat = m.get_surface_override_material(j)
				assert(mat.get_shader_parameter("paint") is Texture2D)
				var name = m.mesh.surface_get_material(j).resource_name
				if name == "tint":
					tinted = true
					assert(mat.get_shader_parameter("base_color") == Color("4d9be6"))
				if actor._hero:
					assert((mat.next_pass != null) == (name != "trail"))
		assert(tinted == (actor._hero or kind in ["ghost", "skull"]))
		for clip in actor._player.get_animation_list():
			var state: String = clip.trim_prefix("carry_")
			var combo := 0
			if actor._hero and state.begins_with("attack"):
				combo = int(state.right(1))
				state = "attack"
			if state == "secondary":
				state = "attack2"
			for i in 9:
				actor.pose(state, float(i) / 8, 1, combo, clip.begins_with("carry"), 1. / 15)
				assert(actor.transform == initial)
				assert(actor._player.current_animation == clip)
				for m in actor._meshes:
					assert(m.global_transform.is_finite())
			count += 1
		if kind in ["tick", "tock"]:
			actor.pose("rewind", 0.5, 0, 0, false, 1. / 15)
			assert(actor._player.current_animation == "skill")
		actor.free()
	assert(count == 514 and ids.size() == 20)
	print("All 514 clips, tint materials, palette textures, silhouette exclusions and outline IDs passed")
	quit()
