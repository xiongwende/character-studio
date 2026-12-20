@tool
extends SubViewportContainer
class_name CsVectorModelView
## CharacterStudio v2.6 · 矢量设定页的轻量 3D 模型预览（vector_model_view.gd）
## 只做“导入 GLB → 自动居中缩放 → 转台预览”，不依赖场景导入缓存（GLTFDocument 运行时读取）。

var _vp: SubViewport
var _pivot: Node3D
var _camera: Camera3D
var _built := false
var _loaded_path := ""
var _last_error := ""
var _aabb_size := Vector3.ZERO
var _mesh_count := 0
var _triangles := 0


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	stretch = true
	custom_minimum_size = Vector2(320, 260)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.name = "ModelViewport"
	_vp.own_world_3d = true
	_vp.transparent_bg = false
	_vp.size = Vector2i(640, 480)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.90, 0.88, 0.83)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.83, 0.77)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_camera = Camera3D.new()
	_camera.fov = 32.0
	_camera.near = 0.05
	_camera.far = 80.0
	_vp.add_child(_camera)
	_camera.look_at_from_position(Vector3(2.7, 1.85, 3.3), Vector3.ZERO, Vector3.UP)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.86)
	key.light_energy = 1.25
	key.rotation_degrees = Vector3(-36, 34, 0)
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.70, 0.80, 1.0)
	fill.light_energy = 0.45
	fill.rotation_degrees = Vector3(-16, -52, 0)
	_vp.add_child(fill)
	_pivot = Node3D.new()
	_pivot.name = "ModelPivot"
	_vp.add_child(_pivot)


func clear_model() -> void:
	_last_error = ""
	if _pivot != null:
		for c in _pivot.get_children():
			_pivot.remove_child(c)
			c.queue_free()
		_pivot.transform = Transform3D.IDENTITY
	_loaded_path = ""
	_aabb_size = Vector3.ZERO
	_mesh_count = 0
	_triangles = 0


func load_glb(abs_path: String) -> Dictionary:
	_ensure_built()
	clear_model()
	if abs_path == "" or not FileAccess.file_exists(abs_path):
		_last_error = "找不到 GLB 文件：%s" % abs_path
		return {"ok": false, "error": _last_error}
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(abs_path, state)
	if err != OK:
		_last_error = "GLB 读取失败（错误码 %d）：%s" % [err, abs_path.get_file()]
		return {"ok": false, "error": _last_error}
	var scene: Node = doc.generate_scene(state)
	if scene == null:
		_last_error = "GLB 生成场景失败：%s" % abs_path.get_file()
		return {"ok": false, "error": _last_error}
	_pivot.add_child(scene)
	_collect_stats(scene)
	var aabb := _calc_aabb(scene, Transform3D.IDENTITY)
	if aabb.size.length() < 0.0001:
		aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	var max_dim := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	var s := 2.0 / maxf(max_dim, 0.0001)
	_pivot.scale = Vector3(s, s, s)
	_pivot.position = -aabb.get_center() * s
	_loaded_path = abs_path
	_aabb_size = aabb.size
	return {"ok": true, "path": abs_path, "aabb_size": aabb.size, "scale": s}


func _calc_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var xf := parent_xform
	if node is Node3D:
		xf = parent_xform * (node as Node3D).transform
	var out := AABB()
	var has := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var box := xf * mi.get_aabb()
		out = box
		has = true
	for c in node.get_children():
		var sub := _calc_aabb(c, xf)
		if sub.size.length() > 0.00001 or sub.position.length() > 0.00001:
			if not has:
				out = sub
				has = true
			else:
				out = out.merge(sub)
	if not has:
		return AABB()
	return out


func _collect_stats(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		if mesh != null:
			_mesh_count += 1
			for si in range(mesh.get_surface_count()):
				var arr := mesh.surface_get_arrays(si)
				if arr.is_empty():
					continue
				var idx: Variant = arr[Mesh.ARRAY_INDEX]
				if idx != null and typeof(idx) != TYPE_NIL and int(idx.size()) > 0:
					_triangles += int(idx.size()) / 3
				else:
					var verts: Variant = arr[Mesh.ARRAY_VERTEX]
					if verts != null and typeof(verts) != TYPE_NIL:
						_triangles += int(verts.size()) / 3
	for c in node.get_children():
		_collect_stats(c)


func programmatic_get_state() -> Dictionary:
	return {
		"built": _built, "loaded": _loaded_path != "", "path": _loaded_path, "error": _last_error,
		"aabb_size": _aabb_size, "mesh_count": _mesh_count, "triangles": _triangles,
	}