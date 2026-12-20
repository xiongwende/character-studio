extends RefCounted
## CharacterStudio v2.9.1 · 3D 组装实际挂载器
## 把 assembly.json 里的 hair/outfit/shoes/accessory 部件 GLB 实例按挂载计划装到角色 holder，
## 按 palette 给材质染色（保留原贴图与 alpha），再按需套三渲二。找不到的部件记录 warning 并跳过。
## 这是真实实例挂载；逐顶点穿模仍以 AssemblySpec.check_clipping 的参数级预警 + 烘焙人工对照为边界。

const AssemblySpec := preload("res://addons/character_studio/bake3d/assembly_spec.gd")
const ToonPreset := preload("res://addons/character_studio/bake3d/toon_preset.gd")


static func _abs(p: String, base_dir: String = "") -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	if p.is_absolute_path():
		return p
	if base_dir != "":
		return _abs(base_dir.path_join(p))
	return p


static func _load_glb(path_abs: String) -> Node:
	if not FileAccess.file_exists(path_abs):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path_abs, st) != OK:
		return null
	return doc.generate_scene(st)


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for ch in n.get_children():
		var r := _find_skeleton(ch)
		if r != null:
			return r
	return null


static func _find_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n)
	for ch in n.get_children():
		_find_meshes(ch, out)


static func _apply_colors(inst: Node, colors: Dictionary) -> int:
	if colors.is_empty():
		return 0
	var first_col := Color.from_string(String(colors.values()[0]), Color.WHITE)
	var meshes: Array = []
	_find_meshes(inst, meshes)
	var touched := 0
	for m in meshes:
		var mi: MeshInstance3D = m as MeshInstance3D
		if mi.mesh == null:
			continue
		for si in range(mi.mesh.get_surface_count()):
			var src: Material = mi.get_active_material(si)
			if src == null:
				src = mi.mesh.surface_get_material(si)
			if src is StandardMaterial3D:
				var sm: StandardMaterial3D = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				sm.albedo_color = first_col
				mi.set_surface_override_material(si, sm)
				touched += 1
			elif src is ShaderMaterial:
				var shm: ShaderMaterial = (src as ShaderMaterial).duplicate() as ShaderMaterial
				if shm.get_shader_parameter("albedo_color") != null:
					shm.set_shader_parameter("albedo_color", first_col)
				mi.set_surface_override_material(si, shm)
				touched += 1
			else:
				var nm := StandardMaterial3D.new()
				nm.albedo_color = first_col
				mi.set_surface_override_material(si, nm)
				touched += 1
	return touched


static func mount_parts(holder: Node3D, asm: Dictionary, base_dir: String, toon_preset: String = "pbr", toon_tint: Color = Color(1, 1, 1)) -> Dictionary:
	## 返回 {ok, mounted, skipped, stray, colors_applied, warnings, toon}
	var warnings: Array = []
	var mounted: Array = []
	var skipped: Array = []
	var colors_total := 0
	var plan: Array = AssemblySpec.build_attach_plan(asm)
	var skeleton := _find_skeleton(holder)
	for item in plan:
		var pi: Dictionary = item as Dictionary
		var slot := String(pi.get("slot", ""))
		var pid := String(pi.get("part_id", ""))
		var rel := String(pi.get("file", ""))
		if rel == "":
			skipped.append({"slot": slot, "id": pid, "reason": "未填 file"})
			warnings.append("组装部件 %s（%s）未填 file，已跳过" % [pid, slot])
			continue
		var absf := _abs(rel, base_dir)
		var inst := _load_glb(absf)
		if inst == null:
			skipped.append({"slot": slot, "id": pid, "reason": "GLB 加载失败/不存在：%s" % rel})
			warnings.append("组装部件 %s（%s）GLB 加载失败或不存在：%s，已跳过" % [pid, slot, rel])
			continue
		if not (inst is Node3D):
			skipped.append({"slot": slot, "id": pid, "reason": "不是 3D 节点"})
			inst.queue_free()
			continue
		var n3: Node3D = inst as Node3D
		var off_v: Variant = pi.get("offset", [0.0, 0.0, 0.0])
		if off_v is Array and (off_v as Array).size() >= 3:
			n3.position = Vector3(float(off_v[0]), float(off_v[1]), float(off_v[2]))
		var sc := float(pi.get("scale", 1.0))
		n3.scale = Vector3(sc, sc, sc)
		colors_total += _apply_colors(n3, pi.get("colors", {}) if pi.get("colors", {}) is Dictionary else {})
		var bone_name := String(pi.get("mount_bone", ""))
		if bone_name != "" and skeleton != null and skeleton.find_bone(bone_name) >= 0:
			var ba := BoneAttachment3D.new()
			ba.name = "Mount_%s_%s" % [slot, pid]
			ba.bone_name = bone_name
			skeleton.add_child(ba)
			ba.add_child(n3)
		else:
			if bone_name != "" and skeleton != null:
				warnings.append("部件 %s 挂骨 %s 不存在，已改挂到角色根节点" % [pid, bone_name])
			holder.add_child(n3)
		if toon_preset != "" and toon_preset != "pbr":
			ToonPreset.apply(n3, toon_preset, toon_tint)
		mounted.append({"slot": slot, "id": pid, "file": rel, "mount_bone": bone_name, "scale": sc})
	return {"ok": skipped.is_empty(), "mounted": mounted, "skipped": skipped, "colors_applied": colors_total, "warnings": warnings}