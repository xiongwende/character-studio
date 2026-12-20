@tool
extends SubViewport
class_name RolePreviewViewport
## CharacterStudio v2.0 · 角色工坊 3D 预览视口
## 独立 SubViewport（own_world_3d），承载中模网格 / 外部 GLB / 旧精灵兜底三层回退；
## 支持 3/4 旋转、缩放、三档光照（柔光 / 暖灯 / 雨夜）与三套背景（宣纸 / 暮金 / 夜色）。

signal role_changed(info: Dictionary)

const Bridge := preload("res://addons/character_studio/role3d/role_mesh_bridge.gd")

const ROLE_FALLBACK: Dictionary = {
	"ahe": {"name": "阿禾", "title": "茶肆少女"},
	"res_gu": {"name": "顾婶", "title": "街坊"},
}
const LIGHTINGS: Array[String] = ["studio", "dusk", "rain"]
const LIGHT_LABELS: Dictionary = {"studio": "晨光", "dusk": "暮光", "rain": "夜灯"}
const BACKGROUNDS: Array[String] = ["paper", "grey", "dark"]
const BG_LABELS: Dictionary = {"paper": "宣纸底", "grey": "舞台灰", "dark": "中性暗底"}
const BG_PALETTE: Dictionary = {
	"paper": {"top": Color(0.945, 0.918, 0.855), "bottom": Color(0.800, 0.765, 0.690), "halo": Color(1.0, 0.955, 0.85), "halo_strength": 0.55, "vignette": 0.30, "grain": 0.035, "ambient": Color(0.86, 0.82, 0.76), "ambient_energy": 0.34},
	"grey": {"top": Color(0.66, 0.66, 0.65), "bottom": Color(0.40, 0.41, 0.42), "halo": Color(0.85, 0.87, 0.90), "halo_strength": 0.38, "vignette": 0.35, "grain": 0.02, "ambient": Color(0.72, 0.74, 0.78), "ambient_energy": 0.30},
	"dark": {"top": Color(0.115, 0.125, 0.150), "bottom": Color(0.035, 0.040, 0.050), "halo": Color(0.35, 0.47, 0.62), "halo_strength": 0.34, "vignette": 0.42, "grain": 0.018, "ambient": Color(0.36, 0.42, 0.52), "ambient_energy": 0.22},
}
const LIGHT_SETUP: Dictionary = {
	"studio": {
		"key": {"color": Color(1.0, 0.955, 0.88), "energy": 0.90, "rot": Vector3(-36.0, 26.0, 0.0)},
		"fill": {"color": Color(0.72, 0.82, 1.0), "energy": 0.22, "rot": Vector3(-14.0, -52.0, 0.0)},
		"rim": {"color": Color(1.0, 0.82, 0.60), "energy": 0.40, "rot": Vector3(-28.0, 168.0, 0.0)},
		"tonemap_exposure": 1.0,
	},
	"dusk": {
		"key": {"color": Color(1.0, 0.70, 0.42), "energy": 1.05, "rot": Vector3(-18.0, 44.0, 0.0)},
		"fill": {"color": Color(0.55, 0.45, 0.78), "energy": 0.22, "rot": Vector3(-10.0, -64.0, 0.0)},
		"rim": {"color": Color(1.0, 0.56, 0.30), "energy": 0.55, "rot": Vector3(-22.0, 160.0, 0.0)},
		"tonemap_exposure": 1.05,
	},
	"rain": {
		"key": {"color": Color(0.68, 0.80, 1.0), "energy": 0.78, "rot": Vector3(-42.0, 18.0, 0.0)},
		"fill": {"color": Color(0.32, 0.44, 0.62), "energy": 0.20, "rot": Vector3(-12.0, -58.0, 0.0)},
		"rim": {"color": Color(1.0, 0.74, 0.44), "energy": 0.75, "rot": Vector3(-24.0, 172.0, 0.0)},
		"tonemap_exposure": 1.0,
	},
}

var current_role: String = "ahe"
var current_lighting: String = "studio"
var current_background: String = "paper"
var zoom_factor: float = 1.0
var yaw_degrees: float = 0.0
var _built: bool = false
var _pivot: Node3D
var _holder: Node3D
var _camera: Camera3D
var _env: Environment
var _we: WorldEnvironment
var _key_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _rim_light: DirectionalLight3D
var _backdrop_mat: ShaderMaterial
var _pedestal_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _shadow_mesh: MeshInstance3D
var _last_info: Dictionary = {}


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	own_world_3d = true
	transparent_bg = false
	if not (get_parent() is SubViewportContainer):
		size = Vector2i(640, 800)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	msaa_3d = Viewport.MSAA_4X
	screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.86, 0.83, 0.77)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.86, 0.82, 0.76)
	_env.ambient_light_energy = 0.55
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.22
	_env.glow_bloom = 0.06
	_env.glow_strength = 0.85
	_we = WorldEnvironment.new()
	_we.environment = _env
	add_child(_we)

	# 背景板（不随角色旋转）
	var bd := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(8.5, 6.2)
	bd.mesh = quad
	bd.position = Vector3(0.0, 1.55, -2.6)
	bd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_backdrop_mat = ShaderMaterial.new()
	_backdrop_mat.shader = load("res://addons/character_studio/role3d/role_backdrop.gdshader")
	_backdrop_mat.render_priority = -10
	bd.material_override = _backdrop_mat
	add_child(bd)

	# 底座 + 金属环 + 落地软影
	var ped := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.60
	cyl.bottom_radius = 0.68
	cyl.height = 0.08
	cyl.radial_segments = 48
	cyl.rings = 4
	ped.mesh = cyl
	ped.position = Vector3(0.0, -0.04, 0.0)
	_pedestal_mat = StandardMaterial3D.new()
	_pedestal_mat.albedo_color = Color(0.55, 0.47, 0.37)
	_pedestal_mat.roughness = 0.72
	_pedestal_mat.rim_enabled = true
	_pedestal_mat.rim = 0.25
	ped.material_override = _pedestal_mat
	add_child(ped)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.575
	torus.outer_radius = 0.625
	torus.rings = 48
	torus.ring_segments = 12
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.008, 0.0)
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(0.80, 0.66, 0.36)
	_ring_mat.metallic = 0.55
	_ring_mat.roughness = 0.38
	ring.material_override = _ring_mat
	add_child(ring)

	_shadow_mesh = MeshInstance3D.new()
	var sq := QuadMesh.new()
	sq.size = Vector2(1.55, 1.05)
	_shadow_mesh.mesh = sq
	_shadow_mesh.position = Vector3(0.0, 0.006, 0.0)
	_shadow_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_shadow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = load("res://addons/character_studio/role3d/role_shadow.gdshader")
	sm.render_priority = -2
	_shadow_mesh.material_override = sm
	add_child(_shadow_mesh)

	_pivot = Node3D.new()
	_pivot.name = "RolePivot"
	add_child(_pivot)
	_holder = Node3D.new()
	_holder.name = "RoleHolder"
	_pivot.add_child(_holder)

	_camera = Camera3D.new()
	_camera.fov = 28.0
	_camera.near = 0.05
	_camera.far = 30.0
	_camera.position = Vector3(0.0, 1.18, 4.45)
	add_child(_camera)
	_camera.look_at(Vector3(0.0, 0.92, 0.0), Vector3.UP)
	_camera.current = true

	_key_light = DirectionalLight3D.new()
	_key_light.shadow_enabled = true
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_key_light.directional_shadow_max_distance = 8.0
	_key_light.shadow_blur = 2.0
	add_child(_key_light)
	_fill_light = DirectionalLight3D.new()
	add_child(_fill_light)
	_rim_light = DirectionalLight3D.new()
	add_child(_rim_light)

	_apply_background()
	_apply_lighting()
	load_role(current_role)


func set_lighting(preset_id: String) -> void:
	if not LIGHTINGS.has(preset_id):
		return
	current_lighting = preset_id
	_ensure_built()
	_apply_lighting()


func set_background(mode: String) -> void:
	if not BG_PALETTE.has(mode):
		return
	current_background = mode
	_ensure_built()
	_apply_background()


func rotate_by(delta_deg: float) -> void:
	yaw_degrees = wrapf(yaw_degrees + delta_deg, -180.0, 180.0)
	_ensure_built()
	_pivot.rotation_degrees = Vector3(0.0, yaw_degrees, 0.0)


func set_yaw(deg: float) -> void:
	yaw_degrees = wrapf(deg, -180.0, 180.0)
	_ensure_built()
	_pivot.rotation_degrees = Vector3(0.0, yaw_degrees, 0.0)


func set_zoom(new_zoom: float) -> void:
	zoom_factor = clampf(new_zoom, 0.60, 1.55)
	_ensure_built()
	_camera.position = Vector3(0.0, 1.18, 4.45 * zoom_factor)
	_camera.look_at(Vector3(0.0, 0.92, 0.0), Vector3.UP)


func zoom_by(factor: float) -> void:
	set_zoom(zoom_factor * factor)


func reset_view() -> void:
	yaw_degrees = 0.0
	set_zoom(1.0)
	_pivot.rotation_degrees = Vector3.ZERO


func _apply_lighting() -> void:
	var setup: Dictionary = LIGHT_SETUP[current_lighting]
	for pair in [["key", _key_light], ["fill", _fill_light], ["rim", _rim_light]]:
		var d: Dictionary = setup[pair[0]]
		var l: DirectionalLight3D = pair[1]
		l.light_color = d["color"]
		l.light_energy = float(d["energy"])
		l.rotation_degrees = d["rot"]
	_env.tonemap_exposure = float(setup["tonemap_exposure"])
	# 夜色背景 + 柔光/暖灯时点亮轮廓灯，让中模在深底上也能读清剪影
	if _rim_light != null:
		_rim_light.visible = true


func _apply_background() -> void:
	var p: Dictionary = BG_PALETTE[current_background]
	_backdrop_mat.set_shader_parameter("color_top", p["top"])
	_backdrop_mat.set_shader_parameter("color_bottom", p["bottom"])
	_backdrop_mat.set_shader_parameter("halo_color", p["halo"])
	_backdrop_mat.set_shader_parameter("halo_strength", float(p["halo_strength"]))
	_backdrop_mat.set_shader_parameter("vignette", float(p["vignette"]))
	_backdrop_mat.set_shader_parameter("grain", float(p["grain"]))
	_env.background_color = p["bottom"]
	_env.ambient_light_color = p["ambient"]
	_env.ambient_light_energy = float(p["ambient_energy"])
	# 底座与金属环随背景冷暖微调
	if _pedestal_mat != null:
		if current_background == "dark":
			_pedestal_mat.albedo_color = Color(0.24, 0.27, 0.32)
			_ring_mat.albedo_color = Color(0.62, 0.72, 0.82)
		elif current_background == "grey":
			_pedestal_mat.albedo_color = Color(0.40, 0.40, 0.40)
			_ring_mat.albedo_color = Color(0.74, 0.74, 0.74)
		else:
			_pedestal_mat.albedo_color = Color(0.55, 0.47, 0.37)
			_ring_mat.albedo_color = Color(0.80, 0.66, 0.36)


func load_role(role_id: String) -> Dictionary:
	_ensure_built()
	current_role = role_id
	for c in _holder.get_children():
		c.queue_free()
	var info: Dictionary = {
		"id": role_id, "name": str(ROLE_FALLBACK.get(role_id, {}).get("name", role_id)),
		"title": str(ROLE_FALLBACK.get(role_id, {}).get("title", "")),
		"source": "none", "triCount": 0, "materials": [], "build_ms": 0,
	}
	# 1) 外部 GLB 槽优先
	var glb_slots: Array[String] = Bridge.find_glb_slots(role_id)
	if not glb_slots.is_empty():
		var glb_path: String = glb_slots[0]
		var inst: Node = _load_glb_scene(glb_path)
		if inst != null:
			_holder.add_child(inst)
			var fits := _fit_external_model(inst)
			info["source"] = "glb"
			info["path"] = glb_path
			info["triCount"] = int(fits.get("tris", 0))
			info["height"] = float(fits.get("height", 1.75))
			info["name"] = str(ROLE_FALLBACK.get(role_id, {}).get("name", role_id))
			info["materials"] = fits.get("materials", [])
			_last_info = info
			role_changed.emit(info)
			return info
	# 2) JSON 中模桥
	var json_path: String = Bridge.find_mesh_json(role_id)
	if json_path != "":
		var res: Dictionary = Bridge.build_from_file(json_path)
		if bool(res.get("ok", false)):
			var mi := MeshInstance3D.new()
			mi.name = "RoleMidMesh"
			mi.mesh = res["mesh"]
			var aabb: AABB = (res["mesh"] as ArrayMesh).get_aabb()
			var scl := 1.74 / maxf(aabb.size.y, 0.001)
			mi.scale = Vector3(scl, scl, scl)
			mi.position = Vector3(-aabb.get_center().x * scl, -aabb.position.y * scl, -aabb.get_center().z * scl)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_holder.add_child(mi)
			var jinfo: Dictionary = res.get("info", {})
			info["name"] = str(jinfo.get("name", info["name"]))
			info["title"] = str(jinfo.get("title", info["title"]))
			info["source"] = "json"
			info["path"] = json_path
			info["triCount"] = int(jinfo.get("triCount", 0))
			info["vertexCount"] = int(jinfo.get("vertexCount", 0))
			info["materials"] = jinfo.get("materials", [])
			info["surfaces"] = int(jinfo.get("surfaces", 0))
			info["build_ms"] = int(jinfo.get("build_ms", 0))
			info["height"] = float(jinfo.get("height", 1.74))
			_last_info = info
			role_changed.emit(info)
			return info
	# 3) 旧精灵兜底
	var strip := "res://assets/art/npc3d/%s/preview.png" % role_id
	if ResourceLoader.exists(strip):
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.32, 1.98)
		q.mesh = qm
		q.position = Vector3(0.0, 0.99, 0.0)
		var atlas := AtlasTexture.new()
		atlas.atlas = load(strip)
		atlas.region = Rect2(0.0, 0.0, 192.0, 288.0)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		sm.albedo_texture = atlas
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material_override = sm
		_holder.add_child(q)
		info["source"] = "sprite_fallback"
		info["path"] = strip
		_last_info = info
		role_changed.emit(info)
		return info
	info["source"] = "missing"
	_last_info = info
	role_changed.emit(info)
	return info


func _load_glb_scene(path: String) -> Node:
	# 先走已导入资源；没有 .import 的原始 GLB 用 GLTFDocument 直接解析（编辑器里拖入即可预览）
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is PackedScene:
			return (res as PackedScene).instantiate()
	var abs_path := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(abs_path):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(abs_path, st)
	if err != OK:
		return null
	return doc.generate_scene(st)

func _fit_external_model(inst: Node) -> Dictionary:
	# 统计所有 MeshInstance3D 的 AABB 与面数，把外部 GLB 归一到 1.74m 站姿、脚底贴底座
	var bounds := AABB()
	var first := true
	var tris := 0
	var mats: Array[String] = []
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			if mi.mesh == null:
				continue
			var local: AABB = mi.mesh.get_aabb()
			var xf: Transform3D = _relative_transform(mi, inst)
			var world_aabb: AABB = xf * local
			if first:
				bounds = world_aabb
				first = false
			else:
				bounds = bounds.merge(world_aabb)
			for si in range(mi.mesh.get_surface_count()):
				var arr: Array = mi.mesh.surface_get_arrays(si)
				var idx: Variant = arr[Mesh.ARRAY_INDEX]
				if idx != null and (idx as PackedInt32Array).size() > 0:
					tris += (idx as PackedInt32Array).size() / 3
				else:
					tris += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
				var mname := ""
				var m: Material = mi.get_active_material(si)
				if m != null and m.resource_name != "":
					mname = m.resource_name
				mats.append(mname if mname != "" else "surface_%d" % si)
	if first:
		return {"tris": 0, "height": 1.74, "materials": []}
	var h: float = maxf(bounds.size.y, 0.001)
	var scl := 1.74 / h
	inst.scale = Vector3.ONE * scl
	inst.position = Vector3(-bounds.get_center().x * scl, -bounds.position.y * scl, -bounds.get_center().z * scl)
	return {"tris": tris, "height": 1.74, "materials": mats}


func _relative_transform(node: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	if root is Node3D:
		xf = (root as Node3D).transform * xf
	return xf


func get_info() -> Dictionary:
	return _last_info.duplicate(true)


func status_text() -> String:
	if _last_info.is_empty():
		return "尚未载入角色"
	var src: String = str(_last_info.get("source", "none"))
	var nm: String = str(_last_info.get("name", current_role))
	var tri := int(_last_info.get("triCount", 0))
	var ml: Array = _last_info.get("materials", [])
	match src:
		"json":
			return "%s · 中模 %s 面 · %d 材质 · 网格桥 %d ms" % [nm, _fmt_int(tri), ml.size(), int(_last_info.get("build_ms", 0))]
		"glb":
			return "%s · 外部 GLB %s 面 · %d 材质槽" % [nm, _fmt_int(tri), ml.size()]
		"sprite_fallback":
			return "%s · 中模 JSON 缺失，已回退旧精灵帧（192×288）" % nm
		_:
			return "%s · 无可用模型" % nm


static func _fmt_int(v: int) -> String:
	var s := str(v)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out