@tool
extends RefCounted
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
const CsManifestIO := preload("res://addons/character_studio/core/manifest_io.gd")
## CharacterStudio v2.2 · 舞台模块库（WP4）
## 读取预设 JSON（默认 stage/presets/modules_default.json），把外部 GLB 模型按位置/朝向/缩放实例化到舞台的 Modules 节点。
## 设计边界（如实）：
## - 模块是「场景扩展件」，不是 3D 拖拽摆放编辑器，也不替换原有程序化建筑；
## - 缺失 GLB 时跳过该模块并记录警告，不影响程序化舞台；
## - 物理可选：physics=true 时优先实例化 collision_scene（StaticBody3D 碰撞壳），没有则按可视网格 AABB 生成 BoxShape3D 兜底。

const DEFAULT_PRESET := "res://addons/character_studio/stage/presets/modules_default.json"


static func load_preset(preset_path: String = "") -> Dictionary:
	var path := preset_path if preset_path != "" else DEFAULT_PRESET
	var v: Variant = CsManifestIO.read_json(path)
	if typeof(v) != TYPE_DICTIONARY:
		return {"ok": false, "error": "模块预设无法解析：%s" % path, "items": []}
	var items: Array = v.get("items", []) if v.get("items", []) is Array else []
	return {"ok": true, "error": "", "items": items, "path": path}


static func _default_item(item: Dictionary) -> Dictionary:
	return {
		"id": str(item.get("id", "")),
		"label": str(item.get("label", item.get("id", ""))),
		"model": str(item.get("model", "")),
		"x": float(item.get("x", 0.0)),
		"y": float(item.get("y", 0.0)),
		"z": float(item.get("z", 0.0)),
		"yaw_deg": float(item.get("yaw_deg", 0.0)),
		"scale": float(item.get("scale", 1.0)),
		"show": bool(item.get("show", true)),
		"physics": bool(item.get("physics", false)),
		"collision_scene": str(item.get("collision_scene", "")),
	}


## 加载 GLB 为场景节点：先用 GLTFDocument 直接读当前磁盘文件（安装新模型后立即生效，不依赖 .import 缓存），
## 失败再退回 ResourceLoader。缺失或无法解析返回 null。
static func _instantiate_glb(model_res: String) -> Node:
	var abs_path := CsPaths.abs(model_res)
	if not FileAccess.file_exists(abs_path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(abs_path, state) == OK:
		var sc := doc.generate_scene(state)
		if sc != null:
			return sc
	if ResourceLoader.exists(model_res):
		var res: Variant = ResourceLoader.load(model_res)
		if res is PackedScene:
			return (res as PackedScene).instantiate() as Node
		if res is Node:
			return res
	return null


static func _collect_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node)
	for ch in node.get_children():
		_collect_meshes(ch, out)


static func _aabb_recursive(node: Node, xf: Transform3D, acc: Dictionary) -> void:
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var bb := xf * (node as MeshInstance3D).get_aabb()
		if not bool(acc.get("has", false)):
			acc["box"] = bb
			acc["has"] = true
		else:
			acc["box"] = (acc["box"] as AABB).merge(bb)
	for ch in node.get_children():
		_aabb_recursive(ch, xf, acc)


## 计算 root 子节点在 root 局部空间的 AABB（不依赖全局变换，节点未入树也有效）
static func _local_aabb(root: Node3D) -> AABB:
	var acc := {"has": false, "box": AABB()}
	for ch in root.get_children():
		_aabb_recursive(ch, Transform3D.IDENTITY, acc)
	return acc["box"] if bool(acc["has"]) else AABB()


static func _make_box_fallback(parent: Node3D, box: AABB, id: String) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = "CollisionBox_" + id
	sb.set_meta("collision_mode", "aabb_box_fallback")
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var size := box.size
	shape.size = Vector3(maxf(size.x, 0.05), maxf(size.y, 0.05), maxf(size.z, 0.05))
	cs.shape = shape
	cs.position = box.position + size * 0.5
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


## 把模块预设构建进舞台 world（world 需是 Node3D）。返回 {ok, root, nodes:{id:Node3D}, entries, warnings}
static func build_into(world: Node3D, preset_path: String = "") -> Dictionary:
	var out := {"ok": true, "root": null, "nodes": {}, "entries": [], "warnings": []}
	var preset := load_preset(preset_path)
	if not bool(preset.get("ok", false)):
		out["ok"] = false
		out["warnings"] = [str(preset.get("error", "模块预设解析失败"))]
	var root := Node3D.new()
	root.name = "Modules"
	world.add_child(root)
	out["root"] = root
	for raw in preset.get("items", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var it := _default_item(raw)
		var id := str(it["id"])
		if id == "":
			continue
		var model_res := str(it["model"])
		var inst := _instantiate_glb(model_res)
		if inst == null:
			var msg := "模块缺失/无法加载，已跳过：%s（%s）" % [id, model_res]
			(out["warnings"] as Array).append(msg)
			push_warning("CharacterStudio Modules: " + msg)
			continue
		var holder := Node3D.new()
		holder.name = "Module_" + id
		holder.set_meta("module_id", id)
		holder.set_meta("source", model_res)
		holder.position = Vector3(float(it["x"]), float(it["y"]), float(it["z"]))
		holder.rotation_degrees = Vector3(0.0, float(it["yaw_deg"]), 0.0)
		var sc := maxf(float(it["scale"]), 0.01)
		holder.scale = Vector3.ONE * sc
		holder.visible = bool(it["show"])
		root.add_child(holder)
		# GLB 根节点挂到 holder 下；若模型自带非幂等变换也没关系，holder 负责摆放
		holder.add_child(inst)
		# 物理（可选）
		var physics_info := {"enabled": bool(it["physics"]), "mode": "none", "collider": null}
		if bool(it["physics"]):
			var col_res := str(it["collision_scene"])
			var col_inst: Node = null
			if col_res != "" and ResourceLoader.exists(col_res):
				var cres := ResourceLoader.load(col_res)
				if cres is PackedScene:
					col_inst = (cres as PackedScene).instantiate()
			if col_inst != null:
				col_inst.name = "Collision_" + id
				holder.add_child(col_inst)
				physics_info["mode"] = "collision_scene"
				physics_info["collider"] = col_res
			else:
				# 兜底：按世界尺度 AABB 建盒（holder 的缩放已生效，把盒放到 holder 的局部空间，用 holder 自身坐标即可）
				var col_box := StaticBody3D.new()
				col_box.name = "CollisionBox_" + id
				col_box.set_meta("collision_mode", "aabb_box_fallback")
				var cs := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				# 局部 AABB（相对 holder 局部空间，不受 holder 自身缩放/旋转影响）
				var box := _local_aabb(holder)
				var sz := box.size
				shape.size = Vector3(maxf(sz.x, 0.05), maxf(sz.y, 0.05), maxf(sz.z, 0.05))
				cs.shape = shape
				cs.position = box.position + sz * 0.5
				col_box.add_child(cs)
				holder.add_child(col_box)
				physics_info["mode"] = "aabb_box_fallback"
				physics_info["size"] = [snappedf(sz.x, 0.01), snappedf(sz.y, 0.01), snappedf(sz.z, 0.01)]
		var entry := it.duplicate(true)
		entry["node_name"] = holder.name
		entry["physics_info"] = physics_info
		(out["entries"] as Array).append(entry)
		(out["nodes"] as Dictionary)[id] = holder
	return out


## 统计模块占用的 GB 与节点数（面板自检用）
static func summarize_nodes(nodes: Dictionary) -> Dictionary:
	var visible_count := 0
	var total_meshes := 0
	var total_tris := 0
	for id in nodes.keys():
		var n: Node3D = nodes[id]
		if not is_instance_valid(n):
			continue
		if n.visible:
			visible_count += 1
		var meshes: Array = []
		_collect_meshes(n, meshes)
		total_meshes += meshes.size()
		for m in meshes:
			var mesh := (m as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
					total_tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
					total_tris += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return {"modules": nodes.size(), "visible_modules": visible_count, "module_meshes": total_meshes, "module_triangles": total_tris}