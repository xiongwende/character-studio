@tool
extends Node3D
## 国风 2.5D 舞台：云溪主街（纯 GDScript + Godot 3D 节点）。
## 场景、建筑、材质、光照、相机、粒子全部程序化生成；外部贴图/GLB 槽可选替换。
## 本类被舞台工坊面板、资源包预览与截图脚本共用。

const MatsScript := preload("res://addons/character_studio/stage/stage_materials.gd")
const LightingScript := preload("res://addons/character_studio/stage/stage_lighting.gd")
const ModuleLibraryScript := preload("res://addons/character_studio/stage/module_library.gd")

var mats
var lighting
var env: Environment
var sky: Sky
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D
var spot_light: SpotLight3D
var camera: Camera3D
var cam_attr: CameraAttributesPractical
var lantern_lights: Array = []
var character_mats: Array = []
var particles_by_kind: Dictionary = {}
var backdrop_cards: Array = []
var fg_cards: Array = []
var groups: Dictionary = {}
var modules_root: Node3D = null
var module_nodes: Dictionary = {}
var module_entries: Array = []
var module_warnings: Array = []
var show_flags: Dictionary = {
	"ground": true, "buildings": true, "water": true, "trees": true,
	"characters": true, "backdrop": true, "foreground": true, "particles": true,
	"modules": true
}
var current_preset := "morning"
var current_seed := 20261219
var current_preset_data: Dictionary = {}
var cam_target := Vector3(-0.15, 2.0, -0.5)
var cam_yaw := 45.0
var cam_pitch := 35.0
var cam_ortho_size := 13.6
var build_ms := 0

@export var scene_setup: Dictionary = {}

func _ready() -> void:
	if env != null or get_child_count() > 0:
		return
	if not scene_setup.is_empty():
		# 由舞台工坊「保存舞台 .tscn」写入的 setup：打开场景时按预设全文 / 种子 / 相机 / 显示开关自动重建
		var sd: Dictionary = scene_setup
		var pd: Dictionary = sd.get("preset_data", {}) if typeof(sd.get("preset_data", {})) == TYPE_DICTIONARY else {}
		build(str(sd.get("preset_id", "morning")), int(sd.get("seed", 20261219)), pd)
		apply_camera(float(sd.get("ortho", 13.6)), float(sd.get("yaw", 45.0)), float(sd.get("pitch", 35.0)))
		var sf: Dictionary = sd.get("show_flags", {}) if typeof(sd.get("show_flags", {})) == TYPE_DICTIONARY else {}
		for k in sf.keys():
			set_show_flag(str(k), bool(sf[k]))
		if not bool(sd.get("dof", true)) and cam_attr != null:
			cam_attr.dof_blur_far_enabled = false
	else:
		build("morning", 20261219)

func build(preset_id: String = "morning", seed_val: int = 20261219, preset_data: Dictionary = {}) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	_clear()
	current_seed = seed_val
	mats = MatsScript.new()
	lighting = LightingScript.new()
	_build_camera_and_env()
	_build_lights()
	_build_ground()
	_build_water()
	_build_buildings()
	_build_trees()
	_build_characters()
	_build_backdrop()
	_build_foreground()
	_build_modules()
	_build_particles()
	_batch_static_groups()
	var preset: Dictionary
	if not preset_data.is_empty():
		preset = preset_data
	else:
		preset = lighting.load_preset(preset_id)
	current_preset_data = preset
	current_preset = str(preset.get("id", preset_id))
	lighting.apply(self, preset)
	_apply_show_flags()
	build_ms = Time.get_ticks_msec() - t0
	return get_stats()

func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	lantern_lights.clear()
	character_mats.clear()
	particles_by_kind.clear()
	backdrop_cards.clear()
	fg_cards.clear()
	groups.clear()
	modules_root = null
	module_nodes.clear()
	module_entries.clear()
	module_warnings.clear()
	env = null; sky = null; sky_mat = null
	sun = null; fill_light = null; spot_light = null; camera = null; cam_attr = null

func _build_modules() -> void:
	var r := ModuleLibraryScript.build_into(self)
	modules_root = r.get("root", null) as Node3D
	module_nodes = r.get("nodes", {})
	module_entries = r.get("entries", [])
	module_warnings = r.get("warnings", [])
	# 模块默认显隐来自预设；用户切换后的开关值存在 show_flags["module_<id>"]，重建时保留
	for e in module_entries:
		var d: Dictionary = e
		var key := "module_" + str(d.get("id", ""))
		if not show_flags.has(key):
			show_flags[key] = bool(d.get("show", true))
	if not bool(show_flags.get("modules", true)):
		if modules_root != null and is_instance_valid(modules_root):
			modules_root.visible = false

## 重新加载模块（GLB 重新生成/安装后调用）
func reload_modules() -> Dictionary:
	if modules_root != null and is_instance_valid(modules_root):
		remove_child(modules_root)
		modules_root.queue_free()
	modules_root = null
	module_nodes.clear()
	module_entries.clear()
	module_warnings.clear()
	_build_modules()
	_apply_show_flags()
	return {"ok": module_warnings.is_empty(), "count": module_nodes.size(), "warnings": module_warnings.duplicate()}

func set_module_show(id: String, on: bool) -> void:
	show_flags["module_" + id] = on
	_apply_show_flags()

func get_module_items() -> Array:
	var arr: Array = []
	for e in module_entries:
		var d: Dictionary = e
		arr.append({
			"id": str(d.get("id", "")), "label": str(d.get("label", "")),
			"model": str(d.get("model", "")), "show": bool(show_flags.get("module_" + str(d.get("id", "")), d.get("show", true))),
			"physics_info": d.get("physics_info", {}),
		})
	return arr

func _g(name: String) -> Node3D:
	if not groups.has(name) or not is_instance_valid(groups[name]):
		var n := Node3D.new()
		n.name = "Group_" + name
		add_child(n)
		groups[name] = n
	return groups[name]

func _build_camera_and_env() -> void:
	env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky = Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_energy_multiplier = 1.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	camera = Camera3D.new()
	camera.name = "StageCamera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 240.0
	camera.current = true
	cam_attr = CameraAttributesPractical.new()
	cam_attr.dof_blur_far_enabled = true
	cam_attr.dof_blur_far_distance = 58.0
	cam_attr.dof_blur_far_transition = 18.0
	cam_attr.dof_blur_amount = 0.04
	camera.attributes = cam_attr
	add_child(camera)
	apply_camera(cam_ortho_size, cam_yaw, cam_pitch)

func apply_camera(ortho_size: float, yaw_deg: float, pitch_deg: float) -> void:
	cam_ortho_size = clampf(ortho_size, 4.0, 20.0)
	cam_yaw = yaw_deg
	cam_pitch = clampf(pitch_deg, 18.0, 70.0)
	if camera == null:
		return
	camera.size = cam_ortho_size
	var yr := deg_to_rad(cam_yaw)
	var pr := deg_to_rad(cam_pitch)
	var dir := Vector3(sin(yr) * cos(pr), sin(pr), cos(yr) * cos(pr))
	var pos := cam_target + dir * 32.0
	camera.position = pos
	camera.look_at(cam_target, Vector3.UP)
	if cam_attr != null:
		cam_attr.dof_blur_far_distance = 58.0
		cam_attr.dof_blur_far_transition = 18.0
		cam_attr.dof_blur_amount = 0.04 if cam_pitch >= 30.0 else 0.02
	_layout_backdrop()

func set_preset(preset_id: String) -> void:
	var p: Dictionary = lighting.load_preset(preset_id)
	current_preset_data = p
	current_preset = str(p.get("id", preset_id))
	lighting.apply(self, p)

func set_preset_data(p: Dictionary) -> void:
	current_preset_data = p
	current_preset = str(p.get("id", "custom"))
	lighting.apply(self, p)

func _build_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	add_child(sun)
	fill_light = DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.shadow_enabled = false
	add_child(fill_light)
	spot_light = SpotLight3D.new()
	spot_light.name = "ShaftSpot"
	spot_light.position = Vector3(-8.5, 10.5, -6.0)
	spot_light.spot_angle = 30.0
	spot_light.spot_range = 48.0
	spot_light.spot_attenuation = 0.8
	spot_light.spot_angle_attenuation = 0.85
	spot_light.shadow_enabled = false
	add_child(spot_light)
	spot_light.look_at(Vector3(1.0, 0.0, 1.0), Vector3.UP)

# ── 基础网格助手 ─────────────────────────────────────────────

func _mesh_node(mesh: Mesh, mat: Material, pos: Vector3, parent: Node3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh_node(bm, mat, pos, parent, rot_deg)

func _plane(size: Vector2, pos: Vector3, mat: Material, parent: Node3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	return _mesh_node(pm, mat, pos, parent, rot_deg)

func _quad(size: Vector2, pos: Vector3, mat: Material, parent: Node3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var qm := QuadMesh.new()
	qm.size = size
	return _mesh_node(qm, mat, pos, parent, rot_deg)

func _cyl(top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, parent: Node3D, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	return _mesh_node(cm, mat, pos, parent, rot_deg)

func _sphere(r: float, pos: Vector3, mat: Material, parent: Node3D, scale: Vector3 = Vector3.ONE, segs: int = 16) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = segs
	sm.rings = maxi(6, segs / 2)
	var mi := _mesh_node(sm, mat, pos, parent)
	mi.scale = scale
	return mi

func _roof_mesh(w: float, d: float, h: float, nx: int = 14, nt: int = 5) -> ArrayMesh:
	## 曲面坡屋顶（脊在 x 方向中间，坡向 ±z；檐角微翘），UV 沿瓦垄排布。
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var halfd := d * 0.5
	for side: float in [1.0, -1.0]:
		var base_i := (0 if side > 0.0 else (nx + 1) * (nt + 1))
		for i in range(nx + 1):
			var u := float(i) / float(nx)
			var x := (u - 0.5) * w
			var corner := pow(abs(u - 0.5) * 2.0, 4.0)
			for j in range(nt + 1):
				var t := float(j) / float(nt)
				var y := h * (1.0 - pow(t, 0.72)) + 0.20 * corner * pow(t, 1.7)
				var p := Vector3(x, y, side * halfd * t)
				# 数值法线（保证朝上）
				var du := 0.01
				var u2 := clampf(u + du, 0.0, 1.0)
				var x2 := (u2 - 0.5) * w
				var corner2 := pow(abs(u2 - 0.5) * 2.0, 4.0)
				var y2 := h * (1.0 - pow(t, 0.72)) + 0.20 * corner2 * pow(t, 1.7)
				var pu := Vector3(x2, y2, side * halfd * t)
				var dt := 0.02
				var t2 := clampf(t + dt, 0.0, 1.0)
				var yt := h * (1.0 - pow(t2, 0.72)) + 0.20 * corner * pow(t2, 1.7)
				var pt := Vector3(x, yt, side * halfd * t2)
				var n := (pt - p).cross(pu - p)
				if n.length_squared() < 1e-9:
					n = Vector3.UP
				n = n.normalized()
				if n.y < 0.0:
					n = -n
				st.set_normal(n)
				st.set_uv(Vector2((x + w * 0.5) / 1.35, t * halfd / 0.95))
				st.add_vertex(p)
		for i in range(nx):
			for j in range(nt):
				var a := base_i + i * (nt + 1) + j
				var b := a + (nt + 1)
				var c := a + 1
				var dd := b + 1
				if side > 0.0:
					st.add_index(a); st.add_index(c); st.add_index(b)
					st.add_index(b); st.add_index(c); st.add_index(dd)
				else:
					st.add_index(a); st.add_index(b); st.add_index(c)
					st.add_index(b); st.add_index(dd); st.add_index(c)
	st.generate_tangents()
	return st.commit()

func _gable_mesh(w: float, d: float, top_y: float, ridge_h: float, cx: float, cz: float) -> ArrayMesh:
	# 两侧山墙（三角），避免从斜上方看到屋顶下空洞
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [1.0, -1.0]:
		var x := cx + s * (w * 0.5)
		var a := Vector3(x, top_y, cz - d * 0.5)
		var b := Vector3(x, top_y, cz + d * 0.5)
		var c := Vector3(x, top_y + ridge_h * 0.92, cz)
		var n := Vector3(s, 0.0, 0.0)
		var uvs: Array = [Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.5, 0.9)]
		var verts: Array = [a, b, c] if s > 0.0 else [a, c, b]
		for k in range(3):
			st.set_normal(n)
			st.set_uv(uvs[k])
			st.add_vertex(verts[k])
	st.generate_tangents()
	return st.commit()

# ── 地面 / 水面 / 桥 ─────────────────────────────────────────

func _build_ground() -> void:
	var g := _g("ground")
	var m_grass: Material = mats.get_mat("ground_grass")
	var m_earth: Material = mats.get_mat("earth")
	var m_stone: Material = mats.get_mat("stone_slab")
	var m_curb: Material = mats.get_mat("stone_light")
	# 大底：遮住 24×14 舞台边缘，让雾与远山收边
	_plane(Vector2(96, 72), Vector3(0, -0.08, -2), m_grass, g)
	# 主街（青石板）与两侧土路/草地过渡
	_plane(Vector2(25.0, 4.6), Vector3(0, 0.025, 0.0), m_stone, g)
	_plane(Vector2(25.0, 2.1), Vector3(0, 0.012, -3.35), m_earth, g)
	_plane(Vector2(25.0, 1.9), Vector3(0, 0.012, 3.18), m_earth, g)
	# 路缘石
	_box(Vector3(25.0, 0.12, 0.26), Vector3(0, 0.06, -2.36), m_curb, g)
	_box(Vector3(25.0, 0.12, 0.26), Vector3(0, 0.06, 2.36), m_curb, g)
	# 建筑前台阶与散石
	var m_wall: Material = mats.get_mat("stone_wall")
	for x: float in [-7.0, -2.0, 3.1]:
		_box(Vector3(2.2, 0.13, 0.55), Vector3(x, 0.065, -2.85), m_curb, g)
		_box(Vector3(2.9, 0.09, 0.85), Vector3(x, 0.045, -2.78), m_wall, g)
	# 街面排水/拼花小石带
	for i in range(7):
		var px := -11.0 + i * 3.65
		_box(Vector3(0.26, 0.035, 4.3), Vector3(px, 0.045, 0.0), m_curb, g)

func _build_water() -> void:
	var w := _g("water")
	var water_mat: ShaderMaterial = mats.make_water()
	_plane(Vector2(25.0, 1.86), Vector3(0, 0.05, 5.28), water_mat, w)
	# 石驳岸
	var m_wall: Material = mats.get_mat("stone_wall")
	var m_curb: Material = mats.get_mat("stone_light")
	for z: float in [4.27, 6.29]:
		_box(Vector3(25.4, 0.34, 0.30), Vector3(0, 0.14, z), m_wall, w)
		_box(Vector3(25.4, 0.09, 0.42), Vector3(0, 0.345, z), m_curb, w)
	# 水边青石台阶
	for i in range(3):
		_box(Vector3(1.7, 0.1, 0.35), Vector3(-7.2, 0.16 - i * 0.07, 4.48 + i * 0.26), m_curb, w)
	# 拱桥（x=4.3 跨水）
	_build_bridge(Vector3(4.3, 0.0, 5.28), w)

func _build_bridge(c: Vector3, parent: Node3D) -> void:
	var m_curb: Material = mats.get_mat("stone_light")
	var m_wall: Material = mats.get_mat("stone_wall")
	var span := 2.25
	var n := 9
	var arc := 0.46
	for i in range(n):
		var t := (float(i) + 0.5) / float(n)
		var z := c.z - span * 0.5 + span * t
		var y := 0.18 + arc * sin(PI * t)
		var slope := arc * PI / span * cos(PI * t)
		var rot := Vector3(-rad_to_deg(atan(slope)), 0.0, 0.0)
		_box(Vector3(2.25, 0.16, span / n + 0.05), Vector3(c.x, y, z), m_curb, parent, rot)
		# 栏杆
		for sx: float in [-1.06, 1.06]:
			_box(Vector3(0.10, 0.46, 0.12), Vector3(c.x + sx, y + 0.30, z), m_curb, parent, rot)
			_box(Vector3(0.08, 0.08, span / n + 0.05), Vector3(c.x + sx, y + 0.56, z), m_wall, parent, rot)
	# 四角望柱
	for ex: float in [-1.12, 1.12]:
		for ez: float in [c.z - span * 0.5, c.z + span * 0.5]:
			_box(Vector3(0.22, 0.85, 0.22), Vector3(c.x + ex, 0.42, ez), m_curb, parent)
			_sphere(0.13, Vector3(c.x + ex, 0.92, ez), m_curb, parent, Vector3.ONE, 10)

# ── 建筑群 ───────────────────────────────────────────────────

func _build_buildings() -> void:
	var b := _g("buildings")
	_build_shop(-7.0, -4.25, 4.5, 2.7, 2.75, 1.55, "sign_tea", "banner_red")
	_build_shop(-2.0, -4.25, 4.1, 2.6, 2.55, 1.45, "sign_shop", "banner_teal")
	_build_shop(3.15, -4.25, 4.3, 2.75, 2.85, 1.65, "sign_paper", "banner_red")
	# 偏屋/后宅（更小，形成层次）
	_build_shop(8.4, -4.7, 3.3, 2.4, 2.25, 1.35, "sign_clinic", "banner_teal")
	# 牌坊
	_build_gate(8.6, 0.0, b)
	# 街边摊位
	_build_stall(Vector3(-4.2, 0.0, 1.72), "banner_red", b)
	_build_stall(Vector3(0.75, 0.0, 1.78), "banner_teal", b)

func _build_shop(cx: float, cz: float, width: float, depth: float, wall_h: float, roof_h: float, sign_key: String, banner_key: String) -> void:
	var b := _g("buildings")
	var front := cz + depth * 0.5
	var m_wall: Material = mats.get_mat("plaster")
	var m_stone: Material = mats.get_mat("stone_wall")
	var m_wood: Material = mats.get_mat("wood_dark")
	var m_woodw: Material = mats.get_mat("wood_warm")
	var m_roof: Material = mats.get_mat("roof")
	var m_win: Material = mats.get_mat("window")
	var m_sign: Material = mats.get_mat(sign_key)
	# 墙体、勒脚、山墙
	_box(Vector3(width, wall_h, depth), Vector3(cx, wall_h * 0.5, cz), m_wall, b)
	_box(Vector3(width + 0.16, 0.34, depth + 0.16), Vector3(cx, 0.17, cz), m_stone, b)
	var gable := _gable_mesh(width, depth, wall_h, roof_h, cx, cz)
	_mesh_node(gable, m_wall, Vector3.ZERO, b)
	# 木构柱梁
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.18, wall_h, 0.18), Vector3(cx + sx * (width * 0.5 - 0.02), wall_h * 0.5, front + 0.02), m_wood, b)
	_box(Vector3(width + 0.16, 0.20, 0.16), Vector3(cx, wall_h - 0.05, front + 0.04), m_wood, b)
	_box(Vector3(width + 0.10, 0.16, 0.12), Vector3(cx, wall_h * 0.63, front + 0.04), m_wood, b)
	_box(Vector3(width + 0.10, 0.14, 0.12), Vector3(cx, 0.42, front + 0.04), m_wood, b)
	# 铺面：木门 + 木格窗
	_box(Vector3(width * 0.80, wall_h * 0.50, 0.06), Vector3(cx, 0.38 + wall_h * 0.25, front + 0.02), m_wood, b)
	var door_x := cx - width * 0.20
	_box(Vector3(0.92, 1.72, 0.09), Vector3(door_x, 0.36 + 0.86, front + 0.07), m_woodw, b)
	_box(Vector3(0.08, 1.72, 0.11), Vector3(door_x, 0.36 + 0.86, front + 0.08), m_wood, b)
	_box(Vector3(0.92, 0.08, 0.11), Vector3(door_x, 0.36 + 1.26, front + 0.08), m_wood, b)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.12, 1.86, 0.12), Vector3(door_x + sx * 0.50, 0.36 + 0.93, front + 0.08), m_wood, b)
	var win_x := cx + width * 0.18
	_quad(Vector2(width * 0.34, 1.16), Vector3(win_x, 0.42 + 0.92, front + 0.055), m_win, b)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.08, 1.28, 0.12), Vector3(win_x + sx * (width * 0.17 + 0.03), 0.42 + 0.92, front + 0.07), m_wood, b)
	_box(Vector3(width * 0.34 + 0.16, 0.10, 0.14), Vector3(win_x, 0.42 + 0.31, front + 0.07), m_wood, b)
	_box(Vector3(width * 0.34 + 0.16, 0.10, 0.14), Vector3(win_x, 0.42 + 1.54, front + 0.07), m_wood, b)
	# 台阶
	_box(Vector3(width * 0.52, 0.12, 0.42), Vector3(cx, 0.06, front + 0.22), mats.get_mat("stone_light"), b)
	# 屋顶（加深出檐，前檐微翘）
	var roof_w := width + 1.15
	var roof_d := depth + 0.95
	var roof_mesh := _roof_mesh(roof_w, roof_d, roof_h)
	_mesh_node(roof_mesh, m_roof, Vector3(cx, wall_h + 0.03, cz), b)
	# 脊梁 + 檐口封边
	_box(Vector3(roof_w + 0.12, 0.20, 0.22), Vector3(cx, wall_h + 0.03 + roof_h + 0.09, cz), m_wood, b)
	_box(Vector3(roof_w, 0.15, 0.13), Vector3(cx, wall_h + 0.08, cz + roof_d * 0.5 - 0.02), m_wood, b)
	_box(Vector3(roof_w, 0.15, 0.13), Vector3(cx, wall_h + 0.08, cz - roof_d * 0.5 + 0.02), m_wood, b)
	# 檐角小翘头
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.32, 0.12, 0.18), Vector3(cx + sx * (roof_w * 0.5 + 0.02), wall_h + 0.30, cz + roof_d * 0.5 - 0.12), m_wood, b, Vector3(0, 0, -sx * 16.0))
	# 牌匾（挂在檐口下沿，避开出檐遮挡）
	var sign_z := front + 0.64
	var sign_y := wall_h - 0.28
	_box(Vector3(1.92, 0.70, 0.08), Vector3(cx, sign_y, sign_z - 0.06), m_wood, b)
	_quad(Vector2(1.80, 0.60), Vector3(cx, sign_y, sign_z - 0.012), m_sign, b, Vector3(-4.0, 0.0, 0.0))
	for sx: float in [-0.78, 0.78]:
		_cyl(0.012, 0.012, 0.35, Vector3(cx + sx, sign_y + 0.50, sign_z - 0.04), m_wood, b, Vector3.ZERO, 5)
	# 幌子
	var ban_mat: Material = mats.get_mat(banner_key)
	var ban_x := cx + width * 0.34
	_quad(Vector2(0.42, 1.48), Vector3(ban_x, wall_h - 1.12, front + 0.54), ban_mat, b)
	_box(Vector3(0.56, 0.06, 0.06), Vector3(ban_x, wall_h - 0.36, front + 0.54), m_wood, b)
	_cyl(0.010, 0.010, 0.42, Vector3(ban_x - 0.24, wall_h - 0.2, front + 0.54), m_wood, b, Vector3(0, 0, 90), 5)
	# 灯笼两盏（檐下前沿，前后错开）
	var lantern_mat: Material = mats.get_mat("lantern")
	for sx: float in [-1.0, 1.0]:
		var lx := cx + sx * (width * 0.36)
		var ly := wall_h - 0.50
		var lz := front + 0.62
		_cyl(0.012, 0.012, 0.34, Vector3(lx, ly + 0.43, lz), m_wood, b, Vector3.ZERO, 5)
		_sphere(0.24, Vector3(lx, ly, lz), lantern_mat, b, Vector3(0.92, 1.15, 0.92), 16)
		_cyl(0.085, 0.10, 0.075, Vector3(lx, ly + 0.29, lz), m_wood, b, Vector3.ZERO, 10)
		_cyl(0.10, 0.07, 0.07, Vector3(lx, ly - 0.30, lz), m_wood, b, Vector3.ZERO, 10)
		var ol := OmniLight3D.new()
		ol.position = Vector3(lx, ly - 0.08, lz + 0.15)
		ol.omni_range = 6.0
		ol.omni_attenuation = 1.1
		ol.shadow_enabled = false
		ol.name = "LanternLight"
		b.add_child(ol)
		lantern_lights.append(ol)

func _build_gate(cx: float, cz: float, parent: Node3D) -> void:
	var m_wood: Material = mats.get_mat("wood_dark")
	var m_stone: Material = mats.get_mat("stone_wall")
	var m_curb: Material = mats.get_mat("stone_light")
	var m_roof: Material = mats.get_mat("roof")
	for sz: float in [-1.0, 1.0]:
		var pz := cz + sz * 2.05
		_box(Vector3(0.52, 0.42, 0.52), Vector3(cx, 0.21, pz), m_curb, parent)
		_box(Vector3(0.24, 3.30, 0.24), Vector3(cx, 2.05, pz), m_wood, parent)
		_box(Vector3(0.32, 0.12, 0.32), Vector3(cx, 3.76, pz), m_curb, parent)
	_box(Vector3(0.30, 0.34, 4.75), Vector3(cx, 2.95, cz), m_wood, parent)
	_box(Vector3(0.26, 0.24, 4.20), Vector3(cx, 2.39, cz), m_wood, parent)
	# 小屋顶：_roof_mesh 的脊沿 x，旋转 90° 后沿 z 跨过街道
	var gate_roof := _roof_mesh(5.15, 1.25, 0.62, 12, 4)
	_mesh_node(gate_roof, m_roof, Vector3(cx, 3.24, cz), parent, Vector3(0.0, 90.0, 0.0))
	# 匾额：朝 +x 面向镜头侧
	var m_sign: Material = mats.get_mat("sign_gate")
	_box(Vector3(0.10, 0.62, 1.72), Vector3(cx + 0.12, 2.67, cz), m_wood, parent)
	_quad(Vector2(1.62, 0.54), Vector3(cx + 0.18, 2.67, cz), m_sign, parent, Vector3(0.0, 90.0, 0.0))

func _build_stall(pos: Vector3, banner_key: String, parent: Node3D) -> void:
	var m_wood: Material = mats.get_mat("wood_warm")
	var m_dark: Material = mats.get_mat("wood_dark")
	var m_cloth: Material = mats.get_mat(banner_key)
	var m_lantern: Material = mats.get_mat("lantern")
	# 摊台
	_box(Vector3(2.1, 0.62, 1.05), pos + Vector3(0, 0.31, 0), m_wood, parent)
	_box(Vector3(2.28, 0.08, 1.22), pos + Vector3(0, 0.66, 0), m_dark, parent)
	for sx: float in [-0.95, 0.95]:
		for sz: float in [-0.45, 0.45]:
			_box(Vector3(0.09, 1.95, 0.09), pos + Vector3(sx, 0.98, sz), m_dark, parent)
	# 布棚顶：略倾斜的布面 + 垂边
	_box(Vector3(2.45, 0.06, 1.55), pos + Vector3(0, 2.05, 0.04), m_cloth, parent, Vector3(-7.0, 0.0, 0.0))
	_box(Vector3(2.45, 0.26, 0.05), pos + Vector3(0, 1.92, 0.79), m_cloth, parent)
	# 台面货品：蒸笼/竹筐/陶罐
	_cyl(0.24, 0.24, 0.16, pos + Vector3(-0.52, 0.84, 0.10), mats.get_mat("wood_warm"), parent, Vector3.ZERO, 14)
	_cyl(0.20, 0.20, 0.14, pos + Vector3(-0.52, 0.98, 0.10), mats.get_mat("wood_warm"), parent, Vector3.ZERO, 14)
	_sphere(0.20, pos + Vector3(0.16, 0.84, 0.06), mats.get_mat("earth"), parent, Vector3(1.0, 0.55, 1.0), 12)
	_sphere(0.17, pos + Vector3(0.62, 0.82, -0.06), mats.get_mat("stone_light"), parent, Vector3(1.0, 0.95, 1.0), 12)
	# 小灯笼
	_sphere(0.17, pos + Vector3(1.08, 1.74, 0.70), m_lantern, parent, Vector3(0.92, 1.12, 0.92), 12)
	_cyl(0.010, 0.010, 0.26, pos + Vector3(1.08, 1.98, 0.70), m_dark, parent, Vector3.ZERO, 5)
	var ol := OmniLight3D.new()
	ol.position = pos + Vector3(1.08, 1.62, 0.80)
	ol.omni_range = 5.0
	ol.omni_attenuation = 1.15
	ol.shadow_enabled = false
	parent.add_child(ol)
	lantern_lights.append(ol)

# ── 植被 / 石头 ──────────────────────────────────────────────

func _build_trees() -> void:
	var t := _g("trees")
	# 竹林（沿河岸与屋后）
	_add_bamboo(Vector3(-11.0, 0.0, 6.65), 4.6)
	_add_bamboo(Vector3(-8.6, 0.0, 6.55), 3.9)
	_add_bamboo(Vector3(10.6, 0.0, 6.45), 4.4)
	_add_bamboo(Vector3(10.9, 0.0, -2.6), 4.2)
	_add_bamboo(Vector3(-11.3, 0.0, -2.4), 4.0)
	# 垂柳（近水，树冠下垂）
	_add_willow(Vector3(-5.4, 0.0, 3.75), 4.3, 2.6)
	_add_willow(Vector3(6.9, 0.0, 3.85), 3.9, 2.35)
	# 石头 / 岸边苔石
	var m_stone: Material = mats.get_mat("stone_wall")
	for p: Vector3 in [Vector3(-9.6, 0.2, 4.55), Vector3(-2.4, 0.16, 4.65), Vector3(7.2, 0.18, 4.6), Vector3(1.6, 0.15, 6.0), Vector3(8.4, 0.17, 6.05)]:
		_sphere(0.34, p, m_stone, t, Vector3(1.25, 0.72, 0.95), 10)

func _add_bamboo(pos: Vector3, h: float) -> void:
	var t := _g("trees")
	var mat: Material = mats.get_mat("bamboo")
	var w := h * 0.50
	for ang: float in [0.0, 62.0, -58.0]:
		var mi := _quad(Vector2(w, h), pos + Vector3(0, h * 0.5, 0), mat, t, Vector3(0, ang, 0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _add_willow(pos: Vector3, trunk_h: float, canopy_h: float) -> void:
	var t := _g("trees")
	var m_bark: Material = mats.get_mat("bark")
	_cyl(0.11, 0.22, trunk_h, pos + Vector3(0, trunk_h * 0.5, 0), m_bark, t, Vector3(4.0, 0.0, -5.0), 10)
	_cyl(0.07, 0.10, 1.1, pos + Vector3(0.24, trunk_h - 0.05, 0.10), m_bark, t, Vector3(12.0, 0.0, -38.0), 8)
	var mat: Material = mats.get_mat("willow")
	var cy := trunk_h + canopy_h * 0.5 - 0.18
	for ang: float in [0.0, 58.0, -62.0, 118.0]:
		_quad(Vector2(canopy_h * 0.80, canopy_h), pos + Vector3(0, cy, 0), mat, t, Vector3(0, ang, 0))

# ── 角色纸片人 ───────────────────────────────────────────────

func _character_texture(role_id: String) -> Dictionary:
	## 外部高清槽优先：res://assets/art/stage/characters/<id>/idle_down.png 或 down.png（裁 192×288）
	var ext_dir := "res://assets/art/stage/characters/" + role_id
	for cand in [ext_dir.path_join("idle_down.png"), ext_dir.path_join("down.png")]:
		if FileAccess.file_exists(cand):
			var reg := Rect2()
			if cand.ends_with("down.png"):
				reg = Rect2(0, 0, 192, 288)
			return {"path": cand, "region": reg, "source": "外部角色槽"}
	# 资源包角色槽优先（ArtPack 导入写到这里）：stage/materials/slots/characters/<id>_idle_down.png 或 <id>.png
	var slot_dir := "res://addons/character_studio/stage/materials/slots/characters"
	for cand2 in [slot_dir.path_join(role_id + "_idle_down.png"), slot_dir.path_join(role_id + ".png")]:
		if FileAccess.file_exists(cand2):
			return {"path": cand2, "region": Rect2(), "source": "资源包角色槽"}
	var short := role_id.replace("res_", "")
	for nm in ["char_" + role_id, "char_" + short]:
		var info: Dictionary = mats.texture_path(nm)
		if not str(info.get("path", "")).is_empty():
			return {"path": str(info["path"]), "region": Rect2(), "source": "随包示例"}
	return {"path": "", "region": Rect2(), "source": "缺失"}

func _build_characters() -> void:
	var c := _g("characters")
	_add_billboard_character("ahe", Vector3(-2.35, 0.03, 0.95), 1.95, 0.0)
	_add_billboard_character("res_gu", Vector3(2.35, 0.03, 0.45), 1.90, -6.0)

func _add_billboard_character(role_id: String, pos: Vector3, height: float, yaw_deg: float) -> void:
	var c := _g("characters")
	var info := _character_texture(role_id)
	var path := str(info.get("path", ""))
	var w := height * 0.667
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.rotation_degrees.y = yaw_deg
	c.add_child(pivot)
	if not path.is_empty():
		var cmat: StandardMaterial3D = mats.make_character_material(path, info.get("region", Rect2()))
		character_mats.append(cmat)
		var qm := QuadMesh.new()
		qm.size = Vector2(w, height)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = cmat
		mi.position = Vector3(0, height * 0.5, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.name = "Char_" + role_id
		pivot.add_child(mi)
	# 接触影
	var sh_mat: Material = mats.get_mat("shadow_blob")
	var plane := PlaneMesh.new()
	plane.size = Vector2(w * 1.25, w * 0.78)
	var sh := _mesh_node(plane, sh_mat, pos + Vector3(0.02, 0.012, 0.06), c)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sh.rotation_degrees.y = yaw_deg

# ── 远景与前景 ───────────────────────────────────────────────

func _cam_axes() -> Dictionary:
	var yr := deg_to_rad(cam_yaw)
	var pr := deg_to_rad(cam_pitch)
	var forward := Vector3(-sin(yr) * cos(pr), -sin(pr), -cos(yr) * cos(pr))
	var right := Vector3(cos(yr), 0.0, -sin(yr))
	var up := right.cross(forward).normalized()
	return {"forward": forward, "right": right, "up": up}

func _add_screen_card(parent: Node3D, store: Array, mat: Material, sh: float, sv: float, depth: float, size: Vector2) -> void:
	var qm := QuadMesh.new()
	qm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	store.append({"mat": mat, "sh": sh, "sv": sv, "depth": depth, "size": size, "node": mi})

func _build_backdrop() -> void:
	var b := _g("backdrop")
	var m_sky: ShaderMaterial = mats.make_backdrop_sky()
	var m_far: Material = mats.get_mat("mountain_far")
	var m_near: Material = mats.get_mat("mountain_near")
	var m_cloud: Material = mats.get_mat("cloud")
	var m_mist: ShaderMaterial = mats.make_mist_band()
	# 天幕、远山、近山、云带、横向雾带：屏幕对齐卡片，正交投影下构图稳定，后排建筑会被前排正确遮挡。
	_add_screen_card(b, backdrop_cards, m_sky, 0.0, 3.9, 8.95, Vector2(50.0, 14.5))
	_add_screen_card(b, backdrop_cards, m_far, -2.0, 6.2, 8.65, Vector2(36.0, 10.5))
	_add_screen_card(b, backdrop_cards, m_near, 8.8, 5.6, 8.25, Vector2(24.0, 8.4))
	_add_screen_card(b, backdrop_cards, m_near, -10.8, 5.3, 8.3, Vector2(18.0, 7.2))
	_add_screen_card(b, backdrop_cards, m_cloud, -7.2, 5.0, 7.85, Vector2(17.0, 5.0))
	_add_screen_card(b, backdrop_cards, m_cloud, 2.6, 5.8, 7.75, Vector2(19.0, 5.5))
	_add_screen_card(b, backdrop_cards, m_cloud, 9.4, 6.0, 7.8, Vector2(15.0, 4.6))
	_add_screen_card(b, backdrop_cards, m_mist, 0.0, 3.55, 5.0, Vector2(48.0, 5.4))
	_layout_backdrop()

func _layout_backdrop() -> void:
	if backdrop_cards.is_empty() and fg_cards.is_empty():
		return
	var ax := _cam_axes()
	var right: Vector3 = ax["right"]
	var up: Vector3 = ax["up"]
	var forward: Vector3 = ax["forward"]
	var scl := cam_ortho_size / 13.6
	for arr in [backdrop_cards, fg_cards]:
		var is_fg: bool = arr == fg_cards
		for rec in arr:
			var node: MeshInstance3D = rec.get("node")
			if node == null or not is_instance_valid(node):
				continue
			var sh := float(rec.get("sh", 0.0)) * scl
			var sv := float(rec.get("sv", 0.0)) * scl
			var base_depth := float(rec.get("depth", 8.0))
			var depth := base_depth if is_fg else base_depth + (1.0 - scl) * 4.0
			var origin := cam_target + right * sh + up * sv + forward * depth
			var basis := Basis(right * scl, up * scl, -forward)
			node.transform = Transform3D(basis, origin)

func _batch_static_groups() -> void:
	for gname in ["ground", "buildings", "water", "trees"]:
		if groups.has(gname) and is_instance_valid(groups[gname]):
			_batch_group(groups[gname])

func _batch_group(group: Node3D) -> void:
	## 把同组、同材质的静态 MeshInstance 合并成一个 ArrayMesh，压低 draw call。
	var by_mat: Dictionary = {}
	for ch in group.get_children():
		if not (ch is MeshInstance3D):
			continue
		var mi := ch as MeshInstance3D
		if mi.mesh == null or mi.material_override == null:
			continue
		if mi.material_override is ShaderMaterial:
			continue
		if mi.mesh is QuadMesh and mi.material_override == mats.get_mat("shadow_blob"):
			continue
		if not by_mat.has(mi.material_override):
			by_mat[mi.material_override] = []
		by_mat[mi.material_override].append(mi)
	for mat in by_mat.keys():
		var list: Array = by_mat[mat]
		if list.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any_shadow := false
		var ok := true
		for item in list:
			var mi := item as MeshInstance3D
			if mi.mesh.get_surface_count() == 0:
				ok = false
				break
			for s in mi.mesh.get_surface_count():
				st.append_from(mi.mesh, s, mi.transform)
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				any_shadow = true
		if not ok:
			continue
		var merged := st.commit()
		if merged == null or merged.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		var rn := str((mat as Material).resource_name)
		node.name = "Batch_" + (rn if not rn.is_empty() else "mat")
		node.mesh = merged
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if any_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(node)
		for item in list:
			var mi := item as MeshInstance3D
			if is_instance_valid(mi):
				group.remove_child(mi)
				mi.free()

func _build_foreground() -> void:
	var f := _g("foreground")
	var m_willow: Material = mats.get_mat("willow")
	# 近景垂枝：屏幕对齐卡片贴在画面右下/左下角，只做边角遮挡不挡主体。
	_add_screen_card(f, fg_cards, m_willow, 12.25, -4.4, -3.2, Vector2(3.2, 5.0))
	_add_screen_card(f, fg_cards, m_willow, -12.55, -4.55, -2.9, Vector2(2.6, 4.2))
	_layout_backdrop()

func _make_particle_mesh(size: Vector2, color: Color, unshaded := true, billboard := false) -> Mesh:
	var qm := QuadMesh.new()
	qm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = null
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	m.vertex_color_use_as_albedo = true
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	qm.material = m
	return qm

func _build_particles() -> void:
	var p := _g("particles")
	# 雨丝
	var rain := CPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 900
	rain.lifetime = 1.05
	rain.preprocess = 1.0
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(16.0, 0.3, 15.0)
	rain.position = Vector3(0, 9.5, 0.5)
	rain.direction = Vector3(0.12, -1.0, -0.04)
	rain.spread = 2.0
	rain.gravity = Vector3(2.0, -16.0, 0.0)
	rain.initial_velocity_min = 13.0
	rain.initial_velocity_max = 18.0
	rain.scale_amount_min = 0.7
	rain.scale_amount_max = 1.25
	rain.particle_flag_align_y = true
	rain.mesh = _make_particle_mesh(Vector2(0.020, 0.62), Color(0.74, 0.86, 0.93, 0.42))
	rain.emitting = true
	p.add_child(rain)
	particles_by_kind["rain"] = rain
	# 浮尘 / 光点
	var dust := CPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 70
	dust.lifetime = 9.0
	dust.preprocess = 2.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(11.0, 2.8, 8.0)
	dust.position = Vector3(0, 3.0, 0.5)
	dust.direction = Vector3(0.25, 0.15, 0.1)
	dust.spread = 180.0
	dust.gravity = Vector3(0.12, 0.06, 0.0)
	dust.initial_velocity_min = 0.08
	dust.initial_velocity_max = 0.34
	dust.scale_amount_min = 0.5
	dust.scale_amount_max = 1.4
	dust.mesh = _make_particle_mesh(Vector2(0.045, 0.045), Color(1.0, 0.86, 0.58, 0.75), true, true)
	dust.emitting = true
	p.add_child(dust)
	particles_by_kind["dust"] = dust
	# 落花 / 落叶
	var petals := CPUParticles3D.new()
	petals.name = "Petals"
	petals.amount = 90
	petals.lifetime = 7.5
	petals.preprocess = 2.0
	petals.local_coords = false
	petals.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	petals.emission_box_extents = Vector3(12.0, 4.5, 8.0)
	petals.position = Vector3(0, 5.3, 0.5)
	petals.direction = Vector3(0.5, -0.25, 0.18)
	petals.spread = 35.0
	petals.gravity = Vector3(0.55, -0.65, 0.18)
	petals.initial_velocity_min = 0.4
	petals.initial_velocity_max = 1.35
	petals.scale_amount_min = 0.6
	petals.scale_amount_max = 1.25
	petals.angle_min = 0.0
	petals.angle_max = 360.0
	petals.angular_velocity_min = -80.0
	petals.angular_velocity_max = 80.0
	petals.mesh = _make_particle_mesh(Vector2(0.12, 0.06), Color(0.90, 0.54, 0.36, 0.85), true, true)
	petals.emitting = true
	p.add_child(petals)
	particles_by_kind["petals"] = petals

# ── 显示开关 / 统计 ──────────────────────────────────────────

func set_show_flag(key: String, on: bool) -> void:
	show_flags[key] = on
	_apply_show_flags()

func _apply_show_flags() -> void:
	for k in show_flags.keys():
		if groups.has(k) and is_instance_valid(groups[k]):
			(groups[k] as Node3D).visible = bool(show_flags[k])
	if modules_root != null and is_instance_valid(modules_root):
		modules_root.visible = bool(show_flags.get("modules", true))
		for id in module_nodes.keys():
			var n: Node3D = module_nodes[id]
			if is_instance_valid(n):
				n.visible = bool(show_flags.get("module_" + str(id), true))
	if particles_by_kind.size() > 0 and bool(show_flags.get("particles", true)) and lighting != null:
		lighting._apply_particles(self, str(current_preset_data.get("particles", "dust")))

func get_stats() -> Dictionary:
	var tris := 0
	var meshes := 0
	var nodes := 0
	var stack: Array = [self]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		nodes += 1
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null:
				meshes += 1
				for s in mi.mesh.get_surface_count():
					var arr = mi.mesh.surface_get_arrays(s)
					if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
						tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
					elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
						tris += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		for ch in n.get_children():
			stack.append(ch)
	var lights := 0
	for l in lantern_lights:
		if is_instance_valid(l):
			lights += 1
	var gl := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)) if is_inside_tree() else 0
	var mod_count := 0
	var mod_visible := 0
	for id in module_nodes.keys():
		var mn: Node3D = module_nodes[id]
		if is_instance_valid(mn):
			mod_count += 1
			if mn.is_visible_in_tree():
				mod_visible += 1
		if modules_root == null or not is_instance_valid(modules_root) or not modules_root.visible:
			mod_visible = 0
	return {
		"triangles": tris,
		"mesh_instances": meshes,
		"nodes": nodes,
		"modules": mod_count,
		"visible_modules": mod_visible,
		"module_warnings": module_warnings.duplicate(),
		"lantern_lights": lights,
		"draw_calls": gl,
		"build_ms": build_ms,
		"preset": current_preset,
		"fps": Engine.get_frames_per_second() if is_inside_tree() else 0.0,
		"seed": current_seed,
		"render_method": str(RenderingServer.get_current_rendering_method())
	}
